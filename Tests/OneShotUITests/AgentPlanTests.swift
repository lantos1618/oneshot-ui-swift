import Testing
import OneShotUI

struct AgentPlanTests {
    @Test func controlledPlanCountsOnlyDoneAndPlainStringsRemainPending() {
        let strings = UIAgentPlan(["Read", "Write"])
        #expect(strings.steps.allSatisfy { $0.status == .pending })
        #expect(strings.completedCount == 0 && strings.progress == 0)
        var plan = UIAgentPlan(steps: [
            .init("Read", status: .done), .init("Write", status: .active),
            .init("Review", status: .failed),
        ])
        #expect(plan.completedCount == 1 && abs(plan.progress - 1.0 / 3) < 0.000001)
        #expect(plan.hasActiveStep)
        #expect(plan.summary.contains("Review, failed"))
        plan.steps[1].status = .done
        #expect(plan.completedCount == 2 && !plan.hasActiveStep)
        #expect(UIAgentPlan([]).progress == 0)
    }

    @Test func showcaseOpensMidwayAndAdvancesAtTheAuthoredStepDurations() {
        var demo = UIAgentPlanDemo()
        #expect(demo.current == 2 && demo.plan.completedCount == 2)
        #expect(demo.statusText == "Step 3 of 4: compare findings…")
        #expect(demo.nextDeadline == nil)
        let firstVisibleFrameChanged = demo.advance(at: 10, visible: true)
        #expect(!firstVisibleFrameChanged)
        #expect(demo.nextDeadline == 11.4)
        let earlyFrameChanged = demo.advance(at: 11.3, visible: true)
        let firstDeadlineChanged = demo.advance(at: 11.4, visible: true)
        #expect(!earlyFrameChanged && firstDeadlineChanged)
        #expect(demo.current == 3 && demo.nextDeadline == 13.3)
        let finalDeadlineChanged = demo.advance(at: 13.3, visible: true)
        #expect(finalDeadlineChanged)
        #expect(demo.isFinished && demo.nextDeadline == nil)
        #expect(demo.statusText == "Done · summary ready")
    }

    @Test func hiddenIntervalsRestartTheCurrentTimeoutAndDelayedFramesNeverCatchUp() {
        var demo = UIAgentPlanDemo()
        let initialFrameChanged = demo.advance(at: 0, visible: true)
        let hiddenFrameChanged = demo.advance(at: 1, visible: false)
        #expect(!initialFrameChanged && !hiddenFrameChanged)
        #expect(demo.current == 2 && demo.nextDeadline == nil)
        let returnedFrameChanged = demo.advance(at: 100, visible: true)
        #expect(!returnedFrameChanged)
        #expect(demo.nextDeadline == 101.4)
        let delayedFrameChanged = demo.advance(at: 200, visible: true)
        #expect(delayedFrameChanged)
        #expect(demo.current == 3 && demo.nextDeadline == 201.9)
        let backwardFrameChanged = demo.advance(at: 199, visible: true)
        let invalidFrameChanged = demo.advance(at: .nan, visible: false)
        #expect(!backwardFrameChanged && !invalidFrameChanged)
        #expect(demo.current == 3)
    }

    @Test func replayCancelsPendingProgressAndReducedMotionStillUsesLogicalDeadlines() {
        var demo = UIAgentPlanDemo()
        _ = demo.advance(at: 0, visible: true)
        demo.replay(at: 1)
        #expect(demo.current == 0 && demo.nextDeadline == 2.4)
        #expect(!demo.isAnimating(reducedMotion: true))
        let earlyFrameChanged = demo.advance(at: 2.3, visible: true)
        let deadlineFrameChanged = demo.advance(at: 2.4, visible: true)
        #expect(!earlyFrameChanged && deadlineFrameChanged)
        _ = demo.advance(at: 3, visible: false)
        demo.replay(at: 4)
        #expect(demo.current == 0 && demo.nextDeadline == nil)
        _ = demo.advance(at: 10, visible: true)
        #expect(demo.nextDeadline == 11.4)
    }

    @Test func wrappedLabelsAreMeasuredAndDrawingUsesStaticReadoutSemantics() {
        let label =
            "Read every character of a long plan step, including café 👩🏽‍💻 and the complete final words."
        let plan = UIAgentPlan(steps: [
            .init(label, status: .active), .init("Review", status: .failed),
        ])
        let narrow = plan.layout(in: Rect(10, 20, 180, 300)),
            wide = plan.layout(in: Rect(10, 20, 600, 300))
        #expect(narrow.bounds.height > wide.bounds.height)
        #expect(narrow.rows[0].lines.count > 1)
        #expect(narrow.rows[0].lines.last?.contains("words.") == true)
        var list = DrawingList<ControlAction>(width: 200, height: 400)
        plan.draw(id: "plan", in: Rect(10, 20, 180, 300), at: 1, reducedMotion: true, into: &list)
        #expect(list.hits.count == 1 && list.hits[0].accessibilityRole == .staticText)
        #expect(list.hits[0].accessibilityLabel?.contains(label) == true)
        #expect(
            !list.commands.contains {
                if case .rotatedIcon = $0 { return true }
                return false
            })
        #expect(
            list.commands.contains {
                if case .icon(_, .warning, _) = $0 { return true }
                return false
            })
    }
}
