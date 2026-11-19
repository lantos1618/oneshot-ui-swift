import Foundation
import Testing
import OneShotUI

struct WorkflowMachinesTests {
    /// Test callbacks run synchronously on the same owner executor.
    private final class CallbackHandles: @unchecked Sendable {
        var jobs: [UIWorkflowMachinesJob] = []
    }
    private typealias State = UIWorkflowMachinesDefinition.State
    private func custom(
        _ next: UIWorkflowMachinesNext = .state("done"),
        emits: (@Sendable (UIWorkflowMachinesJob) throws -> String?)? = nil
    ) throws -> UIWorkflowMachinesGraph {
        try .init([
            .init(
                "arbitrary",
                .init(
                    name: "Caller machine", event: "caller.event", start: "start",
                    states: [
                        .init(
                            "start",
                            .init(
                                line: "caller", station: "Entry", label: "Entry",
                                next: .state("worker"))),
                        .init(
                            "worker",
                            .init(
                                line: "caller", station: "Shared agent", label: "Caller work",
                                work: 0.2, next: next, guardLabel: "caller guard",
                                outcomes: [.init("done", "finish")])),
                    ], emits: emits,
                    initialData: { ["fraction": .number(Double($0) / 2), "flag": .bool(true)] },
                    title: { "Custom \($0.id)" }))
        ])
    }
    @Test func arbitraryDefinitionsRunCallbacksMeterSegmentsAndBoundedFIFO() throws {
        let graph = try custom(
            .decide { j in
                j.data["fraction"] = .number((j.data["fraction"]?.number ?? 0) + 0.25)
                return "done"
            })
        let e = try UIWorkflowMachinesEngine(
            graph: graph, order: ["arbitrary"],
            options: .init(
                maxJobs: 1, lap: (0, 0), travelTime: { _, _, _ in 0.1 }, meter: (100, 0.01),
                queueMax: 2))
        e.fire()
        e.fire()
        e.fire()
        #expect(e.queue.count == 2 && e.dropped == 1)
        for _ in 0..<40 { e.tick(0.1) }
        #expect(e.jobs.count == 2 && e.jobs.allSatisfy(\.done))
        let first = try #require(e.jobs.first { $0.id == 1 })
        #expect(
            first.name == "Custom 1" && first.data["fraction"] == .number(0.75)
                && first.data["flag"] == .bool(true))
        #expect(first.usage.tokens > 0 && first.usage.usd > 0)
        #expect(
            first.segments.map(\.kind).contains(.move) && first.segments.map(\.kind).contains(.work)
        )
        #expect(first.segments.allSatisfy { $0.t1 != nil })
        #expect(
            e.recentEvents.contains { $0.event.kind == .guardDecision && $0.event.result == "done" }
        )
    }
    @Test func forkJoinAndCrossMachineTriggersKeepParentAndQueueTime() throws {
        let fork = UIWorkflowMachinesDefinition(
            name: "Fork", event: "fork.request", start: "fork",
            states: [
                .init(
                    "fork",
                    .init(
                        line: "orchestrator", station: "Router", label: "Fork", orch: true,
                        fork: ["one", "two"], join: "joined")),
                .init(
                    "one",
                    .init(line: "a", station: "A", label: "One", work: 0.2, next: .state("back"))),
                .init(
                    "two",
                    .init(line: "b", station: "B", label: "Two", work: 0.4, next: .state("back"))),
                .init(
                    "joined",
                    .init(
                        line: "orchestrator", station: "Join", label: "Joined", next: .state("done")
                    )),
            ], emits: { _ in "audit.request" })
        let audit = UIWorkflowMachinesDefinition(
            name: "Audit", event: "audit.request", start: "audit",
            states: [
                .init(
                    "audit",
                    .init(
                        line: "audit", station: "Auditor", label: "Audit", work: 0.2,
                        next: .state("done")))
            ])
        let graph = try UIWorkflowMachinesGraph([.init("fork", fork), .init("audit", audit)])
        let e = try UIWorkflowMachinesEngine(
            graph: graph, order: ["fork"],
            options: .init(lap: (0, 0), travelTime: { _, _, _ in 0.1 }))
        e.fire()
        for _ in 0..<50 { e.tick(0.1) }
        #expect(e.jobs.count == 2 && e.jobs.allSatisfy(\.done))
        let child = try #require(e.jobs.first { $0.type == "audit" }),
            parent = try #require(e.jobs.first { $0.type == "fork" })
        #expect(child.parent == parent.id && child.queuedAt == parent.t1 && child.t0 >= parent.t1!)
        #expect(parent.tokens.count == 1 && parent.tokens[0].kids == 0)
        #expect(e.recentEvents.filter { $0.event.kind == .join }.count == 1)
        #expect(parent.segments.filter(\.sub).count >= 4 && e.busy.isEmpty)
    }
    @Test func stationCapacityHumanPolicyAndRejectedJobsReleaseTheirSlots() throws {
        let m = UIWorkflowMachinesDefinition(
            name: "Human", event: "review", start: "entry",
            states: [
                .init(
                    "entry",
                    .init(line: "line", station: "Entry", label: "Entry", next: .state("approval"))),
                .init(
                    "approval",
                    .init(
                        line: "line", station: "Shared", label: "Approve", work: 1, hitl: true,
                        next: .state("done"))),
            ], emits: { _ in "should.not.emit" })
        let e = try UIWorkflowMachinesEngine(
            graph: .init([.init("review", m)]), order: ["review"],
            options: .init(lap: (0, 0), hitlWait: 10, travelTime: { _, _, _ in 0.1 }))
        e.fire()
        e.fire()
        for _ in 0..<8 { e.tick(0.1) }
        #expect(e.waiting.count == 1 && e.queues["Shared"]?.count == 1)
        let first = try #require(e.waiting.first)
        e.resolve(first, how: .reject)
        #expect(first.job.rejected && first.job.done)
        e.tick(0.1)
        #expect(e.waiting.count == 1)
        e.setHitl(false)
        #expect(e.waiting.isEmpty)
        for _ in 0..<5 { e.tick(0.1) }
        #expect(e.jobs.allSatisfy(\.done) && e.busy.isEmpty)
        #expect(e.recentEvents.filter { $0.event.kind == .trigger }.count == 1)
    }
    @Test func runtimeGuardFaultAndThrowingSubscriberDoNotStopEngine() throws {
        enum Failure: Error { case expected }
        let e = try UIWorkflowMachinesEngine(
            graph: custom(.decide { _ in throw Failure.expected }), order: ["arbitrary"],
            options: .init(lap: (0, 0), travelTime: { _, _, _ in 0.1 }))
        let subscription = e.subscribe { _ in throw Failure.expected }
        e.fire()
        for _ in 0..<20 { e.tick(0.1) }
        e.unsubscribe(subscription)
        #expect(
            e.jobs.first?.rejected == true && e.jobs.first?.done == true
                && !e.reportedErrors.isEmpty)
        #expect(e.recentEvents.contains { $0.event.kind == .error })
        let clock = e.clock
        e.tick(.nan)
        e.tick(-1)
        e.tick(.infinity)
        #expect(e.clock == clock)
        e.fire("unknown")
        #expect(e.unmatched == 1)
        e.enqueue(event: "unhandled", from: "host")
        e.tick(0)
        #expect(e.unmatched == 2)
    }
    @Test func validatesDefinitionsAndPreservesOrderedCubicGraphGeometry() throws {
        #expect(throws: UIWorkflowMachinesError.missing("bad.absent")) {
            try UIWorkflowMachinesGraph([
                .init("bad", .init(name: "Bad", event: "bad", start: "absent", states: []))
            ])
        }
        let graph = UIWorkflowMachinesExamples.agentWorkflows
        #expect(graph.ids == ["feature", "purchase", "regression", "intake", "smoke", "audit"])
        let feature = UIWorkflowMachinesLayout(machine: graph.machine("feature")),
            regression = UIWorkflowMachinesLayout(machine: graph.machine("regression"))
        #expect(feature.height == 250 && feature.edges.filter(\.dashed).count == 4)
        #expect(feature.positions.first?.id == "index" && feature.positions.last?.id == "done")
        let back = try #require(regression.edges.first { $0.id == "retry>analyst" })
        #expect(back.controls[1].y > back.controls[0].y && back.samples.count == 33)
        #expect(back.point(0) == back.controls[0] && back.point(1) == back.controls[3])
    }
    @Test func ownerCopiesDetachClocksJobsAndQueuesAndRebuildOnlyOnIdentityOrOrder() throws {
        let graph = try custom()
        var a = try UIWorkflowMachinesState(graph: graph, options: .init(speed: 1, lap: (0, 0)))
        let r = Rect(0, 0, 940, a.recommendedHeight(width: 940)), v = Rect(0, 0, 1000, 1000)
        a.prepare(in: r, viewport: v, at: 0)
        var b = a
        let firedCopy = b.fire(at: 0)
        #expect(firedCopy)
        b.advance(at: 0.1)
        #expect(a.engine.jobs.isEmpty && a.engine.queue.isEmpty && a.engine.clock == 0)
        #expect(b.engine.jobs.count == 1 && b.engine.clock == 0.1)
        let escaped = b.engine
        escaped.fire()
        escaped.jobs.first?.data["escaped"] = .bool(true)
        escaped.recentEvents.first(where: { $0.event.job != nil })?.event.job?.data[
            "escapedHistory"] = .bool(true)
        #expect(
            b.engine.queue.isEmpty && b.engine.jobs.first?.data["escaped"] == nil
                && b.engine.jobs.first?.data["escapedHistory"] == nil)
        let revision = b.engineRevision
        try b.configure(graph: graph, options: .init(speed: 7, lap: (0, 0)))
        #expect(b.engineRevision == revision && b.engine.speed == 1)
        try b.configure(graph: graph, order: [], options: .init(speed: 7, lap: (0, 0)))
        #expect(b.engineRevision == revision + 1 && b.engine.speed == 7 && b.layoutRevision == 1)
        let replacement = try custom()
        try b.configure(graph: replacement)
        #expect(b.layoutRevision == 2 && b.engineRevision == revision + 2)
    }
    @Test func visibilityFocusReducedMotionAndPartialHorizontalTransferAreHostOwned() throws {
        var s = try UIWorkflowMachinesState(
            graph: UIWorkflowMachinesExamples.agentWorkflows, order: [], options: .init(lap: (0, 0))
        )
        let r = Rect(0, 0, 330, s.recommendedHeight(width: 330)), v = Rect(0, 0, 400, 1000)
        s.prepare(in: r, viewport: v, at: 0, id: "test")
        let initial = s.layout.width, revision = s.layoutRevision
        let acceptedMutation1 = s.activate("test.machine.purchase", at: 0)
        #expect(acceptedMutation1)
        let acceptedMutation2 =
            s.focusedID == nil && s.takeEffects() == [.focus("test.machine.purchase")]
        #expect(acceptedMutation2)
        s.focus("test.machine.purchase", at: 0)
        #expect(s.focusedID == "test.machine.purchase")
        #expect(s.layout.width == initial && s.layoutRevision == revision)
        let p = s.chartViewport,
            result = s.scrollResult(by: 23, horizontal: 10000, x: p.x + 2, y: p.y + 2, at: 0)
        #expect(
            result.consumedHorizontal == s.maximumHorizontalOffset
                && result.remainderHorizontal == 10000 - result.consumedHorizontal
                && result.remainderVertical == 23 && result.consumedVertical == 0)
        #expect(s.layoutRevision == revision)
        let fired = s.fire(at: 0)
        #expect(fired)
        s.prepare(in: r, viewport: v, at: 0.1, reducedMotion: true, id: "test")
        #expect(s.dots.isEmpty && s.isAnimating)
        let clock = s.engine.clock
        s.prepare(in: r, viewport: Rect(0, 2000, 400, 1000), at: 2, id: "test")
        #expect(!s.isAnimating && s.nextDeadline == nil)
        s.prepare(in: r, viewport: v, at: 100, id: "test")
        #expect(s.engine.clock == clock)
        s.unmount(at: 101)
        let acceptedMutation3 = !s.fire(at: 102) && s.nextDeadline == nil
        #expect(acceptedMutation3)
    }
    @Test func sourcePurchaseDataAndEmptyDrawingRemainFiniteAndRepeatable() throws {
        let e = try UIWorkflowMachinesEngine(
            graph: UIWorkflowMachinesExamples.agentWorkflows, order: [], options: .init(lap: (0, 0))
        )
        e.fire("purchase")
        e.tick(0)
        #expect(
            e.jobs.first?.data["amount"] == .number(12000)
                && e.jobs.first?.name == "Purchase CHF 12,000")
        var empty = try UIWorkflowMachinesState()
        let r = Rect(0, 0, 330, 600)
        empty.prepare(in: r, viewport: r, at: 0, id: "empty")
        let acceptedMutation4 =
            !empty.fire(at: 0) && !empty.isAnimating && empty.layout.positions.isEmpty
        #expect(acceptedMutation4)
        var a = DrawingList<ControlAction>(width: 330, height: 600), b = a
        empty.draw(into: &a)
        empty.draw(into: &b)
        #expect(try canonicalTestJSON(a) == canonicalTestJSON(b))
        #expect(a.hits.contains { $0.accessibilityLabel == "Workflow statechart (no workflows)" })
    }
    @Test func retainedCallbackJobsCannotMutateCopiedOwnersAndWorkFramesAvoidDeepCopies() throws {
        let handles = CallbackHandles()
        let machine = UIWorkflowMachinesDefinition(
            name: "Caller", event: "caller.event", start: "work",
            states: [
                .init(
                    "work",
                    .init(
                        line: "caller", station: "Agent", label: "Work", work: 1,
                        next: .decide { job in
                            handles.jobs.append(job)
                            job.data["duringGuard"] = .number(7)
                            return "done"
                        }))
            ],
            emits: { job in
                handles.jobs.append(job)
                job.data["duringEmit"] = .bool(true)
                return nil
            },
            title: { job in
                handles.jobs.append(job)
                job.data["duringTitle"] = .bool(true)
                return "Caller title"
            })
        let graph = try UIWorkflowMachinesGraph([.init("caller", machine)])
        var a = try UIWorkflowMachinesState(
            graph: graph, order: [], options: .init(speed: 1, lap: (0, 0)))
        let r = Rect(0, 0, 940, a.recommendedHeight(width: 940))
        a.prepare(in: r, viewport: r, at: 0)
        a.updateEngine { engine in
            _ = engine.subscribe { event in
                if let job = event.job {
                    handles.jobs.append(job)
                    job.data["duringSubscriber"] = .bool(true)
                }
            }
        }
        let firedOriginal = a.fire(at: 0)
        #expect(firedOriginal)
        #expect(a.callbackIsolationRevision == 0)
        a.advance(at: 0.1)
        let spawnedRevision = a.callbackIsolationRevision
        #expect(spawnedRevision == 1 && a.engine.jobs[0].data["duringTitle"] == .bool(true))
        handles.jobs.first?.data["outsideAfterSpawn"] = .bool(true)
        a.advance(at: 0.2)
        #expect(
            a.callbackIsolationRevision == spawnedRevision
                && a.engine.jobs[0].data["outsideAfterSpawn"] == nil)
        a.advance(at: 1.2)
        #expect(a.callbackIsolationRevision == spawnedRevision + 1)
        let expected = a.engine.jobs[0].data
        #expect(
            expected["duringGuard"] == .number(7) && expected["duringEmit"] == .bool(true)
                && expected["duringSubscriber"] == .bool(true))
        var b = a
        for job in handles.jobs {
            job.data["outsideAfterCopy"] = .bool(true)
            job.name = "Changed outside"
        }
        #expect(a.engine.jobs[0].data == expected && b.engine.jobs[0].data == expected)
        #expect(a.engine.jobs[0].name == "Caller title" && b.engine.jobs[0].name == "Caller title")
        b.advance(at: 1.3)
        #expect(b.callbackIsolationRevision == a.callbackIsolationRevision)
    }
    @Test func fireEventUsesTheSharedPrimaryButtonDrawing() throws {
        var state = try UIWorkflowMachinesState(
            graph: custom(), order: [], options: .init(lap: (0, 0)))
        let r = Rect(0, 0, 940, state.recommendedHeight(width: 940))
        state.prepare(in: r, viewport: r, at: 0)
        var list = DrawingList<ControlAction>(width: r.width, height: r.height)
        state.draw(into: &list)
        let fire = try #require(list.hits.first { $0.value == "workflow.fire" })
        #expect(
            list.commands.contains {
                if case .rounded(let rect, let radius, let ink) = $0 {
                    return rect == fire.rect && radius == UIControls.radius && ink == .text
                }
                return false
            })
        #expect(
            list.commands.contains {
                if case .centerText(_, "Fire event", _, let ink, _) = $0 {
                    return ink == .onPrimary
                }
                return false
            })
    }
}
