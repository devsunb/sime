import Foundation

// MARK: - Types

enum TokenLanguage {
    case english
    case korean
}

/// 토큰을 어떻게 확정할지. keep은 본문 앞에서 영어로 남길 글자 수이고, hangul은 그 뒤 키를 바꿀 글이다.
struct TokenVerdict: Equatable {
    let language: TokenLanguage
    let keep: Int
    let hangul: String

    static let english = TokenVerdict(language: .english, keep: 0, hangul: "")

    static func korean(_ text: String, keep: Int = 0) -> TokenVerdict {
        TokenVerdict(language: .korean, keep: keep, hangul: text)
    }

    func render(_ token: ParsedToken) -> String {
        guard language == .korean else { return token.leading + token.core + token.trailing }
        return token.leading + String(token.core.prefix(keep)) + hangul + token.trailing
    }
}

/// 공백 사이 글을 앞의 여는 문장부호, 본문, 뒤의 닫는 문장부호로 나눈 것
struct ParsedToken: Equatable {
    static let opening: Set<Character> = ["(", "[", "{", "\"", "'", "`", "<"]
    static let closing: Set<Character> = [")", "]", "}", "\"", "'", "`", ">", ".", ",", "!", "?", ":", ";", "~"]

    let leading: String
    let core: String
    let trailing: String

    init(_ token: String) {
        let chars = Array(token)
        var start = 0
        var end = chars.count
        while start < end, ParsedToken.opening.contains(chars[start]) { start += 1 }
        while end > start, ParsedToken.closing.contains(chars[end - 1]) { end -= 1 }
        leading = String(chars[..<start])
        core = String(chars[start..<end])
        trailing = String(chars[end...])
    }
}

// MARK: - DubeolKeys

/// 한글을 두벌식 키열로 되돌린다(안녕 -> dkssud). 바꾸기 키가 앱 글의 한글 단어를 친 키로 돌릴 때 쓴다.
/// 한글이 아닌 글자는 그대로 둔다.
enum DubeolKeys {
    private static let choseong = ["r", "R", "s", "e", "E", "f", "a", "q", "Q", "t", "T", "d", "w", "W", "c", "z", "x",
                                   "v", "g"]
    private static let jungseong = ["k", "o", "i", "O", "j", "p", "u", "P", "h", "hk", "ho", "hl", "y", "n", "nj", "np",
                                    "nl", "b", "m", "ml", "l"]
    private static let jongseong = ["", "r", "R", "rt", "s", "sw", "sg", "e", "f", "fr", "fa", "fq", "ft", "fx", "fv",
                                    "fg", "a", "q", "qt", "t", "T", "d", "w", "c", "z", "x", "v", "g"]
    /// 호환 자모 ㄱ(U+3131)부터 ㅣ(U+3163)까지
    private static let jamo = ["r", "R", "rt", "s", "sw", "sg", "e", "E", "f", "fr", "fa", "fq", "ft", "fx", "fv", "fg",
                               "a", "q", "Q", "qt", "t", "T", "d", "w", "W", "c", "z", "x", "v", "g",
                               "k", "o", "i", "O", "j", "p", "u", "P", "h", "hk", "ho", "hl", "y", "n", "nj", "np",
                               "nl", "b", "m", "ml", "l"]

    static func keys(for text: String) -> String {
        var keys = ""
        for scalar in text.unicodeScalars {
            let value = Int(scalar.value)
            switch value {
            case 0xAC00...0xD7A3:
                let index = value - 0xAC00
                keys += choseong[index / 588] + jungseong[index % 588 / 28] + jongseong[index % 28]
            case 0x3131...0x3163:
                keys += jamo[value - 0x3131]
            default:
                keys.unicodeScalars.append(scalar)
            }
        }
        return keys
    }
}

// MARK: - DubeolComposer

/// 키열을 Sime 두벌식 오토마타로 조합한다.
final class DubeolComposer {
    private let keyboard: KeyboardType

    init(keyboard: KeyboardType = KeyboardDubeol()) {
        self.keyboard = keyboard
    }

