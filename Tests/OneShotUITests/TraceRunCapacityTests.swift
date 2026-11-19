import Testing
import OneShotUI

struct TraceRunCapacityTests {
    @Test func completeAgentRunAndSyntheticRootRetainEveryEvent() throws {
        let root = UITraceSpan("root", "Run", kind: .agent, start: 0, duration: 6)
        let spans =
            [root]
            + (0..<5_000).map {
                UITraceSpan("s\($0)", "Step \($0)", parent: "root", start: 1, duration: 1)
            }
        let events = (0..<2_000).map {
            UITraceAnnotation("e\($0)", "Event \($0)", at: Double($0) / 1000)
        }
        let trace = try UITraceWaterfall(spans: spans, annotations: events)
        #expect(trace.entries.count == 5_001 && trace.annotations.count == 2_000)
        #expect(trace.entries.last?.span.id == "s4999" && trace.annotations.last?.id == "e1999")
    }
    @Test func capacityStillRejectsMoreThanTheRecordedRunAndSyntheticRootBudget() {
        let spans = (0..<5_002).map { UITraceSpan("s\($0)", "Step", start: 0, duration: 1) }
        let events = (0..<2_001).map { UITraceAnnotation("e\($0)", "Event", at: 0) }
        #expect(throws: UITraceError.capacity) { try UITraceWaterfall(spans: spans) }
        #expect(throws: UITraceError.capacity) {
            try UITraceWaterfall(spans: [], annotations: events)
        }
    }
}
