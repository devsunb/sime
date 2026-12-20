import XCTest

final class KeyboardSemoiTests: XCTestCase {

    var keyboard: KeyboardSemoi!
    var clock: FakeClock!

    override func setUp() {
        super.setUp()
        clock = FakeClock()
        keyboard = KeyboardSemoi(clock: clock)
    }

    override func tearDown() {
        keyboard = nil
        super.tearDown()
    }

    func testKeyboardName() {
        XCTAssertEqual(keyboard.name, "세모이")
    }

    func testChosungLayoutBasic() {
        XCTAssertEqual(keyboard.chosungLayout["k"], Chosung.Giyuk)
        XCTAssertEqual(keyboard.chosungLayout["u"], Chosung.Nien)
        XCTAssertEqual(keyboard.chosungLayout["i"], Chosung.Digek)
        XCTAssertEqual(keyboard.chosungLayout["m"], Chosung.Riel)
        XCTAssertEqual(keyboard.chosungLayout["y"], Chosung.Miem)
        XCTAssertEqual(keyboard.chosungLayout["o"], Chosung.Biep)
        XCTAssertEqual(keyboard.chosungLayout["n"], Chosung.Siot)
        XCTAssertEqual(keyboard.chosungLayout["j"], Chosung.Yieng)
        XCTAssertEqual(keyboard.chosungLayout["l"], Chosung.Jiek)
        XCTAssertEqual(keyboard.chosungLayout["h"], Chosung.Hiek)
    }

    func testChosungLayoutDouble() {
        XCTAssertEqual(keyboard.chosungLayout["kj"], Chosung.SsGiyuk)
        XCTAssertEqual(keyboard.chosungLayout["jk"], Chosung.SsGiyuk)
        XCTAssertEqual(keyboard.chosungLayout["ij"], Chosung.SsDigek)
        XCTAssertEqual(keyboard.chosungLayout["ji"], Chosung.SsDigek)
        XCTAssertEqual(keyboard.chosungLayout["oj"], Chosung.SsBiep)
        XCTAssertEqual(keyboard.chosungLayout["jo"], Chosung.SsBiep)
        XCTAssertEqual(keyboard.chosungLayout["nj"], Chosung.SsSiot)
        XCTAssertEqual(keyboard.chosungLayout["jn"], Chosung.SsSiot)
        XCTAssertEqual(keyboard.chosungLayout["lj"], Chosung.SsJiek)
        XCTAssertEqual(keyboard.chosungLayout["jl"], Chosung.SsJiek)
    }

    func testChosungLayoutAspirated() {
        XCTAssertEqual(keyboard.chosungLayout["lh"], Chosung.Chiek)
        XCTAssertEqual(keyboard.chosungLayout["hl"], Chosung.Chiek)
        XCTAssertEqual(keyboard.chosungLayout["ih"], Chosung.Tigek)
        XCTAssertEqual(keyboard.chosungLayout["hi"], Chosung.Tigek)
        XCTAssertEqual(keyboard.chosungLayout["kh"], Chosung.Kiyuk)
        XCTAssertEqual(keyboard.chosungLayout["hk"], Chosung.Kiyuk)
        XCTAssertEqual(keyboard.chosungLayout["oh"], Chosung.Piep)
        XCTAssertEqual(keyboard.chosungLayout["ho"], Chosung.Piep)
    }

    func testJungsungLayoutBasic() {
        XCTAssertEqual(keyboard.jungsungLayout["f"], Jungsung.A)
        XCTAssertEqual(keyboard.jungsungLayout["r"], Jungsung.Eo)
        XCTAssertEqual(keyboard.jungsungLayout["c"], Jungsung.E)
        XCTAssertEqual(keyboard.jungsungLayout["t"], Jungsung.Yeo)
        XCTAssertEqual(keyboard.jungsungLayout["v"], Jungsung.O)
        XCTAssertEqual(keyboard.jungsungLayout["."], Jungsung.O)
        XCTAssertEqual(keyboard.jungsungLayout["b"], Jungsung.U)
        XCTAssertEqual(keyboard.jungsungLayout["g"], Jungsung.Eu)
        XCTAssertEqual(keyboard.jungsungLayout["d"], Jungsung.I)
    }