    /// clean은 낱자모 없이 완성 음절만 나왔는지다. 한글 키가 아닌 글자가 있으면 nil이다.
    func compose(_ keys: String) -> (text: String, clean: Bool)? {
        let hangul = Hangul()
        hangul.start(keyboard: keyboard)
        for ch in keys {
            guard hangul.process(String(ch)) else { return nil }
            _ = hangul.consumePreedit()
        }
        hangul.flush()
        let units = hangul.consumeCommit()
        let text = String(utf16CodeUnits: units, count: units.count)
        return (text, AutoSwitchDetector.isCompleteHangul(text))
    }
}

// MARK: - StrictDubeol

/// 순서 보정 없는 표준 두벌식으로 조합했을 때 완성 음절만 나오는지 본다.
///
/// Sime 두벌식은 모음 뒤에 친 자음을 같은 음절의 초성으로 넣는다(ㅣ+ㄴ -> 니). 이 보정을 판정에 쓰면
/// ls, is, in 같은 영어가 한글로 읽히므로, 판정은 표준 구조로 하고 넣을 글만 Sime 조합기로 만든다.
enum StrictDubeol {
    private static let vowelKeys: Set<Character> = [
        "y", "u", "i", "o", "p", "h", "j", "k", "l", "b", "n", "m",
        "Y", "U", "I", "O", "P", "H", "J", "K", "L", "B", "N", "M",
    ]
    private static let compoundVowels: Set<String> = ["hk", "ho", "hl", "nj", "np", "nl", "ml"]
    private static let compoundFinals: Set<String> = ["rt", "sw", "sg", "fr", "fa", "fq", "ft", "fx", "fv", "fg", "qt"]
    private static let nonFinalKeys: Set<Character> = ["Q", "W", "E"]

    static func isComplete(_ keys: String) -> Bool {
        var hasCho = false
        var jung = ""
        var jong = ""
        var complete = true
        var any = false

        func flush() {
            if hasCho != !jung.isEmpty { complete = false }
            hasCho = false
            jung = ""
            jong = ""
        }

        for key in keys {
            guard key.isASCII, key.isLetter else { return false }
            any = true
            if vowelKeys.contains(key) {
                if !jong.isEmpty {
                    // 도깨비불: 마지막 받침 자음을 다음 음절 초성으로 옮긴다
                    let last = jong.removeLast()
                    _ = last
                    flush()
                    hasCho = true
                    jung = String(key)
                } else if hasCho, jung.isEmpty {
                    jung = String(key)
                } else if !jung.isEmpty, jung.count == 1, compoundVowels.contains((jung + String(key)).lowercased()) {
                    jung += String(key)
                } else {
                    flush()
                    jung = String(key)
                }
                continue
            }
            if !hasCho, jung.isEmpty {
                hasCho = true
            } else if hasCho, jung.isEmpty {
                flush()
                hasCho = true
            } else if !hasCho {
                flush()
                hasCho = true
            } else if jong.isEmpty, !nonFinalKeys.contains(key) {
                jong = String(key)
            } else if jong.count == 1, compoundFinals.contains(jong.lowercased() + String(key).lowercased()),
                      key.isLowercase || !nonFinalKeys.contains(key) {
                jong += String(key)
            } else {
                flush()
                hasCho = true
            }
        }
        flush()
        return any && complete
    }
}

// MARK: - AutoSwitchLists

struct AutoSwitchLists {
    var english: Set<String>
    var splitBlock: Set<String>
    var wholeWords: Set<String>
    var particleKeys: Set<String>
    var userEnglish: Set<String> = []
    var userKorean: Set<String> = []
    /// 조사로 나누지 않을 영어 앞부분(korean.txt의 gown*). splitBlock과 같은 일을 사람이 정한다.
    var userSplitBlock: Set<String> = []

    static func words(_ literal: String) -> Set<String> {
        Set(literal.split(separator: "\n").map(String.init).filter { !$0.isEmpty })
    }

    static let builtin = AutoSwitchLists(
        english: words(EnglishWordList.english),
        splitBlock: words(EnglishWordList.splitBlock),
        wholeWords: words(EnglishWordList.wholeWords),
        particleKeys: words(EnglishWordList.particleKeys)
    )

    /// 기본 목록에 사용자 단어 파일(UserWordFiles)을 더한다.
    static func current(_ files: UserWordFiles = .shared) -> AutoSwitchLists {
        var lists = builtin
        lists.userEnglish = files.english
        lists.userKorean = files.korean.union(files.learned)
        lists.userSplitBlock = files.koreanPrefixes
        return lists
    }
}

