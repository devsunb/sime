import Carbon
import InputMethodKit
import notify

// MARK: - KeyCode Constants

private enum KeyCode {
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

// MARK: - SimeInputController

@objc(SimeInputController)
open class SimeInputController: IMKInputController {

    // MARK: - Constants

    private let asciiMap = "asdfhgzxcv\tbqweryt123465=97-80]ou[ip\tlj'k;\\,/nm.\t `"
    private let shiftAsciiMap = "ASDFHGZXCV\tBQWERYT!@#$^%+(&_*)}OU{IP\tLJ\"K:|<?NM>\t ~"
    private let keyUpDeltaThreshold: TimeInterval = 150

    // MARK: - Shared Event Tap

    private static var sharedEventTap: CFMachPort?
    private static var sharedRunLoopSource: CFRunLoopSource?
    private static weak var activeController: SimeInputController?
    private static var dropToken: Int32 = 0
    private static var holdToken: Int32 = 0
    private static var dropRegistered = false

    /// 앱 글에 들어가지 않는 명령 키(Vim normal mode의 gg, InsertEnter 앞의 i)를 받을 때 편집기가 보내는 Darwin 알림.
    /// 받으면 쌓인 단어를 버린다.
    static let dropNotification = "dev.sunb.inputmethod.sime.drop"
    /// 앱 글에 들어가는 명령(zsh 명령줄, : 명령줄)의 키를 받을 때 보내는 Darwin 알림. 받으면 쌓인 단어를 자동으로
    /// 바꾸지 않고 영문으로 두며, 바꾸기 키로는 바꿀 수 있다.
    static let holdNotification = "dev.sunb.inputmethod.sime.hold"

    // MARK: - Properties

    private var hangul = Hangul()
    private var keyDownEvents: [NSEvent] = []
    private var prevKeyUpTime: TimeInterval = Date().timeIntervalSince1970
    private var keyUpDelta: TimeInterval = 0
    private var keyUpMonitor: Any?

    private lazy var autoSwitch = AutoSwitchSession(detector: AutoSwitchDetector(lists: .builtin))
    private var rewriter: KeystrokeRewriter { KeystrokeRewriter.shared }

    /// 단어를 끝낸 키를 받았는데 앱 글에 친 단어가 덜 들어갔을 때(바쁜 Emacs) 붙잡아 둔 키와 그 뒤에 친 키.
    /// 이벤트 탭에서 붙잡은 키는 앱이 앞서 친 키를 입력기에 다 넘길 때까지(synced) 판정하지 않는다.
    private struct BoundaryWait {
        let key: SessionKey
        let original: KeystrokeRewriter.QueuedKey
        var sender: Any?
        var started: Date
        var synced: Bool
        let generation: Int
        var queued: [KeystrokeRewriter.QueuedKey] = []
    }

    private var boundaryWait: BoundaryWait?
    /// 마지막으로 입력기와 맞춘 뒤(켜질 때, 표시 키가 돌아오거나 기다림이 끝날 때) 이벤트 탭이 본 글자 키 수.
    /// 0이면 입력기가 판정할 단어가 없으므로 경계 키를 붙잡지 않는다. 입력 칸이 없는 창(Finder의 휴지통 비우기 확인 창)도
    /// 입력기를 켜지만 표시 키를 입력기에 넘기지 않아, 붙잡으면 Enter마다 boundarySyncLimit를 다 기다린다.
    private var tapTypedSinceSync = 0
    private var boundaryWaitGeneration = 0
    /// 앱 글을 다시 읽는 간격과, 덜 들어간 채로 기다리는 최대 시간
    static let boundaryWaitInterval: TimeInterval = 0.02
    static let boundaryWaitLimit: TimeInterval = 0.3
    /// 이벤트 탭의 경계 키를 붙잡고 표시 키가 입력기에 돌아오기를 기다리는 최대 시간
    static let boundarySyncLimit: TimeInterval = 1.0
    private lazy var previewPanel = PreviewPanel()
    /// 단어를 마지막으로 비운 원인과 그 뒤 받은 글자 키 수. 바꾸기 키가 바꿀 단어를 찾지 못한 까닭을 로그로 가른다.
    private var lastClear = (reason: "start", time: Date(), characters: 0)

    private var isAutoSwitch: Bool {
        OptHandler.shared.keyboardTag == KeyboardKind.autoSwitch.rawValue
    }

    // MARK: - Initialization

    override init!(server: IMKServer!, delegate: Any!, client inputClient: Any!) {
        super.init(server: server, delegate: delegate, client: inputClient)
        setupNotificationObservers()
        setupKeyUpMonitorIfNeeded()
        SimeInputController.setupSharedEventTap()
        SimeInputController.setupDropNotification()
    }

