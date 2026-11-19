import Foundation
import Testing
import OneShotUI

struct ForestPlotTests {
    let locale = Locale(identifier: "en_US")
    @Test func weightedPoolAndConfidenceIntervalsUseInverseVariance() throws {
        let
            snapshot = UIForestPlot.snapshot(rows: [
                .init("A", effect: 0.1, se: 0.1), .init("B", effect: 0.2, se: 0.2),
            ]), pooled = try #require(snapshot.pooled)
        #expect(abs(snapshot.rows[0].weight - 0.8) < 0.000000001)
        #expect(abs(snapshot.rows[1].weight - 0.2) < 0.000000001)
        #expect(snapshot.rows[0].relativeWeight == 1 && snapshot.rows[1].relativeWeight == 0.25)
        #expect(abs(pooled.effect - 0.12) < 0.000000001)
        #expect(abs(pooled.se - sqrt(1.0 / 125)) < 0.000000001)
        #expect(abs(pooled.lower - (0.12 - 1.96 * sqrt(1.0 / 125))) < 0.000000001)
        #expect(abs(pooled.upper - (0.12 + 1.96 * sqrt(1.0 / 125))) < 0.000000001)
        let geometry = UIForestPlot.layout(snapshot, in: Rect(0, 0, 444, 242))
        #expect(geometry.marks[0].body.width == 8 && geometry.marks[1].body.width == 6)
        #expect(geometry.pooled?.diamond.count == 4)
    }
    @Test func significanceRequiresIntervalToClearZeroOnEitherSide() {
        let snapshot = UIForestPlot.snapshot(rows: [
            .init("Positive", effect: 0.1, se: 0.02), .init("Negative", effect: -0.12, se: 0.03),
            .init("Crossing", effect: 0.01, se: 0.02),
            .init("Touching", effect: 1.96 * 0.02, se: 0.02),
        ])
        #expect(snapshot.rows.map(\.significant) == [true, true, false, false])
        #expect(
            UIForestPlot.summary(snapshot, selectedIndex: 0, locale: locale).contains("significant")
        )
        #expect(
            UIForestPlot.summary(snapshot, selectedIndex: 2, locale: locale).contains(
                "not significant"))
        #expect(
            UIForestPlot.summary(snapshot, selectedIndex: 4, locale: locale).contains(
                "Pooled (inverse variance)"))
    }
    @Test func invalidRowsAreOmittedIntoCanonicalOrderAndPreciseWeightsStayFinite() throws {
        let snapshot = UIForestPlot.snapshot(rows: [
            .init("Zero SE", effect: 0.1, se: 0), .init("A", effect: 0.05, se: 0.001),
            .init("Negative SE", effect: 0.1, se: -0.1),
            .init("Infinite", effect: .infinity, se: 0.01), .init("NaN", effect: 0.1, se: .nan),
            .init("B", effect: 0.06, se: 0.002),
            .init("Overflow", effect: 0, se: Double.greatestFiniteMagnitude),
        ])
        #expect(snapshot.rows.map(\.label) == ["A", "B"] && snapshot.discardedCount == 5)
        #expect(snapshot.rows.compactMap(\.sourceIndex) == [1, 5])
        let
            precise = UIForestPlot.snapshot(rows: [
                .init("Precise", effect: 0.05, se: 1e-200),
                .init("Less precise", effect: 0.06, se: 1e-199),
            ]), pooled = try #require(precise.pooled)
        #expect(pooled.effect.isFinite && pooled.se > 0 && pooled.se.isFinite)
        #expect(abs(precise.rows.reduce(0.0) { $0 + $1.weight } - 1) < 0.000000001)
        #expect(UIForestPlot.snapshot(rows: []).pooled == nil)
        #expect(UIForestPlot.summary(UIForestPlot.snapshot(rows: [])).contains("No valid"))
    }
    @Test func collapseAndMorphAnimateGeometryWhileKeepingTargetReadoutsExact() throws {
        let from = UIForestPlot.snapshot(rows: [.init("A", effect: 0.05, se: 0.01)]),
            to = UIForestPlot.snapshot(rows: [.init("A", effect: 0.15, se: 0.03)]),
            bounds = Rect(0, 0, 444, 242), collapsed = to.collapsed,
            initial = UIForestPlot.layout(collapsed, in: bounds),
            middle = UIForestPlot.interpolate(from: from, to: to, progress: 0.5),
            shown = UIForestPlot.layout(middle, in: bounds)
        #expect(initial.marks[0].centerX == initial.zeroX)
        #expect(initial.marks[0].upperX - initial.marks[0].lowerX < 1)
        #expect(
            UIForestPlot.summary(collapsed, selectedIndex: 0, locale: locale)
                == UIForestPlot.summary(to, selectedIndex: 0, locale: locale))
        #expect(
            UIForestPlot.summary(middle, selectedIndex: 0, locale: locale)
                == UIForestPlot.summary(to, selectedIndex: 0, locale: locale))
        let expected =
            shown.plot.x + (0.1 - middle.domain.lowerBound)
            / (middle.domain.upperBound - middle.domain.lowerBound) * shown.plot.width
        #expect(abs(shown.marks[0].centerX - expected) < 0.000001)
        let pooled = try #require(shown.pooled)
        #expect(pooled.diamond.allSatisfy { $0.x.isFinite && $0.y.isFinite })
        #expect(
            UIForestPlot.interpolate(from: from, to: to, progress: 1).rows[0].effect
                == to.rows[0].effect)
    }
    @Test func adaptiveColumnsAndAllRowsIncludingPoolStayInsideBothWidths() throws {
        let
            rows = (0..<6).map {
                UIForestRow(
                    "Row \($0+1)", effect: Double($0 - 2) * 0.035, se: 0.015 + Double($0) * 0.003)
            }, snapshot = UIForestPlot.snapshot(rows: rows)
        for width in [294.0, 444.0] {
            let bounds = Rect(20, 30, width, 242),
                geometry = UIForestPlot.layout(snapshot, in: bounds),
                pooled = try #require(geometry.pooled)
            #expect(geometry.narrow == (width < 400))
            #expect(
                bounds.contains(geometry.plot)
                    && geometry.marks.allSatisfy {
                        bounds.contains($0.body) && bounds.contains($0.hitRect)
                    })
            #expect(bounds.contains(pooled.body) && bounds.contains(pooled.hitRect))
            #expect(
                geometry.marks.allSatisfy {
                    $0.lowerX >= geometry.plot.x
                        && $0.upperX <= geometry.plot.x + geometry.plot.width
                })
            #expect(
                UIForestPlot.index(atX: pooled.hitRect.x + 5, y: pooled.centerY, layout: geometry)
                    == 6)
            #expect(
                UIForestPlot.index(atX: bounds.x - 1, y: pooled.centerY, layout: geometry) == nil)
            var list = DrawingList<ControlAction>(width: width + 40, height: 300)
            UIForestPlot.draw(
                snapshot, id: "forest", in: bounds, selectedIndex: 6, focused: true, locale: locale,
                into: &list)
            #expect(list.hits.filter { $0.accessibilityHidden != true }.count == 1)
            #expect(
                list.hits.first?.accessibilityRole == .group
                    && list.hits.first?.accessibilityLabel?.contains("Pooled") == true)
            #expect(list.hits.filter { $0.accessibilityHidden == true }.count == 7)
            #expect(list.hits.allSatisfy { bounds.contains($0.rect) })
            let rightText = list.commands.compactMap { command -> String? in
                if case .rightText(_, let text, _, _, _) = command { return text }
                return nil
            }
            #expect(rightText.contains(width < 400 ? "Lift" : "Lift [95% CI]"))
            #expect(rightText.filter { $0.contains("[") }.isEmpty == (width < 400))
            #expect(
                list.commands.contains {
                    if case .text(_, let text, _, _, _) = $0 { return text.contains("95% CI") }
                    return false
                })
        }
    }
}
