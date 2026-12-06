import Foundation

// MARK: - Types

enum TokenLanguage {
    case english
    case hangul
}

/// 토큰을 어떻게 확정할지. keep은 본문 앞에서 영어로 남길 글자 수이고, hangul은 그 뒤 키를 바꿀 글이다.
struct TokenVerdict: Equatable {
    let language: TokenLanguage
    let keep: Int
    let hangul: String

    static let english = TokenVerdict(language: .english, keep: 0, hangul: "")

    static func hangul(_ text: String, keep: Int = 0) -> TokenVerdict {
        TokenVerdict(language: .hangul, keep: keep, hangul: text)
    }

    func render(_ token: ParsedToken) -> String {
        guard language == .hangul else { return token.leading + token.core + token.trailing }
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
        return (text, EnglishFirstDetector.isCompleteHangul(text))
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

// MARK: - EnglishFirstLists

struct EnglishFirstLists {
    var english: Set<String>
    var splitBlock: Set<String>
    var wholeWords: Set<String>
    var particleKeys: Set<String>
    var contextWords: Set<String>
    var userEnglish: Set<String> = []
    var userHangul: Set<String> = []

    static func words(_ literal: String) -> Set<String> {
        Set(literal.split(separator: "\n").map(String.init).filter { !$0.isEmpty })
    }

    static let builtin = EnglishFirstLists(
        english: words(EnglishWordList.english),
        splitBlock: words(EnglishWordList.splitBlock),
        wholeWords: words(EnglishWordList.wholeWords),
        particleKeys: words(EnglishWordList.particleKeys),
        contextWords: words(EnglishWordList.contextWords)
    )

    /// 기본 목록에 사용자 설정(defaults)을 더한다.
    static func current() -> EnglishFirstLists {
        let opts = OptHandler.shared
        var lists = builtin
        lists.userEnglish = Set(opts.stringList(OptHandler.Keys.englishWords))
        lists.userHangul = Set(opts.stringList(OptHandler.Keys.hangulWords))
        return lists
    }
}

// MARK: - EnglishFirstDetector

/// 영문으로 친 토큰을 한글로 바꿀지 정한다.
final class EnglishFirstDetector {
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

    var lists: EnglishFirstLists
    private let composer: DubeolComposer

    init(lists: EnglishFirstLists, composer: DubeolComposer = DubeolComposer()) {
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

    /// Shift를 늦게 떼서 Shift 자리(QWERTOP) 다음 키까지 대문자가 된 것을 소문자로 되돌린다(TKfkd -> Tkfkd).
    /// Shift가 자모를 바꾸지 않는 키만 되돌린다.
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
        return String(chars)
    }

    /// 규칙: 낱자모 없이 한글로 읽히고 영어 목록에 없으면 한글, 나머지는 영문.
    /// 자모 표현(ㅋㅋ), 한글 단어에 붙인 자모 묶음(좋다ㅋㅋ), 영어 뒤 조사(git은)는 따로 본다.
    func verdict(core typed: String) -> TokenVerdict {
        guard !typed.isEmpty else { return .english }
        let core = Self.undoShiftRollover(typed)
        if let expression = Self.punctuatedJamoExpressions[core] { return .hangul(expression) }
        guard core.allSatisfy({ $0.isASCII && $0.isLetter }) else { return .english }

        let lower = core.lowercased()
        if lists.userEnglish.contains(core) || lists.userEnglish.contains(lower) { return .english }
        guard let composed = composer.compose(core) else { return .english }
        if lists.userHangul.contains(core) || lists.userHangul.contains(lower) { return .hangul(composed.text) }
        if Self.hasForeignUppercase(core) {
            return split(core, wholeIsClean: false) ?? .english
        }
        if !StrictDubeol.isComplete(core) {
            if Self.isJamoExpression(composed.text) { return .hangul(composed.text) }
            if let mixed = jamoRunBesideKorean(core) { return .hangul(mixed) }
            return split(core, wholeIsClean: false) ?? .english
        }
        if Self.isConventionalCase(core), lists.english.contains(lower) { return .english }
        return split(core, wholeIsClean: true) ?? .hangul(composed.text)
    }

    /// 옆 단어로 정하는 단어(rm, go, dd 등)인지. 사용자 목록에 넣은 단어는 그 목록을 따른다.
    func isContextWord(_ core: String) -> Bool {
        lists.contextWords.contains(core)
            && !lists.userEnglish.contains(core) && !lists.userHangul.contains(core)
    }

    /// 옆 단어로 정하는 단어의 판정
    func contextVerdict(core: String, hangul: Bool) -> TokenVerdict {
        guard hangul, let composed = composer.compose(core) else { return .english }
        return .hangul(composed.text)
    }

    /// Shift+Space로 돌아가며 고를 판정들. 영문, 영어+조사, 자모 묶음을 붙인 한글, 전체 한글 순이다.
    func candidates(core typed: String) -> [TokenVerdict] {
        let core = Self.undoShiftRollover(typed)
        var list: [TokenVerdict] = [.english]
        if let expression = Self.punctuatedJamoExpressions[core] { list.append(.hangul(expression)) }
        if core.allSatisfy({ $0.isASCII && $0.isLetter }) {
            let complete = StrictDubeol.isComplete(core)
            if let split = split(core, wholeIsClean: complete, checkWholeWords: false) { list.append(split) }
            if !complete, let mixed = jamoRunBesideKorean(core) { list.append(.hangul(mixed)) }
            if let composed = composer.compose(core) { list.append(.hangul(composed.text)) }
        }
        list.append(verdict(core: typed))
        var unique: [TokenVerdict] = []
        for item in list where !unique.contains(item) { unique.append(item) }
        return unique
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
        return verdict.language == .hangul && verdict.keep == 0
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
            guard lists.particleKeys.contains(suffix) else { continue }
            let prefix = String(chars[..<keep])
            guard isSplitPrefix(prefix, wholeIsClean: wholeIsClean), StrictDubeol.isComplete(suffix),
                  let particle = composer.compose(suffix), particle.clean else { continue }
            return .hangul(particle.text, keep: keep)
        }
        return nil
    }

    private func isSplitPrefix(_ prefix: String, wholeIsClean: Bool) -> Bool {
        let lower = prefix.lowercased()
        if lists.splitBlock.contains(lower) { return false }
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
