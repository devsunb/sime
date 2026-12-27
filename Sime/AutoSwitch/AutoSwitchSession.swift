import Foundation

struct KeyModifiers: OptionSet, Equatable {
    let rawValue: Int
    static let shift = KeyModifiers(rawValue: 1 << 0)
    static let option = KeyModifiers(rawValue: 1 << 1)
    static let control = KeyModifiers(rawValue: 1 << 2)
    static let command = KeyModifiers(rawValue: 1 << 3)
    static let function = KeyModifiers(rawValue: 1 << 4)
    static let numericPad = KeyModifiers(rawValue: 1 << 5)
}

enum BoundaryKey: Equatable {
    case enter(KeyModifiers)
    case tab(KeyModifiers)
    case move(UInt16, KeyModifiers)
}

enum SessionKey: Equatable {
    case character(Character, shift: Bool, time: TimeInterval)
    case space(shift: Bool, time: TimeInterval)
    case enter(KeyModifiers)
    case tab(KeyModifiers)
    case move(UInt16, KeyModifiers)
    case flip
    case backspace
    case reset
}

extension SessionKey {
    var isBoundary: Bool {
        switch self {
        case .space, .enter, .tab, .move, .flip: return true
        case let .character(ch, _, _): return AutoSwitchSession.wordEndCharacters.contains(ch)
        case .backspace, .reset: return false
        }
    }
}

enum SessionAction: Equatable {
    case pass
    case insert(String)
    case consume
    case rewrite(delete: Int, insert: String, then: BoundaryKey?)
}

final class AutoSwitchSession {
    static let shiftRolloverInterval: TimeInterval = 0.35

    static let wordEndCharacters: Set<Character> = ["(", ")"]

    private enum Boundary {
        case space
        case character(Character)
        case flip
        case enter(KeyModifiers)
        case tab(KeyModifiers)
        case move(UInt16, KeyModifiers)

        var isSpace: Bool {
            if case .space = self { return true }
            return false
        }

        var suffix: String {
            switch self {
            case .space: return " "
            case let .character(ch): return String(ch)
            default: return ""
            }
        }

        var keepsWord: Bool {
            switch self {
            case .space, .character, .flip: return true
            default: return false
            }
        }

        func then() -> BoundaryKey? {
            switch self {
            case .space, .character, .flip: return nil
            case let .enter(modifiers): return .enter(modifiers)
            case let .tab(modifiers): return .tab(modifiers)
            case let .move(keyCode, modifiers): return .move(keyCode, modifiers)
            }
        }
    }

    private struct Committed {
        let token: ParsedToken
        let verdict: TokenVerdict
        var suffix = " "
        var flipIndex: Int?
        var order: [TokenVerdict]?
        var origin = Origin.uncounted
    }

    private enum Origin {
        case typed(String)
        case found(String)
        case uncounted
    }

    enum FrontMerge: Equatable {
        case none
        case merge(String)
        case insideEdit
    }

    let detector: AutoSwitchDetector

    private(set) var token = "" {
        didSet { if token.isEmpty { holdReason = nil } }
    }

    enum HoldReason: String {
        case notification
        case typeahead
        case firstWord = "first-word"
    }

    private(set) var holdReason: HoldReason?
    var holdsEnglish: Bool { holdReason != nil }
    private var keepReason: String?
    private var last: Committed?
    private var lastShiftedCharacterTime: TimeInterval?
    var shiftSpaceFlips = true
    var recordChoice: ((WordChoice) -> Void)?
    var documentTail: String?
    private var tail: String?
    var documentCursor: Int?
    var documentNext: Character?
    private var cursor: Int?
    private var next: Character?
    private(set) var editStart: Int?
    private var tokenFollowsWord = false

    static let cursorWordLength = 64

    var tailLength: Int {
        guard !token.isEmpty || last != nil else { return Self.cursorWordLength }
        var length = token.isEmpty ? 0 : token.utf16.count + Self.cursorWordLength
        if let last {
            length = max(length, last.verdict.render(last.token).utf16.count + last.suffix.utf16.count)
        }
        return length
    }

    init(detector: AutoSwitchDetector) {
        self.detector = detector
    }

