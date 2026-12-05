import Foundation
import Testing

@testable import OneShotUI

struct AgentRunViewTests {
    @Test func recordedSourcePayloadsAndAdapterContractsMatchPinnedRuns() throws {
        #expect(UIAgentRunFixtures.Source.allCases.map(\.rawValue) == ["otel", "ai-sdk", "langgraph"])
        #expect(UIAgentRunFixtures.Source.allCases.map(\.label) == ["OpenTelemetry", "AI SDK", "LangGraph"])
        #expect(
            UIAgentRunFixtures.otel["resourceSpans"]?.array?.first?["scopeSpans"]?.array?.first?["spans"]?.array?.count
                == 13)
        #expect(UIAgentRunFixtures.aiSDK["steps"]?.array?.count == 4)
        #expect(UIAgentRunFixtures.langGraph.array?.count == 47)
        let otel = UIAgentRunFixtures.run(.otel)
        let ai = UIAgentRunFixtures.run(.aiSDK)
        let lg = UIAgentRunFixtures.run(.langgraph)
        #expect(otel.spans.count == 12 && ai.spans.count == 11 && lg.spans.count == 21)
        #expect(otel.name == "Support agent" && ai.name == "Research assistant" && lg.name == "Trip planner")
        #expect(otel.totals().durationMs == 11850 && ai.totals().durationMs == 19900 && lg.totals().durationMs == 23490)
        #expect(otel.totals().tokens == UIAgentRun.Tokens(input: 10870, output: 701, cached: 6656))
        #expect(ai.totals().tokens == UIAgentRun.Tokens(input: 21150, output: 966, cached: 13184))
        #expect(abs(otel.totals().costUsd - 0.0119912) < 0.000000001)
        #expect(abs(ai.totals().costUsd - 0.0423432) < 0.000000001)
        #expect(abs(lg.totals().costUsd - 0.0239352) < 0.000000001)
        #expect(!otel.spans.contains { $0.name.hasPrefix("GET ") })
        #expect(!lg.spans.contains { $0.name == "should_continue" || $0.name.hasPrefix("ChannelWrite") })
        #expect(lg.spans.contains { $0.name == "Approve booking" && $0.kind == .human })
    }
    @Test func defaultTransitStationDispatchMatchesSourcePriorityAndHubs() throws {
        let run = UIAgentRunFixtures.run(.otel)
        let support = try #require(run.spans.first { $0.name == "Support agent" })
        let billing = try #require(run.spans.first { $0.name == "Billing agent" })
        #expect(UIAgentRunView.station(for: support, in: run) == .init("research", "Intake"))
        #expect(UIAgentRunView.station(for: billing, in: run) == .init("research", "Research"))
        let samples: [(UIAgentRun.SpanKind, String, UIAgentRunView.Stop?)] = [
            (.llm, "chat", .init("research", "Analyst")), (.retrieval, "search", .init("memory", "Recall")),
            (.human, "approval", .init("approvals", "Human")), (.chain, "route", nil),
            (.tool, "recallNotes", .init("memory", "Recall")), (.tool, "lookup_order", .init("payments", "Search")),
            (.tool, "issue_refund", .init("payments", "Pay agent")), (.tool, "sendEmail", .init("research", "Deploy")),
            (.tool, "saveNote", .init("payments", "Ledger")), (.tool, "checkFacts", .init("evals", "Grader")),
            (.tool, "unknown", .init("evals", "Evals")),
        ]
        for (kind, name, expected) in samples {
            let span = UIAgentRun.Span(id: name, kind: kind, name: name, startMs: 0)
            #expect(UIAgentRunView.station(for: span, in: run) == expected)
        }
    }
    @Test func actualRunTransitMarksErrorsStepsAndOverridesStayConsistent() throws {
        let run = UIAgentRunFixtures.run(.otel)
        let transit = UIAgentRunView.transitModel(run)
        #expect(transit.rows.count == 10 && transit.tokens.isEmpty)
        #expect(transit.marks.reduce(0) { $0 + $1.visits } == 12)
        #expect(transit.marks.first { $0.station == "Pay agent" }?.errors == 1)
        #expect(transit.rows.first { $0.span.name == "issue_refund" }?.agent == 2)
        let hidden = UIAgentRunView.transitModel(
            run, overrides: ["llm": .hidden, "lookup_order": .stop(.init("memory", "Recall"))])
        #expect(hidden.rows.filter { $0.span.kind == .llm }.allSatisfy { $0.stop == nil })
        #expect(hidden.rows.first { $0.span.name == "lookup_order" }?.stop == .init("memory", "Recall"))
        let fallback = UIAgentRunView.transitModel(run, overrides: ["issue_refund": .stop(.init("no-line", "no-stop"))])
        #expect(fallback.rows.first { $0.span.name == "issue_refund" }?.stop == .init("payments", "Pay agent"))
    }
    @Test func waterfallUsesActualTreeAndSyntheticRootWithoutCollidingWithCallerIDs() throws {
        let spans: [UIAgentRun.Span] = [
            .init(id: "\u{0}run", kind: .llm, name: "first", startMs: 100, endMs: 200, status: .ok),
            .init(
                id: "orphan", parentId: "absent", kind: .human, name: "second", startMs: 300, endMs: 400, status: .ok),
        ]
        let run = UIAgentRun(name: "Two roots", startedAt: 100, endedAt: 400, status: .ok, spans: spans)
        let view = UIAgentRunView(run: run)
        let trace = try #require(view.waterfall)
        #expect(trace.entries.count == 3 && Set(trace.entries.map { $0.span.id }).count == 3)
        #expect(trace.entries.first?.span.name == "Two roots")
        #expect(trace.entries.dropFirst().allSatisfy { $0.parent == 0 })
        #expect(trace.entries.last?.span.icon == .person)
        #expect(trace.entries.last?.span.kind == .tool)
    }
    @Test func lanesAreDerivedFromActualWaitDependenciesAndKeepSharedSelection() throws {
        let run = UIAgentRunFixtures.run(.aiSDK)
        let nodes = run.laneNodes()
        var view = UIAgentRunView(run: run, mode: .lanes)
        #expect(view.lanes.layout.rows.map { $0.node.id } == nodes.map(\.id))
        #expect(view.lanes.layout.direction == .up)
        let next = try #require(nodes.first { $0.parents.count > 1 })
        let selected = view.select(.span(next.id), at: 1)
        #expect(selected && view.lanes.selected == [next.id] && view.waterfall?.selected == next.id)
        let changed = view.setMode(.transit, at: 1)
        #expect(changed && view.selection == .span(next.id))
        let trace = view.setMode(.waterfall, at: 1)
        #expect(trace && view.waterfall?.selected == next.id)
    }
    @Test func activationPreservesCallerIDsAcrossSelectionRoutes() {
        let span = UIAgentRun.Span(id: "step.one", kind: .llm, name: "Model", startMs: 0)
        let event = UIAgentRun.Event(id: "note.one", kind: .note, atMs: 0, label: "Note")
        var view = UIAgentRunView(run: UIAgentRun(spans: [span], events: [event]), id: "custom.run")
        for mode in UIAgentRunView.Mode.allCases {
            let activated = view.activate("custom.run.\(mode.rawValue).row.\(span.id)", at: 1)
            #expect(activated)
            #expect(view.selection == .span(span.id))
        }
        let activatedEvent = view.activate("custom.run.waterfall.event.\(event.id)", at: 1)
        #expect(activatedEvent)
        #expect(view.selection == .event(event.id))
        let activatedUnknown = view.activate("custom.run.other.row.\(span.id)", at: 2)
        #expect(!activatedUnknown)
        #expect(view.lastTime == 1)
    }
    @Test func tokenGlidesUseSource340UnitsPerSecondAndSettleForReducedMotion() throws {
        let agent = UIAgentRun.Span(id: "agent", kind: .agent, name: "Agent", startMs: 0)
        let step = UIAgentRun.Span(id: "tool", parentId: "agent", kind: .tool, name: "searchWeb", startMs: 1)
        var run = UIAgentRun(name: "Actual", spans: [agent, step])
        var view = UIAgentRunView(run: run, mode: .transit)
        let bounds = Rect(0, 0, 1000, 1400)
        view.prepare(in: bounds, viewport: bounds, at: 0)
        #expect(view.displayedTransitTokens.first?.line == "payments")
        let before = try #require(view.displayedTransitTokens.first?.distance)
        run.spans[1].name = "issue_refund"
        view.replace(run: run, at: 0)
        view.prepare(in: bounds, viewport: bounds, at: 0.05)
        let after = try #require(view.displayedTransitTokens.first?.distance)
        #expect(abs(after - before - 17) < 0.000001)
        #expect(view.isAnimating)
        view.prepare(in: bounds, viewport: bounds, at: 0.1, reducedMotion: true)
        #expect(
            view.displayedTransitTokens.first?.distance
                == UIAgentTransitMap.stationPosition(line: "payments", station: "Pay agent"))
        #expect(!view.isAnimating)
    }
    @Test func sourceLimitWaterfallKeepsEverySpanAndEventPlusSyntheticRoot() throws {
        let spans = (0..<5000).map {
            UIAgentRun.Span(
                id: "s\($0)", kind: .llm, name: "Call", startMs: Double($0), endMs: Double($0) + 1, status: .ok)
        }
        let events = (0..<2000).map { UIAgentRun.Event(id: "e\($0)", kind: .note, atMs: Double($0), label: "Note") }
        let run = UIAgentRun(name: "Capacity", endedAt: 5001, status: .ok, spans: spans, events: events)
        let view = UIAgentRunView(run: run)
        let trace = try #require(view.waterfall)
        #expect(trace.entries.count == 5001 && trace.annotations.count == 2000)
    }
    @Test func prepareCachesNativeDrawingAndCanonicalInspectorAttributes() throws {
        let span = UIAgentRun.Span(
            id: "a", kind: .llm, name: "Model", startMs: 0, endMs: 20, status: .ok,
            attributes: ["z": .number(2), "a": .string("first")])
        var view = UIAgentRunView(run: UIAgentRun(name: "Run", endedAt: 20, status: .ok, spans: [span]))
        let chosen = view.select(.span("a"), at: 0)
        #expect(chosen)
        let bounds = Rect(20, 40, 700, view.recommendedHeight(width: 700))
        view.prepare(in: bounds, viewport: bounds, at: 0, reducedMotion: true)
        let revision = view.metricRevision
        var first = DrawingList<ControlAction>(width: 800, height: 1000)
        var second = DrawingList<ControlAction>(width: 800, height: 1000)
        view.draw(into: &first)
        view.draw(into: &second)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(try encoder.encode(first) == encoder.encode(second))
        #expect(view.metricRevision == revision)
        #expect(
            first.hits.contains {
                $0.value == "agent.run.details" && $0.accessibility.label?.contains("{\"a\":\"first\",\"z\":2}") == true
            })
        #expect(first.hits.allSatisfy { bounds.contains($0.rect) })
    }
    @Test func allRunViewsReportOnlyConsumedDeltaAtBoundaries() {
        let run = UIAgentRunFixtures.run(.langgraph)
        for mode in UIAgentRunView.Mode.allCases {
            var view = UIAgentRunView(run: run, mode: mode)
            let bounds = Rect(0, 0, 390, 360)
            view.prepare(in: bounds, viewport: bounds, at: 1, reducedMotion: true)
            let top = view.scrollResult(by: -100, at: 1)
            #expect(top.consumedVertical == 0 && top.remainderVertical == -100)
            let middle = view.scrollResult(by: 42, at: 1)
            #expect(middle.consumedVertical == 42 && middle.remainderVertical == 0)
            let end = view.scrollResult(by: 10000, at: 1)
            #expect(end.consumedVertical > 0 && end.consumedVertical < 10000)
            #expect(end.consumedVertical + end.remainderVertical == 10000)
            let bottom = view.scrollResult(by: 90, at: 1)
            #expect(bottom.consumedVertical == 0 && bottom.remainderVertical == 90)
        }
    }
    @Test func invalidClockAndRunNeverMutatePreparedState() {
        let run = UIAgentRunFixtures.run(.otel)
        var view = UIAgentRunView(run: run)
        view.prepare(in: Rect(0, 0, 700, 900), viewport: Rect(0, 0, 700, 900), at: 10, reducedMotion: true)
        let original = view.run
        let revision = view.modelRevision
        let time = view.lastTime
        var invalid = run
        invalid.spans[0].startMs = .nan
        view.replace(run: invalid, at: 11)
        view.replace(run: run, at: .nan)
        view.prepare(in: Rect(0, 0, 20, 20), viewport: Rect(0, 0, 20, 20), at: 9)
        let selected = view.select(.span(run.spans[0].id), at: 9)
        #expect(view.run == original && view.modelRevision == revision && view.lastTime == time && !selected)
    }
}
