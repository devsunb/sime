import InputMethodKit
import XCTest

final class AutoSwitchDetectorTests: XCTestCase {
    func testDubeolKeysReverseHangul() {
        XCTAssertEqual(DubeolKeys.keys(for: "안녕하세요"), "dkssudgktpdy")
        XCTAssertEqual(DubeolKeys.keys(for: "깎았다"), "RkRdkTek")
        XCTAssertEqual(DubeolKeys.keys(for: "괜찮아"), "rhoscksgdk")
        XCTAssertEqual(DubeolKeys.keys(for: "github에"), "githubdp")
        XCTAssertEqual(DubeolKeys.keys(for: "ㅋㅋ"), "zz")
        let detector = AutoSwitchDetector(lists: .builtin)
        for word in ["안녕하세요", "깎았다", "괜찮아", "읽었습니다", "의사", "github에", "ㅋㅋ"] {
            let parsed = ParsedToken(DubeolKeys.keys(for: word))
            let texts = detector.flipOrder(core: parsed.core).map { $0.render(parsed) }
            XCTAssertTrue(texts.contains(word), "\(word): \(texts)")
        }
    }
    private var detector: AutoSwitchDetector!

    override func setUp() {
        super.setUp()
        detector = AutoSwitchDetector(lists: .builtin)
    }

    private func verdict(_ core: String) -> TokenVerdict {
        detector.verdict(core: core)
    }

    func testKoreanWordsBecomeHangul() {
        XCTAssertEqual(verdict("dkssud"), .korean("안녕"))
        XCTAssertEqual(verdict("rkatkgkqslek"), .korean("감사합니다"))
        XCTAssertEqual(verdict("goTek"), .korean("했다"))
        XCTAssertEqual(verdict("dhksfy"), .korean("완료"))
    }

    func testStrayJamoStaysEnglish() {
        for word in ["ls", "cd", "z", "x", "j", "k", "nvim", "hello", "exit", "is", "in", "it", "on", "up", "of"] {
            XCTAssertEqual(verdict(word), .english, word)
        }
    }

    func testEnglishWordsThatComposeStayEnglish() {
        for word in ["the", "and", "check", "git", "dog", "su", "vi", "gpg", "dot"] {
            XCTAssertEqual(verdict(word), .english, word)
        }
    }