    func preview(tail: String? = nil, cursor: Int? = nil, next: Character? = nil) -> String? {
        guard !token.isEmpty, !holdsEnglish else { return nil }
        if let tail, let last = token.last {
            let caughtUp = tail.hasSuffix(token)
            let full = caughtUp ? tail : tail + String(last)
            let at = caughtUp ? cursor : cursor.map { $0 + String(last).utf16.count }
            switch frontMerge(tail: full, cursor: at, next: next) {
            case let .merge(front):
                let parsed = ParsedToken(front + token)
                let verdict = detector.verdict(core: parsed.core)
                return verdict.language == .korean ? verdict.render(parsed) : nil
            case .insideEdit:
                return nil
            case .none:
                break
            }
        }
        let shown = tail.map { Self.inserted(token, tail: $0) } ?? token
        let parsed = ParsedToken(shown)
        let full = tail.map { $0.hasSuffix(shown) ? $0 : $0 + String(shown.suffix(1)) }
        let verdict = detector.verdict(core: parsed.core, followsHangul: Self.followsHangul(shown, tail: full))
        return verdict.language == .korean ? verdict.render(parsed) : nil
    }

    // 앱의 알림이 키보다 늦게 오므로 단어가 끝난 뒤 온 알림은 다음 단어에 걸지 않는다
    @discardableResult
    func holdEnglish(_ reason: HoldReason = .notification) -> Bool {
        guard !token.isEmpty, !holdsEnglish else { return false }
        holdReason = reason
        return true
    }

    var holdsFirstWord = false
    var firstWordFields: [String] = []

    // 방금 친 글자가 아직 앱 글에 없을 수 있어 단어 길이 이하를 맨 앞으로 본다
    func holdIfFirstWord(cursor location: Int, fieldLabels: () -> [String] = { [] }) {
        guard holdsFirstWord, !holdsEnglish, !token.isEmpty, location <= token.utf16.count else { return }
        if !firstWordFields.isEmpty {
            let labels = fieldLabels()
            guard labels.contains(where: { label in firstWordFields.contains { label.hasPrefix($0) } }) else { return }
        }
        holdReason = .firstWord
    }

    func reset() {
        token = ""
        last = nil
        lastShiftedCharacterTime = nil
    }

    private(set) var lastKeyFlips = false
    var canRewrite = true
    private(set) var blockedRewrite = false

    func stat(after action: SessionAction) -> String? {
        guard case .rewrite = action else { return keepReason.map { "keep reason=\($0)" } }
        return lastKeyFlips ? "flip" : "auto"
    }

    func handle(_ key: SessionKey, documentCaughtUp: Bool = true) -> SessionAction {
        let action = route(key, documentCaughtUp: documentCaughtUp)
        blockedRewrite = false
        guard !canRewrite, case .rewrite = action else { return action }
        blockedRewrite = true
        reset()
        return key == .flip ? .consume : .pass
    }

    private func route(_ key: SessionKey, documentCaughtUp: Bool) -> SessionAction {
        lastKeyFlips = key == .flip
        keepReason = nil
        tail = documentCaughtUp ? documentTail : nil
        documentTail = nil
        cursor = documentCursor
        documentCursor = nil
        next = documentNext
        documentNext = nil
        switch key {
        case let .character(ch, shift, time):
            settle(mayBeFixingTypo: last?.suffix.isEmpty ?? false)
            if Self.wordEndCharacters.contains(ch), !token.isEmpty {
                let action = commit(.character(ch), cycle: false)
                lastShiftedCharacterTime = shift ? time : nil
                return action
            }
            if token.isEmpty { tokenFollowsWord = last != nil }
            token.append(ch)
            last = nil
            lastShiftedCharacterTime = shift ? time : nil
            return .pass
        case .backspace:
            if token.isEmpty {
                if let last, last.verdict.language == .english {
                    let word = last.token.leading + last.token.core + last.token.trailing
                    token = last.suffix.isEmpty ? String(word.dropLast()) : word
                }
                last = nil
            } else {
                token.removeLast()
            }
            lastShiftedCharacterTime = nil
            return .pass
        case .reset:
            reset()
            return .pass
        case let .enter(modifiers):
            settle()
            let action = commit(.enter(modifiers), cycle: false)
            last = nil
            return action
        case let .tab(modifiers):
            settle()
            let action = commit(.tab(modifiers), cycle: false)
            last = nil
            return action
        case let .move(keyCode, modifiers):
            settle(mayBeFixingTypo: true)
            let action = commit(.move(keyCode, modifiers), cycle: false)
            reset()
            return action
        case .flip:
            lastShiftedCharacterTime = nil
            if !token.isEmpty { return commit(.flip, cycle: false) }
            if let last { return flip(last) }
            return flipBeforeCursor()
        case let .space(shift, time):
            let rollover = lastShiftedCharacterTime.map { time - $0 < Self.shiftRolloverInterval } ?? false
            lastShiftedCharacterTime = nil
            guard shift, shiftSpaceFlips, !rollover else {
                settle()
                return commit(.space, cycle: false)
            }
            lastKeyFlips = true
            if !token.isEmpty {
                settle()
                return commit(.space, cycle: true)
            }
            if let last { return cycle(last) }
            return .pass
        }
    }

