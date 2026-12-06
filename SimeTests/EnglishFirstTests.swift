import XCTest

final class EnglishFirstDetectorTests: XCTestCase {
    private var detector: EnglishFirstDetector!
    private let free = EnglishFirstContext(previous: nil, commandPosition: false)

    override func setUp() {
        super.setUp()
        var lists = EnglishFirstLists.builtin
        lists.commands = ["rm", "dd", "cc", "go"]
        detector = EnglishFirstDetector(lists: lists)
    }

    private func verdict(_ core: String, _ context: EnglishFirstContext? = nil) -> TokenVerdict {
        detector.verdict(core: core, context: context ?? free)
    }

    func testKoreanWordsBecomeHangul() {
        XCTAssertEqual(verdict("dkssud"), .hangul("안녕"))
        XCTAssertEqual(verdict("rkatkgkqslek"), .hangul("감사합니다"))
        XCTAssertEqual(verdict("goTek"), .hangul("했다"))
        XCTAssertEqual(verdict("dhksfy"), .hangul("완료"))
    }

    func testStrayJamoStaysEnglish() {
        for word in ["ls", "cd", "z", "x", "j", "k", "nvim", "hello", "exit", "is", "in", "it", "on", "up", "of"] {
            XCTAssertEqual(verdict(word), .english, word)
        }
    }

    func testEnglishWordsThatComposeStayEnglish() {
        for word in ["the", "and", "check", "git", "dog"] {
            XCTAssertEqual(verdict(word), .english, word)
        }
    }

    func testConventionalUppercaseStaysEnglish() {
        XCTAssertEqual(verdict("AI"), .english)
        XCTAssertEqual(verdict("Cmd"), .english)
    }

    func testNonLetterTokensStayEnglish() {
        XCTAssertEqual(verdict("path/to"), .english)
        XCTAssertEqual(verdict("10kg"), .english)
        XCTAssertEqual(verdict("don't"), .english)
    }

    func testJamoExpressions() {
        let expected = [
            "zzz": "ㅋㅋㅋ", "gg": "ㅎㅎ", "dd": "ㅇㅇ", "qq": "ㅂㅂ", "ee": "ㄷㄷ", "rr": "ㄱㄱ", "ss": "ㄴㄴ",
            "fd": "ㄹㅇ", "xx": "ㅌㅌ", "cc": "ㅊㅊ", "gd": "ㅎㅇ", "nn": "ㅜㅜ", "bb": "ㅠㅠ", "nmn": "ㅜㅡㅜ",
            "n.n": "ㅜ.ㅜ", "zzgg": "ㅋㅋㅎㅎ",
        ]
        for (keys, jamo) in expected {
            XCTAssertEqual(verdict(keys), .hangul(jamo), keys)
        }
    }

    func testCommandPositionKeepsCommands() {
        let command = EnglishFirstContext(previous: nil, commandPosition: true)
        XCTAssertEqual(verdict("rm", command), .english)
        XCTAssertEqual(verdict("dd", command), .english)
        XCTAssertEqual(verdict("cc", command), .english)
        XCTAssertEqual(verdict("dkssud", command), .hangul("안녕"))
    }

    func testAmbiguousWordsFollowPreviousLanguage() {
        XCTAssertEqual(verdict("rm"), .hangul("그"))
        XCTAssertEqual(verdict("to"), .hangul("새"))
        let afterEnglish = EnglishFirstContext(previous: .english, commandPosition: false)
        XCTAssertEqual(verdict("rm", afterEnglish), .english)
        XCTAssertEqual(verdict("to", afterEnglish), .english)
        let afterHangul = EnglishFirstContext(previous: .hangul, commandPosition: false)
        XCTAssertEqual(verdict("to", afterHangul), .hangul("새"))
    }

    func testParticleAfterEnglish() {
        XCTAssertEqual(verdict("gitdms"), .hangul("은", keep: 3))
        XCTAssertEqual(verdict("PRdmf"), .hangul("을", keep: 2))
        XCTAssertEqual(verdict("githubdp"), .hangul("에", keep: 6))
        XCTAssertEqual(verdict("nvimdptj"), .hangul("에서", keep: 4))
    }

