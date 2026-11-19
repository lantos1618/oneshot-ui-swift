import Foundation
import Testing
import OneShotUI

struct DensityHistogramTests {
    @Test func histogramAreaUsesProbabilityDensityAndSourceUpperExclusiveBoundary() {
        let value = UIDensityHistogram.snapshot(
            values: [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55], bins: 6, domain: 0...60)
        #expect(value.targetCounts.prefix(6).allSatisfy { $0 == 2 })
        #expect(abs(value.densities.reduce(0, +) * value.targetBinWidth - 1) < 0.000001)
        #expect(value.densities.count == 40 && value.kde.count == 81)
        let boundary = UIDensityHistogram.snapshot(
            values: [-1, 0, 10, 59, 60, 61, .nan, .infinity], bins: 6, domain: 0...60)
        #expect(
            boundary.sampleCount == 6 && boundary.binnedCount == 3 && boundary.discardedCount == 2)
        #expect(
            boundary.targetCounts[0] == 1 && boundary.targetCounts[1] == 1
                && boundary.targetCounts[5] == 1)
        #expect(abs(boundary.densities.reduce(0, +) * 10 - 0.5) < 0.000001)
        #expect(UIDensityHistogram.summary(boundary).contains("upper-exclusive"))
    }
    @Test func momentsAndGaussianKDEShareFiniteSampleStatistics() {
        let samples = [1.0, 2, 3, 4],
            value = UIDensityHistogram.snapshot(values: samples, bins: 6, domain: 0...5),
            sd = sqrt(5.0 / 3), bandwidth = 1.06 * sd * pow(4, -0.2), point = 2.5
        #expect(value.mean == 2.5 && value.median == 2.5)
        #expect(abs(value.standardDeviation - sd) < 0.000001)
        let expected =
            samples.reduce(0.0) { $0 + exp(-0.5 * pow((point - $1) / bandwidth, 2)) }
            / (4 * bandwidth * 2.5066)
        #expect(abs(value.kde[40] - expected) < 0.00001)
        #expect(
            value.yMaximum > (value.densities.max() ?? 0) && value.yMaximum > (value.kde.max() ?? 0)
        )
    }
    @Test func fixedSlotsMorphWithoutRecomputingOrChangingTargetHitSemantics() {
        let samples = (0..<100).map { Double($0) },
            from = UIDensityHistogram.snapshot(values: samples, bins: 6, domain: 0...100),
            to = UIDensityHistogram.snapshot(
                values: samples.map { $0 * 0.7 }, bins: 40, domain: 0...100),
            middle = UIDensityHistogram.interpolate(from: from, to: to, progress: 0.5)
        #expect(middle.binCount == 23 && middle.displayBins == 23)
        #expect(middle.targetBins == 40 && middle.targetCounts == to.targetCounts)
        #expect(middle.densities.count == 40 && middle.kde.count == 81)
        #expect(middle.mean == (from.mean + to.mean) / 2)
        #expect(
            middle.densities.allSatisfy { $0.isFinite && $0 >= 0 }
                && middle.kde.allSatisfy { $0.isFinite && $0 >= 0 })
        let layout = UIDensityHistogram.layout(middle, in: Rect(0, 0, 294, 190))
        #expect(layout.bars.count == 23 && layout.targetBands.count == 40)
        #expect(
            UIDensityHistogram.index(
                atX: layout.plot.x + layout.plot.width * 0.99, y: layout.plot.y + 20, layout: layout
            ) == 39)
        #expect(UIDensityHistogram.summary(middle, selectedIndex: 39).contains("Selected"))
        let collapsed = UIDensityHistogram.collapsed(to)
        #expect(
            collapsed.densities.allSatisfy { $0 == 0 } && collapsed.kde.allSatisfy { $0 == 0 }
                && collapsed.standardDeviation == 0)
        #expect(
            collapsed.mean == to.mean && collapsed.yMaximum == to.yMaximum
                && collapsed.targetCounts == to.targetCounts)
        #expect(UIDensityHistogram.summary(collapsed) == UIDensityHistogram.summary(to))
    }
    @Test func emptySingleConstantAndInvalidInputsKeepFiniteGeometry() {
        for samples in [[], [42], [42, 42, 42], [Double.nan, Double.infinity]] {
            let
                value = UIDensityHistogram.snapshot(
                    values: samples, bins: Int.max, domain: 20...100),
                layout = UIDensityHistogram.layout(value, in: Rect(0, 0, 294, 190))
            #expect(value.targetBins == 40 && value.standardDeviation == 0)
            let finiteStatistics = [value.mean, value.median, value.yMaximum].allSatisfy {
                $0.isFinite
            }
            #expect(finiteStatistics)
            #expect(
                layout.bars.allSatisfy {
                    [$0.rect.x, $0.rect.y, $0.rect.width, $0.rect.height].allSatisfy(\.isFinite)
                })
            #expect(layout.kdePoints.allSatisfy { $0.x.isFinite && $0.y.isFinite })
        }
        let padded = UIDensityHistogram.snapshot(values: [42], bins: 0, domain: 42...42)
        #expect(
            padded.targetBins == 6 && padded.domain.lowerBound < 42 && padded.domain.upperBound > 42
        )
    }
    @Test func oneAccessibleGroupAndTargetBandsStayInsideBothCardWidths() {
        let value = UIDensityHistogram.snapshot(
            values: (0..<400).map { 20 + Double($0 % 80) }, bins: 18, domain: 20...100)
        for width in [294.0, 444.0] {
            let bounds = Rect(20, 30, width, 190),
                layout = UIDensityHistogram.layout(value, in: bounds)
            var list = DrawingList<ControlAction>(width: width + 40, height: 240)
            UIDensityHistogram.draw(
                value, id: "density", in: bounds, selectedIndex: 17, focused: true,
                locale: Locale(identifier: "en_US"), into: &list)
            #expect(list.hits.filter { $0.accessibilityHidden != true }.count == 1)
            #expect(list.hits.first?.accessibilityRole == .group)
            #expect(list.hits.first?.accessibilityLabel?.contains("Selected") == true)
            #expect(list.hits.filter { $0.accessibilityHidden == true }.count == 18)
            #expect(list.hits.allSatisfy { bounds.contains($0.rect) })
            #expect(
                layout.bars.allSatisfy { bounds.contains($0.rect) }
                    && bounds.contains(layout.sigmaBand))
            #expect(UIDensityHistogram.index(atX: bounds.x, y: bounds.y, layout: layout) == nil)
        }
    }
}
