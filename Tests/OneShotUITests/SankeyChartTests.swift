import Foundation
import Testing
import OneShotUI

struct SankeyChartTests {
    private func fixture(_ links: [UISankeyChart.Link]? = nil) throws -> UISankeyChart {
        try UISankeyChart(
            sources: [.init("organic", "Organic"), .init("paid", "Paid")],
            targets: [
                .init("signup", "Signed up"), .init("bounced", "Bounced"),
                .init("browsing", "Browsing"),
            ],
            links: links ?? [
                .init("a", source: "organic", target: "signup", value: 30),
                .init("b", source: "organic", target: "bounced", value: 18),
                .init("c", source: "organic", target: "browsing", value: 12),
                .init("d", source: "paid", target: "signup", value: 15),
                .init("e", source: "paid", target: "bounced", value: 17),
                .init("f", source: "paid", target: "browsing", value: 8),
            ]
        )
    }

    @Test func sourceFixtureConservesFlowAndUnsortedLinksKeepTheirIdentity() throws {
        let model = try fixture(), rect = Rect(12, 20, 300, 300), layout = model.layout(in: rect)
        #expect(model.total == 100)
        #expect(model.summary(.source(0)) == "Organic, source, 60%")
        #expect(model.summary(.target(0)) == "Signed up, destination, 45%")
        #expect(model.summary(.link(0)) == "Organic → Signed up · 30%")
        #expect(abs(layout.sources[0].rect.height - 163.2) < 0.000001)
        for (index, node) in layout.sources.enumerated() {
            let outgoing = layout.ribbons.filter {
                model.links[$0.index].source == model.sources[index].id
            }
            #expect(abs(outgoing.reduce(0) { $0 + $1.thickness } - node.rect.height) < 0.000001)
        }
        for (index, node) in layout.targets.enumerated() {
            let incoming = layout.ribbons.filter {
                model.links[$0.index].target == model.targets[index].id
            }
            #expect(abs(incoming.reduce(0) { $0 + $1.thickness } - node.rect.height) < 0.000001)
        }
        let reordered = try fixture(Array(model.links.reversed())),
            other = reordered.layout(in: rect)
        for ribbon in layout.ribbons {
            let id = model.links[ribbon.index].id
            let counterpart = try #require(
                other.ribbons.first { reordered.links[$0.index].id == id })
            #expect(ribbon.start == counterpart.start && ribbon.end == counterpart.end)
        }
    }

    @Test func pointerInspectionUsesCurvedRibbonInteriorAndClearsInEmptySpace() throws {
        let model = try fixture(), layout = model.layout(in: Rect(0, 0, 300, 300))
        let ribbon = try #require(layout.ribbons.first), point = ribbon.top(at: 0.08)
        #expect(
            layout.selection(x: point.x, y: point.y + ribbon.thickness / 2) == .link(ribbon.index))
        #expect(layout.selection(x: 20, y: layout.sources[0].rect.y + 10) == .source(0))
        #expect(layout.selection(x: 280, y: layout.targets[1].rect.y + 10) == .target(1))
        #expect(layout.selection(x: 150, y: 0) == nil)
        #expect(layout.selection(x: .nan, y: 20) == nil)
        #expect(!ribbon.contains(x: point.x, y: -10))
        #expect(model.opacity(of: 0, selection: .source(0)) == 0.62)
        #expect(model.opacity(of: 3, selection: .source(0)) == 0.1)
    }

    @Test func zeroFlowsAndExtremeFiniteValuesKeepGeometryFinite() throws {
        for values in [
            [0.0, 0], [Double.leastNonzeroMagnitude, Double.leastNonzeroMagnitude],
            [Double.greatestFiniteMagnitude / 4, Double.greatestFiniteMagnitude / 4],
        ] {
            let model = try fixture([
                .init("a", source: "organic", target: "signup", value: values[0]),
                .init("b", source: "paid", target: "bounced", value: values[1]),
            ])
            for rect in [Rect(0, 0, 294, 300), Rect(0, 0, 8, 2)] {
                let layout = model.layout(in: rect)
                #expect(
                    layout.ribbons.flatMap(\.vertices).allSatisfy {
                        $0.x.isFinite && $0.y.isFinite && rect.contains($0.x, $0.y)
                    })
            }
        }
        #expect(throws: UISankeyChart.InvalidData.self) {
            try fixture([.init("bad", source: "organic", target: "missing", value: 1)])
        }
        #expect(throws: UISankeyChart.InvalidData.self) {
            try fixture([.init("bad", source: "organic", target: "signup", value: .nan)])
        }
        #expect(throws: UISankeyChart.InvalidData.self) {
            try fixture([.init("bad", source: "organic", target: "signup", value: -1)])
        }
    }

    @Test func ribbonsUseOneMetalStripEachAndDrawingRoundTrips() throws {
        let model = try fixture(), bounds = Rect(0, 0, 300, 300)
        var list = DrawingList<ControlAction>(width: 300, height: 300)
        model.draw(id: "sankey", in: bounds, selection: .link(0), reveal: 0.5, into: &list)
        let strips = list.commands.filter {
            if case .triangleStrip = $0 { return true }
            return false
        }
        #expect(strips.count == 6 && list.commands.count < 40)
        #expect(list.hits.count == 1 && list.hits[0].accessibilityRole == .group)
        #expect(list.hits[0].accessibilityLabel == "Organic → Signed up · 30%")
        let decoded = try JSONDecoder().decode(
            DrawingList<ControlAction>.self, from: JSONEncoder().encode(list))
        #expect(decoded.commands.count == list.commands.count)
    }
}
