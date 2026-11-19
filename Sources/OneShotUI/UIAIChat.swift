import Foundation

public enum UIAIChatError: Error, Sendable, Equatable, LocalizedError {
    case truncated, unreadable
    case provider(String)
    public var errorDescription: String? {
        switch self {
        case .truncated: return "The reply was cut off before it finished."
        case .unreadable: return "The reply could not be read."
        case .provider(let text): return text.isEmpty ? "Something went wrong" : text
        }
    }
}
public enum UIAIChatStatus: String, Sendable { case ready, submitted, streaming, error }
/// Value state used by native render hosts and deterministic fixtures. The backend owns effects.
public struct UIAIChatState: Sendable {
    public struct Request: Sendable, Equatable {
        public let generation: UInt64, messages: [UIAIMessage], resume: Bool
    }
    public struct ApprovalRequest: Sendable, Equatable {
        public let generation: UInt64, messageID: String, tool: UIAIToolPart, approved: Bool
    }
    public enum Effect: Sendable, Equatable {
        case send(Request)
        case cancel(UInt64)
        case approval(ApprovalRequest)
        case finished(UIAIMessage)
        case error(String)
    }
    public private(set) var messages: [UIAIMessage], status: UIAIChatStatus = .ready,
        error: String?, generation: UInt64 = 0, mounted = true
    public var input = "", continueAfterApproval = true
    private var effects: [Effect] = [], deciding: Set<String> = []
    public init(messages: [UIAIMessage] = []) {
        self.messages = Array(messages.suffix(UIAIStream.messagesLimit))
    }
    public var busy: Bool { status == .submitted || status == .streaming }
    public mutating func setMessages(_ messages: [UIAIMessage]) {
        guard mounted else { return }
        self.messages = Array(messages.suffix(UIAIStream.messagesLimit))
        if status == .error {
            status = .ready
            error = nil
        }
    }
    private mutating func run(resume: Bool = false) {
        generation &+= 1
        error = nil
        status = .submitted
        if resume, messages.last?.role == .assistant {
            messages[messages.count - 1].status = .streaming
        }
        effects.append(.send(.init(generation: generation, messages: messages, resume: resume)))
    }
    @discardableResult public mutating func submit(
        _ text: String, files: [UIAIFilePart] = [], metadata: [String: UIAIValue]? = nil
    ) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard mounted, !busy, !text.isEmpty || !files.isEmpty else { return false }
        var parts = files.prefix(20).map { UIAIPart.file($0) }
        if !text.isEmpty {
            parts.append(.text(.init(text: UIAIStream.cap(text, UIAIStream.partChars))))
        }
        messages.append(.init(role: .user, parts: parts, status: .done, metadata: metadata))
        messages = Array(messages.suffix(UIAIStream.messagesLimit))
        input = ""
        run()
        return true
    }
    @discardableResult public mutating func receive(_ chunk: UIAIChunk, generation: UInt64) -> Bool
    {
        guard mounted, busy, generation == self.generation else { return false }
        status = .streaming
        messages = UIAIStream.apply(chunk, to: messages)
        if case .error(let text) = chunk { error = text }
        return true
    }
    @discardableResult public mutating func finish(
        generation: UInt64, failure: UIAIChatError? = nil
    ) -> Bool {
        guard mounted, generation == self.generation, busy else { return false }
        if let failure {
            messages = UIAIStream.apply(.error(failure.localizedDescription), to: messages)
            if failure == .truncated { messages[messages.count - 1].truncated = true }
        }
        if messages.last?.role == .assistant {
            if messages.last?.status == .streaming { messages[messages.count - 1].settle(.done) }
            let last = messages[messages.count - 1]
            if last.status == .error {
                status = .error
                error =
                    last.parts.compactMap {
                        if case .error(let s) = $0 { return s.isEmpty ? "Something went wrong" : s }
                        return nil
                    }.first
                effects.append(.error(error ?? "Something went wrong"))
            } else {
                status = .ready
                error = nil
            }
            effects.append(.finished(last))
        } else {
            status = .ready
            error = nil
        }
        return true
    }
    public mutating func stop() {
        guard mounted, busy else { return }
        effects.append(.cancel(generation))
        generation &+= 1
        if messages.last?.role == .assistant, messages.last?.status == .streaming {
            messages[messages.count - 1].settle(.done)
            messages[messages.count - 1].stopped = true
        } else if messages.last?.role == .user {
            messages.append(.init(role: .assistant, parts: [], status: .done, stopped: true))
        }
        status = .ready
        error = nil
        if let last = messages.last, last.role == .assistant { effects.append(.finished(last)) }
    }
    public mutating func regenerate() {
        guard mounted, let index = messages.lastIndex(where: { $0.role == .user }) else { return }
        if busy { effects.append(.cancel(generation)) }
        messages = Array(messages.prefix(index + 1))
        deciding = []
        run()
    }
    @discardableResult public mutating func decideTool(
        _ id: String, approved: Bool, hostHandles: Bool = true
    ) -> Bool {
        guard mounted, !deciding.contains(id),
            let mi = messages.lastIndex(where: {
                $0.parts.contains {
                    if case .tool(let t) = $0 { return t.id == id }
                    return false
                }
            }),
            let pi = messages[mi].parts.firstIndex(where: {
                if case .tool(let t) = $0 { return t.id == id && t.state == .awaitingApproval }
                return false
            }), case .tool(var tool) = messages[mi].parts[pi]
        else { return false }
        deciding.insert(id)
        tool.approval = .init(summary: tool.approval?.summary, approved: approved)
        tool.state = approved ? (hostHandles ? .running : .approved) : .denied
        messages[mi].parts[pi] = .tool(tool)
        let request = ApprovalRequest(
            generation: generation, messageID: messages[mi].id, tool: tool, approved: approved)
        if hostHandles {
            effects.append(.approval(request))
        } else {
            _ = completeApproval(request, result: nil)
        }
        return true
    }
    @discardableResult public mutating func completeApproval(
        _ request: ApprovalRequest, result: UIAIValue?, error: String? = nil
    ) -> Bool {
        guard mounted, request.generation == generation, deciding.contains(request.tool.id),
            let mi = messages.firstIndex(where: { $0.id == request.messageID }),
            let pi = messages[mi].parts.firstIndex(where: {
                if case .tool(let t) = $0 { return t.id == request.tool.id }
                return false
            }), case .tool(var tool) = messages[mi].parts[pi]
        else { return false }
        deciding.remove(tool.id)
        if let error {
            tool.state = .error
            tool.error = UIAIStream.cap(error, UIAIStream.errorChars)
        } else if request.approved, let result {
            tool.state = .done
            tool.result = result
        }
        messages[mi].parts[pi] = .tool(tool)
        let waiting = messages[mi].parts.contains {
            if case .tool(let t) = $0 {
                return t.state == .awaitingApproval || deciding.contains(t.id)
            }
            return false
        }
        if !waiting, continueAfterApproval, !busy, mi == messages.count - 1 { run(resume: true) }
        return true
    }
    public mutating func unmount() {
        guard mounted else { return }
        if busy { effects.append(.cancel(generation)) }
        generation &+= 1
        mounted = false
        deciding = []
    }
    public mutating func takeEffects() -> [Effect] {
        defer { effects = [] }
        return effects
    }
}

