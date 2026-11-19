import Testing
import OneShotUI

struct SubscriptionDiagramTests {
    @Test func literalFixtureContainsCompositePseudostatesAndAllSourceEdges() {
        let model = UIStateMachine<UISubscriptionContext>.subscriptionExample()
        #expect(model.states.count == 10 && model.transitions.count == 13)
        #expect(model.current == "init" && model.availableEvents == ["signup"])
        #expect(model.node("active")?.box == Rect(258, 40, 384, 252))
        #expect(model.node("active")?.initialChild == "paying")
        #expect(model.node("pastdue")?.parent == "active")
        #expect(model.states.filter { $0.kind == .final }.count == 2)
        #expect(UISubscriptionDiagram.historyPoint == UIStatePoint(282, 262))
        #expect(UISubscriptionDiagram.edges[8].label == "3rd failure [retries = 3] / cancel")
        #expect(UISubscriptionDiagram.edges[12].event == "after 30 days")
        #expect(UISubscriptionDiagram.edges[12].label == "30 days")
    }

    @Test func trialExtensionArchiveAndResetRetainSourceLifecycle() {
        var model = UIStateMachine<UISubscriptionContext>.subscriptionExample()
        for (i, event) in ["signup", "trial ends", "extend", "trial ends", "archive"].enumerated() {
            let accepted = model.send(event, at: Double(i))
            #expect(accepted)
        }
        #expect(model.current == "end2" && model.isFinal && model.availableEvents.isEmpty)
        let rejected = model.send("extend", at: 8)
        #expect(!rejected)
        #expect(model.trace[1].guardLabel == "no card")
        model.reset(at: 10)
        #expect(model.current == "init" && model.trace.isEmpty && model.history.isEmpty)
    }

