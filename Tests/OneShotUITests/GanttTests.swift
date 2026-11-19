import Foundation
import Testing
@testable import OneShotUI

struct GanttTests {
    let start = UICalendarDate(year: 2026, month: 10, day: 19)!
    func task(_ id: String, _ s: Double, _ d: Double, owner: String = "A") -> UIGantt.Task {
        .init(id, id, start: s, duration: d, progress: 0.5, owner: owner)
    }
    func model(
        _ tasks: [UIGantt.Task], _ deps: [UIGantt.Dependency] = [], days: Int = 42,
        today: Double? = nil, magnets: UIGantt.Magnets? = nil
    ) -> UIGantt {
        UIGantt(
            phases: [.init("p", "Phase", tasks: tasks)], dependencies: deps, start: start,
            days: days, today: today, magnets: magnets)
    }
    func prepare(
        _ model: inout UIGantt, at now: Double = 0, visible: Bool = true, reduced: Bool = true,
        width: Double = 294, viewport: Double = 390
    ) {
        model.prepare(
            width: width, viewportWidth: viewport, at: now, visible: visible, reducedMotion: reduced
        )
    }
    @Test func invalidEdgesAreDiagnosedInSourceOrderAndAcyclicEdgesSurvive() {
        let m = model(
            [task("a", 0, 4), task("b", 4, 4), task("c", 8, 0)],
            [
                .init("a", "b"), .init("b", "c"), .init("c", "a"), .init("a", "a"),
                .init("missing", "b"),
            ])
        #expect(m.dependencies == [.init("a", "b"), .init("b", "c")])
        #expect(
            m.problems == [
                "c → a: closes a cycle", "a → a: closes a cycle",
                "missing → b: no task \"missing\"",
            ])
        #expect(m.criticalTaskIDs == ["a", "b", "c"])
    }
    @Test func tightestPredecessorWinsAndTiesKeepFirstAuthoredEdge() {
        let m = model(
            [task("a", 0, 5), task("b", 1, 4), task("c", 5, 0)], [.init("b", "c"), .init("a", "c")])
        #expect(m.criticalTaskIDs == ["b", "c"] && m.slack(of: "a") == 0)
        let noMilestone = model([task("a", 0, 2), task("b", 8, 3)])
        #expect(noMilestone.finalTaskID == "b")
    }
    @Test func movingPushesDescendantsBeyondHorizonAndShrinkingNeverPullsThemBack() {
        var m = model(
            [task("a", 0, 10), task("b", 10, 10), task("c", 20, 0)],
            [.init("a", "b"), .init("b", "c")])
        let moved = m.moveTo("a", start: 30, duration: 10, at: 1)
        #expect(moved && m.schedule["a"] == .init(start: 30, duration: 10))
        #expect(m.schedule["b"] == .init(start: 40, duration: 10) && m.schedule["c"]?.start == 50)
        let earlier = m.moveTo("a", start: 0, duration: 5, at: 2)
        #expect(
            earlier && m.schedule["b"]?.start == 40 && m.schedule["c"]?.start == 50
                && m.slack(of: "a") == 35)
    }
    @Test func propagationStopsAtAnUnmovedSuccessorAndDoesNotRepairItsDescendants() {
        var m = model(
            [task("a", 0, 2), task("b", 10, 2), task("c", 0, 2)],
            [.init("a", "b"), .init("b", "c")])
        let changed = m.moveTo("a", start: 1, duration: 2, at: 1)
        #expect(changed && m.schedule["b"]?.start == 10 && m.schedule["c"]?.start == 0)
        #expect(Set(m.edits.keys) == ["a"])
    }
    @Test func predecessorFloorWinsEvenBeyondTheVisibleTimeline() {
        var m = model(
            [task("a", 40, 10), task("b", 20, 6), task("c", 30, 0)],
            [.init("a", "b"), .init("b", "c")])
        _ = m.moveTo("b", start: 0, duration: 7, at: 1)
        #expect(m.schedule["b"] == .init(start: 50, duration: 7) && m.schedule["c"]?.start == 57)
        _ = m.moveTo("c", start: 0, duration: 9, at: 2)
        #expect(m.schedule["c"] == .init(start: 57, duration: 0))
    }
    @Test func diamondsKeepZeroDurationAndShiftArrowsMoveThem() {
        var m = model([task("a", 2, 5), task("go", 10, 0)])
        let sized = m.key(.right, task: "a", shift: true, at: 1),
            milestone = m.key(.left, task: "go", shift: true, at: 2)
        #expect(
            sized && milestone && m.schedule["a"] == .init(start: 2, duration: 6)
                && m.schedule["go"] == .init(start: 9, duration: 0))
        _ = m.moveTo("a", start: 41, duration: 10, at: 3)
        #expect(m.schedule["a"]?.duration == 1)
    }
    @Test func resetClearsEditsButPreservesViewsAndCollapsedPhases() {
        var m = model([task("a", 2, 5)])
        m.toggle(.baseline, at: 1)
        m.toggle(.critical, at: 1)
        m.togglePhase("p", at: 1)
        _ = m.moveTo("a", start: 8, duration: 8, at: 2)
        m.reset(at: 3)
        #expect(m.edits.isEmpty && m.schedule["a"] == .init(start: 2, duration: 5))
        #expect(m.overlays == [.baseline, .critical] && m.closed == ["p"])
    }
    @Test func synchronizeKeepsOnlyEditsForSurvivingTaskIdentities() {
        var m = model([task("a", 0, 3), task("b", 5, 4)])
        _ = m.moveTo("a", start: 2, duration: 6, at: 1)
        m.synchronize(
            phases: [.init("p", "Updated", tasks: [task("a", 20, 2), task("new", 10, 3)])],
            dependencies: [], at: 2)
        #expect(
            m.schedule["a"] == .init(start: 2, duration: 6)
                && m.schedule["new"] == .init(start: 10, duration: 3) && m.schedule["b"] == nil)
        #expect(m.edits.keys.sorted() == ["a"])
    }
    @Test func civilLabelsUseActualStartWeekdayAndJavascriptFractionalDayConversion() {
        let m = model([task("a", 0, 2)])
        #expect(m.dateLabel(0) == "19 Oct" && m.dateLabel(38) == "26 Nov")
        #expect(m.dateLabel(-0.5) == "18 Oct" && m.dateLabel(-19.5) == "30 Sep")
        #expect(m.weekend(5) && m.weekend(6) && !m.weekend(7))
        let extreme = m.weekend(Int.max)
        #expect(extreme == ((Int.max % 7 + start.weekdayMonday) % 7 >= 5))
        #expect(m.dateLabel(.infinity) == "—")
    }
    @Test func phaseCollapseReservesCurrentHeightUntilFiniteMotionSettles() throws {
        var m = model([task("a", 0, 2), task("b", 2, 2)])
        prepare(&m, reduced: false)
        m.advance(at: 1, visible: true, reducedMotion: false)
        let initial = m.contentHeight
        m.togglePhase("p", at: 1)
        prepare(&m, at: 1, reduced: false)
        #expect(m.contentHeight == initial && m.isAnimating)
        m.advance(at: 1.08, visible: true, reducedMotion: false)
        #expect(m.contentHeight < initial && m.contentHeight > initial - 76)
        m.advance(at: 1.5, visible: true, reducedMotion: false)
        #expect(abs(m.contentHeight - (initial - 76)) < 0.001 && !m.isAnimating)
        let g = try #require(m.layout(in: Rect(0, 0, 294, m.contentHeight)))
        #expect(g.rows.count == 1 && !m.navigationOrder().contains("diagrams.gantt.task.a"))
    }
    @Test func fullyClosedPhaseReopeningReplaysItsFiniteTaskEntrances() throws {
        var m = model([task("a", 0, 3)])
        prepare(&m, reduced: false)
        m.advance(at: 1, visible: true, reducedMotion: false)
        m.togglePhase("p", at: 1)
        m.advance(at: 1.5, visible: true, reducedMotion: false)
        m.togglePhase("p", at: 2)
        prepare(&m, at: 2, reduced: false)
        m.advance(at: 2.1, visible: true, reducedMotion: false)
        let g = try #require(m.layout(in: Rect(0, 0, 294, m.contentHeight))),
            r = g.rows.first {
                if case .task("a") = $0.kind { return true }
                return false
            }
        #expect((r?.entrance ?? 1) > 0 && (r?.entrance ?? 1) < 1 && m.isAnimating)
        m.advance(at: 3, visible: true, reducedMotion: false)
        #expect(!m.isAnimating)
    }
    @Test func narrowTimelinePinsLabelsAndScrollsInitiallyToTheWeekBeforeToday() throws {
        var m = model([task("a", 0, 3), task("b", 35, 4)], today: 19)
        prepare(&m)
        #expect(m.horizontalScroll == 180 && m.horizontalMaximum == 454)
        let before = try #require(m.layout(in: Rect(20, 40, 294, m.contentHeight))),
            revision = m.layoutRevision, metrics = m.metricRevision
        let moved = m.scroll(by: 80)
        prepare(&m)
        let after = try #require(m.layout(in: Rect(20, 40, 294, m.contentHeight)))
        #expect(
            moved && before.rows[0].label == after.rows[0].label
                && before.rows[1].bar?.x != after.rows[1].bar?.x)
        #expect(m.layoutRevision == revision && m.metricRevision == metrics)
        m.focus("a", at: 1)
        #expect(m.horizontalScroll == 0)
        let boundary = m.scroll(by: -1000)
        #expect(!boundary)
        let end = m.scroll(by: 10000), pastEnd = m.scroll(by: 1)
        #expect(end && !pastEnd && m.horizontalScroll == m.horizontalMaximum)
    }
    @Test func sameHiddenPrepareAndHoverDoNotRebuildTargetsOrStaticMetrics() {
        var m = model([task("a", 0, 3), task("b", 5, 4)])
        prepare(&m, visible: false)
        let layout = m.layoutRevision, metrics = m.metricRevision
        for now in 1...100 { prepare(&m, at: Double(now), visible: false) }
        #expect(
            m.layoutRevision == layout && m.metricRevision == metrics && !m.isAnimating
                && m.nextDeadline == nil)
        m.hover("a", showTooltip: false, at: 101)
        prepare(&m, at: 101, visible: false)
        #expect(m.layoutRevision == layout && m.metricRevision == metrics)
    }
    @Test func scheduleOnlyMovesReuseStaticLabelMeasurements() {
        var m = model([task("a", 0, 3), task("b", 5, 4)])
        prepare(&m)
        _ = m.moveTo("a", start: 1, duration: 3, at: 1)
        prepare(&m, at: 1)
        let metrics = m.metricRevision
        _ = m.moveTo("a", start: 0, duration: 3, at: 2)
        prepare(&m, at: 2)
        #expect(
            m.metricRevision == metrics, "Original toolbar, labels, dates and summary are cached")
    }
    @Test func touchHoldWaits380msAndSlopCancelsWithoutBlockingScroll() {
        var m = model([task("a", 0, 3)])
        prepare(&m)
        let down = m.pointerDown(task: "a", x: 0, y: 0, touch: true, at: 1)
        #expect(!down && m.nextDeadline == 1.38 && !m.isDragging)
        m.pointerMove(x: 9, y: 0, at: 1.1)
        #expect(m.nextDeadline == nil && !m.isDragging)
        m.pointerUp(x: 9, y: 0, at: 1.2)
        #expect(m.hoveredID == nil)
        _ = m.pointerDown(task: "a", x: 0, y: 0, touch: true, at: 2)
        m.advance(at: 2.379, visible: true, reducedMotion: true)
        #expect(!m.isDragging)
        m.advance(at: 2.38, visible: true, reducedMotion: true)
        let effects = m.takeEffects()
        #expect(
            m.isDragging
                && effects.contains {
                    if case .capturePointer(true) = $0 { return true }
                    return false
                })
        m.pointerUp(x: 0, y: 0, at: 2.4)
        #expect(!m.isDragging && m.nextDeadline == nil)
    }
    @Test func touchTapShowsDetailsButKeyboardFocusOnlyRevealsLinks() {
        var m = model([task("a", 0, 3)])
        prepare(&m)
        m.focus("a", at: 1)
        #expect(m.hoveredID == "a" && !m.hasTooltip)
        _ = m.pointerDown(task: "a", x: 100, y: 100, touch: true, at: 2)
        m.pointerUp(x: 100, y: 100, at: 2.1)
        prepare(&m, at: 2.1)
        #expect(m.hasTooltip && m.details("a").contains("19 Oct to 21 Oct · 3 days · 50%"))
        m.outside(at: 3)
        m.advance(at: 3.2, visible: true, reducedMotion: true)
        #expect(m.hoveredID == nil && !m.hasTooltip && !m.isAnimating)
    }
    @Test func sharedMagnetsSnapEdgesOptionBypassesAndDescendantsAreExcluded() throws {
        var snapped = model([task("a", 0, 2), task("b", 10, 5)], magnets: .init()), free = snapped
        prepare(&snapped)
        prepare(&free)
        let
            lane = try #require(snapped.layout(in: Rect(0, 0, 294, snapped.contentHeight)))
                .laneWidth, dx = 9.49 * lane / 42
        _ = snapped.pointerDown(task: "a", x: 0, y: 0, at: 1)
        snapped.pointerMove(x: dx, y: 0, at: 2)
        _ = free.pointerDown(task: "a", x: 0, y: 0, at: 1)
        free.pointerMove(x: dx, y: 0, option: true, at: 2)
        #expect(
            snapped.schedule["a"]?.start == 10 && snapped.guide == 10
                && free.schedule["a"]?.start == 9 && free.guide == nil)
        var excluded = model(
            [task("a", 0, 2), task("b", 10, 5)], [.init("a", "b")], magnets: .init())
        prepare(&excluded)
        _ = excluded.pointerDown(task: "a", x: 0, y: 0, at: 1)
        excluded.pointerMove(x: dx, y: 0, at: 2)
        #expect(
            excluded.schedule["a"]?.start == 9 && excluded.guide == nil
                && excluded.schedule["b"]?.start == 11)
    }
    @Test func resizeGripCapturesImmediatelyAndKeepsSourcePointerOrigin() {
        var m = model([task("a", 2, 3)])
        prepare(&m)
        let captured = m.pointerDown(task: "a", mode: .size, x: 100, y: 100, touch: true, at: 1)
        m.pointerMove(x: 130, y: 100, at: 2)
        #expect(captured && m.schedule["a"] == .init(start: 2, duration: 5))
        m.cancelPointer(at: 3)
        #expect(!m.isDragging && m.guide == nil && m.schedule["a"]?.duration == 5)
    }
    @Test func paintedResizeGripAndPointerTargetShareTheSameEntranceTransform() throws {
        var m = model([task("a", 0, 5)])
        prepare(&m, reduced: false, width: 900, viewport: 1280)
        m.advance(at: 0.1, visible: true, reducedMotion: false)
        let geometry = try #require(m.layout(in: Rect(0, 0, 900, m.contentHeight)))
        let rowCandidate = geometry.rows.first {
            if case .task("a") = $0.kind { return true }
            return false
        }
        let row = try #require(rowCandidate), bar = try #require(row.bar),
            grip = try #require(row.grip)
        #expect(row.entrance > 0 && row.entrance < 1)
        var list = DrawingList<ControlAction>(width: 900, height: m.contentHeight)
        m.draw(
            in: Rect(0, 0, 900, m.contentHeight), hovered: "diagrams.gantt.resize.a", into: &list)
        let gripHit = list.hits.first { $0.value == "diagrams.gantt.resize.a" }
        let hit = try #require(gripHit)
        #expect(abs(hit.rect.x - (bar.x + (grip.x - bar.x) * row.entrance)) < 0.001)
        #expect(abs(hit.rect.x + hit.rect.width - (bar.x + bar.width * row.entrance)) < 0.001)
        #expect(hit.rect.x + hit.rect.width < bar.x + bar.width)
    }
    @Test func reducedMotionSkipsMotionkitButPreservesSourceFiniteCSSCollapseAndMove() {
        var m = model([task("a", 0, 5)])
        prepare(&m, reduced: true)
        #expect(!m.isAnimating)
        _ = m.moveTo("a", start: 1, duration: 5, at: 1)
        #expect(m.isAnimating)
        m.advance(at: 1.3, visible: true, reducedMotion: true)
        #expect(!m.isAnimating)
        let before = m.contentHeight
        m.togglePhase("p", at: 2)
        #expect(m.contentHeight == before && m.isAnimating)
        m.advance(at: 2.4, visible: true, reducedMotion: true)
        #expect(!m.isAnimating && abs(m.contentHeight - (before - 38)) < 0.001)
    }
    @Test func unavailableOwnerSettlesAllClocksAndReleasesCaptureOrTouchDeadline() {
        var m = model([task("a", 0, 3)])
        prepare(&m, reduced: false)
        m.toggle(.workload, at: 0)
        _ = m.pointerDown(task: "a", x: 0, y: 0, at: 0)
        m.unmount(at: 0.1)
        let effects = m.takeEffects()
        #expect(!m.isAnimating && !m.isDragging && !m.hasTooltip && m.nextDeadline == nil)
        #expect(
            effects.contains {
                if case .capturePointer(false) = $0 { return true }
                return false
            })
        m.advance(at: 100, visible: true, reducedMotion: true)
        #expect(!m.isAnimating)
        let stale = m.moveTo("a", start: 10, duration: 2, at: 0),
            invalid = m.moveTo("a", start: .nan, duration: 2, at: 101)
        #expect(!stale && !invalid && m.schedule["a"]?.start == 0)
    }
    @Test func drawRetainsSourceTaskOrderOffscreenMetadataAndPointerOnlyResize() {
        var m = model([task("a", 0, 2), task("b", 35, 5)])
        prepare(&m)
        var list = DrawingList<ControlAction>(width: 294, height: m.contentHeight)
        m.draw(in: Rect(0, 0, 294, m.contentHeight), into: &list)
        let phase = list.hits.firstIndex { $0.value == "diagrams.gantt.phase.p" },
            a = list.hits.firstIndex { $0.value == "diagrams.gantt.task.a" },
            b = list.hits.firstIndex { $0.value == "diagrams.gantt.task.b" }
        #expect(phase != nil && a != nil && b != nil && phase! < a! && a! < b!)
        let offscreen = list.hits.first { $0.value == "diagrams.gantt.task.b" },
            resize = list.hits.first { $0.value == "diagrams.gantt.resize.b" }
        #expect(offscreen?.accessibilityOnly == true && offscreen?.accessibilityHidden == false)
        #expect(
            resize?.accessibilityHidden == true && resize?.keyboardID == "diagrams.gantt.task.b")
        let candidates = m.navigationCandidates(list.hits)
        #expect(
            candidates.first { $0.value == "diagrams.gantt.task.b" }?.acceptsInput == true
                && !candidates.contains { $0.value.contains(".resize.") })
    }
}
