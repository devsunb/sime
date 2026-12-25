import Foundation

enum TokenLanguage {
    case english
    case korean
}

struct TokenVerdict: Equatable {
    let language: TokenLanguage
    let keep: Int
    let hangul: String

    static let english = TokenVerdict(language: .english, keep: 0, hangul: "")

    static func korean(_ text: String, keep: Int = 0) -> TokenVerdict {
        TokenVerdict(language: .korean, keep: keep, hangul: text)
    }

    func render(_ token: ParsedToken) -> String {
        token.leading + text(core: token.core) + token.trailing
    }

    func text(core: String) -> String {
        language == .korean ? String(core.prefix(keep)) + hangul : core
    }
}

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

enum DubeolKeys {
    private static let choseong = ["r", "R", "s", "e", "E", "f", "a", "q", "Q", "t", "T", "d", "w", "W", "c", "z", "x",
                                   "v", "g"]
    private static let jungseong = ["k", "o", "i", "O", "j", "p", "u", "P", "h", "hk", "ho", "hl", "y", "n", "nj", "np",
                                    "nl", "b", "m", "ml", "l"]
    private static let jongseong = ["", "r", "R", "rt", "s", "sw", "sg", "e", "f", "fr", "fa", "fq", "ft", "fx", "fv",
                                    "fg", "a", "q", "qt", "t", "T", "d", "w", "c", "z", "x", "v", "g"]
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

final class DubeolComposer {
    private let keyboard: KeyboardType

    init(keyboard: KeyboardType = KeyboardDubeol(fixedReorder: true)) {
        self.keyboard = keyboard
    }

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

enum StrictDubeol {
    private static let vowelKeys = Set(DubeolLayout.jungsungLayout.keys.filter { $0.count == 1 }.compactMap(\.first))
    private static let compoundVowels = Set(DubeolLayout.jungsungLayout.keys.filter { $0.count == 2 }.map { $0.lowercased() })
    private static let compoundFinals = Set(DubeolLayout.jongsungLayout.keys.filter { $0.count == 2 }.map { $0.lowercased() })
        .subtracting(DubeolLayout.doubleConsonantJongsungKeys)
    private static let nonFinalKeys = Set(DubeolLayout.noJongsungKeys.compactMap(\.first))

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
                    jong.removeLast()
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

typealias TypedKeys = String
typealias ResultText = String
typealias LearnedWords = [TypedKeys: ResultText]

struct WordChoice: Equatable {
    let keys: TypedKeys
    let first: ResultText
    let text: ResultText
    var foundInDocument = false
}

struct WordLearning: Equatable {
    var learned: ResultText?
    var flippedOnce: ResultText?

    func after(first: ResultText, text: ResultText) -> WordLearning {
        if text == first { return WordLearning(learned: learned) }
        if learned == first { return WordLearning(flippedOnce: text) }
        if flippedOnce == text { return WordLearning(learned: text) }
        return WordLearning(learned: learned, flippedOnce: text)
    }
}

struct AutoSwitchLists {
    var english: Set<String>
    var splitBlock: Set<String>
    var wholeWords: Set<String>
    var particleKeys: Set<String>
    var userEnglish: Set<String> = []
    var userKorean: Set<String> = []
    var userSplitBlock: Set<String> = []
    var learned: LearnedWords = [:]

    static func words(_ literal: String) -> Set<String> {
        Set(literal.split(separator: "\n").map(String.init).filter { !$0.isEmpty })
    }

    static let builtin = AutoSwitchLists(
        english: words(EnglishWordList.english),
        splitBlock: words(EnglishWordList.splitBlock),
        wholeWords: words(EnglishWordList.wholeWords),
        particleKeys: words(EnglishWordList.particleKeys)
    )

