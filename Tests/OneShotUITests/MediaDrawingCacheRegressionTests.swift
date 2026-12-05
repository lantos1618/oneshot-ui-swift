import Foundation
import Testing

@testable import OneShotUI

struct MediaDrawingCacheRegressionTests {
    private func masonry(
        title: String = "Alpha", author: String = "Alex Lee", saved: Bool = false, coarse: Bool = false,
        busy: Bool = false
    ) -> UIMasonryGallery {
        let item = UIMasonryGallery.Item(
            id: .number(1), thumbnailKey: "same-thumb", title: title, category: "Nature", author: author, likes: 42,
            ratio: 1)
        var model = UIMasonryGallery(items: [item], defaultSaved: saved ? [.number(1)] : [], savingEnabled: true)
        let height = model.measure(width: 428, coarse: coarse)
        model.prepare(
            in: Rect(0, 0, 428, height), viewport: Rect(0, 0, 428, 1000), at: 0, reducedMotion: true, coarse: coarse)
        if busy {
            _ = model.activate(.save(.number(1)), at: 1)
            _ = model.measure(width: 428, coarse: coarse)
        }
        model.hover(model.id(for: .open(.number(1))), at: 1)
        model.prepare(
            in: Rect(0, 0, 428, height), viewport: Rect(0, 0, 428, 1000), at: 1, reducedMotion: true, coarse: coarse)
        return model
    }
    private func masonryLayers(_ model: UIMasonryGallery) -> [String: UIDrawingLayer] {
        var list = DrawingList<ControlAction>(width: 428, height: 1000)
        model.draw(into: &list)
        return Dictionary(
            uniqueKeysWithValues: list.commands.compactMap { command -> (String, UIDrawingLayer)? in
                if case .layer(let layer) = command { return (layer.id, layer) }
                return nil
            })
    }
    private func canonical(_ commands: [DrawCommand]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(commands)
    }
    private func lightbox(full: Bool = true, reduced: Bool = true, key: String = "thumb") -> UIImageLightbox {
        var model = UIImageLightbox()
        _ = model.present(
            items: [.init(id: .string("same"), thumbnailKey: key, fullKey: "full", title: "Image", ratio: 1.5)],
            index: 0, at: 0)
        model.prepare(viewport: Rect(0, 0, 900, 900), at: 0, reducedMotion: reduced)
        if full {
            model.advance(at: 1, reducedMotion: reduced)
            let effects = model.takeEffects()
            if let request = effects.compactMap({
                if case .requestImage(let r) = $0 { return r }
                return nil
            }).first {
                _ = model.completeImage(generation: request.generation, ready: true, at: 1)
            }
        }
        return model
    }
    private func imageLayer(_ model: UIImageLightbox) throws -> UIDrawingLayer {
        var list = DrawingList<ControlAction>(width: 900, height: 900)
        model.draw(into: &list)
        return try #require(
            list.commands.compactMap {
                if case .layer(let layer) = $0, layer.id.hasPrefix("lightbox.image.") { return layer }
                return nil
            }.first)
    }
    @Test func freshSameIDModelsCannotAliasSavedCoarseOrTextSnapshots() throws {
        let ordinary = masonry()
        let saved = masonry(saved: true)
        let coarse = masonry(coarse: true)
        let renamed = masonry(title: "Beta", author: "Bea Kim")
        #expect(
            ordinary.commandGeneration == saved.commandGeneration
                && ordinary.commandGeneration == coarse.commandGeneration
                && ordinary.commandGeneration == renamed.commandGeneration)
        let a = masonryLayers(ordinary)
        let b = masonryLayers(saved)
        let c = masonryLayers(coarse)
        let d = masonryLayers(renamed)
        #expect(a.count == 3 && Set(a.keys) == Set(b.keys) && Set(a.keys) == Set(c.keys) && Set(a.keys) == Set(d.keys))
        for key in a.keys {
            let original = try #require(a[key])
            #expect(
                original.revision != b[key]?.revision && original.revision != c[key]?.revision
                    && original.revision != d[key]?.revision)
        }
        let repeatModel = masonry()
        let repeatLayers = masonryLayers(repeatModel)
        for key in a.keys {
            let first = try #require(a[key])
            let second = try #require(repeatLayers[key])
            #expect(first.revision == second.revision)
            #expect(try canonical(first.commands) == canonical(second.commands))
        }
    }
    @Test func freshBusyModelsUseActualContentsDespiteIdenticalLocalCountersAndRequestGenerations() throws {
        let first = masonry(busy: true)
        let second = masonry(title: "Changed during reset", author: "Dana Ng", busy: true)
        let a = masonryLayers(first)
        let b = masonryLayers(second)
        #expect(
            first.commandGeneration == second.commandGeneration
                && first.saving[.number(1)]?.generation == second.saving[.number(1)]?.generation)
        #expect(a.count == 3 && Set(a.keys) == Set(b.keys))
        for key in a.keys { #expect(a[key]?.revision != b[key]?.revision) }
    }
    @Test func lightboxComposesOverlappingPixelsBeforeApplyingParentOpacityOnce() throws {
        var model = lightbox(reduced: false)
        model.navigate(to: 0, at: 2)
        model.advance(at: 2.125)
        let layer = try imageLayer(model)
        let images = layer.commands.compactMap { command -> Double? in
            if case .preparedImage(_, _, let opacity) = command { return opacity }
            return nil
        }
        #expect(
            model.presentationOpacity > 0 && model.presentationOpacity < 1 && layer.opacity == model.presentationOpacity
        )
        #expect(images == [1, 1])
        #expect(
            layer.commands.contains {
                if case .rounded(_, _, let ink) = $0 { return ink.r == 0.13 && ink.a == 1 }
                return false
            })
        #expect(
            layer.commands.contains {
                if case .rounded(_, _, let ink) = $0 { return ink.r == 0 && ink.a == 0.3 }
                return false
            })
        _ = try canonical(layer.commands)
    }
    @Test func imageReadinessAndKeysInvalidateWhilePureZoomPanReuseCanonicalPixels() throws {
        var model = lightbox()
        var before = try imageLayer(model)
        model.setZoom(2, at: 2, immediate: true)
        let down = model.pointerDown(id: 1, x: 450, y: 400, target: .image, at: 2)
        let moved = model.pointerMove(id: 1, x: 550, y: 500, at: 2)
        let after = try imageLayer(model)
        #expect(
            down && moved && before.id == after.id && before.revision == after.revision && before.width == after.width
                && before.height == after.height && before.destination != after.destination)
        #expect(try canonical(before.commands) == canonical(after.commands))
        let fallback = try imageLayer(lightbox(full: false))
        let other = try imageLayer(lightbox(full: false, key: "different-thumb"))
        #expect(fallback.id == before.id && fallback.revision != before.revision && fallback.revision != other.revision)
        before = after
        #expect(before.opacity == 1)
    }
}
