import XCTest

/// 경계 키 기다림을 가짜 시계와 타이머로 돌린다. 앱과 이벤트 탭 없이 시간 제한과 차례를 고정한다.
final class BoundaryWaitTests: XCTestCase {
    private var clock = Date(timeIntervalSince1970: 0)
    private var timers: [(at: Date, work: () -> Void)] = []
    private var waiter: BoundaryWaiter!
    private var lags = false
    private var busy = false
    private var syncs = 0
    private var retries = 0
    private var finished: [(wait: BoundaryWaiter.Wait, caughtUp: Bool)] = []

    private let enter = KeystrokeRewriter.QueuedKey(keyCode: 0x24, flags: [])
    private let letter = KeystrokeRewriter.QueuedKey(keyCode: 0x00, flags: [])

    override func setUp() {
        super.setUp()
        clock = Date(timeIntervalSince1970: 0)
        timers = []
        lags = false
        busy = false
        syncs = 0
        retries = 0
        finished = []
        waiter = BoundaryWaiter()
        waiter.now = { [unowned self] in clock }
        waiter.after = { [unowned self] delay, work in timers.append((clock.addingTimeInterval(delay), work)) }
        waiter.isTyping = { $0.keyCode != 0x24 }
        waiter.postSync = { [unowned self] in syncs += 1 }
        waiter.documentLags = { [unowned self] _ in lags }
        waiter.rewriting = { [unowned self] in busy }
        waiter.retry = { [unowned self] in retries += 1 }
        waiter.finish = { [unowned self] wait, caughtUp in finished.append((wait, caughtUp)) }
        waiter.keyArrived()
    }

    /// 시계를 seconds만큼 옮기며 그 사이에 닿는 타이머를 차례로 부른다
    private func advance(_ seconds: TimeInterval) {
        let end = clock.addingTimeInterval(seconds)
        while let index = timers.indices.filter({ timers[$0].at <= end }).min(by: { timers[$0].at < timers[$1].at }) {
            let timer = timers.remove(at: index)
            clock = timer.at
            timer.work()
        }
        clock = end
    }

    private func holdEnterFromTap() {
        XCTAssertTrue(waiter.holdsTapBoundary)
        waiter.start(.enter([]), original: enter, sender: nil, synced: false)
    }

    func testTapDoesNotHoldBoundaryWithoutTypingSinceActivation() {
        XCTAssertFalse(waiter.holdsTapBoundary)
        XCTAssertFalse(waiter.tapKey(letter))
        XCTAssertTrue(waiter.holdsTapBoundary)
        waiter.activated()
        XCTAssertFalse(waiter.holdsTapBoundary)
    }

    /// 화면 공유 앱은 입력기를 켜지만 키를 넘기지 않아 표시 키가 돌아오지 않는다
    func testTapDoesNotHoldBoundaryUntilAppDeliversAKey() {
        waiter.activated()
        _ = waiter.tapKey(letter)
        XCTAssertFalse(waiter.holdsTapBoundary)
        waiter.keyArrived()
        XCTAssertTrue(waiter.holdsTapBoundary)
    }

    func testTapBoundaryPostsSyncAndJudgesWhenSyncArrives() {
        _ = waiter.tapKey(letter)
        holdEnterFromTap()
        XCTAssertEqual(syncs, 1)
        XCTAssertTrue(waiter.isWaiting)
        XCTAssertFalse(waiter.isSynced)

        advance(0.1)
        XCTAssertTrue(finished.isEmpty)
        waiter.syncArrived(sender: nil)
        XCTAssertEqual(finished.count, 1)
        XCTAssertEqual(finished[0].caughtUp, true)
        XCTAssertFalse(waiter.isWaiting)
        XCTAssertFalse(waiter.holdsTapBoundary)

        // 끝난 기다림의 동기화 타이머는 아무것도 하지 않는다
        advance(BoundaryWaiter.syncLimit)
        XCTAssertEqual(finished.count, 1)
    }

    func testSyncTimeoutJudgesAfterLimitWhenSentinelNeverReturns() {
        _ = waiter.tapKey(letter)
        holdEnterFromTap()
        advance(BoundaryWaiter.syncLimit - 0.01)
        XCTAssertTrue(finished.isEmpty)
        advance(0.01)
        XCTAssertEqual(finished.count, 1)
        XCTAssertEqual(clock.timeIntervalSince1970, BoundaryWaiter.syncLimit, accuracy: 0.0001)
    }