    private static func setupDropNotification() {
        guard !dropRegistered else { return }
        dropRegistered = true
        let status = notify_register_dispatch(dropNotification, &dropToken, .main) { _ in
            guard let controller = SimeInputController.activeController else { return }
            let pending = controller.autoSwitch.token.count
            controller.autoSwitch.handle(.reset)
            controller.noteClear("drop")
            controller.previewPanel.hide()
            Log.shared.debug("[AutoSwitch] drop by notification")
            // 친 글자를 버린 알림만 세어, 변환이 멈출 때 알림이 단어를 지웠는지 디버그 없이 가른다
            if pending > 0 {
                let client = controller.client()?.bundleIdentifier() ?? "nil"
                Log.shared.info("[AutoSwitch] drop discarded chars=\(pending) client=\(client)")
            }
        }
        if status != 0 { Log.shared.error("[AutoSwitch] drop notification register failed: \(status)") }
        let holdStatus = notify_register_dispatch(holdNotification, &holdToken, .main) { _ in
            guard let controller = SimeInputController.activeController else { return }
            controller.autoSwitch.holdEnglish()
            controller.previewPanel.hide()
            Log.shared.debug("[AutoSwitch] hold by notification")
        }
        if holdStatus != 0 { Log.shared.error("[AutoSwitch] hold notification register failed: \(holdStatus)") }
    }