    func testSingleLetterBeforeParticle() {
        XCTAssertEqual(verdict("zfmf"), .hangul("를", keep: 1))
        XCTAssertEqual(verdict("cdlrh"), .hangul("이고", keep: 1))
        XCTAssertEqual(verdict("isms"), .hangul("는", keep: 1))
    }

    func testShiftRolloverInsideWord() {
        XCTAssertEqual(verdict("TKfkd"), .hangul("싸랑"))
        XCTAssertEqual(verdict("goTDj"), .hangul("했어"))
        XCTAssertEqual(verdict("TL"), .hangul("씨"))
        XCTAssertEqual(verdict("AI"), .english)
        XCTAssertEqual(verdict("TLS"), .english)
        XCTAssertEqual(verdict("GitHub"), .english)
    }

    func testJamoRunBesideKorean() {
        XCTAssertEqual(verdict("whgekzzz"), .hangul("좋다ㅋㅋㅋ"))
        XCTAssertEqual(verdict("zzwlsWk"), .hangul("ㅋㅋ진짜"))
        XCTAssertEqual(verdict("dkssudbb"), .hangul("안녕ㅠㅠ"))
        XCTAssertEqual(verdict("sun"), .english)
        XCTAssertEqual(verdict("buzz"), .english)
    }

    func testUserLists() {
        detector.lists.userEnglish = ["dot"]
        detector.lists.userHangul = ["the"]
        XCTAssertEqual(verdict("dot"), .english)
        XCTAssertEqual(verdict("the"), .hangul("솓"))
    }

    func testOpposite() {
        XCTAssertEqual(detector.opposite(of: .english, core: "ls"), .hangul("니"))
        XCTAssertEqual(detector.opposite(of: .english, core: "cd"), .hangul("ㅊㅇ"))
        XCTAssertEqual(detector.opposite(of: .hangul("안녕"), core: "dkssud"), .english)
        XCTAssertEqual(detector.opposite(of: .english, core: "a/b"), .english)
    }

    func testStrictDubeol() {
        for keys in ["dkssud", "rkatkgkqslek", "goTek", "dhksfy", "tkfkadl", "rk", "dfr"] {
            XCTAssertEqual(StrictDubeol.isComplete(keys), keys != "dfr", keys)
        }
        for keys in ["ls", "cd", "z", "nvim", "kd", "rr", "", "a1"] {
            XCTAssertFalse(StrictDubeol.isComplete(keys), keys)
        }
        XCTAssertTrue(StrictDubeol.isComplete("dlfr"))
        XCTAssertTrue(StrictDubeol.isComplete("ekfrdl"))
    }

    func testParsedToken() {
        let token = ParsedToken("(dkssud).")
        XCTAssertEqual(token.leading, "(")
        XCTAssertEqual(token.core, "dkssud")
        XCTAssertEqual(token.trailing, ").")
    }
}

final class EnglishFirstSessionTests: XCTestCase {
    private var session: EnglishFirstSession!

    override func setUp() {
        super.setUp()
        var lists = EnglishFirstLists.builtin
        lists.commands = ["rm", "ls"]
        session = EnglishFirstSession(detector: EnglishFirstDetector(lists: lists))
    }

    private func type(_ text: String, at time: TimeInterval = 0) {
        for ch in text {
            XCTAssertEqual(session.handle(.character(ch, shift: ch.isUppercase, time: time)), .pass)
        }
    }

    private func space(shift: Bool = false, at time: TimeInterval = 10) -> SessionAction {
        session.handle(.space(shift: shift, time: time))
    }

    func testConvertsOnSpace() {
        type("dkssud")
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
    }

    func testEnglishPassesThrough() {
        type("ls")
        XCTAssertEqual(space(), .pass)
        XCTAssertEqual(session.handle(.space(shift: false, time: 11)), .pass)
    }