    func testWordsOverlappingCommonKoreanAreKorean() {
        let korean = ["rm": "그", "to": "새", "so": "내", "go": "해", "god": "행", "dir": "약", "cmd": "층", "cls": "친",
                      "did": "양", "cp": "체", "du": "여", "gh": "호", "sh": "노", "wn": "주", "dl": "이"]
        for (keys, hangul) in korean {
            XCTAssertEqual(verdict(keys), .korean(hangul), keys)
        }
        XCTAssertEqual(verdict("ls"), .english)
        detector.lists.userEnglish = ["rm"]
        XCTAssertEqual(verdict("rm"), .english)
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

    func testHangulAfterShortcutModifiers() {
        func converted(_ keys: String) -> String { verdict(keys).text(core: keys) }
        let expected = [
            "Opt+dhlsWhr": "Opt+왼쪽", "Cmd+dhfmsWhr": "Cmd+오른쪽", "opt+dkssud": "opt+안녕",
            "Cmd+Shift+dhlsWhr": "Cmd+Shift+왼쪽", "Opt+gks/dud": "Opt+한/영",
            "Cmd+Cfmf": "Cmd+C를", "Cmd+Rfmf": "Cmd+R를", "Cmd+F19fmf": "Cmd+F19를", "Cmd+Tabdmfh": "Cmd+Tab으로",
        ]
        for (keys, text) in expected { XCTAssertEqual(converted(keys), text) }
        let names = ["Left", "Right", "Up", "Down", "Tab", "Enter", "Return", "Space", "Esc", "Escape", "Del", "Delete",
                     "Backspace", "Home", "End", "PageUp", "PageDown", "PgUp", "PgDn", "Insert", "Ins", "Plus", "Minus",
                     "Comma", "Period", "Slash", "Click", "Drag", "Scroll", "Wheel", "F5",
                     "Opt", "Option", "Alt", "Command", "Ctrl", "Control", "Shift", "Fn", "Meta", "Super", "Hyper", "Win"]
        for name in names + names.map({ $0.lowercased() }) + "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz".map(String.init) {
            XCTAssertEqual(verdict("Cmd+" + name), .english, name)
        }
        for word in ["x+dl", "foo+dkssud", "Opt+", "Cmd++", "+Opt+", "Cmd+rk+sk"] {
            XCTAssertEqual(verdict(word), .english, word)
        }
        let order = detector.flipOrder(core: "Opt+dhlsWhr").map { $0.text(core: "Opt+dhlsWhr") }
        XCTAssertEqual(Array(order.prefix(2)), ["Opt+왼쪽", "Opt+dhlsWhr"])
        XCTAssertEqual(detector.flipOrder(core: "Cmd+ask").first?.text(core: "Cmd+ask"), "Cmd+a나")
    }

    func testJamoExpressionsStayEnglishButFlip() {
        let expected = [
            "zzz": "ㅋㅋㅋ", "zzzzzzzzzzzzzzzzzzzz": "ㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋ",
            "gg": "ㅎㅎ", "dd": "ㅇㅇ", "qq": "ㅂㅂ", "ee": "ㄷㄷ", "rr": "ㄱㄱ", "ss": "ㄴㄴ",
            "fd": "ㄹㅇ", "xx": "ㅌㅌ", "cc": "ㅊㅊ", "gd": "ㅎㅇ", "nn": "ㅜㅜ", "bb": "ㅠㅠ", "nmn": "ㅜㅡㅜ",
            "n.n": "ㅜ.ㅜ", "zzgg": "ㅋㅋㅎㅎ",
        ]
        for (keys, jamo) in expected {
            XCTAssertEqual(verdict(keys), .english, keys)
            XCTAssertEqual(detector.flipOrder(core: keys).first.map { $0.render(ParsedToken(keys)) }, jamo, keys)
        }
    }

    func testParticleAfterEnglish() {
        XCTAssertEqual(verdict("gitdms"), .korean("은", keep: 3))
        XCTAssertEqual(verdict("PRdmf"), .korean("을", keep: 2))
        XCTAssertEqual(verdict("githubdp"), .korean("에", keep: 6))
        XCTAssertEqual(verdict("nvimdptj"), .korean("에서", keep: 4))
    }

    func testSingleLetterBeforeParticle() {
        XCTAssertEqual(verdict("zfmf"), .korean("를", keep: 1))
        XCTAssertEqual(verdict("cdlrh"), .korean("이고", keep: 1))
        XCTAssertEqual(verdict("isms"), .korean("는", keep: 1))
        XCTAssertEqual(verdict("ask"), .english)
    }

    func testInflectedEnglishWordsAreNotSplit() {
        for word in ["leaks", "tweaks", "streaks", "organisms"] {
            XCTAssertEqual(verdict(word), .english, word)
        }
        XCTAssertEqual(verdict("PRaus"), .korean("면", keep: 2))
        XCTAssertEqual(verdict("tableaus"), .korean("면", keep: 5))
    }

    func testShiftRolloverInsideWord() {
        XCTAssertEqual(verdict("TKfkd"), .korean("싸랑"))
        XCTAssertEqual(verdict("goTDj"), .korean("했어"))
        XCTAssertEqual(verdict("TL"), .korean("씨"))
        XCTAssertEqual(verdict("AI"), .english)
        XCTAssertEqual(verdict("TLS"), .english)
        XCTAssertEqual(verdict("TODO"), .english)
        XCTAssertEqual(verdict("GitHub"), .english)
    }

    func testUppercaseAcronymOfShiftedKeysStaysEnglish() {
        for word in ["TOTP", "TOR", "WEP"] {
            XCTAssertEqual(verdict(word), .english, word)
        }
        XCTAssertEqual(detector.flipOrder(core: "TOR").first?.render(ParsedToken("TOR")), "썎")
        XCTAssertEqual(verdict("TO"), .korean("썌"))
    }

    func testFlipPutsWholeKoreanBeforeTypedAfterParticleSplit() {
        func order(_ keys: String) -> [String] {
            detector.flipOrder(core: keys).map { $0.render(ParsedToken(keys)) }
        }
        XCTAssertEqual(verdict("gownaus"), .korean("면", keep: 4))
        XCTAssertEqual(order("gownaus"), ["gown면", "해주면", "gownaus"])
        XCTAssertEqual(Array(order("gitdms").prefix(3)), ["git은", "햣은", "gitdms"])
        XCTAssertEqual(Array(order("PRdmf").prefix(2)), ["PR을", "PRdmf"])
        XCTAssertEqual(Array(order("rhks").prefix(2)), ["관", "rhks"])
    }

    func testUserSplitBlockKeepsWholeKorean() {
        XCTAssertEqual(verdict("gownaus"), .korean("면", keep: 4))
        XCTAssertEqual(verdict("gown"), .english)
        detector.lists.userSplitBlock = ["gown"]
        XCTAssertEqual(verdict("gown"), .korean("해주"))
        XCTAssertEqual(verdict("gownaus"), .korean("해주면"))
        XCTAssertEqual(verdict("gownrh"), .korean("해주고"))
        XCTAssertEqual(verdict("gitdms"), .korean("은", keep: 3))
    }

    func testShiftPressedEarlyInsideWord() {
        XCTAssertEqual(verdict("dLT"), .korean("있"))
        XCTAssertEqual(verdict("dLTek"), .korean("있다"))
        XCTAssertEqual(verdict("dLTDj"), .korean("있어"))
        XCTAssertEqual(verdict("APIfmf"), .korean("를", keep: 3))
        XCTAssertEqual(verdict("HTTPdycjd"), .english)
        XCTAssertEqual(verdict("NeXT"), .english)
        XCTAssertEqual(verdict("LTe"), .english)
    }

    func testJamoRunBesideKorean() {
        XCTAssertEqual(verdict("whgekzzz"), .korean("좋다ㅋㅋㅋ"))
        XCTAssertEqual(verdict("zzwlsWk"), .korean("ㅋㅋ진짜"))
        XCTAssertEqual(verdict("dkssudbb"), .korean("안녕ㅠㅠ"))
        XCTAssertEqual(verdict("sun"), .english)
        XCTAssertEqual(verdict("buzz"), .english)
    }

    func testUserLists() {
        detector.lists.userEnglish = ["dot"]
        detector.lists.userKorean = ["the"]
        XCTAssertEqual(verdict("dot"), .english)
        XCTAssertEqual(verdict("the"), .korean("솓"))
    }

    func testCandidatesCycle() {
        XCTAssertEqual(detector.candidates(core: "ask"), [.english, .korean("나", keep: 1), .korean("ㅁ나")])
        XCTAssertEqual(detector.next(after: .english, core: "ask"), .korean("나", keep: 1))
        XCTAssertEqual(detector.next(after: .korean("나", keep: 1), core: "ask"), .korean("ㅁ나"))
        XCTAssertEqual(detector.next(after: .korean("ㅁ나"), core: "ask"), .english)
        XCTAssertEqual(detector.next(after: .korean("안녕"), core: "dkssud"), .english)
        XCTAssertEqual(detector.next(after: .english, core: "ls"), .korean("니"))
        XCTAssertEqual(detector.next(after: .english, core: "a/b"), .korean("ㅁ/ㅠ"))
        XCTAssertEqual(detector.next(after: .english, core: "1+2"), .english)
    }

    func testComposerIgnoresDubeolSettings() {
        let settings = OptHandler.shared
        settings.dubeolDouble = 200
        settings.dubeolReorder = 1
        defer {
            settings.dubeolDouble = 0
            settings.dubeolReorder = 0
            NotificationCenter.default.post(name: .dubeolDoubleDidChange, object: nil, userInfo: ["value": 0])
            NotificationCenter.default.post(name: .dubeolReorderDidChange, object: nil, userInfo: ["value": 0])
        }
        let composer = DubeolComposer()
        NotificationCenter.default.post(name: .dubeolDoubleDidChange, object: nil, userInfo: ["value": 200])
        NotificationCenter.default.post(name: .dubeolReorderDidChange, object: nil, userInfo: ["value": 1])
        XCTAssertEqual(composer.compose("rrk")?.text, "ㄱ가")
        NotificationCenter.default.post(name: .dubeolReorderDidChange, object: nil, userInfo: ["value": 0])
        XCTAssertEqual(composer.compose("ls")?.text, "니")
        XCTAssertEqual(composer.compose("pp")?.text, "ㅖ")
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

final class AutoSwitchSessionTests: XCTestCase {
    private var session: AutoSwitchSession!

    override func setUp() {
        super.setUp()
        session = AutoSwitchSession(detector: AutoSwitchDetector(lists: .builtin))
    }

    private func type(_ text: String, at time: TimeInterval = 0) {
        for ch in text {
            XCTAssertEqual(session.handle(.character(ch, shift: ch.isUppercase, time: time)), .pass)
        }
    }

    private func space(shift: Bool = false, at time: TimeInterval = 10) -> SessionAction {
        session.handle(.space(shift: shift, time: time))
    }

    func testWordStaysTypedWhenRewritesCannotBeSent() {
        session.canRewrite = false
        type("dkssud")
        XCTAssertEqual(space(), .pass)
        XCTAssertTrue(session.blockedRewrite)
        type("rhks")
        XCTAssertEqual(session.handle(.flip), .consume)
        XCTAssertTrue(session.blockedRewrite)
        type("ls")
        XCTAssertEqual(space(), .pass)
        XCTAssertFalse(session.blockedRewrite)
        session.canRewrite = true
        type("dkssud")
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
        XCTAssertFalse(session.blockedRewrite)
    }

    func testFlipWithoutWordFlipsHangulBeforeCursor() {
        session.documentTail = "오늘 안녕하세오 "
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 6, insert: "dkssudgktpdh ", then: nil))
        XCTAssertEqual(session.handle(.backspace), .pass)
        XCTAssertEqual(session.handle(.backspace), .pass)
        type("y")
        XCTAssertEqual(space(), .rewrite(delete: 12, insert: "안녕하세요 ", then: nil))
    }

    func testFlipWithoutWordFlipsEnglishBeforeCursor() {
        session.documentTail = "x rhks"
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 4, insert: "관", then: nil))
        session.documentTail = "x 관"
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 1, insert: "rhks", then: nil))
        session.documentTail = "(dkssud"
        session.reset()
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 6, insert: "안녕", then: nil))
    }

    func testFlipWithoutWordNeedsWordRightBeforeCursor() {
        for tail in ["안녕\n", "안녕  ", "", "안녕)", String(repeating: "a", count: AutoSwitchSession.cursorWordLength)] {
            session.documentTail = tail
            XCTAssertEqual(session.handle(.flip), .consume, tail)
        }
        session.documentTail = nil
        XCTAssertEqual(session.handle(.flip), .consume)
        XCTAssertEqual(session.tailLength, AutoSwitchSession.cursorWordLength)
    }

    func testMergesFrontWhenTypedPartBreaks() {
        type("ud")
        XCTAssertEqual(session.preview(tail: "x dkssu", cursor: 7), "안녕")
        XCTAssertNil(session.preview(tail: "x dkssu", cursor: 7, next: "x"))
        session.documentTail = "x dkssud"
        session.documentCursor = 8
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
    }

    func testKeepsEnglishFrontWhenTypedPartIsKorean() {
        type("fmf")
        session.documentTail = "x APIfmf"
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "를 ", then: nil))
    }

    func testDoesNotMergeInsideWord() {
        type("ud")
        session.documentTail = "x dkssud"
        session.documentNext = "x"
        XCTAssertEqual(space(), .pass)
    }

    func testMergesEditedWordAndFlipsToKeepFront() {
        session.documentTail = "오늘 안녕하세오"
        session.documentCursor = 8
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 5, insert: "dkssudgktpdh", then: nil))
        XCTAssertEqual(session.editStart, 3)
        XCTAssertEqual(session.handle(.reset), .pass)
        type("gktpdy")
        session.documentTail = "오늘 dkssudgktpdy"
        session.documentCursor = 15
        XCTAssertEqual(space(), .rewrite(delete: 12, insert: "안녕하세요 ", then: nil))
        XCTAssertNil(session.editStart)
        session.documentTail = "오늘 안녕하세요 "
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 6, insert: "dkssud하세요 ", then: nil))
        session.documentTail = "오늘 dkssud하세요 "
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 4, insert: "gktpdy ", then: nil))
    }

    func testTypingInsideEditedWordStaysEnglish() {
        session.documentTail = "오늘 안녕하세오"
        session.documentCursor = 8
        _ = session.handle(.flip)
        XCTAssertEqual(session.handle(.reset), .pass)
        type("tp")
        session.documentTail = "오늘 dkssudgktp"
        session.documentCursor = 13
        session.documentNext = "d"
        XCTAssertEqual(session.stat(after: session.handle(.move(0x7C, []))), "keep reason=inside-edit")
        XCTAssertEqual(session.editStart, 3)
    }

    func testEditStartIsForgottenElsewhere() {
        session.documentTail = "오늘 안녕하세오"
        session.documentCursor = 8
        _ = session.handle(.flip)
        XCTAssertEqual(session.handle(.reset), .pass)
        type("dkssud")
        session.documentTail = "end dkssud"
        session.documentCursor = 40
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
        XCTAssertNil(session.editStart)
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
        type("(dkssud")
        XCTAssertEqual(paren(")"), .rewrite(delete: 6, insert: "안녕)", then: nil))
        XCTAssertEqual(space(), .pass)
    }

    private func paren(_ ch: Character) -> SessionAction {
        session.handle(.character(ch, shift: true, time: 0))
    }

    func testParenthesesEndWord() {
        type("tjfwjd")
        XCTAssertEqual(paren("("), .rewrite(delete: 6, insert: "설정(", then: nil))
        type("config")
        XCTAssertEqual(paren(")"), .pass)
        type("dmf")
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "을 ", then: nil))
        type("(dkssud")
        XCTAssertEqual(session.token, "(dkssud")
        XCTAssertEqual(paren(")"), .rewrite(delete: 6, insert: "안녕)", then: nil))
        type("f")
        XCTAssertEqual(paren("("), .pass)
        type("x")
        XCTAssertEqual(paren(")"), .pass)
        XCTAssertEqual(session.token, "")
    }

    func testDocumentLagsWhileAppInsertsLate() {
        type("dkssud")
        session.documentTail = "❯ 안녕 "
        XCTAssertTrue(session.documentLags)
        session.documentTail = "❯ dks"
        XCTAssertTrue(session.documentLags)
        session.documentTail = "❯ dkssud"
        XCTAssertFalse(session.documentLags)
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
        type("idkssud")
        session.documentTail = "x dkssud"
        XCTAssertFalse(session.documentLags)
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
        type("dkssud")
        session.documentTail = nil
        XCTAssertFalse(session.documentLags)
    }

    func testBoundaryAfterWaitTimeoutTrustsTypedKeys() {
        type("dkssud")
        session.documentTail = "❯ dks"
        XCTAssertTrue(session.documentLags)
        XCTAssertEqual(session.handle(.space(shift: false, time: 10), documentCaughtUp: false),
                       .rewrite(delete: 6, insert: "안녕 ", then: nil))
        type("idkssud")
        session.documentTail = "x dkssud"
        XCTAssertEqual(session.handle(.space(shift: false, time: 11), documentCaughtUp: true),
                       .rewrite(delete: 6, insert: "안녕 ", then: nil))
    }

    func testSlashDoesNotEndWord() {
        type("rhks/dud")
        XCTAssertEqual(session.token, "rhks/dud")
        XCTAssertEqual(space(), .rewrite(delete: 8, insert: "관/영 ", then: nil))
    }

    func testSlashWordConvertsOnlyWhenEveryPartIsHangul() {
        for (keys, delete, insert) in [("qhrtk/qnxdusjgrl", 16, "복사/붙여넣기 "), ("gks/dud,", 8, "한/영, "),
                                       ("dkssud/gks/dud", 14, "안녕/한/영 ")] {
            type(keys)
            XCTAssertEqual(space(), .rewrite(delete: delete, insert: insert, then: nil), keys)
        }
        for keys in ["~/dl/fd", "~/dl/rk", "./dl/rk", "../dl", "/dl/rk", "dl/", "dl//rk", "gks/git", "src/dl", "createTask/updateTask",
                     "https://dl/rk", "gks/dud.md"] {
            type(keys)
            XCTAssertEqual(space(), .pass, keys)
        }
    }

    func testSlashWordKeepsShortAcronymBesideHangul() {
        for (keys, delete, insert) in [("tkantlf/VPN", 11, "사무실/VPN "), ("VPN/tkantlf", 11, "VPN/사무실 "),
                                       ("tkantlf/VPNdmf", 14, "사무실/VPN을 "), ("tkantlf/EU", 10, "사무실/EU ")] {
            type(keys)
            let kept = keys.commonPrefix(with: insert).count
            XCTAssertEqual(space(), .rewrite(delete: delete - kept, insert: String(insert.dropFirst(kept)), then: nil), keys)
        }
        for keys in ["EU/US", "API/VPN", "tkantlf/V", "tkantlf/vpn", "go/LICENSE", "~/tkantlf/VPN", "/tkantlf/VPN"] {
            type(keys)
            XCTAssertEqual(space(), .pass, keys)
        }
    }

    func testSlashAfterHangulJudgesRest() {
        for (before, typed, delete, insert) in [("복사", "/qnxdusjgrl", 10, "붙여넣기 "), ("x (복사", "/qnxdusjgrl", 10, "붙여넣기 "),
                                                ("복사", "/qnxdusjgrl/dkssud,", 18, "붙여넣기/안녕, "),
                                                ("복사", "/VPN/dkssud", 6, "안녕 ")] {
            _ = session.handle(.reset)
            type(typed)
            session.documentTail = before + typed
            XCTAssertEqual(space(), .rewrite(delete: delete, insert: insert, then: nil), before + typed)
        }
        for (before, typed) in [("", "/dl"), ("x ", "/dl"), ("~/문서", "/dl"), ("src", "/dl"), ("복사", "/git"), ("복사", "/VPN"), ("복사", "/dl/git")] {
            _ = session.handle(.reset)
            type(typed)
            session.documentTail = before + typed
            XCTAssertEqual(space(), .pass, before + typed)
        }
    }

    func testSlashAfterHangulPreviewsFlipsAndCountsAsAuto() {
        var choices: [String] = []
        session.recordChoice = { choices.append("\($0.keys) \($0.text) \($0.text != $0.first)") }
        type("/dkssud")
        XCTAssertEqual(session.preview(tail: "복사/dkssu"), "/안녕")
        XCTAssertEqual(session.preview(tail: "복사/dkssud"), "/안녕")
        XCTAssertNil(session.preview(tail: "~/문서/dkssud"))
        session.documentTail = "복사/dkssud"
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "dkssud ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 7, insert: "안녕 ", then: nil))
        type("x")
        XCTAssertEqual(choices, ["/dkssud /안녕 false"])
        session.detector.lists.learned = ["/dkssud": "/dkssud"]
        _ = session.handle(.reset)
        type("/dkssud")
        session.documentTail = "복사/dkssud"
        XCTAssertEqual(space(), .pass)
    }

    func testFlipAndBackspaceAfterParenthesis() {
        type("ask")
        XCTAssertEqual(paren("("), .pass)
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "나(", then: nil))
        _ = session.handle(.reset)
        type("dkssdu")
        XCTAssertEqual(paren("("), .pass)
        XCTAssertEqual(session.handle(.backspace), .pass)
        XCTAssertEqual(session.token, "dkssdu")
        _ = session.handle(.reset)
        type("ask")
        _ = paren("(")
        session.documentTail = "ask "
        XCTAssertEqual(session.handle(.flip), .consume)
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

    func testShiftSpaceRewriteCountsAsFlip() {
        type("dkssud")
        let auto = space()
        XCTAssertEqual(session.stat(after: auto), "auto")
        let cycled = space(shift: true, at: 11)
        XCTAssertEqual(cycled, .rewrite(delete: 3, insert: "dkssud ", then: nil))
        XCTAssertEqual(session.stat(after: cycled), "flip")
        type("ask")
        XCTAssertEqual(session.stat(after: space(shift: true, at: 12)), "flip")
        type("g", at: 13)
        _ = session.handle(.character("O", shift: true, time: 13))
        XCTAssertEqual(session.stat(after: space(shift: true, at: 13.1)), "auto")
        type("dkssud")
        XCTAssertEqual(session.stat(after: session.handle(.flip)), "flip")
        XCTAssertEqual(session.stat(after: session.handle(.flip)), "flip")
        type("ls")
        XCTAssertEqual(session.stat(after: space(at: 14)), "keep reason=english")
        XCTAssertNil(session.stat(after: space(at: 15)))
    }

    func testShortKoreanWordsAreNotCommandNames() {
        for (keys, hangul) in [("di", "야"), ("gud", "형"), ("al", "미"), ("sha", "놈")] {
            type(keys)
            XCTAssertEqual(space(), .rewrite(delete: keys.count, insert: hangul + " ", then: nil))
        }
        type("qmake")
        XCTAssertEqual(space(), .pass)
    }

    func testStatTellsWhyWordStaysEnglish() {
        type("gks")
        XCTAssertTrue(session.holdEnglish())
        XCTAssertFalse(session.holdEnglish(.typeahead))
        XCTAssertEqual(session.stat(after: space()), "keep reason=notification")
        XCTAssertFalse(session.holdEnglish())
        type("gks")
        session.holdEnglish(.typeahead)
        XCTAssertEqual(session.stat(after: space()), "keep reason=typeahead")
        _ = session.handle(.reset)
        session.holdsFirstWord = true
        type("dl")
        session.holdIfFirstWord(cursor: 1)
        XCTAssertEqual(session.stat(after: space()), "keep reason=first-word")
        type("gks")
        XCTAssertEqual(session.stat(after: space()), "auto")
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

    func testFlipKeyTogglesWithoutSpace() {
        type("dkssud")
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 6, insert: "안녕", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 2, insert: "dkssud", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 6, insert: "안녕", then: nil))
        _ = session.handle(.reset)
        type("g", at: 1.0)
        _ = session.handle(.character("O", shift: true, time: 1.0))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 2, insert: "햬", then: nil))
    }

    func testFlipKeyAfterSpaceTogglesLastWord() {
        type("ask")
        XCTAssertEqual(space(), .pass)
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "나 ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "ㅁ나 ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "ask ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "나 ", then: nil))
        _ = session.handle(.reset)
        type("dkssud")
        _ = space()
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "dkssud ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 7, insert: "안녕 ", then: nil))
    }

    func testFlipKeyWithNothingToChange() {
        XCTAssertEqual(session.handle(.flip), .consume)
        type("1+2")
        XCTAssertEqual(session.handle(.flip), .consume)
        XCTAssertEqual(session.token, "1+2")
        _ = session.handle(.reset)
        type("dkssud")
        _ = session.handle(.enter([]))
        XCTAssertEqual(session.handle(.flip), .consume)
    }

    func testFlipAfterParticleSplitGivesWholeKorean() {
        type("gownaus")
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "면 ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 6, insert: "해주면 ", then: nil))
    }

    private func recordChoices(_ body: () -> Void) -> [String] {
        var records: [String] = []
        session.recordChoice = { records.append("\($0.keys) \($0.text)\($0.text != $0.first ? " flipped" : "")") }
        body()
        session.recordChoice = nil
        session.reset()
        return records
    }

    func testRecordsFlippedResultWhenMovingOn() {
        var records: [String] = []
        session.recordChoice = { records.append("\($0.keys) \($0.text) \($0.text != $0.first)") }
        type("gownaus")
        _ = space()
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 6, insert: "해주면 ", then: nil))
        XCTAssertEqual(records, [], "더 돌릴 수 있으니 다음으로 넘어갈 때 적는다")
        type("w")
        XCTAssertEqual(records, ["gownaus 해주면 true"])
    }

    func testRecordsEveryKindOfResult() {
        for (keys, flips, result) in [("ask", 1, "a나"), ("rm", 1, "rm"), ("HTTPdycjd", 2, "쏘쎼요청"),
                                      ("gks/dud", 1, "gks/dud"), ("gks/dud", 2, "gks/영"), ("rm,", 0, "")] {
            let records = recordChoices {
                type(keys)
                _ = space()
                for _ in 0..<flips { _ = session.handle(.flip) }
                _ = session.handle(.enter([]))
            }
            XCTAssertEqual(records, [flips == 0 ? "rm 그" : "\(keys) \(result) flipped"], keys)
        }
    }

    func testReturningToFirstResultIsNotFlipped() {
        XCTAssertEqual(recordChoices {
            type("rm")
            _ = space()
            _ = session.handle(.flip)
            _ = session.handle(.flip)
            type("w")
        }, ["rm 그"])
        XCTAssertEqual(recordChoices {
            type("rm")
            _ = session.handle(.flip)
            type("w")
        }, ["rm 그"])
    }

    func testRecordsOnceAtEachBoundary() {
        for key in [SessionKey.enter([]), .tab([]), .move(123, [])] {
            XCTAssertEqual(recordChoices {
                type("rm")
                _ = session.handle(key)
                _ = session.handle(key)
            }, ["rm 그"])
        }
        XCTAssertEqual(recordChoices {
            type("rm")
            _ = space()
            _ = space()
            _ = space()
        }, ["rm 그"])
    }

    func testDoesNotRecordEditsHeldOrBlockedWords() {
        XCTAssertEqual(recordChoices {
            type("rm")
            _ = space()
            _ = session.handle(.flip)
            _ = session.handle(.backspace)
            type("w")
        }, [])
        XCTAssertEqual(recordChoices {
            type("rm")
            session.holdEnglish()
            _ = space()
            _ = session.handle(.flip)
            type("w")
        }, [])
        session.canRewrite = false
        XCTAssertEqual(recordChoices {
            type("rm")
            _ = session.handle(.enter([]))
        }, [])
    }

    func testRecordsWordBeforeCursorUnlessItIsBeingEdited() {
        XCTAssertEqual(recordChoices {
            session.documentTail = "x rhks "
            _ = session.handle(.flip)
            type("w")
        }, ["rhks 관 flipped"])
        XCTAssertEqual(recordChoices {
            session.documentTail = "x 그 "
            _ = session.handle(.flip)
            type("w")
        }, ["rm rm flipped"])
        XCTAssertEqual(recordChoices {
            session.documentTail = "x 안녕하세오"
            session.documentCursor = 7
            _ = session.handle(.flip)
            _ = session.handle(.move(123, []))
        }, [])
        XCTAssertEqual(recordChoices {
            session.documentTail = "x 안녕하세"
            _ = session.handle(.flip)
            type("dy")
        }, [])
        XCTAssertEqual(recordChoices {
            session.documentTail = "x 관"
            _ = session.handle(.flip)
            session.documentTail = "x rhks"
            _ = session.handle(.flip)
            _ = session.handle(.enter([]))
        }, [])
    }

    func testDoesNotRecordWordsFixedByUser() {
        session.detector.lists.userEnglish = ["rm"]
        session.detector.lists.userSplitBlock = ["gown"]
        for word in ["rm", "+rm", "gown"] {
            XCTAssertEqual(recordChoices {
                type(word)
                _ = space()
                _ = session.handle(.flip)
                type("w")
            }, [], word)
        }
    }

    func testFlippedWordThenTyping() {
        type("1")
        XCTAssertEqual(session.handle(.flip), .consume)
        _ = session.handle(.reset)
        type("dkssud")
        _ = session.handle(.flip)
        type("gktpdy")
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "하세요 ", then: nil))
        _ = session.handle(.reset)
        type("dkssud")
        _ = session.handle(.flip)
        _ = session.handle(.flip)
        XCTAssertEqual(session.handle(.backspace), .pass)
        XCTAssertEqual(session.token, "dkssu")
    }

    func testShiftSpaceFlipCanBeTurnedOff() {
        session.shiftSpaceFlips = false
        type("ask")
        XCTAssertEqual(space(shift: true), .pass)
        XCTAssertEqual(space(shift: true, at: 11), .pass)
        type("dkssud")
        XCTAssertEqual(space(shift: true, at: 12), .rewrite(delete: 6, insert: "안녕 ", then: nil))
    }

    func testSymbolPrefixAndSegments() {
        type("+enqjftlr")
        XCTAssertEqual(space(), .rewrite(delete: 8, insert: "두벌식 ", then: nil))
        type("@dkssud")
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
        for word in ["~/dl", "./dl", "-rf", "$dl", "x=dl"] {
            type(word)
            XCTAssertEqual(space(), .pass, word)
        }
        type("gks/dud")
        XCTAssertEqual(space(), .rewrite(delete: 7, insert: "한/영 ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 4, insert: "gks/dud ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 4, insert: "영 ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 6, insert: "한/영 ", then: nil))
        type("gks/dud")
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 7, insert: "한/영", then: nil))
        _ = session.handle(.reset)
        type("~/dl")
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 2, insert: "이", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 1, insert: "dl", then: nil))
    }

    func testDocumentTailDropsKeysTheAppDidNotInsert() {
        type("idkssud")
        session.documentTail = "x dkssud"
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
        type("ciwrmf")
        session.documentTail = "ab rmf"
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "글 ", then: nil))
        type("gg")
        session.documentTail = "xy"
        XCTAssertEqual(space(), .pass)
        type("dkssud")
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
    }

    func testPreviewDropsKeysTheAppDidNotInsert() {
        type("idkssud")
        XCTAssertEqual(session.preview(tail: "x dkssu"), "안녕")
        XCTAssertEqual(session.preview(tail: "x dkssud"), "안녕")
        XCTAssertEqual(session.preview() == "안녕", false)
    }

    func testDocumentTailAcceptsDrawnTrailingSpace() {
        type("dkssud")
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
        session.documentTail = "x 안녕\u{00B7}"
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "dkssud ", then: nil))
    }

    func testDocumentTailGuardsLastWord() {
        type("ask")
        _ = space()
        session.documentTail = "something else"
        XCTAssertEqual(session.handle(.flip), .consume)
        XCTAssertEqual(session.handle(.flip), .consume)
    }

    func testStackedParticlesAndNamesWithDigits() {
        type("Emacsdpaks")
        XCTAssertEqual(space(), .rewrite(delete: 5, insert: "에만 ", then: nil))
        type("gitdptjsms")
        XCTAssertEqual(space(), .rewrite(delete: 7, insert: "에서는 ", then: nil))
        type("F19rk")
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "가 ", then: nil))
        type("utf8dp")
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "에 ", then: nil))
        for word in ["ipv4", "md5sum", "k8s", "py3k", "x86"] {
            type(word)
            XCTAssertEqual(space(), .pass, word)
        }
        type("H100rkqt")
        XCTAssertEqual(space(), .pass)
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 5, insert: "값 ", then: nil))
    }

    func testFlipReachesWordsGluedWithoutSpace() {
        for (keys, delete, insert) in [("HTTPdycjd", 6, "요청 "), ("Simedlqfurrl", 9, "입력기 "), ("Gitwjwkdth", 8, "저장소 "),
                                       ("dkssudAPI", 10, "안녕API "), ("tjqltmAPI", 10, "서비스API ")] {
            type(keys)
            XCTAssertEqual(space(), .pass, keys)
            XCTAssertEqual(session.handle(.flip), .rewrite(delete: delete, insert: insert, then: nil), keys)
        }
        let detector = AutoSwitchDetector(lists: .builtin)
        XCTAssertEqual(detector.flipOrder(core: "dkssudgktpdy").map { $0.hangul }, ["안녕하세요", ""])
        XCTAssertEqual(detector.candidates(core: "macOSdptj").first { $0.language == .korean }, TokenVerdict.korean("에서", keep: 5))
    }

    func testUserWordFilesReloadWhenChanged() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sime-words-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let files = UserWordFiles(directory: dir)
        XCTAssertEqual(files.english, [])
        try "# 늘 영문\ncorfu\n\n  vertico  # 자동 완성\n  # 들여 쓴 주석\nc#\n".write(to: dir.appendingPathComponent("english.txt"), atomically: true, encoding: .utf8)
        XCTAssertFalse(files.refresh(now: Date()), "간격 안에서는 다시 보지 않는다")
        XCTAssertTrue(files.refresh(now: Date().addingTimeInterval(2)))
        XCTAssertEqual(files.english, ["corfu", "vertico", "c#"])
        XCTAssertFalse(files.refresh(now: Date().addingTimeInterval(4)), "바뀌지 않았으면 다시 읽지 않는다")

        let detector = AutoSwitchDetector(lists: AutoSwitchLists.current(files))
        XCTAssertEqual(detector.verdict(core: "corfu"), .english)
        XCTAssertEqual(AutoSwitchDetector(lists: .builtin).verdict(core: "corfu").language, .korean)
    }

    func testKoreanFilePrefixesAndLearnedFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sime-words-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try "gown* # 해주\nthe\t# 소\n*\n".write(to: dir.appendingPathComponent("korean.txt"), atomically: true, encoding: .utf8)
        let files = UserWordFiles(directory: dir)
        XCTAssertEqual(files.korean, ["the"])
        XCTAssertEqual(files.koreanPrefixes, ["gown"])

        XCTAssertEqual(AutoSwitchLists.current(files).userSplitBlock, ["gown"])
    }

    private func withLearnedFile(_ content: String?, _ body: (UserWordFiles, URL) throws -> Void) throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sime-words-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("learned.txt")
        try content?.write(to: url, atomically: true, encoding: .utf8)
        try body(UserWordFiles(directory: dir), url)
    }

    private func choice(_ keys: String, _ first: String, _ text: String, found: Bool = false) -> WordChoice {
        WordChoice(keys: keys, first: first, text: text, foundInDocument: found)
    }

    func testLearnsAfterTwoFlipsInARowAndForgetsAfterOne() throws {
        try withLearnedFile(nil) { files, url in
            XCTAssertNil(files.record(choice("rm", "그", "rm")))
            XCTAssertNil(files.record(choice("rm", "그", "그")), "고치지 않고 넘어가면 다시 센다")
            XCTAssertNil(files.record(choice("rm", "그", "rm")))
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.path), "한 번 고친 단어는 파일에 적지 않는다")
            XCTAssertEqual(files.record(choice("rm", "그", "rm")), .learned)
            XCTAssertNil(files.record(choice("#dkssud", "#dkssud", "#안녕")))
            XCTAssertEqual(files.record(choice("#dkssud", "#dkssud", "#안녕")), .learned)
            XCTAssertFalse(files.refresh(now: Date().addingTimeInterval(2)), "자기가 적은 것은 다시 읽지 않는다")
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), UserWordFiles.learnedHeader + "rm rm\n#dkssud #안녕\n")
            files.refresh(force: true)
            XCTAssertEqual(files.learned, ["rm": "rm", "#dkssud": "#안녕"])

            XCTAssertNil(files.record(choice("rm", "rm", "rm")))
            XCTAssertEqual(files.record(choice("rm", "rm", "그")), .forgotten)
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), UserWordFiles.learnedHeader + "#dkssud #안녕\n")
            XCTAssertNil(files.record(choice("rm", "그", "rm")), "잊은 뒤에도 두 번 고쳐야 배운다")
        }
    }

    func testDifferentResultsDoNotAddUp() throws {
        try withLearnedFile(nil) { files, _ in
            XCTAssertNil(files.record(choice("ask", "ask", "a나")))
            XCTAssertNil(files.record(choice("ask", "ask", "ㅁ나")))
            XCTAssertEqual(files.record(choice("ask", "ask", "ㅁ나")), .learned)
            XCTAssertEqual(files.learned, ["ask": "ㅁ나"])
        }
    }

    func testFlippingAWordAlreadyLeftReplacesItsRecord() throws {
        try withLearnedFile(nil) { files, _ in
            XCTAssertNil(files.record(choice("rm", "그", "rm")))
            XCTAssertNil(files.record(choice("rm", "그", "그")))
            XCTAssertNil(files.record(choice("dl", "이", "이")))
            XCTAssertEqual(files.record(choice("rm", "그", "rm", found: true)), .learned)
            XCTAssertEqual(files.record(choice("rm", "rm", "그", found: true)), .forgotten)
            XCTAssertNil(files.record(choice("rm", "그", "rm")), "되돌린 고침은 세지 않는다")
        }
    }

    func testEnterThenFlipCountsAsFlip() throws {
        try withLearnedFile(nil) { files, _ in
            var changes: [UserWordFiles.LearnedChange] = []
            session.recordChoice = { if let change = files.record($0) { changes.append(change) } }
            for _ in 0..<2 {
                type("rm")
                _ = session.handle(.enter([]))
                session.documentTail = "그"
                XCTAssertEqual(session.handle(.flip), .rewrite(delete: 1, insert: "rm", then: nil))
                _ = session.handle(.enter([]))
            }
            XCTAssertEqual(changes, [.learned])
            XCTAssertEqual(files.learned, ["rm": "rm"])
        }
    }

    func testReadsCountedFormatAndRewritesItWhenLearning() throws {
        let counted = UserWordFiles.countedHeader + "gownaus\nrm 그 x\n\nrm rm 1\ngo go 2 해 1\ndl 이 1 dl 1\n"
        try withLearnedFile(counted) { files, url in
            XCTAssertEqual(files.learned, ["gownaus": "해주면", "rm": "rm", "go": "go"], "횟수가 같으면 배우지 않은 것으로 본다")
            XCTAssertEqual(files.record(choice("rm", "rm", "그")), .forgotten)
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8),
                           UserWordFiles.learnedHeader + "gownaus\n\ngo go\ndl 이 1 dl 1\n")
        }
        XCTAssertEqual(UserWordFiles.parseLearned("a\r\nrm 그 x\r\n").badLines, [2])
    }

    func testRecordDoesNotReviveDeletedLineOrOverwriteUnreadableFile() throws {
        try withLearnedFile("# 메모\nrm rm\n") { files, url in
            XCTAssertNil(files.record(choice("rm", "rm", "rm")))
            try "# 메모\n".write(to: url, atomically: true, encoding: .utf8)
            files.refresh(force: true)
            XCTAssertNil(files.record(choice("rm", "rm", "그", found: true)))
            XCTAssertEqual(files.learned, [:])
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "# 메모\n")
            let broken = Data([0xFF, 0xFE, 0xFF])
            try broken.write(to: url)
            XCTAssertNil(files.record(choice("dl", "이", "dl")))
            XCTAssertNil(files.record(choice("dl", "이", "dl")))
            XCTAssertEqual(try Data(contentsOf: url), broken)
        }
    }

    func testRecordWritesThroughSymlink() throws {
        try withLearnedFile(nil) { files, url in
            let target = url.deletingLastPathComponent().appendingPathComponent("target.txt")
            try "go go\n".write(to: target, atomically: true, encoding: .utf8)
            try FileManager.default.createSymbolicLink(at: url, withDestinationURL: target)
            XCTAssertNil(files.record(choice("rm", "그", "rm")))
            XCTAssertEqual(files.record(choice("rm", "그", "rm")), .learned)
            XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "go go\nrm rm\n")
            XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: url.path), target.path)
        }
    }

    func testLearnedResultDecidesVerdict() {
        let detector = session.detector
        func text(_ keys: String) -> String { detector.verdict(core: keys).text(core: keys) }
        detector.lists.learned = ["rm": "rm", "ask": "ㅁ나", "gownaus": "해주면", "gks/dud": "gks/영",
                                  "HTTPdycjd": "쏘쎼요청", "dl": "없는결과"]
        XCTAssertEqual(["rm", "ask", "gownaus", "gks/dud", "HTTPdycjd"].map(text), ["rm", "ㅁ나", "해주면", "gks/영", "쏘쎼요청"])
        XCTAssertEqual(text("dl"), "이", "후보에 없는 결과는 쓰지 않는다")
        XCTAssertEqual(text("gownrh"), "gown고", "키열이 같을 때만 쓴다")
        detector.lists.userKorean = ["rm"]
        XCTAssertEqual(text("rm"), "그", "직접 적은 파일이 먼저다")
        type("gks/dud")
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "영 ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 2, insert: "dud ", then: nil))
    }

    func testDigitsWithParticle() {
        type("1dmf")
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "을 ", then: nil))
        type("3ro")
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "개 ", then: nil))
        type("2024sus")
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "년 ", then: nil))
        type("1.5qns")
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "분 ", then: nil))
        type("2~3dlf")
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "일 ", then: nil))
        type("2-3dlf")
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "일 ", then: nil))
        for word in ["10am", "100ms", "3d", "64bit", "1st", "2fa"] {
            type(word)
            XCTAssertEqual(space(), .pass, word)
        }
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

    func testBackspaceReopensEnglishWord() {
        type("dkssdu")
        XCTAssertEqual(space(), .pass)
        XCTAssertEqual(session.handle(.backspace), .pass)
        XCTAssertEqual(session.token, "dkssdu")
        _ = session.handle(.backspace)
        _ = session.handle(.backspace)
        type("ud")
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
    }

    func testBackspaceDoesNotReopenConvertedWord() {
        type("dkssud")
        _ = space()
        XCTAssertEqual(session.handle(.backspace), .pass)
        XCTAssertEqual(session.token, "")
        type("ls")
        XCTAssertEqual(space(), .pass)
    }

    func testReopenedWordKeepsContext() {
        type("dlrj")
        _ = space()
        type("dkssdu")
        _ = space()
        _ = session.handle(.backspace)
        _ = session.handle(.backspace)
        _ = session.handle(.backspace)
        type("ud")
        _ = space()
        type("go")
        XCTAssertEqual(session.handle(.enter([])), .rewrite(delete: 2, insert: "해", then: .enter([])))
    }

    func testBackspaceEditsToken() {
        type("dkssudx")
        _ = session.handle(.backspace)
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
    }

    func testPreview() {
        type("dkssud")
        XCTAssertEqual(session.preview(), "안녕")
        _ = session.handle(.reset)
        type("the")
        XCTAssertNil(session.preview())
        _ = session.handle(.reset)
        type("ls")
        XCTAssertNil(session.preview())
    }

    func testCommandLikeWordsConvertAndFlipBack() {
        type("dl")
        XCTAssertEqual(session.preview(), "이")
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "이 ", then: nil))
        type("qkdtlr")
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "방식 ", then: nil))
        type("rm")
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "그 ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 2, insert: "rm ", then: nil))
        _ = session.handle(.reset)
        type("rm")
        _ = session.handle(.reset)
        XCTAssertEqual(space(), .pass)
    }

    func testHeldWordStaysEnglishButFlips() {
        type("rm")
        session.holdEnglish()
        XCTAssertNil(session.preview())
        XCTAssertEqual(space(), .pass)
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "그 ", then: nil))
        type("vkdlf")
        XCTAssertEqual(space(), .rewrite(delete: 5, insert: "파일 ", then: nil))
        session.holdEnglish()
        type("dl")
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "이 ", then: nil))
        type("gks")
        session.holdEnglish()
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "한", then: nil))
    }

    func testFirstWordStaysEnglishInCommandApps() {
        session.holdsFirstWord = true
        type("dl")
        session.holdIfFirstWord(cursor: 1)
        XCTAssertNil(session.preview())
        XCTAssertEqual(space(), .pass)
        type("dkssud")
        session.holdIfFirstWord(cursor: 9)
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
        _ = session.handle(.reset)
        type("gks")
        session.holdIfFirstWord(cursor: 3)
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "한", then: nil))
        _ = session.handle(.reset)
        session.holdsFirstWord = false
        type("dl")
        session.holdIfFirstWord(cursor: 2)
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "이 ", then: nil))
    }

    func testFirstWordStaysEnglishOnlyInCommandFields() {
        session.holdsFirstWord = true
        session.firstWordFields = ["Search for apps or commands"]
        type("dl")
        session.holdIfFirstWord(cursor: 1) { ["Search for apps or commands\u{2026}"] }
        XCTAssertEqual(space(), .pass)
        _ = session.handle(.reset)
        type("dl")
        session.holdIfFirstWord(cursor: 1) { ["Type to filter entries\u{2026}"] }
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "이 ", then: nil))
        _ = session.handle(.reset)
        type("dl")
        session.holdIfFirstWord(cursor: 1) { [] }
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "이 ", then: nil))
    }

    func testPlaceholderTailIsNotDocumentText() {
        XCTAssertTrue(AutoSwitchSession.isPlaceholder("\u{200B}"))
        XCTAssertTrue(AutoSwitchSession.isPlaceholder("\u{FEFF}\u{200B}"))
        XCTAssertFalse(AutoSwitchSession.isPlaceholder(""))
        XCTAssertFalse(AutoSwitchSession.isPlaceholder("\u{200B}a"))
        XCTAssertFalse(AutoSwitchSession.isPlaceholder("dkssud"))
    }

    func testRelayFieldIsNotDocumentText() {
        XCTAssertTrue(AutoSwitchSession.isRelayField(cursor: 1, requested: 6))
        XCTAssertTrue(AutoSwitchSession.isRelayField(cursor: 0, requested: 2))
        XCTAssertFalse(AutoSwitchSession.isRelayField(cursor: 1, requested: 1))
        XCTAssertFalse(AutoSwitchSession.isRelayField(cursor: 6, requested: 7))
    }

    func testEspansoTriggerStaysEnglish() {
        type(";go")
        XCTAssertEqual(space(), .pass)
        XCTAssertNil(session.preview())
    }
}

