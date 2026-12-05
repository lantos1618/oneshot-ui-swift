import Foundation
import Testing

struct PublicStateSurfaceTests {
    static let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent(
        "../../Sources/OneShotUI"
    ).standardized
    static let bookkeeping = try! NSRegularExpression(
        pattern:
            "^(lastTime|visible|reducedMotion|coarse|disposed|generation|revision|\\w+(?<!announcement|haptic|snap|send)Revision|\\w+BuildCount|\\w*[pP]reparationCount)$"
    )
    static let hostFacing: Set = [
        "UIAddressAutocomplete.swift: generation", "UIMentionsInput.swift: generation",
        "UIProfileDraft.swift: generation",
    ]
    static let hexEditorInternals: Set = [
        "query", "goToText", "goToBad", "copyNote", "badQuery", "matchIndex", "preparedRows", "rowVersions",
        "generation",
    ]

    static func publicSettableNames(in source: String) -> [String] {
        var names: [String] = []
        let declaration = try! NSRegularExpression(pattern: "public (?:internal|private)\\(set\\) var ([^;\\n]*)")
        for match in declaration.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
            var depth = 0
            var item = ""
            var items: [String] = []
            for c in source[Range(match.range(at: 1), in: source)!] {
                if "([<{".contains(c) { depth += 1 } else if ")]>}".contains(c) { depth -= 1 }
                if depth < 0 { break }
                if c == "," && depth == 0 {
                    items.append(item)
                    item = ""
                } else {
                    item.append(c)
                }
            }
            items.append(item)
            names += items.compactMap {
                $0.trimmingCharacters(in: .whitespaces).split(whereSeparator: { ":= ".contains($0) }).first.map(
                    String.init)
            }
        }
        return names
    }

    @Test func componentBookkeepingIsNotPublicAPI() throws {
        let files = try FileManager.default.contentsOfDirectory(at: Self.sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        #expect(files.count > 100)
        var leaks: [String] = []
        for file in files {
            let names = Self.publicSettableNames(in: try String(contentsOf: file, encoding: .utf8))
            for name in names
            where Self.bookkeeping.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) != nil
                && !Self.hostFacing.contains(file.lastPathComponent + ": " + name)
            { leaks.append(file.lastPathComponent + ": " + name) }
            if file.lastPathComponent == "UIBinaryHexEditor.swift" {
                leaks += names.filter(Self.hexEditorInternals.contains).map { "UIBinaryHexEditor.swift: " + $0 }
            }
        }
        #expect(leaks.isEmpty, "\(leaks.sorted())")
    }

    @Test func declarationParserSplitsSharedTypesAndDefaults() {
        let names = Self.publicSettableNames(
            in:
                "public private(set) var value,shown:Double\n    public internal(set) var map:[Int:UInt8]=[:],layout:Layout?,query=\"\";var x=0"
        )
        #expect(names == ["value", "shown", "map", "layout", "query"])
    }
}
