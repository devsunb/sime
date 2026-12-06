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

    private enum Boundary {
        case space
        case enter(KeyModifiers)
        case tab(KeyModifiers)
        case move(UInt16, KeyModifiers)
    }

    private struct Committed {
        let token: ParsedToken
        let verdict: TokenVerdict
    }

    let detector: EnglishFirstDetector

    private(set) var token = ""
    private var last: Committed?
    private var lastShiftedCharacterTime: TimeInterval?
    /// Space로 확정한 바로 앞 단어가 한글인지
    private var previousHangul = false
    /// 옆 단어를 기다리며 영문으로 둔 바로 앞 단어(rm, go 등). 다음 단어가 한글이면 함께 바꾼다.
    private var pending: ParsedToken?

    init(detector: EnglishFirstDetector) {
        self.detector = detector
    }

    /// 지금 토큰을 확정하면 보일 글과, 그 글이 한글로 바뀐 것인지.
    /// 영문으로 남는데 표준 두벌식으로 한글이 되는 토큰은 Shift+Space로 고를 한글을 보인다.
    func preview() -> (text: String, converts: Bool)? {
        guard !token.isEmpty else { return nil }
        let parsed = ParsedToken(token)
        let (verdict, waits) = resolve(parsed)
        if waits { return (detector.contextVerdict(core: parsed.core, hangul: true).render(parsed), false) }
        if verdict.language == .hangul { return (verdict.render(parsed), true) }
        let next = detector.next(after: verdict, core: parsed.core)
        let core = EnglishFirstDetector.undoShiftRollover(parsed.core)
        guard next.language == .hangul,
              StrictDubeol.isComplete(core) || EnglishFirstDetector.isJamoExpression(next.hangul) else {
            return nil
        }
        return (next.render(parsed), false)
    }

    func reset() {
        token = ""
        last = nil
        lastShiftedCharacterTime = nil
        previousHangul = false
        pending = nil
    }

    /// 판정과, 옆 단어를 기다리느라 영문으로 둔 것인지. 옆 단어로 정하는 단어는 앞 단어가 한글이면 한글이다.
    private func resolve(_ parsed: ParsedToken) -> (verdict: TokenVerdict, waits: Bool) {
        guard detector.isContextWord(parsed.core) else { return (detector.verdict(core: parsed.core), false) }
        if previousHangul { return (detector.contextVerdict(core: parsed.core, hangul: true), false) }
        return (.english, true)
    }

    func handle(_ key: SessionKey) -> SessionAction {
        switch key {
        case let .character(ch, shift, time):
            token.append(ch)
            last = nil
            lastShiftedCharacterTime = shift ? time : nil
            return .pass
        case .backspace:
            if token.isEmpty {
                last = nil
                previousHangul = false
                pending = nil
            } else {
                token.removeLast()
            }
            lastShiftedCharacterTime = nil
            return .pass
        case .reset:
            reset()
            return .pass
        case let .enter(modifiers):
            let action = commit(.enter(modifiers), cycle: false)
            last = nil
            return action
        case let .tab(modifiers):
            let action = commit(.tab(modifiers), cycle: false)
            last = nil
            return action
        case let .move(keyCode, modifiers):
            let action = commit(.move(keyCode, modifiers), cycle: false)
            reset()
            return action
        case let .space(shift, time):
            let rollover = lastShiftedCharacterTime.map { time - $0 < Self.shiftRolloverInterval } ?? false
            lastShiftedCharacterTime = nil
            guard shift, !rollover else { return commit(.space, cycle: false) }
            if !token.isEmpty { return commit(.space, cycle: true) }
            if let last { return cycle(last) }
            return .pass
        }
    }

    private func commit(_ boundary: Boundary, cycle: Bool) -> SessionAction {
        guard !token.isEmpty else { return .pass }
        let typed = token
        let parsed = ParsedToken(typed)
        var (verdict, waits) = resolve(parsed)
        if cycle {
            verdict = detector.next(after: verdict, core: parsed.core)
            waits = false
        }

        // 기다리던 앞 단어는 이 단어가 한글이면 한글로 함께 바꾼다
        var old = typed
        var new = verdict.render(parsed)
        if let before = pending, verdict.language == .hangul {
            old = before.leading + before.core + before.trailing + " " + typed
            new = detector.contextVerdict(core: before.core, hangul: true).render(before) + " " + new
        }

        token = ""
        if case .space = boundary {
            last = Committed(token: parsed, verdict: verdict)
            previousHangul = verdict.language == .hangul
            pending = waits ? parsed : nil
        } else {
            last = nil
            previousHangul = false
            pending = nil
        }

        let (delete, insert) = Self.difference(from: old, to: new)
        if delete == 0, insert.isEmpty { return cycle ? .insert(" ") : .pass }
        switch boundary {
        case .space: return .rewrite(delete: delete, insert: insert + " ", then: nil)
        case let .enter(modifiers): return .rewrite(delete: delete, insert: insert, then: .enter(modifiers))
        case let .tab(modifiers): return .rewrite(delete: delete, insert: insert, then: .tab(modifiers))
        case let .move(keyCode, modifiers): return .rewrite(delete: delete, insert: insert, then: .move(keyCode, modifiers))
        }
    }

    /// 확정한 바로 뒤 Shift+Space: 다음 차례의 판정으로 바꾼다.
    private func cycle(_ committed: Committed) -> SessionAction {
        let next = detector.next(after: committed.verdict, core: committed.token.core)
        let (delete, insert) = Self.difference(
            from: committed.verdict.render(committed.token) + " ",
            to: next.render(committed.token) + " "
        )
        guard delete > 0 || !insert.isEmpty else { return .pass }
        last = Committed(token: committed.token, verdict: next)
        previousHangul = next.language == .hangul
        pending = nil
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
