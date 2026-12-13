import Foundation

struct KeyModifiers: OptionSet, Equatable {
    let rawValue: Int
    static let shift = KeyModifiers(rawValue: 1 << 0)
    static let option = KeyModifiers(rawValue: 1 << 1)
    static let control = KeyModifiers(rawValue: 1 << 2)
    static let command = KeyModifiers(rawValue: 1 << 3)
    /// 방향키, Home/End 같은 기능 키가 하드웨어에서 함께 싣고 오는 표시
    static let function = KeyModifiers(rawValue: 1 << 4)
    static let numericPad = KeyModifiers(rawValue: 1 << 5)
}

/// 한글로 바꾼 뒤 앱에 보낼 경계 키. 누른 수정키를 그대로 실어 보낸다(Shift+Enter 개행 등).
enum BoundaryKey: Equatable {
    case enter(KeyModifiers)
    case tab(KeyModifiers)
    /// 방향키, Home/End, Page Up/Down. 키 코드를 그대로 다시 보낸다.
    case move(UInt16, KeyModifiers)
}

enum SessionKey: Equatable {
    case character(Character, shift: Bool, time: TimeInterval)
    case space(shift: Bool, time: TimeInterval)
    case enter(KeyModifiers)
    case tab(KeyModifiers)
    case move(UInt16, KeyModifiers)
    /// 바꾸기 키(기본 F19). 공백 없이 바꾸기 차례(AutoSwitchDetector.flipOrder)의 다음 후보로 바꾼다.
    case flip
    case backspace
    case reset
}

extension SessionKey {
    /// 단어를 끝내거나 바꾸는 키. 이 키를 넘기기 전에 커서 앞 글을 읽는다.
    var isBoundary: Bool {
        switch self {
        case .space, .enter, .tab, .move, .flip: return true
        case let .character(ch, _, _): return AutoSwitchSession.wordEndCharacters.contains(ch)
        case .backspace, .reset: return false
        }
    }
}

enum SessionAction: Equatable {
    /// 키를 앱에 그대로 넘긴다.
    case pass
    /// 키를 먹고 글을 넣는다.
    case insert(String)
    /// 키를 먹기만 한다.
    case consume
    /// 키를 먹고, 커서 앞 delete 글자를 지운 뒤 글을 넣고, then 키를 보낸다.
    case rewrite(delete: Int, insert: String, then: BoundaryKey?)
}

/// 한영 자동 모드의 상태. 키는 앱에 바로 넘기고, 경계 키에서 토큰을 한글로 바꿀지 정한다.
final class AutoSwitchSession {
    /// Shift로 친 글자 바로 뒤의 Shift+Space는 Shift를 늦게 뗀 것으로 본다.
    static let shiftRolloverInterval: TimeInterval = 0.35

    /// 단어를 끝내는 글자. 한국어 글은 괄호를 단어에 붙여 쓰므로(설정(config), (PR)을) 괄호 앞뒤를 따로 판정한다.
    /// /는 넣지 않는다: 경로와 URL(~/dl/fd)이 조각마다 한글로 바뀌는 쪽이 한/영 같은 글보다 훨씬 흔하다.
    static let wordEndCharacters: Set<Character> = ["(", ")"]

    private enum Boundary {
        case space
        /// 단어를 끝내는 글자(wordEndCharacters). 공백처럼 바꾼 단어 뒤에 그 글자를 넣는다.
        case character(Character)
        /// 바꾸기 키로 단어를 끝낸다. 공백을 넣지 않고 단어 기억은 남긴다.
        case flip
        case enter(KeyModifiers)
        case tab(KeyModifiers)
        case move(UInt16, KeyModifiers)

        var isSpace: Bool {
            if case .space = self { return true }
            return false
        }

        /// 바꾼 단어 뒤에 넣는 글자. 이 경계 키는 앱에 따로 보내지 않는다.
        var suffix: String {
            switch self {
            case .space: return " "
            case let .character(ch): return String(ch)
            default: return ""
            }
        }

