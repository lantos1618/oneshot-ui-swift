import Foundation
import Testing

@testable import OneShotUI

struct SplitPaneTests {
    private let box = Rect(10, 20, 1000, 400), viewport = Rect(0, 0, 1400, 1000)
    @Test func responsiveOrientationUsesOwnWidthAndKeepsPercentage() throws {
        var split = UISplitPane(defaultSize: 26, min: 14, magnets: .standard)
        split.prepare(in: box, viewport: viewport, at: 0, reducedMotion: true)
        let wide = try #require(split.layout)
        #expect(wide.horizontal && wide.first == Rect(10, 20, 260, 400))
        #expect(wide.second.x == 269 && wide.divider.width == 7)
        #expect(wide.accessibility.orientation == "vertical" && wide.accessibility.value == 26)
        split.prepare(in: Rect(10, 20, 639, 560), viewport: viewport, at: 1, reducedMotion: true, coarse: true)
        let narrow = try #require(split.layout)
        #expect(!narrow.horizontal && narrow.first.height == 145.6 && narrow.divider.height == 32)
        #expect(narrow.accessibility.orientation == "horizontal" && split.size == 26)
        var forced = UISplitPane(stackBelow: 0)
        forced.prepare(in: Rect(0, 0, 100, 100), viewport: viewport, at: 0)
        #expect(forced.layout?.horizontal == true)
    }
    @Test func keysFollowSourceAxisReopeningAndMagnetDirections() {
        var split = UISplitPane(defaultSize: 26, min: 14, magnets: .standard)
        split.prepare(in: box, viewport: viewport, at: 0, reducedMotion: true)
        let home = split.key("Home", at: 1)
        let reopen = split.key("ArrowRight", at: 2)
        #expect(home && reopen && split.size == 14)
        let shift = split.key("ArrowRight", at: 3, modifiers: .shift)
        #expect(shift && split.size == 24)
        let pageUp = split.key("PageUp", at: 4)
        #expect(pageUp && abs(split.size - 100.0 / 3) < 1e-9)
        let next = split.key("ArrowUp", at: 5, modifiers: .command)
        #expect(next && split.size == 50)
        let previous = split.key("PageDown", at: 6)
        #expect(previous && abs(split.size - 100.0 / 3) < 1e-9)
        let orthogonal = split.key("ArrowUp", at: 7)
        let editing = split.key("End", at: 7, isEditing: true)
        #expect(!orthogonal && !editing)
        let option = split.key("ArrowRight", at: 8, modifiers: [.command, .option])
        #expect(option && abs(split.size - (100.0 / 3 + 2)) < 1e-9)
        let reset = split.key("Enter", at: 9)
        #expect(reset && split.size == 26)
    }
    @Test func dragCapturesWithoutJumpAndUpDoesNotApplyCoordinates() throws {
        var split = UISplitPane(defaultSize: 26, min: 14, magnets: .standard)
        split.prepare(in: box, viewport: viewport, at: 0, reducedMotion: true, id: "demo")
        let start = split.pointerDown(id: 7, x: 270, y: 50, at: 1)
        #expect(start && split.size == 26 && split.isCapturing && split.focusedID == nil)
        let effects = split.takeEffects()
        #expect(effects.contains(.capturePointer(7, true)) && effects.contains(.focus("demo.divider")))
        let wrong = split.pointerMove(id: 8, x: 510, y: 100, at: 2)
        #expect(!wrong && split.size == 26)
        let moved = split.pointerMove(id: 7, x: 509, y: 100, at: 3)
        #expect(moved && split.size == 50 && split.snapLabel == "Half")
        let ended = split.pointerUp(id: 7, x: 900, y: 100, at: 4)
        #expect(ended && split.size == 50 && !split.isCapturing)
        #expect(split.takeEffects().contains(.capturePointer(7, false)))
        let g = try #require(split.layout)
        #expect(g.accessibility.valueText == "50%, Half" && g.accessibility.keyShortcuts == "PageUp PageDown")
    }
    @Test func altAndSecondFingerBypassAndCancelledSubminimumSizeCloses() {
        var split = UISplitPane(defaultSize: 26, min: 14, magnets: .standard)
        split.prepare(in: box, viewport: viewport, at: 0, reducedMotion: true)
        _ = split.pointerDown(id: 1, x: 270, y: 50, touch: true, at: 1)
        _ = split.pointerMove(id: 1, x: 505, y: 100, modifiers: .option, at: 2)
        #expect(abs(split.size - 49.5) < 1e-9 && split.snapLabel == nil)
        _ = split.pointerMove(id: 1, x: 509, y: 100, additionalTouches: 1, at: 3)
        #expect(abs(split.size - 49.9) < 1e-9 && split.snapLabel == nil)
        _ = split.pointerMove(id: 1, x: 110, y: 100, modifiers: .option, at: 4)
        #expect(split.size == 10)
        let cancelled = split.pointerUp(id: 1, x: 110, y: 100, cancelled: true, at: 5)
        #expect(cancelled && split.size == 0)
        _ = split.key("ArrowRight", at: 6)
        #expect(split.size == 14)
        _ = split.pointerDown(id: 2, x: 150, y: 100, at: 7)
        _ = split.pointerMove(id: 2, x: 110, y: 100, modifiers: .option, at: 8)
        let release = split.pointerMove(id: 2, x: 900, y: 100, buttons: 0, at: 9)
        #expect(release && split.size == 0 && !split.isCapturing)
    }
    @Test func exactMinimumDoesNotCollapseAndMaximumClampsAfterCustomMagnet() {
        var split = UISplitPane(defaultSize: 26, min: 14, max: 60, magnets: .custom([.point(90, label: "Ninety")]))
        split.prepare(in: box, viewport: viewport, at: 0, reducedMotion: true)
        _ = split.pointerDown(x: 270, y: 50, at: 1)
        _ = split.pointerMove(x: 150, y: 50, at: 2)
        _ = split.pointerUp(x: 0, y: 0, at: 3)
        #expect(split.size == 14)
        _ = split.key("PageUp", at: 4)
        #expect(split.size == 60)
        _ = split.setValue(13.999, at: 5)
        #expect(split.size == 0)
    }
    @Test func motionDebouncedAnnouncementAndLifecycleAreFinite() {
        var split = UISplitPane(defaultSize: 26, min: 14, magnets: .standard)
        split.prepare(in: box, viewport: viewport, at: 0)
        _ = split.key("PageUp", at: 1)
        #expect(split.isAnimating && split.shownSize == 26)
        split.prepare(in: box, viewport: viewport, at: 1.3)
        #expect(!split.isAnimating && abs(split.shownSize - 100.0 / 3) < 1e-9)
        let x = 10 + 1000 * split.size / 100
        _ = split.pointerDown(id: 9, x: x, y: 40, at: 2)
        _ = split.pointerMove(id: 9, x: 510, y: 40, at: 3)
        _ = split.takeEffects()
        split.prepare(in: box, viewport: viewport, at: 3.34)
        #expect(!split.takeEffects().contains(.announce("Snapped to Half")))
        split.prepare(in: box, viewport: viewport, at: 3.35)
        #expect(split.takeEffects().contains(.announce("Snapped to Half")))
        split.unmount(at: 4)
        #expect(!split.isCapturing && !split.isAnimating && split.nextDeadline == nil && split.layout == nil)
        #expect(split.takeEffects() == [.capturePointer(9, false)])
        let after = split.reset(at: 5)
        #expect(!after)
    }
    @Test func drawUsesCachedGeometrySemanticsAndDoesNotMutateState() throws {
        var split = UISplitPane(defaultSize: 50, label: "Resize explorer", magnets: .standard)
        split.prepare(in: box, viewport: viewport, at: 0, reducedMotion: true)
        let revision = split.metricRevision
        var a = DrawingList<ControlAction>(width: 1400, height: 1000)
        var b = a
        split.draw(into: &a)
        split.draw(into: &b)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(try encoder.encode(a) == encoder.encode(b))
        #expect(split.metricRevision == revision && a.hits.count == 1)
        let hit = try #require(a.hits.first)
        #expect(hit.accessibility.role == .separator && hit.accessibility.orientation == .vertical)
        #expect(
            hit.accessibility.minimum == 0 && hit.accessibility.maximum == 85
                && hit.accessibility.valueDescription == "50%, Half")
        let invalid = split.pointerMove(x: .nan, y: 0, at: 1)
        let backwards = split.key("End", at: -1)
        #expect(!invalid && !backwards && split.size == 50)
    }
    @Test func hidingPaneReleasesCaptureAndDiscardsPendingSnapAnnouncement() {
        var split = UISplitPane(defaultSize: 26, min: 14, magnets: .standard)
        split.prepare(in: box, viewport: viewport, at: 0)
        let pressed = split.pointerDown(id: 9, x: 270, y: 50, at: 1)
        let moved = split.pointerMove(id: 9, x: 510, y: 50, at: 2)
        #expect(pressed && moved && split.isCapturing && split.isAnimating)
        _ = split.takeEffects()

        split.prepare(in: box, viewport: viewport, at: 2.1, available: false)
        let effects = split.takeEffects()
        #expect(!split.isCapturing && !split.isAnimating && split.nextDeadline == nil)
        #expect(split.shownSize == split.size && effects == [.capturePointer(9, false)])
        split.prepare(in: box, viewport: viewport, at: 2.5)
        #expect(split.takeEffects().isEmpty)
    }
    @Test func insideZoneAnnouncesOnEntryWithoutPostponingOrRepeatingDuringMovement() {
        var split = UISplitPane(
            defaultSize: 40, magnets: .custom([.zone(from: 40, to: 60, label: "Recommended", pull: .inside)]))
        split.prepare(in: box, viewport: viewport, at: 0, reducedMotion: true)
        _ = split.pointerDown(id: 3, x: 410, y: 50, at: 1)
        _ = split.pointerMove(id: 3, x: 460, y: 50, at: 2)
        _ = split.pointerMove(id: 3, x: 470, y: 50, at: 2.2)
        split.prepare(in: box, viewport: viewport, at: 2.35, reducedMotion: true)
        #expect(split.takeEffects().contains(.announce("In Recommended")))
        _ = split.pointerMove(id: 3, x: 480, y: 50, at: 3)
        split.prepare(in: box, viewport: viewport, at: 3.4, reducedMotion: true)
        #expect(!split.takeEffects().contains(.announce("In Recommended")))
        _ = split.pointerMove(id: 3, x: 210, y: 50, at: 4)
        _ = split.pointerMove(id: 3, x: 470, y: 50, at: 5)
        split.prepare(in: box, viewport: viewport, at: 5.35, reducedMotion: true)
        #expect(split.takeEffects().contains(.announce("In Recommended")))
        split.cancel(at: 6)
        let x = 10 + 1000 * split.size / 100
        _ = split.pointerDown(id: 4, x: x, y: 50, at: 7)
        _ = split.pointerMove(id: 4, x: 470, y: 50, at: 8)
        split.prepare(in: box, viewport: viewport, at: 8.35, reducedMotion: true)
        #expect(split.takeEffects().contains(.announce("In Recommended")))
    }

}
