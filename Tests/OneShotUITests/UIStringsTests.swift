import Foundation
import OneShotUI
import Testing

@Suite struct UIStringsTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    static let sources = root.appendingPathComponent("Sources/OneShotUI")
    static func read(_ name: String) throws -> String {
        try String(contentsOf: sources.appendingPathComponent(name), encoding: .utf8)
    }

    /// Keys in `UIStrings.swift`, with interpolations spelled as the catalog's `%@`, mapped to their source-language text.
    static func catalogKeys() throws -> [String: String] {
        let source = try read("UIStrings.swift")
        let keyed = try Regex(#"String\(\s*localized:\s*"([^"]+)",\s*defaultValue:\s*"([^"]+)""#)
        let plain = try Regex(#"String\(\s*localized:\s*"((?:[^"\\]|\\.)*)",\s*bundle"#)
        var keys: [String: String] = [:]
        for match in source.matches(of: keyed) {
            keys[String(match.output[1].substring!)] = String(match.output[2].substring!)
        }
        for match in source.matches(of: plain) {
            let key = String(match.output[1].substring!).replacing(try Regex(#"\\\(\w+\)"#), with: "%@")
            keys[key] = key
        }
        return keys
    }

    @Test func catalogAndStringTableListTheSameKeys() throws {
        let data = try Data(contentsOf: Self.sources.appendingPathComponent("Resources/Localizable.xcstrings"))
        let table = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try #require(table["strings"] as? [String: Any])
        #expect(table["sourceLanguage"] as? String == "en")
        #expect(Set(strings.keys) == Set(try Self.catalogKeys().keys))
    }

    @Test func componentSourcesUseTheCatalogInsteadOfRepeatingItsText() throws {
        // Authored sample data whose text happens to match a chrome string.
        let data: Set<String> = [
            "UITraceWaterfall.swift|Retry", "UISubscriptionDiagram.swift|Cancelled", "UIWorkflowEngine.swift|Approve",
            "UITransitSimulation.swift|Approved", "UIAgentRunView.swift|Search", "UIAgentTransitMap.swift|Search",
            "UIAgentComposer.swift|Assistant", "UIHover.swift|Message",
        ]
        let fixture = try Regex("Fixtures|Examples|Sample|generated|GeographyData|EmojiCatalog")
        let texts = Set(try Self.catalogKeys().values.filter { !$0.contains("%@") })
        let files = try FileManager.default.contentsOfDirectory(atPath: Self.sources.path).filter {
            $0.hasSuffix(".swift") && $0 != "UIStrings.swift" && !$0.contains(fixture)
        }
        var repeated: [String] = []
        for file in files.sorted() {
            let source = try Self.read(file)
            for text in texts.sorted() where source.contains("\"" + text + "\"") && !data.contains(file + "|" + text) {
                repeated.append(file + ": " + text)
            }
        }
        #expect(repeated.isEmpty, "Route these through UIStrings: \(repeated)")
    }

    @Test func catalogResolvesSourceLanguageText() {
        #expect(UIStrings.Action.retry == "Retry")
        #expect(UIStrings.Action.done == "Done")
        #expect(UIStrings.Status.done == "Done")
        #expect(UIStrings.Status.copyFailed == "Couldn’t copy")
        #expect(UIStrings.Validation.fillOutField == "Please fill out this field.")
        #expect(UIStrings.Validation.chooseOrLater("May 2026") == "Choose May 2026 or later")
        #expect(UIStrings.Accessibility.remove("notes.txt") == "Remove notes.txt")
    }
}
