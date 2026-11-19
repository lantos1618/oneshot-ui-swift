import Testing
import OneShotUI

struct WorkflowMachinesStripTests {
    private func prepare(
        _ state: inout UIWorkflowMachinesState, width: Double = 390, viewport: Rect? = nil
    ) -> Rect {
        let body = Rect(10, 20, width, state.recommendedHeight(width: width))
        state.prepare(
            in: body, viewport: viewport ?? Rect(0, 0, 1200, 1500), at: 0, reducedMotion: true,
            id: "strips")
        return body
    }
    private func draw(_ state: UIWorkflowMachinesState) -> DrawingList<ControlAction> {
        var list = DrawingList<ControlAction>(width: 1200, height: 1500)
        state.draw(into: &list)
        return list
    }
    @Test func allSixSourceWorkflowsAreReachableThroughTheNarrowPickerAndSelectionReveals() throws {
        var state = try UIWorkflowMachinesState(
            graph: UIWorkflowMachinesExamples.agentWorkflows, order: [],
            options: .init(maxJobs: 0, lap: (0, 0)))
        let body = prepare(&state), canvas = state.layout.width, revision = state.layoutRevision,
            height = state.recommendedHeight(width: 390)
        #expect(state.maximumPickerOffset > 0 && state.pickerHorizontalOffset == 0)
        for type in UIWorkflowMachinesExamples.agentWorkflows.ids {
            let value = "strips.machine." + type
            if !draw(state).hits.contains(where: { $0.value == value }) {
                let p = state.pickerViewport
                let transfer = state.scrollResult(
                    by: 13, horizontal: 10000, x: p.x + 2, y: p.y + 2, at: 0)
                #expect(transfer.remainderVertical == 13 && transfer.consumedVertical == 0)
            }
            let target = try #require(draw(state).hits.first { $0.value == value })
            #expect(
                target.rect.width > 0 && target.rect.height > 0
                    && state.pickerViewport.contains(target.rect))
            let selected = state.activate(value, at: 0)
            #expect(selected && state.selected == type)
            let revealed = try #require(draw(state).hits.first { $0.value == value })
            #expect(revealed.rect.width >= target.rect.width)
            #expect(
                state.layout.width == canvas && state.layoutRevision == revision
                    && state.recommendedHeight(width: 390) == height)
        }
        #expect(
            state.selected == "audit" && state.pickerHorizontalOffset == state.maximumPickerOffset)
        let fire = try #require(draw(state).hits.first { $0.value == "strips.fire" })
        #expect(fire.rect.y == body.y + 40 && state.chartViewport.y == body.y + 88)
        #expect(
            draw(state).hits.allSatisfy {
                $0.rect.width > 0 && $0.rect.height > 0 && body.contains($0.rect)
            })
    }
    @Test func pickerChartAndQueueWheelTransfersConserveBothAxesAndClampIndependently() throws {
        var state = try UIWorkflowMachinesState(
            graph: UIWorkflowMachinesExamples.agentWorkflows, order: [],
            options: .init(maxJobs: 0, lap: (0, 0), queueMax: 16))
        _ = prepare(&state)
        let p = state.pickerViewport
        #expect(state.scrollArea(x: p.x + 2, y: p.y + 2) == .picker)
        let first = state.scrollResult(by: 27, horizontal: 10000, x: p.x + 2, y: p.y + 2, at: 0)
        #expect(
            first.consumedHorizontal == state.maximumPickerOffset
                && first.remainderHorizontal + first.consumedHorizontal == 10000
                && first.remainderVertical == 27)
        #expect(state.horizontalOffset == 0 && state.queueHorizontalOffset == 0)
        let end = state.scrollResult(by: -4, horizontal: 19, x: p.x + 2, y: p.y + 2, at: 0)
        #expect(!end.handled && end.remainderHorizontal == 19 && end.remainderVertical == -4)
        let back = state.scrollResult(by: 3, horizontal: -10000, x: p.x + 2, y: p.y + 2, at: 0)
        #expect(
            state.pickerHorizontalOffset == 0
                && back.consumedHorizontal + back.remainderHorizontal == -10000
                && back.remainderVertical == 3)
        state.updateEngine { engine in
            for n in 0..<12 { engine.enqueue(event: "arbitrary.event.\(n)", from: "caller") }
        }
        _ = prepare(&state)
        let q = state.queueViewport
        #expect(state.maximumQueueOffset > 0 && state.scrollArea(x: q.x + 2, y: q.y + 2) == .queue)
        let queue = state.scrollResult(by: 37, horizontal: 10000, x: q.x + 2, y: q.y + 2, at: 0)
        #expect(
            queue.consumedHorizontal == state.maximumQueueOffset
                && queue.consumedHorizontal + queue.remainderHorizontal == 10000
                && queue.remainderVertical == 37)
        #expect(state.pickerHorizontalOffset == 0 && state.horizontalOffset == 0)
        let chart = state.chartViewport
        #expect(state.scrollArea(x: chart.x + 2, y: chart.y + 2) == .chart)
        let movedChart = state.scrollResult(
            by: 11, horizontal: 80, x: chart.x + 2, y: chart.y + 2, at: 0)
        #expect(
            movedChart.consumedHorizontal == 80 && state.horizontalOffset == 80
                && state.queueHorizontalOffset == state.maximumQueueOffset)
        let outside = state.scrollResult(by: 19, horizontal: 24, x: p.x - 2, y: p.y + 2, at: 0)
        #expect(
            !outside.handled && outside.remainderVertical == 19 && outside.remainderHorizontal == 24
        )
        let firstID = try #require(state.engine.queue.first?.id),
            lastID = try #require(state.engine.queue.last?.id)
        let revealedFirst = state.revealQueuedEvent(firstID, at: 0)
        #expect(revealedFirst && state.queueHorizontalOffset <= 42)
        let revealedLast = state.revealQueuedEvent(lastID, at: 0)
        #expect(revealedLast && state.queueHorizontalOffset == state.maximumQueueOffset)
        let lastBadge = try #require(
            draw(state).commands.compactMap {
                if case .centerText(let rect, "arbitrary.event.11", _, _, _) = $0 { return rect }
                return nil
            }.first)
        #expect(q.contains(lastBadge))
    }
    @Test
    func longCallerMachineSetRevealsInitialSelectionKeyboardAndActualFocusWithoutCouplingCopies()
        throws
    {
        let entries = (0..<32).map { n in
            UIWorkflowMachinesGraph.Machine(
                "m\(n)",
                .init(
                    name: "Caller machine \(n) with a long label", event: "caller.\(n)",
                    start: "work",
                    states: [
                        .init(
                            "work",
                            .init(
                                line: "caller", station: "Agent", label: "Work", work: 1,
                                next: .state("done")))
                    ]))
        }
        var state = try UIWorkflowMachinesState(
            graph: .init(entries), order: [], options: .init(lap: (0, 0)), defaultValue: "m31")
        _ = prepare(&state)
        let initialOffset = state.pickerHorizontalOffset
        #expect(initialOffset > 0 && initialOffset == state.maximumPickerOffset)
        #expect(draw(state).hits.contains { $0.value == "strips.machine.m31" })
        let copy = state
        state.focus("strips.machine.m0", at: 0)
        #expect(
            state.selected == "m31" && state.focusedID == "strips.machine.m0"
                && state.pickerHorizontalOffset == 0 && copy.pickerHorizontalOffset == initialOffset
        )
        let key = state.key("End", focused: "strips.machine.m0", at: 0)
        #expect(
            key && state.selected == "m31"
                && state.pickerHorizontalOffset == state.maximumPickerOffset)
        #expect(state.focusedID == "strips.machine.m0")
        _ = state.takeEffects()
        let selectedFirst = state.select("m0", at: 0)
        #expect(selectedFirst && state.pickerHorizontalOffset == 0)
        let p = state.pickerViewport
        _ = state.scrollResult(by: 0, horizontal: 10000, x: p.x + 2, y: p.y + 2, at: 0)
        let userOffset = state.pickerHorizontalOffset
        state.advance(at: 0)
        #expect(state.pickerHorizontalOffset == userOffset && userOffset > 0)
        let fire = try #require(draw(state).hits.first { $0.value == "strips.fire" })
        #expect(fire.rect.y == 60)
    }
    @Test func clippedAndZeroAreaStripsDoNotPublishInvalidTargetsOrCaptureWheel() throws {
        var state = try UIWorkflowMachinesState(
            graph: UIWorkflowMachinesExamples.agentWorkflows, order: [], options: .init(lap: (0, 0))
        )
        let body = prepare(&state), viewport = Rect(0, body.y + 88, 1200, 300)
        _ = prepare(&state, viewport: viewport)
        #expect(state.scrollArea(x: body.x + 2, y: body.y + 2) == nil)
        #expect(
            draw(state).hits.allSatisfy {
                $0.rect.width > 0 && $0.rect.height > 0 && viewport.contains($0.rect)
            })
        let unchanged = state.scrollResult(
            by: 5, horizontal: 100, x: body.x + 2, y: body.y + 2, at: 0)
        #expect(
            !unchanged.handled && unchanged.remainderVertical == 5
                && unchanged.remainderHorizontal == 100)
        let nonfinite = state.scrollResult(
            by: .nan, horizontal: .infinity, x: body.x, y: body.y, at: 0)
        #expect(nonfinite.remainderHorizontal.isFinite && nonfinite.remainderVertical.isFinite)
    }
}
