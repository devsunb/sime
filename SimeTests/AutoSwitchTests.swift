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

    func testJamoExpressionsStayEnglishButFlip() {
        // 자모만으로 된 표현은 같은 키를 되풀이하는 명령(zz, dd, gg)과 겹쳐 영문으로 두고, 바꾸기 키의 첫 후보로 둔다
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
        // 사전에 없는 굴절형도 영어로 본다(leaks = le + 만이 아니다)
        for word in ["leaks", "tweaks", "streaks", "organisms"] {
            XCTAssertEqual(verdict(word), .english, word)
        }
        // 흔한 낱말 뒤 조사로도 읽히는 드문 굴절형(praus, tableaus)은 조사로 나눈다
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

    func testFlipPutsWholeKoreanBeforeTypedAfterParticleSplit() {
        func order(_ keys: String) -> [String] {
            detector.flipOrder(core: keys).map { $0.render(ParsedToken(keys)) }
        }
        XCTAssertEqual(verdict("gownaus"), .korean("면", keep: 4))
        XCTAssertEqual(order("gownaus"), ["gown면", "해주면", "gownaus"])
        XCTAssertEqual(Array(order("gitdms").prefix(3)), ["git은", "햣은", "gitdms"])
        // 통째로 읽히지 않으면 그대로 친 그대로가 둘째다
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

    /// 바꿀 단어가 없으면 커서 앞 한글 단어를 친 키열로 돌리고, 고친 뒤 Space로 다시 한글로 바꾼다
    func testFlipWithoutWordFlipsHangulBeforeCursor() {
        session.documentTail = "오늘 안녕하세오 "
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 6, insert: "dkssudgktpdh ", then: nil))
        XCTAssertEqual(session.handle(.backspace), .pass)
        XCTAssertEqual(session.handle(.backspace), .pass)
        type("y")
        XCTAssertEqual(space(), .rewrite(delete: 12, insert: "안녕하세요 ", then: nil))
    }

    /// 커서 앞 영문 단어는 한글 후보로 바꾸고, 다시 누르면 차례를 돈다
    func testFlipWithoutWordFlipsEnglishBeforeCursor() {
        session.documentTail = "x rhks"
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 4, insert: "관", then: nil))
        session.documentTail = "x 관"
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 1, insert: "rhks", then: nil))
        session.documentTail = "(dkssud"
        session.reset()
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 6, insert: "안녕", then: nil))
    }

    /// 커서 바로 앞(공백 하나까지)에 단어가 없거나 단어 중간부터 읽었을 수 있으면 바꾸지 않는다
    func testFlipWithoutWordNeedsWordRightBeforeCursor() {
        for tail in ["안녕\n", "안녕  ", "", "안녕)", String(repeating: "a", count: AutoSwitchSession.cursorWordLength)] {
            session.documentTail = tail
            XCTAssertEqual(session.handle(.flip), .consume, tail)
        }
        session.documentTail = nil
        XCTAssertEqual(session.handle(.flip), .consume)
        XCTAssertEqual(session.tailLength, AutoSwitchSession.cursorWordLength)
    }

    /// 끊긴 뒤 이어 친 글자만으로는 깨지는데 앞 영문과 합치면 한글이면 합친다
    func testMergesFrontWhenTypedPartBreaks() {
        type("ud")
        // 미리보기는 방금 친 글자가 아직 앱 글에 없어도 합친 글을 보인다
        XCTAssertEqual(session.preview(tail: "x dkssu", cursor: 7), "안녕")
        XCTAssertNil(session.preview(tail: "x dkssu", cursor: 7, next: "x"))
        session.documentTail = "x dkssud"
        session.documentCursor = 8
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
    }

    /// 이어 친 글자만으로 한글이면 앞 영문은 그대로 둔다
    func testKeepsEnglishFrontWhenTypedPartIsKorean() {
        type("fmf")
        session.documentTail = "x APIfmf"
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "를 ", then: nil))
    }

    /// 커서 뒤에 글자가 붙어 있으면 합치지 않는다
    func testDoesNotMergeInsideWord() {
        type("ud")
        session.documentTail = "x dkssud"
        session.documentNext = "x"
        XCTAssertEqual(space(), .pass)
    }

    /// 바꾸기 키로 영문으로 돌린 단어를 고친 뒤 끝에서 이어 친 글자는 한글이 되어도 앞과 합치고,
    /// 바꾸기 키로 앞만 영문으로 남길 수 있다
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

    /// 영문으로 돌린 단어 중간에서 친 글자는 판정하지 않고, 단어 시작 위치도 잊지 않는다
    func testTypingInsideEditedWordStaysEnglish() {
        session.documentTail = "오늘 안녕하세오"
        session.documentCursor = 8
        _ = session.handle(.flip)
        XCTAssertEqual(session.handle(.reset), .pass)
        type("tp")
        session.documentTail = "오늘 dkssudgktp"
        session.documentCursor = 13
        session.documentNext = "d"
        XCTAssertEqual(session.handle(.move(0x7C, [])), .pass)
        XCTAssertEqual(session.editStart, 3)
    }

    /// 영문으로 돌리지 않은 다른 자리의 단어를 판정하면 단어 시작 위치를 잊는다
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
        // 괄호에 붙여 친 한국어 단어와 괄호 뒤 조사를 따로 판정한다: 설정(config)을
        type("tjfwjd")
        XCTAssertEqual(paren("("), .rewrite(delete: 6, insert: "설정(", then: nil))
        type("config")
        XCTAssertEqual(paren(")"), .pass)
        type("dmf")
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "을 ", then: nil))
        // 빈 단어 앞의 여는 괄호는 단어의 앞 글자로 남는다: (안녕)
        type("(dkssud")
        XCTAssertEqual(session.token, "(dkssud")
        XCTAssertEqual(paren(")"), .rewrite(delete: 6, insert: "안녕)", then: nil))
        // 영문은 그대로 넘긴다: f(x)
        type("f")
        XCTAssertEqual(paren("("), .pass)
        type("x")
        XCTAssertEqual(paren(")"), .pass)
        XCTAssertEqual(session.token, "")
    }

    func testDocumentLagsWhileAppInsertsLate() {
        // 바쁜 Emacs: 단어를 끝낸 키가 올 때 친 글자가 아직 없거나 앞부분만 있다
        type("dkssud")
        session.documentTail = "❯ 안녕 "
        XCTAssertTrue(session.documentLags)
        session.documentTail = "❯ dks"
        XCTAssertTrue(session.documentLags)
        // 다 들어오면 평소대로 바꾼다
        session.documentTail = "❯ dkssud"
        XCTAssertFalse(session.documentLags)
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
        // Vim의 idkssud: 끝 여섯 글자가 앱 글과 맞으면 기다리지 않고 i만 버린다
        type("idkssud")
        session.documentTail = "x dkssud"
        XCTAssertFalse(session.documentLags)
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
        // 앱이 글을 알려 주지 않으면 기다리지 않는다
        type("dkssud")
        session.documentTail = nil
        XCTAssertFalse(session.documentLags)
    }

    func testSlashDoesNotEndWord() {
        type("rhks/dud")
        XCTAssertEqual(space(), .pass)
        type("~/dl/fd")
        XCTAssertEqual(space(), .pass)
    }

    func testFlipAndBackspaceAfterParenthesis() {
        type("ask")
        XCTAssertEqual(paren("("), .pass)
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "나(", then: nil))
        _ = session.handle(.reset)
        // 괄호를 지우면 영문으로 남은 단어를 다시 연다
        type("dkssdu")
        XCTAssertEqual(paren("("), .pass)
        XCTAssertEqual(session.handle(.backspace), .pass)
        XCTAssertEqual(session.token, "dkssdu")
        // 앱 글이 단어와 괄호로 끝나지 않으면 바꾸지 않는다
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
        // 치는 중: 한 번이면 한글, 두 번이면 친 그대로. 공백은 넣지 않는다
        type("dkssud")
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 6, insert: "안녕", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 2, insert: "dkssud", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 6, insert: "안녕", then: nil))
        // Shift 늦게 떼기 판정을 하지 않는다
        _ = session.handle(.reset)
        type("g", at: 1.0)
        _ = session.handle(.character("O", shift: true, time: 1.0))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 2, insert: "햬", then: nil))
    }

    func testFlipKeyAfterSpaceTogglesLastWord() {
        // 영문으로 남은 단어는 한글 후보를 모두 돈 뒤 친 그대로로, 한글로 바뀐 단어는 친 그대로부터 간다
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

    func testLearnsWholeKoreanChosenAfterParticleSplit() {
        var learned: [String] = []
        session.learnKorean = { learned.append($0) }
        type("gownaus")
        _ = space()
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 6, insert: "해주면 ", then: nil))
        XCTAssertEqual(learned, [], "더 돌릴 수 있으니 다음으로 넘어갈 때 배운다")
        type("w")
        XCTAssertEqual(learned, ["gownaus"])

        // 친 그대로까지 돌린 단어, 고치지 않은 단어, 지운 단어는 배우지 않는다
        learned = []
        session.reset()
        type("gownaus")
        _ = space()
        _ = session.handle(.flip)
        _ = session.handle(.flip)
        type("w")
        type("gownaus")
        _ = space(at: 11)
        type("w")
        session.reset()
        type("gownaus")
        _ = space(at: 12)
        _ = session.handle(.flip)
        _ = session.handle(.backspace)
        type("w")
        XCTAssertEqual(learned, [])
    }

    func testFlippedWordThenTyping() {
        // 바꾼 단어 뒤에 붙여 친 글자는 새 단어다
        type("1")
        XCTAssertEqual(session.handle(.flip), .consume)
        _ = session.handle(.reset)
        type("dkssud")
        _ = session.handle(.flip)
        type("gktpdy")
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "하세요 ", then: nil))
        // 친 그대로로 되돌린 단어는 Backspace로 다시 열린다(공백이 없으므로 마지막 글자가 지워진다)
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
        for word in ["~/dl", "./dl", "-rf", "$dl", "gks/dud"] {
            type(word)
            XCTAssertEqual(space(), .pass, word)
        }
        // 자동으로 바꾸지 않는 꼴도 바꾸기 키로는 덩이마다 바꾸고 되돌린다
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 8, insert: "한/영 ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 4, insert: "gks/영 ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 2, insert: "dud ", then: nil))
        type("gks/dud")
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 7, insert: "한/영", then: nil))
        _ = session.handle(.reset)
        type("~/dl")
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 2, insert: "이", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 1, insert: "dl", then: nil))
    }

    func testDocumentTailDropsKeysTheAppDidNotInsert() {
        // Vim, evil normal mode의 i는 앱 글에 들어가지 않는다
        type("idkssud")
        session.documentTail = "x dkssud"
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
        type("ciwrmf")
        session.documentTail = "ab rmf"
        XCTAssertEqual(space(), .rewrite(delete: 3, insert: "글 ", then: nil))
        // normal mode 명령만 친 것은 앱 글에 없으므로 건드리지 않는다
        type("gg")
        session.documentTail = "xy"
        XCTAssertEqual(space(), .pass)
        // 앱이 알려 주지 않으면 친 키가 모두 들어갔다고 본다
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
        // nvim이 줄 끝 공백을 listchars로 그리면 터미널은 그 글자를 알려 준다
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
        // 조사가 아니면 자동으로는 두고, 바꾸기 키로 뒤 덩이만 바꿀 수 있다
        type("H100rkqt")
        XCTAssertEqual(space(), .pass)
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 5, insert: "값 ", then: nil))
    }

    func testFlipReachesWordsGluedWithoutSpace() {
        // 자동으로는 영문으로 두고, 바꾸기 키 한 번에 붙여 친 두 낱말로 바꾼다
        for (keys, delete, insert) in [("HTTPdycjd", 6, "요청 "), ("Simedlqfurrl", 9, "입력기 "), ("Gitwjwkdth", 8, "저장소 "),
                                       ("dkssudAPI", 10, "안녕API "), ("tjqltmAPI", 10, "서비스API ")] {
            type(keys)
            XCTAssertEqual(space(), .pass, keys)
            XCTAssertEqual(session.handle(.flip), .rewrite(delete: delete, insert: insert, then: nil), keys)
        }
        // 전체가 한글로 읽히는 단어와 영어+조사는 그대로다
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

        XCTAssertTrue(files.learn("dlTek"))
        XCTAssertFalse(files.learn("dlTek"), "이미 배운 키열은 다시 적지 않는다")
        XCTAssertFalse(files.learn("the"), "korean.txt에 있는 키열은 적지 않는다")
        let text = try String(contentsOf: dir.appendingPathComponent("learned.txt"), encoding: .utf8)
        XCTAssertEqual(text, UserWordFiles.learnedHeader + "dlTek\n")
        XCTAssertTrue(files.refresh(force: true))
        XCTAssertEqual(files.learned, ["dlTek"])

        let lists = AutoSwitchLists.current(files)
        XCTAssertEqual(lists.userKorean, ["the", "dlTek"])
        XCTAssertEqual(lists.userSplitBlock, ["gown"])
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
        // 영문으로 남는 단어는 한글로 읽혀도(솓) 미리보기를 띄우지 않는다
        type("the")
        XCTAssertNil(session.preview())
        _ = session.handle(.reset)
        type("ls")
        XCTAssertNil(session.preview())
    }

    func testCommandLikeWordsConvertAndFlipBack() {
        // 명령, alias와 겹치는 짧은 단어도 다른 단어처럼 바로 바꾸고, 명령은 앱이 알리거나 바꾸기 키로 되돌린다
        type("dl")
        XCTAssertEqual(session.preview(), "이")
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "이 ", then: nil))
        type("qkdtlr")
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "방식 ", then: nil))
        type("rm")
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "그 ", then: nil))
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 2, insert: "rm ", then: nil))
        _ = session.handle(.reset)
        // 앱이 명령 키라고 알리면(reset) 그 단어는 바꾸지 않는다
        type("rm")
        _ = session.handle(.reset)
        XCTAssertEqual(space(), .pass)
    }

    func testHeldWordStaysEnglishButFlips() {
        // zsh 명령줄처럼 앱이 명령이라고 알린 단어는 Space에서 바꾸지 않고, 바꾸기 키로는 바꾼다
        type("rm")
        session.holdEnglish()
        XCTAssertNil(session.preview())
        XCTAssertEqual(space(), .pass)
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "그 ", then: nil))
        // 다음 단어에는 걸리지 않는다
        type("vkdlf")
        XCTAssertEqual(space(), .rewrite(delete: 5, insert: "파일 ", then: nil))
        // 단어가 끝난 뒤 온 알림은 다음 단어에 걸지 않는다
        session.holdEnglish()
        type("dl")
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "이 ", then: nil))
        // 치는 중에 누른 바꾸기 키도 바꾼다
        type("gks")
        session.holdEnglish()
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "한", then: nil))
    }

    func testFirstWordStaysEnglishInCommandApps() {
        // Raycast처럼 첫 단어를 명령으로 받는 앱에서는 입력 칸 맨 앞 단어만 Space에서 영문으로 둔다
        session.holdsFirstWord = true
        type("dl")
        session.holdIfFirstWord(cursor: 1)
        XCTAssertNil(session.preview())
        XCTAssertEqual(space(), .pass)
        type("dkssud")
        session.holdIfFirstWord(cursor: 9)
        XCTAssertEqual(space(), .rewrite(delete: 6, insert: "안녕 ", then: nil))
        // 맨 앞 단어도 바꾸기 키로는 바꾼다
        _ = session.handle(.reset)
        type("gks")
        session.holdIfFirstWord(cursor: 3)
        XCTAssertEqual(session.handle(.flip), .rewrite(delete: 3, insert: "한", then: nil))
        // 그런 앱이 아니면 맨 앞 단어도 바꾼다
        _ = session.handle(.reset)
        session.holdsFirstWord = false
        type("dl")
        session.holdIfFirstWord(cursor: 2)
        XCTAssertEqual(space(), .rewrite(delete: 2, insert: "이 ", then: nil))
    }

    func testPlaceholderTailIsNotDocumentText() {
        // Google Docs의 숨은 입력 칸은 폭 없는 공백 하나만 알려 준다. 그 글로 친 키를 버리지 않는다.
        XCTAssertTrue(AutoSwitchSession.isPlaceholder("\u{200B}"))
        XCTAssertTrue(AutoSwitchSession.isPlaceholder("\u{FEFF}\u{200B}"))
        XCTAssertFalse(AutoSwitchSession.isPlaceholder(""))
        XCTAssertFalse(AutoSwitchSession.isPlaceholder("\u{200B}a"))
        XCTAssertFalse(AutoSwitchSession.isPlaceholder("dkssud"))
    }

    func testRelayFieldIsNotDocumentText() {
        // Chrome의 Google Docs는 숨은 칸에 방금 친 글자 하나만 남긴다(커서 1)
        XCTAssertTrue(AutoSwitchSession.isRelayField(cursor: 1, requested: 6))
        XCTAssertTrue(AutoSwitchSession.isRelayField(cursor: 0, requested: 2))
        // 한 글자만 물을 때와 칸에 글이 쌓이는 보통 입력 칸은 그 글을 쓴다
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
    /// Slack(Chromium)은 입력기가 먹은 ←도 페이지에 넘겨, 입력기에서 확정하면 커서가 먼저 움직인 뒤 엉뚱한 자리를
    /// 지운다(테스트 xptmxm← -> 테스트테스트m). 수정키 없는 이동 키도 탭에서 확정한다.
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

    /// Emacs가 켜진 채로 Hammerspoon이 뒤에 켜졌다 꺼지면 Emacs로 돌아간다(비우면 이벤트 탭이 Cmd+Left를 놓친다)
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

    /// 다시 켜진 컨트롤러는 맨 뒤로 가고, 놓아준 컨트롤러는 남지 않는다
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

    /// 다시 보낸 Opt+Left를 앱(Emacs)이 먼저 가져가도, 뒤에 친 그냥 Left는 세션에 간다
    func testPassThroughMatchesModifiers() {
        let (rewriter, _) = rewriter()
        rewriter.passThrough(KeystrokeRewriter.QueuedKey(keyCode: 0x7B, flags: .maskAlternate))
        XCTAssertFalse(rewriter.takePassThrough(0x7B, flags: []))
        XCTAssertTrue(rewriter.takePassThrough(0x7B, flags: .maskAlternate))
    }

    /// 앞서 보낸 키가 입력기에 오지 않았어도 뒤에 보낸 키가 오면 알아보고, 앞의 것은 잊는다
    func testPassThroughSkipsKeysThatNeverCame() {
        let (rewriter, _) = rewriter()
        rewriter.passThrough(KeystrokeRewriter.QueuedKey(keyCode: 0x7B, flags: .maskAlternate))
        rewriter.passThrough(KeystrokeRewriter.QueuedKey(keyCode: 0x24, flags: []))
        XCTAssertTrue(rewriter.takePassThrough(0x24, flags: []))
        XCTAssertFalse(rewriter.takePassThrough(0x7B, flags: .maskAlternate))
    }

    /// 판정 기다림과 겹쳐 바꾸기가 둘이 되면, 뒤의 경계 키는 버리지 않고 보낸다
    func testSecondRewriteStillSendsItsBoundaryKey() {
        let (rewriter, posted) = rewriter()
        let client = FakeClient(bundle: "com.example.chat")
        rewriter.start(deleteCount: 1, text: "가", then: nil, client: client)
        let before = posted().count
        rewriter.start(deleteCount: 2, text: "안녕", then: .enter([]), client: client)
        XCTAssertEqual(Array(posted().dropFirst(before)), [KeystrokeRewriter.returnKeyCode])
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

    private func rewriter() -> (KeystrokeRewriter, () -> [CGKeyCode]) {
        let rewriter = KeystrokeRewriter()
        var posted: [CGKeyCode] = []
        rewriter.poster = { keyCode, _, _ in posted.append(keyCode) }
        return (rewriter, { posted })
    }

    /// 지우는 사이에 입력기가 꺼졌다 켜져도(Slack) 같은 앱의 새 입력 칸에 한글을 넣는다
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

    /// 바꾸는 사이에 다른 앱으로 옮겨 갔으면 그 앱에 한글을 넣지 않고, 붙잡은 키는 다시 보낸다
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

    /// 입력기가 꺼지지 않았으면 바꾸기를 시작한 입력 칸에 넣는다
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

/// 글을 받기만 하는 입력 칸
private final class FakeClient: NSObject, IMKTextInput {
    let bundle: String
    var inserted: [String] = []
    init(bundle: String) { self.bundle = bundle }
    func insertText(_ string: Any!, replacementRange: NSRange) { inserted.append(string as? String ?? "") }
    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {}
    func selectedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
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
