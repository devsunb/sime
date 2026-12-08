import XCTest
@testable import Sime

/// 동작 설명 문서(docs/auto-switch.html)에 넣을 장면을 실제 세션으로 돌려 JSON으로 쓴다.
/// SIME_TRACE_OUT 환경 변수가 있을 때만 돈다(scripts/auto-switch-traces.sh).
final class AutoSwitchTraceExport: XCTestCase {
    struct Step: Encodable {
        let key: String
        let action: String
        let doc: String
        let preview: String?
    }

    struct Scene: Encodable {
        let id: String
        let keys: [String]
        let steps: [Step]
    }

    struct Order: Encodable {
        let keys: String
        let order: [String]
    }

    struct Export: Encodable {
        let scenes: [Scene]
        let orders: [Order]
    }

    /// 장면 키. ␣ Space, ⏎ Enter, ⌫ Backspace, ⇄ 바꾸기 키(F19), 나머지는 글자
    static let scenes: [(String, String)] = [
        ("auto", "dkssud␣"), ("english", "hello␣"), ("particle", "Emacsdpaks␣"), ("ambiguous", "rk␣⇄"),
        ("flipTyping", "rhks⇄⇄␣"), ("enter", "dkssud⏎"), ("number", "3ro␣"), ("symbol", "+enqjftlr␣"),
        ("identifier", "F19rk␣"), ("path", "gks/dud␣⇄"), ("punct", "(anjdi?)␣"), ("jamo", "zzz␣⇄"),
        ("glued", "HTTPdycjd␣⇄"), ("split", "Sime⇄⇄dlqfurrl␣"), ("backspace", "dkssuf⌫d␣"), ("overlap", "dl␣qkdtlr␣rm␣⇄"),
    ]

    static let orders = ["rhks", "ask", "gks/dud", "HTTPdycjd", "Simedlqfurrl", "H100rkqt"]

    func run(_ keys: String) -> [Step] {
        let session = AutoSwitchSession(detector: AutoSwitchDetector(lists: .builtin))
        var doc = ""
        var time: TimeInterval = 0
        var steps: [Step] = []
        for key in keys {
            time += 1
            let action: SessionAction
            switch key {
            case "␣": action = session.handle(.space(shift: false, time: time))
            case "⏎": action = session.handle(.enter([]))
            case "⌫": action = session.handle(.backspace)
            case "⇄": action = session.handle(.flip)
            default: action = session.handle(.character(key, shift: key.isUppercase, time: time))
            }
            let text: String
            switch action {
            case .pass:
                switch key {
                case "␣": doc += " "
                case "⏎": doc += "\n"
                case "⌫": if !doc.isEmpty { doc.removeLast() }
                case "⇄": break
                default: doc.append(key)
                }
                text = "pass"
            case .consume:
                text = "consume"
            case let .insert(string):
                doc += string
                text = "insert:" + string
            case let .rewrite(delete, insert, then):
                doc.removeLast(min(delete, doc.count))
                doc += insert
                if then != nil { doc += "\n" }
                text = "rewrite:\(delete):" + insert + (then != nil ? ":enter" : "")
            }
            steps.append(Step(key: String(key), action: text, doc: doc, preview: session.preview()))
        }
        return steps
    }

    func testExport() throws {
        guard let path = ProcessInfo.processInfo.environment["SIME_TRACE_OUT"] else {
            throw XCTSkip("SIME_TRACE_OUT가 없어 건너뜀")
        }
        let detector = AutoSwitchDetector(lists: .builtin)
        let export = Export(
            scenes: Self.scenes.map { Scene(id: $0.0, keys: $0.1.map { String($0) }, steps: run($0.1)) },
            orders: Self.orders.map { keys in
                let token = ParsedToken(keys)
                return Order(keys: keys, order: detector.flipOrder(core: token.core).map { $0.render(token) })
            }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(export).write(to: URL(fileURLWithPath: path))
    }
}
