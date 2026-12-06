import XCTest

final class EnglishFirstDetectorTests: XCTestCase {
    private var detector: EnglishFirstDetector!

    override func setUp() {
        super.setUp()
        detector = EnglishFirstDetector(lists: .builtin)
    }

    private func verdict(_ core: String) -> TokenVerdict {
        detector.verdict(core: core)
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

    func testContextWords() {
        let korean = ["rm": "그", "to": "새", "so": "내", "go": "해", "god": "행", "dir": "약", "cmd": "층", "cls": "친",
                      "did": "양", "cp": "체", "du": "여", "gh": "호", "sh": "노", "dd": "ㅇㅇ", "cc": "ㅊㅊ", "fd": "ㄹㅇ"]
        for (keys, hangul) in korean {
            XCTAssertTrue(detector.isContextWord(keys), keys)
            XCTAssertEqual(detector.contextVerdict(core: keys, hangul: true), .hangul(hangul), keys)
            XCTAssertEqual(detector.contextVerdict(core: keys, hangul: false), .english, keys)
        }
        XCTAssertFalse(detector.isContextWord("Go"))
        XCTAssertFalse(detector.isContextWord("ls"))
        detector.lists.userEnglish = ["rm"]
        XCTAssertFalse(detector.isContextWord("rm"))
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
            "zzz": "ㅋㅋㅋ", "zzzzzzzzzzzzzzzzzzzz": "ㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋ",
            "gg": "ㅎㅎ", "dd": "ㅇㅇ", "qq": "ㅂㅂ", "ee": "ㄷㄷ", "rr": "ㄱㄱ", "ss": "ㄴㄴ",
            "fd": "ㄹㅇ", "xx": "ㅌㅌ", "cc": "ㅊㅊ", "gd": "ㅎㅇ", "nn": "ㅜㅜ", "bb": "ㅠㅠ", "nmn": "ㅜㅡㅜ",
            "n.n": "ㅜ.ㅜ", "zzgg": "ㅋㅋㅎㅎ",
        ]
        for (keys, jamo) in expected {
            XCTAssertEqual(verdict(keys), .hangul(jamo), keys)
        }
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
        XCTAssertEqual(verdict("ask"), .english)
    }