    static func current(_ files: UserWordFiles = .shared) -> AutoSwitchLists {
        var lists = builtin
        lists.userEnglish = files.english
        lists.userKorean = files.korean
        lists.userSplitBlock = files.koreanPrefixes
        lists.learned = files.learned
        return lists
    }
}

final class UserWordFiles {
    static let shared = UserWordFiles(
        directory: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/sime"))

    let directory: URL
    private(set) var english: Set<String> = []
    private(set) var korean: Set<String> = []
    private(set) var koreanPrefixes: Set<String> = []
    private(set) var learned: LearnedWords = [:]
    private var flippedOnce: [TypedKeys: ResultText] = [:]
    private var lastChoices: [TypedKeys: (choice: WordChoice, before: WordLearning)] = [:]
    private var stamps: [String: Date] = [:]
    private var lastCheck = Date.distantPast
    var checkInterval: TimeInterval = 1

    init(directory: URL) {
        self.directory = directory
        refresh(force: true)
    }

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
        let reread = readLearned()
        if reread != learned { lastChoices = [:] }
        learned = reread
        Log.shared.info("[Words] english=\(english.count) korean=\(korean.count) prefixes=\(koreanPrefixes.count) learned=\(learned.count) from \(directory.path)")
        return true
    }

    static let learnedHeader = "# 같은 결과로 연달아 두 번 고친 단어. 그 결과로 바꾼다. 줄을 지우면 잊는다.\n# 형식: 키열 결과\n"
    static let countedHeader = "# 고친 단어의 결과별 횟수. 가장 많은 결과로 바꾼다. 줄을 지우면 잊는다.\n# 형식: 키열 결과 횟수 [결과 횟수 ...]\n"

    private var learnedURL: URL { directory.appendingPathComponent("learned.txt").resolvingSymlinksInPath() }

    enum LearnedChange { case learned, forgotten }

    @discardableResult
    func record(_ choice: WordChoice) -> LearnedChange? {
        let keys = choice.keys
        guard !keys.isEmpty, keys.allSatisfy(\.isASCII), !(keys + choice.text).contains(where: \.isWhitespace) else { return nil }
        let current = WordLearning(learned: learned[keys], flippedOnce: flippedOnce[keys])
        var before = current
        var first = choice.first
        if choice.foundInDocument, let last = lastChoices[keys], last.choice.text == choice.first {
            before = last.before
            first = last.choice.first
        }
        let after = before.after(first: first, text: choice.text)
        if after.learned != current.learned {
            guard writeLearned(keys, after.learned) else { return nil }
        }
        flippedOnce[keys] = after.flippedOnce
        let canBeUndone = before != WordLearning() || after != WordLearning()
        lastChoices[keys] = canBeUndone ? (WordChoice(keys: keys, first: first, text: choice.text), before) : nil
        guard after.learned != current.learned else { return nil }
        return after.learned == nil ? .forgotten : .learned
    }

    private func writeLearned(_ keys: String, _ text: String?) -> Bool {
        let url = learnedURL
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let exists = FileManager.default.fileExists(atPath: url.path)
            let content = Self.withoutCounts(exists ? try String(contentsOf: url, encoding: .utf8) : Self.learnedHeader)
            var lines = content.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
            if lines.last == "" { lines.removeLast() }
            let own = lines.indices.filter { Self.learnedFields(lines[$0]).first == keys }
            let at = own.first ?? lines.endIndex
            for index in own.reversed() { lines.remove(at: index) }
            if let text { lines.insert("\(keys) \(text)", at: at) }
            let written = lines.map { $0 + "\n" }.joined()
            try written.write(to: url, atomically: true, encoding: .utf8)
            learned = Self.parseLearned(written).words
            stamps["learned.txt"] = try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
        } catch {
            Log.shared.error("[Words] \(url.path) 쓰기 실패: \(error.localizedDescription)")
            return false
        }
        return true
    }

    private static func withoutCounts(_ content: String) -> String {
        guard content.hasPrefix(countedHeader) else { return content }
        let lines = content.dropFirst(countedHeader.count).split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        return learnedHeader + lines.map { line in
            let fields = learnedFields(String(line))
            guard fields.count > 2, let text = mostCounted(fields) else { return String(line) }
            return "\(fields[0]) \(text)"
        }.joined(separator: "\n")
    }