final class TapBoundaryTests: XCTestCase {
    // Chromium은 입력기가 먹은 ←도 페이지에 넘겨, 입력기에서 확정하면 엉뚱한 자리를 지운다
    func testPlainMoveKeysAreTapBoundaries() {
        XCTAssertEqual(SessionKey.tapBoundary(keyCode: KeyCode.leftArrow, modifiers: [.function, .numericPad]),
                       .move(KeyCode.leftArrow, [.function, .numericPad]))
        XCTAssertEqual(SessionKey.tapBoundary(keyCode: KeyCode.home, modifiers: [.function]), .move(KeyCode.home, [.function]))
        XCTAssertEqual(SessionKey.tapBoundary(keyCode: KeyCode.leftArrow, modifiers: [.option]), .move(KeyCode.leftArrow, [.option]))
    }

    func testEnterAndTabDropHardwareFlagsAndCommandTabIsNotABoundary() {
        XCTAssertEqual(SessionKey.tapBoundary(keyCode: KeyCode.keypadEnter, modifiers: [.numericPad]), .enter([]))
        XCTAssertEqual(SessionKey.tapBoundary(keyCode: KeyCode.tab, modifiers: [.shift]), .tab([.shift]))
        XCTAssertNil(SessionKey.tapBoundary(keyCode: KeyCode.tab, modifiers: [.command]))
        XCTAssertNil(SessionKey.tapBoundary(keyCode: KeyCode.space, modifiers: []))
        XCTAssertNil(SessionKey.tapBoundary(keyCode: 0x00, modifiers: []))
    }
}