/// Executes an actual AsyncSequence, separate from drawing clocks. Task cancellation and
/// generation checks protect against late providers and late approval completions.
public actor UIAIChatCoordinator {
    public typealias Send =
        @Sendable ([UIAIMessage]) async throws -> AsyncThrowingStream<UIAIChunk, any Error>
    public typealias Approval = @Sendable (UIAIToolPart, Bool) async throws -> UIAIValue?
    public typealias Change = @Sendable (UIAIChatState) async -> Void
    private struct ApprovalJob: Sendable {
        let generation: UInt64, lease: UInt64, task: Task<Void, Never>
    }
    private var state: UIAIChatState, task: Task<Void, Never>?,
        approvalTasks: [String: ApprovalJob] = [:], approvalLease: UInt64 = 0
    private let send: Send, approval: Approval?, change: Change?
    public init(
        messages: [UIAIMessage] = [], send: @escaping Send, approval: Approval? = nil,
        onChange: Change? = nil
    ) {
        state = .init(messages: messages)
        self.send = send
        self.approval = approval
        change = onChange
    }
    public func snapshot() -> UIAIChatState { state }
    public var pendingApprovalCount: Int { approvalTasks.count }
    @discardableResult public func submit(
        _ text: String, files: [UIAIFilePart] = [], metadata: [String: UIAIValue]? = nil
    ) async -> Bool {
        let accepted = state.submit(text, files: files, metadata: metadata)
        await drain()
        return accepted
    }
    public func stop() async {
        state.stop()
        cancelObsoleteApprovals()
        await drain()
    }
    public func regenerate() async {
        state.regenerate()
        cancelObsoleteApprovals()
        await drain()
    }
    public func setMessages(_ messages: [UIAIMessage]) async {
        state.setMessages(messages)
        await drain()
    }
    public func decideTool(_ id: String, approved: Bool) async {
        _ = state.decideTool(id, approved: approved, hostHandles: approval != nil)
        await drain()
    }
    public func unmount() async {
        state.unmount()
        task?.cancel()
        cancelObsoleteApprovals()
        await drain()
    }
    private func cancelObsoleteApprovals() {
        for id in Array(approvalTasks.keys) {
            if let job = approvalTasks[id], !state.mounted || job.generation != state.generation {
                job.task.cancel()
                approvalTasks[id] = nil
            }
        }
    }
    private func consume(_ chunk: UIAIChunk, generation: UInt64) async {
        if state.receive(chunk, generation: generation) { await change?(state) }
    }
    private func ended(_ generation: UInt64, error: UIAIChatError?) async {
        _ = state.finish(generation: generation, failure: error)
        await drain()
    }
    private func removeApproval(_ request: UIAIChatState.ApprovalRequest, lease: UInt64) -> Bool {
        guard let job = approvalTasks[request.tool.id], job.generation == request.generation,
            job.lease == lease
        else { return false }
        approvalTasks[request.tool.id] = nil
        return true
    }
    private func approved(
        _ request: UIAIChatState.ApprovalRequest, lease: UInt64, result: UIAIValue?, error: String?
    ) async {
        guard removeApproval(request, lease: lease) else { return }
        if state.completeApproval(request, result: result, error: error) { await drain() }
    }
    private func cancelledApproval(_ request: UIAIChatState.ApprovalRequest, lease: UInt64) {
        _ = removeApproval(request, lease: lease)
    }
    private func drain() async {
        let effects = state.takeEffects()
        for effect in effects {
            switch effect {
            case .cancel:
                task?.cancel()
                task = nil
            case .send(let request):
                cancelObsoleteApprovals()
                task?.cancel()
                let send = self.send
                task = Task { [weak self] in
                    do {
                        let sequence = try await send(request.messages)
                        for try await chunk in sequence {
                            try Task.checkCancellation()
                            await self?.consume(chunk, generation: request.generation)
                            if case .error = chunk { break }
                        }
                        await self?.ended(request.generation, error: nil)
                    } catch is CancellationError {} catch {
                        await self?.ended(
                            request.generation,
                            error: (error as? UIAIChatError)
                                ?? .provider(error.localizedDescription))
                    }
                }
            case .approval(let request):
                guard state.mounted, request.generation == state.generation else { continue }
                approvalTasks[request.tool.id]?.task.cancel()
                approvalLease &+= 1
                let lease = approvalLease, callback = approval
                let job = Task { [weak self] in
                    do {
                        try Task.checkCancellation()
                        let result = try await callback?(request.tool, request.approved)
                        try Task.checkCancellation()
                        await self?.approved(
                            request, lease: lease, result: result ?? nil, error: nil)
                    } catch is CancellationError {
                        await self?.cancelledApproval(request, lease: lease)
                    } catch {
                        if Task.isCancelled {
                            await self?.cancelledApproval(request, lease: lease)
                        } else {
                            await self?.approved(
                                request, lease: lease, result: nil,
                                error: error.localizedDescription)
                        }
                    }
                }
                approvalTasks[request.tool.id] = ApprovalJob(
                    generation: request.generation, lease: lease, task: job)
            default: break
            }
        }
        await change?(state)
    }
}