    private static func learnedFields(_ line: String) -> [String] {
        Array(line.split(whereSeparator: \.isWhitespace).map(String.init).prefix { $0 != "#" })
    }

    private static func counts(_ fields: [String]) -> [String: Int]? {
        guard fields.count > 2, fields.count % 2 == 1 else { return nil }
        var counts: [String: Int] = [:]
        for at in stride(from: 1, to: fields.count, by: 2) {
            guard let count = Int(fields[at + 1]), (1...1_000_000_000).contains(count) else { return nil }
            counts[fields[at], default: 0] += count
        }
        return counts
    }

    private static func mostCounted(_ fields: [String]) -> String? {
        guard let counts = counts(fields), let most = counts.values.max() else { return nil }
        let best = counts.filter { $0.value == most }
        return best.count == 1 ? best.first?.key : nil
    }

    static func parseLearned(_ content: String) -> (words: LearnedWords, badLines: [Int]) {
        let composer = DubeolComposer()
        var words: LearnedWords = [:]
        var badLines: [Int] = []
        for (index, line) in content.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
            let fields = learnedFields(String(line))
            guard let keys = fields.first else { continue }
            switch fields.count {
            case 1:
                if let whole = composer.compose(AutoSwitchDetector.undoShiftRollover(keys)) { words[keys] = whole.text } else { badLines.append(index + 1) }
            case 2:
                words[keys] = fields[1]
            default:
                if counts(fields) == nil { badLines.append(index + 1) } else if let text = mostCounted(fields) { words[keys] = text }
            }
        }
        return (words, badLines)
    }

