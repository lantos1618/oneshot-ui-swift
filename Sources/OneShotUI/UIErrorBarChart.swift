import Foundation

/// Mean bars from a fixed floor of 20, with capped SD, SE or 1.96*SE intervals.
/// Source: oneshot-ui 0.9.0 ChartsSection / Chart float+whisker,
/// src/lib/charts.tsx at e264afeccfda37d0f828feabb68f981a0dc3839d.
/// The host caches snapshots and supplies interpolation/reveal progress.
public enum UIErrorBarChart {
    public enum Mode: String, Sendable, CaseIterable {
        case sd, se, confidence95
        public var label: String {
            switch self {
            case .sd: "SD"
            case .se: "SE"
            case .confidence95: "95% CI"
            }
        }
    }
    public struct Estimate: Sendable {
        public let label: String, color: Ink, n: Int
        public let mean, standardDeviation, error, low, high: Double?
    }
    fileprivate struct Visual: Sendable {
        let mean: Double
        let low, high: Double?
    }
    public struct Snapshot: Sendable {
        /// Exact target observations, also used by accessibility and tooltips.
        public let groups: [Estimate], mode: Mode
        public let lower, upper: Double, ticks: [Double]
        fileprivate let visuals: [Visual]
        public var collapsed: Self { UIErrorBarChart.collapsed(self) }
    }
    public struct Mark: Sendable {
        public let index: Int, body: Rect, hitRect: Rect, centerX: Double, meanY: Double
        public let lowY, highY: Double?
    }
    public struct Layout: Sendable { public let plot: Rect, marks: [Mark] }
    private static func number(_ value: Double?) -> String {
        value.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "—"
    }
    private static func finite(_ value: Double) -> Double? { value.isFinite ? value : nil }
    private static func mix(_ a: Double, _ b: Double, _ p: Double) -> Double {
        if a == b { return a }
        return a >= 0 && b >= 0 || a <= 0 && b <= 0 ? a + (b - a) * p : a * (1 - p) + b * p
    }
    private static func bounds(_ values: [Double]) -> (Double, Double, [Double]) {
        let magnitude = values.map { abs($0) }.max() ?? 1, scale = magnitude > 1e100 ? magnitude : 1
        let d = UIPlotDomain(values.map { $0 / scale }, includeZero: false)
        func restore(_ value: Double) -> Double {
            let n = value * scale
            return n.isFinite
                ? n : (value < 0 ? -Double.greatestFiniteMagnitude : Double.greatestFiniteMagnitude)
        }
        return (restore(d.lower), restore(d.upper), d.ticks.map(restore))
    }
    public static func snapshot(_ groups: [UIStatisticalGroup], mode: Mode = .sd) -> Snapshot {
        let estimates = groups.map { group -> Estimate in
            let n = group.values.count, mean = UIStatistics.mean(group.values),
                sd = UIStatistics.standardDeviation(group.values)
            let error = sd.flatMap { deviation -> Double? in
                let amount: Double
                switch mode {
                case .sd: amount = deviation
                case .se: amount = deviation / sqrt(Double(n))
                case .confidence95: amount = (deviation / sqrt(Double(n))) * 1.96
                }
                return finite(amount)
            }
            let low = mean.flatMap { m in error.flatMap { finite(m - $0) } },
                high = mean.flatMap { m in error.flatMap { finite(m + $0) } }
            return Estimate(
                label: group.label, color: group.color, n: n, mean: mean, standardDeviation: sd,
                error: error, low: low, high: high)
        }
        let values: [Double] =
            [20, 75]
            + estimates.flatMap { estimate -> [Double] in
                [estimate.mean, estimate.low, estimate.high].compactMap { $0 }
            }
        let (lower, upper, ticks) = bounds(values)
        let visuals = estimates.map { Visual(mean: $0.mean ?? 20, low: $0.low, high: $0.high) }
        return Snapshot(
            groups: estimates, mode: mode, lower: lower, upper: upper, ticks: ticks,
            visuals: visuals)
    }
    public static func collapsed(_ snapshot: Snapshot) -> Snapshot {
        let visuals = snapshot.groups.map {
            Visual(
                mean: 20, low: $0.error == nil ? nil : $0.mean,
                high: $0.error == nil ? nil : $0.mean)
        }
        return Snapshot(
            groups: snapshot.groups, mode: snapshot.mode, lower: snapshot.lower,
            upper: snapshot.upper, ticks: snapshot.ticks, visuals: visuals)
    }
    /// Geometry and scale endpoints morph together; current target statistics remain exact.
    public static func interpolate(from: Snapshot, to: Snapshot, progress: Double) -> Snapshot {
        let p = progress.isFinite ? min(1, max(0, progress)) : 0
        if p == 0 { return from }
        if p == 1 { return to }
        let visuals = to.groups.enumerated().map { i, group -> Visual in
            let target = to.visuals[i],
                oldIndex = from.groups.firstIndex { $0.label == group.label }
            let old =
                oldIndex.map { from.visuals[$0] }
                ?? Visual(mean: 20, low: group.mean, high: group.mean)
            let low = target.low.map { mix(old.low ?? old.mean, $0, p) },
                high = target.high.map { mix(old.high ?? old.mean, $0, p) }
            return Visual(mean: mix(old.mean, target.mean, p), low: low, high: high)
        }
        let lower = mix(from.lower, to.lower, p), upper = mix(from.upper, to.upper, p),
            ticks = to.ticks.filter { $0 >= lower && $0 <= upper }
        return Snapshot(
            groups: to.groups, mode: to.mode, lower: lower, upper: upper, ticks: ticks,
            visuals: visuals)
    }
    public static func layout(_ snapshot: Snapshot, in rect: Rect) -> Layout {
        let widest = snapshot.ticks.map { number($0).count }.max() ?? 3,
            left = min(65, max(32, Double(widest) * 5.5 + 8))
        let
            plot = Rect(
                rect.x + min(left, max(0, rect.width)), rect.y + min(22, max(0, rect.height)),
                max(0, rect.width - left - 10), max(0, rect.height - 50)),
            slot = plot.width / Double(max(1, snapshot.groups.count)), bar = max(0, slot * 0.45 - 1)
        let magnitude = max(abs(snapshot.lower), abs(snapshot.upper)),
            scale = magnitude > 1e100 ? magnitude : 1, lo = snapshot.lower / scale,
            span = max(Double.leastNormalMagnitude, snapshot.upper / scale - lo)
        func y(_ value: Double) -> Double {
            plot.y + (1 - (value / scale - lo) / span) * plot.height
        }
        let base = y(20)
        let marks = snapshot.groups.enumerated().map { i, _ -> Mark in
            let shown = snapshot.visuals[i], py = y(shown.mean),
                x = plot.x + Double(i) * slot + slot * 0.275
            return Mark(
                index: i, body: Rect(x, min(base, py), bar, abs(base - py)),
                hitRect: Rect(plot.x + Double(i) * slot, plot.y, slot, plot.height),
                centerX: x + bar / 2, meanY: py, lowY: shown.low.map(y), highY: shown.high.map(y))
        }
        return Layout(plot: plot, marks: marks)
    }
    public static func index(x: Double, y: Double, snapshot: Snapshot, in rect: Rect) -> Int? {
        let p = layout(snapshot, in: rect).plot, n = snapshot.groups.count
        guard x.isFinite, y.isFinite, n > 0, p.width > 0, p.height > 0, p.contains(x, y) else {
            return nil
        }
        var low = 0, high = n
        while low < high {
            let middle = (low + high) / 2
            if x < p.x + p.width * Double(middle + 1) / Double(n) {
                high = middle
            } else {
                low = middle + 1
            }
        }
        return min(n - 1, low)
    }
    public static func summary(_ snapshot: Snapshot, selectedIndex: Int? = nil) -> String {
        func describe(_ group: Estimate) -> String {
            guard group.mean != nil else { return group.label + ": no finite observations (n=0)." }
            let interval = group.error.map { " ± " + number($0) } ?? "; interval unavailable"
            return group.label + ": mean " + number(group.mean) + interval + " ("
                + snapshot.mode.label + ", n=\(group.n))."
        }
        if let i = selectedIndex, snapshot.groups.indices.contains(i) {
            return describe(snapshot.groups[i])
        }
        return "Error bars. " + snapshot.mode.label + ". "
            + snapshot.groups.map(describe).joined(separator: " ")
    }
    public static func draw<L: ControlDrawing>(
        _ snapshot: Snapshot, id: String, in rect: Rect, selectedIndex: Int? = nil,
        focused: Bool = false, into list: inout L
    ) {
        guard [rect.x, rect.y, rect.width, rect.height].allSatisfy(\.isFinite), rect.width > 0,
            rect.height > 0
        else { return }
        let chosen = selectedIndex.flatMap { snapshot.groups.indices.contains($0) ? $0 : nil },
            geometry = layout(snapshot, in: rect), plot = geometry.plot
        var group = ControlRegion<L.Action>(
            rect, .choose, id, accessibilityLabel: summary(snapshot, selectedIndex: chosen),
            accessibilityRole: .group)
        group.accessibilityHelp =
            "Arrow keys inspect groups. Home and End jump to the ends; Escape clears selection."
        list.hits.append(group)
        list.commands.append(.clip(rect))
        if focused { list.commands.append(.roundedStroke(rect.inset(1), 6, 1.5, .accent)) }
        guard plot.width > 0, plot.height > 0 else {
            list.commands.append(.unclip)
            return
        }
        let magnitude = max(abs(snapshot.lower), abs(snapshot.upper)),
            scale = magnitude > 1e100 ? magnitude : 1, lower = snapshot.lower / scale,
            span = max(Double.leastNormalMagnitude, snapshot.upper / scale - lower)
        func y(_ value: Double) -> Double {
            plot.y + (1 - (value / scale - lower) / span) * plot.height
        }
        for tick in snapshot.ticks {
            let py = y(tick)
            list.commands.append(.line(plot.x, py, plot.x + plot.width, py, 0.5, .line))
            list.commands.append(
                .rightText(
                    Rect(rect.x, py - 6, max(0, plot.x - rect.x - 6), 14), number(tick), 9, .muted,
                    false))
        }
        if snapshot.groups.isEmpty {
            list.commands.append(.centerText(plot, "No finite observations", 11, .muted, false))
        }
        for mark in geometry.marks {
            let estimate = snapshot.groups[mark.index],
                opacity = chosen == nil || chosen == mark.index ? 1.0 : 0.55
            if estimate.mean != nil {
                list.commands.append(
                    .rounded(
                        mark.body, min(4, mark.body.width / 4), estimate.color.opacity(opacity)))
                let width = min(70, mark.hitRect.width),
                    left = min(rect.x + rect.width - width, max(rect.x, mark.centerX - width / 2))
                list.commands.append(
                    .centerText(
                        Rect(left, max(rect.y, mark.body.y - 17), width, 14), number(estimate.mean),
                        10, .muted, false))
                if let lo = mark.lowY, let hi = mark.highY {
                    let cap = min(7, mark.body.width / 2), ink = Ink.muted.opacity(opacity)
                    list.commands.append(.line(mark.centerX, lo, mark.centerX, hi, 1.5, ink))
                    list.commands.append(
                        .line(mark.centerX - cap, lo, mark.centerX + cap, lo, 1.5, ink))
                    list.commands.append(
                        .line(mark.centerX - cap, hi, mark.centerX + cap, hi, 1.5, ink))
                }
            }
            let label = Rect(mark.hitRect.x, plot.y + plot.height + 8, mark.hitRect.width, 16)
            list.commands.append(.centerText(label, estimate.label, 10, .muted, false))
            list.hits.append(
                ControlRegion(
                    mark.hitRect.clipped(to: rect), .choose, id + ".\(mark.index)",
                    accessibilityLabel: summary(snapshot, selectedIndex: mark.index),
                    accessibilityHidden: true))
        }
        if let chosen {
            let estimate = snapshot.groups[chosen], width = min(236, max(0, rect.width - 12)),
                tip = Rect(rect.x + (rect.width - width) / 2, plot.y + 4, width, 58)
            list.commands.append(.rounded(tip, 6, .raised))
            list.commands.append(.roundedStroke(tip.inset(0.5), 6, 1, .line))
            list.text(
                estimate.label + " · " + snapshot.mode.label, tip.x + 8, tip.y + 5, tip.width - 16,
                size: 11)
            list.text(
                "Mean " + number(estimate.mean) + " ± " + number(estimate.error)
                    + " · n=\(estimate.n)", tip.x + 8, tip.y + 23, tip.width - 16, size: 10)
            let interval =
                estimate.low != nil && estimate.high != nil
                ? number(estimate.low) + " to " + number(estimate.high) : "Interval unavailable"
            list.text(interval, tip.x + 8, tip.y + 40, tip.width - 16, size: 10, ink: .muted)
        }
        list.commands.append(.unclip)
    }
}
