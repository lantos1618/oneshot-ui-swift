import Foundation
import Testing
import OneShotUI

struct SparkVariantTests {
    @Test func barsUseMinimumFourPointHeightAndHighlightTheLastWithoutInventingAZeroDomain() {
        let snapshot = UISparkChart.snapshot([40, 50, 60]), rect = Rect(10, 20, 120, 36),
            layout = UISparkChart.layout(snapshot, variant: .bars, in: rect)
        #expect(layout.bars.count == 3 && layout.baseline == 56)
        #expect(layout.bars[0].rect.height == 4 && layout.bars[2].rect.height == 34)
        #expect(layout.bars[0].rect.y + layout.bars[0].rect.height == 56)
        #expect(!layout.bars[0].last && layout.bars[2].last)
        var list = DrawingList<ControlAction>(width: 140, height: 60)
        UISparkChart.draw(snapshot, in: rect, variant: .bars, color: .accent, into: &list)
        let colors = list.commands.compactMap {
            if case .fill(_, let color) = $0 { return color }
            return nil
        }
        #expect(colors == [.line, .line, .accent])
    }
    @Test func winLossComparesConsecutiveValuesAndMirrorsAroundTheMiddleWithTiesUp() {
        let rect = Rect(0, 0, 120, 36), snapshot = UISparkChart.snapshot([8, 9, 7, 7]),
            layout = UISparkChart.layout(snapshot, variant: .winloss, in: rect)
        #expect(layout.baseline == 18 && layout.bars.map(\.index) == [1, 2, 3])
        #expect(layout.bars.map(\.direction) == [1, -1, 1])
        #expect(layout.bars[0].rect.y + layout.bars[0].rect.height < 18)
        #expect(layout.bars[1].rect.y > 18)
        let opposite = UISparkChart.snapshot([8, 7, 9, 8]),
            half = UISparkChart.interpolated(from: snapshot, to: opposite, progress: 0.5)
        #expect(
            UISparkChart.layout(half, variant: .winloss, in: rect).bars.allSatisfy {
                $0.rect.height == 0
            })
    }
    @Test func lineMinMaxLastAndAreaTargetUseTheSourceExtent() {
        let snapshot = UISparkChart.snapshot([40, 60, 40, 50]), rect = Rect(0, 0, 120, 36),
            line = UISparkChart.layout(snapshot, in: rect)
        #expect(line.minimumIndex == 0 && line.maximumIndex == 1)
        #expect(line.points.first?.y == 32 && line.points[1].y == 4)
        let area = UISparkChart.layout(snapshot, variant: .area, in: rect, target: 80)
        #expect(area.targetY == 4 && area.points[1].y == 18)
        var list = DrawingList<ControlAction>(width: 120, height: 36)
        UISparkChart.draw(snapshot, in: rect, minMax: true, into: &list)
        let markers = list.commands.compactMap { command -> Ink? in
            if case .ellipse(_, let ink) = command { return ink }
            return nil
        }
        #expect(markers == [.danger, .success, .accent])
        #expect(UISparkChart.summary(snapshot, variant: .area, target: 55).contains("Target 55"))
    }
    @Test func dataMorphAndRevealStayBoundedWhileTargetSummariesStayExact() {
        let a = UISparkChart.snapshot([10, 20, 30]), b = UISparkChart.snapshot([20, 30, 40]),
            half = UISparkChart.interpolated(from: a, to: b, progress: 0.5),
            rect = Rect(0, 0, 120, 36)
        #expect(half.shown == [15, 25, 35] && half.values == [20, 30, 40])
        #expect(UISparkChart.summary(half).contains("last 40"))
        #expect(UISparkChart.layout(b.collapsed, in: rect).points.allSatisfy { $0.y == 32 })
        #expect(
            UISparkChart.layout(b, variant: .bars, in: rect, reveal: 0).bars.allSatisfy {
                $0.rect.height == 0
            })
        #expect(UISparkChart.layout(UISparkChart.snapshot([4]), in: rect).points.isEmpty)
        #expect(UISparkChart.snapshot([1, .nan, .infinity, 2]).values == [1, 2])
        let constant = UISparkChart.layout(UISparkChart.snapshot([5, 5]), in: rect)
        #expect(constant.points.allSatisfy { $0.y == 32 })
    }
    @Test func tickerReportsActualPriceChangeAndMatchesRowsByStableSymbolDuringMorph() {
        let old = UITickerTable.snapshot([
            .init("ABC", name: "Alpha", prices: [100, 110]),
            .init("XYZ", name: "Other", prices: [50, 45]),
        ])
        let target = UITickerTable.snapshot([
            .init("XYZ", name: "Other", prices: [50, 40]),
            .init("ABC", name: "Alpha", prices: [100, 120]),
        ])
        let half = UITickerTable.interpolated(from: old, to: target, progress: 0.5)
        #expect(half.sparks[0].shown == [50, 42.5] && half.sparks[1].shown == [100, 115])
        #expect(abs(UITickerTable.change([100, 110]) - 10) < 0.000000001)
        #expect(UITickerTable.change([0, 110]) == 0)
        #expect(UITickerTable.summary(half, selectedIndex: 1).contains("ABC, Alpha, price 120.00"))
        #expect(UITickerTable.summary(half, selectedIndex: 0).contains("-20.00%"))
    }
    @Test func narrowAndWideTickerAndVariantDrawingKeepTargetsAndMarkersInsideSuppliedBounds() {
        let
            rows = (0..<5).map {
                UITickerRow("S\($0)", name: "Company \($0)", prices: [40, 50, 45, 60])
            }, snapshot = UITickerTable.snapshot(rows)
        for width in [294.0, 444.0] {
            let rect = Rect(10, 20, width, 198)
            var list = DrawingList<ControlAction>(width: width + 20, height: 240)
            UITickerTable.draw(snapshot, id: "tickers", in: rect, selectedIndex: 2, into: &list)
            #expect(
                list.hits.count == 6
                    && list.hits.filter { $0.accessibilityHidden != true }.count == 1)
            #expect(list.hits.allSatisfy { rect.contains($0.rect) })
            for i in rows.indices {
                let row = UITickerTable.rowRect(i, count: rows.count, in: rect),
                    columns = UITickerTable.columns(in: row)
                #expect(abs(row.height - 39.6) < 0.000000001)
                #expect(
                    row.contains(columns.spark) && row.contains(columns.price)
                        && row.contains(columns.change))
                #expect((columns.name.width > 0) == (width >= 400))
            }
            for variant in UISparkChart.Variant.allCases {
                let box = Rect(10, 20, width / 2 - 10, 36)
                var chart = DrawingList<ControlAction>(width: width, height: 60)
                UISparkChart.draw(
                    UISparkChart.snapshot([40, 60, 50, 55]), id: "variant", in: box,
                    variant: variant, endDot: true, minMax: true, target: 55, accessible: false,
                    into: &chart)
                #expect(chart.hits.count == 1 && chart.hits[0].accessibilityHidden == true)
                #expect(
                    chart.commands.allSatisfy { command in
                        switch command {
                        case .ellipse(let r, _), .fill(let r, _): return box.contains(r)
                        case .line(let x, let y, let a, let b, _, _):
                            return box.contains(x, y) && box.contains(a, b)
                        case .triangle(let x, let y, let a, let b, let u, let v, _):
                            return box.contains(x, y) && box.contains(a, b) && box.contains(u, v)
                        default: return true
                        }
                    })
            }
        }
    }
}
