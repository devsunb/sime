import Carbon
import InputMethodKit
import notify

@objc(SimeInputController)
open class SimeInputController: IMKInputController {

    private let asciiMap = "asdfhgzxcv\tbqweryt123465=97-80]ou[ip\tlj'k;\\,/nm.\t `"
    private let shiftAsciiMap = "ASDFHGZXCV\tBQWERYT!@#$^%+(&_*)}OU{IP\tLJ\"K:|<?NM>\t ~"
    private let keyUpDeltaThreshold: TimeInterval = 150

    private static var sharedEventTap: CFMachPort?
    private static var sharedRunLoopSource: CFRunLoopSource?
    private static let activation = ActivationStack<SimeInputController>()
    private static var activeController: SimeInputController? { activation.current }
    private static var dropToken: Int32 = 0
    private static var holdToken: Int32 = 0
    private static var shellHoldToken: Int32 = 0
    private static var typeaheadToken: Int32 = 0
    private static var typeahead = Typeahead()
    private static var dropRegistered = false
    private static var loggedSecureInput: String?
    private static var secureInputCheck: DispatchWorkItem?
    private static var secureInputCheckedAt = Date.distantPast
    private static let secureNoticePanel = PreviewPanel()

    static let dropNotification = "dev.sunb.inputmethod.sime.drop"
    static let holdNotification = "dev.sunb.inputmethod.sime.hold"
    static let shellHoldNotification = "dev.sunb.inputmethod.sime.shellhold"
    static let typeaheadNotification = "dev.sunb.inputmethod.sime.typeahead"

    private var hangul = Hangul()
    private var keyDownEvents: [NSEvent] = []
    private var prevKeyUpTime: TimeInterval = Date().timeIntervalSince1970
    private var keyUpDelta: TimeInterval = 0
    private var keyUpMonitor: Any?

    private lazy var autoSwitch = AutoSwitchSession(detector: AutoSwitchDetector(lists: .builtin))
    private var rewriter: KeystrokeRewriter { KeystrokeRewriter.shared }

    private lazy var boundary: BoundaryWaiter = makeBoundaryWaiter()
    private lazy var previewPanel = PreviewPanel()
    private var lastClear = (reason: "start", time: Date(), characters: 0)

