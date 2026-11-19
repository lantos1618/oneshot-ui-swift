import Foundation
import Testing
import OneShotUI

struct OrgChartLayerTests {
    private func model() -> UIOrgChart {
        UIOrgChart(
            root: .init(
                "root", "Alex Lee", role: "CEO",
                children: [
                    .init(
                        "lead", "Bea Kim", role: "Lead",
                        children: [
                            .init("a", "Chris Moe", role: "Engineer"),
                            .init("b", "Eli Park", role: "Designer"),
                        ]), .init("solo", "Dana Ng", role: "Staff"),
                ]))
    }
    private func layers(_ model: UIOrgChart) -> [UIDrawingLayer] {
        var list = DrawingList<ControlAction>(width: 390, height: 1000)
        model.draw(in: Rect(20, 30, 294, model.contentSize.height), into: &list)
        return list.commands.compactMap {
            if case .layer(let l) = $0 { return l }
            return nil
        }
    }
    @Test func fitScaleAndFiniteFlightsOnlyChangePresentationNotGlyphSizesOrRevisions() throws {
        var model = model()
        model.prepare(width: 294, viewportWidth: 390)
        model.advance(at: 0, visible: true, reducedMotion: true)
        let before = layers(model), first = try #require(before.first)
        let sizes = first.commands.compactMap { command -> Double? in
            if case .styledText(_, let runs, let size, _) = command, runs.first?.text == "Alex Lee"
            {
                return size
            }
            return nil
        }
        let text = try #require(sizes.first)
        #expect(
            first.width == 170 && first.height == 74
                && abs(first.destination.width - 170 * 0.55) < 1e-9 && text == 13)
        model.advance(at: 1, visible: true)
        let actual = model.toggleFit(at: 1), start = layers(model)
        model.advance(at: 1.2, visible: true)
        let moving = layers(model)
        let a = try #require(start.first { $0.id == "orgchart.card.root" }),
            b = try #require(moving.first { $0.id == a.id })
        #expect(
            actual && a.revision == b.revision && a.width == b.width && a.height == b.height
                && a.destination != b.destination)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(try encoder.encode(a.commands) == encoder.encode(b.commands))
    }
    @Test func localCardAndBadgeUseOneGroupOpacityWithSemanticHitsOutsideTexture() throws {
        var model = model()
        model.prepare(width: 294, viewportWidth: 390)
        model.advance(at: 0, visible: true, reducedMotion: true)
        let folded = model.toggle("lead", at: 0)
        model.advance(at: 1, visible: true)
        let expanded = model.toggle("lead", at: 1)
        model.advance(at: 1.08, visible: true)
        let visible = layers(model)
        #expect(folded && expanded && !visible.isEmpty)
        #expect(visible.allSatisfy { $0.width == 170 && $0.height == 74 })
        let child = try #require(visible.first { $0.id == "orgchart.card.a" })
        #expect(child.opacity > 0 && child.opacity <= 1)
        #expect(
            child.commands.contains {
                if case .rounded(_, _, let ink) = $0 { return ink.role == .panel && ink.a == 1 }
                return false
            })
        var raw = DrawingList<ControlAction>(width: 390, height: 1000)
        model.draw(in: Rect(20, 30, 294, model.contentSize.height), into: &raw)
        #expect(
            raw.hits.contains {
                $0.value == "orgchart.node.lead" && $0.accessibilityExpanded == true
            })
    }
}
