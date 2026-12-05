import Foundation
import OneShotUI
import Testing

@Suite struct UIKeyTests {
    @Test func keysCompareAgainstTheNamesHostsSend() {
        #expect(
            UIKey.allCases.map(\.rawValue) == [
                "Enter", "Escape", "Tab", "Backspace", "Delete", "Home", "End", "PageUp", "PageDown", "ArrowUp",
                "ArrowDown", "ArrowLeft", "ArrowRight", " ", "Space",
            ])
        func role(_ key: String) -> String {
            switch key {
            case .enter, .space: "activate"
            case .home: "first"
            default: "other"
            }
        }
        #expect(["Enter", " ", "Home", "Space", "a"].map(role) == ["activate", "activate", "first", "other", "other"])
        #expect("Escape" == .escape && "Esc" != .escape)
    }

    @Test func componentSourcesNameKeysThroughUIKey() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/OneShotUI")
        let names = UIKey.allCases.map(\.rawValue).filter { $0 != " " }.joined(separator: "|")
        let typed = try Regex(#"(\bcase\s+(?:[^:]*,\s*)?|\bkey\s*[!=]=\s*)"(\#(names))""#)
        var inline: [String] = []
        for file in try FileManager.default.contentsOfDirectory(atPath: sources.path) where file.hasSuffix(".swift") {
            let text = try String(contentsOf: sources.appendingPathComponent(file), encoding: .utf8)
            inline += text.matches(of: typed).map { file + ": " + String(text[$0.range]) }
        }
        #expect(inline.isEmpty, "Name these keys through UIKey: \(inline)")
    }
}
