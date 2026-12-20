import XCTest

final class FakeClock: TimeProvider {
    var time: TimeInterval = 1000

    func now() -> TimeInterval { time }

    func advance(ms: Double) { time += ms / 1000 }
}

final class KeyboardDubeolTests: XCTestCase {

    var keyboard: KeyboardDubeol!
    var clock: FakeClock!

    override func setUp() {
        super.setUp()
        clock = FakeClock()
        keyboard = KeyboardDubeol(clock: clock)
    }

    private func typed(_ keys: [(String, Double)]) -> String {
        let hangul = Hangul()
        hangul.start(keyboard: keyboard)
        for (key, gap) in keys {
            clock.advance(ms: gap)
            XCTAssertTrue(hangul.process(key), key)
        }
        hangul.flush()
        let committed = hangul.consumeCommit()
        return String(utf16CodeUnits: committed, count: committed.count)
    }

    override func tearDown() {
        keyboard = nil
        super.tearDown()
    }

    func testKeyboardName() {
        XCTAssertEqual(keyboard.name, "두벌식")
    }

    func testChosungLayout() {
        XCTAssertEqual(keyboard.chosungLayout["r"], Chosung.Giyuk)
        XCTAssertEqual(keyboard.chosungLayout["s"], Chosung.Nien)
        XCTAssertEqual(keyboard.chosungLayout["e"], Chosung.Digek)
        XCTAssertEqual(keyboard.chosungLayout["f"], Chosung.Riel)
        XCTAssertEqual(keyboard.chosungLayout["a"], Chosung.Miem)
        XCTAssertEqual(keyboard.chosungLayout["q"], Chosung.Biep)
        XCTAssertEqual(keyboard.chosungLayout["t"], Chosung.Siot)
        XCTAssertEqual(keyboard.chosungLayout["d"], Chosung.Yieng)
        XCTAssertEqual(keyboard.chosungLayout["w"], Chosung.Jiek)
        XCTAssertEqual(keyboard.chosungLayout["c"], Chosung.Chiek)
        XCTAssertEqual(keyboard.chosungLayout["z"], Chosung.Kiyuk)
        XCTAssertEqual(keyboard.chosungLayout["x"], Chosung.Tigek)
        XCTAssertEqual(keyboard.chosungLayout["v"], Chosung.Piep)
        XCTAssertEqual(keyboard.chosungLayout["g"], Chosung.Hiek)

        XCTAssertEqual(keyboard.chosungLayout["R"], Chosung.SsGiyuk)
        XCTAssertEqual(keyboard.chosungLayout["E"], Chosung.SsDigek)
        XCTAssertEqual(keyboard.chosungLayout["Q"], Chosung.SsBiep)
        XCTAssertEqual(keyboard.chosungLayout["T"], Chosung.SsSiot)
        XCTAssertEqual(keyboard.chosungLayout["W"], Chosung.SsJiek)
    }

    func testJungsungLayout() {
        XCTAssertEqual(keyboard.jungsungLayout["k"], Jungsung.A)
        XCTAssertEqual(keyboard.jungsungLayout["j"], Jungsung.Eo)
        XCTAssertEqual(keyboard.jungsungLayout["h"], Jungsung.O)
        XCTAssertEqual(keyboard.jungsungLayout["n"], Jungsung.U)
        XCTAssertEqual(keyboard.jungsungLayout["m"], Jungsung.Eu)
        XCTAssertEqual(keyboard.jungsungLayout["l"], Jungsung.I)
        XCTAssertEqual(keyboard.jungsungLayout["o"], Jungsung.Ae)
        XCTAssertEqual(keyboard.jungsungLayout["p"], Jungsung.E)

        XCTAssertEqual(keyboard.jungsungLayout["i"], Jungsung.Ya)
        XCTAssertEqual(keyboard.jungsungLayout["u"], Jungsung.Yeo)
        XCTAssertEqual(keyboard.jungsungLayout["y"], Jungsung.Yo)
        XCTAssertEqual(keyboard.jungsungLayout["b"], Jungsung.Yu)

        XCTAssertEqual(keyboard.jungsungLayout["hk"], Jungsung.Wa)
        XCTAssertEqual(keyboard.jungsungLayout["ho"], Jungsung.Wae)
        XCTAssertEqual(keyboard.jungsungLayout["hl"], Jungsung.Oe)
        XCTAssertEqual(keyboard.jungsungLayout["nj"], Jungsung.Weo)
        XCTAssertEqual(keyboard.jungsungLayout["np"], Jungsung.We)
        XCTAssertEqual(keyboard.jungsungLayout["nl"], Jungsung.Wi)
        XCTAssertEqual(keyboard.jungsungLayout["ml"], Jungsung.Yi)

        XCTAssertEqual(keyboard.jungsungLayout["O"], Jungsung.Yae)
        XCTAssertEqual(keyboard.jungsungLayout["P"], Jungsung.Ye)
    }

