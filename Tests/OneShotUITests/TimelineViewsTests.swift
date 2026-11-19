import Foundation
import Testing
@testable import OneShotUI

struct TimelineViewsTests {
    private func tag(_ id: String, _ at: Double, kind: String = "custom", end: Double? = nil)
        -> UITimeTag
    { .init(id, at: at, end: end, kind: kind, label: id, detail: "Detail " + id) }
    @Test func denseClustersKeepTooltipAndAccessibilityTextBoundedToSourceFiveRows() {
        let text = UITimelineSupport.describe((0..<1000).map { tag("t\($0)", Double($0)) })
        #expect(text.contains("+995 more tags") && text.count < 1000)
        #expect(!text.contains("Detail t5"))
    }
    @Test func subsecondRangesRetainTheSameScaleForDotsSpansAndStates() {
        let lanes = UISwimlanes(
            tags: [tag("point", 0.1), tag("span", 0.2, end: 0.4)], start: 0, end: 0.5)
        let g = lanes.layout(in: Rect(0, 0, 400, 100)), marks = g.lanes[0].marks
        #expect(abs(marks[0].x - g.plot.width * 0.2) < 0.0001)
        #expect(abs(marks[1].width - g.plot.width * 0.4) < 0.0001)
        let ribbon = UIStateRibbon(
            states: [tag("a", 0, end: 0.25), tag("b", 0.25, end: 0.5)], start: 0, end: 0.5)
        #expect(ribbon.layout(width: 100).states.map(\.width) == [50, 50])
    }
    @Test func journalKeysKeepTheirFocusOriginWhenTheChartChangesActiveTag() {
        var journal = UITagJournal(tags: (0..<30).map { tag("t\($0)", Double($0)) }),
            link = UITimelineLink()
        let rect = Rect(0, 0, 400, 100)
        _ = journal.key(.home, in: rect, link: &link)
        link.activate("t29")
        journal.synchronize(in: rect, link: &link)
        #expect(journal.key(.enter, in: rect, link: &link) == .selected("t0"))
        link.activate("t29")
        _ = journal.key(.down, in: rect, link: &link)
        #expect(link.activeID == "t1" && journal.focusedID == "t1")
    }
    @Test func hoverGuardCanArmBeforeAnyPointerIsKnown() {
        var link = UITimelineLink(activeID: "kept")
        link.guardHover()
        link.hover("synthetic")
        #expect(link.activeID == "kept")
        link.pointerMoved(x: 1, y: 1)
        link.hover("moved")
        #expect(link.activeID == "moved")
    }
    @Test func mergedActiveMemberReferencesARealVisibleAccessibilityTarget() throws {
        var lanes = UISwimlanes(tags: [tag("a", 10), tag("b", 10.01)], start: 0, end: 100)
        let rect = Rect(0, 0, 400, 100)
        lanes.prepare(in: rect)
        var list = DrawingList<ControlAction>(width: 400, height: 100)
        lanes.draw(id: "view", in: rect, link: .init(activeID: "b"), into: &list)
        let group = try #require(list.hits.first { $0.value == "view" }),
            target = try #require(group.accessibilityActiveDescendantID)
        #expect(target == "view.inspect.tag.a")
        #expect(list.hits.contains { $0.value == target && $0.accessibilityHidden == false })
    }
    @Test func extremeTimesNeverReachUnsafeIntegerConversions() {
        #expect(UITimelineSupport.duration(1e22) == "Duration unavailable")
        #expect(UITimelineSupport.duration(.infinity) == "Duration unavailable")
        #expect(UITimelineSupport.time(.infinity) == "Time unavailable")
        #expect(UITimelineSupport.sorted([tag("bad", 0, end: 1e308)]).isEmpty)
        let range = UITimelineSupport.range(-1e308, 1e308)
        #expect((range.1 - range.0).isFinite)
    }
    @Test func preparedGeometrySurvivesScrollingHoverAndPageTranslation() {
        let tags = (0..<1000).map { tag("t\($0)", Double($0), kind: "kind\($0%8)") }
        var lanes = UISwimlanes(tags: tags, start: 0, end: 1000),
            journal = UITagJournal(tags: tags),
            ribbon = UIStateRibbon(states: [], pins: Array(tags.prefix(10)), start: 0, end: 1000),
            link = UITimelineLink()
        let rect = Rect(0, 0, 600, 100)
        lanes.prepare(in: rect)
        journal.prepare()
        ribbon.prepare(width: 600, link: link, at: 0, visible: true)
        let counts = (lanes.preparationCount, journal.rowPreparationCount, ribbon.preparationCount)
        for frame in 1...10 {
            _ = lanes.scroll(by: 2, in: rect, link: &link)
            _ = journal.scroll(by: 2, in: rect, link: &link)
            lanes.prepare(in: Rect(0, Double(frame) * 10, 600, 100))
            journal.prepare()
            link.activate("t1")
            ribbon.prepare(width: 600, link: link, at: Double(frame) / 60, visible: true)
            var list = DrawingList<ControlAction>(width: 600, height: 100)
            lanes.draw(id: "l", in: rect, link: link, into: &list)
            journal.draw(id: "j", in: rect, link: link, into: &list)
        }
        #expect(
            lanes.preparationCount == counts.0 && journal.rowPreparationCount == counts.1
                && ribbon.preparationCount == counts.2)
        journal.tags.append(tag("new", 1001))
        journal.prepare()
        #expect(journal.rowPreparationCount == counts.1 + 1)
    }
    @Test func constrainedCompositionDoesNotDrawAnOffscreenDivider() {
        var composition = UIChartWithJournal(tags: [], height: 260)
        var list = DrawingList<ControlAction>(width: 639, height: 100)
        composition.draw(id: "c", in: Rect(0, 0, 639, 100), into: &list) { _, _, _ in }
        #expect(
            !list.commands.contains {
                if case .line = $0 { return true }
                return false
            })
    }
    @Test func arbitraryKindsAppendAfterSuppliedAndStableInputTiesStayStable() {
        let tags = [
            tag("late", 80, kind: "z"), tag("a", 20, kind: "unknown"),
            tag("b", 20, kind: "unknown"),
        ]
        let lanes = UISwimlanes(
            tags: tags,
            kinds: [.init("z", "Z", "Z", .accent), .init("empty", "Empty", "E", .muted)], start: 0,
            end: 100)
        let layout = lanes.layout(in: Rect(0, 0, 800, 400))
        #expect(layout.lanes.map(\.kind.id) == ["z", "empty", "unknown"])
        #expect(layout.lanes[2].tags.map(\.id) == ["a", "b"])
        #expect(layout.lanes[2].marks[0].tags.map(\.id) == ["a", "b"])
    }
    @Test func laneOrderCountAndHideEmptyDoNotLoseUnknownKinds() {
        var options = UISwimlanes.Options()
        options.order = .count
        options.hideEmpty = true
        let lanes = UISwimlanes(
            tags: [tag("a", 0, kind: "a"), tag("b", 10, kind: "b"), tag("c", 20, kind: "b")],
            kinds: [.init("empty", "Empty", "E", .muted)], start: 0, end: 100, options: options)
        #expect(lanes.layout(in: Rect(0, 0, 500, 400)).lanes.map(\.kind.id) == ["b", "a"])
    }
    @Test func laneScrollingConsumesOnlyAvailableDistanceAndFollowsKeyboard() {
        var options = UISwimlanes.Options()
        options.maxLanes = 2
        options.axis = false
        var
            lanes = UISwimlanes(
                tags: (0..<10).map { tag("t\($0)", Double($0) * 10, kind: "k\($0)") }, start: 0,
                end: 100, options: options), link = UITimelineLink()
        let rect = Rect(0, 0, 400, 300), g = lanes.layout(in: rect)
        #expect(g.maxScroll == 208)
        #expect(lanes.scroll(by: 300, in: rect, link: &link) == 92)
        #expect(lanes.scroll == 208)
        #expect(lanes.scroll(by: -300, in: rect, link: &link) == -92)
        #expect(lanes.scroll == 0)
        link.activate("t9")
        lanes.followActive(in: rect, link: &link)
        #expect(lanes.scroll > 0)
    }
    @Test func lanesRespectNarrowLabelModesExplicitInsetsAndAxisToggle() {
        let tags = [tag("a", 10)]
        let automatic = UISwimlanes(tags: tags, start: 0, end: 100)
        #expect(automatic.layout(in: Rect(0, 0, 320, 100)).plot.x == 30)
        var options = UISwimlanes.Options()
        options.labels = .always
        options.axis = false
        let named = UISwimlanes(tags: tags, start: 0, end: 100, options: options)
        #expect(named.layout(in: Rect(0, 0, 320, 100)).plot.x == 84)
        options.leftInset = 51
        options.rightInset = 9
        let aligned = UISwimlanes(tags: tags, start: 0, end: 100, options: options)
        #expect(aligned.layout(in: Rect(0, 0, 320, 100)).plot.width == 260)
    }
    @Test func nearestTimeNavigationCrossesRowsAndMergedMarksOnlyInspect() {
        var
            lanes = UISwimlanes(
                tags: [
                    tag("first", 10, kind: "a"), tag("target", 80, kind: "a"),
                    tag("near", 79, kind: "b"), tag("far", 15, kind: "b"),
                ], start: 0, end: 100), link = UITimelineLink(activeID: "target")
        _ = lanes.key(.down, in: Rect(0, 0, 1000, 200), link: &link)
        #expect(link.activeID == "near")
        #expect(lanes.action("inspect.tag.near", link: &link) == .none)
        #expect(lanes.action("tag.near", link: &link) == .selected("near"))
    }
    @Test func ribbonInfersEndsClipsTotalsAndKeepsCompactBarsAndLegend() {
        let states = [tag("late", 60, kind: "b"), tag("early", -20, kind: "a")]
        var options = UIStateRibbon.Options()
        options.size = .compact
        let ribbon = UIStateRibbon(
            states: states, pins: [tag("pin", 30)], bars: [tag("bar", 40, end: 55)], start: 0,
            end: 100, options: options)
        let g = ribbon.layout(width: 500)
        #expect(g.states.map(\.from) == [0, 60])
        #expect(g.states.map(\.to) == [60, 100])
        #expect(ribbon.totals().map(\.seconds) == [60, 40])
        #expect(g.bars.count == 1 && g.barHeight == 6 && g.height > g.legendY)
    }
    @Test func ribbonSingletonsSelectButMixedSliversInspect() {
        var ribbon = UIStateRibbon(
            states: [
                tag("a", 0, end: 1), tag("b", 1, kind: "other", end: 2), tag("c", 2, end: 100),
            ], start: 0, end: 100)
        let g = ribbon.layout(width: 100)
        #expect(g.states.count == 2 && g.states[0].mixed)
        var link = UITimelineLink()
        #expect(ribbon.action("inspect.tag.a", link: &link) == .none && link.activeID == "a")
        #expect(ribbon.action("tag.c", link: &link) == .selected("c"))
    }
    @Test func ribbonMotionRetargetsThenSettlesAndHiddenLifecycleHasNoDemand() {
        var ribbon = UIStateRibbon(states: [], pins: [tag("p", 50)], start: 0, end: 100),
            link = UITimelineLink()
        ribbon.prepare(width: 100, link: link, at: 0, visible: true)
        link.activate("p")
        ribbon.prepare(width: 100, link: link, at: 1, visible: true)
        #expect(ribbon.isAnimating)
        ribbon.prepare(width: 100, link: link, at: 2, visible: true)
        #expect(!ribbon.isAnimating && ribbon.motion.frame("p")?.halo == 1)
        ribbon.prepare(width: 200, link: link, at: 3, visible: false)
        #expect(!ribbon.isAnimating && ribbon.nextDeadline == nil)
        ribbon.prepare(width: 300, link: link, at: 4, visible: true, reducedMotion: true)
        #expect(!ribbon.isAnimating && ribbon.motion.frame("p")?.x == 150)
    }
    @Test func journalSortsCustomKindsAndOptionalActionsAreHostOwned() {
        var journal = UITagJournal(tags: [tag("z", 100), tag("a", 10), tag("b", 10)]),
            link = UITimelineLink()
        #expect(journal.rows().compactMap { $0.tag?.id } == ["a", "b", "z"])
        #expect(journal.action("edit.a", link: &link) == .none)
        journal.options.edit = true
        journal.options.delete = true
        #expect(journal.action("edit.a", link: &link) == .edit("a"))
        #expect(journal.action("delete.a", link: &link) == .deleted("a"))
        #expect(journal.tags.count == 3)
    }
    @Test func journalVirtualizesAtConfiguredHeightAndReturnsExactRemainder() {
        var options = UITagJournal.Options()
        options.height = 72
        var
            journal = UITagJournal(
                tags: (0..<1000).map { tag("t\($0)", Double($0) * 60) }, options: options),
            link = UITimelineLink()
        let rect = Rect(0, 0, 500, 600)
        #expect(journal.layout(in: rect).visibleIndices.count == 2)
        #expect(journal.scroll(by: 36000, in: rect, link: &link) == 72)
        let g = journal.layout(in: rect)
        #expect(g.visibleIndices == 998..<1000)
        #expect(journal.scroll(by: -36000, in: rect, link: &link) == -72)
    }
    @Test func journalExternalFollowPreservesFocusedIDAndGuardsStationaryPointer() {
        var options = UITagJournal.Options()
        options.height = 72
        var
            journal = UITagJournal(
                tags: (0..<30).map { tag("t\($0)", Double($0) * 60) }, options: options),
            link = UITimelineLink()
        let rect = Rect(0, 0, 400, 200)
        link.pointerMoved(x: 5, y: 5)
        _ = journal.key(.home, in: rect, link: &link)
        #expect(journal.focusedID == "t0")
        link.activate("t29")
        journal.synchronize(in: rect, link: &link)
        #expect(journal.scroll > 0 && journal.focusedID == "t0")
        link.hover("t1")
        #expect(link.activeID == "t29")
        link.pointerMoved(x: 6, y: 5)
        link.hover("t1")
        #expect(link.activeID == "t29")
        link.pointerMoved(x: 7, y: 5)
        link.hover("t1")
        #expect(link.activeID == "t1")
    }
    @Test func journalVisibleHitsStayInsideViewportAndEditDeleteAreOptional() {
        var options = UITagJournal.Options()
        options.height = 72
        options.coarse = true
        var
            journal = UITagJournal(
                tags: (0..<10).map { tag("t\($0)", Double($0)) }, options: options),
            link = UITimelineLink()
        let rect = Rect(10, 20, 320, 300)
        _ = journal.scroll(by: 17, in: rect, link: &link)
        var list = DrawingList<ControlAction>(width: 400, height: 400)
        journal.draw(id: "j", in: rect, link: link, into: &list)
        let viewport = journal.layout(in: rect).viewport
        #expect(list.hits.allSatisfy { viewport.contains($0.rect) })
        #expect(
            !list.hits.contains { $0.value.contains(".edit.") || $0.value.contains(".delete.") })
        #expect(list.hits.count < 10)
    }
    @Test func chartCompositionStacksAt640AndCallbackLinksCustomChartToJournal() {
        var composition = UIChartWithJournal(
            tags: (0..<20).map { tag("t\($0)", Double($0)) }, height: 100)
        #expect(composition.geometry(in: Rect(0, 0, 639, 500)).stacked)
        #expect(!composition.geometry(in: Rect(0, 0, 640, 500)).stacked)
        #expect(composition.geometry(in: Rect(0, 0, 800, 500)).journal.width == 288)
        var list = DrawingList<ControlAction>(width: 800, height: 500), chartWidth = 0.0
        composition.draw(id: "c", in: Rect(0, 0, 800, 500), into: &list) { rect, link, buffer in
            chartWidth = rect.width
            link.activate("t19")
            buffer.text("Custom chart", rect.x, rect.y, rect.width)
        }
        #expect(
            chartWidth == 496 && composition.link.activeID == "t19"
                && composition.journal.scroll > 0)
    }
    @Test func hourHeadersAndSelectionAvailabilityWorkWithoutFixtureKinds() {
        var options = UITagJournal.Options()
        options.groupByHour = true
        options.selection = false
        var journal = UITagJournal(tags: [tag("b", 7200), tag("a", 0)], options: options),
            link = UITimelineLink()
        #expect(journal.rows().filter { $0.hour != nil }.count == 2)
        #expect(journal.action("tag.a", link: &link) == .none && link.activeID == "a")
    }
}
