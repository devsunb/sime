import Cocoa

extension Notification.Name {
    static let keyboardDidChange = Notification.Name("KeyboardDidChangeNotification")
    static let processOnKeyUpDidChange = Notification.Name("ProcessOnKeyUpDidChangeNotification")
    static let inputDeltaThresholdDidChange = Notification.Name("InputDeltaThresholdDidChangeNotification")
    static let dubeolDoubleDidChange = Notification.Name("DubeolDoubleDidChangeNotification")
    static let dubeolReorderDidChange = Notification.Name("DubeolReorderDidChangeNotification")
}

final class OptHandler: NSObject {
    static let shared = OptHandler()

    static let suiteName = "dev.sunb.inputmethod.sime"
    static let testSuiteName = "dev.sunb.inputmethod.sime.tests"
    static let suiteNameInUse = NSClassFromString("XCTestCase") != nil ? testSuiteName : suiteName

    enum Keys {
        static let keyboard = "keyboard"
        static let processOnKeyUp = "processOnKeyUp"
        static let dubeolDouble = "dubeolDouble"
        static let dubeolReorder = "dubeolReorder"
        static let inputDeltaThreshold = "inputDeltaThreshold"
        static let preview = "preview"
        static let flipKey = "flipKey"
        static let shiftSpaceFlip = "shiftSpaceFlip"
        static let firstWordEnglishApps = "firstWordEnglishApps"
        static let firstWordEnglishFields = "firstWordEnglishFields"
        static let inlineCompletionApps = "inlineCompletionApps"
        static let lateInsertApps = "lateInsertApps"
    }

    private let defaults: UserDefaults

    @objc dynamic var keyboardTag = 0
    @objc dynamic var processOnKeyUp = 0
    @objc dynamic var dubeolDouble = 0
    @objc dynamic var dubeolReorder = 0
    @objc dynamic var inputDeltaThreshold = 150

    private override init() {
        if OptHandler.suiteNameInUse == OptHandler.testSuiteName {
            UserDefaults.standard.removePersistentDomain(forName: OptHandler.testSuiteName)
        }
        defaults = UserDefaults(suiteName: OptHandler.suiteNameInUse) ?? UserDefaults.standard
        super.init()

        registerDefaults()
        loadSettings()
        setupKVO()
    }

    deinit {
        defaults.removeObserver(self, forKeyPath: Keys.keyboard)
        defaults.removeObserver(self, forKeyPath: Keys.processOnKeyUp)
        defaults.removeObserver(self, forKeyPath: Keys.dubeolDouble)
        defaults.removeObserver(self, forKeyPath: Keys.dubeolReorder)
        defaults.removeObserver(self, forKeyPath: Keys.inputDeltaThreshold)
    }

    private func registerDefaults() {
        defaults.register(defaults: [
            Keys.keyboard: 0,
            Keys.processOnKeyUp: 0,
            Keys.dubeolDouble: 0,
            Keys.dubeolReorder: 0,
            Keys.inputDeltaThreshold: 150,
            Keys.preview: 1,
            Keys.flipKey: 0x50,
            Keys.shiftSpaceFlip: 1,
            Keys.firstWordEnglishFields: ["Search for apps or commands"],
            Keys.inlineCompletionApps: ["com.apple.campo", "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition", "org.mozilla.nightly"],
            Keys.lateInsertApps: ["com.mitchellh.ghostty"]
        ])
    }

    private func loadSettings() {
        keyboardTag = defaults.integer(forKey: Keys.keyboard)
        processOnKeyUp = defaults.integer(forKey: Keys.processOnKeyUp)
        dubeolDouble = defaults.integer(forKey: Keys.dubeolDouble)
        dubeolReorder = defaults.integer(forKey: Keys.dubeolReorder)
        inputDeltaThreshold = defaults.integer(forKey: Keys.inputDeltaThreshold)
    }

    private func setupKVO() {
        defaults.addObserver(self, forKeyPath: Keys.keyboard, options: [.new], context: nil)
        defaults.addObserver(self, forKeyPath: Keys.processOnKeyUp, options: [.new], context: nil)
        defaults.addObserver(self, forKeyPath: Keys.dubeolDouble, options: [.new], context: nil)
        defaults.addObserver(self, forKeyPath: Keys.dubeolReorder, options: [.new], context: nil)
        defaults.addObserver(self, forKeyPath: Keys.inputDeltaThreshold, options: [.new], context: nil)
    }

