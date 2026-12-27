import Carbon
import InputMethodKit

// 지우기는 키 이벤트로 보내야 터미널도 듣고, insertText는 보낸 키 이벤트를 앞지르므로 표시 키가 돌아온 뒤에 넣는다
final class KeystrokeRewriter {
    // 입력기가 꺼졌다 켜지면 표시 키가 다른 컨트롤러에 올 수 있다
    static let shared = KeystrokeRewriter()

    static let backspaceKeyCode: CGKeyCode = 0x33
    static let returnKeyCode: CGKeyCode = 0x24
    static let tabKeyCode: CGKeyCode = 0x30
    static let sentinelKeyCode: CGKeyCode = 0x5A
    static let marker: Int64 = 0x5349_4D45
    static let passMarker: Int64 = 0x5349_4D50
    static func timeout(forDeleting count: Int) -> TimeInterval { 1.0 + 0.01 * Double(count) }
    static let maxQueued = 64
    static let settleLimit: TimeInterval = 0.1
    static let settleStep: TimeInterval = 0.005

    struct QueuedKey {
        let keyCode: CGKeyCode
        let flags: CGEventFlags
    }

    private struct Pending {
        let deleteCount: Int
        var remainingBackspaces: Int
        let text: String
        let then: BoundaryKey?
        let client: IMKTextInput
        let bundle: String?
        var detached = false
        var queued: [QueuedKey]
        let generation: Int
        let expectedCursor: Int?
        let verifiesCursor: Bool
        let insertsAfterSentinel: Bool
        var resent = false
        var sentinelAt: Date?
    }

    private var pending: Pending?
    private var generation = 0

    var isBusy: Bool { pending != nil }

