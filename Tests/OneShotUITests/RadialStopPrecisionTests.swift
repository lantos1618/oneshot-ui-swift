import Foundation
import OneShotUI
import Testing

struct RadialStopPrecisionTests {
    /// CPU simulation of the uploaded Float stop coordinates and shader upper
    /// bound/local interpolation. The independent oracle uses original Doubles.
    private func gpuColor(_ progress: Float, stops: [UIGradientStop]) throws -> Ink {
        let coordinates = try stops.map { try #require(UIRadialGradient.StopLocation($0.location)) }
        let value = try #require(UIRadialGradient.StopLocation(Double(progress)))
        var low = 0, high = coordinates.count
        while low < high {
            let m = low + (high - low) / 2
            if coordinates[m].isLessThanOrEqual(to: value) { low = m + 1 } else { high = m }
        }
        if low == 0 { return stops[0].ink }
        if low == stops.count { return stops[stops.count - 1].ink }
        let t = UIRadialGradient.StopLocation.fraction(
            value, between: coordinates[low - 1], and: coordinates[low])
        let a = stops[low - 1].ink, b = stops[low].ink
        func mix(_ x: Double, _ y: Double) -> Double {
            Double(Float(x) + (Float(y) - Float(x)) * t)
        }
        return Ink(mix(a.r, b.r), mix(a.g, b.g), mix(a.b, b.b), mix(a.a, b.a))
    }
    private func expectReference(
        _ progress: Float, stops: [UIGradientStop], tolerance: Double = 2e-6
    ) throws {
        let actual = try gpuColor(progress, stops: stops),
            expected = try #require(UIRadialGradient.color(at: Double(progress), stops: stops))
        #expect(
            abs(actual.r - expected.r) <= tolerance && abs(actual.g - expected.g) <= tolerance
                && abs(actual.b - expected.b) <= tolerance
                && abs(actual.a - expected.a) <= tolerance)
    }

    @Test func irrelevantDistantStopsDoNotEraseOrdinaryIntervals() throws {
        let red = Ink(1, 0, 0), blue = Ink(0, 0, 1), green = Ink(0, 1, 0)
        // The old global normalization converts [0,1,1e50] to [0,0,1]
        // with Float(1/1e50)==0, making the whole visible cone blue.
        let stops = try #require(
            UIRadialGradient.resolvedStops([.init(0, red), .init(1, blue), .init(1e50, green)]))
        let zero = try gpuColor(0, stops: stops), quarter = try gpuColor(0.25, stops: stops),
            half = try gpuColor(0.5, stops: stops), one = try gpuColor(1, stops: stops)
        #expect(
            zero == red && quarter == Ink(0.75, 0, 0.25) && half == Ink(0.5, 0, 0.5) && one == blue)
        let bothSides = try #require(
            UIRadialGradient.resolvedStops([
                .init(-1e300, green), .init(0, red), .init(1, blue), .init(1e300, green),
            ]))
        for progress in ([0, 0.125, 0.5, 0.875, 1, 2, 10] as [Float]) {
            try expectReference(progress, stops: bothSides)
        }
    }

    @Test func onlyChosenIntervalIsScaledForDistantAndTinyCoordinates() throws {
        let stops = try #require(
            UIRadialGradient.resolvedStops([.init(0, Ink(1, 0, 0)), .init(1e50, Ink(0, 0, 1))]))
        // Large attainable progress must retain its small but representable
        // contribution; saturating the distant endpoint to Float.max is wrong.
        let actual = try gpuColor(1e38, stops: stops),
            expected = try #require(UIRadialGradient.color(at: Double(Float(1e38)), stops: stops))
        #expect(actual.b > 0 && abs(actual.b - expected.b) < 1e-17)
        try expectReference(Float.greatestFiniteMagnitude, stops: stops)
        for limit in [Double.leastNonzeroMagnitude, 1e-300, Double.greatestFiniteMagnitude] {
            let symmetric = try #require(
                UIRadialGradient.resolvedStops([
                    .init(-limit, Ink(1, 0, 0, 0)), .init(limit, Ink(0, 0, 1)),
                ]))
            let middle = try gpuColor(0, stops: symmetric)
            #expect(middle == Ink(0, 0, 0.5, 0.5))
        }
        let outside = try #require(
            UIRadialGradient.resolvedStops([
                .init(-4, Ink(1, 0, 0)), .init(-2, Ink(0, 0, 1)), .init(2, Ink(0, 1, 0)),
                .init(4, Ink(1, 1, 1)), .init(1e50, Ink(0, 0, 0)),
            ]))
        for progress in ([-5, -4, -3, -2, -1, 0, 1, 2, 3, 4, 5] as [Float]) {
            try expectReference(progress, stops: outside)
        }
    }

    @Test func hardDuplicatesCssFixupAndPremultipliedThemedColorsKeepSourceOrder() throws {
        var calls = 0
        let stops = try #require(
            UIRadialGradient.resolvedStops(
                [
                    .init(-1e50, .accent), .init(0, .accent.opacity(0)), .init(0.5, .accent),
                    .init(0.25, .danger), .init(1, .danger), .init(1e50, .danger),
                ],
                resolveInk: { ink in
                    calls += 1
                    return ink.role == .accent ? Ink(1, 0, 0, ink.a) : Ink(0, 0, 1, ink.a)
                }))
        #expect(calls == 6 && stops.map(\.location) == [-1e50, 0, 0.5, 0.5, 1, 1e50])
        let before = try gpuColor(0.25, stops: stops), atJump = try gpuColor(0.5, stops: stops)
        #expect(before == Ink(0.5, 0, 0, 0.5) && atJump == Ink(0, 0, 1))
        for progress in ([-1, 0, 0.1, 0.499, 0.5, 0.501, 1, 2] as [Float]) {
            try expectReference(progress, stops: stops)
        }
    }

    @Test func encodedLocationsAreBoundedAndCompareWithoutExponentOverflow() throws {
        let magnitudes = [
            Double.leastNonzeroMagnitude, 1e-300, 1e-50, 0.125, 1, 1e38, 1e50, 1e300,
            Double.greatestFiniteMagnitude,
        ]
        let values = magnitudes.reversed().map { -$0 } + [0] + magnitudes
        let coordinates = try values.map { try #require(UIRadialGradient.StopLocation($0)) }
        for coordinate in coordinates {
            #expect(
                coordinate.significand.isFinite && abs(coordinate.significand) <= 2
                    && coordinate.exponent >= (-2048) && coordinate.exponent <= 1023)
        }
        for i in coordinates.indices {
            for j in coordinates.indices {
                #expect(
                    coordinates[i].isLessThanOrEqual(to: coordinates[j]) == (values[i] <= values[j])
                )
            }
        }
        #expect(
            UIRadialGradient.StopLocation(.nan) == nil
                && UIRadialGradient.StopLocation(.infinity) == nil)
    }
}