    private func readLearned() -> LearnedWords {
        let url = learnedURL
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        do {
            let (words, badLines) = Self.parseLearned(try String(contentsOf: url, encoding: .utf8))
            if !badLines.isEmpty { Log.shared.error("[Words] \(url.path) 형식이 틀려 건너뛴 줄: \(badLines)") }
            return words
        } catch {
            Log.shared.error("[Words] \(url.path) 읽기 실패: \(error.localizedDescription)")
            return [:]
        }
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

    static func stripComment(_ line: Substring) -> String {
        var body = line
        if let mark = line.range(of: #"(^|\s)#"#, options: .regularExpression) { body = line[..<mark.lowerBound] }
        return body.trimmingCharacters(in: .whitespaces)
    }
}

final class AutoSwitchDetector {
    static let shiftedKoreanKeys: Set<Character> = ["Q", "W", "E", "R", "T", "O", "P"]

    static let repeatableJamo: Set<Character> = [
        "ㅋ", "ㅎ", "ㅇ", "ㅂ", "ㄷ", "ㄱ", "ㄴ", "ㅌ", "ㅊ", "ㅠ", "ㅜ", "ㅡ", "ㅃ", "ㅉ", "ㄸ", "ㄲ", "ㅆ",
    ]
    static let laughJamo: Set<Character> = ["ㅋ", "ㅎ"]
    static let cryJamo: Set<Character> = ["ㅠ", "ㅜ"]
    static let fixedJamoExpressions: Set<String> = [
        "ㄹㅇ", "ㅎㅇ", "ㅇㅋ", "ㄱㅅ", "ㅈㅅ", "ㅇㅈ", "ㅂㅇ", "ㅊㅋ", "ㄱㅊ", "ㅁㅊ", "ㅅㄱ",
        "ㅜㅡㅜ", "ㅠㅡㅠ", "ㅠㅅㅠ", "ㅇㅅㅇ", "ㅡㅅㅡ",
    ]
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

    static func isConventionalCase(_ word: String) -> Bool {
        if word == word.lowercased() || word == word.uppercased() { return true }
        guard let first = word.first, first.isUppercase else { return false }
        return word.dropFirst().allSatisfy { $0.isLowercase }
    }

    static func hasUppercaseOutsideShiftedKoreanKeys(_ word: String) -> Bool {
        word.contains { $0.isUppercase && !shiftedKoreanKeys.contains($0) }
    }

    static func isAcronym(_ keys: String) -> Bool {
        keys.count >= 3 && keys == keys.uppercased()
    }

    static func isShortAcronym(_ keys: String) -> Bool {
        (2...5).contains(keys.count) && keys.allSatisfy { $0.isASCII && $0.isUppercase }
    }

    static func undoShiftRollover(_ keys: String) -> String {
        if isAcronym(keys) { return keys }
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

    func verdict(core typed: String) -> TokenVerdict {
        learnedVerdict(typed) ?? builtinVerdict(core: typed)
    }

    func verdict(core typed: String, followsHangul: Bool) -> TokenVerdict {
        let usual = verdict(core: typed)
        guard followsHangul, usual.language == .english, lists.learned[typed] == nil, typed.first == "/" else { return usual }
        var text = ""
        var hasHangul = false
        for part in typed.dropFirst().split(separator: "/", omittingEmptySubsequences: false).map(String.init) {
            if Self.isShortAcronym(part) {
                text += "/" + part
                continue
            }
            let inner = verdict(core: part)
            guard inner.language == .korean else { return usual }
            hasHangul = true
            text += "/" + inner.text(core: part)
        }
        guard hasHangul else { return usual }
        return candidates(core: typed).first { $0.text(core: typed) == text } ?? .korean(text)
    }

    func isFixedByUser(_ typed: String) -> Bool {
        let core = Self.undoShiftRollover(typed)
        let letters = Self.afterPrefix(core)?.1 ?? core
        return [letters, letters.lowercased()].contains {
            lists.userEnglish.contains($0) || lists.userKorean.contains($0) || lists.userSplitBlock.contains($0)
        }
    }

    private func learnedVerdict(_ typed: String) -> TokenVerdict? {
        guard let text = lists.learned[typed], !isFixedByUser(typed) else { return nil }
        let builtin = builtinVerdict(core: typed)
        return ([builtin] + ownCandidates(core: typed)).first { $0.text(core: typed) == text } ?? builtin
    }

    private func builtinVerdict(core typed: String) -> TokenVerdict {
        guard !typed.isEmpty else { return .english }
        let core = Self.undoShiftRollover(typed)
        if let (cut, rest) = Self.afterShortcutModifiers(typed) {
            guard !Self.shortcutModifiers.contains(rest.lowercased()) else { return .english }
            let inner = verdict(core: rest)
            return inner.language == .korean ? .korean(inner.hangul, keep: cut + inner.keep) : .english
        }
        if let (cut, suffix, kind) = Self.afterPrefix(core), kind != .other {
            if kind == .identifier {
                guard isParticles(suffix), let particle = composer.compose(suffix), particle.clean else { return .english }
                return .korean(particle.text, keep: cut)
            }
            let inner = verdict(core: suffix)
            guard inner.language == .korean else { return .english }
            return .korean(inner.hangul, keep: cut + inner.keep)
        }
        guard core.allSatisfy({ $0.isASCII && $0.isLetter }) else {
            return hangulBetweenSlashes(typed).map { .korean($0) } ?? .english
        }

        let lower = core.lowercased()
        if lists.userEnglish.contains(core) || lists.userEnglish.contains(lower) { return .english }
        guard let composed = composer.compose(core) else { return .english }
        if lists.userKorean.contains(core) || lists.userKorean.contains(lower) { return .korean(composed.text) }
        if lists.userSplitBlock.contains(core) || lists.userSplitBlock.contains(lower), composed.clean {
            return .korean(composed.text)
        }
        if Self.isAcronym(core) { return .english }
        if Self.hasUppercaseOutsideShiftedKoreanKeys(core) {
            return split(core, wholeIsClean: false) ?? .english
        }
        if !StrictDubeol.isComplete(core) {
            if let mixed = jamoRunBesideKorean(core) { return .korean(mixed) }
            return split(core, wholeIsClean: false) ?? .english
        }
        if Self.isConventionalCase(core), lists.english.contains(lower) { return .english }
        return split(core, wholeIsClean: true) ?? .korean(composed.text)
    }

    private func hangulBetweenSlashes(_ typed: String) -> String? {
        let parts = typed.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count > 1 else { return nil }
        var texts: [String] = []
        var hasHangul = false
        for part in parts {
            if Self.isShortAcronym(part) {
                texts.append(part)
                continue
            }
            let inner = verdict(core: part)
            guard inner.language == .korean, inner.keep == 0 || Self.isShortAcronym(String(part.prefix(inner.keep))) else { return nil }
            hasHangul = true
            texts.append(inner.text(core: part))
        }
        return hasHangul ? texts.joined(separator: "/") : nil
    }

    func candidates(core typed: String) -> [TokenVerdict] {
        Self.uniqueByText(ownCandidates(core: typed) + [verdict(core: typed)], core: typed)
    }

    private func ownCandidates(core typed: String) -> [TokenVerdict] {
        let core = Self.undoShiftRollover(typed)
        var list: [TokenVerdict] = [.english]
        var afterName: [TokenVerdict] = []
        var segmentsFirst = true
        if let (cut, suffix, kind) = Self.afterPrefix(core) {
            segmentsFirst = kind == .other && Self.afterShortcutModifiers(typed) == nil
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
            if let glued = gluedWords(core, wholeIsComplete: complete)
                ?? (typed == core ? nil : gluedWords(typed, wholeIsComplete: complete)) { list.append(glued) }
            if let composed = composer.compose(core) { list.append(.korean(composed.text)) }
        }
        return list
    }

    private static func uniqueByText(_ list: [TokenVerdict], core: String) -> [TokenVerdict] {
        let token = ParsedToken(core)
        var seen: Set<String> = []
        var unique: [TokenVerdict] = []
        for item in list where seen.insert(item.render(token)).inserted { unique.append(item) }
        return unique
    }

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

    private func wholeKorean(_ typed: String) -> TokenVerdict? {
        let core = Self.undoShiftRollover(typed)
        guard core.allSatisfy({ $0.isASCII && $0.isLetter }), StrictDubeol.isComplete(core),
              let composed = composer.compose(core), composed.clean else { return nil }
        return .korean(composed.text)
    }

    static let autoPrefixSymbols: Set<Character> = ["+", "@", "#", "*", "&", "%", "^", "!", "?"]

    static let shortcutModifiers: Set<String> = [
        "opt", "option", "alt", "cmd", "command", "ctrl", "control", "shift", "fn", "meta", "super", "hyper", "win",
    ]

    static func afterShortcutModifiers(_ core: String) -> (Int, String)? {
        guard let plus = core.lastIndex(of: "+") else { return nil }
        let rest = String(core[core.index(after: plus)...])
        let modifiers = core[..<plus].split(separator: "+", omittingEmptySubsequences: false)
        guard !rest.isEmpty, modifiers.allSatisfy({ shortcutModifiers.contains($0.lowercased()) }) else { return nil }
        return (core.count - rest.count, rest)
    }

    enum PrefixKind {
        case numeric
        case symbols
        case identifier
        case other
    }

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

    func next(after current: TokenVerdict, core: String) -> TokenVerdict {
        let list = candidates(core: core)
        guard let index = list.firstIndex(of: current) else { return list.first ?? .english }
        return list[(index + 1) % list.count]
    }

    private static let jamoRunKeys: [Set<Character>] = [["z", "g", "Z", "G"], ["b", "B"], ["n", "N"]]

    private static func isJamoRun(_ keys: String) -> Bool {
        keys.count >= 2 && jamoRunKeys.contains { set in keys.allSatisfy(set.contains) }
    }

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
            guard chars[keep].isUppercase ? Self.hasUppercaseOutsideShiftedKoreanKeys(word) && Self.isConventionalCase(word) : isEnglishWord(word) else { continue }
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
        if Self.hasUppercaseOutsideShiftedKoreanKeys(prefix) { return true }
        guard !StrictDubeol.isComplete(prefix), let composed = composer.compose(prefix) else { return false }
        return !Self.isJamoExpression(composed.text)
    }
}