final class ActivationStackTests: XCTestCase {
    private final class Controller {}

    func testFallsBackToControllerStillActive() {
        let stack = ActivationStack<Controller>()
        let center = Controller(), emacs = Controller(), hammerspoon = Controller()
        stack.activate(center)
        stack.activate(emacs)
        stack.activate(hammerspoon)
        stack.deactivate(center)
        XCTAssertTrue(stack.current === hammerspoon)
        stack.deactivate(hammerspoon)
        XCTAssertTrue(stack.current === emacs)
        stack.deactivate(emacs)
        XCTAssertNil(stack.current)
    }

    func testReactivationMovesToTopAndReleasedControllersDrop() {
        let stack = ActivationStack<Controller>()
        let first = Controller()
        var second: Controller? = Controller()
        stack.activate(first)
        stack.activate(second!)
        stack.activate(first)
        XCTAssertTrue(stack.current === first)
        stack.deactivate(first)
        XCTAssertTrue(stack.current === second)
        stack.activate(first)
        stack.deactivate(first)
        stack.activate(first)
        stack.activate(second!)
        second = nil
        XCTAssertTrue(stack.current === first)
    }
}

final class KeystrokeRewriterTests: XCTestCase {
    private func keyDown(_ keyCode: CGKeyCode) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                         context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                         keyCode: UInt16(keyCode))!
    }

    // Emacs는 다시 보낸 Opt+Left를 입력기보다 먼저 가져갈 수 있다
    func testPassThroughMatchesModifiers() {
        let (rewriter, _) = rewriter()
        rewriter.passThrough(KeystrokeRewriter.QueuedKey(keyCode: 0x7B, flags: .maskAlternate))
        XCTAssertFalse(rewriter.takePassThrough(0x7B, flags: []))
        XCTAssertTrue(rewriter.takePassThrough(0x7B, flags: .maskAlternate))
    }

    func testPassThroughSkipsKeysThatNeverCame() {
        let (rewriter, _) = rewriter()
        rewriter.passThrough(KeystrokeRewriter.QueuedKey(keyCode: 0x7B, flags: .maskAlternate))
        rewriter.passThrough(KeystrokeRewriter.QueuedKey(keyCode: 0x24, flags: []))
        XCTAssertTrue(rewriter.takePassThrough(0x24, flags: []))
        XCTAssertFalse(rewriter.takePassThrough(0x7B, flags: .maskAlternate))
    }

    func testSecondRewriteStillSendsItsBoundaryKey() {
        let (rewriter, posted) = rewriter()
        let client = FakeClient(bundle: "com.example.chat")
        rewriter.start(deleteCount: 1, text: "가", then: nil, client: client)
        let before = posted().count
        rewriter.start(deleteCount: 2, text: "안녕", then: .enter([]), client: client)
        XCTAssertEqual(Array(posted().dropFirst(before)), [KeystrokeRewriter.returnKeyCode])
    }

    func testRewriteResendsBackspacesTheAppSpentOnAnInlineCompletion() {
        let (rewriter, posted) = rewriter()
        let client = FakeClient(bundle: "com.apple.campo")
        client.cursor = 6
        rewriter.start(deleteCount: 6, text: "테스트 ", then: nil, client: client, verifiesCursor: true)
        for _ in 0..<6 { XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.backspaceKeyCode), client: client), false) }
        client.cursor = 1
        let before = posted().count
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: client), true)
        advance(KeystrokeRewriter.settleLimit + KeystrokeRewriter.settleStep)
        XCTAssertEqual(Array(posted().dropFirst(before)), [KeystrokeRewriter.backspaceKeyCode, KeystrokeRewriter.sentinelKeyCode])
        XCTAssertEqual(client.inserted, [])
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.backspaceKeyCode), client: client), false)
        client.cursor = 0
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: client), true)
        XCTAssertEqual(client.inserted, ["테스트 "])
        XCTAssertFalse(rewriter.isBusy)
    }

    func testRewriteSendsOneMoreBackspaceForAnInlineCompletionSelection() {
        let (rewriter, posted) = rewriter()
        let client = FakeClient(bundle: "org.mozilla.firefoxdeveloperedition")
        client.cursor = 2
        client.selectionLength = 10
        rewriter.start(deleteCount: 2, text: "샤 ", then: nil, client: client, verifiesCursor: true)
        let backspace = KeystrokeRewriter.backspaceKeyCode
        XCTAssertEqual(posted(), [backspace, backspace, backspace, KeystrokeRewriter.sentinelKeyCode])
        for _ in 0..<3 { XCTAssertEqual(rewriter.intercept(keyDown(backspace), client: client), false) }
        client.cursor = 0
        client.selectionLength = 0
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: client), true)
        XCTAssertEqual(posted().count, 4)
        XCTAssertEqual(client.inserted, ["샤 "])
    }

    func testRewriteIgnoresSelectionInUncheckedApps() {
        let (rewriter, posted) = rewriter()
        let client = FakeClient(bundle: "com.tinyspeck.slackmacgap")
        client.cursor = 2
        client.selectionLength = 2
        rewriter.start(deleteCount: 2, text: "안녕", then: nil, client: client)
        let backspace = KeystrokeRewriter.backspaceKeyCode
        XCTAssertEqual(posted(), [backspace, backspace, KeystrokeRewriter.sentinelKeyCode])
    }

    func testRewriteDoesNotResendWhenMoreThanOneBackspaceIsMissing() {
        let (rewriter, posted) = rewriter()
        let client = FakeClient(bundle: "org.mozilla.firefox")
        client.cursor = 7
        rewriter.start(deleteCount: 7, text: "안녕하세요", then: nil, client: client, verifiesCursor: true)
        let before = posted().count
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: client), true)
        advance(KeystrokeRewriter.settleLimit + KeystrokeRewriter.settleStep)
        XCTAssertEqual(posted().count, before)
        XCTAssertEqual(client.inserted, ["안녕하세요"])
    }

    func testRewriteResendsOnlyOnce() {
        let (rewriter, _) = rewriter()
        let client = FakeClient(bundle: "com.apple.campo")
        client.cursor = 2
        rewriter.start(deleteCount: 2, text: "안녕", then: nil, client: client, verifiesCursor: true)
        client.cursor = 1
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: client), true)
        advance(KeystrokeRewriter.settleLimit + KeystrokeRewriter.settleStep)
        XCTAssertEqual(client.inserted, [])
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: client), true)
        advance(KeystrokeRewriter.settleLimit + KeystrokeRewriter.settleStep)
        XCTAssertEqual(client.inserted, ["안녕"])
    }

    func testRewriteDoesNotResendWhenCursorIsWhereExpectedOrNotChecked() {
        let (rewriter, posted) = rewriter()
        let checked = FakeClient(bundle: "com.apple.campo")
        checked.cursor = 2
        rewriter.start(deleteCount: 2, text: "안녕", then: nil, client: checked, verifiesCursor: true)
        checked.cursor = 0
        var before = posted().count
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: checked), true)
        XCTAssertEqual(posted().count, before)
        XCTAssertEqual(checked.inserted, ["안녕"])

        let unchecked = FakeClient(bundle: "org.gnu.Emacs")
        unchecked.cursor = 2
        rewriter.start(deleteCount: 2, text: "안녕", then: nil, client: unchecked)
        before = posted().count
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: unchecked), true)
        advance(KeystrokeRewriter.settleLimit + KeystrokeRewriter.settleStep)
        XCTAssertEqual(posted().count, before)
        XCTAssertEqual(unchecked.inserted, ["안녕"])
    }

    func testLateSentinelIsEatenWhenIdle() {
        let rewriter = KeystrokeRewriter()
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: nil), true)
    }

    func testOtherKeysPassWhenIdle() {
        let rewriter = KeystrokeRewriter()
        XCTAssertNil(rewriter.intercept(keyDown(0x00), client: nil))
        XCTAssertNil(rewriter.intercept(keyDown(KeystrokeRewriter.backspaceKeyCode), client: nil))
    }

    private var clock = Date(timeIntervalSince1970: 0)
    private var timers: [(at: Date, work: () -> Void)] = []

    private func rewriter() -> (KeystrokeRewriter, () -> [CGKeyCode]) {
        let rewriter = KeystrokeRewriter()
        var posted: [CGKeyCode] = []
        rewriter.poster = { keyCode, _, _ in posted.append(keyCode) }
        clock = Date(timeIntervalSince1970: 0)
        timers = []
        rewriter.now = { [unowned self] in clock }
        rewriter.after = { [unowned self] delay, work in timers.append((clock.addingTimeInterval(delay), work)) }
        return (rewriter, { posted })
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

    private func deleteSix(_ rewriter: KeystrokeRewriter, _ client: FakeClient) {
        client.cursor = 6
        rewriter.start(deleteCount: 6, text: "안녕 ", then: nil, client: client)
        for _ in 0..<6 { XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.backspaceKeyCode), client: client), false) }
    }

    func testRewriteWaitsForTheAppToApplyTheLastBackspace() {
        let (rewriter, posted) = rewriter()
        let client = FakeClient(bundle: "com.raycast.macos")
        deleteSix(rewriter, client)
        client.cursor = 1
        let before = posted().count
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: client), true)
        XCTAssertEqual(rewriter.intercept(keyDown(0x00), client: client), true)
        advance(0.02)
        XCTAssertEqual(client.inserted, [])
        client.cursor = 0
        advance(KeystrokeRewriter.settleStep)
        XCTAssertEqual(client.inserted, ["안녕 "])
        XCTAssertEqual(Array(posted().dropFirst(before)), [0x00])
        XCTAssertFalse(rewriter.isBusy)
    }

    func testRewriteInsertsOnlyAfterTheSentinelEventInLateInsertApps() {
        let (rewriter, posted) = rewriter()
        let client = FakeClient(bundle: "com.mitchellh.ghostty")
        rewriter.start(deleteCount: 1, text: "안녕", then: .enter([]), client: client, insertsAfterSentinel: true)
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.backspaceKeyCode), client: client), false)
        let before = posted().count
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: client), true)
        XCTAssertEqual(client.inserted, [])
        XCTAssertEqual(rewriter.intercept(keyDown(0x00), client: client), true)
        XCTAssertEqual(posted().count, before)
        advance(KeystrokeRewriter.settleStep)
        XCTAssertEqual(client.inserted, ["안녕"])
        XCTAssertEqual(Array(posted().dropFirst(before)), [KeystrokeRewriter.returnKeyCode, 0x00])
        XCTAssertFalse(rewriter.isBusy)
    }

    func testRewriteInsertsAtTheSettleLimitWhenTheCursorNeverArrives() {
        let (rewriter, posted) = rewriter()
        let client = FakeClient(bundle: "com.raycast.macos")
        deleteSix(rewriter, client)
        client.cursor = 1
        let before = posted().count
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: client), true)
        advance(KeystrokeRewriter.settleLimit / 2)
        XCTAssertEqual(client.inserted, [])
        advance(KeystrokeRewriter.settleLimit + KeystrokeRewriter.settleStep)
        XCTAssertEqual(client.inserted, ["안녕 "])
        XCTAssertEqual(posted().count, before)
    }

    func testSecondSentinelWhileSettlingIsNotReplayed() {
        let (rewriter, posted) = rewriter()
        let client = FakeClient(bundle: "com.raycast.macos")
        deleteSix(rewriter, client)
        client.cursor = 1
        let before = posted().count
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: client), true)
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: client), true)
        client.cursor = 0
        advance(KeystrokeRewriter.settleStep)
        XCTAssertEqual(client.inserted, ["안녕 "])
        XCTAssertEqual(posted().count, before)
    }

    func testTimeoutDoesNotAbortARewriteWhoseSentinelArrived() {
        let (rewriter, _) = rewriter()
        let client = FakeClient(bundle: "com.raycast.macos")
        deleteSix(rewriter, client)
        client.cursor = 1
        advance(KeystrokeRewriter.timeout(forDeleting: 6) - 0.01)
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: client), true)
        advance(0.02)
        client.cursor = 0
        advance(KeystrokeRewriter.settleStep)
        XCTAssertEqual(client.inserted, ["안녕 "])
    }

    // Slack은 지우는 사이에 입력기를 껐다 켤 수 있다
    func testDetachedRewriteInsertsIntoSameAppClient() {
        let (rewriter, _) = rewriter()
        let old = FakeClient(bundle: "com.example.chat")
        let new = FakeClient(bundle: "com.example.chat")
        rewriter.start(deleteCount: 2, text: "안녕", then: nil, client: old)
        rewriter.detach()
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.backspaceKeyCode), client: new), false)
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.backspaceKeyCode), client: new), false)
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: new), true)
        XCTAssertEqual(new.inserted, ["안녕"])
        XCTAssertEqual(old.inserted, [])
        XCTAssertFalse(rewriter.isBusy)
    }

    func testDetachedRewriteSkipsOtherApp() {
        let (rewriter, posted) = rewriter()
        let old = FakeClient(bundle: "com.example.chat")
        let other = FakeClient(bundle: "com.example.editor")
        rewriter.start(deleteCount: 1, text: "안녕", then: nil, client: old)
        rewriter.detach()
        XCTAssertEqual(rewriter.intercept(keyDown(0x00), client: other), true)
        let before = posted().count
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: other), true)
        XCTAssertEqual(other.inserted, [])
        XCTAssertEqual(old.inserted, [])
        XCTAssertEqual(Array(posted().dropFirst(before)), [0x00])
        XCTAssertFalse(rewriter.isBusy)
    }

    func testRewriteInsertsIntoStartingClient() {
        let (rewriter, posted) = rewriter()
        let client = FakeClient(bundle: "com.example.chat")
        rewriter.start(deleteCount: 1, text: "관", then: nil, client: client)
        XCTAssertEqual(posted(), [KeystrokeRewriter.backspaceKeyCode, KeystrokeRewriter.sentinelKeyCode])
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.backspaceKeyCode), client: nil), false)
        XCTAssertEqual(rewriter.intercept(keyDown(KeystrokeRewriter.sentinelKeyCode), client: nil), true)
        XCTAssertEqual(client.inserted, ["관"])
    }
}

