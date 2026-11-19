import Foundation

/// The pinned source springEasing curve: 32 segments, optionally rounded to
/// three decimals. Components retain their own timing and endpoint policies.
enum UISourceSpring {
    private static let presets = Dictionary(
        uniqueKeysWithValues: [0.1, 0.15, 0.18, 0.2, 0.25, 0.3, 0.4, 0.5, 0.6].map {
            ($0, samples(bounce: $0))
        })
    static func cachedSamples(bounce: Double) -> [Double] {
        presets[bounce] ?? samples(bounce: bounce)
    }

    static func samples(bounce: Double, rounded: Bool = true) -> [Double] {
        let damping = 1 - bounce, root = sqrt(1 - damping * damping)
        var low = 0.5, high = 200.0
        for _ in 0..<40 {
            let frequency = (low + high) / 2
            if exp(-damping * frequency) / root > 0.001 {
                low = frequency
            } else {
                high = frequency
            }
        }
        let oscillation = high * root
        return (0...32).map { index in
            if index == 32 { return 1 }
            let time = Double(index) / 32,
                value =
                    1 - exp(-damping * high * time)
                    * (cos(oscillation * time) + damping * high / oscillation
                        * sin(oscillation * time))
            return rounded ? (value * 1000).rounded() / 1000 : value
        }
    }

    static func value(_ samples: [Double], at progress: Double) -> Double {
        let position = min(1, max(0, progress)) * 32, index = min(31, Int(position))
        return samples[index] + (samples[index + 1] - samples[index]) * (position - Double(index))
    }
}
