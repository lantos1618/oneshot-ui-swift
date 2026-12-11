import Foundation
import Testing

@testable import OneShotUI

struct MediaArtworkCacheTests {
    @Test func sourceSeaHasSkyAtTopAndOceanAtBottomInPreparedImageRowOrder() throws {
        var cache = UIMediaArtworkCache()
        let recipe = UIMediaArtwork.Recipe(kind: .sea, width: 80, height: 60, seed: 5, palette: 1)
        let prepared = cache.prepare(recipe)
        let pixels = try #require(prepared)
        let bytes = [UInt8](pixels.bytes)
        let top = 0
        let bottom = (pixels.height - 1) * pixels.width * 4
        // Deliberately asymmetric: an accidental CGContext/CGImage row flip
        // changes a light sky pixel into a dark ocean pixel at the texture top.
        #expect(pixels.width == 80 && pixels.height == 60 && bytes.count == 80 * 60 * 4)
        #expect(bytes[top] > 180 && bytes[top + 1] > 180 && bytes[top + 2] > 180)
        #expect(bytes[bottom] < 40 && bytes[bottom + 1] < 120 && bytes[bottom + 2] < 160)
        #expect(stride(from: 3, to: bytes.count, by: 4).allSatisfy { bytes[$0] == 255 })
    }
    @Test func opaqueTerrainBottomRowsHaveNoInternalStripSeams() throws {
        for kind in [UIMediaArtwork.Kind.mountains, .dunes] {
            var cache = UIMediaArtworkCache()
            let result = cache.prepare(
                .init(kind: kind, width: 130, height: 93, seed: 2, palette: 0))
            let pixels = try #require(result)
            let bytes = [UInt8](pixels.bytes)
            let row = (pixels.height - 2) * pixels.width * 4
            // Source final layer covers every bottom pixel with palette[4].
            // Filling separate antialiased quads leaves lighter boundary seams.
            for x in 1..<(pixels.width - 1) {
                let offset = row + x * 4
                #expect(
                    abs(Int(bytes[offset]) - 30) <= 1 && abs(Int(bytes[offset + 1]) - 41) <= 1
                        && abs(Int(bytes[offset + 2]) - 59) <= 1 && bytes[offset + 3] == 255)
            }
        }
    }
    @Test func immutableRecipeCacheDoesNoCommandOrRasterWorkOnWarmPrepare() throws {
        var cache = UIMediaArtworkCache()
        let recipe = UIMediaArtwork.Recipe(
            kind: .city, width: 400, height: 400, seed: 44, palette: 2)
        let cold = cache.prepare(recipe)
        let first = try #require(cold)
        let prepared = cache.preparationCount
        let commands = cache.commandPreparationCount
        let warm = cache.prepare(recipe)
        let second = try #require(warm)
        #expect(
            first.bytes == second.bytes && cache.preparationCount == prepared
                && cache.commandPreparationCount == commands)
        #expect(
            cache.pixels(forKey: recipe.key)?.bytes == first.bytes && cache.cachedCount == 1
                && cache.cachedBytes == 400 * 400 * 4)
    }
    @Test func countAndByteBoundsEvictLeastRecentWithoutSharedGlobalOwnership() {
        var cache = UIMediaArtworkCache(maximumBytes: 32 * 32 * 4 * 2, maximumCount: 2)
        var copy = cache
        let a = UIMediaArtwork.Recipe(kind: .abstract, width: 32, height: 32, seed: 1, palette: 0)
        let b = UIMediaArtwork.Recipe(kind: .abstract, width: 32, height: 32, seed: 2, palette: 0)
        let c = UIMediaArtwork.Recipe(kind: .abstract, width: 32, height: 32, seed: 3, palette: 0)
        let first = cache.prepare(a)
        let second = cache.prepare(b)
        let warm = cache.prepare(a)
        let third = cache.prepare(c)
        #expect(first != nil && second != nil && warm != nil && third != nil)
        #expect(
            cache.cachedCount == 2 && cache.cachedBytes == 32 * 32 * 4 * 2
                && cache.pixels(forKey: a.key) != nil && cache.pixels(forKey: b.key) == nil)
        #expect(copy.cachedCount == 0)
        let separate = copy.prepare(b)
        #expect(separate != nil && copy.cachedCount == 1 && cache.cachedCount == 2)
        let invalid = cache.prepare(.init(kind: .sea, width: 4097, height: 1, seed: 1, palette: 0))
        #expect(invalid == nil && cache.cachedCount == 2)
    }
}
