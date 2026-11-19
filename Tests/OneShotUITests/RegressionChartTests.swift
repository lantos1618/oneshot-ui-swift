import Foundation
import Testing
import OneShotUI

struct RegressionChartTests {
    let noisy = [UIChartVertex(0, 1), .init(1, 2), .init(2, 1), .init(3, 3), .init(4, 5)]
    @Test func exactLeastSquaresLineHasExpectedCoefficientsAndZeroBands() throws {
        let points = (0...8).map { UIChartVertex(Double($0), 2 + 3 * Double($0)) }
        let snapshot = UIRegressionChart.snapshot(points: points), fit = try #require(snapshot.fit)
        #expect(abs(fit.slope - 3) < 1e-12 && abs(fit.intercept - 2) < 1e-12)
        #expect(abs(fit.rSquared - 1) < 1e-12 && fit.residualSE < 1e-12)
        #expect(fit.n == 9 && fit.band.count == 41)
        #expect(
            fit.band.allSatisfy {
                abs($0.y - (2 + 3 * $0.x)) < 1e-12 && $0.confidence < 1e-10 && $0.prediction < 1e-10
            })
    }
    @Test func residualSeR2SlopeSeAndStudentTCriticalMatchKnownFit() throws {
        let fit = try #require(UIRegressionChart.snapshot(points: noisy).fit)
        #expect(abs(fit.slope - 0.9) < 1e-12 && abs(fit.intercept - 0.6) < 1e-12)
        #expect(abs(fit.residualSE - sqrt(3.1 / 3)) < 1e-12)
        #expect(abs(fit.slopeSE - sqrt(3.1 / 3) / sqrt(10)) < 1e-12)
        #expect(abs(fit.rSquared - (1 - 3.1 / 11.2)) < 1e-12)
        #expect(abs(fit.tCritical - 3.18244630528426) < 1e-12)
        let center = fit.band[20], expected = 3.18244630528426 * sqrt(3.1 / 3) * sqrt(1.0 / 5)
        #expect(center.x == 2 && abs(center.y - 2.4) < 1e-12)
        #expect(abs(center.confidence - expected) < 1e-12)
        #expect(abs(center.prediction / center.confidence - sqrt(6)) < 1e-12)
    }
    @Test func intervalsWidenAwayFromMeanAndPredictionContainsMeanCi() throws {
        let fit = try #require(UIRegressionChart.snapshot(points: noisy).fit)
        #expect(fit.band.first!.confidence > fit.band[20].confidence)
        #expect(fit.band.last!.confidence > fit.band[20].confidence)
        #expect(fit.band.allSatisfy { $0.prediction > $0.confidence && $0.confidence > 0 })
        let fractional = UIRegressionChart.snapshot(points: [
            .init(0.2, 1.4), .init(1.2, 3.4), .init(2.2, 5.4),
        ])
        #expect(fractional.fit?.band.first?.x == 0 && fractional.fit?.band.last?.x == 3)
    }
    @Test func missingPairsSmallSamplesAndConstantXHaveExplicitPolicy() throws {
        let invalid = UIRegressionChart.snapshot(points: [
            .init(.nan, 1), .init(2, .infinity), .init(0, 0), .init(1, 1),
        ])
        #expect(invalid.fit == nil && invalid.failure == .insufficientPoints)
        #expect(invalid.discardedCount == 2 && invalid.points.count == 2)
        #expect(UIRegressionChart.summary(invalid).contains("three finite observations"))
        let constantX = UIRegressionChart.snapshot(points: [.init(2, 1), .init(2, 2), .init(2, 3)])
        #expect(constantX.fit == nil && constantX.failure == .constantX)
        let constantY = try #require(
            UIRegressionChart.snapshot(points: [.init(0, 5), .init(1, 5), .init(2, 5)]).fit)
        #expect(
            constantY.slope == 0 && constantY.intercept == 5 && constantY.residualSE == 0
                && constantY.rSquared == 1)
        let empty = UIRegressionChart.snapshot(points: [])
        #expect(empty.fit == nil && empty.xDomain == 0...1 && empty.yDomain == 0...1)
    }
    @Test func introCollapsesScatterAndIntervalsAndMorphKeepsTargetInspection() throws {
        let target = UIRegressionChart.snapshot(points: noisy, xDomain: 0...44, yDomain: 0...110),
            fit = try #require(target.fit)
        let collapsed = target.collapsed
        #expect(
            collapsed.shape?.band.allSatisfy { $0.confidence == 0 && $0.prediction == 0 } == true)
        #expect(
            collapsed.displayedPoints.allSatisfy {
                abs($0.y - (fit.intercept + fit.slope * $0.x)) < 1e-12
            })
        let middle = UIRegressionChart.interpolated(from: collapsed, to: target, progress: 0.5)
        #expect(abs(middle.shape!.band[20].confidence - fit.band[20].confidence / 2) < 1e-12)
        #expect(middle.fit?.band[20].confidence == fit.band[20].confidence)
        #expect(
            UIRegressionChart.summary(middle, selectedIndex: 20)
                == UIRegressionChart.summary(target, selectedIndex: 20))
        let moved = UIRegressionChart.snapshot(points: noisy.map { .init($0.x, $0.y + 10) })
        let halfway = UIRegressionChart.interpolated(from: target, to: moved, progress: 0.5)
        #expect(abs(halfway.shape!.intercept - (fit.intercept + 5)) < 1e-12)
        #expect(abs(halfway.displayedPoints[0].y - 6) < 1e-12)
        let fewer = UIRegressionChart.snapshot(points: Array(noisy.prefix(3)))
        #expect(
            UIRegressionChart.interpolated(from: target, to: fewer, progress: 0).displayedPoints
                .count == 3)
        #expect(
            UIRegressionChart.interpolated(from: collapsed, to: target, progress: .nan).shape?.band[
                20
            ].confidence == fit.band[20].confidence)
    }
    @Test func pointerMapsExplicitDomainToActualFortyOneFitPositions() {
        let snapshot = UIRegressionChart.snapshot(points: noisy, xDomain: 0...44, yDomain: 0...110),
            rect = Rect(10, 20, 294, 242), plot = UIRegressionChart.layout(snapshot, in: rect).plot
        #expect(
            UIRegressionChart.index(x: plot.x, y: plot.y + 5, snapshot: snapshot, in: rect) == 0)
        #expect(
            UIRegressionChart.index(
                x: plot.x + plot.width * 2 / 44, y: plot.y + 5, snapshot: snapshot, in: rect) == 20)
        #expect(
            UIRegressionChart.index(
                x: plot.x + plot.width, y: plot.y + 5, snapshot: snapshot, in: rect) == 40)
        #expect(UIRegressionChart.index(x: rect.x, y: rect.y, snapshot: snapshot, in: rect) == nil)
        #expect(
            UIRegressionChart.summary(snapshot, selectedIndex: 20, prediction: false).contains(
                "prediction") == false)
        #expect(
            UIRegressionChart.summary(snapshot, selectedIndex: 20, prediction: true).contains(
                "prediction"))
    }
    @Test func renderingHasNativeBandsFooterCrosshairAndOneAccessibleGroup() {
        let snapshot = UIRegressionChart.snapshot(points: noisy, xDomain: 0...44, yDomain: 0...110)
        for width in [294.0, 444.0] {
            for prediction in [false, true] {
                let rect = Rect(10, 20, width, 242),
                    layout = UIRegressionChart.layout(snapshot, in: rect)
                #expect(
                    rect.contains(layout.plot) && layout.footer.allSatisfy { rect.contains($0) })
                var list = DrawingList<ControlAction>(width: width, height: 242)
                UIRegressionChart.draw(
                    snapshot, id: "stat.regression", in: rect, prediction: prediction,
                    selectedIndex: 20, focused: true, into: &list)
                #expect(list.hits.count == 42 && list.hits.first?.accessibilityRole == .group)
                #expect(list.hits.first?.accessibilityLabel?.contains("fitted y") == true)
                #expect(
                    list.hits.dropFirst().allSatisfy {
                        $0.accessibilityHidden == true && rect.contains($0.rect)
                    })
                let triangles = list.commands.filter {
                    if case .triangle = $0 { return true }
                    return false
                }.count
                #expect(triangles == (prediction ? 160 : 80))
                #expect(
                    list.commands.contains {
                        if case .text(_, let text, _, _, _) = $0 { return text.hasPrefix("Slope ") }
                        return false
                    })
                #expect(
                    list.commands.contains {
                        if case .text(_, let text, _, _, _) = $0 {
                            return text.hasPrefix("Residual SE ")
                        }
                        return false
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
    @Test func signedAndLargeOffsetInputsRemainFiniteAndInvalidFitsStillDrawScatter() {
        let signed = UIRegressionChart.snapshot(points: [
            .init(-2, -3), .init(-1, -1), .init(0, 1), .init(1, 3),
        ])
        #expect(abs((signed.fit?.slope ?? 0) - 2) < 1e-12)
        let offset = UIRegressionChart.snapshot(
            points: (0...8).map { UIChartVertex(1e12 + Double($0), 10 + 2 * Double($0)) })
        #expect(abs((offset.fit?.slope ?? 0) - 2) < 1e-10)
        let invalid = UIRegressionChart.snapshot(points: [.init(1, 2), .init(1, 4)])
        var list = DrawingList<ControlAction>(width: 294, height: 242)
        UIRegressionChart.draw(
            invalid, id: "regression", in: Rect(0, 0, 294, 242), selectedIndex: 100, into: &list)
        #expect(list.hits.count == 1)
        #expect(
            list.commands.filter {
                if case .ellipse = $0 { return true }
                return false
            }.count == 2)
        #expect(
            list.commands.contains {
                if case .text(_, let text, _, _, _) = $0 {
                    return text.contains("three finite observations")
                }
                return false
            })
    }
}
