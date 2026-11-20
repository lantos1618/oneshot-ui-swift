import Foundation
import OneShotUI
import Testing

@Suite struct ControlMotionTests {
    @Test func selectionUsesASpringAndSettlesWithoutAnIdleLoop() {
        var spring = ControlSpring(0)
        spring.retarget(1, at: 0)
        var maximum = 0.0
        for frame in 1...120 {
            spring.advance(to: Double(frame) / 120)
            maximum = max(maximum, spring.value)
        }
        #expect(maximum > 1 && maximum < 1.1)
        #expect(spring.value == 1 && spring.velocity == 0 && !spring.isAnimating)
    }

    @Test func reversingMidFlightPreservesPositionAndVelocity() {
        var spring = ControlSpring(0)
        spring.retarget(2, at: 0)
        spring.advance(to: 0.12)
        let position = spring.value
        let velocity = spring.velocity
        #expect(position > 0 && velocity > 0)
        spring.retarget(0, at: 0.12)
        #expect(spring.value == position && spring.velocity == velocity)
        spring.advance(to: 0.13)
        #expect(spring.value > position)
        spring.advance(to: 2)
        #expect(spring.value == 0 && !spring.isAnimating)
    }

    @Test func springIsIndependentOfDisplayRefreshRate() {
        func sample(rate: Int) -> ControlSpring {
            var spring = ControlSpring(0)
            spring.retarget(100, at: 0)
            for frame in 1...rate / 5 { spring.advance(to: Double(frame) / Double(rate)) }
            return spring
        }
        let slow = sample(rate: 60)
        let fast = sample(rate: 120)
        var direct = ControlSpring(0)
        direct.retarget(100, at: 0)
        direct.advance(to: 0.2)
        #expect(abs(slow.value - fast.value) < 0.0000001)
        #expect(abs(slow.value - direct.value) < 0.0000001)
        #expect(abs(slow.velocity - fast.velocity) < 0.0000001)
    }

    @Test func reducedMotionAndRemovedControlsDoNotScheduleFrames() {
        var motion = ControlMotion()
        motion.beginFrame(at: 0)
        let initial = motion.value(0, for: "switch")
        #expect(initial == 0)
        motion.endFrame()
        #expect(!motion.isAnimating)
        motion.beginFrame(at: 0.1)
        let start = motion.value(1, for: "switch")
        #expect(start == 0)
        motion.endFrame()
        #expect(motion.isAnimating)
        motion.beginFrame(at: 0.2, reducedMotion: true)
        let reduced = motion.value(1, for: "switch")
        #expect(reduced == 1)
        motion.endFrame()
        #expect(!motion.isAnimating)
        motion.beginFrame(at: 0.3)
        _ = motion.value(0, for: "switch")
        motion.endFrame()
        #expect(motion.isAnimating)
        motion.beginFrame(at: 0.4)
        motion.endFrame()
        #expect(!motion.isAnimating)
    }

    @Test func badOrStaleTimesCannotCorruptPresentation() {
        var spring = ControlSpring(0)
        spring.retarget(1, at: 0)
        spring.advance(to: 0.1)
        let value = spring.value
        spring.advance(to: -10)
        spring.advance(to: .nan)
        spring.retarget(.infinity, at: 0.1)
        #expect(spring.value == value && spring.target == 1)
        spring.advance(to: 100)
        #expect(spring.value == 1 && spring.velocity.isFinite)
    }

}