    private func settle(mayBeFixingTypo: Bool = false) {
        guard let last else { return }
        if mayBeFixingTypo, last.verdict.language == .english, case .found = last.origin { return }
        record(last)
    }

    private func record(_ word: Committed) {
        let core = word.token.core
        guard !core.isEmpty, !detector.isFixedByUser(core) else { return }
        let text = word.verdict.text(core: core)
        switch word.origin {
        case let .typed(first): recordChoice?(WordChoice(keys: core, first: first, text: text))
        case let .found(first): if text != first { recordChoice?(WordChoice(keys: core, first: first, text: text, foundInDocument: true)) }
        case .uncounted: break
        }
    }

    private func commit(_ boundary: Boundary, cycle: Bool) -> SessionAction {
        if let tail, !token.isEmpty { trimToDocument(tail) }
        guard !token.isEmpty else {
            if case .flip = boundary { return .consume }
            if boundary.isSpace { last = nil }
            return .pass
        }
        var front = ""
        var insideEdit = false
        if !cycle {
            switch frontMerge(tail: tail, cursor: cursor, next: next) {
            case let .merge(text):
                front = text
                editStart = nil
                Log.shared.info("[Stats] merge")
            case .insideEdit:
                insideEdit = true
            case .none:
                editStart = nil
            }
        }
        let typed = front + token
        let parsed = ParsedToken(typed)
        let mergedOrder = front.isEmpty ? nil : self.mergedOrder(front: front, parsed: parsed)

        let auto = detector.verdict(core: parsed.core, followsHangul: Self.followsHangul(typed, tail: tail))
        var verdict: TokenVerdict
        var flipIndex: Int?
        if case .flip = boundary {
            let order = mergedOrder ?? detector.flipOrder(core: parsed.core)
            guard let first = order.first, first.language == .korean else { return .consume }
            verdict = first
            flipIndex = 0
        } else if cycle {
            verdict = detector.next(after: holdsEnglish ? .english : auto, core: parsed.core)
        } else {
            verdict = holdsEnglish || insideEdit ? .english : auto
            if verdict.language == .english { keepReason = holdReason?.rawValue ?? (insideEdit ? "inside-edit" : "english") }
        }

        let counted = !holdsEnglish && !insideEdit && front.isEmpty
        let origin = counted ? Origin.typed(auto.text(core: parsed.core)) : .uncounted
        let word = Committed(token: parsed, verdict: verdict, suffix: boundary.suffix, flipIndex: flipIndex,
                             order: mergedOrder, origin: origin)
        token = ""
        last = boundary.keepsWord ? word : nil
        if !boundary.keepsWord, canRewrite { record(word) }

        let (delete, insert) = Self.difference(from: typed, to: verdict.render(parsed))
        if delete == 0, insert.isEmpty {
            if case .flip = boundary { return .consume }
            return cycle ? .insert(" ") : .pass
        }
        if !boundary.suffix.isEmpty { return .rewrite(delete: delete, insert: insert + boundary.suffix, then: nil) }
        return .rewrite(delete: delete, insert: insert, then: boundary.then())
    }