    var now: () -> Date = Date.init
    var after: (TimeInterval, @escaping () -> Void) -> Void = { delay, work in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func start(deleteCount: Int, text: String, then: BoundaryKey?, client: IMKTextInput, queued: [QueuedKey] = [],
               verifiesCursor: Bool = false, insertsAfterSentinel: Bool = false) {
        guard pending == nil else {
            Log.shared.error("[AutoSwitch] 바꾸는 중에 다른 바꾸기가 들어옴")
            postBoundary(then)
            replay(queued)
            return
        }
        guard deleteCount > 0 else {
            finish(text: text, then: then, client: client, queued: queued)
            return
        }
        generation += 1
        let current = generation
        let selection = client.selectedRange()
        let cursor = selection.location
        let clearsSelection = verifiesCursor && cursor != NSNotFound && selection.length != NSNotFound && selection.length > 0
        if clearsSelection { Log.shared.info("[Stats] clear-selection client=\(client.bundleIdentifier() ?? "nil")") }
        let backspaces = deleteCount + (clearsSelection ? 1 : 0)
        pending = Pending(deleteCount: deleteCount, remainingBackspaces: backspaces, text: text, then: then, client: client,
                          bundle: client.bundleIdentifier(), queued: queued, generation: current,
                          expectedCursor: cursor == NSNotFound || cursor < deleteCount ? nil : cursor - deleteCount,
                          verifiesCursor: verifiesCursor, insertsAfterSentinel: insertsAfterSentinel)
        for _ in 0..<backspaces { post(Self.backspaceKeyCode) }
        post(Self.sentinelKeyCode)
        after(Self.timeout(forDeleting: backspaces)) { [weak self] in
            self?.expire(current)
        }
    }

    func intercept(_ event: NSEvent, client: IMKTextInput?) -> Bool? {
        guard var current = pending else {
            // Emacs는 F20을 잘라 내기(clipboard-kill-region)로 쓰므로 늦게 온 표시 키도 먹는다
            guard event.type == .keyDown, CGKeyCode(event.keyCode) == Self.sentinelKeyCode else { return nil }
            Log.shared.info("[Stats] late-sentinel")
            return true
        }
        guard event.type == .keyDown else {
            Log.shared.error("[AutoSwitch] 바꾸는 중에 \(event.type.rawValue) 이벤트가 들어와 바꾸기를 멈춤")
            abort()
            return false
        }
        let keyCode = CGKeyCode(event.keyCode)
        if keyCode == Self.backspaceKeyCode, current.remainingBackspaces > 0 {
            Log.shared.debug("[AutoSwitch] rewrite backspace remaining=\(current.remainingBackspaces) cursor=\(client?.selectedRange().location ?? -1)")
            current.remainingBackspaces -= 1
            pending = current
            return false
        }
        if keyCode == Self.sentinelKeyCode {
            guard current.sentinelAt == nil else { return true }
            if current.remainingBackspaces > 0 {
                Log.shared.error("[AutoSwitch] 지우기 \(current.remainingBackspaces)개가 돌아오지 않은 채 표시 키가 옴")
            }
            guard current.detached else {
                current.sentinelAt = now()
                pending = current
                guard current.insertsAfterSentinel else {
                    settle(current.generation)
                    return true
                }
                let generation = current.generation
                after(Self.settleStep) { [weak self] in self?.settle(generation) }
                return true
            }
            pending = nil
            let bundle = client?.bundleIdentifier()
            guard let client, let expected = current.bundle, bundle == expected else {
                Log.shared.error("[AutoSwitch] 바꾸는 중에 입력기가 꺼진 뒤 다른 앱(\(bundle ?? "nil"))에서 표시 키가 와 글을 넣지 않음")
                replay(current.queued)
                return true
            }
            Log.shared.info("[Stats] reattach client=\(expected)")
            finish(text: current.text, then: current.then, client: client, queued: current.queued)
            return true
        }
        guard current.queued.count < Self.maxQueued else {
            Log.shared.error("[AutoSwitch] 붙잡은 키가 \(Self.maxQueued)개를 넘어 바꾸기를 멈춤")
            abort()
            return false
        }
        current.queued.append(QueuedKey(keyCode: keyCode, flags: Self.flags(event.modifierFlags)))
        pending = current
        return true
    }

    // Slack은 지우는 사이에 입력기를 껐다 켜므로, 여기서 멈추면 영문만 지워지고 한글은 들어가지 않는다
    func detach() {
        guard pending != nil, pending?.detached == false else { return }
        pending?.detached = true
        Log.shared.debug("[AutoSwitch] 바꾸는 중에 입력기가 꺼짐, 표시 키를 기다림")
    }

    private func settle(_ generation: Int) {
        guard var current = pending, current.generation == generation, let arrived = current.sentinelAt else { return }
        let cursor = current.client.selectedRange().location
        if let expected = current.expectedCursor, cursor != NSNotFound, cursor > expected {
            if now().timeIntervalSince(arrived) < Self.settleLimit {
                after(Self.settleStep) { [weak self] in self?.settle(generation) }
                return
            }
            Log.shared.info("[Stats] settle-timeout lag=\(cursor - expected) client=\(current.bundle ?? "nil")")
        }
        if let missing = missingBackspaces(current) {
            Log.shared.info("[Stats] resend-delete count=\(missing) client=\(current.bundle ?? "nil")")
            current.remainingBackspaces = missing
            current.resent = true
            current.sentinelAt = nil
            pending = current
            for _ in 0..<missing { post(Self.backspaceKeyCode) }
            post(Self.sentinelKeyCode)
            return
        }
        pending = nil
        finish(text: current.text, then: current.then, client: current.client, queued: current.queued)
    }

    private func missingBackspaces(_ current: Pending) -> Int? {
        guard current.verifiesCursor, let expected = current.expectedCursor, !current.resent, !current.detached else { return nil }
        let cursor = current.client.selectedRange().location
        guard cursor != NSNotFound, cursor - expected == 1 else { return nil }
        return 1
    }

    private func finish(text: String, then: BoundaryKey?, client: IMKTextInput, queued: [QueuedKey]) {
        Log.shared.debug("[AutoSwitch] rewrite done insert=\(text.count) replay=\(queued.count) cursor=\(client.selectedRange().location)")
        client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
        postBoundary(then)
        replay(queued)
    }

    private func postBoundary(_ key: BoundaryKey?) {
        switch key {
        case let .enter(modifiers): post(Self.returnKeyCode, flags: Self.flags(modifiers))
        case let .tab(modifiers): post(Self.tabKeyCode, flags: Self.flags(modifiers))
        case let .move(keyCode, modifiers): post(CGKeyCode(keyCode), flags: Self.flags(modifiers))
        case nil: break
        }
    }

    private func expire(_ expected: Int) {
        guard let current = pending, current.generation == expected, current.sentinelAt == nil else { return }
        Log.shared.error("[AutoSwitch] 바꾸기 시간 초과, 남은 지우기 \(current.remainingBackspaces)개, 글을 넣지 않음")
        abort()
    }

    private func abort() {
        guard let current = pending else { return }
        pending = nil
        replay(current.queued)
    }

    func replay(_ keys: [QueuedKey]) {
        for key in keys { post(key.keyCode, flags: key.flags) }
    }

    static let syncKeyCode: CGKeyCode = 0x40

    func postSync() {
        post(Self.syncKeyCode)
    }

    // 입력기에 온 NSEvent에서는 eventSourceUserData를 읽을 수 없어 보낸 키 코드를 기억한다
    func passThrough(_ key: QueuedKey) {
        passing.append((key.keyCode, key.flags.intersection(Self.modifierMask), Date()))
        post(key.keyCode, flags: key.flags, marker: Self.passMarker)
    }

    // 탭의 CGEvent flags에는 장치 비트가 섞여 있다
    private static let modifierMask: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand]
    private var passing: [(keyCode: CGKeyCode, flags: CGEventFlags, time: Date)] = []
    // Emacs처럼 조합 키를 먼저 가져가 보낸 키가 입력기에 오지 않는 앱이 있다
    static let passThroughLimit: TimeInterval = 0.5

