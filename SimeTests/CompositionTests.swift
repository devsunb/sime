import XCTest

final class CompositionTests: XCTestCase {
    func testCompositionInitialState() {
        let comp = Composition()
        XCTAssertEqual(comp.chosung, "")
        XCTAssertEqual(comp.jungsung, "")
        XCTAssertEqual(comp.jongsung, "")
        XCTAssertFalse(comp.done)
        XCTAssertEqual(comp.size, 0)
    }

    func testCompositionSize() {
        var comp = Composition()

        comp.chosung = "r"
        XCTAssertEqual(comp.size, 1)

        comp.jungsung = "k"
        XCTAssertEqual(comp.size, 2)

        comp.jongsung = "r"
        XCTAssertEqual(comp.size, 3)

        comp.jungsung = "hk"
        XCTAssertEqual(comp.size, 4)
    }

    func testCompositionDebugString() {
        var comp = Composition()
        comp.chosung = "r"
        comp.jungsung = "k"
        comp.jongsung = "r"

        XCTAssertEqual(comp.debugDescription, "[r] [k] [r]")
    }

    func testCompositionDoneFlag() {
        var comp = Composition()
        XCTAssertFalse(comp.done)

        comp.done = true
        XCTAssertTrue(comp.done)
    }
}

final class AutomataTests: XCTestCase {
    func testAutomataInitialization() {
        let keyboard = KeyboardDubeol()
        let automata = Automata(keyboard)

        XCTAssertTrue(automata.current.isEmpty)
    }

    func testAutomataCompositeEmpty() {
        let keyboard = KeyboardDubeol()
        let automata = Automata(keyboard)

        let comp = automata.composite(current: [])
        XCTAssertEqual(comp.size, 0)
        XCTAssertFalse(comp.done)
    }

    func testAutomataConsume() {
        let keyboard = KeyboardDubeol()
        var automata = Automata(keyboard)

        automata.current = ["r", "k", "t"]
        keyboard.timingManager.recordKeyInput()
        keyboard.timingManager.recordKeyInput()
        keyboard.timingManager.recordKeyInput()

        var comp = Composition()
        comp.chosung = "r"
        comp.jungsung = "k"

        automata.consume(comp)
        XCTAssertEqual(automata.current.count, 1)
        XCTAssertEqual(automata.current.first, "t")
    }

    func testDubeolCompositeSingleChosung() {
        let keyboard = KeyboardDubeol()
        let automata = Automata(keyboard)

        let comp = automata.composite(current: ["r"])
        XCTAssertEqual(comp.chosung, "r")
        XCTAssertEqual(comp.jungsung, "")
        XCTAssertEqual(comp.jongsung, "")
    }

    func testDubeolCompositeChosungJungsung() {
        let keyboard = KeyboardDubeol()
        let automata = Automata(keyboard)

        let comp = automata.composite(current: ["r", "k"])
        XCTAssertEqual(comp.chosung, "r")
        XCTAssertEqual(comp.jungsung, "k")
        XCTAssertEqual(comp.jongsung, "")
    }

    func testDubeolCompositeChosungJungsungJongsung() {
        let keyboard = KeyboardDubeol()
        let automata = Automata(keyboard)

        let comp = automata.composite(current: ["r", "k", "s"])
        XCTAssertEqual(comp.chosung, "r")
        XCTAssertEqual(comp.jungsung, "k")
        XCTAssertEqual(comp.jongsung, "s")
    }

    func testDubeolCompositeComplexJungsung() {
        let keyboard = KeyboardDubeol()
        let automata = Automata(keyboard)

        let comp = automata.composite(current: ["r", "h", "k"])
        XCTAssertEqual(comp.chosung, "r")
        XCTAssertEqual(comp.jungsung, "hk")
        XCTAssertEqual(comp.jongsung, "")
    }