    func testJungsungLayoutComplex() {
        XCTAssertEqual(keyboard.jungsungLayout["fd"], Jungsung.Ae)
        XCTAssertEqual(keyboard.jungsungLayout["df"], Jungsung.Ae)
        XCTAssertEqual(keyboard.jungsungLayout["gv"], Jungsung.Ya)
        XCTAssertEqual(keyboard.jungsungLayout["vg"], Jungsung.Ya)
        XCTAssertEqual(keyboard.jungsungLayout["vf"], Jungsung.Wa)
        XCTAssertEqual(keyboard.jungsungLayout["fv"], Jungsung.Wa)
        XCTAssertEqual(keyboard.jungsungLayout["rb"], Jungsung.Weo)
        XCTAssertEqual(keyboard.jungsungLayout["br"], Jungsung.Weo)
        XCTAssertEqual(keyboard.jungsungLayout["gd"], Jungsung.Yi)
        XCTAssertEqual(keyboard.jungsungLayout["dg"], Jungsung.Yi)
    }

    func testJungsungLayoutYo() {
        XCTAssertEqual(keyboard.jungsungLayout["v."], Jungsung.Yo)
        XCTAssertEqual(keyboard.jungsungLayout[".v"], Jungsung.Yo)
        XCTAssertEqual(keyboard.jungsungLayout["fr"], Jungsung.Yo)
        XCTAssertEqual(keyboard.jungsungLayout["rf"], Jungsung.Yo)
    }

    func testJongsungLayoutBasic() {
        XCTAssertEqual(keyboard.jongsungLayout["x"], Jongsung.Kiyeok)
        XCTAssertEqual(keyboard.jongsungLayout["s"], Jongsung.Nieun)
        XCTAssertEqual(keyboard.jongsungLayout["e"], Jongsung.Rieul)
        XCTAssertEqual(keyboard.jongsungLayout["z"], Jongsung.Mieum)
        XCTAssertEqual(keyboard.jongsungLayout["w"], Jongsung.Pieup)
        XCTAssertEqual(keyboard.jongsungLayout["q"], Jongsung.Sios)
        XCTAssertEqual(keyboard.jongsungLayout["a"], Jongsung.Ieung)
    }

    func testJongsungLayoutDouble() {
        XCTAssertEqual(keyboard.jongsungLayout["xa"], Jongsung.Ssangkiyeok)
        XCTAssertEqual(keyboard.jongsungLayout["ax"], Jongsung.Ssangkiyeok)
        XCTAssertEqual(keyboard.jongsungLayout["qa"], Jongsung.Ssangsios)
        XCTAssertEqual(keyboard.jongsungLayout["aq"], Jongsung.Ssangsios)
        XCTAssertEqual(keyboard.jongsungLayout[";"], Jongsung.Ssangsios)
    }

    func testJongsungLayoutComplex() {
        XCTAssertEqual(keyboard.jongsungLayout["xq"], Jongsung.Kiyeoksios)
        XCTAssertEqual(keyboard.jongsungLayout["qx"], Jongsung.Kiyeoksios)
        XCTAssertEqual(keyboard.jongsungLayout["eq"], Jongsung.Rieulsios)
        XCTAssertEqual(keyboard.jongsungLayout["qe"], Jongsung.Rieulsios)
        XCTAssertEqual(keyboard.jongsungLayout["ew"], Jongsung.Rieulpieup)
        XCTAssertEqual(keyboard.jongsungLayout["we"], Jongsung.Rieulpieup)
        XCTAssertEqual(keyboard.jongsungLayout["ex"], Jongsung.Rieulkiyeok)
        XCTAssertEqual(keyboard.jongsungLayout["xe"], Jongsung.Rieulkiyeok)
    }

