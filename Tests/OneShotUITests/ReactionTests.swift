import Foundation
import OneShotUI
import Testing

struct ReactionTests {
    @Test func starsFollowReferenceKeyframesAndStagger() {
        #expect(abs(UIReactionMotion.ratingScale(1, at: 10, began: 10) - 0.6) < 0.001)
        #expect(abs(UIReactionMotion.ratingScale(1, at: 10.2, began: 10) - 1.2) < 0.001)
        #expect(UIReactionMotion.ratingScale(1, at: 10.6, began: 10) == 1)
        #expect(abs(UIReactionMotion.ratingScale(5, at: 10.2, began: 10) - 0.6) < 0.001)
        #expect(UIReactionMotion.ratingScale(5, at: 10.2, began: 10, reduceMotion: true) == 1)
        #expect(UIReactionMotion.ratingScale(1, at: .infinity, began: 10) == 1)
    }
    @Test func hoverAndMotionPreserveSelectionAndTargets() {
        var resting = DrawingList<ControlAction>(width: 320, height: 100)
        var moving = resting
        UIRating.draw(3, id: "rating", in: Rect(10, 10, 260, 44), into: &resting)
        UIRating.draw(
            3, id: "rating", in: Rect(10, 10, 260, 44), hoveredValue: "rating.5", chosenAt: 2, at: 2.2, into: &moving)
        #expect(resting.hits.map(\.rect) == moving.hits.map(\.rect))
        #expect(moving.hits.filter { $0.accessibility.checked == true }.map(\.value) == ["rating.3"])
        var locked = DrawingList<ControlAction>(width: 320, height: 100)
        UIRating.draw(3, id: "rating", in: Rect(10, 10, 260, 44), readOnly: true, into: &locked)
        #expect(locked.hits.isEmpty)
    }
    @Test func likesStayAccurateAcrossRapidTogglesAndZero() {
        var state = UILikeState(count: 0)
        state.toggle(at: 1)
        #expect(state.count == 1 && state.previousCount == 0)
        state.toggle(at: 1.1)
        #expect(state.count == 0 && state.previousCount == 1)
        var liked = UILikeState(count: 148, liked: true)
        liked.toggle()
        #expect(liked.count == 147)
        let peak = UIReactionMotion.heart(at: 1.25, began: 1)
        #expect(abs(peak.scale - 1.45) < 0.001 && peak.angle < 0)
        #expect(UIReactionMotion.heart(at: 1.25, began: 1, reduceMotion: true).scale == 1)
    }
    @Test func confettiIsDeterministicDecorativeAndFinite() throws {
        func burst(_ time: Double, _ reduced: Bool = false) -> DrawingList<ControlAction> {
            var list = DrawingList<ControlAction>(width: 500, height: 400)
            UIConfetti.draw(
                x: 250, y: 200, began: 1, at: time, viewport: Rect(0, 0, 500, 400), reduceMotion: reduced, into: &list)
            return list
        }
        let a = burst(1.5)
        let b = burst(1.5)
        #expect(a.hits.isEmpty && a.commands.count == 122)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(try encoder.encode(a) == encoder.encode(b))
        #expect(burst(2.81).commands.isEmpty && burst(1.5, true).commands.isEmpty)
    }
}