    func takePassThrough(_ keyCode: CGKeyCode, flags: CGEventFlags) -> Bool {
        passing.removeAll { Date().timeIntervalSince($0.time) > Self.passThroughLimit }
        let flags = flags.intersection(Self.modifierMask)
        guard let index = passing.firstIndex(where: { $0.keyCode == keyCode && $0.flags == flags }) else { return false }
        passing.removeFirst(index + 1)
        return true
    }

    var poster: (CGKeyCode, CGEventFlags, Int64) -> Void = KeystrokeRewriter.postEvent

    private func post(_ keyCode: CGKeyCode, flags: CGEventFlags = [], marker: Int64 = KeystrokeRewriter.marker) {
        poster(keyCode, flags, marker)
    }

    private static func postEvent(_ keyCode: CGKeyCode, flags: CGEventFlags, marker: Int64) {
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: down) else {
                Log.shared.error("[AutoSwitch] 키 이벤트를 만들지 못함: \(keyCode)")
                continue
            }
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: marker)
            event.post(tap: .cghidEventTap)
        }
    }

    private static func flags(_ modifiers: KeyModifiers) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        if modifiers.contains(.function) { flags.insert(.maskSecondaryFn) }
        if modifiers.contains(.numericPad) { flags.insert(.maskNumericPad) }
        return flags
    }

    static func flags(_ modifiers: NSEvent.ModifierFlags) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        if modifiers.contains(.capsLock) { flags.insert(.maskAlphaShift) }
        return flags
    }
}

enum HeldSecureInput {
    static let releaseDelayAfterAppSwitch: TimeInterval = 0.3
    static let noticeDuration: TimeInterval = 3

    static func frontPIDWhenEnabled() -> pid_t? {
        guard IsSecureEventInputEnabled(),
              let session = CGSessionCopyCurrentDictionary() as? [String: Any],
              let pid = session["kCGSSessionSecureInputPID"] as? Int else { return nil }
        return pid_t(exactly: pid)
    }

