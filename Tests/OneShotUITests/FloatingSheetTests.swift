import Testing
import OneShotUI

struct FloatingSheetTests {
    let layout = UIFloatingSheetLayout(safe: Rect(0, 62, 440, 860))
    @Test func stopsAndAccessoryFadeMatchTheThreeRegions() {
        #expect(layout.minimizedHeight == 92)
        #expect(layout.compactHeight == 430)
        #expect(layout.top(for: .expanded) == 70)
        #expect(layout.accessoryOpacity(at: layout.top(for: .minimized)) == 1)
        #expect(layout.accessoryOpacity(at: layout.top(for: .compact)) == 0)
        #expect(layout.accessoryOpacity(at: layout.top(for: .expanded)) == 0)
        #expect(layout.contentOffset(at: layout.top(for: .minimized)) == -20)
    }
    @Test func bottomInsetIsConsumedOnceAndFullOpeningStaysBelowTheTopInset() {
        let sheet = UIFloatingSheetLayout(safe: Rect(0, 62, 440, 860), bottomSafeArea: 34)
        #expect(sheet.bottomEdge == 944)
        #expect(sheet.top(for: .minimized) + sheet.minimizedHeight == 944)
        #expect(sheet.top(for: .expanded) == 70)
        let keyboard = UIFloatingSheetLayout(safe: Rect(0, 62, 440, 544), bottomSafeArea: 0)
        #expect(keyboard.bottomEdge == 594)
    }
    @Test func directDragDoesNotLagOrRequireARenderer() {
        var motion = UIFloatingSheetMotion(layout: layout)
        motion.begin(at: 0)
        for point in 1...100 {
            motion.drag(translation: Double(point), layout: layout)
            #expect(
                motion.position == layout.constrainedTop(layout.top(for: .compact) + Double(point)))
        }
        #expect(motion.isDragging && !motion.isAnimating)
    }
    @Test func releaseSettlesAtBothRefreshRates() {
        func sample(_ rate: Int) -> Double {
            var motion = UIFloatingSheetMotion(layout: layout)
            motion.settle(to: .expanded, at: 0, layout: layout)
            for frame in 1...rate { motion.advance(to: Double(frame) / Double(rate)) }
            #expect(!motion.isAnimating)
            return motion.position
        }
        #expect(abs(sample(60) - sample(120)) < 0.0001)
        #expect(abs(sample(120) - layout.top(for: .expanded)) < 0.001)
    }
    @Test func interruptionBeginsAtTheVisiblePosition() {
        var motion = UIFloatingSheetMotion(layout: layout)
        motion.settle(to: .expanded, at: 0, layout: layout)
        motion.advance(to: 0.1)
        let position = motion.position
        motion.begin(at: 0.1)
        #expect(motion.position == position)
        motion.drag(translation: 30, layout: layout)
        #expect(motion.position == position + 30)
    }
    @Test func reductionAndVelocityStayFinite() {
        var motion = UIFloatingSheetMotion(layout: layout)
        motion.begin(at: 0)
        motion.end(velocity: 2000, at: 0.1, layout: layout, reducedMotion: true)
        #expect(motion.detent == .minimized && !motion.isAnimating)
        #expect(layout.destination(top: .nan, velocity: .infinity) == .compact)
        var spring = ControlSpring(1, velocity: .infinity)
        spring.retarget(0, at: 0)
        spring.advance(to: 2)
        #expect(spring.value.isFinite)
    }
}
