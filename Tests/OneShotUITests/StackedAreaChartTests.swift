import Testing
import OneShotUI

struct StackedAreaChartTests {
    let series = UIStackedAreaChart.exampleSeries
    let rows = UIStackedAreaChart.exampleRows

    @Test func exampleStacksCumulativeBaselinesAndReportsOriginalSeriesPlusSum() {
        let stack = UIStackedAreaChart.stack(rows, series: series)
        #expect(stack.count == 3 && stack.allSatisfy { $0.count == 8 })
        #expect(stack[0][0]?.lower == 0 && stack[0][0]?.upper == 12)
        #expect(stack[1][0]?.lower == 12 && stack[1][0]?.upper == 20)
        #expect(stack[2][0]?.lower == 20 && stack[2][0]?.upper == 25)
        #expect(stack[2][7]?.lower == 44 && stack[2][7]?.upper == 56)
        let summary = UIStackedAreaChart.summary(rows, series: series, selected: 7)
        #expect(summary == "Aug: Web 27, Mobile 17, API 12. Total 56.")
    }
    @Test func cubicUsesSourceHarmonicTangentsRatherThanLinearSegments() {
        let samples = UIStackedAreaChart.monotone([0, 1, 3], perSegment: 2)
        #expect(samples.count == 5)
        #expect(abs(samples[1] - 11.0 / 24) < 0.000001)
        #expect(samples[0] == 0 && samples[2] == 1 && samples[4] == 3)
        #expect(samples[1] != 0.5)
    }
    @Test func monotoneBoundariesDoNotOvershootAndAdjacentBandsShareBaseline() {
        let input = [0.0, 4, 4, 1, 9, -2], steps = 32
        let interpolated = UIStackedAreaChart.monotone(input, perSegment: steps)
        for i in 0..<(input.count - 1) {
            #expect(
                interpolated[(i * steps)...((i + 1) * steps)].allSatisfy {
                    $0 >= min(input[i], input[i + 1]) && $0 <= max(input[i], input[i + 1])
                })
        }
        let bands = UIStackedAreaChart.samples(rows, series: series, perSegment: 16)
        #expect(bands.allSatisfy { $0.runs.count == 1 && $0.runs[0].count == 113 })
        for si in 1..<bands.count {
            #expect(
                zip(bands[si - 1].runs[0], bands[si].runs[0]).allSatisfy {
                    $0.x == $1.x && $0.upper == $1.lower
                })
        }
    }
    @Test func missingValuesLeaveOwnGapsAndZeroContributionsToLaterSeries() {
        let data: [UIStackedAreaRow] = [
            .init("A", values: ["web": 2, "mobile": 3]),
            .init("B", values: ["web": .nan, "mobile": 4]),
            .init("C", values: ["web": 6, "mobile": 5]), .init("D", values: ["mobile": 7]),
        ]
        let stack = UIStackedAreaChart.stack(data, series: Array(series.prefix(2)))
        #expect(stack[0][1] == nil && stack[0][3] == nil)
        #expect(stack[1][1]?.lower == 0 && stack[1][1]?.upper == 4)
        let bands = UIStackedAreaChart.samples(data, series: Array(series.prefix(2)))
        #expect(bands[0].runs.count == 2 && bands[0].runs.map { $0.count } == [1, 1])
        #expect(bands[1].runs.count == 1)
    }
    @Test func hitSelectionAndLegendAdaptToGalleryWidths() {
        for width in [294.0, 444.0] {
            let rect = Rect(15, 20, width, 242),
                layout = UIStackedAreaChart.layout(in: rect, series: series)
            #expect(rect.contains(layout.plot))
            #expect(layout.legend.allSatisfy { rect.contains($0.rect) })
            #expect(
                UIStackedAreaChart.hit(
                    x: layout.plot.x, y: layout.plot.y + 10, rows: rows, series: series, in: rect)
                    == 0)
            #expect(
                UIStackedAreaChart.hit(
                    x: layout.plot.x + layout.plot.width, y: layout.plot.y + 10, rows: rows,
                    series: series, in: rect) == 7)
            #expect(
                UIStackedAreaChart.hit(x: rect.x, y: rect.y, rows: rows, series: series, in: rect)
                    == nil)
        }
        let many =
            series + [
                .init("long", "Long service label", color: .warning),
                .init("other", "Other source", color: .success),
            ]
        let narrow = UIStackedAreaChart.layout(in: Rect(0, 0, 294, 242), series: many)
        #expect(Set(narrow.legend.map { $0.rect.y }).count > 1)
    }
    @Test func drawingUsesCurvedBandMeshOneAccessibleGroupAndBoundedPointerStrips() {
        for width in [294.0, 444.0] {
            let rect = Rect(10, 20, width, 242)
            var list = DrawingList<ControlAction>(width: width, height: 242)
            UIStackedAreaChart.draw(
                rows, series: series, id: "area", in: rect, selected: 7, focused: true, into: &list)
            #expect(list.hits.count == 9 && list.hits[0].accessibilityRole == .group)
            #expect(list.hits[0].accessibilityLabel?.contains("Total 56") == true)
            #expect(
                list.hits.dropFirst().allSatisfy {
                    $0.accessibilityHidden == true && rect.contains($0.rect)
                })
            let triangles = list.commands.compactMap { command -> [Double]? in
                if case .triangle(let a, let b, let c, let d, let e, let f, _) = command {
                    return [a, b, c, d, e, f]
                }
                return nil
            }
            #expect(triangles.count > 300)
            #expect(
                triangles.allSatisfy { values in
                    stride(from: 0, to: 6, by: 2).allSatisfy {
                        rect.contains(values[$0], values[$0 + 1])
                    }
                })
            #expect(
                list.commands.allSatisfy { command in
                    switch command {
                    case .text(let box, _, _, _, _), .rightText(let box, _, _, _, _),
                        .centerText(let box, _, _, _, _), .rounded(let box, _, _):
                        return rect.contains(box)
                    default: return true
                    }
                })
        }
    }
    @Test func revealCollapsesEveryBoundaryToZeroAndSignedAndExtremeRowsStayFinite() {
        var hidden = DrawingList<ControlAction>(width: 294, height: 242)
        UIStackedAreaChart.draw(
            rows, series: series, id: "area", in: Rect(0, 0, 294, 242), reveal: 0, into: &hidden)
        let ys = hidden.commands.compactMap { command -> [Double]? in
            if case .triangle(_, let y1, _, let y2, _, let y3, _) = command { return [y1, y2, y3] }
            return nil
        }.flatMap { $0 }
        #expect(!ys.isEmpty && ys.allSatisfy { $0 == ys[0] })
        let extreme: [UIStackedAreaRow] = [
            .init(
                "A",
                values: [
                    "web": Double.greatestFiniteMagnitude, "mobile": Double.greatestFiniteMagnitude,
                ]), .init("B", values: ["web": -3, "mobile": 2]),
        ]
        let stack = UIStackedAreaChart.stack(extreme, series: series)
        #expect(stack[1][0] == nil && stack[1][1]?.lower == -3 && stack[1][1]?.upper == -1)
        var list = DrawingList<ControlAction>(width: 294, height: 242)
        UIStackedAreaChart.draw(
            extreme, series: series, id: "area", in: Rect(0, 0, 294, 242), into: &list)
        #expect(
            list.commands.allSatisfy {
                if case .triangle(let a, let b, let c, let d, let e, let f, _) = $0 {
                    return [a, b, c, d, e, f].allSatisfy(\.isFinite)
                }
                return true
            })
    }
    @Test func emptySingleAndZeroDatasetsKeepSemanticsAndFiniteSamples() {
        #expect(UIStackedAreaChart.samples([], series: series).allSatisfy { $0.runs.isEmpty })
        #expect(UIStackedAreaChart.monotone([.infinity]).isEmpty)
        #expect(UIStackedAreaChart.monotone([3]) == [3])
        #expect(UIStackedAreaChart.summary([], series: series) == "Stacked area chart. No data.")
        #expect(
            UIStackedAreaChart.hit(x: 20, y: 20, rows: [], series: series, in: Rect(0, 0, 294, 242))
                == nil)
        let zero = [UIStackedAreaRow("Zero", values: ["web": 0, "mobile": 0, "api": 0])]
        #expect(
            UIStackedAreaChart.samples(zero, series: series).allSatisfy {
                $0.runs.first?.first?.lower == 0 && $0.runs.first?.first?.upper == 0
            })
        var list = DrawingList<ControlAction>(width: 294, height: 242)
        UIStackedAreaChart.draw(
            zero, series: series, id: "area", in: Rect(0, 0, 294, 242), selected: 10, into: &list)
        #expect(
            list.hits.count == 2 && list.hits.first?.accessibilityLabel?.contains("Zero") == true)
    }
}
