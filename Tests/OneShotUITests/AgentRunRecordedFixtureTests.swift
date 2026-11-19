import OneShotUI
import Testing

/// Expected values are pinned by v0.13 tests/unit/agentrun.test.tsx, not recomputed from the adapters.
struct AgentRunRecordedFixtureTests {
    @Test func sourceRecordedOtelTotalsAndFailuresMatch() {
        let run = UIAgentRunFixtures.run(.otel), totals = run.totals()
        #expect(run.id == "4bf92f3577b34da6a3ce929d0e0e4736" && run.name == "Support agent")
        #expect(run.spans.count == 12 && !run.spans.contains { $0.name.hasPrefix("GET ") })
        #expect(
            totals.durationMs == 11850 && totals.llmCalls == 5 && totals.toolCalls == 5
                && totals.errors == 1 && totals.running == 0)
        #expect(totals.tokens == .init(input: 10870, output: 701, cached: 6656))
        #expect(abs(totals.costUsd - 0.0119912) < 0.000000001)
        #expect(run.events.map(\.kind) == [.handoff, .error, .retry, .approval, .approval])
        #expect(run.events.map { $0.atMs - run.startedAt } == [4980, 7400, 7900, 7950, 9100])
        #expect(run.events.last?.detail?.contains("Dana") == true)
    }

    @Test func sourceRecordedAiSDKStepsAndLaneWaitsMatch() {
        let run = UIAgentRunFixtures.run(.aiSDK), totals = run.totals()
        #expect(
            run.spans.map(\.name) == [
                "Research assistant", "Step 1", "searchWeb", "recallNotes", "Step 2", "fetchPage",
                "fetchPage", "Step 3", "checkFacts", "saveNote", "Step 4",
            ])
        #expect(
            totals.durationMs == 19900
                && totals.tokens == .init(input: 21150, output: 966, cached: 13184))
        #expect(abs(totals.costUsd - 0.0423432) < 0.000000001)
        #expect(run.events.map(\.kind) == [.error])
        let nodes = run.laneNodes()
        #expect(nodes.count == 10 && nodes.filter { $0.parents.count == 2 }.count == 3)
        #expect(nodes[1].parents == [nodes[0].id] && nodes[2].parents == [nodes[0].id])
        #expect(nodes[3].parents == [nodes[1].id, nodes[2].id])
        #expect(nodes.allSatisfy { $0.group == "Research assistant" })
    }

    @Test func sourceRecordedLangGraphSubgraphsToolsHumanAndUsageMatch() {
        let run = UIAgentRunFixtures.run(.langgraph), totals = run.totals()
        #expect(run.id == "thread-7f3a" && run.name == "Trip planner" && run.spans.count == 21)
        #expect(
            !run.spans.contains {
                $0.name == "should_continue" || $0.name.hasPrefix("ChannelWrite")
            })
        #expect(run.spans.first { $0.name == "researcher" }?.kind == .agent)
        #expect(run.spans.first { $0.name == "Approve booking" }?.status == .ok)
        #expect(totals.durationMs == 23490 && abs(totals.costUsd - 0.0239352) < 0.000000001)
        #expect(run.events.map(\.kind) == [.handoff, .error, .approval, .approval, .handoff])
        #expect(
            run.spans.filter { $0.kind == .llm }.first?.attributes["timeToFirstTokenMs"]
                == .number(410))
        #expect(
            run.spans.first { $0.name == "search_flights" }?.error
                == #"Error: TimeoutError("flights API did not answer in 5 s")"#)
    }

    @Test func everyRecordedRunRoundTripsWithoutDuplicatingAutomaticEvents() throws {
        for source in UIAgentRunFixtures.Source.allCases {
            let run = UIAgentRunFixtures.run(source),
                back = try #require(UIAgentRun.fromEvents(run.updates()))
            #expect(back.spans == run.spans)
            #expect(back.events.map(\.id).sorted() == run.events.map(\.id).sorted())
            #expect(back.status == run.status && back.endedAt == run.endedAt)
            let wire = UIAgentRunWire.json(run), decoded = try #require(UIAgentRunWire.run(wire))
            #expect(UIAgentRunWire.json(decoded).canonicalText == wire.canonicalText)
        }
    }
}
