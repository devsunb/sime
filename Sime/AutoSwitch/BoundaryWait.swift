import Foundation

final class BoundaryWaiter {
    struct Wait {
        let key: SessionKey
        let original: KeystrokeRewriter.QueuedKey
        var sender: Any?
        var started: Date
        var synced: Bool
        let generation: Int
        var fromApp: [KeystrokeRewriter.QueuedKey] = []
        var fromTap: [KeystrokeRewriter.QueuedKey] = []
        // 앱이 넘긴 키는 기다림이 시작될 때 이미 탭을 지난 키라 탭이 붙잡은 키보다 먼저 쳤다
        var queued: [KeystrokeRewriter.QueuedKey] { fromApp + fromTap }
    }

    static let interval: TimeInterval = 0.02
    static let limit: TimeInterval = 0.3
    static let syncLimit: TimeInterval = 1.0

    private(set) var wait: Wait?
    private(set) var typedSinceSync = 0
    private(set) var clientDelivers = false
    private var generation = 0

    var now: () -> Date = Date.init
    var after: (TimeInterval, @escaping () -> Void) -> Void = { delay, work in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
    var frontApp: () -> String = { "nil" }
    var isTyping: (KeystrokeRewriter.QueuedKey) -> Bool = { _ in true }
    var postSync: () -> Void = {}
    var documentLags: (Any?) -> Bool = { _ in false }
    var rewriting: () -> Bool = { false }
    var retry: () -> Void = {}
    var finish: (Wait, _ caughtUp: Bool) -> Void = { _, _ in }

    var isWaiting: Bool { wait != nil }
    var isSynced: Bool { wait?.synced ?? false }

    func activated() {
        typedSinceSync = 0
        clientDelivers = false
    }

    func keyArrived() {
        clientDelivers = true
    }

    func tapKey(_ key: KeystrokeRewriter.QueuedKey) -> Bool {
        if isTyping(key) { typedSinceSync += 1 }
        guard wait != nil else { return false }
        wait?.fromTap.append(key)
        return true
    }

    // Finder의 휴지통 비우기 확인 창과 화면 공유 앱은 입력기를 켜지만 표시 키를 돌려주지 않아, 붙잡으면 syncLimit를 다 기다린다
    var holdsTapBoundary: Bool { clientDelivers && typedSinceSync > 0 }

    func queue(_ key: KeystrokeRewriter.QueuedKey) {
        wait?.fromApp.append(key)
    }

    func start(_ key: SessionKey, original: KeystrokeRewriter.QueuedKey, sender: Any?, synced: Bool) {
        generation += 1
        let generation = generation
        wait = Wait(key: key, original: original, sender: sender, started: now(), synced: synced, generation: generation)
        if synced {
            Log.shared.info("[Stats] wait")
            after(Self.interval) { [weak self] in self?.poll() }
            return
        }
        postSync()
        armSyncTimeout(generation)
    }

    private func armSyncTimeout(_ generation: Int) {
        after(Self.syncLimit) { [weak self] in
            guard let self, let wait = self.wait, !wait.synced, wait.generation == generation else { return }
            // 바꾸는 중에는 바꾸기가 표시 키를 붙잡았다가 끝난 뒤 다시 보내므로 더 기다린다
            if self.rewriting() {
                Log.shared.debug("[AutoSwitch] 바꾸는 중이라 표시 키를 더 기다림")
                self.armSyncTimeout(generation)
                return
            }
            Log.shared.info("[Stats] sync-timeout key=\(wait.original.keyCode) front=\(self.frontApp())")
            self.markSynced(sender: wait.sender)
        }
    }

    func syncArrived(sender: Any?) {
        guard let wait, !wait.synced else { return }
        Log.shared.debug("[AutoSwitch] 경계 키 표시 키가 돌아옴")
        markSynced(sender: sender)
    }

    func flush() -> Wait? {
        defer { wait = nil }
        return wait
    }

    private func markSynced(sender: Any?) {
        guard var wait else { return }
        wait.synced = true
        wait.sender = sender
        wait.started = now()
        self.wait = wait
        typedSinceSync = wait.queued.filter(isTyping).count
        poll()
    }

    private func poll() {
        guard let wait, wait.synced else { return }
        if rewriting() {
            after(Self.interval) { [weak self] in self?.poll() }
            return
        }
        let lags = documentLags(wait.sender)
        let waited = now().timeIntervalSince(wait.started)
        if lags, waited < Self.limit {
            retry()
            after(Self.interval) { [weak self] in self?.poll() }
            return
        }
        self.wait = nil
        Log.shared.debug("[AutoSwitch] 경계 키 판정 waited=\(Int(waited * 1000))ms caughtUp=\(!lags)")
        if lags { Log.shared.info("[Stats] wait-timeout key=\(wait.original.keyCode) front=\(frontApp())") }
        finish(wait, !lags)
    }
}