    func testKeysTypedDuringWaitAreQueuedInOrderAndCountAfterSync() {
        _ = waiter.tapKey(letter)
        holdEnterFromTap()
        XCTAssertTrue(waiter.tapKey(letter))
        XCTAssertTrue(waiter.tapKey(enter))
        lags = true
        waiter.syncArrived(sender: nil)
        // 붙잡은 글자 키는 판정 뒤에 다시 보내므로 아직 입력기에 오지 않은 글자로 센다
        XCTAssertTrue(waiter.holdsTapBoundary)
        lags = false
        advance(BoundaryWaiter.interval)
        XCTAssertEqual(finished.count, 1)
        XCTAssertEqual(finished[0].wait.queued.map(\.keyCode), [0x00, 0x24])
    }

    func testLaggingDocumentIsReadAgainUntilLimit() {
        lags = true
        waiter.start(.enter([]), original: enter, sender: nil, synced: true)
        XCTAssertEqual(syncs, 0)
        advance(BoundaryWaiter.limit - BoundaryWaiter.interval)
        XCTAssertTrue(finished.isEmpty)
        XCTAssertGreaterThan(retries, 10)
        // 다시 읽는 간격을 더해 가는 시각이 limit에 조금 못 미치면 한 번 더 읽으므로 두 간격까지 본다
        advance(BoundaryWaiter.interval * 2)
        XCTAssertEqual(finished.count, 1)
        XCTAssertEqual(finished[0].caughtUp, false)
    }

    func testLaggingDocumentThatCatchesUpIsJudgedOnTheNextRead() {
        lags = true
        waiter.start(.enter([]), original: enter, sender: nil, synced: true)
        advance(BoundaryWaiter.interval * 2)
        lags = false
        advance(BoundaryWaiter.interval)
        XCTAssertEqual(finished.count, 1)
        XCTAssertEqual(finished[0].caughtUp, true)
    }

    func testOldSyncTimerDoesNotEndANewerWait() {
        _ = waiter.tapKey(letter)
        holdEnterFromTap()
        advance(0.5)
        waiter.syncArrived(sender: nil)
        XCTAssertEqual(finished.count, 1)

        _ = waiter.tapKey(letter)
        holdEnterFromTap()
        // 첫 기다림의 타이머가 1.0초에 닿아도 두 번째 기다림(0.5초 시작)은 1.5초까지 기다린다
        advance(0.6)
        XCTAssertEqual(finished.count, 1)
        XCTAssertTrue(waiter.isWaiting)
        advance(0.4)
        XCTAssertEqual(finished.count, 2)
    }

    /// 바꾸는 중에는 표시 키가 바꾸기의 큐에 들어가 바꾸기가 끝난 뒤에 돌아온다. 그 전에 판정하면 바꾸기가
    /// 둘이 되어 뒤의 바꾸기(한글과 경계 키)를 버린다.
    func testSyncTimeoutWaitsWhileRewriting() {
        _ = waiter.tapKey(letter)
        holdEnterFromTap()
        busy = true
        advance(BoundaryWaiter.syncLimit * 1.5)
        XCTAssertTrue(finished.isEmpty)
        busy = false
        waiter.syncArrived(sender: nil)
        XCTAssertEqual(finished.count, 1)
        XCTAssertEqual(finished[0].caughtUp, true)
    }

    func testJudgingWaitsWhileRewriting() {
        waiter.start(.enter([]), original: enter, sender: nil, synced: true)
        busy = true
        advance(BoundaryWaiter.limit * 2)
        XCTAssertTrue(finished.isEmpty)
        busy = false
        advance(BoundaryWaiter.interval)
        XCTAssertEqual(finished.count, 1)
    }

    /// 입력기 경로의 기다림에서 앱이 늦게 넘긴 키는 탭이 붙잡은 키보다 먼저 친 키다
    func testKeysFromAppComeBeforeKeysHeldAtTap() {
        let a = KeystrokeRewriter.QueuedKey(keyCode: 0x00, flags: [])
        let b = KeystrokeRewriter.QueuedKey(keyCode: 0x0B, flags: [])
        lags = true
        waiter.start(.space(shift: false, time: 0), original: enter, sender: nil, synced: true)
        XCTAssertTrue(waiter.tapKey(b))
        waiter.queue(a)
        lags = false
        advance(BoundaryWaiter.interval)
        XCTAssertEqual(finished.first?.wait.queued.map(\.keyCode), [0x00, 0x0B])
    }

    func testFlushEndsWaitWithoutJudging() {
        _ = waiter.tapKey(letter)
        holdEnterFromTap()
        _ = waiter.tapKey(letter)
        let flushed = waiter.flush()
        XCTAssertEqual(flushed?.queued.count, 1)
        XCTAssertFalse(waiter.isWaiting)
        advance(BoundaryWaiter.syncLimit)
        XCTAssertTrue(finished.isEmpty)
    }
}
