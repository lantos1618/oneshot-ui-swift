import Foundation

/// Pinned helpers.tsx springEasing: spring(bounce, duration), 33 rounded samples.
/// Sampling is finite and deterministic; no scheduler, display link or clock I/O.
public enum UIMentionsMotion {
    private static let panelSamples = UISourceSpring.samples(bounce: 0.25),
        tokenSamples = UISourceSpring.samples(bounce: 0.5),
        bubbleSamples = UISourceSpring.samples(bounce: 0.3)
    public static func spring(elapsed: Double, duration: Double, bounce: Double) -> Double {
        let progress = min(1, max(0, elapsed / max(0.001, duration)))
        if progress == 0 || progress == 1 { return progress }
        let values = bounce >= 0.4 ? tokenSamples : bounce >= 0.28 ? bubbleSamples : panelSamples,
            position = progress * 32, index = Int(position)
        return values[index] + (values[index + 1] - values[index]) * (position - Double(index))
    }
    public static func easeIn(_ progress: Double) -> Double {
        let x = min(1, max(0, progress))
        return UICubicBezier.cssEaseIn(x)
    }
}
