import OneShotUI
import Testing

struct FrameIntervalHistoryTests {
    @Test func slowestIntervalSurvivesDownsamplingAndLateCallbacks() {
        var history = FrameIntervalHistory()
        for time in [10, 10.01, 10.06, 10.02, 10.07, 0, Double.nan] { history.record(at: time) }
        let peak = history.peaks(at: 11, bins: 5).max() ?? 0
        #expect(abs(peak - 40) < 0.0001)
        #expect(history.peaks(at: 16, bins: 5) == Array(repeating: 0, count: 5))
    }
    @Test func idleGapsAgeOutAfterFiveSeconds() {
        var history = FrameIntervalHistory()
        history.record(at: 1)
        history.record(at: 10)
        #expect(history.peaks(at: 10, bins: 2) == [0, 0])
    }
}
