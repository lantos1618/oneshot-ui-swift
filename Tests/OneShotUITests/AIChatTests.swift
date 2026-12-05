import Foundation
import Testing

@testable import OneShotUI

private actor AIChatProbe {
    var terminated = false, entered = false, continuation: AsyncThrowingStream<UIAIChunk, any Error>.Continuation?
    func install(_ value: AsyncThrowingStream<UIAIChunk, any Error>.Continuation) {
        continuation = value
        entered = true
    }
    func terminate() { terminated = true }
    func yield(_ chunk: UIAIChunk) { continuation?.yield(chunk) }
    func close() { continuation?.finish() }
}
private actor AIExecutionProbe {
    var started: [String] = [], cancelled: Set<String> = [], text: [UInt64: String] = [:], ends: [UInt64] = [],
        approvalLabels: [String] = [], approvalErrors: [String] = [], entered: Set<String> = []
    private var sources: [String: AsyncThrowingStream<UIAIChunk, any Error>.Continuation] = [:]
    private var gates: [String: CheckedContinuation<UIAIValue?, Never>] = [:]
    func source(_ label: String) -> AsyncThrowingStream<UIAIChunk, any Error> {
        let pair = AsyncThrowingStream<UIAIChunk, any Error>.makeStream()
        started.append(label)
        sources[label] = pair.continuation
        pair.continuation.onTermination = { @Sendable _ in Task { await self.cancel(label) } }
        return pair.stream
    }
    private func cancel(_ label: String) {
        cancelled.insert(label)
        sources[label] = nil
    }
    func emit(_ label: String, _ chunk: UIAIChunk) { sources[label]?.yield(chunk) }
    func close(_ label: String) {
        sources[label]?.finish()
        sources[label] = nil
    }
    func wait(_ label: String) async -> UIAIValue? {
        await withCheckedContinuation { continuation in
            entered.insert(label)
            gates[label] = continuation
        }
    }
    func resume(_ label: String) { gates.removeValue(forKey: label)?.resume(returning: .string(label)) }
    func receive(_ event: UIAIChatExecution.Event) {
        switch event {
        case .chunk(let generation, let chunk):
            if case .textDelta(let value, _) = chunk { text[generation, default: ""] += value }
        case .end(let generation, _): ends.append(generation)
        case .approval(let request, _, let error):
            approvalLabels.append(request.tool.args?.string ?? "")
            if let error { approvalErrors.append(error) }
        }
    }
}
private actor AIApprovalLifecycleProbe {
    private var signals: Set<String> = [], waiters: [String: [CheckedContinuation<Void, Never>]] = [:],
        gates: [String: CheckedContinuation<UIAIValue?, Never>] = [:], replies = 0
    func signal(_ label: String) {
        signals.insert(label)
        for continuation in waiters.removeValue(forKey: label) ?? [] { continuation.resume() }
    }
    func waitFor(_ label: String) async {
        if signals.contains(label) { return }
        await withCheckedContinuation { waiters[label, default: []].append($0) }
    }
    func pause(_ label: String) async -> UIAIValue? {
        await withCheckedContinuation { continuation in
            gates[label] = continuation
            signal("entered-" + label)
        }
    }
    func resume(_ label: String) { gates.removeValue(forKey: label)?.resume(returning: .string(label)) }
    func reply() -> AsyncThrowingStream<UIAIChunk, any Error> {
        replies += 1
        let label = replies == 1 ? "old" : "replacement"
        return AsyncThrowingStream { continuation in
            continuation.yield(.toolStart(id: "shared", name: "calendar", args: .string(label), approval: .init()))
            continuation.yield(.finish)
            continuation.finish()
        }
    }
    func observe(_ state: UIAIChatState) {
        guard !state.busy, let last = state.messages.last else { return }
        for part in last.parts {
            if case .tool(let tool) = part, tool.state == .awaitingApproval, let label = tool.args?.string {
                signal("ready-" + label)
            }
        }
    }
}
@Suite("AI AsyncSequence coordination") struct AIChatTests {
    private func request(_ state: inout UIAIChatState) -> UIAIChatState.Request? {
        state.takeEffects().compactMap {
            if case .send(let request) = $0 { return request }
            return nil
        }.last
    }
    @Test func pureGenerationStopRetryApprovalAndUnmount() {
        var state = UIAIChatState()
        let submitted = state.submit(" hello ")
        let first = request(&state)!
        #expect(submitted && state.busy && first.messages.last?.text == "hello")
        state.stop()
        let old = state.receive(.textDelta("late"), generation: first.generation)
        #expect(!old && state.messages.last?.stopped == true && state.messages.last?.parts.isEmpty == true)
        state.regenerate()
        let second = request(&state)!
        #expect(second.generation > first.generation && state.messages.count == 1)
        _ = state.receive(
            .toolStart(id: "call", name: "calendar", approval: .init(summary: "Ask")), generation: second.generation)
        _ = state.receive(.finish, generation: second.generation)
        _ = state.finish(generation: second.generation)
        let decided = state.decideTool("call", approved: false)
        let approval = state.takeEffects().compactMap {
            if case .approval(let r) = $0 { return r }
            return nil
        }.first!
        let duplicate = state.decideTool("call", approved: true)
        #expect(decided && !duplicate && !approval.approved)
        let completed = state.completeApproval(approval, result: nil)
        let resumed = request(&state)!
        #expect(completed && resumed.resume && resumed.messages.last?.role == .assistant)
        state.unmount()
        let stale = state.finish(generation: resumed.generation)
        let dead = state.submit("after unmount")
        #expect(!stale && !dead && !state.mounted)
    }
    @Test func coordinatorConsumesActualAsyncSequenceAndFinishes() async throws {
        let completion = AsyncStream<UIAIChatState>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let coordinator = UIAIChatCoordinator(
            send: { _ in
                AsyncThrowingStream { continuation in
                    continuation.yield(.reasoningDelta("Think"))
                    continuation.yield(.reasoningEnd())
                    continuation.yield(.textDelta("Actual async output"))
                    continuation.yield(.finish)
                    continuation.finish()
                }
            },
            onChange: { snapshot in
                if !snapshot.busy {
                    completion.continuation.yield(snapshot)
                    completion.continuation.finish()
                }
            })
        let accepted = await coordinator.submit("hello")
        #expect(accepted)
        // submit reports acceptance, not completion. Await the terminal state
        // notification rather than assuming a fixed number of scheduler turns.
        var iterator = completion.stream.makeAsyncIterator()
        let reported = await iterator.next()
        let snapshot = await coordinator.snapshot()
        let terminal = try #require(reported)
        #expect(terminal.status == .ready && terminal.messages.last?.text == "Actual async output")
        #expect(snapshot.status == terminal.status && snapshot.messages == terminal.messages)
        await coordinator.unmount()
    }
    @Test func stopCancelsProducerAndLateProviderCannotOverwriteRegenerate() async throws {
        let probe = AIChatProbe()
        let coordinator = UIAIChatCoordinator(send: { _ in
            let pair = AsyncThrowingStream<UIAIChunk, any Error>.makeStream()
            await probe.install(pair.continuation)
            pair.continuation.onTermination = { @Sendable _ in Task { await probe.terminate() } }
            return pair.stream
        })
        _ = await coordinator.submit("first")
        for _ in 0..<500 {
            if await probe.entered { break }
            await Task.yield()
        }
        await probe.yield(.textDelta("kept"))
        for _ in 0..<500 {
            if await coordinator.snapshot().messages.last?.text == "kept" { break }
            await Task.yield()
        }
        await coordinator.stop()
        for _ in 0..<500 {
            if await probe.terminated { break }
            await Task.yield()
        }
        let terminated = await probe.terminated
        let snapshot = await coordinator.snapshot()
        #expect(terminated && snapshot.messages.last?.stopped == true && snapshot.messages.last?.text == "kept")
        await probe.yield(.textDelta(" late"))
        await Task.yield()
        let after = await coordinator.snapshot()
        #expect(after.messages.last?.text == "kept")
        await coordinator.unmount()
    }
    @Test func streamTerminationCancelsActualProducerTask() async throws {
        let probe = AIChatProbe()
        let coordinator = UIAIChatCoordinator(send: { _ in
            AsyncThrowingStream { continuation in
                let producer = Task {
                    do {
                        await probe.install(continuation)
                        while true {
                            try Task.checkCancellation()
                            continuation.yield(.textDelta("token "))
                            try await Task.sleep(for: .milliseconds(2))
                        }
                    } catch {
                        await probe.terminate()
                        continuation.finish(throwing: error)
                    }
                }
                continuation.onTermination = { @Sendable _ in producer.cancel() }
            }
        })
        _ = await coordinator.submit("stream")
        for _ in 0..<200 {
            if await probe.entered { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        await coordinator.stop()
        for _ in 0..<200 {
            if await probe.terminated { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        let cancelled = await probe.terminated
        #expect(cancelled)
        await coordinator.unmount()
    }
    @Test func actualByteSequenceThrowsTruncatedAndHonorsTermination() async throws {
        let bytes = AsyncStream<Data> { continuation in
            continuation.yield(Data("data: {\"type\":\"text-delta\",\"delta\":\"partial\"}\n\n".utf8))
            continuation.finish()
        }
        var chunks: [UIAIChunk] = []
        var failure: UIAIChatError?
        do { for try await chunk in UIAIStreamParser.stream(bytes) { chunks.append(chunk) } } catch {
            failure = error as? UIAIChatError
        }
        #expect(chunks == [.textDelta("partial")] && failure == .truncated)
    }
    @Test func staleApprovalCompletionCannotResumeNewRequest() {
        var state = UIAIChatState()
        _ = state.submit("book")
        let first = request(&state)!
        _ = state.receive(.toolStart(id: "x", name: "calendar", approval: .init()), generation: first.generation)
        _ = state.receive(.finish, generation: first.generation)
        _ = state.finish(generation: first.generation)
        _ = state.decideTool("x", approved: true)
        let approval = state.takeEffects().compactMap {
            if case .approval(let r) = $0 { return r }
            return nil
        }.first!
        state.regenerate()
        let current = request(&state)!
        let stale = state.completeApproval(approval, result: .bool(true))
        #expect(!stale && state.generation == current.generation && state.messages.count == 1)
    }
    @Test func executionRejectsLateOldCancelsRequestsAndDuplicates() async throws {
        var state = UIAIChatState()
        _ = state.submit("old")
        let old = request(&state)!
        state.regenerate()
        let current = request(&state)!
        let execution = UIAIChatExecution()
        let probe = AIExecutionProbe()
        // The send generations share history after regenerate; distinct closures expose which one ran.
        await execution.execute(
            current, send: { _ in await probe.source("current") }, deliver: { await probe.receive($0) })
        for _ in 0..<200 {
            if await probe.started.contains("current") { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        await execution.cancel(generation: old.generation)
        await execution.execute(
            old, send: { _ in await probe.source("late-old") }, deliver: { await probe.receive($0) })
        await execution.execute(
            current, send: { _ in await probe.source("duplicate") }, deliver: { await probe.receive($0) })
        await probe.emit("current", .textDelta("kept"))
        await probe.close("current")
        for _ in 0..<200 {
            if await probe.ends.contains(current.generation) { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        let started = await probe.started
        let text = await probe.text[current.generation]
        let ended = await probe.ends
        #expect(started == ["current"] && text == "kept" && ended == [current.generation])
        await execution.unmount()
    }
    @Test func executionCancelBeforeExecutePreventsProviderEntry() async throws {
        var state = UIAIChatState()
        _ = state.submit("cancelled")
        let cancelled = request(&state)!
        let execution = UIAIChatExecution()
        let probe = AIExecutionProbe()
        await execution.cancel(generation: cancelled.generation)
        await execution.execute(
            cancelled, send: { _ in await probe.source("must-not-run") }, deliver: { await probe.receive($0) })
        state.regenerate()
        let newer = request(&state)!
        await execution.execute(newer, send: { _ in await probe.source("newer") }, deliver: { await probe.receive($0) })
        for _ in 0..<200 {
            if await probe.started.contains("newer") { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        await probe.emit("newer", .textDelta("new"))
        await probe.close("newer")
        for _ in 0..<200 {
            if await probe.ends.contains(newer.generation) { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        let started = await probe.started
        let output = await probe.text[newer.generation]
        #expect(started == ["newer"] && output == "new")
        await execution.unmount()
    }
    private func approval(_ label: String) -> UIAIChatState.ApprovalRequest {
        var state = UIAIChatState()
        _ = state.submit("book")
        let stream = request(&state)!
        _ = state.receive(
            .toolStart(id: "same-tool", name: "calendar", args: .string(label), approval: .init()),
            generation: stream.generation)
        _ = state.receive(.finish, generation: stream.generation)
        _ = state.finish(generation: stream.generation)
        _ = state.decideTool("same-tool", approved: true)
        return state.takeEffects().compactMap {
            if case .approval(let request) = $0 { return request }
            return nil
        }.first!
    }
    @Test func approvalCompletionReleasesJobsWithoutClearingReplacement() async throws {
        let execution = UIAIChatExecution()
        let probe = AIExecutionProbe()
        let old = approval("old")
        let replacement = approval("replacement")
        let handler: UIAIChatCoordinator.Approval = { tool, _ in await probe.wait(tool.args?.string ?? "") }
        await execution.executeApproval(old, handler: handler, deliver: { await probe.receive($0) })
        for _ in 0..<200 {
            if await probe.entered.contains("old") { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        await execution.executeApproval(replacement, handler: handler, deliver: { await probe.receive($0) })
        for _ in 0..<200 {
            if await probe.entered.contains("replacement") { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        await probe.resume("old")
        // The cancelled handler deliberately ignored cancellation until resumed.
        for _ in 0..<20 { await Task.yield() }
        let retained = await execution.pendingApprovalCount
        #expect(retained == 1)
        await probe.resume("replacement")
        for _ in 0..<200 {
            if await probe.approvalLabels.contains("replacement") { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        let remaining = await execution.pendingApprovalCount
        let labels = await probe.approvalLabels
        #expect(remaining == 0 && labels == ["replacement"])
        await execution.unmount()
    }
    @Test func approvalFailureAndTaggedCancellationReleaseJobs() async throws {
        let execution = UIAIChatExecution()
        let probe = AIExecutionProbe()
        let failed = approval("failed")
        await execution.executeApproval(
            failed, handler: { _, _ in throw UIAIChatError.provider("host failed") },
            deliver: { await probe.receive($0) })
        for _ in 0..<200 {
            if await probe.approvalLabels.contains("failed") { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        let afterFailure = await execution.pendingApprovalCount
        let errors = await probe.approvalErrors
        #expect(afterFailure == 0 && errors == ["host failed"])
        let pending = approval("cancelled")
        await execution.executeApproval(
            pending, handler: { tool, _ in await probe.wait(tool.args?.string ?? "") },
            deliver: { await probe.receive($0) })
        for _ in 0..<200 {
            if await probe.entered.contains("cancelled") { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        await execution.cancel(generation: pending.generation)
        let afterCancel = await execution.pendingApprovalCount
        await probe.resume("cancelled")
        for _ in 0..<20 { await Task.yield() }
        let labels = await probe.approvalLabels
        #expect(afterCancel == 0 && labels == ["failed"])
        await execution.unmount()
    }

    @Test func coordinatorResumesAfterApprovalInTheCompletedStreamsGeneration() async throws {
        let coordinator = UIAIChatCoordinator(
            send: { messages in
                AsyncThrowingStream { continuation in
                    if messages.last?.role == .assistant {
                        continuation.yield(.textDelta("Resumed"))
                    } else {
                        continuation.yield(.toolStart(id: "tool", name: "lookup", approval: .init()))
                    }
                    continuation.yield(.finish)
                    continuation.finish()
                }
            }, approval: { _, _ in .bool(true) })
        let submitted = await coordinator.submit("Lookup")
        #expect(submitted)
        for _ in 0..<200 {
            if await coordinator.snapshot().status == .ready { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        await coordinator.decideTool("tool", approved: true)
        for _ in 0..<200 {
            if await coordinator.snapshot().messages.last?.text == "Resumed" { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        let state = await coordinator.snapshot()
        #expect(state.messages.last?.text == "Resumed")
        #expect(await coordinator.pendingApprovalCount == 0)
        await coordinator.unmount()
    }

    @Test func coordinatorCancelsObsoleteApprovalAndPreservesReplacementLease() async throws {
        let probe = AIApprovalLifecycleProbe()
        let coordinator = UIAIChatCoordinator(
            send: { _ in await probe.reply() },
            approval: { tool, _ in
                let label = tool.args?.string ?? ""
                return await withTaskCancellationHandler(
                    operation: {
                        let value = await probe.pause(label)
                        await probe.signal("returned-" + label)
                        return value
                    }, onCancel: { Task { await probe.signal("cancelled-" + label) } })
            }, onChange: { await probe.observe($0) })
        let submitted = await coordinator.submit("book review")
        #expect(submitted)
        await probe.waitFor("ready-old")
        await coordinator.decideTool("shared", approved: true)
        await probe.waitFor("entered-old")
        await coordinator.regenerate()
        await probe.waitFor("cancelled-old")
        let afterRegenerate = await coordinator.pendingApprovalCount
        #expect(afterRegenerate == 0)
        await probe.waitFor("ready-replacement")
        await coordinator.decideTool("shared", approved: true)
        await probe.waitFor("entered-replacement")
        // The obsolete handler deliberately returns only after the same tool ID
        // has acquired a new job. Its cleanup must not erase that job's handle.
        await probe.resume("old")
        await probe.waitFor("returned-old")
        let replacementCount = await coordinator.pendingApprovalCount
        #expect(replacementCount == 1)
        await coordinator.unmount()
        await probe.waitFor("cancelled-replacement")
        await probe.resume("replacement")
        await probe.waitFor("returned-replacement")
        let afterUnmount = await coordinator.pendingApprovalCount
        let snapshot = await coordinator.snapshot()
        #expect(afterUnmount == 0 && !snapshot.mounted)
        let tools: [UIAIToolPart] =
            snapshot.messages.last?.parts.compactMap { part -> UIAIToolPart? in
                if case .tool(let tool) = part { return tool }
                return nil
            } ?? []
        #expect(tools.count == 1 && tools[0].args == .string("replacement") && tools[0].result == nil)
    }

}
