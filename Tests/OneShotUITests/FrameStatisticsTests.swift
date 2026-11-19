import OneShotUI
import Testing

@Suite struct FrameStatisticsTests {
    @Test func measuresSubmittedFramesAndAverageCPUTime() {
        var statistics = FrameStatistics()
        statistics.record(at: 10, cpuDuration: 0.002)
        for frame in 1...60 {
            statistics.record(at: 10 + Double(frame) / 60, cpuDuration: 0.002)
        }
        #expect(abs(statistics.framesPerSecond - 60) < 0.001)
        #expect(abs(statistics.cpuMilliseconds - 2) < 0.001)
    }

    @Test func rejectsInvalidSamplesAndRestartsAfterClockReset() {
        var statistics = FrameStatistics()
        statistics.record(at: 10, cpuDuration: 0.001)
        statistics.record(at: .nan, cpuDuration: 0.001)
        statistics.record(at: 11, cpuDuration: -1)
        #expect(statistics.framesPerSecond == 0)
        statistics.record(at: 1, cpuDuration: 0.001)
        statistics.record(at: 2, cpuDuration: 0.003)
        #expect(statistics.framesPerSecond == 1)
        #expect(statistics.cpuMilliseconds == 3)
    }
    @Test func idleIntervalsPublishWithoutRenderingFrames() {
        var statistics = FrameStatistics()
        statistics.record(at: 10, cpuDuration: 0.001)
        statistics.record(at: 10.5, cpuDuration: 0.002)
        statistics.refresh(at: 11)
        #expect(statistics.framesPerSecond == 1)
        statistics.refresh(at: 12)
        #expect(statistics.framesPerSecond == 0)
        #expect(statistics.cpuMilliseconds == 0)
    }

}
