import Foundation

/// 단어를 끝낸 키를 받았는데 앱 글에 친 단어가 덜 들어갔을 때(바쁜 Emacs) 그 키를 붙잡고 기다리는 상태.
/// 이벤트 탭에서 붙잡은 키는 앱이 앞서 친 키를 입력기에 다 넘길 때까지(synced) 판정하지 않는다.
/// 시계, 타이머, 앱과 주고받는 일은 밖에서 받아, 테스트가 시간을 직접 돌린다.
final class BoundaryWaiter {
    struct Wait {
        let key: SessionKey
        let original: KeystrokeRewriter.QueuedKey
        var sender: Any?
        var started: Date
        var synced: Bool
        let generation: Int
        /// 기다리는 동안 앱이 넘겨 입력기에 온 키. 기다림이 시작될 때 이미 탭을 지난 키라, 탭이 붙잡은 키보다 먼저 쳤다.
        var fromApp: [KeystrokeRewriter.QueuedKey] = []
        var fromTap: [KeystrokeRewriter.QueuedKey] = []
        /// 판정 뒤 다시 보낼 키. 친 차례다.
        var queued: [KeystrokeRewriter.QueuedKey] { fromApp + fromTap }
    }

    /// 앱 글을 다시 읽는 간격과, 덜 들어간 채로 기다리는 최대 시간
    static let interval: TimeInterval = 0.02
    static let limit: TimeInterval = 0.3
    /// 이벤트 탭의 경계 키를 붙잡고 표시 키가 입력기에 돌아오기를 기다리는 최대 시간
    static let syncLimit: TimeInterval = 1.0

    private(set) var wait: Wait?
    /// 마지막으로 입력기와 맞춘 뒤(켜질 때, 표시 키가 돌아오거나 기다림이 끝날 때) 이벤트 탭이 본 글자 키 수.
    /// 0이면 입력기가 판정할 단어가 없으므로 경계 키를 붙잡지 않는다. 입력 칸이 없는 창(Finder의 휴지통 비우기 확인 창)도
    /// 입력기를 켜지만 표시 키를 입력기에 넘기지 않아, 붙잡으면 Enter마다 syncLimit를 다 기다린다.
    private(set) var typedSinceSync = 0
    /// 켜진 뒤 앱이 키를 입력기에 넘긴 적이 있는지. 화면 공유 앱은 입력기를 켜지만 키도 표시 키도 넘기지 않는다.
    private(set) var clientDelivers = false
    private var generation = 0

    var now: () -> Date = Date.init
    var after: (TimeInterval, @escaping () -> Void) -> Void = { delay, work in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
    var frontApp: () -> String = { "nil" }
    var isTyping: (KeystrokeRewriter.QueuedKey) -> Bool = { _ in true }
    /// 표시 키를 앱에 보낸다. 앱이 앞서 친 키를 다 넘긴 뒤에 입력기에 돌아온다.
    var postSync: () -> Void = {}
    /// 앱 글을 다시 읽고, 친 단어가 아직 덜 들어갔으면 true
    var documentLags: (Any?) -> Bool = { _ in false }
    /// 바꾸기(KeystrokeRewriter)가 진행 중인지
    var rewriting: () -> Bool = { false }
    /// 덜 들어가 다시 읽기 전에 부른다
    var retry: () -> Void = {}
    /// 기다림이 끝나 판정할 때. caughtUp이 false면 시간이 다 되어 덜 들어간 글로 판정한다.
    var finish: (Wait, _ caughtUp: Bool) -> Void = { _, _ in }

    var isWaiting: Bool { wait != nil }
    var isSynced: Bool { wait?.synced ?? false }

    /// 입력기가 켜질 때. 그 앞에 친 글자는 이 입력기가 판정할 단어가 아니다.
    func activated() {
        typedSinceSync = 0
        clientDelivers = false
    }

    /// 앱이 키를 입력기에 넘겼다(입력기 경로의 keyDown)
    func keyArrived() {
        clientDelivers = true
    }

    /// 이벤트 탭이 본 키. 기다리는 중이면 붙잡고 true를 돌려준다.
    func tapKey(_ key: KeystrokeRewriter.QueuedKey) -> Bool {
        if isTyping(key) { typedSinceSync += 1 }
        guard wait != nil else { return false }
        wait?.fromTap.append(key)
        return true
    }

    /// 이벤트 탭의 경계 키를 붙잡을지. 친 글자가 없으면 판정할 단어가 없고, 키를 넘기지 않는 앱은 표시 키도 돌려주지 않는다.
    var holdsTapBoundary: Bool { clientDelivers && typedSinceSync > 0 }

    /// 입력기 경로에서 받은 키를 붙잡는다(표시 키가 돌아온 뒤).
    func queue(_ key: KeystrokeRewriter.QueuedKey) {
        wait?.fromApp.append(key)
    }

    /// 경계 키를 먹고 판정을 미룬다. synced가 false면(이벤트 탭) 표시 키를 보내 입력기에 돌아오기를 기다리고,
    /// 그 뒤나 synced가 true일 때(입력기 경로) 앱 글에 친 단어가 다 들어오거나 시간이 다 될 때까지 다시 읽는다.
    /// 그동안 친 키는 붙잡았다가 판정 뒤 차례대로 다시 보낸다.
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
            // 앞서 붙잡았다 판정을 마친 키의 타이머가 새로 붙잡은 키를 끝내지 않게 세대를 본다
            guard let self, let wait = self.wait, !wait.synced, wait.generation == generation else { return }
            // 바꾸는 중이면 표시 키는 바꾸기가 붙잡았다가 끝난 뒤 다시 보낸다. 바꾸기는 제 시간 제한으로 끝난다.
            if self.rewriting() {
                Log.shared.debug("[AutoSwitch] 바꾸는 중이라 표시 키를 더 기다림")
                self.armSyncTimeout(generation)
                return
            }
            // 표시 키를 돌려주지 않는 창을 찾도록 앱을 남긴다. 친 글은 남기지 않는다.
            Log.shared.info("[Stats] sync-timeout key=\(wait.original.keyCode) front=\(self.frontApp())")
            self.markSynced(sender: wait.sender)
        }
    }

    /// 표시 키가 입력기에 돌아왔다. 앱이 앞서 친 키를 모두 넘겼으니 이제 판정한다.
    func syncArrived(sender: Any?) {
        guard let wait, !wait.synced else { return }
        Log.shared.debug("[AutoSwitch] 경계 키 표시 키가 돌아옴")
        markSynced(sender: sender)
    }

    /// 판정하지 않고 기다림을 끝낸다. 붙잡은 키는 부른 쪽이 그대로 보낸다.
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
        // 기다리는 동안 붙잡은 글자 키는 판정 뒤에 다시 보내므로 아직 입력기에 오지 않았다
        typedSinceSync = wait.queued.filter(isTyping).count
        poll()
    }

    private func poll() {
        guard let wait, wait.synced else { return }
        // 바꾸기가 끝나야 앱 글이 정해지고, 그 전에 판정한 바꾸기는 시작하지 못한다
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
        // 바쁜 앱과 글로 들어가지 않는 키를 가르도록 앱을 남긴다. 친 글은 남기지 않는다.
        if lags { Log.shared.info("[Stats] wait-timeout key=\(wait.original.keyCode) front=\(frontApp())") }
        finish(wait, !lags)
    }
}
