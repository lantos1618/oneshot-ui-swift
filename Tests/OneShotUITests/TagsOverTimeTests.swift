import Foundation
import Testing
import OneShotUI

struct TagsOverTimeTests {
    @Test func edgeClampedTimeLabelsNeverOverlapAtNarrowPlotWidths() {
        for width in [220.0, 294.0, 800.0] {
            var model = fixture()
            model.prepare(width: width, at: 0, visible: true, reducedMotion: true)
            let bounds = Rect(0, 0, width, model.height(at: 0)),
                axisY = model.geometry(in: bounds).chart.y + 200
            var list = DrawingList<ControlAction>(width: width, height: bounds.height)
            model.draw(id: "tags", in: bounds, into: &list)
            let labels = list.commands.compactMap { command -> Rect? in
                if case .centerText(let rect, let text, _, _, _) = command,
                    abs(rect.y - axisY) < 0.01, text.contains(":")
                {
                    return rect
                }
                return nil
            }
            #expect(!labels.isEmpty)
            for (a, b) in zip(labels, labels.dropFirst()) { #expect(b.x >= a.x + a.width + 6) }
        }
    }
    let utc = TimeZone(secondsFromGMT: 0)!
    func fixture() -> UITagsOverTime { UITagsOverTime(timeZone: utc) }
    @Test func unchangedHiddenAndHoverPrepareNeverRebuildsPreparedGeometry() {
        var model = fixture()
        model.prepare(width: 800, at: 0, visible: false, reducedMotion: false)
        let layout = model.layoutRevision, glyph = model.glyphTargetRevision
        for frame in 1...500 {
            model.prepare(width: 800, at: Double(frame), visible: false, reducedMotion: false)
        }
        #expect(model.layoutRevision == layout && model.glyphTargetRevision == glyph)
        model.prepare(width: 800, at: 501, visible: true, reducedMotion: true)
        let id = model.journalTags[0].id
        model.activate(id, via: .hover)
        model.prepare(width: 800, at: 502, visible: true, reducedMotion: false)
        for frame in 1...30 {
            model.prepare(
                width: 800, at: 502 + Double(frame) / 60, visible: true, reducedMotion: false)
            _ = model.geometry(in: Rect(0, Double(frame), 800, 1000))
        }
        #expect(model.layoutRevision == layout && model.glyphTargetRevision == glyph)
        model.setWidth(35, at: 503)
        #expect(model.layoutRevision == layout + 1 && model.glyphTargetRevision == glyph + 1)
        model.prepare(width: 800, at: 504, visible: false, reducedMotion: false)
        for frame in 1...100 {
            model.prepare(width: 800, at: 504 + Double(frame), visible: false, reducedMotion: false)
        }
        #expect(
            model.layoutRevision == layout + 1 && model.glyphTargetRevision == glyph + 1
                && !model.isAnimating)
    }
    @Test func widthSliderCarriesStableAXIdentityAndSourceBounds() {
        var model = fixture()
        model.prepare(width: 800, at: 0, visible: true, reducedMotion: true)
        var list = DrawingList<ControlAction>(width: 800, height: 1000)
        model.draw(id: "charts.tags", in: Rect(0, 0, 800, 1000), into: &list)
        let hit = list.hits.first { $0.value == "charts.tags.width" }
        #expect(hit?.keyboardID == "slider:charts.tags.width")
        #expect(hit?.slider?.minimum == 35 && hit?.slider?.maximum == 100 && hit?.slider?.step == 1)
    }
    @Test func clusteredLaneEnterInspectsAndVerticalMoveUsesClusterMidpoint() {
        var day = UITagsDay.example(timeZone: utc)
        let start = day.start
        day.tags = [
            UITimeTag("w1", at: start, kind: "water", label: "Water"),
            UITimeTag("w2", at: start + 30 * 60, kind: "water", label: "Water"),
            UITimeTag("w3", at: start + 60 * 60, kind: "water", label: "Water"),
            UITimeTag("s1", at: start, kind: "snack", label: "Snack"),
            UITimeTag("s2", at: start + 45 * 60, kind: "snack", label: "Snack"),
        ]
        var model = UITagsOverTime(light: day, busy: day)
        model.setView(.pins, at: 0)
        model.prepare(width: 320, at: 0, visible: true, reducedMotion: true)
        let rect = Rect(0, 0, 320, model.height(at: 0))
        #expect(model.geometry(in: rect).laneRows[0].first?.tags.count == 3)
        model.activate("w3")
        #expect(model.key(.enter, group: "lanes", in: rect) == .none && model.picked == nil)
        _ = model.key(.down, group: "lanes", in: rect)
        #expect(model.active == "s2")
        #expect(model.key(.enter, group: "lanes", in: rect) == .selected("s2"))
    }
    @Test func shrinkingBusyJournalClampsItsScrollAndKeepsRowsVisible() {
        var model = fixture()
        model.setBusy(true, at: 0)
        model.setView(.journal, at: 0)
        model.prepare(width: 800, at: 0, visible: true, reducedMotion: true)
        let rect = Rect(0, 0, 800, model.height(at: 0))
        _ = model.key(.end, group: "journal", in: rect)
        #expect(model.journalScroll > 250)
        model.setBusy(false, at: 1)
        let rows = model.journalRows(),
            maximum = max(0, (rows.last.map { $0.y + $0.height } ?? 0) - 250)
        #expect(model.journalScroll <= maximum)
        #expect(
            rows.contains {
                $0.tag != nil && $0.y + $0.height > model.journalScroll
                    && $0.y < model.journalScroll + 250
            })
    }
    @Test func settledCardHeightContainsEveryTrailingProseLineAndWrappedLegend() {
        for width in [320.0, 640, 1000] {
            for view in UITagsOverTime.View.allCases {
                var model = fixture()
                model.setView(view, at: 0)
                model.prepare(width: width, at: 0, visible: true, reducedMotion: true)
                let bounds = Rect(0, 0, width, model.height(at: 0))
                var list = DrawingList<ControlAction>(width: width, height: bounds.height)
                model.draw(id: "tags", in: bounds, into: &list)
                for command in list.commands {
                    if case .text(let r, _, _, _, _) = command {
                        #expect(r.y + r.height <= bounds.height + 0.01)
                    }
                }
            }
        }
    }
    @Test func firstSeriesArrowLandsOnTheFirstMinute() {
        var model = fixture()
        model.prepare(width: 800, at: 0, visible: true, reducedMotion: true)
        _ = model.key(.right, group: "series", in: Rect(0, 0, 800, 1000))
        #expect(model.crosshair == 0)
        _ = model.key(.right, group: "series", in: Rect(0, 0, 800, 1000))
        #expect(model.crosshair == 1)
        _ = model.key(.end, group: "series", in: Rect(0, 0, 800, 1000))
        #expect(model.crosshair == 510)
    }
    @Test func sourceFixturesPreserveSeededDetailsAndMinuteSampleCount() {
        let light = UITagsDay.example(timeZone: utc),
            busy = UITagsDay.example(busy: true, timeZone: utc)
        #expect(light.tags.count == 16 && light.points.count == 511 && busy.points.count == 511)
        #expect(light.end - light.start == 510 * 60)
        #expect(light.tags.first { $0.id == "l-1" }?.detail == "250 ml")
        let lunchDuration = light.tags.first { $0.id == "l-5" }?.end.map {
            $0 - (light.start + 210 * 60)
        }
        #expect(lunchDuration == 2100.0)
        #expect(busy.tags.count == 64)
        #expect(busy.tags.first { $0.id == "b-1" }?.detail == "330 ml")
        #expect(busy.tags.first { $0.id == "b-2" }?.detail == "150 ml")
        #expect(busy.tags.first { $0.id == "b-3" }?.detail == "330 ml")
        #expect(light.points.map(\.value) == UITagsDay.example(timeZone: utc).points.map(\.value))
        #expect(light.points.last!.value < busy.points.last!.value)
    }
    @Test func postureStatesFillDayWithoutHolesAndUseStableSourceIDs() {
        for day in [UITagsDay.example(timeZone: utc), UITagsDay.example(busy: true, timeZone: utc)]
        {
            #expect(day.states.first?.at == day.start && day.states.last?.end == day.end)
            for i in 1..<day.states.count { #expect(day.states[i - 1].end == day.states[i].at) }
            #expect(day.states.reduce(0) { $0 + ($1.end! - $1.at) } == 510 * 60)
            #expect(day.states.first?.id.hasSuffix("-g0") == true)
        }
    }
    @Test func autoFallbackReservesSamePlotAndExplicitStacksRetainFoldedIDs() {
        let tags = (0..<7).map {
            UITimeTag("t\($0)", at: Double($0) * 60, kind: "water", label: "Water")
        }
        let wide = UITimeTags.layout(tags, start: 0, end: 600, width: 800),
            narrow = UITimeTags.layout(tags, start: 0, end: 600, width: 30)
        #expect(wide.style == .pins && narrow.style == .rollup)
        let folded = UITimeTags.layout(tags, start: 0, end: 600, width: 30, style: .pins)
        #expect(folded.hidden > 0 && folded.rows <= 3)
        let represented = folded.points.filter { !$0.hidden }.flatMap { [$0.tag.id] + $0.more }
        #expect(Set(represented) == Set(tags.map(\.id)) && represented.count == tags.count)
        var model = fixture()
        model.prepare(width: 800, at: 0, visible: true, reducedMotion: true)
        let light = model.geometry(in: Rect(0, 0, 800, 1000)).plot
        model.setBusy(true, at: 1)
        model.setWidth(35, at: 1)
        let dense = model.geometry(in: Rect(0, 0, 800, 1000)).plot
        #expect(light.y == dense.y && light.height == dense.height)
    }
    @Test func rollupsUseClockBinsAndConserveKindsBeyondThreeRows() {
        let tags = (0..<8).map {
            UITimeTag("\($0)", at: 14 * 3600 + Double($0), kind: "k\($0)", label: "Tag")
        }
        let value = UITimeTags.layout(
            tags, start: 9 * 3600, end: 17.5 * 3600, width: 500, style: .rollup)
        #expect(value.rows == 3 && value.bins.last?.kind == "*")
        #expect(value.bins.flatMap(\.ids).count == tags.count)
        #expect(value.bins.allSatisfy { $0.from <= 14 * 3600 && $0.to > 14 * 3600 })
    }
    @Test func closestPairMergingRetainsWeightedCentersAndShortRibbonRuns() {
        let tags = [
            UITimeTag("a", at: 0, kind: "a", label: "A"),
            UITimeTag("b", at: 1, kind: "a", label: "B"),
            UITimeTag("c", at: 2, kind: "a", label: "C"),
        ]
        let merged = UITimeTags.clusters(tags, start: 0, end: 100, width: 100)
        #expect(merged.count == 1 && merged[0].tags.count == 3 && merged[0].x == 1)
        let states = [
            UITimeTag("s1", at: 0, end: 1, kind: "a", label: "A"),
            UITimeTag("s2", at: 1, end: 2, kind: "b", label: "B"),
            UITimeTag("s3", at: 2, end: 100, kind: "c", label: "C"),
        ]
        let ribbon = UITimeTags.ribbon(states, start: 0, end: 100, width: 100)
        #expect(
            ribbon.count == 2 && ribbon[0].mixed && ribbon[0].width == 4
                && ribbon[0].tags.count == 2)
    }
    @Test func allViewsKeepSourceSwitchSemanticsAndJournalDeletionIsScopedToJournal() {
        var model = fixture()
        model.prepare(width: 800, at: 0, visible: true, reducedMotion: true)
        let tag = model.journalTags[0], all = model.day.tags.count
        _ = model.select(tag.id)
        #expect(!model.announcement.isEmpty)
        model.setView(.journal, at: 1)
        #expect(model.picked == nil)
        _ = model.delete(tag.id)
        #expect(!model.journalTags.contains { $0.id == tag.id } && model.day.tags.count == all)
        model.setView(.pins, at: 2)
        #expect(model.annotationTags().contains { $0.id == tag.id })
        model.setView(.journal, at: 3)
        #expect(!model.annotationTags().contains { $0.id == tag.id })
        #expect(model.undo() == .undone(tag.id))
        #expect(model.journalTags.contains { $0.id == tag.id })
        model.setView(.pins, at: 4)
        model.setLanes(false, at: 4)
        model.setView(.ribbon, at: 5)
        model.setLanes(true, at: 5)
        #expect(!model.lanes)
    }
    @Test func chartCoarseInputInspectsBeforeSelectingButLaneTapSelects() {
        var model = fixture()
        let id = model.journalTags[0].id
        #expect(
            model.action("chart.tag." + id, at: 0, coarse: true) == .none && model.active == id
                && model.picked == nil)
        #expect(model.action("chart.tag." + id, at: 1, coarse: true) == .selected(id))
        model.setView(.ribbon, at: 2)
        #expect(model.action("tag." + id, at: 2, coarse: true) == .none && model.picked == nil)
    }
    @Test func journalKeyboardFollowsLastRowWithoutMovingPageAndHoverGuardRejectsSyntheticMovement()
    {
        var model = fixture()
        model.prepare(width: 800, at: 0, visible: true, reducedMotion: true)
        model.setBusy(true, at: 0)
        model.setView(.journal, at: 0)
        let rect = Rect(0, 0, 800, 1000), last = model.journalTags.last!.id
        model.pointerMoved(x: 10, y: 10)
        model.activate(model.journalTags[0].id)
        _ = model.key(.end, group: "journal", in: rect)
        #expect(model.active == last && model.journalScroll > 0)
        model.hover(model.journalTags[0].id)
        #expect(model.active == last)
        model.pointerMoved(x: 11, y: 10)
        model.hover(model.journalTags[0].id)
        #expect(model.active == model.journalTags[0].id)
        _ = model.key(.escape, group: "journal", in: rect)
        #expect(model.active == nil)
    }
    @Test func glyphPositionAndHoverTransitionsRetargetFromDisplayedFrameAndSettle() {
        var motion = UITagGlyphMotion()
        motion.prepare(["a": .init(x: 0, y: 0, scale: 1, halo: 0)], at: 0, snap: false)
        motion.prepare(["a": .init(x: 100, y: 50, scale: 1.18, halo: 1)], at: 1, snap: false)
        #expect(motion.isAnimating && motion.frame("a")?.x == 0)
        motion.prepare(["a": .init(x: 100, y: 50, scale: 1.18, halo: 1)], at: 1.075, snap: false)
        let mid = motion.frame("a")!
        #expect(mid.x > 0 && mid.x < 100 && mid.scale > 1 && mid.scale < 1.18)
        motion.prepare(["a": .init(x: 200, y: 10, scale: 1, halo: 0)], at: 1.075, snap: false)
        #expect(motion.frame("a") == mid)
        motion.prepare(["a": .init(x: 200, y: 10, scale: 1, halo: 0)], at: 1.4, snap: false)
        #expect(!motion.isAnimating && motion.frame("a") == .init(x: 200, y: 10, scale: 1, halo: 0))
        motion.prepare(["a": .init(x: 0, y: 0, scale: 1.18, halo: 1)], at: 2, snap: true)
        #expect(!motion.isAnimating && motion.frame("a")?.halo == 1)
    }
    @Test func coarseJournalRowsKeepFortyPointVisualAndFortyFourPointCatchArea() {
        var model = fixture()
        model.setView(.journal, at: 0)
        model.prepare(width: 800, at: 0, visible: true, reducedMotion: true, coarse: true)
        #expect(model.journalRows().filter { $0.tag != nil }.allSatisfy { $0.height == 40 })
        let bounds = Rect(0, 0, 800, model.height(at: 0))
        var list = DrawingList<ControlAction>(width: 800, height: bounds.height)
        model.draw(id: "tags", in: bounds, coarse: true, into: &list)
        let buttons = list.hits.filter {
            $0.value.contains(".edit.") || $0.value.contains(".delete.")
        }
        #expect(buttons.contains { $0.rect.width == 44 && $0.rect.height == 44 })
    }
    @Test func finiteMotionSettlesOffscreenAndReducedMotionDoesNotReplay() {
        var model = fixture()
        model.prepare(width: 800, at: 0, visible: true, reducedMotion: false)
        #expect(model.isAnimating)
        model.prepare(width: 800, at: 20, visible: true, reducedMotion: false)
        #expect(!model.isAnimating)
        model.setView(.rug, at: 20)
        #expect(model.isAnimating)
        model.prepare(width: 800, at: 20.1, visible: false, reducedMotion: false)
        #expect(!model.isAnimating && model.nextDeadline == nil)
        model.prepare(width: 800, at: 21, visible: true, reducedMotion: true)
        #expect(!model.isAnimating)
        model.prepare(width: 800, at: 22, visible: true, reducedMotion: false)
        #expect(!model.isAnimating)
    }
    @Test func journalResponsiveBreakpointAndDrawHaveBoundedHitsBalancedClipsAndAllEightViews() {
        for width in [35.0, 320, 639, 640, 1000] {
            for view in UITagsOverTime.View.allCases {
                var model = fixture()
                model.setView(view, at: 0)
                model.prepare(width: width, at: 0, visible: true, reducedMotion: true)
                let bounds = Rect(10, 20, width, model.height(at: 0)),
                    g = model.geometry(in: bounds)
                if view == .journal {
                    #expect(width < 640 ? g.journal.y > g.chart.y : g.journal.x > g.chart.x)
                }
                var list = DrawingList<ControlAction>(width: width, height: bounds.height)
                model.draw(id: "tags", in: bounds, coarse: true, into: &list)
                #expect(list.hits.allSatisfy { bounds.contains($0.rect) })
                #expect(list.hits.filter { $0.accessibilityRole == .tab }.count == 8)
                var clips = 0
                for command in list.commands {
                    if case .clip = command { clips += 1 }
                    if case .unclip = command { clips -= 1 }
                    #expect(clips >= 0)
                }
                #expect(clips == 0)
            }
        }
    }
}
