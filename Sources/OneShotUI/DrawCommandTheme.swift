public extension DrawCommand {
    func resolvingColors(with theme: UIColorTheme) -> DrawCommand {
        switch self {
        case .fill(let r, let c): .fill(r, theme.resolve(c))
        case .linearGradient(let r, let start, let end, let stops):
            .linearGradient(
                r, start, end, stops.map { UIGradientStop($0.location, theme.resolve($0.ink)) })
        case .radialGradient(let r, let start, let startRadius, let end, let endRadius, let stops):
            .radialGradient(
                r, start, startRadius, end, endRadius,
                stops.map { UIGradientStop($0.location, theme.resolve($0.ink)) })
        case .marks(let marks, let shape, let ink): .marks(marks, shape, theme.resolve(ink))
        case .layer(let layer): .layer(layer.resolvingColors(with: theme))
        case .ellipse(let r, let c): .ellipse(r, theme.resolve(c))
        case .rounded(let r, let radius, let c): .rounded(r, radius, theme.resolve(c))
        case .roundedStroke(let r, let radius, let w, let c):
            .roundedStroke(r, radius, w, theme.resolve(c))
        case .text(let r, let t, let s, let c, let m): .text(r, t, s, theme.resolve(c), m)
        case .wordmark(let r, let t, let c): .wordmark(r, t, theme.resolve(c))
        case .rightText(let r, let t, let s, let c, let m): .rightText(r, t, s, theme.resolve(c), m)
        case .centerText(let r, let t, let s, let c, let m):
            .centerText(r, t, s, theme.resolve(c), m)
        case .styledText(let r, let runs, let s, let m):
            .styledText(
                r, runs.map { StyledTextRun($0.text, theme.resolve($0.ink), style: $0.style) }, s, m
            )
        case .line(let x, let y, let a, let b, let w, let c): .line(x, y, a, b, w, theme.resolve(c))
        case .arc(let r, let a, let b, let w, let c): .arc(r, a, b, w, theme.resolve(c))
        case .triangle(let x, let y, let a, let b, let u, let v, let c):
            .triangle(x, y, a, b, u, v, theme.resolve(c))
        case .triangleStrip(let points, let c): .triangleStrip(points, theme.resolve(c))
        case .tintedImage(let r, let p, let c): .tintedImage(r, p, theme.resolve(c))
        case .imageGlow(let r, let p, let radius, let c): .imageGlow(r, p, radius, theme.resolve(c))
        case .icon(let r, let icon, let c): .icon(r, icon, theme.resolve(c))
        case .rotatedIcon(let r, let icon, let c, let a): .rotatedIcon(r, icon, theme.resolve(c), a)
        case .backdrop, .image, .imagePreview, .preparedImage, .mediaPreview, .clip, .clipRounded,
            .unclip:
            self
        }
    }
}
private extension UIDrawingLayer {
    func resolvingColors(with theme: UIColorTheme) -> UIDrawingLayer {
        guard UIDrawingLayer.inspect([.layer(self)]) != nil else { return self }
        // This adapter bakes semantic inks before an identity GPU resolver.
        // Include the palette in the immutable snapshot's cache generation.
        // Keep the legacy namespace so moving this API does not change revisions.
        var themedRevision = revision
        for byte in ("StingRender.ColorTheme." + theme.rawValue).utf8 {
            themedRevision = (themedRevision ^ UInt64(byte)) &* 1_099_511_628_211
        }
        return UIDrawingLayer(
            id: id, revision: themedRevision, width: width, height: height, in: destination,
            rotation: rotation, opacity: opacity,
            commands: commands.map { $0.resolvingColors(with: theme) })
    }
}
