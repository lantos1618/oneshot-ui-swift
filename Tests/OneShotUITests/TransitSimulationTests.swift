import Testing
import OneShotUI

struct TransitSimulationTests {
    private func until(
        _ model: inout UITransitSimulation, limit: Int = 6000,
        _ predicate: (UITransitSimulation) -> Bool
    ) {
        for _ in 0..<limit {
            if predicate(model) { return }
            model.step(seconds: 0.02)
        }
    }

    @Test func eventFIFOIsBoundedAndJobLimitDoesNotCancelExistingJobs() {
        var model = UITransitSimulation(automatic: false)
        for i in 0..<10 { model.fire(UITransitSimulation.order[i % 3]) }
        #expect(model.queue.count == 8 && model.metrics.dropped == 2)
        #expect(model.queue.first?.workflow == .regression)
        model.step(seconds: 0)
        #expect(model.activeCount == 3 && model.queue.count == 5)
        #expect(model.jobs.map(\.workflow) == [.purchase, .feature, .regression])
        model.maxJobs = 1
        model.step(seconds: 0)
        #expect(model.activeCount == 3 && model.queue.count == 5)
        model.maxJobs = 999
        model.speed = .nan
        #expect(model.maxJobs == 6 && model.speed == 1.5)
        model.speed = 0
        #expect(model.speed == 0.25)
    }

    @Test func travelDurationAndMidpointUseAuthoredLineDistance() {
        var model = UITransitSimulation(automatic: false)
        model.fire(.intake)
        model.step(seconds: 0.3)
        let token = model.tokens.first!
        #expect(token.phase == .move && token.from == "Intake" && token.to == "Research")
        #expect(abs(token.duration - 1.2) < 1e-8 && token.progress == 0)
        model.step(seconds: 0.6)
        #expect(abs(model.tokens[0].progress - 0.5) < 1e-8)
        #expect(abs(model.tokens[0].distance - 90) < 1e-8)
        let ordinary = model.mapTokens(), reduced = model.mapTokens(reducedMotion: true)
        #expect(abs(ordinary[0].distance - 90) < 1e-8)
        #expect(abs(reduced[0].distance - 180) < 1e-8)
    }

