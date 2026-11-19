import Testing
import OneShotUI

struct WorkflowEngineTests {
    @Test func sharedCapacityAndJobSlotsRespectFIFO() {
        var engine = UIWorkflowEngine.example()
        for _ in 0..<5 {
            let accepted = engine.enqueue(data: ["requiredAttempts": 1])
            #expect(accepted)
        }
        #expect(engine.activeCount == 3 && engine.queue.map(\.id) == [4, 5])
        let build = engine.tokens.filter { $0.state == "build" }
        #expect(build.filter { $0.phase == .work }.map(\.jobID) == [1])
        #expect(build.filter { $0.phase == .queued }.map(\.jobID) == [2, 3])
        engine.advance(by: 1.2)
        #expect(
            engine.tokens.contains { $0.state == "build" && $0.phase == .work && $0.jobID == 2 })
        #expect(engine.jobs.first { $0.id == 1 }?.data["attempt"] == 1)
    }
    @Test func forksRunConcurrentlyJoinOnceAndWaitForApproval() {
        var engine = UIWorkflowEngine.example()
        let accepted = engine.enqueue(data: ["requiredAttempts": 1])
        #expect(accepted)
        engine.advance(by: 2.4)
        #expect(engine.tokens.filter { $0.phase == .work }.count == 2)
        #expect(engine.tokens.contains { $0.phase == .joining })
        engine.advance(by: 5)
        #expect(engine.waiting.count == 1 && engine.tokens.count == 1)
        #expect(engine.trace.filter { $0.kind == .forked }.count == 1)
        #expect(engine.trace.filter { $0.kind == .joined }.count == 1)
        #expect(!engine.isRunning)
        let approved = engine.resolveOldest(approved: true)
        #expect(approved)
        #expect(engine.jobs.first?.status == .completed && engine.tokens.isEmpty)
        #expect(engine.trace.filter { $0.kind == .completed }.count == 1)
    }
    @Test func retriesExecuteEntryActionOncePerAttemptAndExhaustToFailure() {
        var engine = UIWorkflowEngine.example()
        let accepted = engine.enqueue(data: ["requiredAttempts": 4])
        #expect(accepted)
        engine.advance(by: 10)
        #expect(engine.jobs.first?.status == .failed)
        #expect(engine.jobs.first?.data["attempt"] == 3)
        #expect(
            engine.trace.filter { $0.kind == .guarded && $0.message == "Retry build" }.count == 2)
        #expect(engine.waiting.isEmpty && engine.tokens.isEmpty)
    }
    @Test func longAndShortTimeStepsProduceTheSameDecisions() {
        var a = UIWorkflowEngine.example(), b = UIWorkflowEngine.example()
        for _ in 0..<3 {
            let acceptedA = a.enqueue()
            let acceptedB = b.enqueue()
            #expect(acceptedA && acceptedB)
        }
        a.advance(by: 20)
        for _ in 0..<200 { b.advance(by: 0.1) }
        #expect(a.jobs.map(\.status) == b.jobs.map(\.status))
        #expect(a.jobs.map(\.data) == b.jobs.map(\.data))
        #expect(a.tokens.map(\.state) == b.tokens.map(\.state))
        #expect(a.trace.map(\.message) == b.trace.map(\.message))
        #expect(zip(a.trace, b.trace).allSatisfy { abs($0.time - $1.time) < 0.00001 })
    }
    @Test func pausedAndIdleHostTimeNeverCreatesCatchupWork() {
        var engine = UIWorkflowEngine.example()
        let accepted = engine.enqueue(data: ["requiredAttempts": 1])
        #expect(accepted)
        engine.advance(to: 100)
        engine.advance(to: 100.5)
        #expect(abs(engine.clock - 0.5) < 0.0001)
        engine.setPaused(true)
        engine.advance(to: 500)
        #expect(abs(engine.clock - 0.5) < 0.0001)
        engine.setPaused(false)
        engine.advance(to: 1000)
        engine.advance(to: 1000.2)
        #expect(abs(engine.clock - 0.7) < 0.0001)
        engine.advance(to: 999)
        engine.advance(to: .nan)
        #expect(abs(engine.clock - 0.7) < 0.0001)
        engine.advance(by: 10)
        let approved = engine.resolveOldest(approved: true)
        #expect(approved)
        let second = engine.enqueue(data: ["requiredAttempts": 1])
        #expect(second)
        let clock = engine.clock
        engine.advance(to: 5000)
        #expect(engine.clock == clock)
    }
    @Test func timeoutPolicyRejectionAndStationCapacityAreExplicit() throws {
        let stations: [UIWorkflowStation] = [
            .init(
                "approval", "Approval", kind: .approval(timeout: 2), capacity: 2,
                box: Rect(0, 0, 80, 30))
        ]
        let routes: [UIWorkflowRoute] = [.init("done", from: "approval", to: .complete)]
        var engine = try UIWorkflowEngine(stations: stations, routes: routes, start: "approval")
        for _ in 0..<3 {
            let accepted = engine.enqueue()
            #expect(accepted)
        }
        #expect(engine.waiting.map(\.jobID) == [1, 2])
        let rejected = engine.resolveOldest(approved: false)
        #expect(rejected)
        #expect(engine.jobs[0].status == .rejected)
        #expect(engine.waiting.map(\.jobID) == [2, 3])
        engine.advance(by: 2)
        #expect(engine.jobs.dropFirst().allSatisfy { $0.status == .completed })
        #expect(engine.trace.filter { $0.message == "Approved by timeout policy" }.count == 2)
    }
    @Test func overflowAndTraceStayBoundedAndResetRestoresEverything() throws {
        let station = UIWorkflowStation(
            "a", "A", kind: .approval(timeout: nil), box: Rect(0, 0, 30, 30))
        var engine = try UIWorkflowEngine(
            stations: [station], routes: [], start: "a", maxJobs: 1, queueLimit: 2)
        for _ in 0..<100 {
            let accepted = engine.enqueue()
            #expect(accepted)
        }
        #expect(engine.queue.map(\.id) == [99, 100])
        #expect(engine.dropped == 97 && engine.trace.count <= 96)
        engine.reset()
        #expect(
            engine.jobs.isEmpty && engine.queue.isEmpty && engine.trace.isEmpty
                && engine.tokens.isEmpty)
        #expect(engine.clock == 0 && engine.dropped == 0)
    }
    @Test func invalidDefinitionsAreRejected() {
        let station = UIWorkflowStation("a", "A", kind: .work(seconds: 1), box: Rect(0, 0, 30, 30))
        #expect(throws: UIWorkflowError.duplicate("a")) {
            try UIWorkflowEngine(stations: [station, station], routes: [], start: "a")
        }
        #expect(throws: UIWorkflowError.missing("b")) {
            try UIWorkflowEngine(
                stations: [station], routes: [.init("bad", from: "a", to: .station("b"))],
                start: "a")
        }
    }
    @Test func diagramExposesInspectionRowsAndReducedMotionSettlesTokens() {
        var engine = UIWorkflowEngine.example()
        let accepted = engine.enqueue(data: ["requiredAttempts": 1])
        #expect(accepted)
        engine.advance(by: 1.4)
        var list = DrawingList<ControlAction>(width: 294, height: 242)
        UIWorkflowDiagram.draw(
            engine, id: "workflow", in: Rect(0, 0, 294, 242), selectedJob: 1, reducedMotion: true,
            into: &list)
        #expect(list.hits.first?.accessibilityRole == .group)
        #expect(
            list.hits.contains {
                $0.value == "workflow.job.1" && $0.accessibilityRole == .button
                    && $0.accessibilityHidden == true
            })
        #expect(list.hits.first?.accessibilityLabel?.contains("Selected: Job #1") == true)
        #expect(list.hits.allSatisfy { Rect(0, 0, 294, 242).contains($0.rect) })
        #expect(
            list.commands.contains {
                if case .triangle = $0 { return true }
                return false
            })
        #expect(engine.summary(jobID: 1)?.contains("attempt 1") == true)
    }
    @Test func edgeAndTokenPathsStayOutsideScaledNodesAtBothGalleryWidths() {
        let engine = UIWorkflowEngine.example()
        for width in [294.0, 444.0] {
            let rect = Rect(20, 30, width, 242)
            for (from, to) in [
                ("build", "fork"), ("fork", "review"), ("review", "approve"), ("test", "approve"),
            ] {
                let points = UIWorkflowDiagram.path(from: from, to: to, engine: engine, in: rect)
                #expect(points.count == 2)
                guard let source = engine.station(from), let target = engine.station(to),
                    let a = points.first, let b = points.last
                else { continue }
                let sourceBox = Rect(
                    20 + source.box.x * width / 300, 30 + source.box.y,
                    source.box.width * width / 300, source.box.height)
                let targetBox = Rect(
                    20 + target.box.x * width / 300, 30 + target.box.y,
                    target.box.width * width / 300, target.box.height)
                #expect(!sourceBox.contains(a.x, a.y))
                #expect(!targetBox.contains(b.x, b.y))
                #expect(rect.contains(a.x, a.y) && rect.contains(b.x, b.y))
                #expect(UIStateDiagram.point(on: points, progress: 1) == b)
            }
            let retry = UIWorkflowDiagram.path(from: "build", to: "build", engine: engine, in: rect)
            #expect(retry.count == 4)
            #expect(UIStateDiagram.point(on: retry, progress: 0.5)?.y == 76)
        }
    }
    @Test func nestedForksReturnToTheirOwnParentBeforeOuterJoin() throws {
        let box = Rect(0, 0, 30, 30)
        let stations: [UIWorkflowStation] = [
            .init(
                "outer", "Outer", kind: .fork(branches: ["inner", "b"], join: "finish"), box: box),
            .init(
                "inner", "Inner", kind: .fork(branches: ["c", "d"], join: "innerDone"), box: box),
            .init("b", "B", kind: .work(seconds: 1), box: box),
            .init("c", "C", kind: .work(seconds: 1), box: box),
            .init("d", "D", kind: .work(seconds: 2), box: box),
            .init("innerDone", "Inner done", kind: .route, box: box),
            .init("finish", "Finish", kind: .route, box: box),
        ]
        let routes: [UIWorkflowRoute] = [
            .init("bBack", from: "b", to: .returnToJoin),
            .init("cBack", from: "c", to: .returnToJoin),
            .init("dBack", from: "d", to: .returnToJoin),
            .init("innerBack", from: "innerDone", to: .returnToJoin),
            .init("done", from: "finish", to: .complete),
        ]
        var engine = try UIWorkflowEngine(
            stations: stations, routes: routes, start: "outer", travelDuration: 0.1)
        let accepted = engine.enqueue()
        #expect(accepted)
        engine.advance(by: 10)
        #expect(engine.jobs.first?.status == .completed)
        #expect(engine.trace.filter { $0.kind == .joined }.count == 2)
        #expect(engine.trace.filter { $0.kind == .forked }.count == 2)
        #expect(engine.tokens.isEmpty)
    }

    @Test func groupedInspectionShowsOlderSelectionAndReportsIdleWaitingAndPaused() throws {
        let station = UIWorkflowStation(
            "a", "Approve", kind: .approval(timeout: nil), box: Rect(10, 50, 60, 36))
        var engine = try UIWorkflowEngine(
            stations: [station], routes: [.init("done", from: "a", to: .complete)], start: "a")
        for _ in 0..<7 {
            let accepted = engine.enqueue()
            let approved = engine.resolveOldest(approved: true)
            #expect(accepted && approved)
        }
        var list = DrawingList<ControlAction>(width: 294, height: 242)
        UIWorkflowDiagram.draw(
            engine, id: "workflow", in: Rect(0, 0, 294, 242), selectedJob: 1, into: &list)
        #expect(list.hits.first?.accessibilityLabel?.contains("Idle.") == true)
        #expect(list.hits.first?.accessibilityLabel?.contains("Selected: Job #1") == true)
        #expect(
            list.hits.contains { $0.value == "workflow.job.1" && $0.accessibilityHidden == true })
        #expect(!list.hits.contains { $0.value == "workflow.job.7" })
        #expect(
            list.commands.contains {
                if case .text(_, let text, _, _, _) = $0 { return text.hasPrefix("#1 ·") }
                return false
            })
        let accepted = engine.enqueue()
        #expect(accepted)
        list = DrawingList(width: 294, height: 242)
        UIWorkflowDiagram.draw(engine, id: "workflow", in: Rect(0, 0, 294, 242), into: &list)
        #expect(list.hits.first?.accessibilityLabel?.contains("Waiting for approval.") == true)
        engine.setPaused(true)
        list = DrawingList(width: 294, height: 242)
        UIWorkflowDiagram.draw(engine, id: "workflow", in: Rect(0, 0, 294, 242), into: &list)
        #expect(list.hits.first?.accessibilityLabel?.contains("Paused.") == true)
        #expect(list.hits.dropFirst().allSatisfy { $0.accessibilityHidden == true })
    }

}
