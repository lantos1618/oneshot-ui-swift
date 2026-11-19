import Foundation

/// Viewport-bounded cached tiles retain group opacity for every command kind,
/// including images, while keeping arbitrary panels within native raster limits.
/// Translation happens during prepare; warm draw only replays prepared layers.
enum UIComposableAccordionCommands {
    static func tiles(
        _ commands: [DrawCommand], id: String, revision: UInt64, in bounds: Rect, visible: Rect,
        opacity: Double
    ) -> [DrawCommand] {
        let clip = bounds.clipped(to: visible)
        guard clip.width > 0, clip.height > 0, opacity > 0 else { return [] }
        // 512pt tiles fit the renderer's 4096px axis limit at up to 8x scale.
        let side = 512.0, firstColumn = max(0, Int(floor((clip.x - bounds.x) / side))),
            lastColumn = max(0, Int(ceil((clip.x + clip.width - bounds.x) / side)) - 1)
        let firstRow = max(0, Int(floor((clip.y - bounds.y) / side))),
            lastRow = max(0, Int(ceil((clip.y + clip.height - bounds.y) / side)) - 1)
        var result: [DrawCommand] = []
        for row in firstRow...lastRow {
            for column in firstColumn...lastColumn {
                let x = Double(column) * side, y = Double(row) * side,
                    w = min(side, bounds.width - x), h = min(side, bounds.height - y)
                guard w > 0, h > 0 else { continue }
                let tile = Rect(bounds.x + x, bounds.y + y, w, h)
                let local: [DrawCommand] =
                    [.clip(Rect(0, 0, w, h))] + commands.map { translated($0, x: -x, y: -y) } + [
                        .unclip
                    ]
                result.append(
                    .layer(
                        .init(
                            id: id + ".tile.\(column).\(row)", revision: revision, width: w,
                            height: h, in: tile, opacity: opacity, commands: local)))
            }
        }
        return result
    }

    static func translated(_ command: DrawCommand, x: Double, y: Double) -> DrawCommand {
        func r(_ rect: Rect) -> Rect { Rect(rect.x + x, rect.y + y, rect.width, rect.height) }
        switch command {
        case .backdrop(let rect, let radius, let amount): return .backdrop(r(rect), radius, amount)
        case .layer(let layer):
            return .layer(
                .init(
                    id: layer.id, revision: layer.revision, width: layer.width,
                    height: layer.height, in: r(layer.destination), rotation: layer.rotation,
                    opacity: layer.opacity, commands: layer.commands))
        case .fill(let rect, let ink): return .fill(r(rect), ink)
        case .linearGradient(let rect, let a, let b, let stops):
            return .linearGradient(r(rect), a, b, stops)
        case .radialGradient(let rect, let a, let ar, let b, let br, let stops):
            return .radialGradient(r(rect), a, ar, b, br, stops)
        case .marks(let marks, let shape, let ink):
            return .marks(
                marks.map { .init($0.x + x, $0.y + y, $0.size, opacity: $0.opacity) }, shape, ink)
        case .ellipse(let rect, let ink): return .ellipse(r(rect), ink)
        case .rounded(let rect, let radius, let ink): return .rounded(r(rect), radius, ink)
        case .roundedStroke(let rect, let radius, let width, let ink):
            return .roundedStroke(r(rect), radius, width, ink)
        case .text(let rect, let text, let size, let ink, let mono):
            return .text(r(rect), text, size, ink, mono)
        case .wordmark(let rect, let text, let ink): return .wordmark(r(rect), text, ink)
        case .rightText(let rect, let text, let size, let ink, let mono):
            return .rightText(r(rect), text, size, ink, mono)
        case .centerText(let rect, let text, let size, let ink, let mono):
            return .centerText(r(rect), text, size, ink, mono)
        case .styledText(let rect, let runs, let size, let mono):
            return .styledText(r(rect), runs, size, mono)
        case .line(let x1, let y1, let x2, let y2, let width, let ink):
            return .line(x1 + x, y1 + y, x2 + x, y2 + y, width, ink)
        case .arc(let rect, let a, let b, let width, let ink):
            return .arc(r(rect), a, b, width, ink)
        case .triangle(let x1, let y1, let x2, let y2, let x3, let y3, let ink):
            return .triangle(x1 + x, y1 + y, x2 + x, y2 + y, x3 + x, y3 + y, ink)
        case .triangleStrip(let vertices, let ink):
            return .triangleStrip(vertices.map { .init($0.x + x, $0.y + y) }, ink)
        case .image(let rect, let name): return .image(r(rect), name)
        case .mediaPreview(let rect, let name, let kind): return .mediaPreview(r(rect), name, kind)
        case .imagePreview(let rect, let name, let selected):
            return .imagePreview(r(rect), name, selected)
        case .preparedImage(let rect, let key, let radius):
            return .preparedImage(r(rect), key, radius)
        case .tintedImage(let rect, let name, let ink): return .tintedImage(r(rect), name, ink)
        case .imageGlow(let rect, let name, let amount, let ink):
            return .imageGlow(r(rect), name, amount, ink)
        case .icon(let rect, let icon, let ink): return .icon(r(rect), icon, ink)
        case .rotatedIcon(let rect, let icon, let ink, let angle):
            return .rotatedIcon(r(rect), icon, ink, angle)
        case .clip(let rect): return .clip(r(rect))
        case .clipRounded(let rect, let radius): return .clipRounded(r(rect), radius)
        case .unclip: return .unclip
        }
    }
}