    @Test func sharedAgentCapacityQueuesOldestFirstAndUsesSeparateMapSlots() {
        var model = UITransitSimulation(automatic: false)
        for _ in 0..<3 { model.fire(.feature) }
        until(&model) { $0.queued(at: "Recall").count == 2 }
        #expect(
            model.tokens.filter { $0.station == "Recall" && $0.phase == .work }.map(\.jobID) == [1])
        #expect(model.queued(at: "Recall").map(\.jobID) == [2, 3])
        let marks = model.mapTokens().filter { $0.queued }
        #expect(marks.count == 2 && marks[0].distance != marks[1].distance)
        until(&model) {
            $0.tokens.contains { $0.jobID == 2 && $0.state == "recall" && $0.phase == .work }
        }
        #expect(model.queued(at: "Recall").map(\.jobID) == [3])
    }

    @Test func featureForksReturnAndJoinExactlyOnceWithParallelUsage() {
        var model = UITransitSimulation(automatic: false)
        model.fire(.feature)
        until(&model) { $0.tokens.contains { $0.phase == .join } }
        #expect(model.tokens.count == 3 && model.tokens.filter { $0.parentID != nil }.count == 2)
        #expect(
            Set(model.tokens.filter { $0.parentID != nil }.map(\.line))
                == Set(["evals", "approvals"]))
        until(&model) { $0.job(1)?.done == true }
        #expect(model.job(1)?.rejected == false)
        #expect(abs((model.job(1)?.usedTokens ?? 0) - 6660) < 1e-5)
        #expect(model.events.filter { $0.jobID == 1 && $0.kind == .join }.count == 1)
        #expect(model.jobs.contains { $0.workflow == .smoke && $0.parentID == 1 })
        #expect(model.job(1)?.segments.filter { $0.branch }.isEmpty == false)
    }

    @Test func rejectionTerminatesJobAndNeverEmitsItsFollowup() {
        var model = UITransitSimulation(automatic: false)
        model.fire(.purchase)
        until(&model) { !$0.approvals.isEmpty }
        #expect(model.job(1)?.amount == 12000)
        let approval = model.approvals.first!
        #expect(approval.station == "Risk" && abs(approval.remaining - 25) < 0.021)
        let resolved = model.resolve(tokenID: approval.id, decision: .reject)
        #expect(resolved && model.tokens.isEmpty && model.metrics.rejected == 1)
        model.step(seconds: 0)
        #expect(model.queue.isEmpty && !model.jobs.contains { $0.workflow == .audit })
        let duplicate = model.resolve(tokenID: approval.id, decision: .approve)
        #expect(!duplicate)
    }

    @Test func timeoutApprovesByPolicyAndReplacesOrdinaryApprovalStationWork() {
        var model = UITransitSimulation(automatic: false)
        model.fire(.intake)
        until(&model) { !$0.approvals.isEmpty }
        let token = model.approvals[0], before = model.metrics.usedTokens
        model.step(seconds: token.remaining - 0.01)
        #expect(model.approvals.count == 1 && abs(model.metrics.usedTokens - before) < 1e-7)
        model.step(seconds: 0.01)
        #expect(model.approvals.isEmpty)
        #expect(
            model.events.contains {
                $0.kind == .resolved && $0.message == "Auto-approved by policy (timeout)"
            })
        until(&model) { $0.job(1)?.done == true }
        // Source HITL takes .4s approved work, not the state's ordinary1.4s work.
        #expect(abs((model.job(1)?.usedTokens ?? 0) - 2610) < 1e-5)
    }

    @Test func disablingHITLApprovesCurrentWaitersAndFutureVisitsUseOrdinaryWork() {
        var model = UITransitSimulation(automatic: false)
        model.fire(.intake)
        until(&model) { !$0.approvals.isEmpty }
        model.setHitl(false)
        #expect(
            model.approvals.isEmpty
                && model.tokens.contains { $0.phase == .work && $0.station == "Human" })
        var direct = UITransitSimulation(automatic: false)
        direct.setHitl(false)
        direct.fire(.intake)
        until(&direct) { $0.job(1)?.done == true }
        #expect(direct.events.allSatisfy { $0.kind != .approval })
        #expect(abs((direct.job(1)?.usedTokens ?? 0) - 3510) < 1e-5)
    }

    @Test func hostPauseVisibilitySpeedAndManualStepNeverCatchUpHiddenTime() {
        var model = UITransitSimulation(automatic: false)
        model.fire(.feature)
        model.advance(hostTime: 10)
        model.advance(hostTime: 11)
        #expect(abs(model.clock - 1.5) < 1e-8)
        model.paused = true
        model.advance(hostTime: 500)
        model.step()
        #expect(abs(model.clock - 1.75) < 1e-8)
        model.paused = false
        model.advance(hostTime: 1000)
        model.advance(hostTime: 1001)
        #expect(abs(model.clock - 3.25) < 1e-8)
        model.advance(hostTime: 1002, visible: false)
        model.advance(hostTime: 2000)
        #expect(abs(model.clock - 3.25) < 1e-8)
        model.speed = 3
        model.advance(hostTime: 2001)
        model.advance(hostTime: 2001.1)
        #expect(abs(model.clock - 3.55) < 1e-7)
        model.advance(hostTime: 100)
        model.advance(hostTime: .nan)
        #expect(abs(model.clock - 3.55) < 1e-7)
    }

    @Test func seededDecisionsAreIndependentOfTickPartitionAndResetReplays() {
        var a = UITransitSimulation(seed: 17), b = UITransitSimulation(seed: 17)
        a.setHitl(false)
        b.setHitl(false)
        a.fire(.regression)
        b.fire(.regression)
        a.step(seconds: 80)
        for _ in 0..<800 { b.step(seconds: 0.1) }
        #expect(
            a.metrics.completed == b.metrics.completed && a.metrics.rejected == b.metrics.rejected)
        #expect(a.jobs.map(\.workflow) == b.jobs.map(\.workflow))
        #expect(a.tokens.map(\.state) == b.tokens.map(\.state))
        #expect(abs(a.metrics.usedTokens - b.metrics.usedTokens) < 1e-5)
        #expect(a.events.map(\.message) == b.events.map(\.message))
        let lastMessages = a.events.map(\.message)
        a.reset()
        a.fire(.regression)
        a.step(seconds: 80)
        #expect(a.events.map(\.message) == lastMessages)
        #expect(a.events.count <= 192 && a.jobs.filter(\.done).count <= 6)
        #expect(a.jobs.allSatisfy { $0.segments.count <= 128 })
    }
}
