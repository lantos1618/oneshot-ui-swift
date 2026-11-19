import Foundation

public struct UIHistogramBin: Sendable, Equatable {
    public let label: String
    public let lower, upper: Double
    public let count: Int
    public init(_ label: String, lower: Double, upper: Double, count: Int) {
        self.label = label
        self.lower = lower
        self.upper = upper
        self.count = max(0, count)
    }
}

/// The simple adjacent-bin histogram specimen from oneshot-ui 0.9.0,
/// ChartsSection.tsx / Chart in src/lib/charts.tsx at
/// e264afeccfda37d0f828feabb68f981a0dc3839d. This is not Histogram and density.
/// The host owns selection, pointer/keyboard dispatch and the reveal clock.
public enum UIHistogramChart {
    private static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }
    private static func countText(_ value: Int) -> String { value.formatted(.number) }
    private static func axisText(_ value: Double) -> String {
        for (scale, suffix) in [(1_000_000_000.0, "B"), (1_000_000.0, "M"), (1_000.0, "K")]
        where value >= scale {
            return number(value / scale) + suffix
        }
        return number(value)
    }
    private static func domain(_ bins: [UIHistogramBin]) -> UIPlotDomain {
        UIPlotDomain([0, max(1, Double(bins.lazy.map(\.count).max() ?? 0))], includeZero: true)
    }
    private static func axis(_ domain: UIPlotDomain) -> [(value: Double, label: String)] {
        domain.ticks.filter { $0.rounded() == $0 }.map { ($0, axisText($0)) }
    }
    /// Bounds reserve room for integer count ticks and a sparse category axis.
    public static func plot(in rect: Rect, bins: [UIHistogramBin] = []) -> Rect {
        plot(in: rect, axis: axis(domain(bins)))
    }
    private static func plot(in rect: Rect, axis: [(value: Double, label: String)]) -> Rect {
        let labelLength = axis.lazy.map { $0.label.count }.max() ?? 1
        let left = min(60, max(30, Double(labelLength) * 5.7 + 9))
        return Rect(
            rect.x + min(left, max(0, rect.width)), rect.y + min(14, max(0, rect.height)),
            max(0, rect.width - left - 8), max(0, rect.height - 46))
    }
    /// Every bin owns its whole plot-height band, including space above the bar.
    public static func band(index: Int, count: Int, in plot: Rect) -> Rect {
        guard count > 0, (0..<count).contains(index), plot.width > 0, plot.height > 0 else {
            return Rect(plot.x, plot.y, 0, 0)
        }
        let left = plot.x + plot.width * Double(index) / Double(count),
            right = plot.x + plot.width * Double(index + 1) / Double(count)
        return Rect(left, plot.y, max(0, right - left), plot.height)
    }
    public static func index(x: Double, y: Double, bins: [UIHistogramBin], in rect: Rect) -> Int? {
        let p = plot(in: rect, bins: bins)
        guard x.isFinite, y.isFinite, !bins.isEmpty, p.width > 0, p.height > 0, p.contains(x, y)
        else { return nil }
        var low = 0, high = bins.count
        while low < high {
            let middle = (low + high) / 2,
                right = p.x + p.width * Double(middle + 1) / Double(bins.count)
            if x < right { high = middle } else { low = middle + 1 }
        }
        return min(bins.count - 1, low)
    }
    public static func axisIndices(_ bins: [UIHistogramBin], width: Double) -> [Int] {
        guard !bins.isEmpty, width.isFinite, width > 0 else { return [] }
        let slot = width / Double(bins.count),
            labelWidth = Double(bins.map { $0.label.count }.max() ?? 0) * 6.6 + 10
        let need = max(1, ceil(labelWidth / max(slot, 0.0001)))
        let every =
            [1, 2, 3, 4, 5, 6, 10, 12, 15, 20, 25, 50, 100].first { Double($0) >= need }
            ?? max(1, bins.count)
        return bins.indices.filter { $0 % every == 0 }
    }
    public static func summary(
        _ bins: [UIHistogramBin], selectedIndex: Int? = nil, seriesLabel: String = "Requests"
    ) -> String {
        if let i = selectedIndex, bins.indices.contains(i) {
            let bin = bins[i],
                range =
                    bin.lower.isFinite && bin.upper.isFinite && bin.upper > bin.lower
                    ? " Range " + number(bin.lower) + "–" + number(bin.upper)
                        + (i == bins.count - 1
                            ? " (upper bound included)." : " (upper bound excluded).")
                    : " Range unavailable."
            return bin.label + ": " + countText(bin.count) + " " + seriesLabel + "." + range
        }
        // Addition as Double avoids overflowing Int for independently supplied counts.
        let total = bins.reduce(0.0) { $0 + Double($1.count) }
        return "Histogram. \(bins.count) bins, " + number(total) + " " + seriesLabel + "."
    }
    /// Explicit boundaries avoid an implied density estimator or an automatic bin rule.
    /// Bins are [lower,upper), with the final upper boundary included. Nonfinite
    /// samples and samples outside the requested range are ignored.
    public static func bin(samples: [Double], boundaries: [Double]) -> [UIHistogramBin] {
        guard boundaries.count >= 2, boundaries.count <= 4097, boundaries.allSatisfy(\.isFinite),
            zip(boundaries, boundaries.dropFirst()).allSatisfy({ pair in pair.0 < pair.1 })
        else { return [] }
        var counts = Array(repeating: 0, count: boundaries.count - 1)
        let first = boundaries[0], last = boundaries[boundaries.count - 1]
        for sample in samples where sample.isFinite && sample >= first && sample <= last {
            if sample == last {
                counts[counts.count - 1] += 1
                continue
            }
            var low = 0, high = boundaries.count - 1
            while high - low > 1 {
                let middle = (low + high) / 2
                if sample < boundaries[middle] { high = middle } else { low = middle }
            }
            counts[low] += 1
        }
        return counts.indices.map { i in
            UIHistogramBin(
                number(boundaries[i]) + "–" + number(boundaries[i + 1]), lower: boundaries[i],
                upper: boundaries[i + 1], count: counts[i])
        }
    }
    private static let exampleBins = (0..<18).map { i in
        let value = 60 * exp(-pow((Double(i) - 8) / 3.6, 2)) + Double((i % 3) * 2 + 2)
        return UIHistogramBin(
            "\(i*5)ms", lower: Double(i * 5), upper: Double((i + 1) * 5),
            count: Int(value.rounded()))
    }
    public static func example() -> [UIHistogramBin] { exampleBins }
    public static func draw<L: ControlDrawing>(
        _ bins: [UIHistogramBin], id: String, in rect: Rect, selectedIndex: Int? = nil,
        focused: Bool = false, reveal: Double = 1, color: Ink = .syntaxNumber,
        seriesLabel: String = "Requests", into list: inout L
    ) {
        guard [rect.x, rect.y, rect.width, rect.height].allSatisfy(\.isFinite), rect.width > 0,
            rect.height > 0
        else { return }
        let chosen = selectedIndex.flatMap { bins.indices.contains($0) ? $0 : nil }
        let d = domain(bins), axis = axis(d), p = plot(in: rect, axis: axis)
        var group = ControlRegion<L.Action>(
            rect, .choose, id,
            accessibilityLabel: summary(bins, selectedIndex: chosen, seriesLabel: seriesLabel),
            accessibilityRole: .group)
        group.accessibilityHelp =
            "Arrow keys inspect bins. Home and End jump to the ends; Escape clears selection."
        list.hits.append(group)
        list.commands.append(.clip(rect))
        if focused { list.commands.append(.roundedStroke(rect.inset(1), 6, 1.5, .accent)) }
        guard p.width > 0, p.height > 0 else {
            list.commands.append(.unclip)
            return
        }
        for (tick, label) in axis {
            let y = p.y + (1 - d.fraction(tick)) * p.height
            list.commands.append(.line(p.x, y, p.x + p.width, y, 0.5, .line))
            list.commands.append(
                .rightText(
                    Rect(rect.x, y - 6, max(0, p.x - rect.x - 7), 14), label, 9, .muted, false))
        }
        if bins.isEmpty {
            list.commands.append(
                .centerText(
                    Rect(p.x, p.y + p.height / 2 - 8, p.width, 18), "No samples", 12, .muted, false)
            )
            list.commands.append(.unclip)
            return
        }
        let progress = reveal.isFinite ? min(1, max(0, reveal)) : 0
        for (i, bin) in bins.enumerated() {
            let hit = band(index: i, count: bins.count, in: p),
                intro = min(1, max(0, progress * 1.3 - min(0.3, Double(i) * 0.025)))
            let height = p.height * d.fraction(Double(bin.count)) * intro,
                bar = Rect(hit.x, p.y + p.height - height, hit.width, height)
            list.commands.append(
                .rounded(bar, 0, color.opacity(chosen == nil || chosen == i ? 1 : 0.55)))
            if height > 0 { list.commands.append(.roundedStroke(bar.inset(0.5), 0, 1, .panel)) }
            if chosen == i {
                let x = hit.x + hit.width / 2
                list.commands.append(.line(x, p.y, x, p.y + p.height, 1, .muted))
            }
            // Pointer-only bands use the selected bin summary on the chart group.
            list.hits.append(ControlRegion(hit, .choose, id + ".\(i)", accessibilityHidden: true))
        }
        let slot = p.width / Double(bins.count),
            labelWidth = min(
                p.width, max(slot, Double(bins.map { $0.label.count }.max() ?? 0) * 6.6 + 10))
        for i in axisIndices(bins, width: p.width) {
            let x = p.x + (Double(i) + 0.5) * slot
            let left = min(
                max(rect.x, x - labelWidth / 2), max(rect.x, rect.x + rect.width - labelWidth))
            list.commands.append(
                .centerText(
                    Rect(left, p.y + p.height + 8, labelWidth, 16), bins[i].label, 10, .muted, false
                ))
        }
        if let chosen {
            let bin = bins[chosen], width = min(220, max(0, rect.width - 12)),
                center = p.x + (Double(chosen) + 0.5) * slot
            let left = min(max(rect.x + 6, center - width / 2), rect.x + rect.width - 6 - width),
                tip = Rect(left, p.y + 4, width, 43)
            list.commands.append(.rounded(tip, 6, .raised))
            list.commands.append(.roundedStroke(tip.inset(0.5), 6, 1, .line))
            list.text(bin.label, tip.x + 8, tip.y + 5, tip.width - 16, size: 11)
            list.text(
                seriesLabel + " · " + countText(bin.count), tip.x + 8, tip.y + 24, tip.width - 16,
                size: 10, ink: color)
        }
        list.commands.append(.unclip)
    }
}
