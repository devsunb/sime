import Foundation

// MARK: - KeyCode Constants

enum KeyCode {
    static let enter: UInt16 = 0x24
    static let keypadEnter: UInt16 = 0x4C
    static let tab: UInt16 = 0x30
    static let space: UInt16 = 0x31
    static let backspace: UInt16 = 0x33
    static let forwardDelete: UInt16 = 0x75
    static let escape: UInt16 = 0x35
    static let home: UInt16 = 0x73
    static let end: UInt16 = 0x77
    static let pageUp: UInt16 = 0x74
    static let pageDown: UInt16 = 0x79
    static let leftArrow: UInt16 = 0x7B
    static let rightArrow: UInt16 = 0x7C
    static let downArrow: UInt16 = 0x7D
    static let upArrow: UInt16 = 0x7E
    static let f1: UInt16 = 0x7A
    static let f2: UInt16 = 0x78
    static let f3: UInt16 = 0x63
    static let f4: UInt16 = 0x76
    static let f5: UInt16 = 0x60
    static let f6: UInt16 = 0x61
    static let f7: UInt16 = 0x62
    static let f8: UInt16 = 0x64
    static let f9: UInt16 = 0x65
    static let f10: UInt16 = 0x6D
    static let f11: UInt16 = 0x67
    static let f12: UInt16 = 0x6F

    /// 한영 자동 모드에서 치던 단어를 확정한 뒤 다시 보내는 이동 키
    static let moveKeys: Set<UInt16> = [leftArrow, rightArrow, downArrow, upArrow, home, end, pageUp, pageDown]

    static let compositionKeys: Set<UInt16> = [
        escape, forwardDelete,
        leftArrow, rightArrow, downArrow, upArrow,
        home, end, pageUp, pageDown,
        f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12
    ]
}

extension SessionKey {
    /// 이벤트 탭에서 확정할 경계 키. Chromium은 조합 중인 글이 없으면 입력기가 먹은 키도 keydown으로 페이지에
    /// 넘겨, 입력기에서 확정하면 앱이 키를 먼저 받는다(Enter는 채팅을 보내고, Tab은 포커스를, 이동 키는 커서를
    /// 옮긴 뒤 바꾸기가 엉뚱한 자리를 지운다). 조합 키가 붙은 키는 앱이 먼저 가져가 입력기에 오지 않기도 한다.
    static func tapBoundary(keyCode: UInt16, modifiers: KeyModifiers) -> SessionKey? {
        switch keyCode {
        case KeyCode.enter, KeyCode.keypadEnter: return .enter(modifiers.subtracting([.function, .numericPad]))
        case KeyCode.tab where !modifiers.contains(.command): return .tab(modifiers.subtracting([.function, .numericPad]))
        case let code where KeyCode.moveKeys.contains(code): return .move(code, modifiers)
        default: return nil
        }
    }
}