private final class FakeClient: NSObject, IMKTextInput {
    let bundle: String
    var inserted: [String] = []
    var cursor = NSNotFound
    var selectionLength = 0
    init(bundle: String) { self.bundle = bundle }
    func insertText(_ string: Any!, replacementRange: NSRange) { inserted.append(string as? String ?? "") }
    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {}
    func selectedRange() -> NSRange { NSRange(location: cursor, length: selectionLength) }
    func markedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! { nil }
    func length() -> Int { 0 }
    func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
                        inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { 0 }
    func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!)
        -> [AnyHashable: Any]! { [:] }
    func validAttributesForMarkedText() -> [Any]! { [] }
    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
    func selectMode(_ modeIdentifier: String!) {}
    func supportsUnicode() -> Bool { true }
    func bundleIdentifier() -> String! { bundle }
    func windowLevel() -> CGWindowLevel { 0 }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
    func uniqueClientIdentifierString() -> String! { bundle }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect { .zero }
}

final class TypeaheadTests: XCTestCase {
    private let term = "com.example.term"
    private let chat = "com.example.chat"
    private var typeahead = Typeahead()

    override func setUp() {
        super.setUp()
        typeahead = Typeahead()
    }

    private func type(_ text: String, at time: TimeInterval) {
        for ch in text {
            typeahead.note(ch == " " ? .space(shift: false, time: time) : .character(ch, shift: false, time: time), client: term, at: time)
        }
    }