    func testJongsungLayoutWithSemicolon() {
        XCTAssertEqual(keyboard.jongsungLayout["e;"], Jongsung.Cieuc)
        XCTAssertEqual(keyboard.jongsungLayout[";e"], Jongsung.Cieuc)
        XCTAssertEqual(keyboard.jongsungLayout["q;"], Jongsung.Chieuch)
        XCTAssertEqual(keyboard.jongsungLayout[";q"], Jongsung.Chieuch)
        XCTAssertEqual(keyboard.jongsungLayout["x;"], Jongsung.Khieukh)
        XCTAssertEqual(keyboard.jongsungLayout[";x"], Jongsung.Khieukh)
    }

    func testEtcLayout() {
        XCTAssertEqual(keyboard.etcLayout["p"], ";")
        XCTAssertEqual(keyboard.etcLayout["P"], ":")
        XCTAssertEqual(keyboard.etcLayout["L"], ".")
    }

    func testIsHangulChosung() {
        XCTAssertTrue(keyboard.isHangul("k"))
        XCTAssertTrue(keyboard.isHangul("u"))
        XCTAssertTrue(keyboard.isHangul("h"))
    }

    func testIsHangulJungsung() {
        XCTAssertTrue(keyboard.isHangul("f"))
        XCTAssertTrue(keyboard.isHangul("d"))
        XCTAssertTrue(keyboard.isHangul("g"))
        XCTAssertTrue(keyboard.isHangul("v"))
        XCTAssertTrue(keyboard.isHangul("."))
    }

    func testIsHangulJongsung() {
        XCTAssertTrue(keyboard.isHangul("x"))
        XCTAssertTrue(keyboard.isHangul("s"))
        XCTAssertTrue(keyboard.isHangul("e"))
    }

    func testIsHangulNonHangul() {
        XCTAssertFalse(keyboard.isHangul("1"))
        XCTAssertFalse(keyboard.isHangul("2"))
        XCTAssertFalse(keyboard.isHangul(" "))
    }

    func testAbbreviationsExist() {
        XCTAssertFalse(keyboard.abbreviations.isEmpty)
        XCTAssertGreaterThan(keyboard.abbreviations.count, 800)
    }

    func testAbbreviationsSample() {
        XCTAssertEqual(keyboard.abbreviations["nz"], "사람")
        XCTAssertEqual(keyboard.abbreviations["yz"], "마음")
        XCTAssertEqual(keyboard.abbreviations["is"], "다른 ")
        XCTAssertEqual(keyboard.abbreviations["hs"], "한국")
        XCTAssertEqual(keyboard.abbreviations["gkv"], "그곳")
        XCTAssertEqual(keyboard.abbreviations["kms"], "그런 ")
    }

    func testAbbreviationsKeysAreSorted() {
        for key in keyboard.abbreviations.keys {
            let sorted = String(key.sorted())
            XCTAssertEqual(key, sorted, "약어 키 '\(key)'가 정렬되어 있지 않음 (정렬: '\(sorted)')")
        }
    }