    func testDubeolCompositeComplexJongsung() {
        let keyboard = KeyboardDubeol()
        let automata = Automata(keyboard)

        let comp = automata.composite(current: ["e", "k", "f", "r"])
        XCTAssertEqual(comp.chosung, "e")
        XCTAssertEqual(comp.jungsung, "k")
        XCTAssertEqual(comp.jongsung, "fr")
    }

    func testDubeolCompositeDoubleCho() {
        let keyboard = KeyboardDubeol()
        let automata = Automata(keyboard)

        let comp = automata.composite(current: ["R"])
        XCTAssertEqual(comp.chosung, "R")
        XCTAssertEqual(comp.jungsung, "")
        XCTAssertEqual(comp.jongsung, "")
    }

    func testDubeolCompositeDoubleJungsung() {
        let keyboard = KeyboardDubeol()
        let automata = Automata(keyboard)

        let comp = automata.composite(current: ["r", "O"])
        XCTAssertEqual(comp.chosung, "r")
        XCTAssertEqual(comp.jungsung, "O")
        XCTAssertEqual(comp.jongsung, "")
    }

    func testSemoiCompositeSingleChosung() {
        let keyboard = KeyboardSemoi(clock: FakeClock())
        let automata = Automata(keyboard)

        let comp = automata.composite(current: ["k"])
        XCTAssertEqual(comp.chosung, "k")
        XCTAssertEqual(comp.jungsung, "")
        XCTAssertEqual(comp.jongsung, "")
    }

    func testSemoiCompositeDoubleChosung() {
        let keyboard = KeyboardSemoi(clock: FakeClock())
        let automata = Automata(keyboard)

        let comp = automata.composite(current: ["k", "j"])
        XCTAssertEqual(comp.chosung, "kj")
        XCTAssertEqual(comp.jungsung, "")
        XCTAssertEqual(comp.jongsung, "")
    }

    func testSemoiCompositeChosungJungsung() {
        let keyboard = KeyboardSemoi(clock: FakeClock())
        let automata = Automata(keyboard)

        let comp = automata.composite(current: ["k", "f"])
        XCTAssertEqual(comp.chosung, "k")
        XCTAssertEqual(comp.jungsung, "f")
        XCTAssertEqual(comp.jongsung, "")
    }

    func testSemoiCompositeChosungJungsungJongsung() {
        let keyboard = KeyboardSemoi(clock: FakeClock())
        let automata = Automata(keyboard)

        let comp = automata.composite(current: ["k", "f", "s"])
        XCTAssertEqual(comp.chosung, "k")
        XCTAssertEqual(comp.jungsung, "f")
        XCTAssertEqual(comp.jongsung, "s")
    }

    func testSemoiCompositeComplexJungsung() {
        let keyboard = KeyboardSemoi(clock: FakeClock())
        let automata = Automata(keyboard)

        let comp = automata.composite(current: ["k", "v", "f"])
        XCTAssertEqual(comp.chosung, "k")
        XCTAssertEqual(comp.jungsung, "vf")
        XCTAssertEqual(comp.jongsung, "")
    }

    func testSemoiCompositeComplexJongsung() {
        let keyboard = KeyboardSemoi(clock: FakeClock())
        let automata = Automata(keyboard)

        let comp = automata.composite(current: ["i", "f", "e", "x"])
        XCTAssertEqual(comp.chosung, "i")
        XCTAssertEqual(comp.jungsung, "f")
        XCTAssertEqual(comp.jongsung, "ex")
    }

    func testAutomataRunWithCompletedCharacter() {
        let keyboard = KeyboardDubeol()
        var automata = Automata(keyboard)

        keyboard.timingManager.clearInputDelta()
        automata.current = ["r", "k", "s", "k"]

        keyboard.timingManager.recordKeyInput()
        keyboard.timingManager.recordKeyInput()
        keyboard.timingManager.recordKeyInput()
        keyboard.timingManager.recordKeyInput()

        let comp = automata.run()
        XCTAssertTrue(comp.done)
        XCTAssertEqual(comp.chosung, "r")
        XCTAssertEqual(comp.jungsung, "k")
        XCTAssertEqual(comp.jongsung, "")
    }
}
