import Carbon
import InputMethodKit

// MARK: - KeystrokeRewriter

/// 앱에 이미 들어간 글자를 지우고 다시 쓴다.
///
/// 지우기는 키 이벤트로 보내야 터미널에서도 듣는다. IMK의 insertText는 바로 들어가고 보낸 키 이벤트는
/// 큐 뒤에 붙으므로, 지우기 뒤에 표시 키(F20)를 보내 두고 그 키가 돌아왔을 때 글을 넣는다.
/// 그 사이에 들어온 사용자 키는 붙잡았다가 순서대로 다시 보낸다.
final class KeystrokeRewriter {
    /// 입력기가 꺼졌다 켜지면 표시 키가 다른 입력 컨트롤러에 올 수 있어, 컨트롤러들이 하나를 함께 쓴다.
    static let shared = KeystrokeRewriter()

    static let backspaceKeyCode: CGKeyCode = 0x33
    static let returnKeyCode: CGKeyCode = 0x24
    static let tabKeyCode: CGKeyCode = 0x30
    static let sentinelKeyCode: CGKeyCode = 0x5A
    /// Sime이 보낸 키 이벤트 표시. 이벤트 탭이 자기가 보낸 키를 다시 다루지 않게 한다.
    static let marker: Int64 = 0x5349_4D45
    /// 세션을 거치지 않고 앱에 그대로 넘길 키의 표시. 판정을 마친 경계 키를 다시 보낼 때 쓴다.
    static let passMarker: Int64 = 0x5349_4D50
    /// 표시 키를 기다리는 시간. 지울 글자가 많으면 늘린다.
    static func timeout(forDeleting count: Int) -> TimeInterval { 1.0 + 0.01 * Double(count) }
    /// 붙잡을 수 있는 사용자 키 수. 넘으면 바꾸기를 멈춘다.
    static let maxQueued = 64

    struct QueuedKey {
        let keyCode: CGKeyCode
        let flags: CGEventFlags
    }

    private struct Pending {
        var remainingBackspaces: Int
        let text: String
        let then: BoundaryKey?
        let client: IMKTextInput
        let bundle: String?
        /// 바꾸는 중에 입력기가 꺼졌다. 표시 키를 받은 입력 칸이 같은 앱이면 그 칸에 글을 넣는다.
        var detached = false
        var queued: [QueuedKey]
        let generation: Int
    }

    private var pending: Pending?
    private var generation = 0

    var isBusy: Bool { pending != nil }

    /// queued는 이미 붙잡아 둔 사용자 키(경계 키를 기다리는 동안 친 키)다. 바꾼 뒤 차례대로 다시 보낸다.
    func start(deleteCount: Int, text: String, then: BoundaryKey?, client: IMKTextInput, queued: [QueuedKey] = []) {
        guard pending == nil else {
            // 한글은 넣지 못해도 경계 키(Enter)는 잃지 않는다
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
        pending = Pending(remainingBackspaces: deleteCount, text: text, then: then, client: client,
                          bundle: client.bundleIdentifier(), queued: queued, generation: current)
        for _ in 0..<deleteCount { post(Self.backspaceKeyCode) }
        post(Self.sentinelKeyCode)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.timeout(forDeleting: deleteCount)) { [weak self] in
            self?.expire(current)
        }
    }

