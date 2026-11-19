import Foundation
import Testing
import OneShotUI

struct ComparisonChartTests {
    @Test func waterfallTotalsResetAndChangesCrossZero() {
        let spans = UIWaterfallChart.spans([
            .init("Start", 40, total: true), .init("New", 25), .init("Loss", -70),
            .init("Reset", 12, total: true), .init("New", 3),
        ])
        #expect(spans.map(\.from) == [0, 40, 65, 0, 12])
        #expect(spans.map(\.to) == [40, 65, -5, 12, 15])
        #expect(spans[2].delta == -70)
    }
    @Test func funnelKeepsFirstAndPreviousStepRatiosDistinct() {
        let metrics = UIFunnelChart.metrics([
            .init("Visits", 10000), .init("Signups", 4100), .init("Paid", 820),
        ])
        #expect(metrics[1].share == 0.41 && metrics[1].conversion == 0.41)
        #expect(metrics[2].share == 0.082 && metrics[2].conversion == 0.2)
        let empty = UIFunnelChart.metrics([.init("First", 0), .init("Second", 0)])
        #expect(empty[1].share == 0 && empty[1].conversion == nil)
    }
    @Test func undefinedConversionDoesNotPretendToBeMeasuredZero() {
        var list = DrawingList<ControlAction>(width: 300, height: 242)
        UIFunnelChart.draw(
            [.init("First", 0), .init("Second", 5)], id: "f", in: Rect(0, 0, 300, 242), into: &list)
        let text = list.commands.compactMap {
            if case .centerText(_, let value, _, _, _) = $0 { return value }
            return nil
        }
        #expect(text.contains("↓ —") && !text.contains("↓ 0%"))
    }
    @Test func bulletClampsGeometryAndOnlyUsesSuccessForTargetsMet() {
        #expect(UIBulletChart.fraction(-10, maximum: 100) == 0)
        #expect(UIBulletChart.fraction(120, maximum: 100) == 1)
        #expect(UIBulletChart.fraction(20, maximum: 0) == 0)
        var list = DrawingList<ControlAction>(width: 300, height: 242)
        UIBulletChart.draw(
            [.init("Miss", 72, target: 85), .init("Meet", 58, target: 50)], id: "bullet",
            in: Rect(0, 0, 300, 242), into: &list)
        let colors = list.commands.compactMap {
            if case .rounded(let r, _, let c) = $0, r.height == 6 { return c }
            return nil
        }
        #expect(colors == [.muted, .success])
    }
    @Test func radarUsesAngularSectorsAndFilledAndDashedSeries() throws {
        let bounds = Rect(0, 0, 300, 242), center = UIRadarChart.geometry(in: bounds).center
        for i in 0..<6 {
            let point = UIRadarChart.vertex(i, count: 6, fraction: 0.8, in: bounds)
            #expect(UIRadarChart.index(x: point.x, y: point.y, count: 6, in: bounds) == i)
        }
        #expect(UIRadarChart.index(x: 10000, y: 10000, count: 6, in: bounds) == nil)
        var list = DrawingList<ControlAction>(width: 300, height: 242)
        UIRadarChart.draw(
            axes: ["A", "B", "C", "D", "E", "F"],
            series: [
                .init("Filled", [0, 0, 0, 0, 0, 0]),
                .init("Dashed", [10, 20, 30, 40, 50, 60], dashed: true, fill: false),
            ], id: "radar", in: bounds, selected: 1, into: &list)
        #expect(
            list.commands.filter {
                if case .triangle = $0 { return true }
                return false
            }.count == 6)
        #expect(list.hits.first?.accessibilityLabel == "B: Filled 0, Dashed 20")
        let zero = UIRadarChart.vertex(0, count: 6, fraction: 0, in: bounds)
        #expect(zero == center)
        let encoded = try JSONEncoder().encode(list)
        #expect(
            try JSONDecoder().decode(DrawingList<ControlAction>.self, from: encoded).commands.count
                == list.commands.count)
    }
    @Test func emptyDataAndPartialRevealKeepValidGroupsAndBalancedClips() {
        for rect in [Rect(0, 0, 294, 242), Rect(0, 0, 384, 242)] {
            var list = DrawingList<ControlAction>(width: rect.width, height: rect.height)
            UIWaterfallChart.draw([], id: "w", in: rect, reveal: 0.4, into: &list)
            UIFunnelChart.draw([], id: "f", in: rect, reveal: 0.4, into: &list)
            UIBulletChart.draw([], id: "b", in: rect, reveal: 0.4, into: &list)
            UIRadarChart.draw(axes: [], series: [], id: "r", in: rect, reveal: 0.4, into: &list)
            #expect(
                list.hits.count == 4
                    && list.hits.allSatisfy {
                        $0.accessibilityRole == .group && rect.contains($0.rect)
                    })
            #expect(
                list.commands.filter {
                    if case .clip = $0 { return true }
                    return false
                }.count
                    == list.commands.filter {
                        if case .unclip = $0 { return true }
                        return false
                    }.count)
        }
    }
}
