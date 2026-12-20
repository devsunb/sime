import XCTest

final class HangulTests: XCTestCase {

    var hangul: Hangul!

    override func setUp() {
        super.setUp()
        hangul = Hangul()
    }

    override func tearDown() {
        hangul.stop()
        hangul = nil
        super.tearDown()
    }

    func getCommittedString() -> String {
        let committed = hangul.consumeCommit()
        return String(utf16CodeUnits: committed, count: committed.count)
    }

    func getPreeditString() -> String {
        let preedit = hangul.consumePreedit()
        return String(utf16CodeUnits: preedit, count: preedit.count)
    }

    func testHangulInitialState() {
        XCTAssertTrue(hangul.committed.isEmpty)
        XCTAssertTrue(hangul.preediting.isEmpty)
    }

    func testHangulStartDubeol() {
        hangul.start(0)
        XCTAssertNotNil(hangul.keyboard)
        XCTAssertNotNil(hangul.automata)
        XCTAssertEqual(hangul.keyboard?.name, "두벌식")
    }

    func testHangulStartSemoi() {
        hangul.start(1)
        XCTAssertNotNil(hangul.keyboard)
        XCTAssertNotNil(hangul.automata)
        XCTAssertEqual(hangul.keyboard?.name, "세모이")
    }

    func testHangulStop() {
        hangul.start(0)
        hangul.stop()
        XCTAssertNil(hangul.keyboard)
        XCTAssertNil(hangul.automata)
    }

    func testDubeolProcessSingleChosung() {
        hangul.start(0)

        let result = hangul.process("r")
        XCTAssertTrue(result)

        let preedit = getPreeditString()
        XCTAssertEqual(preedit, "ㄱ")
    }

    func testDubeolProcessChosungJungsung() {
        hangul.start(0)

        XCTAssertTrue(hangul.process("r"))
        _ = getPreeditString()
        XCTAssertTrue(hangul.process("k"))

        let preedit = getPreeditString()
        XCTAssertEqual(preedit, "가")
    }

    func testDubeolProcessCompleteCharacter() {
        hangul.start(0)

        XCTAssertTrue(hangul.process("r"))
        _ = getPreeditString()
        XCTAssertTrue(hangul.process("k"))
        _ = getPreeditString()
        XCTAssertTrue(hangul.process("s"))

        let preedit = getPreeditString()
        XCTAssertEqual(preedit, "간")
    }

    func testDubeolProcessNonHangul() {
        hangul.start(0)

        let result = hangul.process("1")
        XCTAssertFalse(result)
    }

    func testDubeolProcessDoubleChosung() {
        hangul.start(0)

        XCTAssertTrue(hangul.process("R"))
        _ = getPreeditString()
        XCTAssertTrue(hangul.process("k"))

        let preedit = getPreeditString()
        XCTAssertEqual(preedit, "까")
    }

    func testDubeolProcessComplexJungsung() {
        hangul.start(0)

        XCTAssertTrue(hangul.process("r"))
        _ = getPreeditString()
        XCTAssertTrue(hangul.process("h"))
        _ = getPreeditString()
        XCTAssertTrue(hangul.process("k"))

        let preedit = getPreeditString()
        XCTAssertEqual(preedit, "과")
    }

    func testDubeolProcessComplexJongsung() {
        hangul.start(0)

        XCTAssertTrue(hangul.process("e"))
        _ = getPreeditString()
        XCTAssertTrue(hangul.process("k"))
        _ = getPreeditString()
        XCTAssertTrue(hangul.process("f"))
        _ = getPreeditString()
        XCTAssertTrue(hangul.process("r"))

        let preedit = getPreeditString()
        XCTAssertEqual(preedit, "닭")
    }

    func testSemoiProcessSingleChosung() {
        hangul.start(1)

        let result = hangul.process("k")
        XCTAssertTrue(result)

        let preedit = getPreeditString()
        XCTAssertEqual(preedit, "ㄱ")
    }