    static func isLeftOver(frontWhenEnabled: pid_t?, front: pid_t?) -> Bool {
        guard let frontWhenEnabled, let front, frontWhenEnabled > 0 else { return false }
        return frontWhenEnabled != front
    }

    static func needsNotice(leftOver: Bool, focusedSubrole: String?) -> Bool {
        leftOver || focusedSubrole != kAXSecureTextFieldSubrole
    }

    static func notice(leftOverFrom appName: String?) -> String {
        guard let appName else { return "보안 입력이 켜져 있어 영문으로 둡니다" }
        return "\(appName)에서 켜진 보안 입력이 남아 영문으로 둡니다"
    }

    static func focusedSubrole(pid: pid_t) -> String? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        var subrole: CFTypeRef?
        AXUIElementCopyAttributeValue(focused as! AXUIElement, kAXSubroleAttribute as CFString, &subrole)
        return subrole as? String
    }
}

final class PreviewPanel {
    private let padding = NSSize(width: 6, height: 3)
    // 편집기의 drop 알림이 키보다 늦게 와서, 명령 키에서 미리보기가 잠깐 떴다 사라지지 않게 기다린다
    static let appearDelay: TimeInterval = 0.1
    private var pending: DispatchWorkItem?
    private var expiry: DispatchWorkItem?

    private lazy var label: NSTextField = {
        let label = NSTextField(labelWithString: "")
        label.font = NSFont.systemFont(ofSize: 15)
        return label
    }()

    private lazy var panel: NSPanel = {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let content = NSView()
        content.wantsLayer = true
        content.layer?.cornerRadius = 5
        content.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        content.addSubview(label)
        panel.contentView = content
        return panel
    }()

    func show(text: String, client: IMKTextInput?, for duration: TimeInterval? = nil, fallback: NSPoint? = nil) {
        expiry?.cancel()
        expiry = nil
        guard let caret = caret(of: client) ?? fallback.map({ NSRect(origin: $0, size: .zero) }) else {
            hide()
            return
        }
        pending?.cancel()
        pending = nil
        if let duration {
            let item = DispatchWorkItem { [weak self] in self?.hide() }
            expiry = item
            DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: item)
        }
        guard panel.isVisible else {
            let item = DispatchWorkItem { [weak self] in
                self?.pending = nil
                self?.present(text: text, caret: caret)
            }
            pending = item
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.appearDelay, execute: item)
            return
        }
        present(text: text, caret: caret)
    }

    private func caret(of client: IMKTextInput?) -> NSRect? {
        var caret = NSRect.zero
        _ = client?.attributes(forCharacterIndex: 0, lineHeightRectangle: &caret)
        guard caret != .zero else {
            Log.shared.debug("[Preview] 커서 위치를 받지 못함")
            return nil
        }
        // Firefox의 Google Docs는 숨은 입력 칸의 자리를 알려 줘, 화면 밖 좌표가 온다
        guard NSScreen.screens.contains(where: { $0.frame.intersects(caret) }) else {
            Log.shared.debug("[Preview] 커서 위치가 화면 밖: \(caret)")
            return nil
        }
        return caret
    }

    private func present(text: String, caret: NSRect) {
        label.stringValue = text
        label.sizeToFit()
        let size = NSSize(width: label.frame.width + padding.width * 2, height: label.frame.height + padding.height * 2)
        panel.setContentSize(size)
        label.setFrameOrigin(NSPoint(x: padding.width, y: padding.height))
        panel.setFrameOrigin(NSPoint(x: caret.minX, y: caret.minY - size.height - 4))
        panel.orderFrontRegardless()
    }

    func hide() {
        pending?.cancel()
        pending = nil
        expiry?.cancel()
        expiry = nil
        guard panel.isVisible else { return }
        panel.orderOut(nil)
    }
}
