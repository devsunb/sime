import Cocoa

// MARK: - Notification Names

extension Notification.Name {
    static let keyboardDidChange = Notification.Name("KeyboardDidChangeNotification")
    static let processOnKeyUpDidChange = Notification.Name("ProcessOnKeyUpDidChangeNotification")
    static let inputDeltaThresholdDidChange = Notification.Name("InputDeltaThresholdDidChangeNotification")
    static let dubeolDoubleDidChange = Notification.Name("DubeolDoubleDidChangeNotification")
}

// MARK: - OptHandler

final class OptHandler: NSObject {
    static let shared = OptHandler()

    // MARK: - Constants

    private static let suiteName = "dev.sunb.inputmethod.sime"
    /// 테스트는 이 도메인을 비우고 쓴다. 사람이 바꾼 설정과 지난 실행이 남긴 값이 테스트 결과를 바꾸지 않게 한다.
    static let testSuiteName = "dev.sunb.inputmethod.sime.tests"
    static let suiteNameInUse = NSClassFromString("XCTestCase") != nil ? testSuiteName : suiteName

    enum Keys {
        static let keyboard = "keyboard"
        static let processOnKeyUp = "processOnKeyUp"
        static let dubeolDouble = "dubeolDouble"
        static let inputDeltaThreshold = "inputDeltaThreshold"
        static let preview = "preview"
        static let flipKey = "flipKey"
        static let shiftSpaceFlip = "shiftSpaceFlip"
        static let firstWordEnglishApps = "firstWordEnglishApps"
    }

    // MARK: - Properties

    private let defaults: UserDefaults

    @objc dynamic var keyboardTag = 0
    @objc dynamic var processOnKeyUp = 0
    @objc dynamic var dubeolDouble = 0
    @objc dynamic var inputDeltaThreshold = 150

    // MARK: - Initialization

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
        defaults.removeObserver(self, forKeyPath: Keys.inputDeltaThreshold)
    }

    // MARK: - Setup

    private func registerDefaults() {
        defaults.register(defaults: [
            Keys.keyboard: 0,
            Keys.processOnKeyUp: 0,
            Keys.dubeolDouble: 0,
            Keys.inputDeltaThreshold: 150,
            Keys.preview: 1,
            Keys.flipKey: 0x50,
            Keys.shiftSpaceFlip: 1
        ])
    }

    private func loadSettings() {
        keyboardTag = defaults.integer(forKey: Keys.keyboard)
        processOnKeyUp = defaults.integer(forKey: Keys.processOnKeyUp)
        dubeolDouble = defaults.integer(forKey: Keys.dubeolDouble)
        inputDeltaThreshold = defaults.integer(forKey: Keys.inputDeltaThreshold)
    }

    private func setupKVO() {
        defaults.addObserver(self, forKeyPath: Keys.keyboard, options: [.new], context: nil)
        defaults.addObserver(self, forKeyPath: Keys.processOnKeyUp, options: [.new], context: nil)
        defaults.addObserver(self, forKeyPath: Keys.dubeolDouble, options: [.new], context: nil)
        defaults.addObserver(self, forKeyPath: Keys.inputDeltaThreshold, options: [.new], context: nil)
    }

    /// 자판을 바꾼다. defaults 관찰이 받아 keyboardDidChange 알림을 보낸다.
    func setKeyboard(_ tag: Int) {
        defaults.set(tag, forKey: Keys.keyboard)
    }

    // MARK: - Auto Switch

    /// 한영 자동 모드의 미리보기 창을 보일지. 바꾸면 다음 키부터 반영된다.
    var previewEnabled: Bool {
        defaults.integer(forKey: Keys.preview) != 0
    }

    /// 한영 자동 모드의 바꾸기 키 코드(기본 F19). 음수면 쓰지 않는다. 바꾸면 다음 키부터 반영된다.
    var flipKeyCode: Int {
        defaults.integer(forKey: Keys.flipKey)
    }

    /// Shift+Space를 바꾸기로 쓸지. 바꾸면 다음 키부터 반영된다.
    var shiftSpaceFlipEnabled: Bool {
        defaults.integer(forKey: Keys.shiftSpaceFlip) != 0
    }

    /// 입력 칸의 첫 단어를 명령으로 받는 앱의 bundle ID(Raycast 등). 그 앱에서는 맨 앞 단어를 Space에서 영문으로
    /// 두고 바꾸기 키로만 바꾼다. 앱이 다시 켜질 때 반영된다.
    var firstWordEnglishApps: [String] {
        defaults.stringArray(forKey: Keys.firstWordEnglishApps) ?? []
    }

    // MARK: - KVO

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
        case Keys.inputDeltaThreshold:
            handleInputDeltaThresholdChange(newValue)
        default:
            break
        }
    }

    // MARK: - Change Handlers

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