    func setKeyboard(_ tag: Int) {
        defaults.set(tag, forKey: Keys.keyboard)
    }

    var previewEnabled: Bool {
        defaults.integer(forKey: Keys.preview) != 0
    }

    static let markerKeyCodes: Set<Int> = [Int(KeystrokeRewriter.syncKeyCode), Int(KeystrokeRewriter.sentinelKeyCode)]
    private var reportedFlipKey: Int?

    var flipKeyCode: Int {
        let code = defaults.integer(forKey: Keys.flipKey)
        guard Self.markerKeyCodes.contains(code) else { return code }
        if reportedFlipKey != code {
            reportedFlipKey = code
            Log.shared.error("[Config] flipKey=\(code)는 한영 자동의 표시 키라 바꾸기 키를 끈다")
        }
        return -1
    }

    var shiftSpaceFlipEnabled: Bool {
        defaults.integer(forKey: Keys.shiftSpaceFlip) != 0
    }

    var firstWordEnglishApps: [String] {
        defaults.stringArray(forKey: Keys.firstWordEnglishApps) ?? []
    }

    var firstWordEnglishFields: [String] {
        defaults.stringArray(forKey: Keys.firstWordEnglishFields) ?? []
    }

    var inlineCompletionApps: [String] {
        defaults.stringArray(forKey: Keys.inlineCompletionApps) ?? []
    }

    var lateInsertApps: [String] {
        defaults.stringArray(forKey: Keys.lateInsertApps) ?? []
    }

    override func observeValue(
        forKeyPath keyPath: String?,
        of object: Any?,
        change: [NSKeyValueChangeKey: Any]?,
        context: UnsafeMutableRawPointer?
    ) {
        guard let keyPath = keyPath, let newValue = change?[.newKey] as? Int else { return }

        switch keyPath {
        case Keys.keyboard:
            handleKeyboardChange(newValue)
        case Keys.processOnKeyUp:
            handleProcessOnKeyUpChange(newValue)
        case Keys.dubeolDouble:
            handleDubeolDoubleChange(newValue)
        case Keys.dubeolReorder:
            handleDubeolReorderChange(newValue)
        case Keys.inputDeltaThreshold:
            handleInputDeltaThresholdChange(newValue)
        default:
            break
        }
    }

    private func handleKeyboardChange(_ newValue: Int) {
        guard keyboardTag != newValue else { return }
        keyboardTag = newValue
        Log.shared.info("[Config] keyboard=\(newValue)")
        NotificationCenter.default.post(
            name: .keyboardDidChange,
            object: nil,
            userInfo: ["tag": newValue]
        )
    }

    private func handleProcessOnKeyUpChange(_ newValue: Int) {
        guard processOnKeyUp != newValue else { return }
        processOnKeyUp = newValue
        Log.shared.info("[Config] processOnKeyUp=\(newValue)")
        NotificationCenter.default.post(
            name: .processOnKeyUpDidChange,
            object: nil,
            userInfo: ["enabled": newValue != 0]
        )
    }

    private func handleDubeolDoubleChange(_ newValue: Int) {
        guard dubeolDouble != newValue else { return }
        dubeolDouble = newValue
        Log.shared.info("[Config] dubeolDouble=\(newValue)")
        NotificationCenter.default.post(
            name: .dubeolDoubleDidChange,
            object: nil,
            userInfo: ["value": newValue]
        )
    }

    private func handleDubeolReorderChange(_ newValue: Int) {
        guard dubeolReorder != newValue else { return }
        dubeolReorder = newValue
        Log.shared.info("[Config] dubeolReorder=\(newValue)")
        NotificationCenter.default.post(
            name: .dubeolReorderDidChange,
            object: nil,
            userInfo: ["value": newValue]
        )
    }

    private func handleInputDeltaThresholdChange(_ newValue: Int) {
        guard inputDeltaThreshold != newValue else { return }
        inputDeltaThreshold = newValue
        Log.shared.info("[Config] inputDeltaThreshold=\(newValue)")
        NotificationCenter.default.post(
            name: .inputDeltaThresholdDidChange,
            object: nil,
            userInfo: ["value": newValue]
        )
    }
}
