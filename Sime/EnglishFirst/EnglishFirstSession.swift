import Foundation

struct KeyModifiers: OptionSet, Equatable {
    let rawValue: Int
    static let shift = KeyModifiers(rawValue: 1 << 0)
    static let option = KeyModifiers(rawValue: 1 << 1)
    static let control = KeyModifiers(rawValue: 1 << 2)
    static let command = KeyModifiers(rawValue: 1 << 3)
}

/// 한글로 바꾼 뒤 앱에 보낼 경계 키. 누른 수정키를 그대로 실어 보낸다(Shift+Enter 개행 등).
enum BoundaryKey: Equatable {
    case enter(KeyModifiers)
    case tab(KeyModifiers)
}

enum SessionKey: Equatable {
    case character(Character, shift: Bool, time: TimeInterval)
    case space(shift: Bool, time: TimeInterval)
    case enter(KeyModifiers)
    case tab(KeyModifiers)
    case backspace
    case reset
}

enum SessionAction: Equatable {
    /// 키를 앱에 그대로 넘긴다.
    case pass
    /// 키를 먹고 글을 넣는다.
    case insert(String)
    /// 키를 먹고, 커서 앞 delete 글자를 지운 뒤 글을 넣고, then 키를 보낸다.
    case rewrite(delete: Int, insert: String, then: BoundaryKey?)
}

/// 영문 우선 모드의 상태. 키는 앱에 바로 넘기고, 경계 키에서 토큰을 한글로 바꿀지 정한다.
final class EnglishFirstSession {
    /// Shift로 친 글자 바로 뒤의 Shift+Space는 Shift를 늦게 뗀 것으로 본다.
    static let shiftRolloverInterval: TimeInterval = 0.35
    /// 이 토큰 뒤에는 다시 명령이 온다.
    static let commandSeparators: Set<String> = ["|", "||", "&&", ";", "sudo"]

    private enum Boundary {
        case space
        case enter(KeyModifiers)
        case tab(KeyModifiers)
    }

    private struct Committed {
        let token: ParsedToken
        let verdict: TokenVerdict
    }

    let detector: EnglishFirstDetector
    var isTerminal = false

    private(set) var token = ""
    private var previous: TokenLanguage?
    private var lineStart = true
    private var last: Committed?
    private var lastShiftedCharacterTime: TimeInterval?

    init(detector: EnglishFirstDetector) {
        self.detector = detector
    }

    var context: EnglishFirstContext {
        EnglishFirstContext(previous: previous, commandPosition: isTerminal && lineStart)
    }

    /// 지금 토큰을 확정하면 보일 글과, 그 글이 한글로 바뀐 것인지. 영어로 남을 때는 Shift+Space로 고를 한글을 보인다.
    func preview() -> (text: String, converts: Bool)? {
        guard !token.isEmpty else { return nil }
        let parsed = ParsedToken(token)
        let verdict = detector.verdict(core: parsed.core, context: context)
        if verdict.language == .hangul { return (verdict.render(parsed), true) }
        let forced = detector.opposite(of: verdict, core: parsed.core)
        // 표준 두벌식으로 한글이 되는데 사전이나 문맥 때문에 영어로 남는 토큰만 보인다
        guard forced.language == .hangul,
              StrictDubeol.isComplete(parsed.core) || EnglishFirstDetector.isJamoExpression(forced.hangul) else {
            return nil
        }
        return (forced.render(parsed), false)
    }

    func reset() {
        token = ""
        previous = nil
        lineStart = true
        last = nil
        lastShiftedCharacterTime = nil
    }

    func handle(_ key: SessionKey) -> SessionAction {
        switch key {
        case let .character(ch, shift, time):
            token.append(ch)
            last = nil
            lastShiftedCharacterTime = shift ? time : nil
            return .pass
        case .backspace:
            if token.isEmpty { last = nil } else { token.removeLast() }
            lastShiftedCharacterTime = nil
            return .pass
        case .reset:
            reset()
            return .pass
        case let .enter(modifiers):
            let action = commit(.enter(modifiers), opposite: false)
            previous = nil
            lineStart = true
            last = nil
            return action
        case let .tab(modifiers):
            let action = commit(.tab(modifiers), opposite: false)
            last = nil
            return action
        case let .space(shift, time):
            let rollover = lastShiftedCharacterTime.map { time - $0 < Self.shiftRolloverInterval } ?? false
            lastShiftedCharacterTime = nil
            guard shift, !rollover else { return commit(.space, opposite: false) }
            if !token.isEmpty { return commit(.space, opposite: true) }
            if let last { return flip(last) }
            return .pass
        }
    }

    private func commit(_ boundary: Boundary, opposite: Bool) -> SessionAction {
        guard !token.isEmpty else { return .pass }
        let typed = token
        let parsed = ParsedToken(typed)
        var verdict = detector.verdict(core: parsed.core, context: context)
        if opposite { verdict = detector.opposite(of: verdict, core: parsed.core) }

        token = ""
        remember(parsed, verdict)
        lineStart = Self.commandSeparators.contains(typed)
        if case .space = boundary {
            last = Committed(token: parsed, verdict: verdict)
        } else {
            last = nil
        }

        let (delete, insert) = Self.difference(from: typed, to: verdict.render(parsed))
        if delete == 0, insert.isEmpty { return opposite ? .insert(" ") : .pass }
        switch boundary {
        case .space: return .rewrite(delete: delete, insert: insert + " ", then: nil)
        case let .enter(modifiers): return .rewrite(delete: delete, insert: insert, then: .enter(modifiers))
        case let .tab(modifiers): return .rewrite(delete: delete, insert: insert, then: .tab(modifiers))
        }
    }

    private func flip(_ committed: Committed) -> SessionAction {
        let flipped = detector.opposite(of: committed.verdict, core: committed.token.core)
        let (delete, insert) = Self.difference(
            from: committed.verdict.render(committed.token) + " ",
            to: flipped.render(committed.token) + " "
        )
        guard delete > 0 || !insert.isEmpty else { return .pass }
        last = Committed(token: committed.token, verdict: flipped)
        remember(committed.token, flipped)
        return .rewrite(delete: delete, insert: insert, then: nil)
    }

    private func remember(_ token: ParsedToken, _ verdict: TokenVerdict) {
        if verdict.language == .hangul {
            previous = .hangul
        } else if token.core.contains(where: { $0.isLetter }) {
            previous = .english
        }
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
