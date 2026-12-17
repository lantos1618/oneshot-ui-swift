import Foundation
import OneShotUI
import Testing

struct TraceWaterfallTests {
    @Test func sourceFixtureHasNestedSpansExactTotalsAndDelayedFailure() throws {
        var trace = UITraceWaterfall.example()
        #expect(trace.entries.count == 14 && trace.total == 22 && trace.annotations.count == 3)
        #expect(trace.slowestToolID == "g2")
        #expect(trace.entries.first(where: { $0.span.id == "ws1" })?.depth == 2)
        trace.replay(at: 10, reducedMotion: true)
        #expect(trace.finished && !trace.playing && trace.clock == 22 && trace.outcomeLabel == "Complete")
        #expect(abs(trace.statistics.cost - 0.22) < 0.000001)
        #expect(trace.statistics.tokens == 34_200 && trace.statistics.llmCalls == 3 && trace.statistics.toolCalls == 7)
        var failed = UITraceWaterfall.example(failure: true)
        #expect(failed.entries.count == 15)
        let span = try #require(failed.entries.first(where: { $0.span.id == "ws2" })?.span)
        failed.seek(to: 11, at: 0)
        #expect(failed.presentation(span).status == .running && failed.statistics.errors == 0)
        failed.seek(to: 12, at: 1)
        #expect(failed.presentation(span).status == .failed && failed.statistics.errors == 1)
        #expect(failed.rowSummary("ws2").contains("429 rate limited"))
        failed.seek(to: 22, at: 2)
        #expect(failed.outcomeLabel == "Completed with 1 error" && failed.statistics.toolCalls == 8)
    }
    @Test func hostClockPauseOffscreenReplayAndReducedMotionNeverCatchUpHiddenTime() {
        var trace = UITraceWaterfall.example()
        trace.speed = 2
        trace.replay(at: 100)
        trace.advance(at: 102)
        #expect(trace.clock == 4 && trace.playing)
        trace.pause(at: 103)
        #expect(trace.clock == 6 && !trace.playing)
        trace.advance(at: 150)
        #expect(trace.clock == 6)
        trace.resume(at: 150)
        trace.advance(at: 151)
        #expect(trace.clock == 8)
        trace.advance(at: 152, visible: false)
        trace.advance(at: 200, visible: true)
        #expect(trace.clock == 8)
        trace.advance(at: 201)
        #expect(trace.clock == 10)
        trace.advance(at: 202, reducedMotion: true)
        #expect(trace.clock == 22 && trace.finished && !trace.playing)
        trace.reset(at: 210)
        #expect(trace.clock == 0 && !trace.playing)
        trace.replay(at: 211)
        trace.advance(at: 212)
        #expect(trace.clock == 2)
        trace.speed = .nan
        #expect(trace.speed == 2)
        trace.speed = 100
        #expect(trace.speed == 4)
        trace.speed = -1
        #expect(trace.speed == 0.25)
        trace.advance(at: 200)
        #expect(trace.clock == 2)
        trace.pause(at: .nan)
        #expect(trace.playing)
    }
    @Test func treeCollapseRetainsSelectionAndAnimatedChildrenLosePointerTargets() {
        var trace = UITraceWaterfall.example()
        trace.select("q")
        let changed = trace.toggle("res")
        #expect(changed && trace.selected == "res")
        #expect(trace.visibleRows.count == 10 && trace.contentHeight() == 400)
        #expect(trace.contentHeight(progress: ["res": 0.5]) == 480)
        let reopened = trace.move(.right)
        #expect(reopened == "res" && !trace.closed.contains("res"))
        let child = trace.move(.right)
        #expect(child == "ws1")
        let parent = trace.move(.left)
        #expect(parent == "res")
        trace.select(nil)
        let first = trace.move(.down)
        #expect(first == "orc")
        let last = trace.move(.end)
        #expect(last == "wp")
        var list = DrawingList<ControlAction>(width: 1_000, height: 840)
        trace.draw(id: "trace", in: Rect(0, 0, 1_000, 840), progress: ["res": 0.5], into: &list)
        #expect(!list.hits.contains { $0.value == "trace.row.ws1" })
        #expect(list.hits.contains { $0.value == "trace.toggle.res" })
        #expect(list.hits.filter { $0.value.hasPrefix("trace.row.") }.allSatisfy { $0.rect.height == 40 })
    }
    @Test func timelineHorizontalAndVerticalRevealKeepPinnedNamesAndVisibleSelection() throws {
        var trace = UITraceWaterfall.example()
        trace.seek(to: 22, at: 0)
        trace.select("wp")
        let bounds = Rect(20, 30, 294, 620)
        let base = trace.layout(in: bounds)
        let scroll = trace.revealSelected(in: bounds, scroll: 0)
        let horizontal = trace.revealSelectedHorizontal(in: bounds, horizontal: 0)
        let shown = trace.layout(in: bounds, scroll: scroll, horizontal: horizontal)
        #expect(base.labelWidth == 168 && base.contentWidth + base.labelWidth == 560)
        #expect(base.horizontalMaximum > 0 && base.verticalMaximum > 0)
        #expect(scroll == base.verticalMaximum && horizontal > 0)
        let last = try #require(shown.rows.first(where: { trace.entries[$0.index].span.id == "wp" }))
        #expect(shown.rowsViewport.contains(last.box))
        #expect(
            last.bar.x >= shown.laneViewport.x
                && last.bar.x + last.bar.width <= shown.laneViewport.x + shown.laneViewport.width + 0.000001)
        #expect(last.label.x == bounds.x && last.label.width == 168)
        #expect(trace.index(atX: last.box.x + 20, y: last.box.y + 20, layout: shown) == "wp")
        #expect(trace.index(atX: bounds.x, y: bounds.y, layout: shown) == nil)
    }
    @Test func liveOpenSpansExpandAxisAndFinishAtReportedOutcome() throws {
        var trace = try UITraceWaterfall(
            spans: [
                .init("run", "Run", kind: .agent, start: 0, duration: 4, open: true),
                .init(
                    "call", "Model", parent: "run", kind: .llm, start: 1, duration: 3, cost: 0.1, tokens: 100,
                    open: true),
            ], total: 4, live: true)
        trace.advance(at: 0)
        trace.advance(at: 5)
        #expect(trace.clock == 5 && trace.total >= 6.25 && !trace.finished && trace.playing)
        #expect(trace.presentation(trace.entries[1].span).status == .running)
        trace.finish(at: 6, outcome: .failed)
        #expect(trace.finished && !trace.playing && !trace.isLive && trace.clock == 6 && trace.outcomeLabel == "Failed")
        #expect(trace.entries.allSatisfy { !$0.span.open })
        #expect(trace.entries[1].span.duration == 5)
    }
    @Test func historyCountsFailedSpansSeparatelyFromCancellations() throws {
        for (count, label) in ["No failures", "1 failed span", "2 failed spans"].enumerated() {
            var spans = [UITraceSpan("stop", "Stopped", start: 0, duration: 1, cancelled: true)]
            for index in 0..<count {
                spans.append(.init("fail\(index)", "Call", start: 0, duration: 1, error: "Failed"))
            }
            var trace = try UITraceWaterfall(spans: spans, outcome: .history)
            #expect(trace.outcomeLabel == "Live")
            trace.seek(to: 1, at: 0)
            #expect(trace.finished && trace.outcomeLabel == label)
        }
    }
    @Test func hiddenStatisticsReclaimTheirHeightOnNarrowAndWideLayouts() {
        for width in [444.0, 1000.0] {
            var trace = UITraceWaterfall.example()
            let height = trace.expandedHeight(width: width)
            let full = trace.layout(in: Rect(0, 0, width, height))
            #expect(full.statsRect.height > 0)
            trace.showsStatistics = false
            let compactHeight = trace.expandedHeight(width: width)
            let compact = trace.layout(in: Rect(0, 0, width, compactHeight))
            #expect(compactHeight == height - full.statsRect.height)
            #expect(compact.statsRect.height == 0 && compact.axisRect.y == full.statsRect.y)
            #expect(compact.rowsViewport.height == full.rowsViewport.height && compact.verticalMaximum == 0)
            #expect(compact.events.count == full.events.count && compact.rows.count == full.rows.count)
        }
    }
    @Test func hidingStatisticsAndSelectionDetailPreservesSelection() throws {
        var trace = try UITraceWaterfall(
            spans: [.init("call", "Call", start: 0, duration: 1)],
            annotations: [.init("event", "Event", at: 0.5, detail: "Selected event")])
        trace.selectAnnotation("event")
        func labels() -> [String] {
            var list = DrawingList<ControlAction>(width: 800, height: 400)
            trace.draw(id: "trace", in: Rect(0, 0, 800, 400), into: &list)
            return list.commands.compactMap {
                if case .text(_, let text, _, _, _) = $0 { return text }
                return nil
            }
        }
        let full = labels()
        #expect(full.contains("Duration") && full.contains("Selected event"))
        trace.showsStatistics = false
        trace.showsSelectionDetail = false
        let compact = labels()
        #expect(!compact.contains("Duration") && !compact.contains("Selected event"))
        #expect(trace.selectedAnnotation == "event" && trace.summary.contains("Selected event"))
    }
    @Test func cancellationIsCountedApartAndRootCostOverridesOnlyAtCompletion() throws {
        var trace = try UITraceWaterfall(
            spans: [
                .init("run", "Run", kind: .agent, start: 0, duration: 10, cost: 2),
                .init(
                    "call", "Stopped", parent: "run", kind: .llm, start: 0, duration: 5, cost: 0.5, tokens: 100,
                    cancelled: true),
            ], total: 10, outcome: .cancelled)
        trace.seek(to: 2.5, at: 0)
        #expect(trace.statistics.tokens == 50 && trace.statistics.cost == 0.25 && trace.statistics.cancelled == 0)
        trace.seek(to: 5, at: 1)
        #expect(
            trace.statistics.tokens == 100 && trace.statistics.cost == 0.5 && trace.statistics.cancelled == 1
                && trace.statistics.errors == 0)
        trace.seek(to: 10, at: 2)
        #expect(trace.statistics.cost == 2 && trace.outcomeLabel == "Cancelled")
    }
    @Test func annotationsCrowdToDotsKeepOriginalIdentityAndAllowGroupedInspection() throws {
        let events = (0..<12).map {
            UITraceAnnotation(
                "event\($0)", "Deploy \($0)", at: 10 + Double($0) * 0.05, detail: "Details \($0)", ink: .warning)
        }
        var trace = try UITraceWaterfall(spans: UITraceWaterfall.example().spans, total: 22, annotations: events)
        let layout = trace.layout(in: Rect(0, 0, 444, 620))
        #expect(layout.events.count == 12 && layout.events.contains { !$0.flag })
        #expect(layout.events.allSatisfy { layout.annotationRect.contains($0.rect) })
        let first = trace.moveAnnotation(.right)
        #expect(first == "event0")
        let last = trace.moveAnnotation(.end)
        #expect(last == "event11" && trace.selected == nil)
        #expect(trace.summary.contains("Deploy 11") && trace.summary.contains("Details 11"))
    }
    @Test func drawingClipsTargetsAndExposesOneRowsGroupPlusOneEventsGroup() {
        var trace = UITraceWaterfall.example(failure: true)
        trace.seek(to: 22, at: 0)
        for width in [294.0, 444.0, 1_000.0] {
            let bounds = Rect(20, 30, width, 620)
            let scroll = trace.layout(in: bounds).verticalMaximum
            var list = DrawingList<ControlAction>(width: width + 40, height: 700)
            trace.draw(
                id: "trace.waterfall", in: bounds, at: 1, scroll: scroll, focused: "trace.waterfall.rows",
                reducedMotion: true, into: &list)
            #expect(list.hits.allSatisfy { bounds.contains($0.rect) })
            #expect(
                list.hits.filter { $0.accessibility.hidden != true }.map(\.value) == [
                    "trace.waterfall.rows", "trace.waterfall.events",
                ])
            #expect(
                list.hits.filter { $0.value.contains(".row.") }.allSatisfy {
                    $0.accessibility.hidden == true && $0.rect.height == 40
                })
            #expect(list.commands.count < 1_600)
        }
    }
    @Test func malformedSpansHierarchyAndEventsAreRejectedWithoutInventingTiming() {
        let good = UITraceSpan("a", "A", start: 0, duration: 1)
        #expect(throws: UITraceError.self) { try UITraceWaterfall(spans: [good, good]) }
        #expect(throws: UITraceError.self) {
            try UITraceWaterfall(spans: [.init("x", "X", parent: "missing", start: 0, duration: 1)])
        }
        #expect(throws: UITraceError.self) {
            try UITraceWaterfall(spans: [
                .init("x", "X", parent: "y", start: 0, duration: 1),
                .init("y", "Y", parent: "x", start: 0, duration: 1),
            ])
        }
        #expect(throws: UITraceError.self) { try UITraceWaterfall(spans: [.init("x", "X", start: .nan, duration: 1)]) }
        #expect(throws: UITraceError.self) { try UITraceWaterfall(spans: [.init("x", "X", start: 0, duration: 0)]) }
        #expect(throws: UITraceError.self) {
            try UITraceWaterfall(spans: [.init("x", "X", start: 0, duration: 1, cost: -1)])
        }
        #expect(throws: UITraceError.self) { try UITraceWaterfall(spans: [good], total: 0.5) }
        #expect(throws: UITraceError.self) {
            try UITraceWaterfall(spans: [good], annotations: [.init("e", "E", at: .infinity)])
        }
        #expect(throws: UITraceError.self) {
            try UITraceWaterfall(spans: [good], annotations: [.init("e", "E", at: 0), .init("e", "Other", at: 0.5)])
        }
    }
}
