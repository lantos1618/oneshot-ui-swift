import Testing

@testable import OneShotUI

/// Pins the shared timing curves to what the per-component solvers produced
/// before consolidation, so a new local copy cannot quietly drift.
@Suite struct SharedCurveTests {
    @Test func cubicBezierMatchesThePreviousSolvers() {
        let pins: [(UIFeedbackCurve, Double, Double)] = [
            (.easeOut, 0.5, 0.9613825557521893), (.cssEaseOut, 0.5, 0.6846432064154897),
            (.cssEaseOut, 0.25, 0.37813816466119093), (.easeIn, 0.5, 0.32481458585575573),
            (.ease, 0.3, 0.5133151212975778),
        ]
        for (curve, x, y) in pins { #expect(abs(curve.value(x) - y) < 1e-9) }
        for curve in [UIFeedbackCurve.ease, .easeOut, .easeInOut, .standard, .cssEaseOut, .easeIn] {
            #expect(curve.value(0) == 0 && curve.value(1) == 1 && curve.value(-1) == 0 && curve.value(2) == 1)
        }
        #expect(UIFeedbackCurve.bezier(0.5, 0.22, 1, 0.36, 1) == UIFeedbackCurve.easeOut.value(0.5))
        #expect(
            UIReactionMotion.easeOut(0.5) == UIFeedbackCurve.cssEaseOut.value(0.5)
                && UIMentionsMotion.easeIn(0.5) == UIFeedbackCurve.easeIn.value(0.5))
    }
    @Test func springSamplesMatchThePreviousTables() {
        let pop = UISpringCurve(0.5)
        #expect(
            pop.samples == [
                0, 0.083, 0.278, 0.515, 0.743, 0.929, 1.06, 1.135, 1.162, 1.155, 1.126, 1.088, 1.05, 1.018, 0.994, 0.98,
                0.974, 0.974, 0.978, 0.984, 0.99, 0.996, 1, 1.003, 1.004, 1.004, 1.004, 1.003, 1.002, 1.001, 1, 1, 1,
            ])
        #expect(abs(pop.value(0.3) - 1.1376) < 1e-12 && pop.value(0) == 0 && pop.value(1) == 1 && pop.value(2) == 1)
        #expect(UIMentionsMotion.spring(elapsed: 0.3, duration: 1, bounce: 0.5) == pop.value(0.3))
        #expect(UISpringCurve(0.2).samples.prefix(5) == [0, 0.036, 0.123, 0.236, 0.358])
        // UIAnchoredComments' reaction spring keeps unrounded samples.
        let reaction = UISpringCurve(0.6, rounded: false)
        #expect(
            abs(reaction.value(0.3) - 1.0437363323824873) < 1e-12
                && reaction.samples.contains { ($0 * 1000).rounded() / 1000 != $0 })
    }
}