    func testSemoiProcessChosungJungsung() {
        hangul.start(1)

        XCTAssertTrue(hangul.process("k"))
        _ = getPreeditString()
        XCTAssertTrue(hangul.process("f"))

        let preedit = getPreeditString()
        XCTAssertEqual(preedit, "가")
    }

    func testSemoiProcessDoubleChosung() {
        hangul.start(keyboard: KeyboardSemoi(clock: FakeClock()))

        XCTAssertTrue(hangul.process("k"))
        _ = getPreeditString()
        XCTAssertTrue(hangul.process("j"))
        _ = getPreeditString()
        XCTAssertTrue(hangul.process("f"))

        let preedit = getPreeditString()
        XCTAssertEqual(preedit, "까")
    }

    func testSemoiProcessNonHangul() {
        hangul.start(1)

        let result = hangul.process("1")
        XCTAssertFalse(result)
    }

    func testBackspaceWithContent() {
        hangul.start(0)

        hangul.process("r")
        _ = getPreeditString()
        hangul.process("k")
        _ = getPreeditString()

        let result = hangul.backspace()
        XCTAssertTrue(result)

        let preedit = getPreeditString()
        XCTAssertEqual(preedit, "ㄱ")
    }

    func testBackspaceEmptyBuffer() {
        hangul.start(0)

        let result = hangul.backspace()
        XCTAssertFalse(result)
    }

    func testBackspaceMultiple() {
        hangul.start(0)

        hangul.process("r")
        _ = getPreeditString()
        hangul.process("k")
        _ = getPreeditString()
        hangul.process("s")
        _ = getPreeditString()

        XCTAssertTrue(hangul.backspace())
        XCTAssertEqual(getPreeditString(), "가")

        XCTAssertTrue(hangul.backspace())
        XCTAssertEqual(getPreeditString(), "ㄱ")

        XCTAssertTrue(hangul.backspace())
        XCTAssertEqual(getPreeditString(), "")

        XCTAssertFalse(hangul.backspace())
    }

    func testFlushWithContent() {
        hangul.start(0)

        hangul.process("r")
        _ = getPreeditString()
        hangul.process("k")
        _ = getPreeditString()

        hangul.flush()

        let committed = getCommittedString()
        XCTAssertEqual(committed, "가")
    }

    func testFlushEmptyBuffer() {
        hangul.start(0)

        hangul.flush()

        let committed = getCommittedString()
        XCTAssertEqual(committed, "")
    }

    func testIsHangulDubeol() {
        hangul.start(0)

        XCTAssertTrue(hangul.isHangul("r"))
        XCTAssertTrue(hangul.isHangul("k"))
        XCTAssertFalse(hangul.isHangul("1"))
    }

    func testIsHangulSemoi() {
        hangul.start(1)

        XCTAssertTrue(hangul.isHangul("k"))
        XCTAssertTrue(hangul.isHangul("f"))
        XCTAssertFalse(hangul.isHangul("1"))
    }

    func testAdditionalDubeol() {
        hangul.start(0)

        XCTAssertNil(hangul.additional("p"))
    }

    func testAdditionalSemoi() {
        hangul.start(1)

        XCTAssertEqual(hangul.additional("p"), ";")
        XCTAssertEqual(hangul.additional("P"), ":")
        XCTAssertEqual(hangul.additional("L"), ".")
    }

    func testAbbreviationProcess() {
        hangul.start(1)

        let result = hangul.processAbbreviation("nz")
        XCTAssertTrue(result)

        let committed = getCommittedString()
        XCTAssertEqual(committed, "사람")
    }

    func testAbbreviationProcessNotFound() {
        hangul.start(1)

        let result = hangul.processAbbreviation("xyz123")
        XCTAssertFalse(result)
    }

