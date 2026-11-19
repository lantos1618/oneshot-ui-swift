import Foundation
import Testing
import OneShotUI

struct DrawingLayerTests {
    private var content: [DrawCommand] {
        [
            .rounded(Rect(0, 0, 120, 44), 6, .panel),
            .text(Rect(10, 8, 100, 25), "Cached glyphs", 13, .text, false),
        ]
    }
    private func layer(
        id: String = "card", revision: UInt64 = 1, width: Double = 120, height: Double = 44,
        in rect: Rect = Rect(10, 20, 120, 44), rotation: Double = 0, opacity: Double = 1,
        commands: [DrawCommand]? = nil
    ) -> UIDrawingLayer {
        .init(
            id: id, revision: revision, width: width, height: height, in: rect, rotation: rotation,
            opacity: opacity, commands: commands ?? content)
    }
    @Test func destinationRotationAndOpacityDoNotAlterCanonicalRasterOrCacheIdentity() throws {
        let a = layer(),
            b = layer(in: Rect(250, 300, 180, 66), rotation: 1.5 * Double.pi / 180, opacity: 0.4),
            pa = try #require(a.rasterPlan(scaleX: 2, scaleY: 2)),
            pb = try #require(b.rasterPlan(scaleX: 2, scaleY: 2))
        #expect(pa.pixelWidth == 240 && pa.pixelHeight == 88 && pa.bytes == 240 * 88 * 4)
        #expect(
            pa.pixelWidth == pb.pixelWidth && pa.pixelHeight == pb.pixelHeight && pa.opacity == 1
                && pb.opacity == 0.4)
        #expect(
            UIDrawingLayer.CacheKey(layer: a, plan: pa, palette: [1])
                == UIDrawingLayer.CacheKey(layer: b, plan: pb, palette: [1]))
        #expect(try canonicalTestJSON(a.commands) == canonicalTestJSON(b.commands))
    }
    @Test func revisionOriginalSizePixelDensityPaletteAndPreparedImageGenerationInvalidate() throws
    {
        let a = layer(), plan = try #require(a.rasterPlan(scaleX: 2, scaleY: 2)),
            base = UIDrawingLayer.CacheKey(
                layer: a, plan: plan, palette: [1], preparedImages: [.init("image", generation: 2)])
        let revision = layer(revision: 2), size = layer(width: 121),
            low = try #require(a.rasterPlan(scaleX: 1, scaleY: 1))
        #expect(
            base
                != UIDrawingLayer.CacheKey(
                    layer: revision, plan: plan, palette: [1],
                    preparedImages: [.init("image", generation: 2)]))
        #expect(
            base
                != UIDrawingLayer.CacheKey(
                    layer: size, plan: plan, palette: [1],
                    preparedImages: [.init("image", generation: 2)]))
        #expect(
            base
                != UIDrawingLayer.CacheKey(
                    layer: a, plan: low, palette: [1],
                    preparedImages: [.init("image", generation: 2)]))
        #expect(
            base
                != UIDrawingLayer.CacheKey(
                    layer: a, plan: plan, palette: [2],
                    preparedImages: [.init("image", generation: 2)]))
        #expect(
            base
                != UIDrawingLayer.CacheKey(
                    layer: a, plan: plan, palette: [1],
                    preparedImages: [.init("image", generation: 3)]))
        let
            forward = UIDrawingLayer.CacheKey(
                layer: a, plan: plan, palette: [1],
                preparedImages: [.init("a", generation: 1), .init("b", generation: 2)]),
            backward = UIDrawingLayer.CacheKey(
                layer: a, plan: plan, palette: [1],
                preparedImages: [.init("b", generation: 2), .init("a", generation: 1)])
        #expect(forward == backward)
    }
    @Test func axisPixelAndNonfiniteGuardsRunBeforeAnyUnsafeIntegerConversion() {
        #expect(
            layer(width: 4096, height: 4096).rasterPlan(scaleX: 1, scaleY: 1)?.bytes == 64 * 1024
                * 1024)
        #expect(layer(width: 4097).rasterPlan(scaleX: 1, scaleY: 1) == nil)
        #expect(layer(width: 2048.1).rasterPlan(scaleX: 2, scaleY: 2) == nil)
        #expect(layer(width: .greatestFiniteMagnitude).rasterPlan(scaleX: 2, scaleY: 2) == nil)
        #expect(layer().rasterPlan(scaleX: .infinity, scaleY: 1) == nil)
        #expect(layer(in: Rect(.nan, 0, 10, 10)).rasterPlan(scaleX: 1, scaleY: 1) == nil)
        #expect(layer(rotation: .nan).rasterPlan(scaleX: 1, scaleY: 1) == nil)
        #expect(layer(opacity: .infinity).rasterPlan(scaleX: 1, scaleY: 1) == nil)
        #expect(layer(opacity: 2).rasterPlan(scaleX: 1, scaleY: 1)?.opacity == 1)
        #expect(layer(opacity: -1).rasterPlan(scaleX: 1, scaleY: 1)?.opacity == 0)
    }
    @Test func rotatedBoundsAreConservativeAndZeroOpacityOrClipsNeedNoPrepass() throws {
        let rotated = layer(in: Rect(100, 100, 100, 20), rotation: Double.pi / 2),
            plan = try #require(rotated.rasterPlan(scaleX: 1, scaleY: 1))
        #expect(
            abs(plan.bounds.x - 140) < 1e-8 && abs(plan.bounds.y - 60) < 1e-8
                && abs(plan.bounds.width - 20) < 1e-8 && abs(plan.bounds.height - 100) < 1e-8)
        #expect(
            plan.isVisible(in: Rect(140, 60, 10, 10)) && !plan.isVisible(in: Rect(100, 100, 10, 10))
        )
        let transparent = try #require(layer(opacity: 0).rasterPlan(scaleX: 1, scaleY: 1))
        #expect(!transparent.isVisible(in: Rect(0, 0, 500, 500)))
        var clips = DisplayClipStack(viewport: Rect(0, 0, 500, 500))
        clips.consume(.clipRounded(Rect(0, 0, 20, 20), 4))
        #expect(!plan.isVisible(in: clips.current))
        clips.consume(.unclip)
        #expect(plan.isVisible(in: clips.current))
    }
    @Test func feedbackTransformsOnlyLayerDestinationAndGroupAlphaLeavingLocalGlyphsUntouched()
        throws
    {
        let original = layer(in: Rect(20, 30, 120, 44), rotation: 0.03, opacity: 0.6)
        var source = DrawingList<ControlAction>(width: 500, height: 500)
        source.commands = [.layer(original)]
        var output = DrawingList<ControlAction>(width: 1000, height: 1000)
        UIFeedbackDrawing.append(
            source, dx: 10, dy: 20, scale: 1.5, anchor: .init(2, 3), opacity: 0.5,
            clip: Rect(0, 0, 1000, 1000), into: &output)
        let result = try #require(
            output.commands.compactMap {
                if case .layer(let l) = $0 { return l }
                return nil
            }.first)
        #expect(
            result.destination == Rect(39, 63.5, 180, 66) && result.rotation == 0.03
                && result.opacity == 0.3)
        #expect(
            result.width == original.width && result.height == original.height
                && result.id == original.id && result.revision == original.revision)
        #expect(try canonicalTestJSON(result.commands) == canonicalTestJSON(original.commands))
    }
    @Test func groupOpacityDoesNotMultiplyResolvedChildInkOrLocalNestedLayerOpacity() throws {
        let
            inner = layer(
                id: "inner", opacity: 0.7, commands: [.fill(Rect(0, 0, 20, 20), Ink(1, 0, 0, 0.5))]),
            outer = layer(opacity: 0.5, commands: [.layer(inner)])
        var source = DrawingList<ControlAction>(width: 500, height: 500)
        source.commands = [.layer(outer)]
        var target = DrawingList<ControlAction>(width: 500, height: 500)
        UIFeedbackDrawing.append(source, opacity: 0.5, clip: Rect(0, 0, 500, 500), into: &target)
        let
            a = try #require(
                target.commands.compactMap {
                    if case .layer(let l) = $0 { return l }
                    return nil
                }.first),
            b = try #require(
                a.commands.compactMap {
                    if case .layer(let l) = $0 { return l }
                    return nil
                }.first)
        #expect(a.opacity == 0.25 && b.opacity == 0.7)
        #expect(
            b.commands.contains {
                if case .fill(_, let ink) = $0 { return ink.a == 0.5 }
                return false
            })
    }
    @Test func nestedDepthAndCommandLimitsShareOneBudgetAndImageRetentionFindsDescendants() throws {
        var nested = layer(id: "depth0", commands: [.preparedImage(Rect(0, 0, 20, 20), "deep", 1)])
        for depth in 1..<8 { nested = layer(id: "depth\(depth)", commands: [.layer(nested)]) }
        let valid = try #require(UIDrawingLayer.inspect([.layer(nested)]))
        #expect(
            valid.depth == 8 && valid.layerCount == 8 && valid.commandCount == 9
                && valid.preparedImageKeys == ["deep"])
        #expect(UIDrawingLayer.inspect([.layer(layer(commands: [.layer(nested)]))]) == nil)
        let many = [DrawCommand](repeating: .fill(Rect(0, 0, 1, 1), .panel), count: 100_000)
        #expect(UIDrawingLayer.inspect(many)?.commandCount == 100_000)
        #expect(UIDrawingLayer.inspect([.layer(layer(commands: many))]) == nil)
    }
    @Test func paletteFingerprintIncludesEveryRoleAndAlphaAndRejectsNonfiniteResolution() throws {
        let plain = try #require(UIDrawingLayer.paletteFingerprint(resolveInk: { $0 })),
            changed = try #require(
                UIDrawingLayer.paletteFingerprint(resolveInk: { ink in
                    var ink = ink
                    if ink.role == .accent { ink.a = 0.4 }
                    return ink
                }))
        #expect(plain.count == (ColorRole.allCases.count + 3) * 4 && plain != changed)
        let invalid = UIDrawingLayer.paletteFingerprint(resolveInk: { ink in
            var ink = ink
            if ink.role == .panel { ink.r = .nan }
            return ink
        })
        #expect(invalid == nil)
    }
    @Test func nestedDrawingCodableRoundTripsAndRejectsBeyondLayerDecodeDepth() throws {
        let
            original = [
                DrawCommand.layer(
                    layer(commands: [
                        .layer(layer(id: "inner")),
                        .text(Rect(0, 0, 40, 20), "Title", 13, .text, false),
                    ]))
            ], data = try canonicalTestJSON(original),
            decoded = try JSONDecoder().decode([DrawCommand].self, from: data)
        #expect(try canonicalTestJSON(decoded) == data)
        var tooDeep = layer(id: "depth0", commands: [])
        for depth in 1..<9 { tooDeep = layer(id: "depth\(depth)", commands: [.layer(tooDeep)]) }
        let invalid = try canonicalTestJSON([DrawCommand.layer(tooDeep)])
        #expect(throws: (any Error).self) {
            _ = try JSONDecoder().decode([DrawCommand].self, from: invalid)
        }
    }
}
