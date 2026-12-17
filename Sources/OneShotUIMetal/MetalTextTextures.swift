import CoreText
import Metal
import OneShotUI

/// Rasterized text and icon masks for one surface. Entries used this frame stay
/// warm; older ones are trimmed once the cache exceeds its count or byte budget.
@MainActor final class MetalTextTextures {
    private struct CachedText {
        let texture: any MTLTexture
        let naturalWidth: Double
        let bytes: Int
        var frame: UInt64
    }
    private let device: any MTLDevice
    private let resolveInk: @MainActor (Ink) -> Ink
    private var textCache: [String: CachedText] = [:]
    private var frame: UInt64 = 0
    private(set) var rasterizationCount = 0
    private(set) var cachedBytes = 0
    init(device: any MTLDevice, resolveInk: @escaping @MainActor (Ink) -> Ink) {
        self.device = device
        self.resolveInk = resolveInk
    }
    func beginFrame() { frame &+= 1 }
    func plainTextTexture(_ text: String, size: Double, mono: Bool, scale: Double, maxWidth: Double, ink: Ink) -> (
        texture: any MTLTexture, ink: Ink
    )? {
        // Bake RGB for emoji runs to preserve intrinsic glyph colors.
        // Apply opacity at draw time so fades reuse the texture.
        let hasIntrinsicColorGlyphs = text.unicodeScalars.contains {
            $0.properties.isEmojiPresentation || $0.value == 0xFE0F || $0.value == 0x20E3
        }
        guard hasIntrinsicColorGlyphs else {
            guard let texture = textTexture(text, size: size, mono: mono, scale: scale, maxWidth: maxWidth) else {
                return nil
            }
            return (texture, ink)
        }
        let color = resolveInk(ink)
        let run = StyledTextRun(text, Ink(color.r, color.g, color.b, 1))
        guard let texture = textTexture(runs: [run], size: size, mono: mono, scale: scale, maxWidth: maxWidth) else {
            return nil
        }
        return (texture, Ink(1, 1, 1, color.a))
    }
    func textTexture(_ text: String, size: Double, mono: Bool, scale: Double, maxWidth: Double) -> (any MTLTexture)? {
        textTexture(runs: [StyledTextRun(text, Ink(1, 1, 1))], size: size, mono: mono, scale: scale, maxWidth: maxWidth)
    }
    func textTexture(
        runs: [StyledTextRun], size: Double, mono: Bool, scale: Double, maxWidth: Double? = nil,
        fontName: String? = nil, tracking: Double = 0
    ) -> (any MTLTexture)? {
        let pixelHeight = ceil(size * scale * 1.65)
        guard size > 0, scale > 0, (1...8192).contains(pixelHeight),
            maxWidth.map({ $0.isFinite && $0 > 0 }) ?? true
        else { return nil }
        let colors = runs.map { resolveInk($0.ink) }
        let key =
            "text|\(size)|\(mono)|\(fontName ?? "")|\(tracking)|\(scale)|"
            + zip(runs, colors).map { run, ink in
                "\(run.text.utf8.count):\(run.text):\(String(describing:run.style)):\(ink.r),\(ink.g),\(ink.b),\(ink.a)"
            }.joined(separator: "|")
        // Keep one full line across resizes. Only ellipsized lines depend on the box width.
        if let cached = cachedText(key, fitting: maxWidth) { return cached }
        let truncatedKey = maxWidth.map { "width|\($0)|" + key }
        if let truncatedKey, let cached = cachedText(truncatedKey) { return cached }
        let attributed = NSMutableAttributedString(string: "")
        for (run, color) in zip(runs, colors) {
            // Shape at logical size to preserve optical sizing and align with layout.
            let font =
                fontName.map { CTFontCreateWithName($0 as CFString, size, nil) }
                ?? TextTypography.font(style: run.style, size: size, mono: mono)
            var attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(
                    red: color.r, green: color.g, blue: color.b, alpha: color.a),
            ]
            if tracking != 0 { attributes[.kern] = tracking }
            attributed.append(NSAttributedString(string: run.text, attributes: attributes))
        }
        var line = CTLineCreateWithAttributedString(attributed)
        var ascent: CGFloat = 0
        let naturalWidth = CTLineGetTypographicBounds(line, &ascent, nil, nil)
        var lineWidth = naturalWidth
        var cacheKey = key
        if let maxWidth, let truncatedKey, naturalWidth > maxWidth {
            let token = CTLineCreateWithAttributedString(
                NSAttributedString(string: "…", attributes: attributed.attributes(at: 0, effectiveRange: nil)))
            line = CTLineCreateTruncatedLine(line, maxWidth, .end, token) ?? token
            lineWidth = CTLineGetTypographicBounds(line, &ascent, nil, nil)
            cacheKey = truncatedKey
        }
        let width = Int(min(8192, max(1, ceil(lineWidth * scale) + 2)))
        let height = Int(pixelHeight)
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: scale, y: scale)
        context.textPosition = CGPoint(x: 0, y: CGFloat(height) / scale - ascent - 2)
        CTLineDraw(line, context)
        guard let texture = device.texture(uploading: context) else { return nil }
        cacheText(texture, key: cacheKey, naturalWidth: naturalWidth)
        return texture
    }
    private func cachedText(_ key: String, fitting maxWidth: Double? = nil) -> (any MTLTexture)? {
        guard let entry = textCache[key] else { return nil }
        if let maxWidth, entry.naturalWidth > maxWidth { return nil }
        textCache[key]?.frame = frame
        return entry.texture
    }
    private func cacheText(_ texture: any MTLTexture, key: String, naturalWidth: Double = 0) {
        rasterizationCount += 1
        // Metal rounds small textures up to allocation boundaries. Charge that cost once.
        let allocated = texture.allocatedSize
        let bytes = allocated > 0 ? allocated : texture.width * texture.height * 4
        let entry = CachedText(texture: texture, naturalWidth: naturalWidth, bytes: bytes, frame: frame)
        let previous = textCache.updateValue(entry, forKey: key)
        cachedBytes += bytes - (previous?.bytes ?? 0)
    }
    func removeAll() {
        textCache.removeAll()
        cachedBytes = 0
    }
    private var exceedsBudget: Bool {
        textCache.count > 900 || cachedBytes > 32 * 1024 * 1024
    }
    func trimTextCache() {
        guard exceedsBudget else { return }
        // Keep the visible frame warm. Clearing the whole cache at the limit
        // repeatedly rasterized all on-screen text during long chat scrolls.
        let stale = textCache.filter { $0.value.frame != frame }.sorted { $0.value.frame < $1.value.frame }
        for (key, entry) in stale {
            guard exceedsBudget else { break }
            textCache.removeValue(forKey: key)
            cachedBytes -= entry.bytes
        }
    }
    func iconTexture(_ id: IconName, size: Double, scale: Double) -> (any MTLTexture)? {
        let key = "icon|\(id)|\(size)|\(scale)"
        if let texture = cachedText(key) { return texture }
        guard let context = MetalIconMask.draw(id, size: size, scale: scale),
            let texture = device.texture(uploading: context)
        else { return nil }
        cacheText(texture, key: key)
        return texture
    }
}