    private func enter(in client: String? = nil, at time: TimeInterval) {
        typeahead.note(.enter([]), client: client ?? term, at: time)
    }

    private func arm(from apps: [String]? = nil, at time: TimeInterval) -> Bool {
        typeahead.arm(tty: "/dev/ttys003", apps: apps ?? [term], at: time)
    }

    private func enterAndArm(at time: TimeInterval) {
        enter(at: time)
        XCTAssertTrue(arm(at: time + 0.05))
    }

    func testWordTypedRightAfterCommandHoldsInSameClient() {
        type("gm", at: 99.5)
        enterAndArm(at: 100)
        type("gu", at: 100.3)
        XCTAssertEqual(typeahead.tty(client: term), "/dev/ttys003")
        XCTAssertNil(typeahead.tty(client: chat))
    }

    func testNotificationFromAnotherAppDoesNotArm() {
        enter(in: chat, at: 100)
        XCTAssertFalse(arm(from: [term], at: 100.05))
        type("gu", at: 100.1)
        XCTAssertNil(typeahead.tty(client: chat))
        XCTAssertNil(typeahead.tty(client: term))
    }

    func testNotificationFromHelperOfEnterAppArms() {
        enter(at: 100)
        XCTAssertTrue(arm(from: [term + ".server"], at: 100.05))
        type("gu", at: 100.1)
        XCTAssertEqual(typeahead.tty(client: term), "/dev/ttys003")
        XCTAssertNil(typeahead.tty(client: chat))
    }

