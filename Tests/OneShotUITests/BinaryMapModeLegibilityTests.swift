import Testing
@testable import OneShotUI

struct BinaryMapModeLegibilityTests {
    @Test func allModeNamesFitTheNarrowAndWideCatalogMapColumns() throws {
        for width in [240.0, 294, 300] {
            var map = UIByteMap(buffer: UIBinaryBuffer([0, 1, 2, 3]), order: 1)
            let height = map.measuredHeight(width: width)
            map.prepare(
                id: "map", in: Rect(0, 0, width, height), viewport: Rect(0, 0, width, height), at: 0
            )
            var list = DrawingList<ControlAction>(width: width, height: height)
            map.draw(id: "map", into: &list)
            for mode in UIByteMap.Mode.allCases {
                let text = try #require(
                    list.commands.compactMap { command -> (Rect, Double)? in
                        if case .centerText(let rect, let label, let size, _, _) = command,
                            label == mode.label
                        {
                            return (rect, size)
                        }
                        return nil
                    }.first)
                #expect(text.0.width >= UIFeedbackText.width(mode.label, size: text.1))
                let hit = try #require(list.hits.first { $0.value == "map.mode." + mode.rawValue })
                #expect(
                    hit.accessibilityLabel == mode.label && hit.rect.width == min(width, 296) / 4)
            }
        }
    }
}
