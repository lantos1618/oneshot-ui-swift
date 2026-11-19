import Foundation
import Testing
import OneShotUI

struct BoxViolinChartTests {
    @Test func quartilesAreTypeSevenAndWhiskersAreNumericalFences() {
        let simple = UIBoxViolinChart.statistics([0, 10, 20, 30])
        #expect(simple?.q1 == 7.5 && simple?.median == 15 && simple?.q3 == 22.5)
        let stats = UIBoxViolinChart.statistics([0, 1, 2, 3, 4, 5, 6, 7, 8, 20])
        #expect(stats?.q1 == 2.25 && stats?.q3 == 6.75)
        #expect(stats?.lower == 0 && stats?.upper == 13.5)
        #expect(stats?.outliers == [20])
        #expect(stats?.positions.count == 41 && stats?.density.count == 41)
        #expect(stats?.positions.first == 0 && stats?.positions.last == 13.5)
    }
    @Test func violinDensityExcludesOutliersAndUsesInnerSampleBandwidth() throws {
        let values = (0..<10).map(Double.init) + [100]
        let stats = try #require(UIBoxViolinChart.statistics(values))
        let inner = (0..<10).map(Double.init)
        let expected = UIStatistics.density(
            inner, at: stats.positions, bandwidth: UIStatistics.bandwidth(inner))
        #expect(stats.density == expected)
        let contaminated = UIStatistics.density(values, at: stats.positions)
        #expect(zip(stats.density, contaminated).contains { abs($0 - $1) > 0.001 })
        #expect(stats.positions.last == 15)
        #expect(stats.density.allSatisfy { $0.isFinite && $0 >= 0 })
    }
    @Test func outliersKeepInputOrderAndJitterIsDeterministicWithSixVisible() throws {
        let values = Array(repeating: 0.0, count: 80) + (10..<30).map(Double.init)
        let snapshot = UIBoxViolinChart.snapshot([.init("Sample", values: values)], domain: 0...40)
        let stats = try #require(snapshot.groups[0].statistics)
        #expect(stats.totalOutlierCount == 20 && stats.outliers == [10, 11, 12, 13, 14, 15])
        let a = UIBoxViolinChart.outlierMarks(snapshot, in: Rect(0, 0, 294, 200)),
            b = UIBoxViolinChart.outlierMarks(snapshot, in: Rect(0, 0, 294, 200))
        #expect(a.map(\.x) == b.map(\.x) && a.map(\.y) == b.map(\.y))
        let plot = UIBoxViolinChart.plot(in: Rect(0, 0, 294, 200)), cx = plot.x + plot.width / 2
        #expect(
            zip(a.map(\.x), [-4.0, 3, -2, 5, -5, 2]).allSatisfy { abs($0 - cx - $1) < 0.00001 })
        #expect(
            UIBoxViolinChart.summary(snapshot, selectedIndex: 0, selectedOutlier: 1)
                == "Sample: outlier 11.")
    }
    @Test func signedConstantEmptyAndNonfiniteInputsHaveFiniteGeometry() throws {
        let signed = try #require(UIBoxViolinChart.statistics([-10, -4, -1, 2, 6]))
        #expect(
            signed.q1 == -4 && signed.median == -1 && signed.q3 == 2 && signed.lower == -10
                && signed.upper == 6)
        let constant = try #require(UIBoxViolinChart.statistics([5, 5, 5]))
        #expect(constant.positions.allSatisfy { $0 == 5 })
        #expect(constant.density.allSatisfy { abs($0 - 1 / 2.5066) < 0.000001 })
        #expect(UIBoxViolinChart.statistics([.nan, .infinity]) == nil)
        let snapshot = UIBoxViolinChart.snapshot([
            .init("Constant", values: [5, 5]), .init("Empty", values: [.nan]),
        ])
        #expect(snapshot.domain.lowerBound < 5 && snapshot.domain.upperBound > 5)
        #expect(snapshot.groups[1].statistics == nil)
        #expect(
            UIBoxViolinChart.summary(snapshot, selectedIndex: 1) == "Empty: no finite observations."
        )
    }
    @Test func introAndDataMorphKeepDestinationInspectionWhileAnimatingShape() throws {
        let target = UIBoxViolinChart.snapshot(
            [.init("A", values: [0, 10, 20, 30])], domain: 0...80)
        let collapsed = target.collapsed,
            half = UIBoxViolinChart.interpolated(from: collapsed, to: target, progress: 0.5)
        let start = try #require(collapsed.groups[0].shape),
            shape = try #require(half.groups[0].shape),
            stats = try #require(target.groups[0].statistics)
        #expect(start.q1 == 15 && start.q3 == 15 && start.lower == 15 && start.upper == 15)
        #expect(start.positions.allSatisfy { $0 == 15 } && start.density.allSatisfy { $0 == 0 })
        #expect(shape.q1 == 11.25 && shape.q3 == 18.75 && shape.lower == 7.5 && shape.upper == 22.5)
        #expect(half.groups[0].statistics?.q1 == stats.q1)
        #expect(
            UIBoxViolinChart.summary(half, selectedIndex: 0)
                == UIBoxViolinChart.summary(target, selectedIndex: 0))
        let changed = UIBoxViolinChart.snapshot(
            [.init("A", values: [10, 20, 30, 40])], domain: 0...80)
        let middle = UIBoxViolinChart.interpolated(from: target, to: changed, progress: 0.5)
        #expect(middle.groups[0].shape?.median == 20)
        #expect(middle.groups[0].statistics?.median == 25)
        #expect(
            UIBoxViolinChart.interpolated(from: target, to: changed, progress: .nan).groups[0]
                .shape?.median == 25)
    }
    @Test func changedGroupShapeSnapsAndChangedOutlierCountOnlySnapsDots() throws {
        let before = UIBoxViolinChart.snapshot([
            .init("A", values: (0..<10).map(Double.init) + [100])
        ])
        let after = UIBoxViolinChart.snapshot([.init("A", values: (0..<10).map(Double.init))])
        let halfway = UIBoxViolinChart.interpolated(from: before, to: after, progress: 0.5)
        #expect(halfway.groups[0].shape?.outliers.isEmpty == true)
        #expect(halfway.groups[0].shape?.median == 4.75)
        let two = UIBoxViolinChart.snapshot([
            .init("A", values: [1, 2]), .init("B", values: [3, 4]),
        ])
        let changed = UIBoxViolinChart.interpolated(from: before, to: two, progress: 0)
        #expect(changed.groups.count == 2 && changed.groups[1].shape?.median == 3.5)
    }
    @Test func allModesDrawNativeGeometryAndExposeOneAccessibleGroup() {
        let snapshot = UIBoxViolinChart.snapshot(
            [
                .init("A", values: [0, 1, 2, 3, 4, 5, 6, 7, 8, 20]),
                .init("B", values: [5, 10, 15, 20, 25]),
            ], domain: 0...80)
        for width in [294.0, 444.0] {
            for mode in UIBoxViolinChart.Mode.allCases {
                let rect = Rect(10, 20, width, 200)
                var list = DrawingList<ControlAction>(width: width, height: 200)
                UIBoxViolinChart.draw(
                    snapshot, id: "stat.box", in: rect, mode: mode, selectedIndex: 0,
                    selectedOutlier: 0, focused: true, into: &list)
                #expect(list.hits.first?.accessibilityRole == .group)
                #expect(list.hits.first?.accessibilityLabel == "A: outlier 20.")
                #expect(
                    list.hits.dropFirst().allSatisfy {
                        $0.accessibilityHidden == true && rect.contains($0.rect)
                    })
                #expect(list.hits.contains { $0.value == "stat.box.0" })
                #expect(list.hits.contains { $0.value == "stat.box.outlier.0.0" })
                let triangleCount = list.commands.filter {
                    if case .triangle = $0 { return true }
                    return false
                }.count
                #expect(mode == .box ? triangleCount == 0 : triangleCount == 160)
                #expect(
                    list.commands.allSatisfy { command in
                        switch command {
                        case .triangle(let a, let b, let c, let d, let e, let f, _):
                            return rect.contains(a, b) && rect.contains(c, d) && rect.contains(e, f)
                        case .line(let a, let b, let c, let d, _, _):
                            return rect.contains(a, b) && rect.contains(c, d)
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
    @Test func emptySelectionAndDenseNarrowSlotsStaySafe() {
        let empty = UIBoxViolinChart.snapshot([])
        var list = DrawingList<ControlAction>(width: 294, height: 200)
        UIBoxViolinChart.draw(
            empty, id: "stat.box", in: Rect(0, 0, 294, 200), selectedIndex: 100, into: &list)
        #expect(
            list.hits.count == 1
                && list.hits[0].accessibilityLabel == "Box and violin chart. No data.")
        let groups = (0..<40).map { UIStatisticalGroup("G\($0)", values: [-5, -2, 0, 2, 5]) }
        let snapshot = UIBoxViolinChart.snapshot(groups, domain: -10...10)
        list = DrawingList(width: 294, height: 200)
        UIBoxViolinChart.draw(
            snapshot, id: "stat.box", in: Rect(0, 0, 294, 200), mode: .both, selectedIndex: 100,
            into: &list)
        #expect(
            list.hits.count == 41 && list.hits.allSatisfy { Rect(0, 0, 294, 200).contains($0.rect) }
        )
        #expect(
            list.commands.allSatisfy {
                if case .triangle(let a, let b, let c, let d, let e, let f, _) = $0 {
                    return [a, b, c, d, e, f].allSatisfy(\.isFinite)
                }
                return true
            })
    }
}
