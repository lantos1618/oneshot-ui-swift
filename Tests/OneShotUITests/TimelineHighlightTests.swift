import Foundation
import Testing
@testable import OneShotUI

struct TimelineHighlightTests {
    private let rect = Rect(0, 0, 400, 120)
    private var tags: [UITimeTag] {
        [
            .init("a", at: 20, kind: "event", label: "First"),
            .init("b", at: 80, kind: "event", label: "Second"),
        ]
    }
    @Test func referenceTransitionHasFinite150msStandardCurveAndNoMountAnimation() {
        var motion = UITimelineHighlightMotion()
        motion.advance(activeID: nil, at: 0, visible: true)
        motion.advance(activeID: "a", at: 1, visible: true)
        #expect(motion.isAnimating && motion.progress(for: "a", activeID: "a") == 0)
        #expect(motion.nextDeadline == 1.15)
        motion.advance(activeID: "a", at: 1.075, visible: true)
        let half = motion.progress(for: "a", activeID: "a")
        #expect(half > 0.775 && half < 0.776)
        motion.advance(activeID: "a", at: 1.16, visible: true)
        #expect(
            !motion.isAnimating && motion.nextDeadline == nil
                && motion.progress(for: "a", activeID: "a") == 1)
        var mounted = UITimelineHighlightMotion()
        mounted.advance(activeID: "a", at: 0, visible: true)
        #expect(!mounted.isAnimating && mounted.progress(for: "a", activeID: "a") == 1)
    }
    @Test func reversingStartsAtTheSampledOpacityAndShortensLikeABooleanCSSTransition() throws {
        var motion = UITimelineHighlightMotion()
        motion.advance(activeID: "a", at: 0, visible: true)
        motion.advance(activeID: "b", at: 1, visible: true)
        motion.advance(activeID: "b", at: 1.075, visible: true)
        let a = motion.progress(for: "a", activeID: "b"),
            b = motion.progress(for: "b", activeID: "b")
        motion.advance(activeID: "a", at: 1.075, visible: true)
        #expect(
            motion.progress(for: "a", activeID: "a") == a
                && motion.progress(for: "b", activeID: "a") == b)
        let deadline = try #require(motion.nextDeadline)
        #expect(deadline > 1.075 && deadline < 1.225)
        motion.advance(activeID: "a", at: deadline + 0.001, visible: true)
        #expect(
            !motion.isAnimating && motion.progress(for: "a", activeID: "a") == 1
                && motion.progress(for: "b", activeID: "a") == 0)
    }
    @Test func hiddenReducedAndReenteredViewsSettleWhileStaleClocksDoNothing() {
        var motion = UITimelineHighlightMotion()
        motion.advance(activeID: nil, at: 0, visible: true)
        motion.advance(activeID: "a", at: 1, visible: true)
        motion.advance(activeID: "a", at: 1.02, visible: false)
        #expect(!motion.isAnimating && motion.progress(for: "a", activeID: "a") == 1)
        motion.advance(activeID: "b", at: 10, visible: true)
        #expect(!motion.isAnimating && motion.progress(for: "b", activeID: "b") == 1)
        motion.advance(activeID: "a", at: 11, visible: true, reducedMotion: true)
        #expect(!motion.isAnimating && motion.progress(for: "a", activeID: "a") == 1)
        for invalid in [Double.nan, .infinity, 5] {
            motion.advance(activeID: "b", at: invalid, visible: true)
        }
        #expect(motion.activeID == "a" && motion.lastTime == 11)
    }
    @Test func laneRingsAnimateWithoutRebuildingGeometryOrDelayingAccessibility() throws {
        var lanes = UISwimlanes(tags: tags, start: 0, end: 100), link = UITimelineLink()
        lanes.advance(in: rect, link: link, at: 0)
        let prepared = lanes.preparationCount
        link.activate("a")
        lanes.advance(in: rect, link: link, at: 1)
        lanes.advance(in: rect, link: link, at: 1.075)
        var list = DrawingList<ControlAction>(width: 400, height: 120)
        lanes.draw(id: "lanes", in: rect, link: link, into: &list)
        let ring = try #require(
            list.commands.compactMap { command -> Ink? in
                if case let .roundedStroke(_, _, width, ink) = command, width == 2 { return ink }
                return nil
            }.first)
        #expect(ring.a > 0 && ring.a < 1 && lanes.isAnimating && lanes.preparationCount == prepared)
        #expect(list.hits.first { $0.value == "lanes.tag.a" }?.accessibilityHidden == false)
        #expect(
            list.hits.first { $0.value == "lanes" }?.accessibilityActiveDescendantID
                == "lanes.tag.a")
        lanes.advance(in: Rect(0, -50, 400, 120), link: link, at: 2)
        #expect(!lanes.isAnimating && lanes.preparationCount == prepared)
    }
    @Test func movingWithinAMergedMarkKeepsItsRingFullyLit() {
        let close = [
            UITimeTag("a", at: 20, kind: "event", label: "A"),
            .init("b", at: 20.001, kind: "event", label: "B"),
        ]
        var lanes = UISwimlanes(tags: close, start: 0, end: 100),
            link = UITimelineLink(activeID: "a")
        lanes.advance(in: rect, link: link, at: 0)
        link.activate("b")
        lanes.advance(in: rect, link: link, at: 1)
        #expect(lanes.layout(in: rect).lanes[0].marks.count == 1 && !lanes.isAnimating)
        #expect(
            lanes.highlightMotion.progress(for: "a", activeID: "a") == 1 && link.activeID == "b")
    }
    @Test func journalBackgroundInterpolatesWithoutChangingHitsOrPreparingRowsAgain() throws {
        var journal = UITagJournal(tags: tags), link = UITimelineLink()
        journal.prepare()
        journal.advance(link: link, at: 0)
        let prepared = journal.rowPreparationCount
        link.activate("a")
        journal.advance(link: link, at: 1)
        journal.advance(link: link, at: 1.075)
        var mid = DrawingList<ControlAction>(width: 400, height: 120)
        journal.draw(id: "journal", in: rect, link: link, into: &mid)
        let background = try #require(
            mid.commands.compactMap { command -> Ink? in
                if case let .rounded(_, _, ink) = command, ink.role == .raised { return ink }
                return nil
            }.first)
        #expect(background.a > 0 && background.a < 1 && journal.isAnimating)
        var immediate = DrawingList<ControlAction>(width: 400, height: 120)
        UITagJournal(tags: tags).draw(id: "journal", in: rect, link: link, into: &immediate)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(try encoder.encode(mid.hits) == encoder.encode(immediate.hits))
        journal.advance(link: link, at: 2)
        #expect(!journal.isAnimating && journal.rowPreparationCount == prepared)
    }
    @Test func stateSegmentsUseTheSameFiniteRingTransition() throws {
        let states = [UITimeTag("state", at: 0, end: 100, kind: "work", label: "Working")]
        var ribbon = UIStateRibbon(states: states, start: 0, end: 100), link = UITimelineLink()
        ribbon.prepare(width: 400, link: link, at: 0, visible: true)
        let prepared = ribbon.preparationCount
        link.activate("state")
        ribbon.prepare(width: 400, link: link, at: 1, visible: true)
        ribbon.prepare(width: 400, link: link, at: 1.075, visible: true)
        var list = DrawingList<ControlAction>(width: 400, height: 120)
        ribbon.draw(id: "ribbon", in: rect, link: link, into: &list)
        let ring = try #require(
            list.commands.compactMap { command -> Ink? in
                if case let .roundedStroke(_, _, _, ink) = command { return ink }
                return nil
            }.first)
        #expect(
            ring.a > 0 && ring.a < 1 && ribbon.isAnimating && ribbon.preparationCount == prepared)
        ribbon.prepare(width: 400, link: link, at: 2, visible: true)
        #expect(!ribbon.isAnimating)
    }
}
