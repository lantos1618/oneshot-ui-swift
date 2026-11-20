extension DrawCommand {
    public func resolvingColors(with theme: UIColorTheme) -> DrawCommand {
        mapInks(theme.resolve, alpha: { $0 }, layer: { $0.resolvingColors(with: theme) })
    }
}
extension UIDrawingLayer {
    fileprivate func resolvingColors(with theme: UIColorTheme) -> UIDrawingLayer {
        guard UIDrawingLayer.inspect([.layer(self)]) != nil else { return self }
        // This adapter bakes semantic inks before an identity GPU resolver.
        // Include the palette in the immutable snapshot's cache generation.
        // Keep the legacy namespace so moving this API does not change revisions.
        var themedRevision = revision
        for byte in ("StingRender.ColorTheme." + theme.rawValue).utf8 {
            themedRevision = (themedRevision ^ UInt64(byte)) &* 1_099_511_628_211
        }
        return UIDrawingLayer(
            id: id, revision: themedRevision, width: width, height: height, in: destination, rotation: rotation,
            opacity: opacity, commands: commands.map { $0.resolvingColors(with: theme) })
    }
}