    func testJongsungLayout() {
        XCTAssertEqual(keyboard.jongsungLayout["r"], Jongsung.Kiyeok)
        XCTAssertEqual(keyboard.jongsungLayout["s"], Jongsung.Nieun)
        XCTAssertEqual(keyboard.jongsungLayout["e"], Jongsung.Tikeut)
        XCTAssertEqual(keyboard.jongsungLayout["f"], Jongsung.Rieul)
        XCTAssertEqual(keyboard.jongsungLayout["a"], Jongsung.Mieum)
        XCTAssertEqual(keyboard.jongsungLayout["q"], Jongsung.Pieup)
        XCTAssertEqual(keyboard.jongsungLayout["t"], Jongsung.Sios)
        XCTAssertEqual(keyboard.jongsungLayout["d"], Jongsung.Ieung)
        XCTAssertEqual(keyboard.jongsungLayout["w"], Jongsung.Cieuc)
        XCTAssertEqual(keyboard.jongsungLayout["c"], Jongsung.Chieuch)
        XCTAssertEqual(keyboard.jongsungLayout["z"], Jongsung.Khieukh)
        XCTAssertEqual(keyboard.jongsungLayout["x"], Jongsung.Thieuth)
        XCTAssertEqual(keyboard.jongsungLayout["v"], Jongsung.Phieuph)
        XCTAssertEqual(keyboard.jongsungLayout["g"], Jongsung.Hieuh)

        XCTAssertEqual(keyboard.jongsungLayout["R"], Jongsung.Ssangkiyeok)
        XCTAssertEqual(keyboard.jongsungLayout["T"], Jongsung.Ssangsios)

        XCTAssertEqual(keyboard.jongsungLayout["rt"], Jongsung.Kiyeoksios)
        XCTAssertEqual(keyboard.jongsungLayout["sw"], Jongsung.Nieuncieuc)
        XCTAssertEqual(keyboard.jongsungLayout["sg"], Jongsung.Nieunhieuh)
        XCTAssertEqual(keyboard.jongsungLayout["fr"], Jongsung.Rieulkiyeok)
        XCTAssertEqual(keyboard.jongsungLayout["fa"], Jongsung.Rieulmieum)
        XCTAssertEqual(keyboard.jongsungLayout["fq"], Jongsung.Rieulpieup)
        XCTAssertEqual(keyboard.jongsungLayout["ft"], Jongsung.Rieulsios)
        XCTAssertEqual(keyboard.jongsungLayout["fx"], Jongsung.Rieulthieuth)
        XCTAssertEqual(keyboard.jongsungLayout["fv"], Jongsung.Rieulphieuph)
        XCTAssertEqual(keyboard.jongsungLayout["fg"], Jongsung.Rieulhieuh)
        XCTAssertEqual(keyboard.jongsungLayout["qt"], Jongsung.Pieupsios)
    }

    func testIsHangulChosung() {
        XCTAssertTrue(keyboard.isHangul("r"))
        XCTAssertTrue(keyboard.isHangul("R"))
        XCTAssertTrue(keyboard.isHangul("s"))
        XCTAssertTrue(keyboard.isHangul("g"))
    }

    func testIsHangulJungsung() {
        XCTAssertTrue(keyboard.isHangul("k"))
        XCTAssertTrue(keyboard.isHangul("l"))
        XCTAssertTrue(keyboard.isHangul("m"))
    }

    func testIsHangulNonHangul() {
        XCTAssertFalse(keyboard.isHangul("1"))
        XCTAssertFalse(keyboard.isHangul("2"))
        XCTAssertFalse(keyboard.isHangul("."))
        XCTAssertFalse(keyboard.isHangul(","))
        XCTAssertFalse(keyboard.isHangul(" "))
    }

