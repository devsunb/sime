import XCTest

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

    func testTapDoesNotHoldBoundaryUntilAppDeliversAKey() {
        waiter.activated()
        _ = waiter.tapKey(letter)
        XCTAssertFalse(waiter.holdsTapBoundary)
        waiter.keyArrived()
        XCTAssertTrue(waiter.holdsTapBoundary)
    }

    func testTapHoldsRepeatedMoveKeyUntilRewriteEnds() {
        busy = true
        holdEnterFromTap()
        waiter.syncArrived(sender: nil)
        advance(BoundaryWaiter.interval * 5)
        XCTAssertTrue(finished.isEmpty)
        busy = false
        advance(BoundaryWaiter.interval)
        XCTAssertEqual(finished.count, 1)
        XCTAssertFalse(waiter.holdsTapBoundary)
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
        advance(BoundaryWaiter.interval * 2)
        XCTAssertEqual(finished.count, 1, "limit에 조금 못 미친 읽기 뒤에 한 번 더 읽고 판정한다")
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
        advance(0.6)
        XCTAssertEqual(finished.count, 1, "첫 기다림의 1.0초 타이머가 두 번째 기다림을 끝냈다")
        XCTAssertTrue(waiter.isWaiting)
        advance(0.4)
        XCTAssertEqual(finished.count, 2, "두 번째 기다림의 1.5초 타이머가 판정하지 않았다")
    }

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
