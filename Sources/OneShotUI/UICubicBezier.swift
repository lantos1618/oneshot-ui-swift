import Foundation

/// Inverts a monotone timing curve. Callers own clamping and endpoint snapping
/// so source-specific timing and iteration counts remain unchanged.
enum UICubicBezier {
    static func parameter(_ x: Double, iterations: Int = 24, coordinate: (Double) -> Double)
        -> Double
    {
        var low = 0.0, high = 1.0
        for _ in 0..<iterations {
            let middle = (low + high) / 2
            if coordinate(middle) < x { low = middle } else { high = middle }
        }
        return (low + high) / 2
    }

    static func value(
        _ x: Double, x1: Double, y1: Double, x2: Double, y2: Double,
        iterations: Int = 24
    ) -> Double {
        func cubic(_ t: Double, _ a: Double, _ b: Double) -> Double {
            let u = 1 - t
            return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
        }
        return cubic(parameter(x, iterations: iterations) { cubic($0, x1, x2) }, y1, y2)
    }

    static func cssEaseOut(_ x: Double) -> Double {
        let t = parameter(x) { 1.74 * $0 * $0 - 0.74 * $0 * $0 * $0 }
        return 3 * t * t - 2 * t * t * t
    }

    static func cssEaseIn(_ x: Double) -> Double {
        let t = parameter(x) { 1.2 * $0 + 0.6 * $0 * $0 - 0.8 * $0 * $0 * $0 }
        return 3 * t * t - 2 * t * t * t
    }
}
