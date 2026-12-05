import Foundation
import OneShotUI
import Testing

struct ErrorBarChartTests {
    let groups: [UIStatisticalGroup] = [
        .init("Control", values: [30, 40, 50]), .init("Variant A", values: [40, 50, 60], color: .success),
        .init("Variant B", values: [20, 40, 60], color: .syntaxNumber),
        .init("Variant C", values: [50, 60, 70], color: .warning),
    ]
    @Test func modesReportMeanSampleSDStandardErrorAndNormalConfidenceInterval() throws {
        let sd = UIErrorBarChart.snapshot(groups, mode: .sd)
        let se = UIErrorBarChart.snapshot(groups, mode: .se)
        let ci = UIErrorBarChart.snapshot(groups, mode: .confidence95)
        #expect(sd.groups[0].n == 3 && sd.groups[0].mean == 40 && sd.groups[0].error == 10)
        #expect(sd.groups[0].low == 30 && sd.groups[0].high == 50)
        let error = try #require(se.groups[0].error)
        let confidence = try #require(ci.groups[0].error)
        #expect(abs(error - 10 / sqrt(3.0)) < 0.000000001)
        #expect(abs(confidence - 1.96 * 10 / sqrt(3.0)) < 0.000000001)
        #expect(sd.lower == 20 && sd.upper == 80)
        #expect(UIErrorBarChart.summary(ci, selectedIndex: 0).contains("95% CI, n=3"))
        let extended = UIErrorBarChart.snapshot([.init("High", values: [100, 200])])
        #expect(extended.upper > 200 && extended.lower <= 20)
    }
    @Test func collapseAndMorphKeepExactTargetReadoutsAndContinuousGeometry() throws {
        let from = UIErrorBarChart.snapshot(groups, mode: .sd)
        let to = UIErrorBarChart.snapshot(groups, mode: .se)
        let rect = Rect(0, 0, 294, 190)
        let collapsed = UIErrorBarChart.layout(to.collapsed, in: rect)
        #expect(collapsed.marks.allSatisfy { $0.body.height == 0 && $0.lowY == $0.highY })
        let middle = UIErrorBarChart.interpolate(from: from, to: to, progress: 0.5)
        let a = UIErrorBarChart.layout(from, in: rect)
        let b = UIErrorBarChart.layout(to, in: rect)
        let m = UIErrorBarChart.layout(middle, in: rect)
        let low = try #require(m.marks[0].lowY)
        let loA = try #require(a.marks[0].lowY)
        let loB = try #require(b.marks[0].lowY)
        #expect(abs(low - (loA + loB) / 2) < 0.000000001)
        #expect(middle.mode == .se && middle.groups[0].error == to.groups[0].error)
        #expect(UIErrorBarChart.summary(middle, selectedIndex: 0) == UIErrorBarChart.summary(to, selectedIndex: 0))
        #expect(UIErrorBarChart.interpolate(from: from, to: to, progress: 1).groups[0].error == to.groups[0].error)
    }
    @Test func drawingUsesFloorTwentyCappedIntervalsAndOneAccessibleGroupAtBothWidths() {
        let snapshot = UIErrorBarChart.snapshot(groups)
        for width in [294.0, 444.0] {
            let rect = Rect(10, 20, width, 190)
            let layout = UIErrorBarChart.layout(snapshot, in: rect)
            #expect(layout.marks.count == 4 && rect.contains(layout.plot))
            for mark in layout.marks {
                #expect(layout.plot.contains(mark.body) && layout.plot.contains(mark.hitRect))
                #expect(abs(mark.body.y + mark.body.height - layout.plot.y - layout.plot.height) < 0.000000001)
                #expect(
                    UIErrorBarChart.index(
                        x: mark.hitRect.x + mark.hitRect.width / 2, y: layout.plot.y + 1, snapshot: snapshot, in: rect)
                        == mark.index)
            }
            var list = DrawingList<ControlAction>(width: width + 20, height: 230)
            UIErrorBarChart.draw(snapshot, id: "errors", in: rect, selectedIndex: 0, focused: true, into: &list)
            #expect(list.hits.count == 5 && list.hits.filter { $0.accessibility.hidden != true }.count == 1)
            #expect(list.hits.allSatisfy { rect.contains($0.rect) })
            #expect(list.hits.first?.accessibility.label?.contains("mean 40.0 ± 10.0 (SD, n=3)") == true)
            let caps = list.commands.filter {
                if case .line(let x, let y, let a, let b, let weight, _) = $0 {
                    return y == b && x != a && weight == 1.5
                }
                return false
            }
            #expect(caps.count == 8)
            #expect(
                list.commands.allSatisfy { command in
                    switch command {
                    case .rounded(let box, _, _), .roundedStroke(let box, _, _, _), .text(let box, _, _, _, _),
                        .rightText(let box, _, _, _, _), .centerText(let box, _, _, _, _):
                        return rect.contains(box)
                    case .line(let x, let y, let a, let b, _, _): return rect.contains(x, y) && rect.contains(a, b)
                    default: return true
                    }
                })
        }
    }
    @Test func fractionalBandEdgesMatchDrawnHitRegions() {
        let snapshot = UIErrorBarChart.snapshot(groups + [.init("Variant D", values: [30, 40, 50])])
        let rect = Rect(0.125, 20.25, 294.1, 190)
        var list = DrawingList<ControlAction>(width: 300, height: 220)
        UIErrorBarChart.draw(snapshot, id: "errors", in: rect, into: &list)
        let bands = list.hits.dropFirst().map(\.rect)
        #expect(bands.count == snapshot.groups.count)
        for (index, band) in bands.enumerated() {
            #expect(UIErrorBarChart.index(x: band.x, y: band.y, snapshot: snapshot, in: rect) == index)
            if index > 0 {
                #expect(UIErrorBarChart.index(x: band.x.nextDown, y: band.y, snapshot: snapshot, in: rect) == index - 1)
            }
        }
        let plot = UIErrorBarChart.layout(snapshot, in: rect).plot
        #expect(
            UIErrorBarChart.index(x: plot.x + plot.width, y: plot.y, snapshot: snapshot, in: rect) == bands.count - 1)
    }
    @Test func emptySingletonAndConstantGroupsRemainInspectableWithoutInventedIntervals() {
        let snapshot = UIErrorBarChart.snapshot([
            .init("Empty", values: [.nan]), .init("One", values: [40]), .init("Constant", values: [40, 40, 40]),
        ])
        #expect(snapshot.groups[0].mean == nil && snapshot.groups[0].n == 0)
        #expect(snapshot.groups[1].mean == 40 && snapshot.groups[1].error == nil)
        #expect(snapshot.groups[2].error == 0 && snapshot.groups[2].low == 40)
        #expect(UIErrorBarChart.summary(snapshot, selectedIndex: 0).contains("no finite observations"))
        #expect(UIErrorBarChart.summary(snapshot, selectedIndex: 1).contains("interval unavailable"))
        var list = DrawingList<ControlAction>(width: 294, height: 190)
        UIErrorBarChart.draw(UIErrorBarChart.snapshot([]), id: "empty", in: Rect(0, 0, 294, 190), into: &list)
        #expect(list.hits.count == 1 && list.hits.first?.accessibility.role == .group)
    }
}