/// Host execution adapter for an authoritative UIAIChatState in a render owner.
/// It emits generation-tagged values, so delivery can safely cross a main queue.
public actor UIAIChatExecution {
    public enum Event: Sendable {
        case chunk(generation: UInt64, UIAIChunk)
        case end(generation: UInt64, error: UIAIChatError?)
        case approval(UIAIChatState.ApprovalRequest, result: UIAIValue?, error: String?)
    }
    public typealias Deliver = @Sendable (Event) async -> Void
    private struct Job: Sendable { let generation: UInt64, lease: UInt64, task: Task<Void, Never> }
    private enum ApprovalOutcome: Sendable {
        case result(UIAIValue?)
        case failure(String)
        case cancelled
    }
    private var stream: Job?, approvals: [String: Job] = [:], mounted = true
    private var highWater: UInt64?, cancelledThrough: UInt64?, executedGeneration: UInt64?,
        lease: UInt64 = 0
    /// Int-only diagnostics; completed tasks and their captured arguments are released.
    public var pendingApprovalCount: Int { approvals.count }
    public init() {}
    private func eligible(_ generation: UInt64) -> Bool {
        mounted && (highWater.map { generation >= $0 } ?? true)
            && (cancelledThrough.map { generation > $0 } ?? true)
    }
    private func advance(to generation: UInt64) {
        guard highWater.map({ generation > $0 }) ?? true else { return }
        highWater = generation
        if let current = stream, current.generation < generation {
            current.task.cancel()
            stream = nil
        }
        for id in Array(approvals.keys) {
            if let job = approvals[id], job.generation < generation {
                job.task.cancel()
                approvals[id] = nil
            }
        }
    }
    public func execute(
        _ request: UIAIChatState.Request, send: @escaping UIAIChatCoordinator.Send,
        deliver: @escaping Deliver
    ) {
        guard eligible(request.generation), executedGeneration != request.generation else { return }
        advance(to: request.generation)
        executedGeneration = request.generation
        lease &+= 1
        let token = lease
        stream?.task.cancel()
        let task = Task { [weak self] in
            do {
                try Task.checkCancellation()
                let sequence = try await send(request.messages)
                try Task.checkCancellation()
                for try await chunk in sequence {
                    try Task.checkCancellation()
                    let accepted = await self?.emit(
                        chunk, generation: request.generation, lease: token, deliver: deliver)
                    if accepted != true { return }
                    if case .error = chunk { break }
                }
                try Task.checkCancellation()
                await self?.completeStream(
                    generation: request.generation, lease: token, error: nil, notify: true,
                    deliver: deliver)
            } catch is CancellationError {
                await self?.completeStream(
                    generation: request.generation, lease: token, error: nil, notify: false,
                    deliver: deliver)
            } catch {
                await self?.completeStream(
                    generation: request.generation, lease: token,
                    error: (error as? UIAIChatError) ?? .provider(error.localizedDescription),
                    notify: !Task.isCancelled, deliver: deliver)
            }
        }
        stream = Job(generation: request.generation, lease: token, task: task)
    }
    private func emit(_ chunk: UIAIChunk, generation: UInt64, lease: UInt64, deliver: Deliver) async
        -> Bool
    {
        guard eligible(generation), stream?.generation == generation, stream?.lease == lease else {
            return false
        }
        await deliver(.chunk(generation: generation, chunk))
        return true
    }
    private func completeStream(
        generation: UInt64, lease: UInt64, error: UIAIChatError?, notify: Bool, deliver: Deliver
    ) async {
        guard stream?.generation == generation, stream?.lease == lease else { return }
        stream = nil
        if notify, eligible(generation) {
            await deliver(.end(generation: generation, error: error))
        }
    }
    /// The returned task finishes after delivery or cancelled-job cleanup.
    @discardableResult public func executeApproval(
        _ request: UIAIChatState.ApprovalRequest, handler: @escaping UIAIChatCoordinator.Approval,
        deliver: @escaping Deliver
    ) -> Task<Void, Never>? {
        guard eligible(request.generation) else { return nil }
        advance(to: request.generation)
        approvals[request.tool.id]?.task.cancel()
        lease &+= 1
        let token = lease
        let task = Task { [weak self] in
            do {
                try Task.checkCancellation()
                let result = try await handler(request.tool, request.approved)
                try Task.checkCancellation()
                await self?.completeApproval(
                    request, lease: token, outcome: .result(result), deliver: deliver)
            } catch is CancellationError {
                await self?.completeApproval(
                    request, lease: token, outcome: .cancelled, deliver: deliver)
            } catch {
                await self?.completeApproval(
                    request, lease: token,
                    outcome: Task.isCancelled ? .cancelled : .failure(error.localizedDescription),
                    deliver: deliver)
            }
        }
        approvals[request.tool.id] = Job(generation: request.generation, lease: token, task: task)
        return task
    }
    private func completeApproval(
        _ request: UIAIChatState.ApprovalRequest, lease: UInt64, outcome: ApprovalOutcome,
        deliver: Deliver
    ) async {
        guard let job = approvals[request.tool.id], job.generation == request.generation,
            job.lease == lease
        else { return }
        approvals[request.tool.id] = nil
        guard eligible(request.generation) else { return }
        switch outcome {
        case .result(let value): await deliver(.approval(request, result: value, error: nil))
        case .failure(let error): await deliver(.approval(request, result: nil, error: error))
        case .cancelled: break
        }
    }
    /// A delayed cancellation may cancel only work at or below its generation.
    /// Recording the high-water mark also rejects execute(old) arriving later.
    public func cancel(generation: UInt64) {
        if highWater.map({ generation > $0 }) ?? true { highWater = generation }
        if cancelledThrough.map({ generation > $0 }) ?? true { cancelledThrough = generation }
        if let job = stream, job.generation <= generation {
            job.task.cancel()
            stream = nil
        }
        for id in Array(approvals.keys) {
            if let job = approvals[id], job.generation <= generation {
                job.task.cancel()
                approvals[id] = nil
            }
        }
    }
    /// Convenience for owners whose calls are already serialized. Cross-task hosts
    /// must use cancel(generation:) so an old cancellation cannot stop new work.
    public func cancel() { if let highWater { cancel(generation: highWater) } }
    public func unmount() {
        mounted = false
        stream?.task.cancel()
        stream = nil
        for job in approvals.values { job.task.cancel() }
        approvals = [:]
    }
}
