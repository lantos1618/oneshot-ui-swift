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

    @Test func presentationWindowCountsFirstFrameAndExpiresIdleFrames() {
        var samples = FrameSampleWindow()
        for index in 0..<60 {
            samples.record(at: 10 + Double(index) / 60, duration: 0.002)
        }
        let active = samples.snapshot(at: 10.99)
        #expect(active.fps == 60)
        #expect(abs((active.milliseconds ?? 0) - 2) < 0.001)
        let idle = samples.snapshot(at: 12)
        #expect(idle.fps == 0)
        #expect(idle.milliseconds == nil)
    }

    @Test func lateCallbacksKeepTheirEventTimeAndMissingTimingIsExcluded() {
        var samples = FrameSampleWindow()
        samples.record(at: 11, duration: 0.004)
        samples.record(at: 10.5)
        samples.record(at: 10.75, duration: -1)
        samples.record(at: 0)
        samples.record(at: 9.9, duration: 4)
        let active = samples.snapshot(at: 11)
        #expect(active.fps == 3)
        #expect(active.milliseconds == 4)
        #expect(samples.snapshot(at: 11.5).fps == 2)
    }
}