    func testShiftRolloverInsideWord() {
        XCTAssertEqual(verdict("TKfkd"), .hangul("싸랑"))
        XCTAssertEqual(verdict("goTDj"), .hangul("했어"))
        XCTAssertEqual(verdict("TL"), .hangul("씨"))
        XCTAssertEqual(verdict("AI"), .english)
        XCTAssertEqual(verdict("TLS"), .english)
        XCTAssertEqual(verdict("TODO"), .english)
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

    func testCandidatesCycle() {
        XCTAssertEqual(detector.candidates(core: "ask"), [.english, .hangul("나", keep: 1), .hangul("ㅁ나")])
        XCTAssertEqual(detector.next(after: .english, core: "ask"), .hangul("나", keep: 1))
        XCTAssertEqual(detector.next(after: .hangul("나", keep: 1), core: "ask"), .hangul("ㅁ나"))
        XCTAssertEqual(detector.next(after: .hangul("ㅁ나"), core: "ask"), .english)
        XCTAssertEqual(detector.next(after: .hangul("안녕"), core: "dkssud"), .english)
        XCTAssertEqual(detector.next(after: .english, core: "ls"), .hangul("니"))
        XCTAssertEqual(detector.next(after: .english, core: "a/b"), .english)
    }

    func testStrictDubeol() {
        for keys in ["dkssud", "rkatkgkqslek", "goTek", "dhksfy", "tkfkadl", "rk", "dlfr", "ekfrdl"] {
            XCTAssertTrue(StrictDubeol.isComplete(keys), keys)
        }
        for keys in ["ls", "cd", "z", "nvim", "kd", "rr", "", "a1", "dfr"] {
            XCTAssertFalse(StrictDubeol.isComplete(keys), keys)
        }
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
        session = EnglishFirstSession(detector: EnglishFirstDetector(lists: .builtin))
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
        XCTAssertEqual(space(at: 11), .pass)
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

    func testMoveKeyConvertsBeforeMoving() {
        type("dkssud")
        XCTAssertEqual(session.handle(.move(0x7B, [.function, .numericPad])),
                       .rewrite(delete: 6, insert: "안녕", then: .move(0x7B, [.function, .numericPad])))
        type("ls")
        XCTAssertEqual(session.handle(.move(0x7E, .shift)), .pass)
        type("dkssud")
        _ = space()
        _ = session.handle(.move(0x7B, []))
        XCTAssertEqual(space(shift: true, at: 11), .pass)
        XCTAssertEqual(session.token, "")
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

    func testShiftSpaceCyclesLastToken() {
        type("dkssud")
        _ = space()
        XCTAssertEqual(space(shift: true, at: 11), .rewrite(delete: 3, insert: "dkssud ", then: nil))
        XCTAssertEqual(space(shift: true, at: 12), .rewrite(delete: 7, insert: "안녕 ", then: nil))
    }

    func testShiftSpaceCyclesThroughParticleSplit() {
        type("ask")
        XCTAssertEqual(space(), .pass)
        XCTAssertEqual(space(shift: true, at: 11), .rewrite(delete: 3, insert: "나 ", then: nil))
        XCTAssertEqual(space(shift: true, at: 12), .rewrite(delete: 3, insert: "ㅁ나 ", then: nil))
        XCTAssertEqual(space(shift: true, at: 13), .rewrite(delete: 3, insert: "ask ", then: nil))
    }

    func testShiftSpaceCommitsNextCandidateOfCurrentToken() {
        type("dkssud")
        XCTAssertEqual(space(shift: true), .insert(" "))
        type("ls")
        XCTAssertEqual(space(shift: true), .rewrite(delete: 2, insert: "니 ", then: nil))
        type("ask")
        XCTAssertEqual(space(shift: true), .rewrite(delete: 2, insert: "나 ", then: nil))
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

    func testContextWordFollowsNextWord() {
        type("rm")
        XCTAssertEqual(space(), .pass)
        type("-rf")
        XCTAssertEqual(space(), .pass)
        _ = session.handle(.reset)
        type("rm")
        XCTAssertEqual(session.preview()?.text, "그")
        XCTAssertEqual(session.preview()?.converts, false)
        XCTAssertEqual(space(), .pass)
        type("vkdlf")
        XCTAssertEqual(space(), .rewrite(delete: 8, insert: "그 파일 ", then: nil))
        type("go")
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "해 ", then: nil))
    }

    func testContextWordFollowsPreviousWord() {
        type("dlrj")
        _ = space()
        type("go")
        XCTAssertEqual(session.preview()?.converts, true)
        XCTAssertEqual(session.handle(.enter([])), .rewrite(delete: 2, insert: "해", then: .enter([])))
        type("go")
        XCTAssertEqual(session.handle(.enter([])), .pass)
        type("git")
        _ = space()
        type("to")
        XCTAssertEqual(space(), .pass)
        type("origin")
        XCTAssertEqual(space(), .pass)
    }

    func testContextWordBeforeNextWordWithEnter() {
        type("go")
        _ = space()
        type("qhk")
        XCTAssertEqual(session.handle(.enter([])), .rewrite(delete: 6, insert: "해 봐", then: .enter([])))
    }

    func testShiftSpaceDecidesPendingContextWord() {
        type("rm")
        _ = space()
        XCTAssertEqual(space(shift: true, at: 11), .rewrite(delete: 3, insert: "그 ", then: nil))
        type("vkdlf")
        XCTAssertEqual(space(at: 12), .rewrite(delete: 5, insert: "파일 ", then: nil))
    }

    func testPendingDroppedByReset() {
        type("rm")
        _ = space()
        _ = session.handle(.reset)
        type("vkdlf")
        XCTAssertEqual(space(), .rewrite(delete: 5, insert: "파일 ", then: nil))
    }

    func testEspansoTriggerStaysEnglish() {
        type(";go")
        XCTAssertEqual(space(), .pass)
        XCTAssertNil(session.preview())
    }
}