    func testAbbreviationFlushBeforeInsert() {
        hangul.start(1)

        hangul.process("k")
        _ = getPreeditString()

        hangul.processAbbreviation("yz")

        let committed = getCommittedString()
        XCTAssertTrue(committed.contains("마음"))
    }

    func testGetCommitClearsBuffer() {
        hangul.start(0)

        hangul.process("r")
        hangul.process("k")
        hangul.flush()

        _ = getCommittedString()

        let second = getCommittedString()
        XCTAssertEqual(second, "")
    }

    func testGetPreeditClearsBuffer() {
        hangul.start(0)

        hangul.process("r")

        _ = getPreeditString()

        let second = getPreeditString()
        XCTAssertEqual(second, "")
    }

    func testKeyboardFactoryCreateDubeol() {
        let dubeol = KeyboardFactory.create(.dubeol)
        XCTAssertEqual(dubeol.name, "두벌식")
    }

    func testKeyboardFactoryCreateSemoi() {
        let semoi = KeyboardFactory.create(.semoi)
        XCTAssertEqual(semoi.name, "세모이")
    }

    func testKeyboardFactoryGetDubeolKeyboard() {
        _ = KeyboardFactory.create(.dubeol)
        let dubeol = KeyboardFactory.getDubeolKeyboard()
        XCTAssertNotNil(dubeol)
        XCTAssertEqual(dubeol?.name, "두벌식")
    }

    func testDubeolMultipleCharacters() {
        hangul.start(0)
        for key in ["g", "k"] {
            hangul.process(key)
            _ = getPreeditString()
        }
        hangul.process("s")
        XCTAssertEqual(getCommittedString(), "")
        XCTAssertEqual(getPreeditString(), "한")

        hangul.process("r")
        XCTAssertEqual(getCommittedString(), "한")
        XCTAssertEqual(getPreeditString(), "ㄱ")
    }

    func testStartWithInvalidType() {
        hangul.start(99)
        XCTAssertNotNil(hangul.keyboard)
        XCTAssertEqual(hangul.keyboard?.name, "두벌식")
    }

    func testDubeolCompleteWordHangul() {
        hangul.start(0)

        hangul.process("g")
        hangul.process("k")
        hangul.process("s")

        hangul.flush()
        let result = getCommittedString()
        XCTAssertEqual(result, "한")
    }

    func testSemoiCompleteWordHan() {
        hangul.start(1)

        hangul.process("h")
        _ = getPreeditString()
        hangul.process("f")
        _ = getPreeditString()
        hangul.process("s")

        hangul.flush()
        let result = getCommittedString()
        XCTAssertEqual(result, "한")
    }
}

final class HangulIntegrationTests: XCTestCase {
    func testDubeolTypingSequence() {
        let hangul = Hangul()
        hangul.start(0)

        let inputs = ["g", "k", "s", "r", "m", "f"]

        for input in inputs {
            _ = hangul.process(input)
        }

        hangul.flush()

        let committed = hangul.consumeCommit()
        XCTAssertEqual(String(utf16CodeUnits: committed, count: committed.count), "한글")

        hangul.stop()
    }

    func testSemoiTypingSequence() {
        let hangul = Hangul()
        hangul.start(1)

        _ = hangul.process("h")
        _ = hangul.consumePreedit()
        _ = hangul.process("f")
        _ = hangul.consumePreedit()
        _ = hangul.process("s")

        hangul.flush()

        let committed = hangul.consumeCommit()
        let result = String(utf16CodeUnits: committed, count: committed.count)
        XCTAssertEqual(result, "한")

        hangul.stop()
    }

    func testKeyboardSwitching() {
        let hangul = Hangul()

        hangul.start(0)
        XCTAssertEqual(hangul.keyboard?.name, "두벌식")

        _ = hangul.process("r")
        hangul.flush()

        hangul.stop()
        hangul.start(1)
        XCTAssertEqual(hangul.keyboard?.name, "세모이")

        _ = hangul.process("k")
        hangul.flush()

        hangul.stop()
    }
}