    deinit {
        removeKeyUpMonitor()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Setup

    private func setupNotificationObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardDidChange(_:)),
            name: .keyboardDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(processOnKeyUpDidChange(_:)),
            name: .processOnKeyUpDidChange,
            object: nil
        )
    }

    private func setupKeyUpMonitorIfNeeded() {
        if OptHandler.shared.processOnKeyUp != 0 {
            setupKeyUpMonitor(prompt: true)
        }
    }

    private func setupKeyUpMonitor(prompt: Bool) {
        guard keyUpMonitor == nil else { return }

        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        guard AXIsProcessTrustedWithOptions(options) else {
            Log.shared.error("[Input] keyUp 모니터 권한 없음")
            return
        }

        keyUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyUp) { [weak self] event in
            self?.handleKeyUp(event)
        }
    }

    private func removeKeyUpMonitor() {
        guard let monitor = keyUpMonitor else { return }
        NSEvent.removeMonitor(monitor)
        keyUpMonitor = nil
    }

    private static func setupSharedEventTap() {
        guard sharedEventTap == nil else { return }

        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        guard AXIsProcessTrustedWithOptions(options) else {
            Log.shared.error("[Input] CGEventTap 권한 없음")
            return
        }

        let eventMask: CGEventMask = (1 << CGEventType.keyDown.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: { _, type, event, _ -> Unmanaged<CGEvent>? in
                // 처리가 늦거나 사용자 입력으로 탭이 꺼지면 다시 켠다
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    Log.shared.error("[Input] CGEventTap 꺼짐(\(type.rawValue)), 다시 켬")
                    if let tap = SimeInputController.sharedEventTap { CGEvent.tapEnable(tap: tap, enable: true) }
                    return Unmanaged.passUnretained(event)
                }
                let swallow = SimeInputController.activeController?.handleEventTapKeyDown(event) ?? false
                return swallow ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: nil
        ) else {
            Log.shared.error("[Input] CGEventTap 생성 실패")
            return
        }

        sharedEventTap = tap
        sharedRunLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)

        if let source = sharedRunLoopSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
        }
    }

    /// 이벤트 탭에서 본 keyDown. 앱에 보내지 않고 먹을 때 true를 돌려준다.
    private func handleEventTapKeyDown(_ event: CGEvent) -> Bool {
        let mark = event.getIntegerValueField(.eventSourceUserData)
        if mark == KeystrokeRewriter.marker || mark == KeystrokeRewriter.passMarker { return false }
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags
        if isAutoSwitch, Self.isTyping(keyCode: keyCode, flags: flags) { tapTypedSinceSync += 1 }
        if isAutoSwitch, boundaryWait != nil {
            boundaryWait?.queued.append(KeystrokeRewriter.QueuedKey(keyCode: CGKeyCode(keyCode), flags: flags))
            return true
        }

        if isAutoSwitch {
            let modified = flags.contains(.maskCommand) || flags.contains(.maskAlternate) || flags.contains(.maskControl)
            // 경계 키 가운데 Enter, Tab, Cmd/Opt/Ctrl+이동 키는 앱에 닿기 전에 여기서 확정하고, 바꿀 때는 키를
            // 붙잡았다가 다시 보낸다. Chromium은 조합 중인 글이 없으면 입력기가 먹은 키도 keydown으로 페이지에 넘겨,
            // keydown에서 Enter를 받는 채팅은 바꾸기 전 글을 먼저 보내고 Tab은 포커스를 먼저 옮긴다.
            // 조합 키가 붙은 키는 앱이 먼저 가져가 handle에 오지 않을 수도 있다(Emacs의 M-RET).
            let modifiers = Self.modifiers(flags)
            let key: SessionKey?
            switch keyCode {
            case KeyCode.enter, KeyCode.keypadEnter: key = .enter(modifiers.subtracting([.function, .numericPad]))
            case KeyCode.tab where !modifiers.contains(.command): key = .tab(modifiers.subtracting([.function, .numericPad]))
            case let code where modified && KeyCode.moveKeys.contains(code): key = .move(code, modifiers)
            default: key = nil
            }
            // 탭은 앱보다 먼저 키를 본다. 앱이 바쁘면 앞서 친 글자가 아직 입력기에 오지 않았으므로, 키를 붙잡고
            // 표시 키를 보내 그 키가 입력기에 돌아온 뒤(앞 글자를 다 받은 뒤) 판정한다.
            if let key, tapTypedSinceSync > 0, !rewriter.isBusy, !IsSecureEventInputEnabled() {
                Log.shared.debug("[AutoSwitch] tap boundary key=\(keyCode) held controller=\(ObjectIdentifier(self).hashValue) front=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil")")
                startBoundaryWait(key, original: KeystrokeRewriter.QueuedKey(keyCode: CGKeyCode(keyCode), flags: flags),
                                  sender: client(), synced: false)
                previewPanel.hide()
                return true
            }
            handleAutoSwitchTap(keyCode: keyCode, modified: modified)
            return false
        }

        // Escape, 방향키, Home/End, Page Up/Down, Function 키: modifier 무관하게 항상 Composition
        if KeyCode.compositionKeys.contains(keyCode) {
            commitComposition(client())
            return false
        }

        // Cmd/Ctrl/Opt 조합: 모든 키에 대해 Composition
        if flags.contains(.maskCommand) || flags.contains(.maskAlternate) || flags.contains(.maskControl) {
            commitComposition(client())
        }
        return false
    }

    /// 입력기가 단어로 받을 수 있는 키인지. 조합 키가 붙은 키, 경계 키, 이동 키, 확정 키는 단어를 만들지 않는다.
    private static func isTyping(keyCode: UInt16, flags: CGEventFlags) -> Bool {
        if flags.contains(.maskCommand) || flags.contains(.maskAlternate) || flags.contains(.maskControl) { return false }
        if keyCode == KeyCode.enter || keyCode == KeyCode.keypadEnter || keyCode == KeyCode.tab { return false }
        return !KeyCode.moveKeys.contains(keyCode) && !KeyCode.compositionKeys.contains(keyCode)
    }

    /// 입력기가 앞서 친 키를 다 받은 때. 기다리는 동안 붙잡은 글자 키는 판정 뒤에 다시 보내므로 아직 입력기에 오지 않았다.
    private func noteSynced(_ wait: BoundaryWait) {
        tapTypedSinceSync = wait.queued.filter { Self.isTyping(keyCode: UInt16($0.keyCode), flags: $0.flags) }.count
    }

    private static func modifiers(_ flags: CGEventFlags) -> KeyModifiers {
        var modifiers: KeyModifiers = []
        if flags.contains(.maskShift) { modifiers.insert(.shift) }
        if flags.contains(.maskAlternate) { modifiers.insert(.option) }
        if flags.contains(.maskControl) { modifiers.insert(.control) }
        if flags.contains(.maskCommand) { modifiers.insert(.command) }
        if flags.contains(.maskSecondaryFn) { modifiers.insert(.function) }
        if flags.contains(.maskNumericPad) { modifiers.insert(.numericPad) }
        return modifiers
    }

    private func handleAutoSwitchTap(keyCode: UInt16, modified: Bool) {
        // 앱 메뉴가 먼저 가져가 handle에 오지 않는 단축키도 커서를 옮길 수 있으므로 토큰을 버린다
        // Enter, Tab, 이동 키는 경계로 다룬다. Enter, Tab, 조합 키가 붙은 이동 키는 위에서, 나머지는 handle에서 확정한다
        let boundary = keyCode == KeyCode.enter || keyCode == KeyCode.keypadEnter || keyCode == KeyCode.tab
            || KeyCode.moveKeys.contains(keyCode)
        if !rewriter.isBusy, !boundary, KeyCode.compositionKeys.contains(keyCode) || modified {
            resetAutoSwitch("tap key=\(keyCode)")
        }
    }

    // MARK: - Notification Handlers

    @objc private func keyboardDidChange(_ notification: Notification) {
        guard let tag = notification.userInfo?["tag"] as? Int else { return }
        resetAutoSwitch("keyboard")
        hangul.flush()
        hangul.stop()
        hangul.start(tag)
        if tag == KeyboardKind.autoSwitch.rawValue { configureAutoSwitch(client()) }
    }

    @objc private func processOnKeyUpDidChange(_ notification: Notification) {
        guard let enabled = notification.userInfo?["enabled"] as? Bool else { return }
        if enabled {
            setupKeyUpMonitor(prompt: true)
        } else {
            removeKeyUpMonitor()
        }
    }

    // MARK: - IMKInputController Overrides

    override open func activateServer(_ sender: Any!) {
        Log.shared.debug("[Input] activateServer controller=\(ObjectIdentifier(self).hashValue)")
        super.activateServer(sender)
        SimeInputController.activeController = self
        tapTypedSinceSync = 0
        hangul = Hangul()
        hangul.start(OptHandler.shared.keyboardTag)
        if isAutoSwitch { configureAutoSwitch(sender) }
    }

    override open func deactivateServer(_ sender: Any!) {
        super.deactivateServer(sender)
        flushBoundaryWait("deactivate")
        // 입력기가 꺼진 곳(입력 칸이 없는 창, 앱 전환 화면)에서는 표시 키가 입력기에 돌아오지 않는다. 남겨 두면
        // 이벤트 탭이 Enter를 붙잡고 1초를 기다린다. 다른 앱의 입력기가 먼저 켜졌으면 그 자리는 두고 간다.
        if SimeInputController.activeController === self { SimeInputController.activeController = nil }
        rewriter.detach()
        resetAutoSwitch("deactivate")
        hangul.flush()
        updateDisplay(sender)
        hangul.stop()
        Log.shared.debug("[Input] deactivateServer controller=\(ObjectIdentifier(self).hashValue)")
    }

    override open func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        if isAutoSwitch { return handleAutoSwitch(event, sender) }
        switch event.type {
        case .keyDown:
            let eaten = handleKeyDown(event, sender)
            if !eaten { commitComposition(sender) }
            return eaten
        case .leftMouseDown, .leftMouseUp, .leftMouseDragged,
             .rightMouseDown, .rightMouseUp, .rightMouseDragged:
            commitComposition(sender)
            return false
        default:
            return false
        }
    }

    override open func commitComposition(_ sender: Any!) {
        if isAutoSwitch {
            if boundaryWait != nil { flushBoundaryWait("commitComposition") }
            if !rewriter.isBusy { resetAutoSwitch("commitComposition") }
            return
        }
        hangul.flush()
        updateDisplay(sender)
    }

    override open func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask(arrayLiteral:
            .keyDown,
            .leftMouseUp, .rightMouseUp, .leftMouseDown, .rightMouseDown,
            .leftMouseDragged, .rightMouseDragged,
            .appKitDefined, .applicationDefined, .systemDefined
        ).rawValue)
    }

    override open func mouseDown(
        onCharacterIndex index: Int,
        coordinate point: NSPoint,
        withModifier flags: Int,
        continueTracking keepTracking: UnsafeMutablePointer<ObjCBool>!,
        client sender: Any!
    ) -> Bool {
        commitComposition(sender)
        return false
    }

    /// 입력 메뉴에서 한영 자동 모드와 두벌식을 고른다. 타자 연습처럼 조합하며 쳐야 하는 곳에서 두벌식으로 바꾼다.
    override open func menu() -> NSMenu! {
        let menu = NSMenu()
        let current = OptHandler.shared.keyboardTag
        let items: [(String, Selector, Int)] = [
            ("한영 자동", #selector(selectAutoSwitch(_:)), KeyboardKind.autoSwitch.rawValue),
            ("두벌식", #selector(selectDubeol(_:)), KeyboardKind.dubeol.rawValue),
        ]
        for (title, action, tag) in items {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.state = current == tag ? .on : .off
            menu.addItem(item)
        }
        return menu
    }

    @objc private func selectAutoSwitch(_ sender: Any?) {
        OptHandler.shared.setKeyboard(KeyboardKind.autoSwitch.rawValue)
    }

    @objc private func selectDubeol(_ sender: Any?) {
        OptHandler.shared.setKeyboard(KeyboardKind.dubeol.rawValue)
    }

    // MARK: - Key Event Handling

    private func handleKeyDown(_ event: NSEvent, _ client: Any!) -> Bool {
        let keyCode = event.keyCode
        let flags = event.modifierFlags

        if flags.contains(.command) || flags.contains(.option) || flags.contains(.control) {
            Log.shared.debug("[Input] modifier key: \(keyCode)")
            flushKeyDownEvents()
            return false
        }

        if keyCode == KeyCode.enter || keyCode == KeyCode.keypadEnter || keyCode == KeyCode.tab {
            Log.shared.debug("[Input] enter/tab")
            flushKeyDownEvents()
            hangul.flush()
            updateDisplay(client)
            return false
        }

        if keyCode == KeyCode.backspace {
            Log.shared.debug("[Input] backspace")
            flushKeyDownEvents()
            let remain = hangul.backspace()
            if remain { updateDisplay(client, backspace: true) }
            return remain
        }

        guard let ascii = toAscii(keyCode, flags) else {
            Log.shared.debug("[Input] bypass keyCode=\(keyCode)")
            flushKeyDownEvents()
            hangul.flush()
            updateDisplay(client)
            return false
        }

        if OptHandler.shared.processOnKeyUp == 1 {
            if !hangul.isHangul(ascii) {
                let extra = hangul.additional(ascii) ?? ascii
                Log.shared.debug("[Input] non-hangul '\(ascii)' → '\(extra)'")
                flushKeyDownEvents()
                hangul.flush()
                updateDisplay(client, additional: extra)
                return true
            }

            if event.isARepeat { return true }
            keyDownEvents.append(event)
            Log.shared.debug("[Input] keyDown queued '\(ascii)'")
            return true
        }

        Log.shared.debug("[Input] process '\(ascii)'")
        process(client, ascii)
        return true
    }

    private func handleKeyUp(_ event: NSEvent) {
        let keyCode = event.keyCode
        guard let keyDownEvent = getKeyDownEvent(keyCode) else {
            return
        }
        let flags = keyDownEvent.event.modifierFlags
        guard let client = self.client() else {
            return
        }

        updateKeyUpDelta()

        if keyUpDelta > keyUpDeltaThreshold {
            let asciis = keyDownEvents.compactMap { toAscii($0.keyCode, $0.modifierFlags) }
            if hangul.processAbbreviation(asciis.sorted().joined()) {
                keyDownEvents.removeAll()
                updateDisplay(client)
                return
            }
        }

        keyDownEvents.remove(at: keyDownEvent.index)

        guard let ascii = toAscii(keyCode, flags) else {
            return
        }
        process(client, ascii)
    }

    // MARK: - Auto Switch

    private func configureAutoSwitch(_ sender: Any!) {
        let client = sender as? IMKTextInput
        UserWordFiles.shared.refresh(force: true)
        autoSwitch.detector.lists = AutoSwitchLists.current()
        autoSwitch.learnKorean = { [weak self] keys in
            guard UserWordFiles.shared.learn(keys) else { return }
            Log.shared.info("[Stats] learn")
            self?.autoSwitch.detector.lists = AutoSwitchLists.current()
        }
        autoSwitch.reset()
        let bundle = client?.bundleIdentifier()
        autoSwitch.holdsFirstWord = bundle.map(OptHandler.shared.firstWordEnglishApps.contains) ?? false
        noteClear("activate")
        Log.shared.debug("[AutoSwitch] activate client=\(bundle ?? "nil") firstWord=\(autoSwitch.holdsFirstWord)")
    }

    private func noteClear(_ reason: String) {
        lastClear = (reason, Date(), 0)
    }

    private func resetAutoSwitch(_ reason: String) {
        noteClear(reason)
        autoSwitch.reset()
        previewPanel.hide()
    }

    private func handleAutoSwitch(_ event: NSEvent, _ sender: Any!) -> Bool {
        if let consumed = rewriter.intercept(event, client: sender as? IMKTextInput) { return consumed }
        // 입력기에 온 이벤트에서는 Sime이 붙인 표시를 읽을 수 없어 키 코드로 가른다(바꾸기의 표시 키 F20과 같다)
        if event.type == .keyDown, rewriter.takePassThrough(CGKeyCode(event.keyCode)) { return false }
        if event.type == .keyDown, CGKeyCode(event.keyCode) == KeystrokeRewriter.syncKeyCode {
            // 탭에서 붙잡은 경계 키의 표시 키. 앱이 앞서 친 키를 모두 넘겼으니 이제 판정한다
            if var wait = boundaryWait, !wait.synced {
                wait.synced = true
                wait.sender = sender
                wait.started = Date()
                boundaryWait = wait
                noteSynced(wait)
                Log.shared.debug("[AutoSwitch] 경계 키 표시 키가 돌아옴")
                pollBoundaryWait()
            }
            return true
        }
        if let wait = boundaryWait, wait.synced {
            guard event.type == .keyDown else {
                flushBoundaryWait("event")
                return false
            }
            let flags = KeystrokeRewriter.flags(event.modifierFlags)
            boundaryWait?.queued.append(KeystrokeRewriter.QueuedKey(keyCode: CGKeyCode(event.keyCode), flags: flags))
            return true
        }
        // 비밀번호 입력 중에는 토큰을 기록하지도, 미리 보이지도, 바꾸지도 않는다
        if IsSecureEventInputEnabled() {
            resetAutoSwitch("secure")
            return false
        }
        guard event.type == .keyDown else {
            resetAutoSwitch("event")
            return false
        }
        let key = sessionKey(for: event)
        autoSwitch.shiftSpaceFlips = OptHandler.shared.shiftSpaceFlipEnabled
        if key.isBoundary {
            prepareBoundary(sender)
            // 탭에서 붙잡은 키가 있으면 그보다 앞서 친 경계 키다. 기다림을 겹치지 않고 바로 판정한다
            if boundaryWait == nil, autoSwitch.documentLags {
                let flags = KeystrokeRewriter.flags(event.modifierFlags)
                startBoundaryWait(key, original: KeystrokeRewriter.QueuedKey(keyCode: CGKeyCode(event.keyCode), flags: flags),
                                  sender: sender, synced: true)
                previewPanel.hide()
                return true
            }
        }
        let action = autoSwitch.handle(key)
        if case .rewrite = action { Log.shared.info(key == .flip ? "[Stats] flip" : "[Stats] auto") }
        if key == .flip, action == .consume {
            Log.shared.info("[Stats] flip-none")
            let client = (sender as? IMKTextInput)?.bundleIdentifier() ?? "nil"
            let ago = Int(Date().timeIntervalSince(lastClear.time) * 1000)
            Log.shared.info("[AutoSwitch] flip-none client=\(client) cleared=\(lastClear.reason) \(ago)ms ago chars=\(lastClear.characters)")
        }
        switch key {
        case .character: lastClear.characters += 1
        case .reset: noteClear("reset key=\(event.keyCode)")
        case .enter, .tab, .move: noteClear("boundary key=\(event.keyCode)")
        default: break
        }
        if case .character = key {} else {
            Log.shared.debug("[AutoSwitch] key=\(event.keyCode) repeat=\(event.isARepeat) token=\(autoSwitch.token.count)")
        }
        if case .character = key, event.isARepeat {
            Log.shared.debug("[AutoSwitch] repeat key=\(event.keyCode) token=\(autoSwitch.token.count)")
        }
        let consumed = perform(action, sender)
        if case .character = key { holdFirstWord(sender) }
        updatePreview(sender)
        return consumed
    }

    /// 경계 키를 먹고 판정을 미룬다. synced가 false면(이벤트 탭) 표시 키를 보내 입력기에 돌아오기를 기다리고,
    /// 그 뒤나 synced가 true일 때(입력기 경로) 앱 글에 친 단어가 다 들어오거나 시간이 다 될 때까지 다시 읽는다.
    /// 그동안 친 키는 붙잡았다가 판정 뒤 차례대로 다시 보낸다.
    private func startBoundaryWait(_ key: SessionKey, original: KeystrokeRewriter.QueuedKey, sender: Any?, synced: Bool) {
        boundaryWaitGeneration += 1
        let generation = boundaryWaitGeneration
        boundaryWait = BoundaryWait(key: key, original: original, sender: sender, started: Date(), synced: synced,
                                    generation: generation)
        autoSwitch.documentTail = nil
        if synced {
            Log.shared.info("[Stats] wait")
            scheduleBoundaryWait()
            return
        }
        rewriter.postSync()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.boundarySyncLimit) { [weak self] in
            // 앞서 붙잡았다 판정을 마친 키의 타이머가 새로 붙잡은 키를 끝내지 않게 세대를 본다
            guard let self, var wait = self.boundaryWait, !wait.synced, wait.generation == generation else { return }
            // 표시 키를 돌려주지 않는 창을 찾도록 앱을 남긴다. 친 글은 남기지 않는다.
            let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil"
            Log.shared.info("[Stats] sync-timeout key=\(wait.original.keyCode) front=\(front)")
            wait.synced = true
            wait.started = Date()
            self.boundaryWait = wait
            self.noteSynced(wait)
            self.pollBoundaryWait()
        }
    }

    private func scheduleBoundaryWait() {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.boundaryWaitInterval) { [weak self] in
            self?.pollBoundaryWait()
        }
    }

    private func pollBoundaryWait() {
        guard let wait = boundaryWait, wait.synced else { return }
        if UserWordFiles.shared.refresh() { autoSwitch.detector.lists = AutoSwitchLists.current() }
        holdFirstWord(wait.sender)
        prepareDocument(wait.sender)
        let waited = Date().timeIntervalSince(wait.started)
        if autoSwitch.documentLags, waited < Self.boundaryWaitLimit {
            autoSwitch.documentTail = nil
            scheduleBoundaryWait()
            return
        }
        boundaryWait = nil
        let caughtUp = !autoSwitch.documentLags
        Log.shared.debug("[AutoSwitch] 경계 키 판정 waited=\(Int(waited * 1000))ms caughtUp=\(caughtUp)")
        if !caughtUp { Log.shared.info("[Stats] wait-timeout") }
        let action = autoSwitch.handle(wait.key)
        if case .rewrite = action { Log.shared.info(wait.key == .flip ? "[Stats] flip" : "[Stats] auto") }
        noteClear("waited boundary key=\(wait.original.keyCode)")
        switch action {
        case let .rewrite(delete, insert, then):
            guard let client = wait.sender as? IMKTextInput else {
                Log.shared.error("[AutoSwitch] 클라이언트가 없어 바꾸지 못함")
                rewriter.passThrough(wait.original)
                rewriter.replay(wait.queued)
                return
            }
            rewriter.start(deleteCount: delete, text: insert, then: then, client: client, queued: wait.queued)
        case let .insert(text):
            (wait.sender as? IMKTextInput)?.insertText(text, replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
            rewriter.replay(wait.queued)
        case .consume:
            rewriter.replay(wait.queued)
        case .pass:
            rewriter.passThrough(wait.original)
            rewriter.replay(wait.queued)
        }
    }

    /// 기다리는 중에 입력기가 꺼지거나 키가 아닌 이벤트가 오면 판정하지 않고 붙잡은 키를 그대로 보낸다.
    private func flushBoundaryWait(_ reason: String) {
        guard let wait = boundaryWait else { return }
        boundaryWait = nil
        Log.shared.info("[AutoSwitch] 경계 키 기다리기를 멈춤 reason=\(reason)")
        resetAutoSwitch("wait \(reason)")
        rewriter.passThrough(wait.original)
        rewriter.replay(wait.queued)
    }

    /// 경계 키를 판정하기 전에 바뀐 단어 파일을 다시 읽고, 커서 앞 글과 첫 단어인지를 세션에 넣는다.
    private func prepareBoundary(_ sender: Any?) {
        if UserWordFiles.shared.refresh() { autoSwitch.detector.lists = AutoSwitchLists.current() }
        prepareDocument(sender)
        holdFirstWord(sender)
    }

    /// 커서 앞 글, 커서 위치, 커서 바로 뒤 글자를 세션에 넣는다. 위치와 뒤 글자는 끊긴 뒤 이어 친 단어를 앞 영문과
    /// 합칠지 정할 때 쓴다.
    private func prepareDocument(_ sender: Any?) {
        autoSwitch.documentTail = documentTail(sender)
        (autoSwitch.documentCursor, autoSwitch.documentNext) = cursorContext(sender)
    }

    /// 커서 위치(UTF-16)와 커서 바로 뒤 글자. 앱이 알려 주지 않으면 nil이다.
    private func cursorContext(_ sender: Any?) -> (Int?, Character?) {
        guard let client = sender as? IMKTextInput else { return (nil, nil) }
        let selection = client.selectedRange()
        guard selection.location != NSNotFound, selection.length == 0 else { return (nil, nil) }
        let next = client.attributedSubstring(from: NSRange(location: selection.location, length: 1))?.string.first
        return (selection.location, next)
    }

    /// 첫 단어를 명령으로 받는 앱에서, 입력 칸 맨 앞의 단어를 영문으로 둔다. 앱이 커서 위치를 알려 줘야 한다.
    private func holdFirstWord(_ sender: Any?) {
        guard autoSwitch.holdsFirstWord, let client = sender as? IMKTextInput else { return }
        let selection = client.selectedRange()
        guard selection.location != NSNotFound else { return }
        autoSwitch.holdIfFirstWord(cursor: selection.location)
    }

    private func sessionKey(for event: NSEvent) -> SessionKey {
        let flags = event.modifierFlags
        var modifiers: KeyModifiers = []
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.function) { modifiers.insert(.function) }
        if flags.contains(.numericPad) { modifiers.insert(.numericPad) }
        let plain = !flags.contains(.command) && !flags.contains(.option) && !flags.contains(.control)
        switch event.keyCode {
        case let code where Int(code) == OptHandler.shared.flipKeyCode && plain && !flags.contains(.shift): return .flip
        case let code where KeyCode.moveKeys.contains(code): return .move(code, modifiers)
        case KeyCode.enter, KeyCode.keypadEnter: return .enter(modifiers.subtracting([.function, .numericPad]))
        case KeyCode.tab where !modifiers.contains(.command): return .tab(modifiers.subtracting([.function, .numericPad]))
        default: break
        }
        if flags.contains(.command) || flags.contains(.option) || flags.contains(.control) { return .reset }
        let shift = flags.contains(.shift)
        switch event.keyCode {
        case KeyCode.backspace: return .backspace
        case KeyCode.space: return .space(shift: shift, time: event.timestamp)
        default: break
        }
        guard !KeyCode.compositionKeys.contains(event.keyCode),
              let ascii = toAscii(event.keyCode, flags), ascii.count == 1, let ch = ascii.first,
              ch != "\t", ch != " " else { return .reset }
        // Espanso처럼 다른 프로그램이 글을 키 이벤트로 넣으면 키 코드와 글자가 다르다. 그 글은 단어로 보지 않는다.
        if let characters = event.characters, characters.lowercased() != ascii.lowercased() {
            Log.shared.debug("[AutoSwitch] 키 코드와 글자가 다른 입력, 단어를 버림")
            return .reset
        }
        return .character(ch, shift: shift, time: event.timestamp)
    }

    /// 커서 앞 글(세션이 바라는 길이, UTF-16). 앱이 선택 범위나 글을 알려 주지 않으면 nil이고, 세션은 친 키가
    /// 모두 앱 글에 들어갔다고 본다. 알려 주는 앱에서는 Vim 명령 키처럼 글로 들어가지 않은 키를 가려낸다.
    private func documentTail(_ sender: Any?) -> String? {
        let length = autoSwitch.tailLength
        guard length > 0, let client = sender as? IMKTextInput else { return nil }
        let selection = client.selectedRange()
        guard selection.location != NSNotFound, selection.length == 0 else {
            Log.shared.debug("[AutoSwitch] tail=unknown selection")
            return nil
        }
        if AutoSwitchSession.isRelayField(cursor: selection.location, requested: length) {
            Log.shared.debug("[AutoSwitch] tail=unknown relay")
            return nil
        }
        let start = max(0, selection.location - length)
        let range = NSRange(location: start, length: selection.location - start)
        guard range.length > 0, let text = client.attributedSubstring(from: range)?.string,
              text.utf16.count == range.length else {
            Log.shared.debug("[AutoSwitch] tail=unknown text")
            return nil
        }
        if AutoSwitchSession.isPlaceholder(text) {
            Log.shared.debug("[AutoSwitch] tail=unknown placeholder")
            return nil
        }
        Log.shared.debug("[AutoSwitch] tail=known location=\(selection.location) length=\(range.length)")
        return text
    }

    private func perform(_ action: SessionAction, _ sender: Any!) -> Bool {
        switch action {
        case .pass:
            return false
        case .consume:
            return true
        case let .insert(text):
            guard let client = sender as? IMKTextInput else {
                Log.shared.error("[AutoSwitch] 클라이언트가 없어 글을 넣지 못함")
                return false
            }
            client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
            return true
        case let .rewrite(delete, insert, then):
            guard let client = sender as? IMKTextInput else {
                Log.shared.error("[AutoSwitch] 클라이언트가 없어 바꾸지 못함")
                return false
            }
            Log.shared.debug("[AutoSwitch] rewrite delete=\(delete) insert=\(insert.count)")
            rewriter.start(deleteCount: delete, text: insert, then: then, client: client)
            return true
        }
    }

    private func updatePreview(_ sender: Any!) {
        guard OptHandler.shared.previewEnabled, !rewriter.isBusy, let client = sender as? IMKTextInput else {
            previewPanel.hide()
            return
        }
        let (cursor, next) = cursorContext(sender)
        guard let preview = autoSwitch.preview(tail: documentTail(sender), cursor: cursor, next: next) else {
            previewPanel.hide()
            return
        }
        previewPanel.show(text: preview, client: client)
    }

    // MARK: - Helper Methods

    private func toAscii(_ keyCode: UInt16, _ flags: NSEvent.ModifierFlags) -> String? {
        guard keyCode < asciiMap.count else { return nil }
        let index = asciiMap.index(asciiMap.startIndex, offsetBy: Int(keyCode))
        return flags.contains(.shift) ? String(shiftAsciiMap[index]) : String(asciiMap[index])
    }

    private func process(_ client: Any!, _ ascii: String) {
        if hangul.process(ascii) {
            updateDisplay(client)
        } else {
            let extra = hangul.additional(ascii) ?? ascii
            Log.shared.debug("[Input] non-hangul '\(ascii)' → '\(extra)'")
            hangul.flush()
            updateDisplay(client, additional: extra)
        }
    }

    private func getKeyDownEvent(_ keyCode: UInt16) -> (index: Int, event: NSEvent)? {
        for (index, event) in keyDownEvents.enumerated() {
            if event.keyCode == keyCode { return (index, event) }
        }
        return nil
    }

    private func flushKeyDownEvents() {
        for event in keyDownEvents { handleKeyUp(event) }
        keyDownEvents.removeAll()
    }

    private func updateKeyUpDelta() {
        let now = Date().timeIntervalSince1970
        keyUpDelta = (now - prevKeyUpTime) * 1000
        prevKeyUpTime = now
    }

    private func updateDisplay(_ client: Any!, backspace: Bool = false, additional: String = "") {
        let committedArray = hangul.consumeCommit()
        let preeditingArray = hangul.consumePreedit()
        guard let display = client as? IMKTextInput else { return }

        let committed = String(utf16CodeUnits: committedArray, count: committedArray.count) + additional
        let preediting = String(utf16CodeUnits: preeditingArray, count: preeditingArray.count)

        if !committed.isEmpty || !preediting.isEmpty {
            Log.shared.debug("[Input] commit='\(committed)' preedit='\(preediting)'")
        }

        if !committed.isEmpty {
            display.insertText(committed, replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
        }

        if !preediting.isEmpty || backspace {
            // plain string을 넘기면 IMKit이 "선택된 절"(kTSMHiliteSelectedConvertedText)
            // 스타일로 포장하면서 클라이언트에 도착하는 selectedRange를 preedit 전체
            // (0, length)로 덮어씀. 그러면 Chromium 웹에디터(ProseMirror 등)가 커밋 시
            // DOM diff를 잘못 앵커해서 커서가 튐. kTSMHiliteRawText 스타일의 attributed
            // string을 직접 만들어 넘기면 selectionRange가 그대로 전달됨
            let markedRange = NSRange(location: 0, length: preediting.utf16.count)
            let marked = NSMutableAttributedString(string: preediting)
            if let attrs = mark(forStyle: kTSMHiliteRawText, at: markedRange) as? [NSAttributedString.Key: Any] {
                marked.setAttributes(attrs, range: markedRange)
            }
            display.setMarkedText(
                marked,
                selectionRange: NSRange(location: preediting.utf16.count, length: 0),
                replacementRange: NSRange(location: NSNotFound, length: 0)
            )
        }
    }
}
