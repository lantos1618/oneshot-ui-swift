import Foundation
import Testing

@testable import OneShotUI

@Suite("Binary source review regressions") struct UIBinaryReviewRegressionTests {
    func referenceEntropy(_ bytes: [UInt8], start: Int, end: Int) -> Double {
        guard end > start else { return 0 }
        var counts: [UInt8: Int] = [:]
        for byte in bytes[start..<end] { counts[byte, default: 0] += 1 }
        let n = Double(end - start)
        return counts.values.reduce(0.0) { sum, count in
            let p = Double(count) / n
            return sum - p * log2(p)
        }
    }
    @Test func rollingEntropyMatchesIndependentHistogramAcrossOverlapDisjointAndCenteredEdges() {
        let bytes = (0..<96).map { UInt8(($0 * $0 + 3 * $0) % 17) }
        let buffer = UIBinaryBuffer(bytes)
        let range = UIByteRange(7, 93)
        for centered in [false, true] {
            for step in [1, 5, 19] {
                let values = UIBinaryAlgorithms.entropyWindows(
                    buffer, windowSize: 13, step: step, centered: centered, range: range)
                #expect(values.count == (range.count - 1) / step + 1)
                for (i, value) in values.enumerated() {
                    let shift = centered ? Int(floor((Double(step) - 13) / 2)) : 0
                    let raw = i * step + shift
                    let a = max(0, min(range.count, raw))
                    let z = max(a, min(range.count, raw + 13))
                    let expected = referenceEntropy(bytes, start: range.start + a, end: range.start + z)
                    #expect(abs(Double(value) - expected) < 0.00001)
                }
            }
        }
    }
    func layer(_ map: UIByteMap) throws -> UIDrawingLayer {
        var list = DrawingList<ControlAction>(width: 200, height: 300)
        map.draw(id: "same-map", into: &list)
        return try #require(
            list.commands.compactMap {
                if case .layer(let layer) = $0 { return layer }
                return nil as UIDrawingLayer?
            }.first)
    }
    func canonical(_ commands: [DrawCommand]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(commands)
    }
    @Test func sharedBufferDifferentEntropyWindowsCannotReuseWrongLayerPixels() throws {
        let buffer = UIBinaryBuffer(
            [UInt8](repeating: 0, count: 128) + [UInt8](repeating: 255, count: 128) + [UInt8](repeating: 0, count: 256))
        var small = UIByteMap(buffer: buffer, order: 2, entropyWindow: 2, size: 128)
        var large = UIByteMap(buffer: buffer, order: 2, entropyWindow: 256, size: 128)
        let bounds = Rect(0, 0, 128, 260)
        let viewport = Rect(0, 0, 400, 400)
        small.prepare(id: "same-map", in: bounds, viewport: viewport, at: 0)
        large.prepare(id: "same-map", in: bounds, viewport: viewport, at: 0)
        let a = try layer(small)
        let b = try layer(large)
        #expect(small.metrics != large.metrics)
        #expect(a.id != b.id || a.revision != b.revision)
        #expect(try canonical(a.commands) != canonical(b.commands))
        let revision = small.geometryRevision
        small.prepare(id: "same-map", in: Rect(20, 30, 128, 260), viewport: viewport, at: 1)
        let warm = try layer(small)
        #expect(warm.id == a.id)
        #expect(warm.revision == a.revision)
        #expect(small.geometryRevision == revision)
        #expect(try canonical(warm.commands) == canonical(a.commands))
    }
    @Test func sameBytesAndSectionIDsWithChangedColorsInvalidateRetainedMap() throws {
        let buffer = UIBinaryBuffer([UInt8](repeating: 0, count: 512))
        let a = [UIBinarySection("same", offset: 0, size: 512, color: Ink(1, 0, 0))]
        let b = [UIBinarySection("same", offset: 0, size: 512, color: Ink(0, 0, 1))]
        var red = UIByteMap(buffer: buffer, sections: a, order: 2, defaultMode: .sections, size: 128)
        var blue = UIByteMap(buffer: buffer, sections: b, order: 2, defaultMode: .sections, size: 128)
        let bounds = Rect(0, 0, 128, 260)
        let viewport = Rect(0, 0, 400, 400)
        red.prepare(id: "same-map", in: bounds, viewport: viewport, at: 0)
        blue.prepare(id: "same-map", in: bounds, viewport: viewport, at: 0)
        let redLayer = try layer(red)
        let blueLayer = try layer(blue)
        #expect(redLayer.id != blueLayer.id || redLayer.revision != blueLayer.revision)
        #expect(try canonical(redLayer.commands) != canonical(blueLayer.commands))
    }
}
