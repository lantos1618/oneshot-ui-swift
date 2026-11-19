import Foundation
import Testing
import OneShotUI

struct HistogramChartTests {
    @Test func exampleMatchesThePinnedEighteenBinSourceGenerator() {
        let bins = UIHistogramChart.example()
        #expect(bins.count == 18)
        #expect(
            bins.map(\.count) == [
                2, 5, 10, 11, 21, 36, 46, 60, 66, 58, 48, 36, 19, 13, 10, 3, 4, 6,
            ])
        #expect(bins.map(\.label) == (0..<18).map { "\($0*5)ms" })
        #expect(bins.map(\.lower) == (0..<18).map { Double($0 * 5) })
        let expectedUpper: [Double] = (0..<18).map { Double(($0 + 1) * 5) }
        #expect(bins.map(\.upper) == expectedUpper)
        #expect(UIHistogramChart.summary(bins).contains("454 Requests"))
        #expect(UIHistogramChart.summary(bins, selectedIndex: 8).hasPrefix("40ms: 66 Requests."))
    }
    @Test func explicitBinningAssignsSharedBoundariesToTheRightAndIncludesFinalUpperBound() {
        let samples: [Double] = [-1, 0, 4.999, 5, 9, 10, 15, 16, .nan, .infinity, -.infinity]
        let bins = UIHistogramChart.bin(samples: samples, boundaries: [0, 5, 10, 15])
        #expect(bins.map(\.count) == [2, 2, 2])
        #expect(bins.reduce(0) { $0 + $1.count } == 6)
        #expect(UIHistogramChart.summary(bins, selectedIndex: 0).contains("upper bound excluded"))
        #expect(UIHistogramChart.summary(bins, selectedIndex: 2).contains("upper bound included"))
        let negative = UIHistogramChart.bin(samples: [-10, -5, 0], boundaries: [-10, -5, 0])
        #expect(negative.map(\.count) == [1, 2])
    }
    @Test func emptyConstantAndInvalidDataHaveDefinedResults() {
        #expect(UIHistogramChart.bin(samples: [], boundaries: [0, 5, 10]).map(\.count) == [0, 0])
        #expect(
            UIHistogramChart.bin(samples: Array(repeating: 7, count: 12), boundaries: [0, 5, 10])
                .map(\.count) == [0, 12])
        #expect(
            UIHistogramChart.bin(samples: [.nan, .infinity], boundaries: [0, 1]).map(\.count) == [0]
        )
        let invalidBoundaries: [[Double]] = [
            [], [0], [0, 0], [1, 0], [0, .infinity], [.nan, 1],
        ]
        for boundaries in invalidBoundaries {
            #expect(UIHistogramChart.bin(samples: [0], boundaries: boundaries).isEmpty)
        }
        let bad = UIHistogramBin("Invalid range", lower: .nan, upper: .infinity, count: -8)
        #expect(bad.count == 0)
        #expect(UIHistogramChart.summary([bad], selectedIndex: 0).contains("Range unavailable"))
        #expect(UIHistogramChart.summary([], selectedIndex: 100).hasPrefix("Histogram. 0 bins"))
    }
    @Test func pointerBandsAreAdjacentAndBoundaryPickingIsExactAtBothWidths() {
        let bins = UIHistogramChart.example()
        for width in [294.0, 444.0] {
            let rect = Rect(10, 20, width, 242), plot = UIHistogramChart.plot(in: rect, bins: bins)
            var previous = plot.x
            for i in bins.indices {
                let band = UIHistogramChart.band(index: i, count: bins.count, in: plot)
                #expect(abs(band.x - previous) < 0.00000001)
                #expect(plot.contains(band))
                #expect(UIHistogramChart.index(x: band.x, y: plot.y + 1, bins: bins, in: rect) == i)
                #expect(
                    UIHistogramChart.index(
                        x: band.x + band.width / 2, y: plot.y + plot.height / 2, bins: bins,
                        in: rect) == i)
                previous = band.x + band.width
            }
            #expect(abs(previous - plot.x - plot.width) < 0.00000001)
            #expect(
                UIHistogramChart.index(
                    x: plot.x + plot.width, y: plot.y + plot.height, bins: bins, in: rect) == 17)
            #expect(
                UIHistogramChart.index(x: plot.x - 0.01, y: plot.y, bins: bins, in: rect) == nil)
            #expect(UIHistogramChart.index(x: plot.x, y: rect.y, bins: bins, in: rect) == nil)
            #expect(UIHistogramChart.index(x: .nan, y: plot.y, bins: bins, in: rect) == nil)
        }
    }
    @Test func drawingKeepsBarsAndAxesInBoundsWithOneAccessibleGroup() {
        let bins = UIHistogramChart.example()
        for width in [294.0, 444.0] {
            let rect = Rect(10, 20, width, 242), plot = UIHistogramChart.plot(in: rect, bins: bins)
            var list = DrawingList<ControlAction>(width: width + 20, height: 282)
            UIHistogramChart.draw(
                bins, id: "histogram", in: rect, selectedIndex: 8, focused: true, into: &list)
            #expect(list.hits.count == 19 && list.hits.allSatisfy { rect.contains($0.rect) })
            #expect(list.hits.filter { $0.accessibilityHidden != true }.count == 1)
            #expect(list.hits.first?.accessibilityRole == .group)
            #expect(list.hits.first?.accessibilityLabel?.hasPrefix("40ms: 66 Requests.") == true)
            let bars = list.commands.compactMap { command -> Rect? in
                if case .rounded(let box, let radius, let ink) = command, radius == 0,
                    ink.role == .syntaxNumber
                {
                    return box
                }
                return nil
            }
            #expect(bars.count == 18 && bars.allSatisfy { plot.contains($0) && $0.height >= 0 })
            for i in 1..<bars.count {
                #expect(abs(bars[i - 1].x + bars[i - 1].width - bars[i].x) < 0.00000001)
            }
            #expect(bars[8].height > bars[0].height)
            for command in list.commands {
                switch command {
                case .text(let box, _, _, _, _), .rightText(let box, _, _, _, _),
                    .centerText(let box, _, _, _, _), .rounded(let box, _, _),
                    .roundedStroke(let box, _, _, _):
                    #expect(rect.contains(box))
                case .line(let x, let y, let a, let b, _, _):
                    #expect(rect.contains(x, y) && rect.contains(a, b))
                default: break
                }
            }
            #expect(
                list.commands.filter {
                    if case .clip = $0 { return true }
                    return false
                }.count
                    == list.commands.filter {
                        if case .unclip = $0 { return true }
                        return false
                    }.count)
            let labels = UIHistogramChart.axisIndices(bins, width: plot.width)
            #expect(labels.first == 0 && labels.count < bins.count)
            let required = Double(bins.map { $0.label.count }.max()!) * 6.6 + 10
            for i in 1..<labels.count {
                #expect(
                    Double(labels[i] - labels[i - 1]) * plot.width / Double(bins.count) >= required)
            }
        }
    }
    @Test func revealAndZeroCountsDoNotInventSamplesAndInvalidSelectionFallsBack() {
        let rect = Rect(0, 0, 294, 242),
            bins = [
                UIHistogramBin("Zero", lower: 0, upper: 1, count: 0),
                .init("One", lower: 1, upper: 2, count: 1),
            ]
        var hidden = DrawingList<ControlAction>(width: 294, height: 242), shown = hidden
        UIHistogramChart.draw(bins, id: "h", in: rect, reveal: 0, into: &hidden)
        UIHistogramChart.draw(bins, id: "h", in: rect, selectedIndex: 20, reveal: 1, into: &shown)
        func heights(_ list: DrawingList<ControlAction>) -> [Double] {
            list.commands.compactMap {
                if case .rounded(let box, let radius, let ink) = $0, radius == 0,
                    ink.role == .syntaxNumber
                {
                    return box.height
                }
                return nil
            }
        }
        #expect(heights(hidden) == [0, 0])
        #expect(heights(shown).first == 0 && heights(shown).last! > 0)
        #expect(shown.hits.first?.accessibilityLabel?.hasPrefix("Histogram. 2 bins") == true)
        var empty = DrawingList<ControlAction>(width: 294, height: 242)
        UIHistogramChart.draw([], id: "empty", in: rect, into: &empty)
        #expect(empty.hits.count == 1)
        #expect(
            empty.commands.contains {
                if case .centerText(_, "No samples", _, _, _) = $0 { return true }
                return false
            })
    }
}
