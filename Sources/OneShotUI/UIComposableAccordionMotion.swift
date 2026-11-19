import Foundation

/// Pinned helpers.tsx's sampled `springEasing(.1)` and CSS timing functions.
/// Tables are shared immutable data; clocks and retargets remain instance-owned.
enum UIComposableAccordionMotion {
    enum Curve: Sendable { case springSoft, easeOut, ease, standardTransition }
    static let springSoft: [Double] = UISourceSpring.samples(bounce: 0.1)
    static func sample(_ progress: Double, curve: Curve) -> Double {
        let p = min(1, max(0, progress))
        if p == 0 || p == 1 { return p }
        switch curve {
        case .springSoft:
            let x = p * 32, i = Int(x), f = x - Double(i)
            return springSoft[i] + (springSoft[i + 1] - springSoft[i]) * f
        case .easeOut: return bezier(p, x1: 0.22, y1: 1, x2: 0.36, y2: 1)
        case .ease: return bezier(p, x1: 0.25, y1: 0.1, x2: 0.25, y2: 1)
        // Tailwind transition-transform uses its default timing token.
        case .standardTransition: return bezier(p, x1: 0.4, y1: 0, x2: 0.2, y2: 1)
        }
    }
    private static func bezier(_ p: Double, x1: Double, y1: Double, x2: Double, y2: Double)
        -> Double
    {
        UICubicBezier.value(p, x1: x1, y1: y1, x2: x2, y2: y2, iterations: 30)
    }
}