        /// 끝낸 뒤에도 바로 앞 단어로 기억해 바꾸기와 다시 열기에 쓴다.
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
        /// 단어 뒤에 넣은 글자: 공백, 괄호, 또는 바꾸기 키로 끝낸 단어의 빈 글.
        var suffix = " "
        /// 바꾸기 키 차례(flipOrder)에서 지금 자리. 아직 누르지 않았으면 nil이다.
        var flipIndex: Int?
        /// flipOrder 대신 쓸 바꾸기 차례. 앞 영문과 합친 단어는 앞만 영문으로 남기는 후보를 둘째에 둔다.
        var order: [TokenVerdict]?
    }

    /// 끊긴 뒤 이어 친 단어를 앞 영문과 어떻게 할지
    enum FrontMerge: Equatable {
        case none
        /// 앞 영문(앱 글)을 합쳐 판정한다.
        case merge(String)
        /// 고치려고 영문으로 돌린 단어의 중간에서 친 글자다. 판정하지 않고 영문으로 둔다.
        case insideEdit
    }

    let detector: AutoSwitchDetector

    private(set) var token = "" {
        didSet { if token.isEmpty { holdsEnglish = false } }
    }
    /// 앱이 지금 단어를 명령이라고 알렸는지(holdEnglish). 경계 키에서 자동으로 바꾸지 않고 영문으로 두며,
    /// 바꾸기 키로는 바꿀 수 있다. 단어가 끝나면 지운다.
    private(set) var holdsEnglish = false
    private var last: Committed?
    private var lastShiftedCharacterTime: TimeInterval?
    /// Shift+Space를 바꾸기로 쓸지. 끄면 Shift+Space는 그냥 Space다.
    var shiftSpaceFlips = true
    /// 영어+조사로 나눈 단어를 바꾸기로 통째 한글로 고치고 그대로 넘어가면 그 키열을 받는다(learned.txt에 적는다).
    var learnKorean: ((String) -> Void)?
    /// 경계 키를 넘기기 전에 컨트롤러가 넣는 커서 앞 글(tailLength 글자). 앱이 알려 주지 않으면 nil이고,
    /// 그때는 친 키가 모두 앱 글에 들어갔다고 본다. 키 하나를 판정하는 동안만 쓰고 비운다.
    var documentTail: String?
    private var tail: String?
    /// documentTail과 함께 넣는 커서 위치(UTF-16)와 커서 바로 뒤 글자. 앱이 알려 주지 않으면 nil이다.
    var documentCursor: Int?
    var documentNext: Character?
    private var cursor: Int?
    private var next: Character?
    /// 바꾸기 키로 커서 앞 한글 단어를 영문으로 돌렸을 때 그 단어의 시작 위치(UTF-16). 고치려고 돌린 것으로 보고,
    /// 커서를 옮겨 고친 뒤 그 단어 끝에서 이어 친 글자는 앞 영문과 합쳐 판정한다. reset으로 지우지 않는다.
    private(set) var editStart: Int?
    /// 지금 단어를 바로 앞 단어에 이어 치기 시작했는지. 그 앞 글은 Sime이 이미 판정했으므로 합치지 않는다
    /// (바꾸기 키로 친 그대로 확정하고 이어 친 Sime입력기).
    private var tokenFollowsWord = false

    /// 쌓인 단어도 바로 앞 단어 기억도 없을 때 바꾸기 키가 커서 앞 단어를 찾으려고 읽는 글자 수(UTF-16)
    static let cursorWordLength = 64

    /// documentTail로 읽을 글자 수(UTF-16). 쌓인 단어와 바로 앞 단어를 덮는다. 둘 다 없으면 커서 앞 단어를 덮는다.
    var tailLength: Int {
        guard !token.isEmpty || last != nil else { return Self.cursorWordLength }
        // 쌓인 단어 앞에 공백 없이 붙은 영문도 읽는다(frontMerge)
        var length = token.isEmpty ? 0 : token.utf16.count + Self.cursorWordLength
        if let last {
            length = max(length, last.verdict.render(last.token).utf16.count + last.suffix.utf16.count)
        }
        return length
    }

    init(detector: AutoSwitchDetector) {
        self.detector = detector
    }

