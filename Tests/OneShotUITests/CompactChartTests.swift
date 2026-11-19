import Testing
import Foundation
import OneShotUI

struct CompactChartTests {
    @Test func donutHitTestingUsesTheRingAndProportions() {
        let
            data = [
                UIChartSlice("A", 50, color: .accent), UIChartSlice("B", 30, color: .success),
                UIChartSlice("C", 20, color: .warning),
            ], rect = Rect(0, 0, 340, 148), box = UIDonutChart.plot(in: rect), cx = box.width / 2,
            cy = box.height / 2
        #expect(UIDonutChart.index(atX: cx + 50, y: cy, data: data, in: rect) == 0)
        #expect(UIDonutChart.index(atX: cx - 50, y: cy, data: data, in: rect) == 1)
        #expect(UIDonutChart.index(atX: cx, y: cy, data: data, in: rect) == nil)
        #expect(UIDonutChart.index(atX: cx, y: cy, data: [], in: rect) == nil)
        var list = DrawingList<ControlAction>(width: 340, height: 148)
        UIDonutChart.draw(data, id: "d", in: rect, selected: 1, into: &list)
        #expect(list.hits.filter { $0.accessibilityHidden != true }.count == 3)
        #expect(list.hits.contains { $0.value == "d.1" && $0.accessibilityChecked == true })
    }
    @Test func gaugeClampsInvalidValuesAndRanges() {
        #expect(UIGauge.fraction(-20) == 0 && UIGauge.fraction(200) == 1)
        #expect(UIGauge.fraction(.nan) == 0 && UIGauge.fraction(5, min: 10, max: 0) == 0)
        #expect(UIGauge.fraction(25, min: 0, max: 50) == 0.5)
    }
    @Test func cubicSparklineKeepsExtremaAndHandlesEmptyAndConstantData() {
        let samples = UISparkline.samples([10, 20, 15, 30, 30, 25])
        #expect(samples.first == 10 && samples.last == 25)
        #expect(samples.allSatisfy { $0.isFinite && $0 >= 10 && $0 <= 30 })
        #expect(UISparkline.samples([5, 5, 5]).allSatisfy { $0 == 5 })
        #expect(UISparkline.samples([]).isEmpty && UISparkline.samples([.nan, 2]).isEmpty)
    }
    @Test func gridNavigationKeepsRowEdgesAndSupportsWholeGridBounds() {
        #expect(UIChartNavigation.index(11, count: 40, columns: 8, key: .home) == 8)
        #expect(UIChartNavigation.index(11, count: 40, columns: 8, key: .end) == 15)
        #expect(UIChartNavigation.index(3, count: 40, columns: 8, key: .down) == 11)
        #expect(UIChartNavigation.index(39, count: 40, columns: 8, key: .next) == 39)
        #expect(UIChartNavigation.index(nil, count: 0, key: .next) == nil)
    }
    @Test func heatmapSparseInvalidAndZeroValuesStayReadableAndBounded() {
        var list = DrawingList<ControlAction>(width: 294, height: 148)
        UIHeatmap.draw(
            rows: ["A", "B"], columns: ["08", "09", "10"], values: [[0, .nan], [3]], id: "h",
            in: Rect(0, 0, 294, 148), selected: 4, into: &list)
        #expect(
            list.hits.count == 6 && list.hits.allSatisfy { Rect(0, 0, 294, 148).contains($0.rect) })
        #expect(list.hits.first { $0.value == "h.1" }?.accessibilityLabel == "A, 09, 0")
        #expect(list.hits.first { $0.value == "h.4" }?.accessibilityChecked == true)
    }
}
