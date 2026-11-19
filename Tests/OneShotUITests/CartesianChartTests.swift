import Testing
import OneShotUI

struct CartesianChartTests {
    let forecastSeries: [UICartesianSeries] = [
        .init("actual", "Actual", color: .muted, curve: .monotone),
        .init("forecast", "Forecast", color: .accent, dashed: true, curve: .monotone),
    ]
    let forecastRows: [UICartesianRow] = [
        .init("Mon", values: ["actual": 100]), .init("Tue", values: ["actual": 104]),
        .init("Today", values: ["actual": 108, "forecast": 108, "lo": 108, "hi": 108]),
        .init("Thu", values: ["forecast": 112, "lo": 107, "hi": 117]),
        .init("Fri", values: ["forecast": 115, "lo": 106, "hi": 124]),
    ]
    let band = UICartesianBand(lower: "lo", upper: "hi", label: "80% range")

    @Test func forecastRunsShareTodayAndPreserveNullGapsAndBandBounds() {
        let value = UICartesianChart.snapshot(
            rows: forecastRows, series: forecastSeries, band: band, includeZero: false)
        #expect(value.shapes[0].runs.count == 1 && value.shapes[1].runs.count == 1)
        #expect(value.shapes[0].runs[0].last?.x == 2 && value.shapes[1].runs[0].first?.x == 2)
        #expect(value.shapes[0].runs[0].last?.y == value.shapes[1].runs[0].first?.y)
        #expect(value.shapes[0].values[3] == nil && value.shapes[1].values[0] == nil)
        #expect(value.bandRuns.count == 1 && value.bandRuns[0].first?.x == 2)
        #expect(value.bandRuns[0].allSatisfy { $0.lower <= $0.upper })
        #expect((value.leftAxis?.lower ?? 0) > 0 && (value.leftAxis?.upper ?? 0) >= 124)
        #expect(
            UICartesianChart.summary(value, selectedIndex: 2).contains(
                "Actual 108, Forecast 108, 80% range 108 – 108"))
    }
    @Test func explicitNullAndNonfiniteValuesBreakLinesRatherThanBridging() {
        let rows: [UICartesianRow] = [
            .init("A", values: ["a": 1, "lo": 0, "hi": 2]),
            .init("B", values: ["a": nil, "lo": nil, "hi": 3]),
            .init("C", values: ["a": 3, "lo": 4, "hi": 2]), .init("D", values: ["a": .nan]),
            .init("E", values: ["a": 5]),
        ]
        let value = UICartesianChart.snapshot(
            rows: rows, series: [.init("a", "A", curve: .monotone)], band: band)
        #expect(value.shapes[0].runs.map(\.count) == [1, 1, 1])
        #expect(value.bandRuns.count == 2)
        #expect(value.bandRuns[1][0].lower == 2 && value.bandRuns[1][0].upper == 4)
        #expect(UICartesianChart.summary(value, selectedIndex: 1) == "B: no values.")
    }
    @Test func comboUsesIndependentAxesAndExplicitPercentDisplayScaling() throws {
        let rows: [UICartesianRow] = [
            .init("Mon", values: ["orders": 120, "conv": 4.2]),
            .init("Tue", values: ["orders": 180, "conv": 5.8]),
            .init("Wed", values: ["orders": 150, "conv": 4.7]),
        ]
        let series: [UICartesianSeries] = [
            .init("orders", "Orders", type: .bar, color: .muted),
            .init("conv", "Conversion %", axis: .right, points: true, curve: .monotone),
        ]
        let value = UICartesianChart.snapshot(
            rows: rows, series: series, rightFormat: .percent(scale: 0.01, digits: 0))
        let left = try #require(value.leftAxis), right = try #require(value.rightAxis)
        #expect(left.lower == 0 && left.upper >= 180)
        #expect(right.lower == 0 && right.upper >= 5.8 && right.upper < 10)
        #expect(right.format.string(4.2) == "4%" && right.format.string(5.8) == "6%")
        #expect(UICartesianFormat(scale: 0.001, digits: 1, suffix: "K").string(1200) == "1.2K")
        #expect(
            UICartesianChart.summary(value, selectedIndex: 0) == "Mon: Orders 120, Conversion % 4%."
        )
    }
    @Test func monotoneSamplingHasSourceHarmonicShapeAndNeverOvershoots() {
        let rows: [UICartesianRow] = [
            .init("A", values: ["a": 0]), .init("B", values: ["a": 1]),
            .init("C", values: ["a": 3]),
        ]
        let value = UICartesianChart.snapshot(
            rows: rows, series: [.init("a", "A", curve: .monotone)])
        let run = value.shapes[0].runs[0]
        #expect(run.count == 25 && abs(run[6].y - 11.0 / 24) < 0.000001)
        #expect(run.prefix(13).allSatisfy { $0.y >= 0 && $0.y <= 1 })
        #expect(run.suffix(13).allSatisfy { $0.y >= 1 && $0.y <= 3 })
    }
    @Test func revealUsesAxisRestBandFadeAndOrderedBarStagger() throws {
        let
            forecast = UICartesianChart.snapshot(
                rows: forecastRows, series: forecastSeries, band: band, includeZero: false),
            collapsed = forecast.collapsed
        let rest = try #require(forecast.leftAxis?.rest)
        #expect(collapsed.shapes.flatMap(\.runs).flatMap { $0 }.allSatisfy { $0.y == rest })
        #expect(
            collapsed.bandOpacity == 0
                && collapsed.bandRuns[0][0].lower == forecast.bandRuns[0][0].lower)
        let middle = UICartesianChart.interpolated(from: collapsed, to: forecast, progress: 0.5)
        #expect(middle.bandOpacity == 0.5)
        #expect(middle.rows[2].value("actual") == 108)
        #expect(abs(middle.shapes[0].values[2]! - (rest + 108) / 2) < 0.000001)
        let rows = (0..<7).map { UICartesianRow("D\($0)", values: ["orders": 100]) }
        let bars = UICartesianChart.snapshot(
            rows: rows, series: [.init("orders", "Orders", type: .bar)])
        let partial = UICartesianChart.interpolated(from: bars.collapsed, to: bars, progress: 0.5)
        #expect(partial.shapes[0].values[0]! > partial.shapes[0].values[6]!)
        #expect(partial.shapes[0].values[6]! > 0)
        #expect(
            UICartesianChart.interpolated(from: bars.collapsed, to: bars, progress: 1).shapes[0]
                .values[6] == 100)
    }
    @Test func sameTopologyMorphsValuesWhileTargetInspectionStaysExactAndShapeChangesSnap() {
        let before = UICartesianChart.snapshot(
            rows: forecastRows, series: forecastSeries, band: band)
        let rows = forecastRows.map { row in
            UICartesianRow(row.label, values: row.values.mapValues { $0.map { $0 + 20 } })
        }
        let after = UICartesianChart.snapshot(rows: rows, series: forecastSeries, band: band)
        let halfway = UICartesianChart.interpolated(from: before, to: after, progress: 0.5)
        #expect(halfway.shapes[0].values[0] == 110)
        #expect(halfway.rows[0].value("actual") == 120)
        #expect(
            UICartesianChart.summary(halfway, selectedIndex: 0)
                == UICartesianChart.summary(after, selectedIndex: 0))
        let shorter = UICartesianChart.snapshot(
            rows: Array(rows.prefix(3)), series: forecastSeries, band: band)
        #expect(
            UICartesianChart.interpolated(from: before, to: shorter, progress: 0).rows.count == 3)
        #expect(
            UICartesianChart.interpolated(from: before, to: after, progress: .nan).shapes[0].values[
                0] == 120)
    }
    @Test func shrinkingDomainsMorphBothAxesWithoutFlatteningOldGeometryOrFillingGaps() throws {
        let series: [UICartesianSeries] = [
            .init("a", "Value", color: .accent),
            .init("b", "Other", type: .bar, axis: .right, color: .syntaxNumber),
        ]
        let oldRows: [UICartesianRow] = [
            .init("A", values: ["a": 100, "b": 10]), .init("B", values: ["a": 150, "b": 15]),
            .init("C", values: ["a": nil, "b": 20]), .init("D", values: ["a": 200, "b": 30]),
        ]
        let newRows = oldRows.map {
            UICartesianRow($0.label, values: $0.values.mapValues { $0.map { $0 / 10 } })
        }
        let old = UICartesianChart.snapshot(rows: oldRows, series: series),
            target = UICartesianChart.snapshot(rows: newRows, series: series)
        let start = UICartesianChart.interpolated(from: old, to: target, progress: 0),
            middle = UICartesianChart.interpolated(from: old, to: target, progress: 0.5),
            end = UICartesianChart.interpolated(from: old, to: target, progress: 1)
        #expect(
            start.leftAxis?.upper == old.leftAxis?.upper
                && start.rightAxis?.upper == old.rightAxis?.upper)
        #expect(
            end.leftAxis?.upper == target.leftAxis?.upper
                && end.rightAxis?.upper == target.rightAxis?.upper)
        #expect(
            start.shapes[0].values == old.shapes[0].values
                && end.shapes[0].values == target.shapes[0].values)
        #expect(middle.shapes[0].values == [55, 82.5, nil, 110])
        #expect(middle.shapes[0].runs.map(\.count) == [2, 1])
        let right = try #require(middle.rightAxis)
        #expect(
            middle.shapes[1].values.compactMap { $0 }.allSatisfy {
                $0 >= right.lower && $0 <= right.upper
            })
        #expect(
            UICartesianChart.summary(start, selectedIndex: 0)
                == UICartesianChart.summary(target, selectedIndex: 0))
        func geometry(_ snapshot: UICartesianChart.Snapshot) -> ([Rect], [[Double]]) {
            var list = DrawingList<ControlAction>(width: 294, height: 242)
            UICartesianChart.draw(snapshot, id: "chart", in: Rect(0, 0, 294, 242), into: &list)
            let bars = list.commands.compactMap { command -> Rect? in
                if case .rounded(let box, _, let ink) = command, ink.role == .syntaxNumber,
                    box.height > 8
                {
                    return box
                }
                return nil
            }
            let lines = list.commands.compactMap { command -> [Double]? in
                if case .line(let x, let y, let a, let b, let width, let ink) = command, width == 2,
                    ink.role == .accent
                {
                    return [x, y, a, b]
                }
                return nil
            }
            return (bars, lines)
        }
        let original = geometry(old), first = geometry(start), last = geometry(end),
            final = geometry(target)
        #expect(first.0 == original.0 && first.1 == original.1)
        #expect(last.0 == final.0 && last.1 == final.1)
    }
    @Test func changedNullPatternsSnapShapesAndScalesTogetherForGrowingAndShrinkingDomains() {
        let series: [UICartesianSeries] = [.init("a", "A")]
        let large = UICartesianChart.snapshot(
            rows: [
                .init("A", values: ["a": 100]), .init("B", values: ["a": nil]),
                .init("C", values: ["a": 200]),
            ], series: series)
        let small = UICartesianChart.snapshot(
            rows: [
                .init("A", values: ["a": nil]), .init("B", values: ["a": 10]),
                .init("C", values: ["a": 20]),
            ], series: series)
        for (old, target) in [(large, small), (small, large)] {
            let frame = UICartesianChart.interpolated(from: old, to: target, progress: 0.25)
            #expect(frame.shapes[0].values == target.shapes[0].values)
            #expect(frame.shapes[0].runs.map(\.count) == target.shapes[0].runs.map(\.count))
            #expect(
                frame.leftAxis?.lower == target.leftAxis?.lower
                    && frame.leftAxis?.upper == target.leftAxis?.upper)
            #expect(frame.leftAxis?.ticks == target.leftAxis?.ticks)
        }
        let before = UICartesianChart.snapshot(
            rows: [
                .init("A", values: ["a": 100, "lo": 90, "hi": 110]),
                .init("B", values: ["a": 120, "lo": 110, "hi": 130]),
            ], series: series, band: band)
        let after = UICartesianChart.snapshot(
            rows: [
                .init("A", values: ["a": 10, "lo": nil, "hi": nil]),
                .init("B", values: ["a": 12, "lo": 11, "hi": 13]),
            ], series: series, band: band)
        let frame = UICartesianChart.interpolated(from: before, to: after, progress: 0.25)
        #expect(frame.bandRuns.map(\.count) == after.bandRuns.map(\.count))
        #expect(
            frame.shapes[0].values == after.shapes[0].values
                && frame.leftAxis?.upper == after.leftAxis?.upper)
    }
    @Test func forecastAndComboRenderResponsiveAxesLegendTooltipAndOneAccessibleGroup() {
        let forecast = UICartesianChart.snapshot(
            rows: forecastRows, series: forecastSeries, band: band, includeZero: false)
        let comboRows = (0..<7).map {
            UICartesianRow(
                "Day\($0)", values: ["orders": Double(100 + $0 * 10), "conv": 4 + Double($0) * 0.2])
        }
        let combo = UICartesianChart.snapshot(
            rows: comboRows,
            series: [
                .init("orders", "Orders", type: .bar, color: .muted),
                .init("conv", "Conversion %", axis: .right, points: true, curve: .monotone),
            ], rightFormat: .percent(scale: 0.01, digits: 0))
        for snapshot in [forecast, combo] {
            for width in [294.0, 444.0] {
                let rect = Rect(10, 20, width, 242),
                    layout = UICartesianChart.layout(snapshot, in: rect)
                #expect(
                    rect.contains(layout.plot)
                        && layout.legend.allSatisfy { rect.contains($0.rect) })
                #expect(
                    UICartesianChart.index(
                        x: layout.plot.x, y: layout.plot.y + 1, snapshot: snapshot, in: rect) == 0)
                #expect(
                    UICartesianChart.index(
                        x: layout.plot.x + layout.plot.width, y: layout.plot.y + 1,
                        snapshot: snapshot, in: rect) == snapshot.rows.count - 1)
                var list = DrawingList<ControlAction>(width: width, height: 242)
                UICartesianChart.draw(
                    snapshot, id: "cartesian", in: rect, selectedIndex: 2, focused: true,
                    into: &list)
                #expect(
                    list.hits.count == snapshot.rows.count + 1
                        && list.hits.first?.accessibilityRole == .group)
                #expect(
                    list.hits.dropFirst().allSatisfy {
                        $0.accessibilityHidden == true && rect.contains($0.rect)
                    })
                #expect(
                    list.commands.allSatisfy { command in
                        switch command {
                        case .triangle(let a, let b, let c, let d, let e, let f, _):
                            return [a, b, c, d, e, f].allSatisfy(\.isFinite) && rect.contains(a, b)
                                && rect.contains(c, d) && rect.contains(e, f)
                        case .text(let box, _, _, _, _), .centerText(let box, _, _, _, _),
                            .rightText(let box, _, _, _, _), .rounded(let box, _, _),
                            .ellipse(let box, _):
                            return rect.contains(box)
                        default: return true
                        }
                    })
            }
        }
    }
    @Test func groupedBarsAreDistinctAndEmptyConstantSignedRowsRemainSafe() {
        let rows = [
            UICartesianRow("A", values: ["a": -2, "b": 3]),
            UICartesianRow("B", values: ["a": -2, "b": 3]),
        ]
        let value = UICartesianChart.snapshot(
            rows: rows, series: [.init("a", "A", type: .bar), .init("b", "B", type: .bar)])
        #expect((value.leftAxis?.lower ?? 0) <= (-2) && (value.leftAxis?.upper ?? 0) >= 3)
        var list = DrawingList<ControlAction>(width: 294, height: 242)
        UICartesianChart.draw(value, id: "chart", in: Rect(0, 0, 294, 242), into: &list)
        let bars = list.commands.compactMap { command -> Rect? in
            if case .rounded(let box, _, let ink) = command, ink.a == 1, box.height > 10 {
                return box
            }
            return nil
        }
        #expect(bars.count == 4 && bars[0].x != bars[2].x)
        let empty = UICartesianChart.snapshot(rows: [], series: [])
        #expect(UICartesianChart.summary(empty) == "Cartesian chart. No data.")
        #expect(
            UICartesianChart.index(x: 20, y: 20, snapshot: empty, in: Rect(0, 0, 294, 242)) == nil)
        list = DrawingList(width: 294, height: 242)
        UICartesianChart.draw(empty, id: "chart", in: Rect(0, 0, 294, 242), into: &list)
        #expect(list.hits.count == 1)
    }
}
