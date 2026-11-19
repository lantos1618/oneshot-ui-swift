import Foundation
import Testing
import OneShotUI

struct MasonryGalleryTests {
    private var items: [UIMasonryGallery.Item] {
        (0..<4).map {
            .init(
                id: .number(Double($0)), thumbnailKey: "thumb\($0)", fullKey: "full\($0)",
                title: "Image \($0)", category: $0 % 2 == 0 ? "Nature" : "City", author: "Alex Lee",
                likes: $0, ratio: $0 == 1 ? 2 : 1)
        }
    }
    private func ready(saved: [UIImageLightbox.ID]? = nil) -> UIMasonryGallery {
        var m = UIMasonryGallery(
            items: items, saved: saved, savingEnabled: true, loadMoreEnabled: true)
        let h = m.measure(width: 428)
        m.prepare(
            in: Rect(0, 0, 428, h), viewport: Rect(0, 0, 428, 1200), at: 0, reducedMotion: true)
        _ = m.takeEffects()
        return m
    }
    private func bytes(_ m: UIMasonryGallery) throws -> Data {
        var d = DrawingList<ControlAction>(width: 428, height: 1200)
        m.draw(into: &d)
        m.drawLightbox(into: &d)
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return try e.encode(d)
    }
    @Test func shortestColumnTiesAndHeightReservationMatchSource() throws {
        var m = ready()
        let g = try #require(m.layout)
        #expect(g.columns == 2 && g.gap == 8 && g.columnWidth == 210)
        #expect(
            g.tiles.map(\.column) == [0, 1, 0, 1] && g.tiles.map { $0.image.y } == [0, 0, 248, 458])
        #expect(g.targetHeight == 698)
        let old = g.tiles.map(\.image), height = m.height
        m.synchronizeItems(
            items.map {
                .init(
                    id: $0.id, thumbnailKey: "ready", fullKey: $0.fullKey, title: $0.title,
                    category: $0.category, author: $0.author, likes: $0.likes, ratio: $0.ratio)
            }, at: 1)
        _ = m.measure(width: 428)
        #expect(m.layout?.tiles.map(\.image) == old && m.height == height)
        _ = m.measure(width: 1038)
        #expect(m.layout?.columns == 5 && m.layout?.gap == 12 && m.layout?.columnWidth == 198)
    }
    @Test func firstFivePercentGateAndEmptyFilterAreReservedBeforeImages() throws {
        var m = UIMasonryGallery(items: items, categories: ["All", "Missing"])
        let h = m.measure(width: 428)
        m.prepare(in: Rect(0, 0, 428, h), viewport: Rect(0, 42, 428, 27), at: 0)
        #expect(!m.hasEntered && m.layout?.targetHeight == 698)
        m.prepare(
            in: Rect(0, 0, 428, h), viewport: Rect(0, 42, 428, 36), at: 1, reducedMotion: true)
        #expect(m.hasEntered)
        let filtered = m.activate(.filter("Missing"), at: 2)
        _ = m.measure(width: 428)
        #expect(filtered && m.visibleItems.isEmpty && m.layout?.targetHeight == 240)
    }
    @Test func concurrentSaveCompletionsUseLatestLocalIDsAndControlledOwnership() throws {
        var m = ready()
        let a = m.activate(.save(.number(0)), at: 1), b = m.activate(.save(.number(1)), at: 1)
        let r0 = try #require(m.saving[.number(0)]), r1 = try #require(m.saving[.number(1)])
        let second = m.completeSave(generation: r1.generation, success: true, at: 2),
            first = m.completeSave(generation: r0.generation, success: true, at: 2)
        #expect(a && b && first && second && Set(m.saved) == Set([.number(0), .number(1)]))
        var controlled = ready(saved: [.number(0)])
        let requested = controlled.activate(.save(.number(0)), at: 1),
            request = try #require(controlled.saving[.number(0)])
        controlled.synchronizeSaved([.number(0), .number(2)], at: 2)
        let
            completed = controlled.completeSave(
                generation: request.generation, success: true, at: 2),
            effects = controlled.takeEffects()
        #expect(requested && completed && controlled.saved == [.number(0), .number(2)])
        #expect(
            !effects.contains {
                if case .toast = $0 { return true }
                return false
            })  // successful unsave is silent
    }
    @Test func saveBusyFailureAndUnmountRejectDuplicateOrStaleCompletion() throws {
        var m = ready()
        let accepted = m.activate(.save(.number(0)), at: 1),
            request = try #require(m.saving[.number(0)]),
            duplicate = m.activate(.save(.number(0)), at: 1)
        let failed = m.completeSave(generation: request.generation, success: false, at: 2),
            effects = m.takeEffects()
        #expect(accepted && !duplicate && failed && m.saved.isEmpty)
        #expect(
            effects.contains(.toast(title: "Couldn’t save", description: "Image 0", tone: .bad)))
        let again = m.activate(.save(.number(0)), at: 3), next = try #require(m.saving[.number(0)])
        m.unmount(at: 4)
        let stale = m.completeSave(generation: next.generation, success: true, at: 5)
        #expect(again && !stale && m.saving.isEmpty && m.saved.isEmpty)
    }
    @Test func controlsAreSiblingsInSourceOrderAndDrawIsReadOnlyFinite() throws {
        let m = ready()
        var list = DrawingList<ControlAction>(width: 428, height: 1200)
        m.draw(into: &list)
        let opens = list.hits.filter { $0.value.contains(".open.") },
            saves = list.hits.filter { $0.value.contains(".save.") }
        #expect(
            opens.count == 4 && saves.count == 4
                && opens.map(\.accessibilityLabel).first == "Open Image 0, 0 likes, by Alex Lee")
        for (a, b) in zip(opens, saves) {
            #expect(a.accessibilityParentID == b.accessibilityParentID && a.value != b.value)
        }
        let first = try bytes(m), second = try bytes(m)
        #expect(first == second)
    }
    @Test func nonfiniteAndStaleInputsLeaveTheDrawingAndRequestsUnchanged() throws {
        var m = ready()
        let before = try bytes(m), time = m.lastTime
        let rejected = m.activate(.save(.number(0)), at: .nan)
        m.prepare(in: Rect(0, 0, 428, 900), viewport: Rect(0, 0, 428, 1200), at: .nan)
        m.synchronizeSaved([.number(1)], at: -1)
        m.hover("anything", at: .infinity)
        #expect(!rejected && m.lastTime == time && m.saving.isEmpty)
        #expect(try bytes(m) == before)
    }
}