    /// 바꾸는 중이면 이 이벤트를 먹을지(true) 앱에 넘길지(false)를 돌려주고, 바꾸는 중이 아니면 nil을 돌려준다.
    /// client는 이 이벤트를 받은 입력 칸이다.
    func intercept(_ event: NSEvent, client: IMKTextInput?) -> Bool? {
        guard var current = pending else {
            // 멈춘 바꾸기의 표시 키가 늦게 와도 앱에 넘기지 않는다. Emacs는 F20을 잘라 내기(clipboard-kill-region)로 쓴다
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
            current.remainingBackspaces -= 1
            pending = current
            return false
        }
        if keyCode == Self.sentinelKeyCode {
            pending = nil
            if current.remainingBackspaces > 0 {
                Log.shared.error("[AutoSwitch] 지우기 \(current.remainingBackspaces)개가 돌아오지 않은 채 표시 키가 옴")
            }
            guard current.detached else {
                finish(text: current.text, then: current.then, client: current.client, queued: current.queued)
                return true
            }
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

    /// 입력기가 꺼져도 바꾸기를 멈추지 않는다. 지우기는 이미 앱에 보냈으므로, 멈추면 영문만 지워지고 한글은
    /// 들어가지 않는다. Slack처럼 지우는 사이에 입력기를 껐다 켜는 앱이 있다. 표시 키가 끝내 오지 않으면 expire가 멈춘다.
    func detach() {
        guard pending != nil, pending?.detached == false else { return }
        pending?.detached = true
        Log.shared.debug("[AutoSwitch] 바꾸는 중에 입력기가 꺼짐, 표시 키를 기다림")
    }

    private func finish(text: String, then: BoundaryKey?, client: IMKTextInput, queued: [QueuedKey]) {
        Log.shared.debug("[AutoSwitch] rewrite done insert=\(text.count) replay=\(queued.count)")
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
        guard let current = pending, current.generation == expected else { return }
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

    /// 경계 키를 붙잡을 때 보내는 표시 키(F17). 입력기에 돌아오면 그 앞의 키를 앱이 모두 넘긴 것이다.
    /// 바꾸기의 표시 키(F20)와 따로 두어, 그사이 바꾸기가 시작되어도 서로의 표시 키로 읽지 않는다.
    static let syncKeyCode: CGKeyCode = 0x40

    func postSync() {
        post(Self.syncKeyCode)
    }

    /// 판정을 마친 키를 세션을 거치지 않고 앱에 보낸다. 입력기에 온 이벤트에서는 표시(eventSourceUserData)를
    /// 읽을 수 없어, 보낸 키 코드를 기억했다가 같은 키가 오면 세션에 넘기지 않는다(takePassThrough).
    func passThrough(_ key: QueuedKey) {
        passing.append((key.keyCode, key.flags.intersection(Self.modifierMask), Date()))
        post(key.keyCode, flags: key.flags, marker: Self.passMarker)
    }

    /// 다시 보낸 키를 알아볼 때 보는 수정키. 탭의 CGEvent에는 장치 비트가 섞여 있다.
    private static let modifierMask: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand]
    private var passing: [(keyCode: CGKeyCode, flags: CGEventFlags, time: Date)] = []
    /// 보낸 키가 입력기에 오지 않는 앱(조합 키를 먼저 가져가는 Emacs)도 있어, 이만큼 지나면 잊는다.
    static let passThroughLimit: TimeInterval = 0.5

    /// 이 키가 passThrough로 보낸 키면 기억에서 지우고 true를 돌려준다. 키는 보낸 차례로 오므로, 맞는 키 앞의
    /// 기억은 앱이 먼저 가져가 입력기에 오지 않은 키라 함께 지운다.
    func takePassThrough(_ keyCode: CGKeyCode, flags: CGEventFlags) -> Bool {
        passing.removeAll { Date().timeIntervalSince($0.time) > Self.passThroughLimit }
        let flags = flags.intersection(Self.modifierMask)
        guard let index = passing.firstIndex(where: { $0.keyCode == keyCode && $0.flags == flags }) else { return false }
        passing.removeFirst(index + 1)
        return true
    }

    /// 키 이벤트를 보내는 곳. 테스트는 시스템에 키를 보내지 않도록 바꾼다.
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

// MARK: - PreviewPanel

/// 영문으로 치는 동안 커서 아래에 한글 조합을 보인다.
final class PreviewPanel {
    private let padding = NSSize(width: 6, height: 3)
    /// 숨어 있던 미리보기를 띄우기 전에 기다리는 시간. 앱의 명령 키 알림(drop)은 키보다 늦게 오므로,
    /// 그 사이 알림이 오면(hide) 띄우지 않아 명령 키에서 미리보기가 잠깐 떴다 사라지지 않는다.
    /// 이미 떠 있으면 기다리지 않고 바로 고친다.
    static let appearDelay: TimeInterval = 0.1
    private var pending: DispatchWorkItem?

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

    func show(text: String, client: IMKTextInput) {
        var caret = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &caret)
        guard caret != .zero else {
            Log.shared.debug("[Preview] 커서 위치를 받지 못함")
            hide()
            return
        }
        // Firefox의 Google Docs는 숨은 입력 칸의 자리를 알려 줘, 화면 밖 좌표가 온다
        guard NSScreen.screens.contains(where: { $0.frame.intersects(caret) }) else {
            Log.shared.debug("[Preview] 커서 위치가 화면 밖: \(caret)")
            hide()
            return
        }
        pending?.cancel()
        pending = nil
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
        guard panel.isVisible else { return }
        panel.orderOut(nil)
    }
}