    func testShellHoldNeedsALetterJustTyped() {
        XCTAssertFalse(typeahead.letterJustTyped(at: 100))
        type("gU", at: 100)
        XCTAssertTrue(typeahead.letterJustTyped(at: 100.1))
        XCTAssertFalse(typeahead.letterJustTyped(at: 100.5))
        type("1", at: 101)
        XCTAssertFalse(typeahead.letterJustTyped(at: 101.1))
    }

    func testShellBelongsToAppOrItsHelper() {
        XCTAssertTrue(ShellOrigin.includes(term, in: [term + ".server"]))
        XCTAssertTrue(ShellOrigin.includes(term, in: [chat, term]))
        XCTAssertFalse(ShellOrigin.includes(term, in: [term + "inal"]))
        XCTAssertFalse(ShellOrigin.includes(term, in: []))
    }

    func testParentOfARootProcessIsReadable() {
        XCTAssertEqual(ShellOrigin.parent(of: 1), 0)
        XCTAssertEqual(ShellOrigin.parent(of: getpid()), getppid())
    }

    func testShellOutsideAnyAppDoesNotArm() {
        enter(at: 100)
        XCTAssertFalse(arm(from: [], at: 100.05))
    }

    func testWordTypedBeforeLateNotificationHolds() {
        enter(at: 100)
        type("gu", at: 100.01)
        XCTAssertTrue(arm(at: 100.05))
        XCTAssertEqual(typeahead.tty(client: term), "/dev/ttys003")
    }

