import Foundation
import Metal
import Testing

@testable import OneShotUIMetal

@Suite(.enabled(if: ProcessInfo.processInfo.environment["ONESHOT_TEST_OFFSCREEN_METAL"] == "1"))
@MainActor struct MetalTextTexturesTests {
    @Test func resizeReusesOnlyFittingLines() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let cache = MetalTextTextures(device: device, resolveInk: { $0 })
        func label(_ width: Double) throws -> any MTLTexture {
            try #require(cache.textTexture("Window resize text", size: 14, mono: false, scale: 2, maxWidth: width))
        }
        let full = try label(300)
        let narrow = try label(60)
        let wider = try label(90)
        #expect(narrow.width < wider.width && wider.width < full.width)
        let resized = try label(400)
        let restored = try label(60)
        #expect(resized === full && restored === narrow)
        #expect(cache.rasterizationCount == 3)
        #expect(cache.cachedBytes == full.allocatedSize + narrow.allocatedSize + wider.allocatedSize)
    }

    @Test func budgetProtectsVisibleTexturesUntilTheFrameChanges() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let cache = MetalTextTextures(device: device, resolveInk: { $0 })
        let suffix = String(repeating: "Sample ", count: 20)
        func row(_ index: Int) throws -> any MTLTexture {
            try #require(cache.textTexture("\(index) \(suffix)", size: 20, mono: false, scale: 2, maxWidth: 1000))
        }
        cache.beginFrame()
        let first = try row(0)
        var bytes = first.allocatedSize
        var count = 1
        let limit = 32 * 1024 * 1024
        while bytes <= limit && count < 120 {
            bytes += try row(count).allocatedSize
            count += 1
        }
        try #require(bytes > limit)
        cache.trimTextCache()
        #expect(cache.cachedBytes == bytes)
        cache.beginFrame()
        _ = try row(0)
        cache.trimTextCache()
        #expect(cache.cachedBytes <= limit)
        let retained = try row(0)
        #expect(retained === first)
        #expect(cache.rasterizationCount == count)
        cache.removeAll()
        #expect(cache.cachedBytes == 0)
        _ = try row(0)
        #expect(cache.rasterizationCount == count + 1)
    }
}