    /// 지금 토큰을 확정하면 한글로 바뀔 때 그 글. 영문으로 남는 토큰은 nil이라,
    /// 미리보기가 떠 있는지만 보고 바뀔지 안다.
    /// tail은 미리보기를 그릴 때의 커서 앞 글이다. 방금 친 글자가 들어가기 전이어도 되고, 앱 글에 들어가지 않은
    /// 앞 키(idkssud의 i)는 빼고 보인다.
    func preview(tail: String? = nil, cursor: Int? = nil, next: Character? = nil) -> String? {
        guard !token.isEmpty, !holdsEnglish else { return nil }
        if let tail, let last = token.last {
            // 방금 친 글자는 아직 앱 글에 없을 수 있어 붙여 본다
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
        let parsed = ParsedToken(tail.map { Self.inserted(token, tail: $0) } ?? token)
        let verdict = detector.verdict(core: parsed.core)
        return verdict.language == .korean ? verdict.render(parsed) : nil
    }

    /// 앱이 지금까지 친 키를 명령이라고 알릴 때(zsh 명령줄, : 명령줄). 단어를 버리지 않고 자동 바꾸기만 막는다.
    /// 알림은 키보다 늦게 오므로, 단어가 끝난 뒤 온 알림은 다음 단어에 걸지 않는다.
    func holdEnglish() {
        if !token.isEmpty { holdsEnglish = true }
    }

    /// 입력 칸의 첫 단어를 명령으로 받는 앱(Raycast)인지. 컨트롤러가 앱이 켜질 때 정한다.
    var holdsFirstWord = false

    /// 커서 위치(UTF-16)로 지금 단어가 입력 칸 맨 앞인지 보고, 그러면 holdEnglish처럼 영문으로 둔다.
    /// 방금 친 글자는 아직 앱 글에 들어가지 않았을 수 있어, 단어 길이 이하면 맨 앞으로 본다.
    func holdIfFirstWord(cursor location: Int) {
        guard holdsFirstWord, !token.isEmpty, location <= token.utf16.count else { return }
        holdsEnglish = true
    }

    func reset() {
        token = ""
        last = nil
        lastShiftedCharacterTime = nil
    }

    func handle(_ key: SessionKey) -> SessionAction {
        tail = documentTail
        documentTail = nil
        cursor = documentCursor
        documentCursor = nil
        next = documentNext
        documentNext = nil
        switch key {
        case let .character(ch, shift, time):
            settle()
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
                // 영문으로 남은 바로 앞 단어 뒤 공백을 지우면 그 단어를 다시 연다. 오타를 고쳐 다시 판정한다.
                if let last, last.verdict.language == .english {
                    let word = last.token.leading + last.token.core + last.token.trailing
                    // 공백이나 괄호 없이 끝낸 단어는 이 Backspace가 단어의 마지막 글자를 지운다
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
            settle()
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
            if !token.isEmpty {
                settle()
                return commit(.space, cycle: true)
            }
            if let last { return cycle(last) }
            return .pass
        }
    }

    /// 바로 앞 단어를 두고 다음으로 넘어갈 때 부른다. 영어+조사 판정을 통째 한글로 고친 채 두었으면 배운다.
    /// Backspace로 지우거나 reset으로 잊은 단어는 배우지 않는다.
    private func settle() {
        guard let last, let learnKorean else { return }
        let verdict = last.verdict
        guard verdict.language == .korean, verdict.keep == 0 else { return }
        let core = last.token.core
        let auto = detector.verdict(core: core)
        guard auto.language == .korean, auto.keep > 0, auto != verdict else { return }
        learnKorean(core)
    }

    private func commit(_ boundary: Boundary, cycle: Bool) -> SessionAction {
        if let tail, !token.isEmpty { trimToDocument(tail) }
        guard !token.isEmpty else {
            if case .flip = boundary { return .consume }
            // 공백을 더 치면 바로 앞 단어 기억을 버린다(지울 글자 수가 어긋나므로)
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

        var verdict: TokenVerdict
        var flipIndex: Int?
        if case .flip = boundary {
            let order = mergedOrder ?? detector.flipOrder(core: parsed.core)
            guard let first = order.first, first.language == .korean else { return .consume }
            verdict = first
            flipIndex = 0
        } else if cycle {
            verdict = detector.next(after: holdsEnglish ? .english : detector.verdict(core: parsed.core), core: parsed.core)
        } else {
            verdict = holdsEnglish || insideEdit ? .english : detector.verdict(core: parsed.core)
        }

        token = ""
        last = boundary.keepsWord
            ? Committed(token: parsed, verdict: verdict, suffix: boundary.suffix, flipIndex: flipIndex, order: mergedOrder)
            : nil

        let (delete, insert) = Self.difference(from: typed, to: verdict.render(parsed))
        if delete == 0, insert.isEmpty {
            if case .flip = boundary { return .consume }
            return cycle ? .insert(" ") : .pass
        }
        if !boundary.suffix.isEmpty { return .rewrite(delete: delete, insert: insert + boundary.suffix, then: nil) }
        return .rewrite(delete: delete, insert: insert, then: boundary.then())
    }

    /// 끊긴 뒤(커서 이동, 클릭, 명령 키 뒤) 이어 친 단어 앞에 공백 없이 붙은 영문 글자를 앱 글에서 찾아 합칠지 정한다.
    /// 고치려고 영문으로 돌린 단어(editStart)에 이어 쳤거나, 이어 친 글자만으로는 영문인데 합치면 한글로 읽힐 때만
    /// 합친다. 그래서 영문으로 둔 단어 뒤에 한글을 이어 친 것(API를, hello안녕)은 그대로다.
    /// 커서 뒤에 글자가 붙어 있으면(단어 중간) 합치지 않는다. 앞쪽만 바꾸면 단어가 쪼개진다.
    func frontMerge(tail: String?, cursor: Int?, next: Character?) -> FrontMerge {
        guard let tail, !holdsEnglish, let first = token.first, first.isASCII, first.isLetter,
              tail.hasSuffix(token) else { return .none }
        let body = tail.dropLast(token.count)
        let run = body.reversed().prefix { $0.isASCII && $0.isLetter }
        guard !run.isEmpty else { return .none }
        // 끊을 곳 없이 읽은 글이 꽉 찼으면 앞 영문의 중간부터 읽었을 수 있다
        if run.count == body.count, tail.utf16.count >= Self.cursorWordLength { return .none }
        let front = String(run.reversed())
        let anchored = editStart != nil && cursor.map { $0 - token.utf16.count - front.utf16.count } == editStart
        let midWord = next.map { $0.isLetter || $0.isNumber } ?? false
        if anchored, midWord { return .insideEdit }
        guard !midWord, anchored || !tokenFollowsWord else { return .none }
        guard detector.verdict(core: ParsedToken(front + token).core).language == .korean else { return .none }
        guard anchored || detector.verdict(core: ParsedToken(token).core).language == .english else { return .none }
        return .merge(front)
    }

    /// 앞 영문과 합친 단어의 바꾸기 차례: 합쳐 한글, 앞만 영문으로 남긴 것, 그 뒤 flipOrder.
    private func mergedOrder(front: String, parsed: ParsedToken) -> [TokenVerdict] {
        var head = [detector.verdict(core: parsed.core)]
        let back = detector.verdict(core: ParsedToken(token).core)
        if back.language == .korean { head.append(.korean(back.hangul, keep: front.count + back.keep)) }
        var seen = Set<String>()
        return (head + detector.flipOrder(core: parsed.core)).filter { seen.insert($0.render(parsed)).inserted }
    }

    /// 커서 앞 글에 친 단어가 덜 들어간 꼴인지. Emacs는 키를 받고 조금 뒤에 글을 넣어, 바쁠 때 단어를 끝낸 키를
    /// 받으면 뒷글자가 아직 없다. 그대로 판정하면 trimToDocument가 단어를 버리므로, 컨트롤러가 키를 붙잡고
    /// 다시 읽는다. 단어 끝 두 글자 넘게 앱 글과 맞으면(Vim의 idkssud에서 dkssud) 덜 들어간 것이 아니다.
    var documentLags: Bool {
        guard let tail = documentTail, !token.isEmpty else { return false }
        let keep = Self.documentSuffixLength(token, tail: tail)
        return keep < token.count && keep < 2
    }

    /// 단어 끝에서부터 앱 글의 끝과 맞는 글자 수.
    static func documentSuffixLength(_ token: String, tail: String) -> Int {
        let chars = Array(token)
        for length in stride(from: chars.count, to: 0, by: -1)
        where tail.hasSuffix(String(chars[(chars.count - length)...])) {
            return length
        }
        return 0
    }

    /// 쌓인 단어 가운데 앱 글에 실제로 들어간 뒷부분만 남긴다. Vim, evil의 명령 키(idkssud의 i, ciw)처럼
    /// 앱이 글로 넣지 않은 앞부분을 버린다.
    private func trimToDocument(_ tail: String) {
        let chars = Array(token)
        let keep = Self.documentSuffixLength(token, tail: tail)
        if keep < chars.count {
            Log.shared.info("[Stats] trim")
            Log.shared.debug("[AutoSwitch] 앱 글에 없는 앞 키 \(chars.count - keep)개를 버림 tail=\(tail.debugDescription)")
            token = String(chars[(chars.count - keep)...])
        }
    }

    /// 앱의 입력 칸이 글을 쌓지 않는 중계 칸인지. Google Docs는 숨은 칸으로 키를 받아 친 글자를 바로 가져가고,
    /// 칸에는 한 글자만 남긴다(Chrome은 방금 친 글자, Firefox는 폭 없는 공백). 두 글자 넘게 물었는데 커서가
    /// 칸의 1번 자리 이하면 그 칸의 글로는 친 키가 들어갔는지 알 수 없다.
    static func isRelayField(cursor location: Int, requested length: Int) -> Bool {
        location <= 1 && length >= 2
    }

    /// 앱이 알려 준 커서 앞 글이 문서가 아니라 자리 표시 문자뿐인지(Firefox의 Google Docs). 한 글자 단어처럼
    /// 중계 칸으로 가르지 못할 때를 막는다.
    static func isPlaceholder(_ tail: String) -> Bool {
        !tail.isEmpty && tail.unicodeScalars.allSatisfy { $0 == "\u{200B}" || $0 == "\u{FEFF}" }
    }

    /// 쌓인 단어 가운데 앱 글에 들어간 뒷부분. 마지막 글자는 아직 들어가지 않았을 수 있다.
    static func inserted(_ token: String, tail: String) -> String {
        let chars = Array(token)
        for length in stride(from: chars.count, to: 1, by: -1) {
            let suffix = chars[(chars.count - length)...]
            if tail.hasSuffix(String(suffix)) || tail.hasSuffix(String(suffix.dropLast())) { return String(suffix) }
        }
        return String(chars.suffix(1))
    }

    /// 앱 글이 단어(와 뒤 글자)로 끝나는지. 터미널은 화면에 그린 글을 알려 주고, nvim은 줄 끝 공백을 다른 글자로
    /// 그릴 수 있어(listchars의 trail) 뒤 공백 자리는 어떤 글자든 받는다.
    static func ends(_ tail: String, with word: String, suffix: String) -> Bool {
        guard suffix == " " else { return tail.hasSuffix(word + suffix) }
        return !tail.isEmpty && tail.dropLast().hasSuffix(word)
    }

    /// 커서 앞 글 끝의 단어와 그 뒤 공백(없거나 하나). 단어는 공백, 줄바꿈, 괄호 뒤에서 시작한다.
    /// 끊을 곳 없이 읽은 글이 꽉 찼으면 단어 중간부터 읽었을 수 있어 nil이다.
    static func wordBeforeCursor(_ tail: String, requested: Int) -> (word: String, suffix: String)? {
        var body = Substring(tail)
        var suffix = ""
        if body.last == " " {
            body = body.dropLast()
            suffix = " "
        }
        guard let end = body.last, !end.isWhitespace else { return nil }
        let start = body.lastIndex { $0.isWhitespace || wordEndCharacters.contains($0) }
        if start == nil, tail.utf16.count >= requested { return nil }
        let word = start.map { body[body.index(after: $0)...] } ?? body
        guard !word.isEmpty else { return nil }
        return (String(word), suffix)
    }

    /// 치던 단어도 바로 앞 단어 기억도 없을 때(Enter, 방향키, 클릭 뒤) 바꾸기 키: 커서 바로 앞 단어를 앱 글에서
    /// 읽어 바꾸기 차례의 다음 후보로 바꾼다. 한글은 친 키열로 되돌려 차례에서 지금 자리를 찾는다.
    /// 그 뒤로는 끝낸 바로 뒤 단어처럼 바꾸기 키가 차례를 돌고, Backspace가 영문 단어를 다시 연다.
    private func flipBeforeCursor() -> SessionAction {
        guard let tail, let found = Self.wordBeforeCursor(tail, requested: Self.cursorWordLength) else { return .consume }
        let parsed = ParsedToken(DubeolKeys.keys(for: found.word))
        let order = detector.flipOrder(core: parsed.core)
        let index: Int
        if let current = order.firstIndex(where: { $0.render(parsed) == found.word }) {
            index = (current + 1) % order.count
        } else if let english = order.firstIndex(of: .english) {
            // 어느 후보와도 다른 한글(다른 입력기로 친 글)이면 친 키열부터 보인다
            index = english
        } else {
            return .consume
        }
        let next = order[index]
        let (delete, insert) = Self.difference(from: found.word + found.suffix, to: next.render(parsed) + found.suffix)
        guard delete > 0 || !insert.isEmpty else { return .consume }
        // 한글을 영문으로 돌린 것은 고치려는 것으로 보고 단어 시작 위치를 기억한다
        if next == .english, parsed.leading + parsed.core + parsed.trailing != found.word, let cursor {
            editStart = cursor - found.suffix.utf16.count - found.word.utf16.count
        }
        Log.shared.debug("[AutoSwitch] 커서 앞 단어를 바꿈 length=\(found.word.count) index=\(index)/\(order.count)")
        last = Committed(token: parsed, verdict: next, suffix: found.suffix, flipIndex: index)
        return .rewrite(delete: delete, insert: insert, then: nil)
    }

    /// 확정한 바로 뒤 Shift+Space: 다음 차례의 판정으로 바꾼다.
    private func cycle(_ committed: Committed) -> SessionAction {
        let next = detector.next(after: committed.verdict, core: committed.token.core)
        return replace(committed, with: next, flipIndex: nil) ?? .pass
    }

    /// 끝낸 바로 뒤 바꾸기 키: 바꾸기 차례를 돈다. 아직 누르지 않은 영문 단어는 첫 한글 후보부터,
    /// 한글로 바꾼 단어는 그다음 자리(친 그대로)부터 간다.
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
        // 앱 글이 그 단어로 끝나지 않으면(커서를 옮겼거나 앱이 글을 바꿨으면) 건드리지 않는다
        if let tail, !Self.ends(tail, with: current, suffix: suffix) {
            Log.shared.info("[Stats] flip-missing")
            Log.shared.debug("[AutoSwitch] last word not in app text: tail=\(tail.debugDescription) expected=\((current + suffix).debugDescription)")
            last = nil
            return nil
        }
        let (delete, insert) = Self.difference(from: current + suffix, to: next.render(committed.token) + suffix)
        guard delete > 0 || !insert.isEmpty else { return nil }
        last = Committed(token: committed.token, verdict: next, suffix: suffix, flipIndex: flipIndex, order: committed.order)
        return .rewrite(delete: delete, insert: insert, then: nil)
    }

    /// 앞부분이 같은 만큼은 두고, 다른 부분만 지우고 다시 넣는다.
    static func difference(from old: String, to new: String) -> (delete: Int, insert: String) {
        let a = Array(old)
        let b = Array(new)
        var common = 0
        while common < a.count, common < b.count, a[common] == b[common] { common += 1 }
        return (a.count - common, String(b[common...]))
    }
}
