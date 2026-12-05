import Foundation
import OneShotUI
import Testing

struct AgentRunModelTests {
    private func json(_ text: String) throws -> UIAgentRunJSON { try UIAgentRunJSON(text: text) }

    @Test func reducerIsAValueAndKeepsHandoffsErrorsAndLateArrivals() throws {
        var reducer = UIAgentRunReducer()
        reducer.apply(.runStart(at: 100, id: "r", name: "Run"), nowMs: 999)
        let original = try #require(reducer.run)
        reducer.apply(
            [
                .spanStart(.init(id: "lead", kind: .agent, name: "Lead", startMs: 100)),
                .spanStart(.init(id: "sub", parentId: "lead", kind: .agent, name: "Helper", startMs: 200)),
                .spanStart(.init(id: "t", parentId: "sub", kind: .tool, name: "grep", startMs: 250)),
                .spanEnd(id: "t", endMs: 400, patch: .init(error: "exit 2")),
                .spanEnd(id: "t", endMs: 400, patch: .init(error: "exit 2")),
                .spanStart(.init(id: "late", kind: .chain, name: "Late arrival", startMs: 50)),
                .runEnd(at: 500),
            ], nowMs: 1000)
        let run = try #require(reducer.run)
        #expect(original.spans.isEmpty)
        #expect(run.startedAt == 50 && run.endedAt == 500 && run.status == .ok)
        #expect(run.events.map(\.id) == ["handoff:sub", "error:t"])
        #expect(run.spans.map(\.status) == [.ok, .ok, .error, .ok])
        #expect(run.events.first?.label == "Lead → Helper")
        let before = run
        reducer.apply(.spanEnd(id: "missing", endMs: 1), nowMs: 1000)
        #expect(reducer.run == before)
    }

    @Test func wireMergesOmittedStartFieldsInsteadOfReopeningCompletedSpan() throws {
        var reducer = UIAgentRunReducer()
        let start = try json(
            #"{"type":"span-start","span":{"id":"a","kind":"tool","name":"Search","startMs":10,"attributes":{"old":1}}}"#
        )
        let end = try json(
            #"{"type":"span-end","id":"a","endMs":30,"tokens":{"input":"12","output":2},"attributes":{"answer":{"ok":true}}}"#
        )
        let merge = try json(#"{"type":"span-start","span":{"id":"a","attributes":{"new":"value"}}}"#)
        reducer.apply(UIAgentRunWire.mapItem(start), nowMs: 10)
        reducer.apply(UIAgentRunWire.mapItem(end), nowMs: 30)
        reducer.apply(UIAgentRunWire.mapItem(merge), nowMs: 40)
        let span = try #require(reducer.run?.spans.first)
        #expect(
            span.kind == .tool && span.name == "Search" && span.startMs == 10 && span.endMs == 30 && span.status == .ok)
        #expect(span.tokens == .init(input: 12, output: 2))
        #expect(span.attributes["old"] == .number(1) && span.attributes["new"] == .string("value"))
        #expect(span.attributes["answer"] == .string(#"{"ok":true}"#))
    }

    @Test func capsAreUTF16BoundedAndAttributeObjectsStayDisplayData() throws {
        let many = String(repeating: "🙂", count: 1100)
        var reducer = UIAgentRunReducer()
        reducer.apply(
            .spanStart(
                .init(
                    id: "s", kind: .llm, name: many, model: many, startMs: .nan,
                    attributes: [
                        "long": .string(many), "array": .array((0..<90).map { .number(Double($0)) }),
                        "object": .object(["z": .number(2), "a": .number(1)]),
                    ])), nowMs: 0)
        let span = try #require(reducer.run?.spans.first)
        #expect(span.name.utf16.count == 301 && span.model?.utf16.count == 201)
        #expect(span.attributes["long"]?.string?.utf16.count == 2001)
        #expect(span.attributes["array"]?.array?.count == 50)
        #expect(span.attributes["object"] == .string(#"{"a":1,"z":2}"#))
        #expect(span.startMs.isFinite)
        for i in 1...UIAgentRun.Limits.spans {
            reducer.apply(.spanStart(.init(id: "\(i)", kind: .chain, name: "step", startMs: 0)), nowMs: 0)
        }
        #expect(reducer.run?.spans.count == 5000)
        reducer.apply(.spanUpdate(id: "s", patch: .init(name: "Still editable")), nowMs: 0)
        #expect(reducer.run?.spans.first?.name == "Still editable")
    }

