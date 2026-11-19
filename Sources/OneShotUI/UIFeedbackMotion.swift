import Foundation
import CoreText

/// Finite curves shared by feedback blocks. CSS springs are the source's exact
/// 33 rounded linear() samples, prepared once rather than solved while drawing.
enum UIFeedbackCurve: Sendable {
    case linear, ease, easeOut, easeInOut, standard, soft, spring, pop
    private static let softSamples = UISourceSpring.samples(bounce: 0.1),
        springSamples = UISourceSpring.samples(bounce: 0.25),
        popSamples = UISourceSpring.samples(bounce: 0.5)
    func value(_ input: Double) -> Double {
        let x = min(1, max(0, input))
        if x == 0 || x == 1 { return x }
        switch self {
        case .linear: return x
        case .soft, .spring, .pop:
            let
                samples =
                    self == .soft
                    ? Self.softSamples : (self == .spring ? Self.springSamples : Self.popSamples),
                f = x * 32, i = Int(f)
            return samples[i] + (samples[i + 1] - samples[i]) * (f - Double(i))
        default:
            let a: Double, b: Double, c: Double, d: Double
            switch self {
            case .ease:
                a = 0.25
                b = 0.1
                c = 0.25
                d = 1
            case .easeOut:
                a = 0.22
                b = 1
                c = 0.36
                d = 1
            case .standard:
                a = 0.4
                b = 0
                c = 0.2
                d = 1
            default:
                a = 0.42
                b = 0
                c = 0.58
                d = 1
            }
            return UICubicBezier.value(x, x1: a, y1: b, x2: c, y2: d)
        }
    }
}
struct UIFeedbackValue: Sendable {
    var value: Double, target: Double, from: Double
    private var began: Double?, duration = 0.0, curve: UIFeedbackCurve = .ease
    var isAnimating: Bool { began != nil }
    init(_ value: Double) {
        self.value = value
        target = value
        from = value
    }
    mutating func retarget(
        _ target: Double, at now: Double, duration: Double, curve: UIFeedbackCurve,
        snap: Bool = false
    ) {
        advance(at: now, snap: snap)
        guard target != self.target else { return }
        from = value
        self.target = target
        self.duration = max(0, duration)
        self.curve = curve
        began = now
        if snap || duration <= 0 {
            value = target
            began = nil
        }
    }
    mutating func advance(at now: Double, snap: Bool = false) {
        guard let began else { return }
        if snap || now - began >= duration {
            value = target
            self.began = nil
            return
        }
        value = from + (target - from) * curve.value((now - began) / duration)
    }
    mutating func reset(_ value: Double) { self = Self(value) }
}
enum UIFeedbackText {
    static func lines(_ text: String, width: Double, size: Double, bold: Bool = false) -> [String] {
        TextTypography.chunks(
            runs: [StyledTextRun(text, .text, style: bold ? TextStyle(bold: true) : nil)],
            width: max(1, width), size: size, mono: false
        ).map(\.text)
    }
    static func width(_ text: String, size: Double) -> Double {
        let line = CTLineCreateWithAttributedString(
            TextTypography.attributed([StyledTextRun(text, .text)], size: size))
        return ceil(CTLineGetTypographicBounds(line, nil, nil, nil))
    }
    static func draw<L: ControlDrawing>(
        _ lines: [String], in rect: Rect, size: Double, pitch: Double, ink: Ink = .text,
        opacity: Double = 1, bold: Bool = false, into list: inout L
    ) {
        for (i, line) in lines.enumerated() {
            if bold {
                list.commands.append(
                    .styledText(
                        Rect(rect.x, rect.y + Double(i) * pitch, rect.width, size * 1.6),
                        [StyledTextRun(line, ink.opacity(opacity), style: TextStyle(bold: true))],
                        size, false))
            } else {
                list.text(
                    line, rect.x, rect.y + Double(i) * pitch, rect.width, size: size,
                    ink: ink.opacity(opacity))
            }
        }
    }
    static func clipHits<L: ControlDrawing>(from first: Int, to rect: Rect, into list: inout L) {
        for i in first..<list.hits.count {
            var hit = list.hits[i].rect.clipped(to: rect)
            hit.x = min(rect.x + rect.width, max(rect.x, hit.x))
            hit.y = min(rect.y + rect.height, max(rect.y, hit.y))
            list.hits[i].rect = hit
            if hit.width <= 0 || hit.height <= 0 { list.hits[i].accessibilityHidden = true }
        }
    }
}