    func testCommandNotStartedByEnterDoesNotArm() {
        XCTAssertFalse(arm(at: 100))
        enter(at: 100)
        XCTAssertFalse(arm(at: 100 + Typeahead.enterLead + 0.1))
        type("gu", at: 101.2)
        XCTAssertNil(typeahead.tty(client: term))
    }

    func testWordStartedAfterWindowDoesNotHold() {
        enterAndArm(at: 100)
        type("gu", at: 100.05 + Typeahead.window + 0.1)
        XCTAssertNil(typeahead.tty(client: term))
    }

    func testLaterWordsOfTypedAheadLinesHold() {
        enterAndArm(at: 100)
        type("git", at: 100.2)
        type(" status", at: 100.4)
        XCTAssertNotNil(typeahead.tty(client: term))
        enter(at: 100.5)
        type("gu", at: 100.6)
        XCTAssertNotNil(typeahead.tty(client: term))
    }

    func testQuotedWordsDoNotHold() {
        enterAndArm(at: 100)
        type("gc -m \"dkssud", at: 100.2)
        XCTAssertNil(typeahead.tty(client: term))
        type(" gktpdy\"", at: 100.3)
        XCTAssertNil(typeahead.tty(client: term))
        type(" ls", at: 100.4)
        XCTAssertNotNil(typeahead.tty(client: term))
    }

    func testApostropheInsideDoubleQuotesDoesNotOpenQuote() {
        enterAndArm(at: 100)
        type("echo \"it's\" gu", at: 100.2)
        XCTAssertNotNil(typeahead.tty(client: term))
    }

    func testBackspacedQuoteDoesNotOpenQuote() {
        enterAndArm(at: 100)
        type("'", at: 100.1)
        typeahead.note(.backspace, client: term, at: 100.15)
        type("gu", at: 100.2)
        XCTAssertNotNil(typeahead.tty(client: term))
    }

    func testEnterAndResetCloseQuote() {
        enterAndArm(at: 100)
        type("echo 'dl", at: 100.1)
        typeahead.note(.reset, client: term, at: 100.2)
        type("gu", at: 100.3)
        XCTAssertNotNil(typeahead.tty(client: term))
    }
}

final class ShellTTYTests: XCTestCase {
    func testModeReadFromAnotherDescriptor() throws {
        let master = posix_openpt(O_RDWR | O_NOCTTY)
        XCTAssertGreaterThanOrEqual(master, 0)
        defer { close(master) }
        XCTAssertEqual(grantpt(master), 0)
        XCTAssertEqual(unlockpt(master), 0)
        let path = String(cString: try XCTUnwrap(ptsname(master)))
        let slave = open(path, O_RDWR | O_NOCTTY)
        XCTAssertGreaterThanOrEqual(slave, 0)
        defer { close(slave) }

        var attributes = termios()
        XCTAssertEqual(tcgetattr(slave, &attributes), 0)
        attributes.c_lflag |= tcflag_t(ICANON)
        XCTAssertEqual(tcsetattr(slave, TCSANOW, &attributes), 0)
        XCTAssertEqual(ShellTTY.mode(path: path), .canonical)

        attributes.c_lflag &= ~tcflag_t(ICANON)
        XCTAssertEqual(tcsetattr(slave, TCSANOW, &attributes), 0)
        XCTAssertEqual(ShellTTY.mode(path: path), .raw)

        XCTAssertEqual(ShellTTY.mode(path: "/dev/ttys-missing"), .unreadable(errno: ENOENT))
    }

    func testPathOfShellOnPseudoTerminal() throws {
        let report = FileManager.default.temporaryDirectory.appendingPathComponent("sime-shell-tty-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: report) }
        let script = Process()
        script.executableURL = URL(fileURLWithPath: "/usr/bin/script")
        script.arguments = ["-q", "/dev/null", "/bin/sh", "-c", "echo pid=$$ tty=$(tty) > \"$1\"; exec sleep 5", "sh", report.path]
        script.standardOutput = FileHandle.nullDevice
        script.standardInput = Pipe()
        try script.run()
        defer { script.terminate() }

        var text = ""
        let deadline = Date().addingTimeInterval(3)
        while !text.contains("\n"), Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
            text = (try? String(contentsOf: report, encoding: .utf8)) ?? ""
        }
        let fields = Dictionary(uniqueKeysWithValues: text.split(whereSeparator: \.isWhitespace).compactMap { field -> (String, String)? in
            let parts = field.split(separator: "=", maxSplits: 1)
            return parts.count == 2 ? (String(parts[0]), String(parts[1])) : nil
        })
        let pid = try XCTUnwrap(fields["pid"].flatMap { pid_t($0) }, text)
        let tty = try XCTUnwrap(fields["tty"], text)
        XCTAssertTrue(tty.hasPrefix("/dev/ttys"), tty)
        XCTAssertEqual(ShellTTY.path(pid: pid), tty)
        XCTAssertEqual(ShellTTY.mode(path: tty), .canonical)
        XCTAssertNil(ShellTTY.path(pid: 0))
    }
}

final class ShellOriginTests: XCTestCase {
    func testBundlesContainingPathFromInnermost() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("sime-origin-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let outer = root.appendingPathComponent("Term.app")
        let inner = outer.appendingPathComponent("Contents/Helpers/Term Server.app")
        for (app, id) in [(outer, "com.example.term"), (inner, "com.example.term.server")] {
            let contents = app.appendingPathComponent("Contents")
            try FileManager.default.createDirectory(at: contents.appendingPathComponent("MacOS"), withIntermediateDirectories: true)
            let plist: [String: Any] = ["CFBundleIdentifier": id, "CFBundlePackageType": "APPL"]
            try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
                .write(to: contents.appendingPathComponent("Info.plist"))
        }
        let executable = inner.appendingPathComponent("Contents/MacOS/server").path
        XCTAssertEqual(ShellOrigin.bundles(containing: executable), ["com.example.term.server", "com.example.term"])
        XCTAssertEqual(ShellOrigin.bundles(containing: "/bin/zsh"), [])
    }

    func testParentOfChildIsThisProcess() throws {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["5"]
        try child.run()
        defer { child.terminate() }
        XCTAssertEqual(ShellOrigin.parent(of: child.processIdentifier), getpid())
        XCTAssertEqual(ShellOrigin.apps(pid: child.processIdentifier), ShellOrigin.apps(pid: getpid()))
    }
}

final class HeldSecureInputTests: XCTestCase {
    func testLeftOverOnlyWhenAnotherAppIsInFront() {
        XCTAssertTrue(HeldSecureInput.isLeftOver(frontWhenEnabled: 100, front: 200))
        XCTAssertFalse(HeldSecureInput.isLeftOver(frontWhenEnabled: 100, front: 100))
        XCTAssertFalse(HeldSecureInput.isLeftOver(frontWhenEnabled: nil, front: 200))
        XCTAssertFalse(HeldSecureInput.isLeftOver(frontWhenEnabled: 0, front: 200))
        XCTAssertFalse(HeldSecureInput.isLeftOver(frontWhenEnabled: 100, front: nil))
    }

    func testNoticeIsSkippedOnlyInAPasswordField() {
        XCTAssertFalse(HeldSecureInput.needsNotice(leftOver: false, focusedSubrole: "AXSecureTextField"))
        XCTAssertTrue(HeldSecureInput.needsNotice(leftOver: false, focusedSubrole: nil))
        XCTAssertTrue(HeldSecureInput.needsNotice(leftOver: false, focusedSubrole: "AXStandardWindow"))
        XCTAssertTrue(HeldSecureInput.needsNotice(leftOver: true, focusedSubrole: "AXSecureTextField"))
    }

    func testNoticeNamesTheAppOnlyWhenKnown() {
        XCTAssertEqual(HeldSecureInput.notice(leftOverFrom: "Firefox"), "Firefox에서 켜진 보안 입력이 남아 영문으로 둡니다")
        XCTAssertEqual(HeldSecureInput.notice(leftOverFrom: nil), "보안 입력이 켜져 있어 영문으로 둡니다")
    }
}

final class MarkerKeyTests: XCTestCase {
    func testSyncAndSentinelKeysDiffer() {
        XCTAssertNotEqual(KeystrokeRewriter.syncKeyCode, KeystrokeRewriter.sentinelKeyCode)
    }

    func testFlipKeyOnAMarkerKeyIsOff() {
        let settings = OptHandler.shared
        let register = { (code: Int) in UserDefaults.standard.register(defaults: [OptHandler.Keys.flipKey: code]) }
        defer { register(80) }
        for marker in [KeystrokeRewriter.syncKeyCode, KeystrokeRewriter.sentinelKeyCode] {
            register(Int(marker))
            XCTAssertEqual(settings.flipKeyCode, -1)
        }
        register(80)
        XCTAssertEqual(settings.flipKeyCode, 80)
    }
}