    func testCompleteCharacterGa() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["k", "f"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "가")
    }

    func testCompleteCharacterGan() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["k", "f", "s"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "간")
    }

    func testCompleteCharacterKka() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["k", "j", "f"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "까")
    }

    func testCompleteCharacterHan() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["h", "f", "s"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "한")
    }

    func testCompleteCharacterGul() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["k", "g", "e"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "글")
    }

    func testCompleteCharacterGwa() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["k", "v", "f"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "과")
    }

    func testCompleteCharacterMoachigiOrder() {
        let automata = Automata(keyboard)

        let comp1 = automata.composite(current: ["k", "f"])
        let comp2 = automata.composite(current: ["f", "k"])

        let str1 = String(utf16CodeUnits: keyboard.normalization(comp1), count: keyboard.normalization(comp1).count)
        let str2 = String(utf16CodeUnits: keyboard.normalization(comp2), count: keyboard.normalization(comp2).count)

        XCTAssertEqual(str1, "가")
        XCTAssertEqual(str2, "가")
    }

    func testCompleteCharacterDak() {
        let automata = Automata(keyboard)
        let comp = automata.composite(current: ["i", "f", "e", "x"])

        let normalized = keyboard.normalization(comp)
        let str = String(utf16CodeUnits: normalized, count: normalized.count)
        XCTAssertEqual(str, "닭")
    }

    func testSettingsUseEmptiedTestDomain() {
        XCTAssertEqual(OptHandler.suiteNameInUse, OptHandler.testSuiteName)
    }

    func testInputDeltaThresholdDefault() {
        XCTAssertEqual(keyboard.timingManager.inputDeltaThreshold, 150)
    }

    func testInputDeltaOverAfterUpdate() {
        keyboard.timingManager.updateInputDelta()
        clock.advance(ms: 100)
        keyboard.timingManager.updateInputDelta()
        XCTAssertFalse(keyboard.timingManager.isInputDeltaOver())
        clock.advance(ms: 200)
        keyboard.timingManager.updateInputDelta()
        XCTAssertTrue(keyboard.timingManager.isInputDeltaOver())
    }

    func testClearInputDelta() {
        keyboard.timingManager.updateInputDelta()
        keyboard.timingManager.updateInputDelta()
        keyboard.timingManager.clearInputDelta()
        XCTAssertTrue(keyboard.timingManager.isInputDeltaOver())
    }

    func testNormalizationNFC() {
        var comp = Composition()
        comp.chosung = "k"
        comp.jungsung = "f"

        let result = keyboard.normalization(comp)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0], 0xAC00)
    }

    func testNormalizationNFCWithJongsung() {
        var comp = Composition()
        comp.chosung = "k"
        comp.jungsung = "f"
        comp.jongsung = "s"

        let result = keyboard.normalization(comp)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0], 0xAC04)
    }

    func testNormalizationNFD() {
        var comp = Composition()
        comp.chosung = "k"

        let result = keyboard.normalization(comp)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0], Hohwan.KIYEOK.rawValue)
    }

    func testChosungProcBasic() {
        var comp = Composition()
        let current = ["k"]

        let result = keyboard.chosungProc(comp: &comp, nobreak: false, current: current, i: 0)
        XCTAssertTrue(result)
    }

    func testChosungProcDouble() {
        var comp = Composition()
        comp.chosung = "k"
        let current = ["j"]

        clock.advance(ms: 100)
        XCTAssertTrue(keyboard.chosungProc(comp: &comp, nobreak: false, current: current, i: 0))
        XCTAssertFalse(comp.done)
        clock.advance(ms: 200)
        XCTAssertFalse(keyboard.chosungProc(comp: &comp, nobreak: false, current: current, i: 0))
        XCTAssertTrue(comp.done)
    }

    func testJungsungProcBasic() {
        var comp = Composition()
        comp.chosung = "k"
        let current = ["f"]

        let result = keyboard.jungsungProc(comp: &comp, nobreak: false, current: current, i: 0)
        XCTAssertTrue(result)
    }

    func testJongsungProcBasic() {
        var comp = Composition()
        comp.chosung = "k"
        comp.jungsung = "f"
        let current = ["s"]

        let result = keyboard.jongsungProc(comp: &comp, nobreak: false, current: current, i: 0)
        XCTAssertTrue(result)
    }

    func testAdditionalCharacter() {
        XCTAssertEqual(keyboard.etcLayout["p"], ";")
        XCTAssertEqual(keyboard.etcLayout["P"], ":")
    }
}