    func testEnterAndTabConvertBeforeSendingKey() {
        type("dkssud")
        XCTAssertEqual(session.handle(.enter([])), .rewrite(delete: 6, insert: "안녕", then: .enter([])))
        type("dkssud")
        XCTAssertEqual(session.handle(.tab([])), .rewrite(delete: 6, insert: "안녕", then: .tab([])))
    }

    func testModifiedEnterKeepsModifiers() {
        type("dkssud")
        XCTAssertEqual(session.handle(.enter(.shift)), .rewrite(delete: 6, insert: "안녕", then: .enter(.shift)))
        type("dkssud")
        XCTAssertEqual(session.handle(.enter(.option)), .rewrite(delete: 6, insert: "안녕", then: .enter(.option)))
        type("ls")
        XCTAssertEqual(session.handle(.enter(.shift)), .pass)
    }

    func testPunctuationAroundToken() {
        type("dkssud.")
        XCTAssertEqual(space(), .rewrite(delete: 7, insert: "안녕. ", then: nil))
        type("(dkssud)")
        XCTAssertEqual(space(), .rewrite(delete: 7, insert: "안녕) ", then: nil))
    }

    func testParticleRewritesOnlyParticle() {
        type("gitdms")
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "은 ", then: nil))
    }

    func testShiftSpaceFlipsLastToken() {
        type("dkssud")
        _ = space()
        XCTAssertEqual(space(shift: true, at: 11), .rewrite(delete: 3, insert: "dkssud ", then: nil))
        XCTAssertEqual(space(shift: true, at: 12), .rewrite(delete: 7, insert: "안녕 ", then: nil))
    }

    func testShiftSpaceCommitsOppositeOfCurrentToken() {
        type("dkssud")
        XCTAssertEqual(space(shift: true), .insert(" "))
        type("ls")
        XCTAssertEqual(space(shift: true), .rewrite(delete: 2, insert: "니 ", then: nil))
    }

    func testShiftSpaceWithNothingPasses() {
        XCTAssertEqual(space(shift: true), .pass)
        type("dkssud")
        _ = space()
        _ = session.handle(.reset)
        XCTAssertEqual(space(shift: true, at: 11), .pass)
    }

    func testShiftRolloverIsPlainSpace() {
        type("g", at: 1.0)
        XCTAssertEqual(session.handle(.character("O", shift: true, time: 1.0)), .pass)
        XCTAssertEqual(space(shift: true, at: 1.1), .rewrite(delete: 2, insert: "햬 ", then: nil))
    }

    func testBackspaceEditsToken() {
        type("dkssudx")
        _ = session.handle(.backspace)
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
    }

    func testPreview() {
        type("dkssud")
        XCTAssertEqual(session.preview()?.text, "안녕")
        XCTAssertEqual(session.preview()?.converts, true)
        _ = session.handle(.reset)
        type("the")
        XCTAssertEqual(session.preview()?.text, "솓")
        XCTAssertEqual(session.preview()?.converts, false)
        _ = session.handle(.reset)
        type("ls")
        XCTAssertNil(session.preview())
    }

    func testCommandPositionInTerminal() {
        session.isTerminal = true
        type("rm")
        XCTAssertEqual(space(), .pass)
        type("rm")
        XCTAssertEqual(space(), .pass)
        _ = session.handle(.enter([]))
        type("ls")
        _ = space()
        type("|")
        _ = space()
        type("rm")
        XCTAssertEqual(space(), .pass)
    }

    func testOutsideTerminalAmbiguousWordIsHangul() {
        type("rm")
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "그 ", then: nil))
        type("tkfkadl")
        XCTAssertEqual(space(), .rewrite(delete: 7, insert: "사람이 ", then: nil))
    }

    func testEnglishContextKeepsShortWords() {
        type("go")
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "해 ", then: nil))
        _ = session.handle(.enter([]))
        type("want")
        _ = space()
        type("to")
        XCTAssertEqual(space(), .pass)
    }
}