    private var isAutoSwitch: Bool {
        OptHandler.shared.keyboardTag == KeyboardKind.autoSwitch.rawValue
    }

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
            if pending > 0 {
                let client = controller.client()?.bundleIdentifier() ?? "nil"
                Log.shared.info("[AutoSwitch] drop discarded chars=\(pending) client=\(client)")
            }
        }
        if status != 0 { Log.shared.error("[AutoSwitch] drop notification register failed: \(status)") }
        let holdStatus = notify_register_dispatch(holdNotification, &holdToken, .main) { _ in
            SimeInputController.activeController?.holdByNotification()
        }
        if holdStatus != 0 { Log.shared.error("[AutoSwitch] hold notification register failed: \(holdStatus)") }
        let shellHoldStatus = notify_register_dispatch(shellHoldNotification, &shellHoldToken, .main) { token in
            var pid: UInt64 = 0
            guard notify_get_state(token, &pid) == 0, let shell = pid_t(exactly: pid),
                  let controller = SimeInputController.activeController, let client = controller.client()?.bundleIdentifier(),
                  typeahead.letterJustTyped(at: ProcessInfo.processInfo.systemUptime),
                  ShellOrigin.includes(client, in: ShellOrigin.apps(pid: shell)) else { return }
            controller.holdByNotification()
        }
        if shellHoldStatus != 0 { Log.shared.error("[AutoSwitch] shell hold notification register failed: \(shellHoldStatus)") }
        let typeaheadStatus = notify_register_dispatch(typeaheadNotification, &typeaheadToken, .main) { token in
            var pid: UInt64 = 0
            guard notify_get_state(token, &pid) == 0, let shell = pid_t(exactly: pid) else { return }
            guard let tty = ShellTTY.path(pid: shell) else {
                Log.shared.error("[AutoSwitch] typeahead shell has no tty: pid=\(shell)")
                return
            }
            let apps = ShellOrigin.apps(pid: shell)
            let armed = typeahead.arm(tty: tty, apps: apps, at: ProcessInfo.processInfo.systemUptime)
            Log.shared.debug("[AutoSwitch] typeahead tty=\(tty) apps=\(apps) armed=\(armed)")
        }
        if typeaheadStatus != 0 { Log.shared.error("[AutoSwitch] typeahead notification register failed: \(typeaheadStatus)") }
    }

    private func holdByNotification() {
        let held = autoSwitch.holdEnglish()
        previewPanel.hide()
        Log.shared.debug("[AutoSwitch] hold by notification")
        if held {
            let client = client()?.bundleIdentifier() ?? "nil"
            Log.shared.info("[AutoSwitch] hold by notification chars=\(autoSwitch.token.count) client=\(client)")
        }
    }

    deinit {
        removeKeyUpMonitor()
        NotificationCenter.default.removeObserver(self)
    }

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

    private func handleEventTapKeyDown(_ event: CGEvent) -> Bool {
        let mark = event.getIntegerValueField(.eventSourceUserData)
        if mark == KeystrokeRewriter.marker || mark == KeystrokeRewriter.passMarker { return false }
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags
        if isAutoSwitch, boundary.tapKey(KeystrokeRewriter.QueuedKey(keyCode: CGKeyCode(keyCode), flags: flags)) {
            return true
        }

        if isAutoSwitch {
            let modified = flags.contains(.maskCommand) || flags.contains(.maskAlternate) || flags.contains(.maskControl)
            let key = SessionKey.tapBoundary(keyCode: keyCode, modifiers: Self.modifiers(flags))
            // 탭은 앱보다 먼저 키를 봐서, 바쁜 앱이 아직 넘기지 않은 앞 글자를 표시 키로 기다린다
            if let key, boundary.holdsTapBoundary, !IsSecureEventInputEnabled() {
                Log.shared.debug("[AutoSwitch] tap boundary key=\(keyCode) held controller=\(ObjectIdentifier(self).hashValue) front=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil")")
                startBoundaryWait(key, original: KeystrokeRewriter.QueuedKey(keyCode: CGKeyCode(keyCode), flags: flags),
                                  sender: client(), synced: false)
                previewPanel.hide()
                return true
            }
            if key != nil, !autoSwitch.token.isEmpty {
                Log.shared.info("[Stats] tap-pass key=\(keyCode) typed=\(boundary.typedSinceSync) delivers=\(boundary.clientDelivers) front=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil")")
            }
            handleAutoSwitchTap(keyCode: keyCode, modified: modified)
            return false
        }

        if KeyCode.compositionKeys.contains(keyCode) {
            commitComposition(client())
            return false
        }

        if flags.contains(.maskCommand) || flags.contains(.maskAlternate) || flags.contains(.maskControl) {
            commitComposition(client())
        }
        return false
    }

    private static func hasInlineCompletion(_ client: IMKTextInput) -> Bool {
        client.bundleIdentifier().map(OptHandler.shared.inlineCompletionApps.contains) ?? false
    }

    private static func insertsLate(_ client: IMKTextInput) -> Bool {
        client.bundleIdentifier().map(OptHandler.shared.lateInsertApps.contains) ?? false
    }

    private static func isTyping(keyCode: UInt16, flags: CGEventFlags) -> Bool {
        if flags.contains(.maskCommand) || flags.contains(.maskAlternate) || flags.contains(.maskControl) { return false }
        if keyCode == KeyCode.enter || keyCode == KeyCode.keypadEnter || keyCode == KeyCode.tab { return false }
        return !KeyCode.moveKeys.contains(keyCode) && !KeyCode.compositionKeys.contains(keyCode)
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
        // 앱 메뉴가 먼저 가져가 handle에 오지 않는 단축키도 커서를 옮길 수 있다
        let boundary = keyCode == KeyCode.enter || keyCode == KeyCode.keypadEnter || keyCode == KeyCode.tab
            || KeyCode.moveKeys.contains(keyCode)
        if !rewriter.isBusy, !boundary, KeyCode.compositionKeys.contains(keyCode) || modified {
            resetAutoSwitch("tap key=\(keyCode)")
        }
    }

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

    override open func activateServer(_ sender: Any!) {
        Log.shared.debug("[Input] activateServer controller=\(ObjectIdentifier(self).hashValue)")
        super.activateServer(sender)
        SimeInputController.activation.activate(self)
        boundary.activated()
        hangul = Hangul()
        hangul.start(OptHandler.shared.keyboardTag)
        if isAutoSwitch {
            configureAutoSwitch(sender)
            Self.checkSecureInputAfterActivation(sender as? IMKTextInput)
        }
    }

    override open func deactivateServer(_ sender: Any!) {
        super.deactivateServer(sender)
        flushBoundaryWait("deactivate")
        SimeInputController.activation.deactivate(self)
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
            if boundary.isWaiting { flushBoundaryWait("commitComposition") }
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

    private func configureAutoSwitch(_ sender: Any!) {
        let client = sender as? IMKTextInput
        UserWordFiles.shared.refresh(force: true)
        autoSwitch.detector.lists = AutoSwitchLists.current()
        autoSwitch.recordChoice = { [weak self] choice in
            guard let change = UserWordFiles.shared.record(choice) else { return }
            Log.shared.info(change == .learned ? "[Stats] learn" : "[Stats] forget")
            self?.autoSwitch.detector.lists = AutoSwitchLists.current()
        }
        autoSwitch.reset()
        let bundle = client?.bundleIdentifier()
        autoSwitch.holdsFirstWord = bundle.map(OptHandler.shared.firstWordEnglishApps.contains) ?? false
        autoSwitch.firstWordFields = OptHandler.shared.firstWordEnglishFields
        noteClear("activate")
        Log.shared.debug("[AutoSwitch] activate client=\(bundle ?? "nil") firstWord=\(autoSwitch.holdsFirstWord)")
    }

    private func logDiscarded(_ reason: String) {
        guard !autoSwitch.token.isEmpty else { return }
        Log.shared.info("[AutoSwitch] reset discarded chars=\(autoSwitch.token.count) reason=\(reason)")
    }

    private func noteClear(_ reason: String) {
        lastClear = (reason, Date(), 0)
    }

    private func resetAutoSwitch(_ reason: String) {
        logDiscarded(reason)
        noteClear(reason)
        autoSwitch.reset()
        previewPanel.hide()
    }

    private static func checkSecureInputAfterActivation(_ client: IMKTextInput?) {
        secureInputCheck?.cancel()
        let item = DispatchWorkItem { showHeldSecureInput(client) }
        secureInputCheck = item
        DispatchQueue.main.asyncAfter(deadline: .now() + HeldSecureInput.releaseDelayAfterAppSwitch, execute: item)
    }

    private static func showHeldSecureInput(_ client: IMKTextInput?) {
        guard let pid = HeldSecureInput.frontPIDWhenEnabled() else {
            loggedSecureInput = nil
            secureNoticePanel.hide()
            return
        }
        secureInputCheckedAt = Date()
        let front = NSWorkspace.shared.frontmostApplication
        let app = NSRunningApplication(processIdentifier: pid)
        let leftOver = HeldSecureInput.isLeftOver(frontWhenEnabled: pid, front: front?.processIdentifier)
        let subrole = front.flatMap { HeldSecureInput.focusedSubrole(pid: $0.processIdentifier) }
        let needsNotice = HeldSecureInput.needsNotice(leftOver: leftOver, focusedSubrole: subrole)
        let state = "since=\(app?.bundleIdentifier ?? "pid \(pid)") front=\(front?.bundleIdentifier ?? "nil") subrole=\(subrole ?? "nil") notice=\(needsNotice)"
        if loggedSecureInput != state {
            loggedSecureInput = state
            Log.shared.info("[AutoSwitch] 보안 입력 중이라 바꾸지 않음 \(state)")
        }
        guard needsNotice else {
            secureNoticePanel.hide()
            return
        }
        secureNoticePanel.show(text: HeldSecureInput.notice(leftOverFrom: leftOver ? app?.localizedName : nil), client: client,
                               for: HeldSecureInput.noticeDuration, fallback: NSEvent.mouseLocation)
    }

    private func handleAutoSwitch(_ event: NSEvent, _ sender: Any!) -> Bool {
        if event.type == .keyDown { boundary.keyArrived() }
        if let consumed = rewriter.intercept(event, client: sender as? IMKTextInput) { return consumed }
        if event.type == .keyDown,
           rewriter.takePassThrough(CGKeyCode(event.keyCode), flags: KeystrokeRewriter.flags(event.modifierFlags)) { return false }
        if event.type == .keyDown, CGKeyCode(event.keyCode) == KeystrokeRewriter.syncKeyCode {
            boundary.syncArrived(sender: sender)
            return true
        }
        if boundary.isSynced {
            guard event.type == .keyDown else {
                flushBoundaryWait("event")
                return false
            }
            let flags = KeystrokeRewriter.flags(event.modifierFlags)
            boundary.queue(KeystrokeRewriter.QueuedKey(keyCode: CGKeyCode(event.keyCode), flags: flags))
            return true
        }
        if IsSecureEventInputEnabled() {
            resetAutoSwitch("secure")
            if event.type == .keyDown, Date().timeIntervalSince(Self.secureInputCheckedAt) > HeldSecureInput.noticeDuration {
                Self.showHeldSecureInput(sender as? IMKTextInput)
            }
            return false
        }
        guard event.type == .keyDown else {
            resetAutoSwitch("event")
            return false
        }
        let key = sessionKey(for: event)
        autoSwitch.shiftSpaceFlips = OptHandler.shared.shiftSpaceFlipEnabled
        if key.isBoundary {
            autoSwitch.canRewrite = AXIsProcessTrusted()
            prepareBoundary(sender)
            if !boundary.isWaiting, autoSwitch.canRewrite, autoSwitch.documentLags {
                let flags = KeystrokeRewriter.flags(event.modifierFlags)
                startBoundaryWait(key, original: KeystrokeRewriter.QueuedKey(keyCode: CGKeyCode(event.keyCode), flags: flags),
                                  sender: sender, synced: true)
                previewPanel.hide()
                return true
            }
        }
        let action = handleSessionKey(key, sender)
        if let stat = autoSwitch.stat(after: action) { Log.shared.info("[Stats] \(stat)") }
        if key == .flip, action == .consume, !autoSwitch.blockedRewrite {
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
        if autoSwitch.blockedRewrite {
            Log.shared.error("[AutoSwitch] 손쉬운 사용 권한이 없어 바꾸지 않음")
            if let client = sender as? IMKTextInput { previewPanel.show(text: Self.noPermissionNotice, client: client) }
            return consumed
        }
        if case .character = key { holdFirstWord(sender) }
        updatePreview(sender)
        return consumed
    }

    private func startBoundaryWait(_ key: SessionKey, original: KeystrokeRewriter.QueuedKey, sender: Any?, synced: Bool) {
        autoSwitch.documentTail = nil
        boundary.start(key, original: original, sender: sender, synced: synced)
    }

    private func makeBoundaryWaiter() -> BoundaryWaiter {
        let waiter = BoundaryWaiter()
        waiter.frontApp = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil" }
        waiter.isTyping = { Self.isTyping(keyCode: UInt16($0.keyCode), flags: $0.flags) }
        waiter.postSync = { [weak self] in self?.rewriter.postSync() }
        waiter.documentLags = { [weak self] sender in
            guard let self else { return false }
            if UserWordFiles.shared.refresh() { self.autoSwitch.detector.lists = AutoSwitchLists.current() }
            self.holdFirstWord(sender)
            self.holdTypeahead(sender)
            self.prepareDocument(sender)
            return self.autoSwitch.documentLags
        }
        waiter.rewriting = { [weak self] in self?.rewriter.isBusy ?? false }
        waiter.retry = { [weak self] in self?.autoSwitch.documentTail = nil }
        waiter.finish = { [weak self] wait, caughtUp in self?.judgeBoundary(wait, caughtUp: caughtUp) }
        return waiter
    }

    private func handleSessionKey(_ key: SessionKey, _ sender: Any?, documentCaughtUp: Bool = true) -> SessionAction {
        if key == .reset { logDiscarded("reset") }
        let action = autoSwitch.handle(key, documentCaughtUp: documentCaughtUp)
        Self.typeahead.note(key, client: (sender as? IMKTextInput)?.bundleIdentifier(), at: ProcessInfo.processInfo.systemUptime)
        return action
    }

    private func judgeBoundary(_ wait: BoundaryWaiter.Wait, caughtUp: Bool) {
        let action = handleSessionKey(wait.key, wait.sender, documentCaughtUp: caughtUp)
        if let stat = autoSwitch.stat(after: action) { Log.shared.info("[Stats] \(stat)") }
        noteClear("waited boundary key=\(wait.original.keyCode)")
        switch action {
        case let .rewrite(delete, insert, then):
            guard let client = wait.sender as? IMKTextInput else {
                Log.shared.error("[AutoSwitch] 클라이언트가 없어 바꾸지 못함")
                rewriter.passThrough(wait.original)
                rewriter.replay(wait.queued)
                return
            }
            rewriter.start(deleteCount: delete, text: insert, then: then, client: client, queued: wait.queued,
                           verifiesCursor: Self.hasInlineCompletion(client), insertsAfterSentinel: Self.insertsLate(client))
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

    private func flushBoundaryWait(_ reason: String) {
        guard let wait = boundary.flush() else { return }
        Log.shared.info("[AutoSwitch] 경계 키 기다리기를 멈춤 reason=\(reason)")
        resetAutoSwitch("wait \(reason)")
        rewriter.passThrough(wait.original)
        rewriter.replay(wait.queued)
    }

    private func prepareBoundary(_ sender: Any?) {
        if UserWordFiles.shared.refresh() { autoSwitch.detector.lists = AutoSwitchLists.current() }
        prepareDocument(sender)
        holdFirstWord(sender)
        holdTypeahead(sender)
    }

    private func prepareDocument(_ sender: Any?) {
        autoSwitch.documentTail = documentTail(sender)
        (autoSwitch.documentCursor, autoSwitch.documentNext) = cursorContext(sender)
    }

    private func cursorContext(_ sender: Any?) -> (Int?, Character?) {
        guard let client = sender as? IMKTextInput else { return (nil, nil) }
        let selection = client.selectedRange()
        guard selection.location != NSNotFound, selection.length == 0 else { return (nil, nil) }
        let next = client.attributedSubstring(from: NSRange(location: selection.location, length: 1))?.string.first
        return (selection.location, next)
    }

    private func holdTypeahead(_ sender: Any?) {
        guard !autoSwitch.token.isEmpty, !autoSwitch.holdsEnglish, typeaheadHolds(sender) else { return }
        autoSwitch.holdEnglish(.typeahead)
        Log.shared.debug("[AutoSwitch] hold by typeahead")
    }

    private func typeaheadHolds(_ sender: Any?) -> Bool {
        guard let tty = Self.typeahead.tty(client: (sender as? IMKTextInput)?.bundleIdentifier()) else { return false }
        let mode = ShellTTY.mode(path: tty)
        if case let .unreadable(code) = mode { Log.shared.error("[AutoSwitch] typeahead tty unreadable: \(tty) errno=\(code)") }
        return mode == .canonical
    }

    private func holdFirstWord(_ sender: Any?) {
        guard autoSwitch.holdsFirstWord, let client = sender as? IMKTextInput else { return }
        let selection = client.selectedRange()
        guard selection.location != NSNotFound else { return }
        autoSwitch.holdIfFirstWord(cursor: selection.location) { Self.focusedFieldLabels(client.bundleIdentifier()) }
    }

    private static func focusedFieldLabels(_ bundle: String?) -> [String] {
        guard let bundle, let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first else {
            Log.shared.error("[AutoSwitch] 입력 칸 이름을 읽을 앱을 찾지 못함 client=\(bundle ?? "nil")")
            return []
        }
        var focused: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(AXUIElementCreateApplication(app.processIdentifier),
                                                  kAXFocusedUIElementAttribute as CFString, &focused)
        guard error == .success, let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else {
            Log.shared.error("[AutoSwitch] 입력 칸 이름을 읽지 못함 client=\(bundle) error=\(error.rawValue)")
            return []
        }
        let field = focused as! AXUIElement
        let labels = [kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute].compactMap { name -> String? in
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(field, name as CFString, &value) == .success else { return nil }
            return value as? String
        }
        Log.shared.debug("[AutoSwitch] first word field=\(labels)")
        return labels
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
        // Espanso처럼 글을 키 이벤트로 넣는 프로그램은 키 코드와 글자가 다르다
        if let characters = event.characters, characters.lowercased() != ascii.lowercased() {
            Log.shared.debug("[AutoSwitch] 키 코드와 글자가 다른 입력, 단어를 버림")
            return .reset
        }
        return .character(ch, shift: shift, time: event.timestamp)
    }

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
            rewriter.start(deleteCount: delete, text: insert, then: then, client: client,
                           verifiesCursor: Self.hasInlineCompletion(client), insertsAfterSentinel: Self.insertsLate(client))
            return true
        }
    }

    private func updatePreview(_ sender: Any!) {
        guard OptHandler.shared.previewEnabled, !rewriter.isBusy, !typeaheadHolds(sender),
              let client = sender as? IMKTextInput else {
            previewPanel.hide()
            return
        }
        let (cursor, next) = cursorContext(sender)
        guard let preview = autoSwitch.preview(tail: documentTail(sender), cursor: cursor, next: next) else {
            previewPanel.hide()
            return
        }
        previewPanel.show(text: AXIsProcessTrusted() ? preview : Self.noPermissionNotice, client: client)
    }

    static let noPermissionNotice = "손쉬운 사용 권한이 없어 영문으로 둡니다"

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
            // plain string을 넘기면 IMKit이 selectedRange를 preedit 전체로 덮어써 Chromium 웹 편집기에서 커서가 튄다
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