    static func followsHangul(_ typed: String, tail: String?) -> Bool {
        guard let tail, !typed.isEmpty, tail.hasSuffix(typed) else { return false }
        let body = tail.dropLast(typed.count)
        let word = String(body.reversed().prefix { !$0.isWhitespace && !wordEndCharacters.contains($0) }.reversed())
        let wordMayBeCut = word.count == body.count && tail.utf16.count >= cursorWordLength
        return !wordMayBeCut && AutoSwitchDetector.isCompleteHangul(String(word.drop { ParsedToken.opening.contains($0) }))
    }

    func frontMerge(tail: String?, cursor: Int?, next: Character?) -> FrontMerge {
        guard let tail, !holdsEnglish, let first = token.first, first.isASCII, first.isLetter,
              tail.hasSuffix(token) else { return .none }
        let body = tail.dropLast(token.count)
        let run = body.reversed().prefix { $0.isASCII && $0.isLetter }
        guard !run.isEmpty else { return .none }
        let runMayBeCut = run.count == body.count && tail.utf16.count >= Self.cursorWordLength
        if runMayBeCut { return .none }
        let front = String(run.reversed())
        let anchored = editStart != nil && cursor.map { $0 - token.utf16.count - front.utf16.count } == editStart
        let midWord = next.map { $0.isLetter || $0.isNumber } ?? false
        if anchored, midWord { return .insideEdit }
        guard !midWord, anchored || !tokenFollowsWord else { return .none }
        guard detector.verdict(core: ParsedToken(front + token).core).language == .korean else { return .none }
        guard anchored || detector.verdict(core: ParsedToken(token).core).language == .english else { return .none }
        return .merge(front)
    }

    private func mergedOrder(front: String, parsed: ParsedToken) -> [TokenVerdict] {
        var head = [detector.verdict(core: parsed.core)]
        let back = detector.verdict(core: ParsedToken(token).core)
        if back.language == .korean { head.append(.korean(back.hangul, keep: front.count + back.keep)) }
        var seen = Set<String>()
        return (head + detector.flipOrder(core: parsed.core)).filter { seen.insert($0.render(parsed)).inserted }
    }

    // Emacs는 바쁘면 글을 늦게 넣고, 끝 두 글자 넘게 맞으면 Vim이 앞 명령 키를 먹은 것이다
    var documentLags: Bool {
        guard let tail = documentTail, !token.isEmpty else { return false }
        let keep = Self.documentSuffixLength(token, tail: tail)
        return keep < token.count && keep < 2
    }

    static func documentSuffixLength(_ token: String, tail: String) -> Int {
        let chars = Array(token)
        for length in stride(from: chars.count, to: 0, by: -1)
        where tail.hasSuffix(String(chars[(chars.count - length)...])) {
            return length
        }
        return 0
    }

    // Vim, evil의 명령 키(idkssud의 i, ciw)는 앱 글에 들어가지 않는다
    private func trimToDocument(_ tail: String) {
        let chars = Array(token)
        let keep = Self.documentSuffixLength(token, tail: tail)
        if keep < chars.count {
            Log.shared.info("[Stats] trim")
            Log.shared.debug("[AutoSwitch] 앱 글에 없는 앞 키 \(chars.count - keep)개를 버림 tail=\(tail.debugDescription)")
            token = String(chars[(chars.count - keep)...])
        }
    }

    // Google Docs는 숨은 칸으로 키를 받아 글을 바로 가져가고 칸에 한 글자만 남긴다
    static func isRelayField(cursor location: Int, requested length: Int) -> Bool {
        location <= 1 && length >= 2
    }

    // Firefox의 Google Docs는 칸에 폭 없는 공백만 남긴다
    static func isPlaceholder(_ tail: String) -> Bool {
        !tail.isEmpty && tail.unicodeScalars.allSatisfy { $0 == "\u{200B}" || $0 == "\u{FEFF}" }
    }

    static func inserted(_ token: String, tail: String) -> String {
        let chars = Array(token)
        for length in stride(from: chars.count, to: 1, by: -1) {
            let suffix = chars[(chars.count - length)...]
            if tail.hasSuffix(String(suffix)) || tail.hasSuffix(String(suffix.dropLast())) { return String(suffix) }
        }
        return String(chars.suffix(1))
    }