    @Test func selfRenewAndAncestorEventsPreservePastDueHistory() {
        var model = UIStateMachine<UISubscriptionContext>.subscriptionExample()
        for (i, event) in ["signup", "add card", "renew", "payment fails", "pause"].enumerated() {
            let accepted = model.send(event, at: Double(i))
            #expect(accepted)
        }
        #expect(model.trace[2].from == "paying" && model.trace[2].to == "paying")
        #expect(model.trace[2].actionLabel == "charge")
        #expect(model.current == "paused" && model.history["active"] == "pastdue")
        #expect(UISubscriptionDiagram.context(model) == "history remembers Past due")
        let resumed = model.send("resume", at: 6)
        #expect(resumed)
        #expect(
            model.current == "pastdue"
                && model.availableEvents == ["payment succeeds", "3rd failure", "pause", "cancel"])
        let cancelled = model.send("cancel", at: 7)
        #expect(cancelled)
        #expect(model.trace.last?.actionLabel == "refund")
        let ended = model.send("after 30 days", at: 8)
        #expect(ended)
        #expect(model.current == "end1" && model.isFinal)
    }

    @Test func guardsAndActionsAreSourceAnnotationsNotInventedCounters() {
        var model = UIStateMachine<UISubscriptionContext>.subscriptionExample()
        for (i, event) in ["signup", "add card", "payment fails", "3rd failure"].enumerated() {
            let accepted = model.send(event, at: Double(i))
            #expect(accepted)
        }
        #expect(model.current == "cancelled")
        #expect(
            model.trace.last?.guardLabel == "retries = 3"
                && model.trace.last?.actionLabel == "cancel")
        #expect(model.context == UISubscriptionContext())
    }

    @Test func sampledCubicsHaveExactEndpointsAndKeepTheSelfLoopShape() {
        let loop = UISubscriptionDiagram.edges[5].path,
            resume = UISubscriptionDiagram.edges[11].path
        #expect(
            loop.count == 33 && loop.first == UIStatePoint(420, 100)
                && loop.last == UIStatePoint(420, 124))
        #expect(loop[16] == UIStatePoint(456, 112))
        #expect(
            resume.count == 65 && resume.first == UIStatePoint(830, 82)
                && resume.last == UIStatePoint(289, 273))
        #expect(resume[32] == UIStatePoint(600, 326))
        #expect(UISubscriptionDiagram.historyPath.first == UIStatePoint(288, 253))
        #expect(UISubscriptionDiagram.historyPath.last == UIStatePoint(300, 136))
        let finite = UISubscriptionDiagram.edges.allSatisfy {
            $0.path.allSatisfy {
                $0.x.isFinite && $0.y.isFinite && $0.x >= 0 && $0.x <= 940 && $0.y >= 0
                    && $0.y <= 340
            }
        }
        #expect(finite)
    }

    @Test func sourceAutoplayWeightsFavorRenewAndCanSelectEachAvailableEvent() {
        var model = UIStateMachine<UISubscriptionContext>.subscriptionExample()
        let signup = model.send("signup", at: 0)
        let card = model.send("add card", at: 1)
        #expect(signup && card)
        #expect(UISubscriptionDiagram.weightedEvent(model, unitRandom: 0) == "renew")
        #expect(UISubscriptionDiagram.weightedEvent(model, unitRandom: 0.4) == "payment fails")
        #expect(UISubscriptionDiagram.weightedEvent(model, unitRandom: 0.7) == "pause")
        #expect(UISubscriptionDiagram.weightedEvent(model, unitRandom: 1) == "cancel")
        let cancel = model.send("cancel", at: 2)
        let end = model.send("after 30 days", at: 3)
        #expect(cancel && end)
        #expect(UISubscriptionDiagram.weightedEvent(model, unitRandom: 0.5) == nil)
    }

    @Test func defaultHistoryAddsTheSource350msLegAndReducedMotionSettles() {
        var model = UIStateMachine<UISubscriptionContext>.subscriptionExample()
        for (i, event) in ["signup", "add card", "pause", "resume"].enumerated() {
            let accepted = model.send(event, at: Double(i) * 2)
            #expect(accepted)
        }
        #expect(model.current == "paying")
        #expect(UISubscriptionDiagram.displayedState(model, at: 6.8) == "paused")
        #expect(UISubscriptionDiagram.isTransitioning(model, at: 6.8))
        #expect(!UISubscriptionDiagram.isTransitioning(model, at: 7))
        #expect(UISubscriptionDiagram.isAnimating(model, at: 7.2))
        #expect(!UISubscriptionDiagram.isAnimating(model, at: 7.4))
        #expect(
            UISubscriptionDiagram.displayedState(model, at: 6.1, reducedMotion: true) == "paying")
        #expect(!UISubscriptionDiagram.isAnimating(model, at: 6.1, reducedMotion: true))
        model.reset(at: 8)
        #expect(!UISubscriptionDiagram.isAnimating(model, at: 8))
    }

    @Test func authoredCanvasPansWithoutShrinkingTextAndDrawsOneAccessibleGroup() {
        let model = UIStateMachine<UISubscriptionContext>.subscriptionExample(),
            rect = Rect(10, 20, 294, 340)
        let left = UISubscriptionDiagram.layout(in: rect),
            right = UISubscriptionDiagram.layout(in: rect, horizontal: 9999)
        #expect(
            left.content.width == 940 && left.maximumHorizontal == 646 && right.horizontal == 646)
        #expect(left.screen(.init(0, 0)) == UIStatePoint(10, 20))
        #expect(right.content.x + right.content.width == rect.x + rect.width)
        let invalid = UISubscriptionDiagram.layout(in: Rect(0, 0, .nan, 340))
        #expect(invalid.viewport.width == 0)
        var drawing = DrawingList<ControlAction>(width: 320, height: 380)
        UISubscriptionDiagram.draw(
            model, id: "subscription", in: rect, at: 0, horizontal: 100, into: &drawing)
        #expect(drawing.hits.count == 1 && drawing.hits[0].rect == rect)
        #expect(drawing.hits[0].accessibilityRole == .group)
        #expect(drawing.hits[0].accessibilityLabel?.contains("Current state: Start") == true)
        let arrows = drawing.commands.filter {
            if case .triangle = $0 { return true }
            return false
        }
        #expect(arrows.count == 14)
        let labels = drawing.commands.compactMap { command -> String? in
            if case .text(_, let value, _, _, _) = command { return value }
            return nil
        }
        #expect(
            labels.contains("renew / charge")
                && labels.contains("resume (back to where you paused)"))
    }
}