    func testChosungProc() {
        var comp = Composition()
        let current = ["r"]

        let result = keyboard.chosungProc(comp: &comp, nobreak: false, current: current, i: 0)
        XCTAssertTrue(result)
    }

    func testChosungProcAfterJungsung() {
        var comp = Composition()
        comp.chosung = "r"
        comp.jungsung = "k"
        let current = ["s"]

        let result = keyboard.chosungProc(comp: &comp, nobreak: false, current: current, i: 0)
        XCTAssertFalse(result)
    }

    func testJungsungProc() {
        var comp = Composition()
        comp.chosung = "r"
        let current = ["k"]

        let result = keyboard.jungsungProc(comp: &comp, nobreak: false, current: current, i: 0)
        XCTAssertTrue(result)
    }

    func testJungsungProcComplexVowel() {
        var comp = Composition()
        comp.chosung = "r"
        comp.jungsung = "h"
        let current = ["k"]

        let result = keyboard.jungsungProc(comp: &comp, nobreak: false, current: current, i: 0)
        XCTAssertTrue(result)
    }

    func testJongsungProc() {
        var comp = Composition()
        comp.chosung = "r"
        comp.jungsung = "k"
        let current = ["s"]

        let result = keyboard.jongsungProc(comp: &comp, nobreak: false, current: current, i: 0)
        XCTAssertTrue(result)
    }

    func testJongsungProcWithoutJungsung() {
        var comp = Composition()
        comp.chosung = "r"
        let current = ["s"]

        let result = keyboard.jongsungProc(comp: &comp, nobreak: false, current: current, i: 0)
        XCTAssertFalse(result)
    }

    func testJongsungProcComplexJongsung() {
        var comp = Composition()
        comp.chosung = "e"
        comp.jungsung = "k"
        comp.jongsung = "f"
        let current = ["r"]

        let result = keyboard.jongsungProc(comp: &comp, nobreak: false, current: current, i: 0)
        XCTAssertTrue(result)
    }

