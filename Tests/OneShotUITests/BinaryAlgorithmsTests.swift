import Foundation
import Testing
import OneShotUI

struct BinaryAlgorithmsTests {
    @Test func exclusiveRangesMalformedAndOverflowingPublicArgumentsAreSafe() {
        #expect(UIByteRange(Int.min, Int.max).count == Int.max)
        #expect(UIByteRange(9, 2).count == 0)
        #expect(UIByteRange(-5, 30).clipped(to: 10) == UIByteRange(0, 10))
        #expect(!UIByteRange(2, 4).contains(4))
        let regions = UIBinaryAlgorithms.regions([8, 8], windowSize: Int.max, step: Int.max)
        #expect(regions.count == 1 && regions[0].range == UIByteRange(0, Int.max))
    }
    @Test func byteClassesSeparateInspectorCopyAndStringRules() {
        #expect(UIBinaryAlgorithms.classify(0) == .null)
        #expect(UIBinaryAlgorithms.classify(10) == .ascii)
        #expect(UIBinaryAlgorithms.classify(31) == .control)
        #expect(UIBinaryAlgorithms.classify(128) == .high)
        #expect(UIBinaryAlgorithms.format(Data([65, 9, 10, 255]), as: .text) == "A...")
    }
    @Test func rollingEntropyAgreesWithIndependentHistogramForOverlapsGapsAndPartialEdges() {
        let bytes = UIBinaryBuffer(
            (0..<777).map { UInt8(truncatingIfNeeded: ($0 * $0 + 11 * $0) / 7) })
        for window in [1, 17, 256, 1024] {
            for step in [1, 33, 512] {
                for centered in [false, true] {
                    let values = UIBinaryAlgorithms.entropyWindows(
                        bytes, windowSize: window, step: step, centered: centered)
                    #expect(values.count == (bytes.count - 1) / step + 1)
                    for i in values.indices {
                        let raw = i * step + (centered ? Int(floor(Double(step - window) / 2)) : 0),
                            lo = max(0, raw), hi = max(lo, min(bytes.count, raw + window)),
                            expected = UIBinaryAlgorithms.entropy(bytes, start: lo, end: hi)
                        #expect(abs(Double(values[i]) - expected) < 0.000002)
                    }
                }
            }
        }
        #expect(UIBinaryAlgorithms.entropy(UIBinaryBuffer(Array(UInt8.min...UInt8.max))) == 8)
    }
    @Test func entropyRegionsMergeOnlyAllowedGapsAndIncludeBridgeInMean() {
        let regions = UIBinaryAlgorithms.regions(
            [7.5, 1, 7.25, 0, 0, 8], windowSize: 4, step: 2, threshold: 7.2, length: 12, gap: 1)
        #expect(regions.count == 2)
        #expect(regions[0].range == UIByteRange(0, 8))
        #expect(abs(regions[0].mean - (7.5 + 1 + 7.25) / 3) < 1e-9)
        #expect(regions[1].range == UIByteRange(10, 12))
    }
    @Test func hilbertCurveHasExactFirstOrderAndAdjacentInvertibleCells() {
        let first = (0..<4).map { UIBinaryAlgorithms.hilbertXY(order: 1, distance: $0) }
        #expect(first.map(\.x) == [0, 0, 1, 1] && first.map(\.y) == [0, 1, 1, 0])
        for order in [2, 5, 7, 9] {
            let n = 1 << order
            var previous = (x: 0, y: 0)
            for d in 0..<(n * n) {
                let xy = UIBinaryAlgorithms.hilbertXY(order: order, distance: d)
                #expect(UIBinaryAlgorithms.hilbertDistance(order: order, x: xy.x, y: xy.y) == d)
                if d > 0 { #expect(abs(xy.x - previous.x) + abs(xy.y - previous.y) == 1) }
                previous = xy
            }
        }
    }
    @Test func wildcardOverlapAndOffsetsPreserveSourceGrammar() {
        let buffer = UIBinaryBuffer([65, 65, 65, 0, 66])
        #expect(UIBinaryAlgorithms.parseHexPattern("0x41, \\x41 ??") == [65, 65, -1])
        #expect(UIBinaryAlgorithms.parseHexPattern("4?") == nil)
        #expect(UIBinaryAlgorithms.search(buffer, pattern: [65, 65]) == [0, 1])
        #expect(UIBinaryAlgorithms.search(buffer, pattern: [-1, 0]) == [2])
        let sections = [UIBinarySection(".x", offset: 16, size: 32, virtualAddress: 0x400010)]
        #expect(UIBinaryAlgorithms.parseOffset("10", size: 100) == 16)
        #expect(UIBinaryAlgorithms.parseOffset("#10", size: 100) == 10)
        #expect(UIBinaryAlgorithms.parseOffset("- 4h", size: 100, cursor: 20) == 16)
        #expect(UIBinaryAlgorithms.parseOffset("400018", size: 100, sections: sections) == 24)
        #expect(UIBinaryAlgorithms.parseOffset(".x", size: 100, sections: sections) == nil)
        #expect(UIBinaryAlgorithms.parseOffset("+1", size: 100, cursor: Int.max) == nil)
    }
    @Test func stringsFindBothUTF16PhasesAndRetainActualByteLengthWhenTextIsCapped() {
        let buffer = UIBinaryBuffer([
            0, 65, 0, 66, 0, 67, 0, 68, 0, 0, 0, 65, 66, 67, 68, 69, 70, 0,
        ])
        let strings = UIBinaryAlgorithms.findStrings(buffer, maximumLength: 3)
        #expect(
            strings.contains {
                $0.offset == 1 && $0.length == 8 && $0.encoding == .utf16le && $0.text == "ABC"
            })
        #expect(
            strings.contains {
                $0.offset == 11 && $0.length == 6 && $0.encoding == .ascii && $0.text == "ABC"
            })
    }
    @Test func UTF16RunFlushesAtExactEOFInEitherPhaseAndBoundedRange() {
        let even = UIBinaryAlgorithms.findStrings(
            UIBinaryBuffer([65, 0, 66, 0, 67, 0, 68, 0]), encodings: [.utf16le])
        #expect(even.count == 1 && even[0].text == "ABCD" && even[0].length == 8)
        let odd = UIBinaryAlgorithms.findStrings(
            UIBinaryBuffer([255, 65, 0, 66, 0, 67, 0, 68, 0]), encodings: [.utf16le])
        #expect(odd.count == 1 && odd[0].offset == 1 && odd[0].length == 8)
        let bounded = UIBinaryAlgorithms.findStrings(
            UIBinaryBuffer([255, 65, 0, 66, 0, 67, 0, 68, 0, 255]), encodings: [.utf16le], start: 1,
            end: 9)
        #expect(bounded.count == 1 && bounded[0].offset == 1 && bounded[0].length == 8)
    }
    @Test func inspectorFloatUsesSourceDecimalPrecisionAndNumberExponentThresholds() {
        #expect(UIBinaryAlgorithms.floatText(1.001953125) == "1.00195313")
        #expect(UIBinaryAlgorithms.floatText(-1.001953125) == "-1.00195313")
        let decoded = UIBinaryAlgorithms.decode(UIBinaryBuffer([0x00, 0x40, 0x80, 0x3f]), at: 0)
        #expect(UIBinaryAlgorithms.floatText(decoded.f32.map(Double.init)) == "1.00195313")
        #expect(UIBinaryAlgorithms.floatText(1e20) == "100000000000000000000")
        #expect(UIBinaryAlgorithms.floatText(1e21) == "1e+21")
        #expect(UIBinaryAlgorithms.floatText(1e-7) == "1e-7")
        #expect(UIBinaryAlgorithms.floatText(1e-6) == "0.000001")
    }
    @Test func endianNaNInfinityAndTenByteLEB128AreDataNotDrawingNumbers() {
        let buffer = UIBinaryBuffer([1, 2, 3, 4, 0, 0, 128, 127])
        let le = UIBinaryAlgorithms.decode(buffer, at: 0),
            be = UIBinaryAlgorithms.decode(buffer, at: 0, littleEndian: false)
        #expect(le.u32 == 0x04030201 && be.u32 == 0x01020304)
        #expect(
            UIBinaryAlgorithms.floatText(Double(UIBinaryAlgorithms.decode(buffer, at: 4).f32!))
                == "+Infinity")
        let varint = UIBinaryAlgorithms.varint(
            UIBinaryBuffer(Array(repeating: 255, count: 9) + [127]), at: 0)
        #expect(varint?.length == 10 && varint?.value.decimal == "1180591620717411303423")
        #expect(varint?.value.zigzag == "-590295810358705651712")
        #expect(
            UIBinaryAlgorithms.varint(UIBinaryBuffer(Array(repeating: 128, count: 10)), at: 0)
                == nil)
        #expect(UIBinaryAlgorithms.utc(seconds: 0) == "1970-01-01 00:00:00 UTC")
        #expect(UIBinaryAlgorithms.utc(seconds: -1) == "1969-12-31 23:59:59 UTC")
        #expect(UIBinaryAlgorithms.utc(seconds: Int64.max) == nil)
    }
    @Test func resolvedEntropyPaletteUsesDifferentSourceStripAndMapQuantization() {
        let palette = UIBinaryPalette(resolveInk: { ink in
            switch ink.role {
            case .muted: return Ink(0, 0, 0)
            case .success: return Ink(1, 0, 0)
            case .syntaxString: return Ink(0, 1, 0)
            case .danger: return Ink(0, 0, 1)
            default: return ink
            }
        })
        let strip = palette.entropyColor(3.3, quantized: true), map = palette.mapEntropyColor(3.3)
        #expect(abs(strip.r - 0.36) < 1e-12)
        #expect(
            map.r == ((0.45 * 255).rounded(.toNearestOrEven) * 3.25 / 4).rounded(.toNearestOrEven)
                / 255)
        #expect(palette.entropyColor(4).r == 0.45)
        #expect(palette.entropyColor(6.4) == Ink(1, 0, 0))
        #expect(palette.entropyColor(7.2) == Ink(0, 1, 0))
        #expect(palette.entropyColor(8) == Ink(0, 0, 1))
        #expect(palette.fingerprint != UIBinaryPalette().fingerprint)
    }
}