    @Test func nearestAgentAndAncestorCyclesAreBounded() {
        let root = UIAgentRun.Span(id: "a", parentId: "b", kind: .agent, name: "A", startMs: 0)
        let nested = UIAgentRun.Span(id: "b", parentId: "a", kind: .chain, name: "B", startMs: 0)
        let run = UIAgentRun(spans: [root, nested])
        #expect(run.ancestors(of: nested).count == 64)
        #expect(run.nearestAgent(for: nested)?.id == "a")
        #expect(run.ancestors(of: nested, maximum: 0).isEmpty)
    }

    @Test func pricingUsesLongestPrefixCacheDiscountAndNeverInventsPrices() {
        let prices: UIAgentRun.Pricing = [
            "model": .init(input: 100, output: 100), "model-mini": .init(input: 2, output: 8, cachedInput: 0.5),
        ]
        let usage = UIAgentRun.Tokens(input: 1830, output: 96, cached: 1024)
        let cost = UIAgentRun.spanCost(model: "model-mini-2026", tokens: usage, pricing: prices)
        #expect(abs((cost ?? 0) - (806 * 2 + 1024 * 0.5 + 96 * 8) / 1e6) < 1e-12)
        #expect(UIAgentRun.spanCost(model: "unknown", tokens: usage, pricing: prices) == nil)
        #expect(UIAgentRun.spanCost(model: "model", tokens: nil, pricing: prices) == nil)
        #expect(
            UIAgentRun.spanCost(model: "model-mini", tokens: .init(input: 5, output: 0, cached: 500), pricing: prices)
                == 2.5e-6)
        let run = UIAgentRun(
            startedAt: 10,
            spans: [
                .init(id: "root", kind: .agent, name: "Root", startMs: 10, tokens: usage, costUsd: 100),
                .init(id: "llm", kind: .llm, name: "Call", startMs: 20, tokens: usage, costUsd: cost),
            ])
        let totals = run.totals(nowMs: 110)
        #expect(totals.durationMs == 100 && totals.tokens == .init(input: 1830, output: 96, cached: 1024))
        #expect(totals.costUsd == cost && totals.llmCalls == 1 && totals.running == 2)
    }

    @Test func lanesFanOutParallelToolsAndFanBackIn() {
        let spans: [UIAgentRun.Span] = [
            .init(id: "root", kind: .agent, name: "Research", startMs: 0, endMs: 40, status: .ok),
            .init(id: "l1", parentId: "root", kind: .llm, name: "Step 1", startMs: 0, endMs: 10, status: .ok),
            .init(id: "t1", parentId: "root", kind: .tool, name: "A", startMs: 10, endMs: 20, status: .ok),
            .init(id: "t2", parentId: "root", kind: .tool, name: "B", startMs: 10, endMs: 25, status: .ok),
            .init(id: "l2", parentId: "root", kind: .llm, name: "Step 2", startMs: 25, endMs: 40, status: .ok),
        ]
        let nodes = UIAgentRun(spans: spans).laneNodes()
        #expect(nodes.map(\.parents) == [[], ["l1"], ["l1"], ["t1", "t2"]])
        #expect(nodes.allSatisfy { $0.group == "Research" })
    }

    @Test func otlpHandlesNanosecondPrecisionSemanticConventionsFilteringAndTraceSelection() throws {
        let input = try json(
            #"[{"traceId":"t","spanId":"a","name":"invoke_agent Support","startTimeUnixNano":"1700000000000000000","endTimeUnixNano":"1700000003000000000","attributes":{"gen_ai.operation.name":"invoke_agent"}},{"traceId":"t","spanId":"b","parentSpanId":"a","name":"chat","startTimeUnixNano":"1700000000123000000","endTimeUnixNano":"1700000001923000000","attributes":[{"key":"gen_ai.operation.name","value":{"stringValue":"chat"}},{"key":"gen_ai.request.model","value":{"stringValue":"m"}},{"key":"gen_ai.usage.input_tokens","value":{"intValue":"100"}}]},{"traceId":"t","spanId":"http","parentSpanId":"b","name":"GET /x","startTimeUnixNano":"1700000000200000000","endTimeUnixNano":"1700000000300000000"},{"traceId":"other","spanId":"x","name":"Other","startTimeUnixNano":"1700000000000000000"}]"#
        )
        let run = UIAgentRunAdapters.fromOtel(input, options: .init(pricing: ["m": .init(input: 1, output: 2)]))
        #expect(UIAgentRunAdapters.otelTraceIds(input) == ["t", "other"])
        #expect(run.name == "Support" && run.id == "t" && run.status == .ok && run.spans.count == 2)
        #expect(run.spans[1].startMs - run.startedAt == 123)
        #expect(run.spans[1].endMs! - run.spans[1].startMs == 1800)
        #expect(run.spans[1].tokens == .init(input: 100, output: 0))
        #expect(run.spans[1].costUsd == 0.0001)
        let all = UIAgentRunAdapters.fromOtel(input, options: .init(include: .all))
        #expect(all.spans.count == 3)
        let dropped = UIAgentRunAdapters.fromOtel(
            input, options: .init(classify: { span, _ in span["spanId"]?.string == "b" ? .drop : .automatic }))
        #expect(dropped.spans.count == 1)
        let other = UIAgentRunAdapters.fromOtel(input, options: .init(traceId: "other"))
        #expect(other.status == .running && other.spans.count == 1)
        #expect(UIAgentRunAdapters.fromOtel(.object([:])).spans.isEmpty)
    }

    @Test func aiSDKResultKeepsParallelToolErrorsCachedUsageAndExactVersusInferredTiming() throws {
        let input = try json(
            #"{"response":{"id":"r","timestamp":"2026-11-04T09:12:30Z","modelId":"m"},"steps":[{"usage":{"inputTokens":100,"outputTokens":10,"inputTokenDetails":{"cacheReadTokens":25}},"content":[{"type":"tool-call","toolCallId":"x","toolName":"lookup","input":{"q":"a"}},{"type":"tool-error","toolCallId":"x","toolName":"lookup","error":"timeout"},{"type":"tool-call","toolCallId":"y","toolName":"other"}]},{"text":"Done","usage":{"prompt_tokens":110,"completion_tokens":20}}]}"#
        )
        let t0 = UIAgentRunAdapters.timeMs(.string("2026-11-04T09:12:30Z"))!
        let inferred = UIAgentRunAdapters.fromAISDKResult(input, options: .init(endedAt: .number(t0 + 3000)))
        #expect(inferred.spans.count == 5 && inferred.status == .ok)
        #expect(inferred.spans[1].attributes["timing"] == .string("inferred"))
        #expect(inferred.spans[2].status == .error && inferred.spans[2].error == "timeout")
        #expect(inferred.spans[2].startMs == inferred.spans[1].endMs)
        #expect(inferred.spans[2].endMs == inferred.spans[3].endMs)
        #expect(inferred.totals().tokens == .init(input: 210, output: 30, cached: 25))
        let exact = UIAgentRunAdapters.fromAISDKResult(
            input, options: .init(stepEnds: [.number(t0 + 1000), .number(t0 + 2000)]))
        #expect(exact.endedAt == t0 + 2000 && exact.spans[2].attributes["timing"] == nil)
    }

    @Test func aiSDKStreamingMapperTracksUsageApprovalsCancellationAndTerminalIdempotence() throws {
        var mapper = UIAgentRunAISDKMapper(pricing: ["m": .init(input: 1, output: 2)])
        var reducer = UIAgentRunReducer()
        let parts: [(Double, String)] = [
            (100, #"{"type":"start","messageId":"r"}"#), (110, #"{"type":"start-step"}"#),
            (120, #"{"type":"tool-input-start","toolCallId":"t","toolName":"lookup"}"#),
            (130, #"{"type":"tool-approval-request","toolCallId":"t"}"#),
            (140, #"{"type":"message-metadata","metadata":{"model":"m","usage":{"inputTokens":50,"outputTokens":4}}}"#),
            (150, #"{"type":"finish-step"}"#), (160, #"{"type":"abort"}"#),
        ]
        for (at, part) in parts {
            let events = mapper.map(try json(part), nowMs: at)
            reducer.apply(events, nowMs: at)
        }
        let run = try #require(reducer.run)
        #expect(run.status == .cancelled && run.spans.count == 3 && run.spans[2].status == .cancelled)
        #expect(run.spans[1].tokens == .init(input: 50, output: 4) && run.spans[1].model == "m")
        #expect(run.events.first?.kind == .approval)
        let ignored = mapper.map(try json(#"{"type":"finish"}"#), nowMs: 999)
        #expect(ignored.isEmpty)
    }

    @Test func aiSDKResultWithNoStepsKeepsExplicitEndTime() {
        let start = 1_800_000_000_000.0
        let end = start + 400
        let result: UIAgentRunJSON = .object(["steps": .array([])])
        let run = UIAgentRunAdapters.fromAISDKResult(
            result, options: .init(startedAt: .number(start), endedAt: .number(end)))
        #expect(run.startedAt == start && run.endedAt == end)
        #expect(run.spans.first?.endMs == end && run.totals().durationMs == 400)

        let earlier = UIAgentRunAdapters.fromAISDKResult(
            result, options: .init(startedAt: .number(start), endedAt: .number(start - 1)))
        #expect(earlier.endedAt == start)
    }

    @Test func langGraphResolvesSiblingApprovalsByRunID() throws {
        let events = try [
            #"{"event":"on_chain_start","run_id":"root","name":"LangGraph"}"#,
            #"{"event":"on_custom_event","run_id":"first","name":"approval_requested","parent_ids":["root"]}"#,
            #"{"event":"on_custom_event","run_id":"second","name":"approval_requested","parent_ids":["root"]}"#,
            #"{"event":"on_custom_event","run_id":"first","name":"approval_granted","parent_ids":["root"]}"#,
            #"{"event":"on_custom_event","run_id":"first","name":"approval_granted","parent_ids":["root"]}"#,
        ].map { try json($0) }
        var mapper = UIAgentRunLangGraphMapper()
        var reducer = UIAgentRunReducer()
        for (index, event) in events.enumerated() {
            let time = Double(index)
            reducer.apply(mapper.map(event, nowMs: time), nowMs: time)
        }
        let approvals = try #require(reducer.run).spans.filter { $0.kind == .human }
        #expect(approvals.map(\.id) == ["first:approval_requested", "second:approval_requested"])
        #expect(approvals.map(\.status) == [.ok, .running])
        #expect(approvals.map(\.endMs) == [3, nil])

        let rejection = try json(
            #"{"event":"on_custom_event","run_id":"second","name":"approval_rejected","parent_ids":["root"]}"#)
        reducer.apply(mapper.map(rejection, nowMs: 5), nowMs: 5)
        #expect(reducer.run?.spans.last?.status == .cancelled)
        #expect(reducer.run?.spans.last?.endMs == 5)
    }

    @Test func langGraphSkipsInternalRunnablesFindsNearestParentAndClosesOrphanedToolWithMessageError() throws {
        let texts = [
            #"{"event":"on_chain_start","run_id":"g","name":"LangGraph","parent_ids":[],"metadata":{"thread_id":"thread"}}"#,
            #"{"event":"on_chain_start","run_id":"n","name":"researcher","parent_ids":["g"],"metadata":{"langgraph_node":"researcher"}}"#,
            #"{"event":"on_chain_start","run_id":"skip","name":"RunnableSequence","parent_ids":["g","n"]}"#,
            #"{"event":"on_tool_start","run_id":"t","name":"search","parent_ids":["g","n","skip"],"data":{"input":{"q":"x"}}}"#,
            #"{"event":"on_chain_end","run_id":"n","name":"researcher","parent_ids":["g"],"data":{"output":{"messages":[{"kwargs":{"name":"search","status":"error","content":"Timeout\nmore details"}}]}}}"#,
            #"{"event":"on_chain_end","run_id":"g","name":"LangGraph","parent_ids":[]}"#,
        ]
        var mapper = UIAgentRunLangGraphMapper(options: .init(agentNodes: ["researcher"]))
        var reducer = UIAgentRunReducer()
        for (i, text) in texts.enumerated() {
            let t = Double(1000 + i * 100)
            let updates = mapper.map(try json(text), nowMs: t)
            reducer.apply(updates, nowMs: t)
        }
        let run = try #require(reducer.run)
        let tool = try #require(run.spans.first { $0.id == "t" })
        #expect(run.id == "thread" && run.spans.count == 3 && run.status == .ok)
        #expect(tool.parentId == "n" && tool.status == .error && tool.error == "Timeout" && tool.endMs == 1400)
        #expect(run.events.map(\.id) == ["error:t"])
    }

    @Test func framingHandlesSplitUTF8CRLFMultilineSSEDoneMalformedAndOversizedLines() throws {
        var nd = UIAgentRunStreamParser()
        let bytes = Array("{\"v\":\"🙂\"}\r\n{oops\n42".utf8)
        var values: [UIAgentRunJSON] = []
        for byte in bytes { values += nd.append(bytes: [byte]) }
        values += nd.finish()
        #expect(values == [.object(["v": .string("🙂")]), .number(42)])
        var sse = UIAgentRunStreamParser()
        let a = sse.append(": comment\r\nevent: item\r\ndata: {\"v\":\r\ndata: 1}\r\n\r\ndata: [DONE]\n\ndata: 2\n\n")
        #expect(a == [.object(["v": .number(1)])] && sse.ended)
        let after = sse.append("data: 3\n\n")
        #expect(after.isEmpty)
        var large = UIAgentRunStreamParser()
        let tooLarge = large.append(
            String(repeating: "x", count: UIAgentRun.Limits.lineChars + 10) + "\n{\"ok\":true}\n")
        #expect(tooLarge == [.object(["ok": .bool(true)])])
    }

    @Test func streamLifecycleReportsTruncationCoalescesCommitsAndRejectsStaleSources() throws {
        var state = UIAgentRunStreamState()
        let old = state.begin()
        let current = state.begin()
        state.receive([.runStart(at: 100)], source: old, nowMs: 100)
        #expect(state.run == nil)
        state.receive([.spanStart(.init(id: "a", kind: .agent, name: "A", startMs: 110))], source: current, nowMs: 110)
        state.receive([.spanStart(.init(id: "b", kind: .tool, name: "B", startMs: 120))], source: current, nowMs: 120)
        let effects = state.takeEffects()
        #expect(effects.filter { $0 == .requestCommit }.count == 1)
        #expect(effects.contains(.cancelSource(old)))
        state.committed()
        state.finish(source: current, nowMs: 999)
        #expect(
            state.closedEarly && state.status == .error && state.run?.status == .cancelled && state.run?.endedAt == 120)
        #expect(state.run?.spans.allSatisfy { $0.status == .cancelled } == true)
        let terminal = state.run
        state.receive([.runEnd(at: 10000)], source: current, nowMs: 10000)
        #expect(state.run == terminal)
        var keepOpen = UIAgentRunStreamState(endOnClose: false)
        let token = keepOpen.begin()
        keepOpen.receive([.runStart(at: 1)], source: token, nowMs: 1)
        keepOpen.finish(source: token, nowMs: 2)
        #expect(keepOpen.closedEarly && keepOpen.status == .error && keepOpen.run?.status == .running)
        let replacement = keepOpen.begin()
        _ = keepOpen.takeEffects()
        keepOpen.committed()
        keepOpen.show(terminal)
        keepOpen.receive([.runStart(at: 10000)], source: replacement, nowMs: 10000)
        #expect(keepOpen.status == .done && keepOpen.run == terminal && !keepOpen.closedEarly)
        #expect(keepOpen.takeEffects() == [.cancelSource(replacement), .requestCommit])
    }

    @Test func pollingRetriesThreeTimesAndReplayUsesCallerClockAndCanCancel() throws {
        var state = UIAgentRunStreamState()
        let token = state.begin()
        state.pollFailure("offline", source: token, nowMs: 0, intervalMs: 1)
        state.pollFailure("offline", source: token, nowMs: 100, intervalMs: 1)
        #expect(state.status == .connecting)
        state.pollFailure("offline", source: token, nowMs: 200, intervalMs: 1)
        #expect(state.status == .error && state.error == .source("offline"))
        let effects = state.takeEffects()
        #expect(effects.contains(.poll(source: token, deadlineMs: 100)))
        let run = UIAgentRun(
            id: "r", startedAt: 100, endedAt: 1100, status: .ok,
            spans: [
                .init(
                    id: "a", kind: .llm, name: "Call", startMs: 110, endMs: 1090, status: .ok,
                    tokens: .init(input: 10, output: 2))
            ])
        var replay = UIAgentRunReplay(source: run, speed: 2, nowMs: 2000)
        var reducer = UIAgentRunReducer()
        let first = replay.advance(nowMs: 2000)
        reducer.apply(first, nowMs: 2000)
        #expect(reducer.run?.startedAt == 2000 && !replay.isFinished)
        let rest = replay.advance(nowMs: 2500)
        reducer.apply(rest, nowMs: 2500)
        let back = try #require(reducer.run)
        #expect(
            replay.isFinished && back.endedAt == 2500 && back.spans.first?.startMs == 2005
                && back.spans.first?.tokens == .init(input: 10, output: 2))
        var cancelled = UIAgentRunReplay(source: run, nowMs: 0)
        cancelled.cancel()
        let none = cancelled.advance(nowMs: 9999)
        #expect(none.isEmpty && cancelled.isFinished)
        for update in run.updates() {
            let encoded = UIAgentRunWire.json(update)
            let decoded = try #require(UIAgentRunWire.update(encoded))
            #expect(UIAgentRunWire.json(decoded).canonicalText == encoded.canonicalText)
        }
    }
}

struct AgentRunDefensiveInputTests {
    @Test func eventLimitStillAllowsIdempotentReplacementAndTimeOrdering() throws {
        var reducer = UIAgentRunReducer()
        for i in 0..<2002 {
            reducer.apply(.event(.init(id: "e\(i)", kind: .note, atMs: Double(i), label: "note")), nowMs: 0)
        }
        reducer.apply(.event(.init(id: "e100", kind: .retry, atMs: -10, label: "changed")), nowMs: 0)
        let run = try #require(reducer.run)
        #expect(run.events.count == 2000 && run.events.first?.id == "e100" && run.events.first?.kind == .retry)
        #expect(!run.events.contains { $0.id == "e2001" })
    }

    @Test func finiteNumbersAndMalformedDeepJSONNeverReachTheModelAsInfinity() throws {
        #expect(UIAgentRunJSON.string("inf").number == nil && UIAgentRunJSON.string("1e9999").number == nil)
        #expect(UIAgentRunAdapters.timeMs(.number(-1)) == nil && UIAgentRunAdapters.timeMs(.string("junk")) == nil)
        #expect(UIAgentRunAdapters.timeMs(.string("1700000000123456789")) == 1700000000123.4568)
        #expect(UIAgentRunAdapters.timeMs(.string("1700000000123456")) == 1700000000123.456)
        #expect(UIAgentRunAdapters.timeMs(.number(1700000000.125)) == 1_700_000_000_125)
        let depth = String(repeating: "[", count: 100) + "0" + String(repeating: "]", count: 100)
        let parsed = try? UIAgentRunJSON(text: depth)
        #expect(parsed == nil)
        let cost = UIAgentRun.spanCost(
            model: "m", tokens: .init(input: .greatestFiniteMagnitude, output: .greatestFiniteMagnitude),
            pricing: ["m": .init(input: .greatestFiniteMagnitude, output: 1)])
        #expect(cost == nil)
        let update = UIAgentRunWire.update(try UIAgentRunJSON(text: #"{"type":"span-start","span":{"id":"s"}}"#))
        var reducer = UIAgentRunReducer()
        if let update { reducer.apply(update, nowMs: 1234) }
        #expect(reducer.run?.startedAt == 1234 && reducer.run?.spans.first?.startMs == 1234)
    }
}

struct AgentRunNullAliasTests {
    @Test func langGraphNullErrorEndsSuccessfullyAndNullAliasesFallThrough() throws {
        let events = try [
            #"{"event":"on_chain_start","run_id":"g","name":"Graph","metadata":{"thread_id":null,"run_id":"thread"}}"#,
            #"{"event":"on_chat_model_start","run_id":"m","name":"Call","parent_ids":["g"],"metadata":{"ls_model_name":null},"data":{"invocation_params":{"model":null,"model_name":"real-model"}}}"#,
            #"{"event":"on_chat_model_end","run_id":"m","parent_ids":["g"],"data":{"error":null,"output":{"usage_metadata":{"inputTokens":null,"input_tokens":12,"outputTokens":null,"completion_tokens":4}}}}"#,
            #"{"event":"on_chain_end","run_id":"g","data":{"error":null}}"#,
        ].map { try UIAgentRunJSON(text: $0) }
        let run = UIAgentRunAdapters.fromLangGraphEvents(events, nowMs: 1000)
        #expect(run.id == "thread" && run.status == .ok && run.events.isEmpty)
        #expect(run.spans.last?.status == .ok && run.spans.last?.error == nil && run.spans.last?.model == "real-model")
        #expect(run.spans.last?.tokens == .init(input: 12, output: 4))
    }
    @Test func aiSDKNullToolAliasesAndMetadataUseNextNonNullField() throws {
        var mapper = UIAgentRunAISDKMapper()
        var reducer = UIAgentRunReducer()
        let parts = try [
            #"{"type":"start","messageId":null}"#,
            #"{"type":"text-delta"}"#,
            #"{"type":"message-metadata","messageMetadata":null,"metadata":{"model":null,"modelId":"m","usage":{"inputTokens":1,"outputTokens":2}}}"#,
            #"{"type":"tool-start","toolCallId":null,"id":"t","toolName":null,"name":"search","input":null,"args":{"q":"yes"}}"#,
            #"{"type":"tool-result","toolCallId":null,"id":"t","output":null,"result":"found"}"#,
            #"{"type":"finish"}"#,
        ].map { try UIAgentRunJSON(text: $0) }
        for (i, part) in parts.enumerated() {
            let updates = mapper.map(part, nowMs: Double(i))
            reducer.apply(updates, nowMs: Double(i))
        }
        let run = try #require(reducer.run)
        let tool = try #require(run.spans.last)
        #expect(run.id == "run" && run.status == .ok && run.spans[1].model == "m")
        #expect(tool.id == "run:root:tool:t" && tool.name == "search" && tool.status == .ok)
        #expect(tool.attributes["input"] == .string(#"{"q":"yes"}"#) && tool.attributes["output"] == .string("found"))
    }
    @Test func generatedToolsWithNullIdsInputsOutputsAndErrorsUseAliases() throws {
        let result = try UIAgentRunJSON(
            text:
                #"{"steps":[{"toolCalls":[{"toolCallId":null,"id":"x","toolName":"search","input":null,"args":{"q":"yes"}}],"toolResults":[{"toolCallId":null,"id":"x","output":null,"result":false}]}]}"#
        )
        let run = UIAgentRunAdapters.fromAISDKResult(result, nowMs: 100)
        #expect(run.spans.last?.id == "ai-sdk-run:tool:x")
        #expect(run.spans.last?.attributes["input"] == .string(#"{"q":"yes"}"#))
        #expect(run.spans.last?.attributes["output"] == .bool(false))
        let wire = try UIAgentRunJSON(
            text: #"{"type":"span-start","span":{"id":"a","name":null,"parentId":null,"kind":"tool","startMs":1}}"#)
        let decoded = try #require(UIAgentRunWire.update(wire))
        let folded = try #require(UIAgentRun.fromEvents([decoded]))
        #expect(folded.spans.first?.name == "a" && folded.spans.first?.parentId == nil)
    }
}
