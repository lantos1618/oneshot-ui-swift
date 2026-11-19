import Foundation
import Testing
@testable import OneShotUI

/// Model, cached typography and offscreen commands only; no native UI lifecycle.
struct OnboardingTourTests {
    let steps: [UIOnboardingTour.Step] = [
        .init(target: "a", title: "First", body: "First body"),
        .init(target: "b", title: "Second", body: "Second body"),
        .init(target: "c", title: "Last", body: "Last body"),
    ]
    let bounds = Rect(100, 200, 360, 320)
    var targets: [String: Rect] {
        ["a": Rect(112, 214, 70, 25), "b": Rect(352, 214, 96, 28), "c": Rect(112, 266, 336, 34)]
    }
    func prepared(at now: Double = 1, reduced: Bool = false) -> UIOnboardingTour {
        var tour = UIOnboardingTour(steps: steps, defaultStep: 0)
        tour.prepare(in: bounds, targets: targets, at: now, reducedMotion: reduced)
        return tour
    }
    @Test func controlledNavigationProposesWithoutMutatingAndInvalidInputsStayClosed() {
        var tour = UIOnboardingTour(steps: steps, step: 1)
        let observed1 = tour.activate(.next, at: 1)
        #expect(observed1 && tour.step == 1)
        let observed2 = tour.takeEffects()
        #expect(observed2 == [.stepChanged(2)])
        tour.synchronize(step: 99, at: 2)
        #expect(tour.step == 99 && !tour.open)
        tour.go(80, at: 3)
        let observed3 = tour.takeEffects()
        #expect(tour.step == 99 && observed3 == [.stepChanged(-1)])
        tour.synchronize(step: 0, at: 4)
        #expect(tour.open && tour.step == 0)
    }
    @Test func localDefaultStepNextSkipDoneAndOutOfRangeHaveSourceOwnership() {
        var tour = UIOnboardingTour(steps: steps, defaultStep: 0)
        let observed4 = tour.activate(.skip, at: 1)
        #expect(!tour.controlled && observed4 && tour.step == -1)
        tour.go(0, at: 2)
        let observed5 = tour.activate(.next, at: 3)
        #expect(observed5 && tour.step == 1)
        let observed6 = tour.activate(.next, at: 4)
        #expect(observed6 && tour.step == 2)
        let observed7 = tour.activate(.skip, at: 5)
        #expect(!observed7)
        let observed8 = tour.activate(.next, at: 5)
        #expect(observed8 && tour.step == -1)
        tour.go(-8, at: 6)
        let observed9 = tour.takeEffects()
        #expect(observed9.last == .stepChanged(-1))
        var empty = UIOnboardingTour(steps: [], defaultStep: 0)
        let observed10 = empty.key("Escape", at: 1)
        #expect(!empty.open && !observed10)
    }
    @Test func escapeWorksWhileEditingArrowsDoNotAndLeftAtZeroDoesNothing() {
        var tour = UIOnboardingTour(steps: steps, defaultStep: 0)
        let observed11 = tour.key("ArrowLeft", at: 1)
        let observed12 = tour.takeEffects()
        #expect(!observed11 && observed12.isEmpty)
        let observed13 = tour.key("ArrowRight", editable: true, at: 1)
        #expect(!observed13 && tour.step == 0)
        let observed14 = tour.key("ArrowRight", at: 1)
        #expect(observed14 && tour.step == 1)
        let observed15 = tour.key("ArrowLeft", at: 2)
        #expect(observed15 && tour.step == 0)
        let observed16 = tour.key("Escape", editable: true, at: 3)
        #expect(observed16 && tour.step == -1)
    }
    @Test func exactPlacementPadsFitsFlipsAndClampsArrow() {
        let region = Rect(100, 200, 300, 320)
        let below = UIOnboardingTour.place(
            target: Rect(112, 214, 70, 25), in: region, tooltipWidth: 250, tooltipHeight: 100)
        #expect(below.spotlight == Rect(8, 10, 78, 33) && below.tooltip == Rect(8, 55, 250, 100))
        #expect(!below.above && below.arrowX == 34)
        let above = UIOnboardingTour.place(
            target: Rect(360, 480, 20, 20), in: region, tooltipWidth: 250, tooltipHeight: 100)
        #expect(above.tooltip == Rect(42, 164, 250, 100) && above.above && above.arrowX == 223)
        let tiny = UIOnboardingTour.place(
            target: Rect(100, 200, 1, 1), in: Rect(100, 200, 100, 30), tooltipWidth: 84,
            tooltipHeight: 100)
        #expect(tiny.tooltip.x == 8 && tiny.tooltip.y == 6 && tiny.above && tiny.arrowX == 12)
    }
    @Test func absentTargetStartsHiddenThenFocusesOnceAndKeepsPreviousPlacementOnLaterMiss() throws
    {
        var tour = UIOnboardingTour(steps: steps, defaultStep: 0)
        tour.prepare(in: bounds, targets: [:], at: 1)
        let observed17 = tour.takeEffects()
        #expect(tour.open && !tour.ready && tour.layout(in: bounds) == nil && observed17.isEmpty)
        tour.prepare(in: bounds, targets: targets, at: 2)
        let first = try #require(tour.layout(in: bounds))
        #expect(tour.ready && first.tooltipOpacity == 1 && first.spotlightOpacity == 0)
        let observed18 = tour.takeEffects()
        #expect(observed18 == [.focusNext])
        tour.go(1, at: 3)
        _ = tour.takeEffects()
        tour.prepare(in: bounds, targets: ["a": targets["a"]!], at: 3)
        let missing = try #require(tour.layout(in: bounds))
        let observed19 = tour.takeEffects()
        #expect(
            tour.step == 1 && tour.ready && missing.spotlight == first.spotlight
                && missing.index == 1 && observed19.isEmpty)
        tour.prepare(in: bounds, targets: targets, at: 4)
        let observed20 = tour.takeEffects()
        #expect(observed20.isEmpty)  // [ready] did not change.
        tour.go(-1, at: 5)
        tour.prepare(in: bounds, targets: [:], at: 5.21)
        #expect(!tour.ready && tour.layout(in: bounds) == nil)
    }
    @Test func geometryTransitionsAreFiniteRetargetableAndResizeRemeasures() throws {
        var tour = prepared()
        tour.prepare(in: bounds, targets: targets, at: 1.4)
        _ = tour.takeEffects()
        let original = try #require(tour.layout(in: bounds))
        tour.go(1, at: 2)
        tour.prepare(in: bounds, targets: targets, at: 2)
        #expect(tour.isAnimating && tour.nextDeadline == 2.2)
        tour.prepare(in: bounds, targets: targets, at: 2.25)
        let moving = try #require(tour.layout(in: bounds))
        #expect(moving.spotlight != original.spotlight)
        tour.prepare(in: bounds, targets: targets, at: 2.5)
        let settled = try #require(tour.layout(in: bounds))
        #expect(
            settled.spotlight == Rect(348, 210, 104, 36) && !tour.isAnimating
                && tour.nextDeadline == nil)
        let resized = Rect(100, 200, 240, 320), revision = tour.metricRevision
        tour.prepare(in: resized, targets: ["b": Rect(230, 214, 98, 28)], at: 3)
        #expect(tour.metricRevision == revision + 1)
        tour.prepare(in: resized, targets: ["b": Rect(230, 214, 98, 28)], at: 3.51)
        let layout = try #require(tour.layout(in: resized))
        #expect(layout.tooltip.width == 224 && layout.tooltip.x == 108 && !tour.isAnimating)
    }
    @Test func presenceUsesDistinctSpotlightAndTooltipDurationsAndHasNoExitHits() throws {
        var tour = prepared()
        tour.prepare(in: bounds, targets: targets, at: 1.4)
        tour.go(-1, at: 2)
        #expect(tour.nextDeadline == 2.15)
        tour.prepare(in: bounds, targets: targets, at: 2.16)
        let exit = try #require(tour.layout(in: bounds))
        #expect(exit.tooltipOpacity == 0 && exit.spotlightOpacity > 0 && exit.exiting)
        var list = DrawingList<ControlAction>(width: 600, height: 600)
        tour.draw(id: "tour", in: bounds, into: &list)
        #expect(list.hits.isEmpty)
        tour.prepare(in: bounds, targets: targets, at: 2.21)
        #expect(tour.layout(in: bounds) == nil && !tour.isAnimating && tour.nextDeadline == nil)
    }
    @Test func reducedMotionSnapsGeometryRetainsFadesAndHiddenStateHasNoFramesOrDeadline() throws {
        var tour = prepared(reduced: true)
        #expect(tour.isAnimating && tour.nextDeadline == 1.15)
        let enter = try #require(tour.layout(in: bounds))
        #expect(enter.tooltipY == 0 && enter.contentX == 0)
        tour.prepare(in: bounds, targets: targets, at: 1.16, reducedMotion: true)
        #expect(!tour.isAnimating)
        tour.go(1, at: 2)
        tour.prepare(in: bounds, targets: targets, at: 2, reducedMotion: true)
        #expect(tour.layout(in: bounds)?.spotlight == Rect(348, 210, 104, 36))
        tour.prepare(in: bounds, targets: targets, at: 2.01, available: false, reducedMotion: true)
        #expect(tour.step == 1 && !tour.isAnimating && tour.nextDeadline == nil)
        tour.prepare(in: bounds, targets: targets, at: 100, available: true, reducedMotion: true)
        #expect(tour.step == 1 && !tour.isAnimating)
        tour.go(-1, at: 101)
        #expect(tour.nextDeadline == 101.1)
        tour.prepare(in: bounds, targets: targets, at: 101.11, reducedMotion: true)
        #expect(tour.layout(in: bounds) == nil)
    }
    @Test func intrinsicMeasureAndDrawNeverAdvanceTimeEffectsOrInvalidateWarmMetrics() throws {
        var tour = prepared()
        tour.prepare(in: bounds, targets: targets, at: 2)
        _ = tour.takeEffects()
        let metric = tour.metricRevision, layout = tour.layoutRevision, time = tour.lastTime
        for _ in 0..<10 {
            tour.measure(width: bounds.width)
            var list = DrawingList<ControlAction>(width: 600, height: 600)
            tour.draw(id: "tour", in: bounds, into: &list)
            #expect(list.hits.allSatisfy { bounds.contains($0.rect) })
            #expect(
                !list.hits.contains { $0.value.contains("scrim") || $0.value.contains("spotlight") }
            )
            #expect(
                list.hits.contains {
                    $0.value == "tour.dialog" && $0.accessibilityRole == .dialog
                        && $0.accessibilityModal == false && $0.accessibilityOnly == true
                })
        }
        let observed21 = tour.takeEffects()
        #expect(
            tour.metricRevision == metric && tour.layoutRevision == layout && tour.lastTime == time
                && observed21.isEmpty)
        tour.prepare(in: bounds, targets: targets, at: .nan)
        tour.go(2, at: 1)
        #expect(tour.lastTime == time && tour.step == 0)
    }
}
