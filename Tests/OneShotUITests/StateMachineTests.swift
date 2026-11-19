import Testing
import OneShotUI

struct StateMachineTests {
    @Test func reviewGuardsDriveRevisionThenCompletionAndActionsRunOnce() {
        var machine = UIStateMachine<UIReviewContext>.reviewExample()
        #expect(machine.availableEvents == ["Begin"])
        do {
            let accepted = machine.send("Check", at: 0)
            #expect(!accepted)
        }
        do {
            let accepted = machine.send("Begin", at: 0)
            #expect(accepted)
        }
        do {
            let accepted = machine.send("Submit", at: 1)
            #expect(accepted)
        }
        #expect(machine.context.attempts == 1)
        do {
            let accepted = machine.send("Check", at: 2)
            #expect(accepted)
        }
        #expect(machine.current == "draft")
        #expect(machine.trace.last?.transition == "revise")
        do {
            let accepted = machine.send("Submit", at: 3)
            #expect(accepted)
        }
        do {
            let accepted = machine.send("Check", at: 4)
            #expect(accepted)
        }
        #expect(machine.context.attempts == 2 && machine.isFinal)
        #expect(machine.availableEvents.isEmpty)
        do {
            let accepted = machine.send("Pause", at: 5)
            #expect(!accepted)
        }
        #expect(machine.trace.count == 5)
        machine.reset(at: 6)
        #expect(machine.current == "start" && machine.context.attempts == 0)
        #expect(machine.trace.isEmpty && machine.history.isEmpty)
    }
    @Test func parentEventsRestoreShallowHistoryAndRejectBackwardsTime() {
        var machine = UIStateMachine<UIReviewContext>.reviewExample()
        do {
            let accepted = machine.send("Begin", at: 0)
            #expect(accepted)
        }
        do {
            let accepted = machine.send("Submit", at: 1)
            #expect(accepted)
        }
        do {
            let accepted = machine.send("Pause", at: 2)
            #expect(accepted)
        }
        #expect(machine.current == "paused" && machine.history["working"] == "review")
        do {
            let accepted = machine.send("Resume", at: 1.5)
            #expect(!accepted)
        }
        do {
            let accepted = machine.send("Resume", at: 3)
            #expect(accepted)
        }
        #expect(machine.current == "review" && machine.context.attempts == 1)
        do {
            let accepted = machine.send("Check", at: 4)
            #expect(accepted)
        }
        do {
            let accepted = machine.send("Pause", at: 5)
            #expect(accepted)
        }
        do {
            let accepted = machine.send("Resume", at: 6)
            #expect(accepted)
        }
        #expect(machine.current == "draft")
    }
    @Test func initialCompositeAndDefaultHistoryResolveToLeaf() throws {
        let nodes: [UIStateNode] = [
            .init("group", "Group", box: Rect(0, 0, 100, 100), kind: .composite, initialChild: "a"),
            .init("a", "A", box: Rect(10, 20, 30, 20), parent: "group"),
            .init("outside", "Outside", box: Rect(120, 0, 50, 30)),
        ]
        var machine = try UIStateMachine(
            states: nodes,
            transitions: [
                UIStateTransition<Int>(
                    "resume", event: "Resume", from: "outside", to: .history(of: "group"))
            ], initial: "outside", context: 0)
        do {
            let accepted = machine.send("Resume", at: 0)
            #expect(accepted)
        }
        #expect(machine.current == "a")
        let initial = try UIStateMachine<Int>(
            states: nodes, transitions: [], initial: "group", context: 0)
        #expect(initial.current == "a")
    }
    @Test func leafTransitionPrecedesParentAndGuardUsesOldContext() throws {
        let nodes: [UIStateNode] = [
            .init("group", "Group", box: Rect(0, 0, 100, 100), kind: .composite, initialChild: "a"),
            .init("a", "A", box: Rect(10, 20, 30, 20), parent: "group"),
            .init("b", "B", box: Rect(120, 0, 50, 30)),
        ]
        let transitions: [UIStateTransition<Int>] = [
            .init("parent", event: "Go", from: "group", to: .state("b"), action: { $0 += 100 }),
            .init(
                "leaf", event: "Go", from: "a", to: .state("a"), condition: { $0 == 0 },
                action: { $0 += 1 }),
        ]
        var machine = try UIStateMachine(
            states: nodes, transitions: transitions, initial: "group", context: 0)
        do {
            let accepted = machine.send("Go", at: 0)
            #expect(accepted)
        }
        #expect(machine.current == "a" && machine.context == 1)
        do {
            let accepted = machine.send("Go", at: 1)
            #expect(accepted)
        }
        #expect(machine.current == "b" && machine.context == 101)
    }
    @Test func rejectsInvalidDefinitionsWithoutTrapping() {
        let a = UIStateNode("a", "A", box: Rect(0, 0, 20, 20))
        #expect(throws: UIStateMachineError.duplicateState("a")) {
            try UIStateMachine<Int>(states: [a, a], transitions: [], initial: "a", context: 0)
        }
        let final = UIStateNode("done", "Done", box: Rect(0, 0, 20, 20), kind: .final)
        #expect(throws: UIStateMachineError.finalHasTransitions("done")) {
            try UIStateMachine<Int>(
                states: [final],
                transitions: [.init("loop", event: "Loop", from: "done", to: .state("done"))],
                initial: "done", context: 0)
        }
        #expect(throws: UIStateMachineError.invalidComposite("a")) {
            try UIStateMachine<Int>(
                states: [a],
                transitions: [.init("history", event: "Resume", from: "a", to: .history(of: "a"))],
                initial: "a", context: 0)
        }
    }
    @Test func explicitTimeDrivesTravelAndReducedMotionSettlesPresentation() {
        var machine = UIStateMachine<UIReviewContext>.reviewExample()
        do {
            let accepted = machine.send("Begin", at: 10)
            #expect(accepted)
        }
        let entry = machine.trace[0]
        #expect(machine.transitionProgress(entry, at: 10) == 0)
        #expect(abs(machine.transitionProgress(entry, at: 10.325) - 0.5) < 0.0001)
        #expect(machine.transitionProgress(entry, at: 11) == 1)
        #expect(machine.transitionProgress(entry, at: 10, reducedMotion: true) == 1)
        #expect(machine.isAnimating(at: 10.2))
        #expect(!machine.isAnimating(at: 10.2, reducedMotion: true))
        #expect(!machine.isAnimating(at: 11))
        let path = [UIStatePoint(0, 0), UIStatePoint(10, 0), UIStatePoint(10, 30)]
        #expect(UIStateDiagram.point(on: path, progress: 0.5) == UIStatePoint(10, 10))
    }
    @Test func renderingProducesNativeArrowsLiveTokenAndAccessibleState() {
        var machine = UIStateMachine<UIReviewContext>.reviewExample()
        do {
            let accepted = machine.send("Begin", at: 1)
            #expect(accepted)
        }
        var animated = DrawingList<ControlAction>(width: 300, height: 220)
        UIStateDiagram.draw(
            machine, id: "machine", in: Rect(0, 0, 300, 220), at: 1.2, into: &animated)
        #expect(animated.hits.count == 1)
        #expect(animated.hits[0].accessibilityRole == .group)
        #expect(animated.hits[0].accessibilityLabel?.contains("Draft") == true)
        let arrows = animated.commands.filter {
            if case .triangle = $0 { return true }
            return false
        }
        #expect(arrows.count == machine.transitions.count)
        var reduced = DrawingList<ControlAction>(width: 300, height: 220)
        UIStateDiagram.draw(
            machine, id: "machine", in: Rect(0, 0, 300, 220), at: 1.2, reducedMotion: true,
            into: &reduced)
        let ellipseCount: (DrawingList<ControlAction>) -> Int = {
            $0.commands.filter {
                if case .ellipse = $0 { return true }
                return false
            }.count
        }
        #expect(ellipseCount(animated) == ellipseCount(reduced) + 2)
        #expect(machine.current == "draft")
    }
    @Test func traceIsBoundedAndNonfiniteTimeCannotMutateState() throws {
        let node = UIStateNode("a", "A", box: Rect(0, 0, 20, 20))
        var machine = try UIStateMachine(
            states: [node],
            transitions: [
                UIStateTransition<Int>(
                    "loop", event: "Go", from: "a", to: .state("a"), action: { $0 += 1 })
            ], initial: "a", context: 0)
        do {
            let accepted = machine.send("Go", at: .nan)
            #expect(!accepted)
        }
        for i in 0..<100 {
            let accepted = machine.send("Go", at: Double(i))
            #expect(accepted)
        }
        #expect(machine.trace.count == 64 && machine.context == 100)
        #expect(machine.trace.first?.sequence == 37)
    }
}
