import Foundation
import CoreText
import Testing
import OneShotUI

struct LivePresenceTests {
    func cursor(_ x: Double, _ y: Double, id: String? = "bea", name: String = "Bea Kim")
        -> UILivePresence.Cursor
    { .init(id: id, name: name, color: .accent, x: x, y: y) }
    func presence() -> UILivePresence {
        var p = UILivePresence(
            cursors: [cursor(0.1, 0.2)], me: .init("Alex Lee", color: .accent), label: "Q4 planning"
        )
        p.prepare(width: 400)
        p.advance(at: 0, visible: true)
        return p
    }
    @Test func initialCursorSnapsAndStableIDSurvivesNameChanges() {
        var p = presence()
        #expect(p.displayedPosition(for: "bea") == .init(40, 40))
        p.synchronize(cursors: [cursor(0.9, 0.7, name: "Beatrice Kim")], me: p.me, at: 0)
        #expect(p.displayedPosition(for: "bea") == .init(40, 40) && p.isAnimating)
        p.advance(at: 0.05)
        let point = p.displayedPosition(for: "bea")!
        #expect(abs(point.x - 75.2) < 1e-8 && abs(point.y - 51) < 1e-8)
    }
    @Test func NewCursorSnapsWhileExistingGlidesAndRemovedKeysArePruned() {
        var p = presence()
        p.synchronize(
            cursors: [cursor(0.9, 0.8), cursor(0.7, 0.5, id: nil, name: "Dana Ng")], me: p.me, at: 0
        )
        #expect(
            p.displayedPosition(for: "Dana Ng") == .init(280, 100)
                && p.displayedPosition(for: "bea") == .init(40, 40))
        p.synchronize(cursors: [cursor(0.7, 0.5, id: nil, name: "Dana Ng")], me: p.me, at: 0)
        #expect(p.displayedPosition(for: "bea") == nil)
        let effects = p.takeEffects()
        #expect(effects.isEmpty)
    }
    @Test func ExponentialGlideClampsStalledFramesAndSettlesWithoutPermanentClock() {
        var p = presence()
        p.synchronize(cursors: [cursor(0.9, 0.8)], me: p.me, at: 0)
        p.advance(at: 10)
        #expect(abs(p.displayedPosition(for: "bea")!.x - 75.2) < 1e-8)
        for i in 1...160 { p.advance(at: 10 + Double(i) * 0.05) }
        #expect(p.displayedPosition(for: "bea") == .init(360, 160) && !p.isAnimating)
    }
    @Test func OffscreenStopsPixelsAndResumeHasNoElapsedDebt() {
        var p = presence()
        p.synchronize(cursors: [cursor(0.9, 0.8)], me: p.me, at: 0)
        p.advance(at: 0, visible: false)
        let before = p.displayedPosition(for: "bea")
        p.advance(at: 100, visible: false)
        #expect(!p.isAnimating && p.displayedPosition(for: "bea") == before)
        p.advance(at: 100, visible: true)
        #expect(p.displayedPosition(for: "bea") == before)
        p.advance(at: 100.05)
        #expect(abs(p.displayedPosition(for: "bea")!.x - 75.2) < 1e-8)
    }
    @Test func ReducedSnapsTargetsAndNormalMotionCannotReplay() {
        var p = presence()
        p.synchronize(cursors: [cursor(0.9, 0.8)], me: p.me, at: 0)
        p.advance(at: 0, reducedMotion: true)
        #expect(p.displayedPosition(for: "bea") == .init(360, 160) && !p.isAnimating)
        p.advance(at: 1, reducedMotion: false)
        #expect(!p.isAnimating)
    }
    @Test func ResizeKeepsDisplayedPixelsAndRetargetsToNewNormalizedDimensions() {
        var p = presence()
        p.prepare(width: 800, canvasHeight: 300)
        #expect(p.displayedPosition(for: "bea") == .init(40, 40) && p.isAnimating)
        p.advance(at: 0.05)
        #expect(
            abs(p.displayedPosition(for: "bea")!.x - 44.4) < 1e-8
                && abs(p.displayedPosition(for: "bea")!.y - 42.2) < 1e-8)
        p.advance(at: 0.05, reducedMotion: true)
        #expect(p.displayedPosition(for: "bea") == .init(80, 60))
    }
    @Test func ActualPointerNormalizesWithoutInventedTransportAndTouchLeavePersists() {
        var p = presence()
        let moved = p.pointerMove(.init(100, 50)), effects = p.takeEffects()
        #expect(moved && p.mine == .init(100, 50) && effects == [.cursorMoved(.init(0.25, 0.25))])
        p.pointerLeave(kind: .touch)
        let touch = p.takeEffects()
        #expect(touch.isEmpty && p.mine != nil)
        p.pointerLeave(kind: .mouse)
        let mouse = p.takeEffects()
        #expect(mouse == [.cursorMoved(nil)] && p.mine == nil)
        p.synchronize(cursors: p.cursors, me: nil, at: 0)
        let blocked = p.pointerDown(.init(30, 20))
        #expect(!blocked)
    }
    @Test func ZeroWidthUsesSourceDenominatorOneAndInvalidEventsDoNotPoisonState() {
        var p = presence()
        p.prepare(width: 0)
        let moved = p.pointerDown(.init(2, 4))
        let effects = p.takeEffects()
        #expect(moved && effects == [.cursorMoved(.init(2, 0.02))])
        let bad = p.pointerMove(.init(.nan, 5))
        p.advance(at: .infinity)
        p.synchronize(cursors: [], me: nil, at: -1)
        #expect(!bad && p.lastTime == 0 && p.cursors.count == 1)
    }
    @Test func DecorativeCursorsDoNotBecomeKeyboardTargetsAndCanvasAnnouncesAllNames() {
        let p = presence()
        var list = DrawingList<ControlAction>(width: 400, height: 240)
        p.draw(id: "test", in: Rect(0, 0, 400, 240), actionWidth: 32, into: &list)
        p.drawCursors(in: Rect(0, 0, 400, 240), into: &list)
        #expect(list.hits.allSatisfy { !$0.acceptsInput })
        #expect(
            list.hits.first { $0.value == "test.canvas" }?.accessibilityLabel?.contains(
                "Alex Lee and Bea Kim editing") == true)
        #expect(
            list.hits.filter { $0.value.contains("avatar") }.map(\.accessibilityLabel) == [
                "Bea Kim", "Alex Lee",
            ])
    }
    @Test func UnchangedMeasurementAndDrawingHaveStableCachesAndNoModelMutation() {
        var p = presence()
        let metric = p.metricRevision, geometry = p.geometryRevision,
            position = p.displayedPosition(for: "bea")
        for _ in 0..<30 {
            p.prepare(width: 400)
            var list = DrawingList<ControlAction>(width: 400, height: 240)
            p.draw(id: "test", in: Rect(0, 0, 400, 240), into: &list)
            p.drawCursors(in: Rect(0, 0, 400, 240), into: &list)
        }
        #expect(
            p.metricRevision == metric && p.geometryRevision == geometry
                && p.displayedPosition(for: "bea") == position)
    }
    @Test func OwnCursorKeepsSourceOpacityTransitionIncludingReducedMotion() {
        var p = presence()
        let moved = p.pointerMove(.init(20, 20), at: 0)
        #expect(moved && p.mineOpacity == 0 && p.isAnimating)
        p.advance(at: 0.075, reducedMotion: true)
        #expect(p.mineOpacity > 0 && p.mineOpacity < 1 && p.isAnimating)
        p.advance(at: 0.16, reducedMotion: true)
        #expect(p.mineOpacity == 1 && !p.isAnimating)
        p.pointerLeave(kind: .mouse, at: 0.16)
        p.advance(at: 0.23, reducedMotion: true)
        #expect(p.mine == nil && p.mineOpacity > 0 && p.isAnimating)
        p.advance(at: 0.32, reducedMotion: true)
        #expect(p.mineOpacity == 0 && !p.isAnimating)
    }

    @Test func CursorBadgeCachesTheSameBoldMetricThatItPaints() {
        var p = UILivePresence(cursors: [cursor(0.1, 0.2, name: "Alexandria Montgomery")])
        p.prepare(width: 500)
        var list = DrawingList<ControlAction>(width: 500, height: 240)
        p.drawCursors(in: Rect(0, 0, 500, 240), into: &list)
        let widths = list.commands.compactMap { command -> Double? in
            guard case .styledText(let rect, let runs, let size, _) = command,
                runs.first?.text == "Alexandria"
            else { return nil }
            let measured = CTLineGetTypographicBounds(
                CTLineCreateWithAttributedString(TextTypography.attributed(runs, size: size)), nil,
                nil, nil)
            return rect.width - measured
        }
        #expect(widths.count == 1 && widths[0] >= 0)
    }

}