    func testNormalizationNFC() {
        var comp = Composition()
        comp.chosung = "r"
        comp.jungsung = "k"

        let result = keyboard.normalization(comp)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0], 0xAC00)
    }

    func testNormalizationNFCWithJongsung() {
        var comp = Composition()
        comp.chosung = "r"
        comp.jungsung = "k"
        comp.jongsung = "s"

        let result = keyboard.normalization(comp)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0], 0xAC04)
    }

    func testNormalizationNFD() {
        var comp = Composition()
        comp.chosung = "r"

        let result = keyboard.normalization(comp)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0], Hohwan.KIYEOK.rawValue)
    }

    func testSetDoubleConsonantEnabled() {
        keyboard.setDoubleConsonant(true)

        XCTAssertEqual(keyboard.chosungLayout["rr"], Chosung.SsGiyuk)
        XCTAssertEqual(keyboard.chosungLayout["tt"], Chosung.SsSiot)
    }

    func testStandardDubeolDoesNotReorderOrMergeVowels() {
        XCTAssertEqual(typed([("n", 0), ("n", 50), ("z", 50), ("z", 50)]), "ㅜㅜㅋㅋ")
        XCTAssertEqual(typed([("k", 0), ("r", 50), ("k", 50)]), "ㅏ가")
        XCTAssertEqual(typed([("p", 0), ("p", 50)]), "ㅔㅔ")
        XCTAssertEqual(typed([("o", 0), ("o", 50)]), "ㅐㅐ")
        XCTAssertEqual(typed([("d", 0), ("k", 50), ("s", 50), ("k", 50)]), "아나")
    }

    func testReorderTakesConsonantAfterVowelAsInitialAndMergesVowels() {
        keyboard.setReorder(true)
        XCTAssertEqual(typed([("n", 0), ("n", 50), ("z", 50), ("z", 50)]), "ㅜ쿸")
        XCTAssertEqual(typed([("k", 0), ("r", 50), ("k", 50)]), "가ㅏ")
        XCTAssertEqual(typed([("p", 0), ("p", 50)]), "ㅖ")
        XCTAssertEqual(typed([("o", 0), ("o", 50)]), "ㅒ")
        keyboard.setReorder(false)
        XCTAssertEqual(typed([("n", 0), ("z", 50)]), "ㅜㅋ")
    }

    func testSettingsChangeFollowingKeyboardButNotFixedOne() {
        let settings = OptHandler.shared
        settings.dubeolReorder = 1
        defer {
            settings.dubeolReorder = 0
            NotificationCenter.default.post(name: .dubeolReorderDidChange, object: nil, userInfo: ["value": 0])
        }
        let following = KeyboardDubeol(clock: clock)
        let standard = KeyboardDubeol(clock: clock, fixedReorder: false)
        keyboard = following
        XCTAssertEqual(typed([("k", 0), ("r", 50), ("k", 50)]), "가ㅏ")
        keyboard = standard
        XCTAssertEqual(typed([("k", 0), ("r", 50), ("k", 50)]), "ㅏ가")
        NotificationCenter.default.post(name: .dubeolReorderDidChange, object: nil, userInfo: ["value": 0])
        keyboard = following
        XCTAssertEqual(typed([("k", 0), ("r", 50), ("k", 50)]), "ㅏ가")
        NotificationCenter.default.post(name: .dubeolReorderDidChange, object: nil, userInfo: ["value": 1])
        keyboard = standard
        XCTAssertEqual(typed([("p", 0), ("p", 50)]), "ㅔㅔ")
    }

    func testSetDoubleConsonantDisabled() {
        keyboard.setDoubleConsonant(false)

        XCTAssertEqual(keyboard.chosungLayout["R"], Chosung.SsGiyuk)
        XCTAssertEqual(keyboard.chosungLayout["T"], Chosung.SsSiot)
    }

    func testInputTimingRecording() {
        keyboard.timingManager.recordKeyInput()
        keyboard.timingManager.recordKeyInput()
        keyboard.timingManager.recordKeyInput()

        XCTAssertEqual(keyboard.timingManager.inputTimes.count, 3)
    }

    func testConsumeInputTimes() {
        keyboard.timingManager.recordKeyInput()
        keyboard.timingManager.recordKeyInput()
        keyboard.timingManager.recordKeyInput()

        keyboard.timingManager.consumeInputTimes(2)
        XCTAssertEqual(keyboard.timingManager.inputTimes.count, 1)
    }

    func testClearInputTimes() {
        keyboard.timingManager.recordKeyInput()
        keyboard.timingManager.recordKeyInput()

        keyboard.timingManager.clearInputTimes()
        XCTAssertTrue(keyboard.timingManager.inputTimes.isEmpty)
    }

    func testRemoveLastInputTime() {
        keyboard.timingManager.recordKeyInput()
        keyboard.timingManager.recordKeyInput()

        keyboard.timingManager.removeLastInputTime()
        XCTAssertEqual(keyboard.timingManager.inputTimes.count, 1)
    }

    func testDoubleConsonantInJongsungAllowedWhenSlow() {
        keyboard.setDoubleConsonant(true)

        var comp = Composition()
        comp.chosung = "a"
        comp.jungsung = "k"
        comp.jongsung = "f"

        let result = keyboard.jongsungProc(comp: &comp, nobreak: false, current: ["r"], i: 0)
        XCTAssertTrue(result, "느린 입력 시 겹받침(ㄺ) 조합 가능해야 함")
    }

    func testDoubleTapJongsungNeedsThreshold() {
        keyboard.setDoubleConsonant(true)
        keyboard.timingManager.doubleKeyThreshold = 150

        XCTAssertEqual(typed([("a", 0), ("k", 50), ("r", 50), ("r", 50)]), "맊")
        XCTAssertEqual(typed([("a", 0), ("k", 50), ("r", 50), ("r", 500)]), "막ㄱ")
    }

    func testDoubleTapChosungNeedsThreshold() {
        keyboard.setDoubleConsonant(true)
        keyboard.timingManager.doubleKeyThreshold = 150

        XCTAssertEqual(typed([("r", 0), ("r", 50), ("k", 50)]), "까")
        XCTAssertEqual(typed([("r", 0), ("r", 1000), ("k", 50)]), "ㄱ가")
    }

    func testDoubleConsonantOverflowInFallback() {
        keyboard.setDoubleConsonant(true)
        keyboard.timingManager.doubleKeyThreshold = 150

        var comp = Composition()
        comp.chosung = "a"
        comp.jungsung = "k"
        comp.jongsung = "fr"

        for _ in 0..<5 {
            clock.advance(ms: 50)
            keyboard.timingManager.recordKeyInput()
        }

        let current = ["a", "k", "f", "r", "r"]
        keyboard.fallbackProc(comp: &comp, current: current, i: 4)

        XCTAssertTrue(comp.done)
        XCTAssertEqual(comp.jongsung, "f")
    }

    func testDoubleTapAfterCompoundJongsungStartsNextSyllable() {
        keyboard.setDoubleConsonant(true)
        keyboard.timingManager.doubleKeyThreshold = 150

        XCTAssertEqual(typed([("a", 0), ("k", 50), ("f", 50), ("r", 50), ("r", 50), ("k", 50)]), "말까")
        XCTAssertEqual(typed([("a", 0), ("k", 50), ("f", 50), ("r", 50), ("r", 500), ("k", 50)]), "맑가")
    }

    func testNfdChosungOnly() {
        var comp = Composition()
        comp.chosung = "r"

        let result = keyboard.nfd(comp)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0], Hohwan.KIYEOK.rawValue)
    }

    func testNfdChosungJungsung() {
        var comp = Composition()
        comp.chosung = "r"
        comp.jungsung = "k"

        let result = keyboard.nfd(comp)
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result[0], Hohwan.KIYEOK.rawValue)
        XCTAssertEqual(result[1], Hohwan.A.rawValue)
    }

    func testNfdChosungJungsungJongsung() {
        var comp = Composition()
        comp.chosung = "r"
        comp.jungsung = "k"
        comp.jongsung = "s"

        let result = keyboard.nfd(comp)
        XCTAssertEqual(result.count, 3)
        XCTAssertEqual(result[0], Hohwan.KIYEOK.rawValue)
        XCTAssertEqual(result[1], Hohwan.A.rawValue)
        XCTAssertEqual(result[2], Hohwan.NIEUN.rawValue)
    }

    func testCompleteCharacterGa() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["r", "k"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "가")
    }

    func testCompleteCharacterGan() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["r", "k", "s"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "간")
    }

    func testCompleteCharacterGwa() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["r", "h", "k"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "과")
    }

    func testCompleteCharacterDak() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["e", "k", "f", "r"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "닭")
    }

    func testCompleteCharacterKka() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["R", "k"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "까")
    }

    func testCompleteCharacterHan() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["g", "k", "s"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "한")
    }

    func testCompleteCharacterGul() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["r", "m", "f"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "글")
    }

    func testCompleteCharacterSsal() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["T", "k", "f"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "쌀")
    }

    func testCompleteCharacterIss() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["d", "l", "T"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "있")
    }

    func testShiftQNotInJongsung() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["r", "k", "Q"])

        XCTAssertTrue(comp.done, "Shift+Q 입력 시 글자 완성되어야 함")
        XCTAssertEqual(comp.chosung, "r")
        XCTAssertEqual(comp.jungsung, "k")
        XCTAssertTrue(comp.jongsung.isEmpty, "ㅃ는 종성으로 들어가면 안 됨")
    }

    func testShiftWNotInJongsung() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["r", "k", "W"])

        XCTAssertTrue(comp.done)
        XCTAssertTrue(comp.jongsung.isEmpty, "ㅉ는 종성으로 들어가면 안 됨")
    }

    func testShiftENotInJongsung() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["r", "k", "E"])

        XCTAssertTrue(comp.done)
        XCTAssertTrue(comp.jongsung.isEmpty, "ㄸ는 종성으로 들어가면 안 됨")
    }

    func testShiftQAfterComplexJongsung() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["e", "k", "f", "r", "Q"])

        XCTAssertTrue(comp.done)
        XCTAssertEqual(comp.jongsung, "fr", "기존 겹받침 ㄺ 유지")
    }

    func testLowercaseQStillValidJongsung() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["r", "k", "q"])

        XCTAssertFalse(comp.done)
        XCTAssertEqual(comp.jongsung, "q")
    }

    func testLowercaseWStillValidJongsung() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["r", "k", "w"])

        XCTAssertFalse(comp.done)
        XCTAssertEqual(comp.jongsung, "w")
    }

    func testLowercaseEStillValidJongsung() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["r", "k", "e"])

        XCTAssertFalse(comp.done)
        XCTAssertEqual(comp.jongsung, "e")
    }
}