// MARK: - UserWordFiles

/// 사람이 고치는 단어 목록 파일(~/.config/sime/english.txt, korean.txt)과 Sime가 쓰는 학습 파일(learned.txt).
/// 한 줄에 하나, #으로 시작하는 줄과 빈 줄은 건너뛰고, 공백 뒤의 #부터 줄 끝까지는 주석으로 지운다. english.txt의 단어는 늘 영문으로 두고, korean.txt의
/// 키열은 늘 한글로 바꾼다. korean.txt에서 *로 끝나는 줄(gown*)은 그 앞부분을 한글로 보고, 뒤에 조사가 와도
/// 영어+조사로 나누지 않는다는 뜻이다. glob처럼 "이 앞부분 뒤에 무엇이든(없어도 된다)"으로 읽히는 표기를 따랐다. learned.txt는 korean.txt처럼 읽는다.
/// 파일을 고치면 입력기를 다시 빌드하거나 띄우지 않아도 다음 단어 경계에서 다시 읽는다.
final class UserWordFiles {
    static let shared = UserWordFiles(
        directory: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/sime"))

    let directory: URL
    private(set) var english: Set<String> = []
    private(set) var korean: Set<String> = []
    private(set) var koreanPrefixes: Set<String> = []
    private(set) var learned: Set<String> = []
    private var stamps: [String: Date] = [:]
    private var lastCheck = Date.distantPast
    /// 단어 경계마다 파일 시각을 보지 않도록 이 간격 안의 확인은 건너뛴다.
    var checkInterval: TimeInterval = 1

    init(directory: URL) {
        self.directory = directory
        refresh(force: true)
    }

    /// 파일이 바뀌었으면 다시 읽고 true를 돌려준다.
    @discardableResult
    func refresh(force: Bool = false, now: Date = Date()) -> Bool {
        guard force || now.timeIntervalSince(lastCheck) >= checkInterval else { return false }
        lastCheck = now
        let names = ["english.txt", "korean.txt", "learned.txt"]
        var current: [String: Date] = [:]
        for name in names {
            let path = directory.appendingPathComponent(name).resolvingSymlinksInPath().path
            if let date = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date {
                current[name] = date
            }
        }
        guard force || current != stamps else { return false }
        stamps = current
        english = read("english.txt")
        let koreanLines = read("korean.txt")
        korean = koreanLines.filter { !$0.hasSuffix("*") }
        koreanPrefixes = Set(koreanLines.filter { $0.hasSuffix("*") && $0.count > 1 }.map { String($0.dropLast()) })
        learned = read("learned.txt")
        Log.shared.info("[Words] english=\(english.count) korean=\(korean.count) prefixes=\(koreanPrefixes.count) learned=\(learned.count) from \(directory.path)")
        return true
    }

    static let learnedHeader = "# Sime가 바꾸기 키로 고친 단어를 적는 파일이다. korean.txt처럼 늘 한글로 바꾼다. 줄을 지우면 잊는다.\n"

    /// 바꾸기 키로 고친 키열을 learned.txt 끝에 적는다. 이미 있으면 false다.
    @discardableResult
    func learn(_ keys: String) -> Bool {
        guard !keys.isEmpty, !korean.contains(keys), !learned.contains(keys) else { return false }
        let url = directory.appendingPathComponent("learned.txt")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: url.path) {
                try Self.learnedHeader.write(to: url, atomically: true, encoding: .utf8)
            }
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data((keys + "\n").utf8))
        } catch {
            Log.shared.error("[Words] \(url.path) 쓰기 실패: \(error.localizedDescription)")
            return false
        }
        learned.insert(keys)
        return true
    }

    private func read(_ name: String) -> Set<String> {
        let url = directory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            return Set(text.split(whereSeparator: \.isNewline)
                .map(Self.stripComment)
                .filter { !$0.isEmpty })
        } catch {
            Log.shared.error("[Words] \(url.path) 읽기 실패: \(error.localizedDescription)")
            return []
        }
    }

    /// 공백 없이 붙은 #(c#)은 단어의 일부로 둔다.
    static func stripComment(_ line: Substring) -> String {
        var body = line
        if let mark = line.range(of: #"(^|\s)#"#, options: .regularExpression) { body = line[..<mark.lowerBound] }
        return body.trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - AutoSwitchDetector

/// 영문으로 친 토큰을 한글로 바꿀지 정한다.
final class AutoSwitchDetector {
    static let shiftedKoreanKeys: Set<Character> = ["Q", "W", "E", "R", "T", "O", "P"]

    /// 같은 자모를 되풀이하는 표현(ㅋㅋ, ㅇㅇ, ㅠㅠ 등)에 쓰는 자모
    static let repeatableJamo: Set<Character> = [
        "ㅋ", "ㅎ", "ㅇ", "ㅂ", "ㄷ", "ㄱ", "ㄴ", "ㅌ", "ㅊ", "ㅠ", "ㅜ", "ㅡ", "ㅃ", "ㅉ", "ㄸ", "ㄲ", "ㅆ",
    ]
    static let laughJamo: Set<Character> = ["ㅋ", "ㅎ"]
    static let cryJamo: Set<Character> = ["ㅠ", "ㅜ"]
    static let fixedJamoExpressions: Set<String> = [
        "ㄹㅇ", "ㅎㅇ", "ㅇㅋ", "ㄱㅅ", "ㅈㅅ", "ㅇㅈ", "ㅂㅇ", "ㅊㅋ", "ㄱㅊ", "ㅁㅊ", "ㅅㄱ",
        "ㅜㅡㅜ", "ㅠㅡㅠ", "ㅠㅅㅠ", "ㅇㅅㅇ", "ㅡㅅㅡ",
    ]
    /// 문장부호가 끼어 있어 키열 그대로 맞추는 표현
    static let punctuatedJamoExpressions: [String: String] = [
        "n.n": "ㅜ.ㅜ", "b.b": "ㅠ.ㅠ", "m.m": "ㅡ.ㅡ", "n_n": "ㅜ_ㅜ", "b_b": "ㅠ_ㅠ",
    ]

    var lists: AutoSwitchLists
    private let composer: DubeolComposer

    init(lists: AutoSwitchLists, composer: DubeolComposer = DubeolComposer()) {
        self.lists = lists
        self.composer = composer
    }

    static func isCompleteHangul(_ text: String) -> Bool {
        !text.isEmpty && text.unicodeScalars.allSatisfy { (0xAC00...0xD7A3).contains($0.value) }
    }

    static func isJamoExpression(_ text: String) -> Bool {
        let chars = Array(text)
        guard chars.count >= 2 else { return false }
        if fixedJamoExpressions.contains(text) { return true }
        if Set(chars).count == 1, repeatableJamo.contains(chars[0]) { return true }
        return chars.allSatisfy(laughJamo.contains) || chars.allSatisfy(cryJamo.contains)
    }

    /// 소문자, 첫 글자만 대문자, 모두 대문자처럼 영어에서 쓰는 대소문자인지
    static func isConventionalCase(_ word: String) -> Bool {
        if word == word.lowercased() || word == word.uppercased() { return true }
        guard let first = word.first, first.isUppercase else { return false }
        return word.dropFirst().allSatisfy { $0.isLowercase }
    }

    /// 두벌식에서 Shift가 자모를 바꾸지 않는 키의 대문자가 있는지
    static func hasForeignUppercase(_ word: String) -> Bool {
        word.contains { $0.isUppercase && !shiftedKoreanKeys.contains($0) }
    }

    /// Shift를 늦게 떼서 Shift 자리(QWERTOP) 다음 키까지 대문자가 된 것(TKfkd -> Tkfkd)과, 일찍 눌러 그 앞 키까지
    /// 대문자가 된 것(dLT -> dlT)을 소문자로 되돌린다. Shift가 자모를 바꾸지 않는 키만 되돌린다.
    /// 일찍 누른 것은 소문자 뒤에서 두 글자만 대문자일 때만 본다. 단어 첫 대문자(APi)와 약어(HTTP)는 영어 표시라 두기 때문이다.
    static func undoShiftRollover(_ keys: String) -> String {
        // 세 글자 이상 모두 대문자면 영어 약어로 본다(TODO, TLS)
        if keys.count >= 3, keys == keys.uppercased() { return keys }
        var chars = Array(keys)
        var carrying = false
        for i in chars.indices {
            let ch = chars[i]
            if shiftedKoreanKeys.contains(ch) {
                carrying = true
            } else if carrying, ch.isUppercase {
                chars[i] = Character(ch.lowercased())
                carrying = false
            } else {
                carrying = false
            }
        }
        for i in chars.indices.dropFirst() where i + 1 < chars.count {
            guard chars[i - 1].isLowercase, chars[i].isUppercase, !shiftedKoreanKeys.contains(chars[i]),
                  shiftedKoreanKeys.contains(chars[i + 1]), i + 2 == chars.count || chars[i + 2].isLowercase else { continue }
            chars[i] = Character(chars[i].lowercased())
        }
        return String(chars)
    }

    /// 규칙: 낱자모 없이 한글로 읽히고 영어 목록에 없으면 한글, 나머지는 영문.
    /// 한글 단어에 붙인 자모 묶음(좋다ㅋㅋ), 영어 뒤 조사(git은)는 따로 본다. 자모만으로 된 표현(ㅋㅋ, ㅇㅇ)은
    /// 같은 키를 되풀이하는 명령(zz, dd)과 겹쳐 영문으로 두고, 바꾸기 키로만 바꾼다.
    func verdict(core typed: String) -> TokenVerdict {
        guard !typed.isEmpty else { return .english }
        let core = Self.undoShiftRollover(typed)
        if let (cut, suffix, kind) = Self.afterPrefix(core), kind != .other {
            if kind == .identifier {
                // F19가, utf8에: 글자가 섞인 앞부분 뒤에는 조사만 바꾼다
                guard isParticles(suffix), let particle = composer.compose(suffix), particle.clean else { return .english }
                return .korean(particle.text, keep: cut)
            }
            let inner = verdict(core: suffix)
            guard inner.language == .korean else { return .english }
            return .korean(inner.hangul, keep: cut + inner.keep)
        }
        guard core.allSatisfy({ $0.isASCII && $0.isLetter }) else { return .english }

        let lower = core.lowercased()
        if lists.userEnglish.contains(core) || lists.userEnglish.contains(lower) { return .english }
        guard let composed = composer.compose(core) else { return .english }
        if lists.userKorean.contains(core) || lists.userKorean.contains(lower) { return .korean(composed.text) }
        // korean.txt의 gown*은 glob처럼 gown 자체도 덮는다
        if lists.userSplitBlock.contains(core) || lists.userSplitBlock.contains(lower), composed.clean {
            return .korean(composed.text)
        }
        if Self.hasForeignUppercase(core) {
            return split(core, wholeIsClean: false) ?? .english
        }
        if !StrictDubeol.isComplete(core) {
            if let mixed = jamoRunBesideKorean(core) { return .korean(mixed) }
            return split(core, wholeIsClean: false) ?? .english
        }
        if Self.isConventionalCase(core), lists.english.contains(lower) { return .english }
        return split(core, wholeIsClean: true) ?? .korean(composed.text)
    }

    /// Shift+Space로 돌아가며 고를 판정들. 영문, 영어+조사, 자모 묶음을 붙인 한글, 전체 한글 순이다.
    func candidates(core typed: String) -> [TokenVerdict] {
        let core = Self.undoShiftRollover(typed)
        var list: [TokenVerdict] = [.english]
        // 이름 뒤(F19rk)는 뒤 덩이만, 경로나 낱말 사이 기호(gks/dud)는 덩이마다 바꾼 것을 먼저 둔다
        var afterName: [TokenVerdict] = []
        var segmentsFirst = true
        if let (cut, suffix, kind) = Self.afterPrefix(core) {
            segmentsFirst = kind == .other
            for item in candidates(core: suffix) where item.language == .korean {
                afterName.append(.korean(item.hangul, keep: cut + item.keep))
            }
        }
        var segments: [TokenVerdict] = []
        if !core.allSatisfy({ $0.isASCII && $0.isLetter }), let whole = segmentsHangul(core) { segments = [whole] }
        list += segmentsFirst ? segments + afterName : afterName + segments
        if let expression = Self.punctuatedJamoExpressions[core] { list.append(.korean(expression)) }
        if core.allSatisfy({ $0.isASCII && $0.isLetter }) {
            let complete = StrictDubeol.isComplete(core)
            if let split = split(core, wholeIsClean: complete, checkWholeWords: false) { list.append(split) }
            if !complete, let mixed = jamoRunBesideKorean(core) { list.append(.korean(mixed)) }
            // Shift 늦게 떼기 되돌리기가 약어를 바꾸므로(APi) 친 그대로도 본다
            if let glued = gluedWords(core, wholeIsComplete: complete)
                ?? (typed == core ? nil : gluedWords(typed, wholeIsComplete: complete)) { list.append(glued) }
            if let composed = composer.compose(core) { list.append(.korean(composed.text)) }
        }
        list.append(verdict(core: typed))
        return Self.uniqueByText(list, core: typed)
    }

    /// 넣을 글이 같은 판정은 하나만 남긴다(+두벌식을 앞부분 나누기와 덩이 바꾸기가 함께 내는 경우).
    private static func uniqueByText(_ list: [TokenVerdict], core: String) -> [TokenVerdict] {
        let token = ParsedToken(core)
        var seen: Set<String> = []
        var unique: [TokenVerdict] = []
        for item in list where seen.insert(item.render(token)).inserted { unique.append(item) }
        return unique
    }

    /// 글자 덩이마다 바꾸기 키를 한 번 누른 글로 바꾼 것(gks/dud -> 한/영). 글자가 아닌 것은 그대로 둔다.
    /// 한 덩이도 바뀌지 않으면 nil이다. 자동 판정에는 쓰지 않는다(경로, URL, 코드).
    private func segmentsHangul(_ core: String) -> TokenVerdict? {
        var out = ""
        var run = ""
        var changed = false
        func flush() {
            guard !run.isEmpty else { return }
            if let first = flipOrder(core: run).first, first.language == .korean {
                out += first.render(ParsedToken(run))
                changed = true
            } else {
                out += run
            }
            run = ""
        }
        for ch in core {
            if ch.isASCII && ch.isLetter {
                run.append(ch)
            } else {
                flush()
                out.append(ch)
            }
        }
        flush()
        return changed ? .korean(out) : nil
    }

    /// 바꾸기 키의 차례. 한 번 누르면 가장 그럴듯한 한글이다. 한글로 바꾸는 단어는 두 번이면 친 그대로(영문),
    /// 그 뒤로 나머지 후보다. 영문으로 남는 단어는 한글 후보를 모두 돈 뒤 친 그대로로 돌아온다.
    /// 한글로 읽을 수 없으면 영문 하나뿐이다.
    /// 영어+조사로 나눈 단어가 통째로도 한글로 읽히면(gownaus -> gown면, 해주면) 통째 한글을 친 그대로보다 앞에 둔다.
    /// 나눈 판정이 틀렸을 때 바라는 것은 대개 통째 한글이고, 친 그대로(gownaus)는 영어가 아니기 때문이다.
    func flipOrder(core: String) -> [TokenVerdict] {
        let list = candidates(core: core)
        let auto = verdict(core: core)
        if auto.language == .korean {
            var head = [auto]
            if auto.keep > 0, let whole = wholeKorean(core) { head.append(whole) }
            return Self.uniqueByText(head + [.english] + list, core: core)
        }
        let korean = list.filter { $0.language == .korean }
        guard !korean.isEmpty else { return [.english] }
        return Self.uniqueByText(korean + [.english], core: core)
    }

    /// 글자만으로 된 단어를 통째로 조합해 낱자모 없이 읽히면 그 한글
    private func wholeKorean(_ typed: String) -> TokenVerdict? {
        let core = Self.undoShiftRollover(typed)
        guard core.allSatisfy({ $0.isASCII && $0.isLetter }), StrictDubeol.isComplete(core),
              let composed = composer.compose(core), composed.clean else { return nil }
        return .korean(composed.text)
    }

    /// 자동 판정에서 앞부분으로 떼어 둘 기호. 경로와 옵션(~/, ./, -, --), 셸 변수($), 대입(=)은 영문으로 둔다.
    static let autoPrefixSymbols: Set<Character> = ["+", "@", "#", "*", "&", "%", "^", "!", "?"]

    enum PrefixKind {
        /// 숫자(사이의 소수점, 쉼표, 범위의 ~와 - 포함): 1dmf -> 1을, 2024sus -> 2024년, 2~3dlf -> 2~3일
        case numeric
        /// autoPrefixSymbols: +enqjftlr -> +두벌식
        case symbols
        /// 글자와 숫자로 되어 숫자로 끝나는 이름: F19rk -> F19가. 뒤가 조사일 때만 바꾼다
        case identifier
        /// 그 밖(경로, 옵션 등). 자동으로 바꾸지 않고 바꾸기 키 후보로만 쓴다
        case other
    }

    /// 마지막 글자 덩이 앞에 숫자나 기호가 오는 꼴이면 앞부분의 길이, 마지막 글자 덩이, 앞부분의 종류.
    static func afterPrefix(_ core: String) -> (Int, String, PrefixKind)? {
        let chars = Array(core)
        var cut = chars.count
        while cut > 0, chars[cut - 1].isASCII, chars[cut - 1].isLetter { cut -= 1 }
        guard cut > 0, cut < chars.count else { return nil }
        let prefix = chars[..<cut]
        let suffix = String(chars[cut...])
        let kind: PrefixKind
        if prefix.first?.isNumber == true, prefix.last?.isNumber == true,
           prefix.allSatisfy({ $0.isNumber || ".,~-".contains($0) }) {
            kind = .numeric
        } else if prefix.allSatisfy({ autoPrefixSymbols.contains($0) }) {
            kind = .symbols
        } else if prefix.last?.isNumber == true, prefix.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) {
            kind = .identifier
        } else {
            kind = .other
        }
        return (cut, suffix, kind)
    }

    /// 조사 키를 세 개까지 이어 붙인 꼴인지(dpaks -> 에만, dptjsms -> 에서는)
    private func isParticles(_ keys: String, parts: Int = 3) -> Bool {
        if lists.particleKeys.contains(keys) { return true }
        guard parts > 1 else { return false }
        let chars = Array(keys)
        guard chars.count >= 2 else { return false }
        for cut in 1..<chars.count where lists.particleKeys.contains(String(chars[..<cut])) {
            if isParticles(String(chars[cut...]), parts: parts - 1) { return true }
        }
        return false
    }

    /// 지금 판정 다음 차례의 판정
    func next(after current: TokenVerdict, core: String) -> TokenVerdict {
        let list = candidates(core: core)
        guard let index = list.firstIndex(of: current) else { return list.first ?? .english }
        return list[(index + 1) % list.count]
    }

    /// 키를 되풀이한 자모 묶음(ㅋㅋ, ㅎㅎ, ㅠㅠ, ㅜㅜ)인지. 두 번 이상이어야 한다.
    private static let jamoRunKeys: [Set<Character>] = [["z", "g", "Z", "G"], ["b", "B"], ["n", "N"]]

    private static func isJamoRun(_ keys: String) -> Bool {
        keys.count >= 2 && jamoRunKeys.contains { set in keys.allSatisfy(set.contains) }
    }

    /// 한글 단어 앞이나 뒤에 ㅋㅋ, ㅠㅠ 같은 자모 묶음을 붙여 친 꼴(좋다ㅋㅋ, ㅋㅋ진짜)이면 두 부분을 따로 조합한 글.
    /// 한 번에 조합하면 받침이 넘어가(안녕ㅠㅠ -> 안녀유ㅠ) 따로 조합한다.
    private func jamoRunBesideKorean(_ core: String) -> String? {
        let chars = Array(core)
        guard chars.count >= 3 else { return nil }
        for cut in 1..<chars.count {
            let head = String(chars[..<cut])
            let tail = String(chars[cut...])
            let runAfter = Self.isJamoRun(tail) && isPlainKorean(head)
            let runBefore = Self.isJamoRun(head) && isPlainKorean(tail)
            guard runAfter || runBefore,
                  let first = composer.compose(head), let second = composer.compose(tail) else { continue }
            return first.text + second.text
        }
        return nil
    }

    private func isPlainKorean(_ keys: String) -> Bool {
        guard StrictDubeol.isComplete(keys) else { return false }
        let verdict = verdict(core: keys)
        return verdict.language == .korean && verdict.keep == 0
    }

    /// 영어 뒤에 조사를 붙여 친 꼴(git은, PR을, z를)을 찾는다. 긴 조사부터 본다.
    /// 전체가 한글로 읽히는 토큰은 앞부분이 세 글자 이상 영어 단어일 때만 나눈다.
    private func split(_ core: String, wholeIsClean: Bool, checkWholeWords: Bool = true) -> TokenVerdict? {
        let chars = Array(core)
        guard chars.count >= 2 else { return nil }
        if checkWholeWords, lists.wholeWords.contains(core.lowercased()) { return nil }
        let shortest = wholeIsClean ? 3 : 1
        guard chars.count > shortest else { return nil }
        for keep in shortest..<chars.count {
            let suffix = String(chars[keep...])
            guard isParticles(suffix) else { continue }
            let prefix = String(chars[..<keep])
            guard isSplitPrefix(prefix, wholeIsClean: wholeIsClean), StrictDubeol.isComplete(suffix),
                  let particle = composer.compose(suffix), particle.clean else { continue }
            return .korean(particle.text, keep: keep)
        }
        return nil
    }

    /// 영어 낱말과 한글 낱말을 띄우지 않고 붙여 친 꼴(HTTP요청, Sime입력기). 바꾸기 키 후보로만 쓴다.
    /// 앞이 영어 목록의 낱말이거나 대문자로 끝나면 그 뒤를, 뒤가 영어 목록의 낱말이거나 두벌식에 없는 대문자로 시작하면 그 앞을 바꾼다.
    /// 그 밖에는 전체가 한글로 읽히지 않을 때만, 한글로 읽히는 가장 긴 소문자 뒷부분을 바꾼다.
    private func gluedWords(_ core: String, wholeIsComplete: Bool) -> TokenVerdict? {
        let chars = Array(core)
        guard chars.count >= 4 else { return nil }
        func hangul(_ keys: String) -> String? {
            guard StrictDubeol.isComplete(keys), let composed = composer.compose(keys), composed.clean else { return nil }
            return composed.text
        }
        func isEnglishWord(_ word: String) -> Bool {
            let lower = word.lowercased()
            return word.count >= 3 && Self.isConventionalCase(word)
                && (lists.english.contains(lower) || lists.userEnglish.contains(lower) || lists.userEnglish.contains(word))
        }
        for keep in stride(from: chars.count - 1, through: 3, by: -1) where isEnglishWord(String(chars[..<keep])) {
            if let text = hangul(String(chars[keep...])) { return .korean(text, keep: keep) }
        }
        if let last = chars.lastIndex(where: { $0.isUppercase }), last + 1 < chars.count,
           chars[(last + 1)...].allSatisfy({ $0.isLowercase }), let text = hangul(String(chars[(last + 1)...])) {
            return .korean(text, keep: last + 1)
        }
        for keep in 1...(chars.count - 3) {
            let word = String(chars[keep...])
            guard chars[keep].isUppercase ? Self.hasForeignUppercase(word) && Self.isConventionalCase(word) : isEnglishWord(word) else { continue }
            if let text = hangul(String(chars[..<keep])) { return .korean(text + word) }
        }
        guard !wholeIsComplete else { return nil }
        for keep in 2..<chars.count where !StrictDubeol.isComplete(String(chars[..<keep]))
            && chars[keep...].allSatisfy({ $0.isLowercase }) {
            if let text = hangul(String(chars[keep...])) { return .korean(text, keep: keep) }
        }
        return nil
    }

    private func isSplitPrefix(_ prefix: String, wholeIsClean: Bool) -> Bool {
        let lower = prefix.lowercased()
        if lists.splitBlock.contains(lower) || lists.userSplitBlock.contains(lower) || lists.userSplitBlock.contains(prefix) {
            return false
        }
        if Self.isConventionalCase(prefix), prefix.count >= 3,
           lists.english.contains(lower) || lists.userEnglish.contains(lower) {
            return true
        }
        guard !wholeIsClean else { return false }
        if Self.hasForeignUppercase(prefix) { return true }
        guard !StrictDubeol.isComplete(prefix), let composed = composer.compose(prefix) else { return false }
        return !Self.isJamoExpression(composed.text)
    }
}