    // nvim은 줄 끝 공백을 listchars의 trail 글자로 그릴 수 있다
    static func ends(_ tail: String, with word: String, suffix: String) -> Bool {
        guard suffix == " " else { return tail.hasSuffix(word + suffix) }
        return !tail.isEmpty && tail.dropLast().hasSuffix(word)
    }

    static func wordBeforeCursor(_ tail: String, requested: Int) -> (word: String, suffix: String)? {
        var body = Substring(tail)
        var suffix = ""
        if body.last == " " {
            body = body.dropLast()
            suffix = " "
        }
        guard let end = body.last, !end.isWhitespace else { return nil }
        let start = body.lastIndex { $0.isWhitespace || wordEndCharacters.contains($0) }
        let wordMayBeCut = start == nil && tail.utf16.count >= requested
        if wordMayBeCut { return nil }
        let word = start.map { body[body.index(after: $0)...] } ?? body
        guard !word.isEmpty else { return nil }
        return (String(word), suffix)
    }

    private func flipBeforeCursor() -> SessionAction {
        guard let tail, let found = Self.wordBeforeCursor(tail, requested: Self.cursorWordLength) else { return .consume }
        let parsed = ParsedToken(DubeolKeys.keys(for: found.word))
        let order = detector.flipOrder(core: parsed.core)
        let index: Int
        if let current = order.firstIndex(where: { $0.render(parsed) == found.word }) {
            index = (current + 1) % order.count
        } else if let english = order.firstIndex(of: .english) {
            index = english
        } else {
            return .consume
        }
        let next = order[index]
        let (delete, insert) = Self.difference(from: found.word + found.suffix, to: next.render(parsed) + found.suffix)
        guard delete > 0 || !insert.isEmpty else { return .consume }
        if next == .english, parsed.leading + parsed.core + parsed.trailing != found.word, let cursor {
            editStart = cursor - found.suffix.utf16.count - found.word.utf16.count
        }
        Log.shared.debug("[AutoSwitch] 커서 앞 단어를 바꿈 length=\(found.word.count) index=\(index)/\(order.count)")
        let foundCore = String(found.word.dropFirst(parsed.leading.count).dropLast(parsed.trailing.count))
        last = Committed(token: parsed, verdict: next, suffix: found.suffix, flipIndex: index, origin: .found(foundCore))
        return .rewrite(delete: delete, insert: insert, then: nil)
    }

    private func cycle(_ committed: Committed) -> SessionAction {
        let next = detector.next(after: committed.verdict, core: committed.token.core)
        return replace(committed, with: next, flipIndex: nil) ?? .pass
    }

    private func flip(_ committed: Committed) -> SessionAction {
        let order = committed.order ?? detector.flipOrder(core: committed.token.core)
        guard order.count > 1 else { return .consume }
        let index = committed.flipIndex
            ?? (committed.verdict.language == .english ? -1 : order.firstIndex(of: committed.verdict) ?? -1)
        let nextIndex = (index + 1) % order.count
        return replace(committed, with: order[nextIndex], flipIndex: nextIndex) ?? .consume
    }

    private func replace(_ committed: Committed, with next: TokenVerdict, flipIndex: Int?) -> SessionAction? {
        let suffix = committed.suffix
        let current = committed.verdict.render(committed.token)
        if let tail, !Self.ends(tail, with: current, suffix: suffix) {
            Log.shared.info("[Stats] flip-missing")
            Log.shared.debug("[AutoSwitch] last word not in app text: tail=\(tail.debugDescription) expected=\((current + suffix).debugDescription)")
            last = nil
            return nil
        }
        let (delete, insert) = Self.difference(from: current + suffix, to: next.render(committed.token) + suffix)
        guard delete > 0 || !insert.isEmpty else { return nil }
        last = Committed(token: committed.token, verdict: next, suffix: suffix, flipIndex: flipIndex, order: committed.order,
                         origin: committed.origin)
        return .rewrite(delete: delete, insert: insert, then: nil)
    }

    static func difference(from old: String, to new: String) -> (delete: Int, insert: String) {
        let a = Array(old)
        let b = Array(new)
        var common = 0
        while common < a.count, common < b.count, a[common] == b[common] { common += 1 }
        return (a.count - common, String(b[common...]))
    }
}
