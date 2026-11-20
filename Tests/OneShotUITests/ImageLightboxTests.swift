import Foundation
import Testing

@testable import OneShotUI

struct ImageLightboxTests {
    private var items: [UIImageLightbox.Item] {
        [
            .init(
                id: .string("a"), thumbnailKey: "a.thumb", fullKey: "a.full", title: "A", meta: "Alex · Nature",
                ratio: 2), .init(id: .number(1), thumbnailKey: "b.thumb", fullKey: "b.full", title: "B", ratio: 0.75),
        ]
    }
    private func ready(origin: Bool = false, reduced: Bool = true) -> UIImageLightbox {
        var m = UIImageLightbox()
        _ = m.present(
            items: items, index: 0, origins: origin ? [.string("a"): Rect(10, 20, 100, 200)] : [:],
            restoreFocus: "open-a", at: 0)
        m.prepare(viewport: Rect(0, 0, 390, 844), insets: .init(top: 20, bottom: 12), at: 0, reducedMotion: reduced)
        return m
    }
    @Test func ratioFitSafeAreasAndModalEffectsAreIndependentOfGallery() throws {
        var m = ready()
        let g = try #require(m.layout)
        let effects = m.takeEffects()
        #expect(g.stage.y == 84 && g.stage.height == 618 && g.frame.width == 309 && g.frame.height == 618)
        #expect(g.controls[.previous] == nil && g.controls[.next] == nil)
        #expect(
            effects.contains(.scrollLock(true)) && effects.contains(.focusTrap(true))
                && effects.contains(.focus(.close)))
        m.prepare(viewport: Rect(0, 0, 1280, 900), at: 1, reducedMotion: true)
        #expect(m.layout?.controls[.previous] != nil && m.layout?.frame.width == 353)
    }
    @Test func indexRemainsControlledWrapsAndFullReadinessHasAGeneration() throws {
        var m = ready()
        m.advance(at: 1, reducedMotion: true)
        let initial = m.takeEffects()
        let request = try #require(
            initial.compactMap {
                if case .requestImage(let r) = $0 { return r }
                return nil
            }.first)
        let old = m.completeImage(generation: request.generation + 1, ready: true, at: 1)
        let ready = m.completeImage(generation: request.generation, ready: true, at: 1)
        #expect(!old && ready && m.fullReady)
        let moved = m.activate(.previous, at: 2)
        let effects = m.takeEffects()
        #expect(moved && m.index == 0 && effects.contains(.indexChanged(1)))
        m.synchronize(items: items, index: 1, at: 2)
        m.advance(at: 3, reducedMotion: true)
        let stale = m.completeImage(generation: request.generation, ready: true, at: 3)
        #expect(!stale && m.index == 1 && !m.fullReady)
        m.navigate(to: 2, at: 3)
        let wrapped = m.takeEffects()
        #expect(wrapped.contains(.indexChanged(0)))
    }
    @Test func zoomWheelAndPanFollowSourceWithoutInventedPanClamp() throws {
        var m = ready()
        let zoomed = m.wheel(delta: -1, x: 195, y: 300, at: 1)
        #expect(zoomed && abs(m.zoom - 1.15) < 0.000001)
        m.setZoom(4, at: 1, immediate: true)
        let down = m.pointerDown(id: 1, x: 195, y: 300, target: .image, at: 1)
        let moved = m.pointerMove(id: 1, x: 1195, y: 1300, at: 2)
        #expect(down && moved && m.panX == 1000 && m.panY == 1000 && m.zoom == 4)
        m.cancelPointers(at: 2)
        #expect(!m.isDragging && !m.isPinching)
        m.pinchZoom(to: 1.05, at: 3)
        m.endPinch(at: 3)
        #expect(m.zoom == 1 && m.panX == 0 && m.panY == 0)
    }
    @Test func twoPointersTakeOverPanAndSwipeThresholdsAreStrict() throws {
        var m = ready()
        _ = m.takeEffects()
        let first = m.pointerDown(id: 1, x: 150, y: 300, target: .image, kind: .touch, at: 1)
        let second = m.pointerDown(id: 2, x: 250, y: 300, target: .image, kind: .touch, at: 1)
        let changed = m.pointerMove(id: 2, x: 350, y: 300, at: 2)
        #expect(first && second && changed && m.isPinching && !m.isDragging && m.zoom == 2)
        m.pointerUp(id: 2, x: 350, y: 300, at: 2)
        m.cancelPointers(at: 2)
        m.setZoom(1, at: 2, immediate: true)
        _ = m.takeEffects()
        _ = m.pointerDown(id: 3, x: 195, y: 300, target: .image, kind: .touch, at: 3)
        m.pointerUp(id: 3, x: 135, y: 300, at: 3.2)
        let boundary = m.takeEffects()
        #expect(
            !boundary.contains {
                if case .indexChanged = $0 { return true }
                return false
            })
        _ = m.pointerDown(id: 4, x: 195, y: 300, target: .image, kind: .touch, at: 4)
        m.pointerUp(id: 4, x: 134, y: 300, at: 4.2)
        let beyond = m.takeEffects()
        #expect(beyond.contains(.indexChanged(1)))
    }
    @Test func closingRetainsModalUntilReturnOriginDeadlineThenRestoresHostFocus() throws {
        var m = ready(origin: true, reduced: false)
        m.advance(at: 1)
        _ = m.takeEffects()
        m.close(at: 2)
        #expect(m.phase == .closing && m.nextDeadline == 2.3)
        m.advance(at: 2.299)
        #expect(m.isPresented)
        m.advance(at: 2.3)
        let effects = m.takeEffects()
        #expect(
            !m.isPresented && effects.contains(.closeRequested) && effects.contains(.scrollLock(false))
                && effects.contains(.focusTrap(false)) && effects.contains(.restoreFocus("open-a")))
    }
    @Test func hiddenReducedAndInvalidInputDoNotCreateEndlessDecorativeDeadlines() throws {
        var m = ready()
        m.advance(at: 1, available: false, reducedMotion: true)
        _ = m.takeEffects()
        #expect(!m.isAnimating && m.nextDeadline == nil)
        let time = m.lastTime
        let zoom = m.zoom
        let phase = m.phase
        let invalid = m.pointerDown(id: 0, x: .nan, y: 10, target: .image, at: 2)
        m.prepare(viewport: Rect(0, 0, .nan, 900), at: 2)
        m.setZoom(.infinity, at: 2)
        m.close(at: .nan)
        #expect(!invalid && m.lastTime == time && m.zoom == zoom && m.phase == phase)
        var list = DrawingList<ControlAction>(width: 390, height: 844)
        m.draw(into: &list)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        _ = try encoder.encode(list)
    }
}
