import Foundation
import Testing
import OneShotUI

struct DrawCommandThemeTests {
    @Test func gradientsStyledRunsAndLiteralAlphaKeepTheirNoncolorData() throws {
        let rect = Rect(2, 3, 40, 50), start = UIChartVertex(0, 0), end = UIChartVertex(1, 1)
        let literal = Ink(0.1, 0.2, 0.3, 0.4), semantic = Ink.panel.opacity(0.6)
        let stops = [
            UIGradientStop(0, semantic), UIGradientStop(0, literal), UIGradientStop(1, .text),
        ]
        let runs = [
            StyledTextRun("bold", semantic, style: TextStyle(bold: true)),
            StyledTextRun("literal", literal),
        ]
        let source: [DrawCommand] = [
            .linearGradient(rect, start, end, stops),
            .radialGradient(rect, start, 0.2, end, 0.7, stops), .styledText(rect, runs, 13, true),
        ]
        let expectedStops = [
            UIGradientStop(0, UIColorTheme.paper.resolve(semantic)), UIGradientStop(0, literal),
            UIGradientStop(1, UIColorTheme.paper.resolve(.text)),
        ]
        let expected: [DrawCommand] = [
            .linearGradient(rect, start, end, expectedStops),
            .radialGradient(rect, start, 0.2, end, 0.7, expectedStops),
            .styledText(
                rect,
                [
                    StyledTextRun(
                        "bold", UIColorTheme.paper.resolve(semantic), style: TextStyle(bold: true)),
                    StyledTextRun("literal", literal),
                ], 13, true),
        ]
        #expect(try canonicalTestJSON(source.map { $0.resolvingColors(with: .paper) }) == canonicalTestJSON(expected))
        #expect(stops[0].ink.role == .panel && runs[0].ink.role == .panel)
    }
    @Test func layerRevisionUsesLegacyNamespaceAndRecursesWithoutChangingGeometry() throws {
        let local = Rect(0, 0, 40, 40), destination = Rect(12, 16, 40, 40)
        let inner = UIDrawingLayer(
            id: "inner", revision: 7, width: 40, height: 40, in: local,
            commands: [.fill(local, .panel)])
        let original = UIDrawingLayer(
            id: "card", revision: 7, width: 40, height: 40, in: destination, rotation: 0.03,
            opacity: 0.7, commands: [.layer(inner), .text(local, "Card", 12, .text, false)])
        guard case .layer(let light) = DrawCommand.layer(original).resolvingColors(with: .light),
            case .layer(let dark) = DrawCommand.layer(original).resolvingColors(with: .sting),
            case .layer(let child) = light.commands[0], case .fill(_, let fill) = child.commands[0]
        else {
            Issue.record("Lost themed layer hierarchy")
            return
        }
        #expect(light.revision == 2_159_284_334_921_491_936)
        #expect(dark.revision == 8_321_269_341_302_215_693)
        #expect(child.revision == light.revision && fill == UIColorTheme.light.resolve(.panel))
        #expect(
            light.id == original.id && light.width == 40 && light.height == 40
                && light.destination == destination && light.rotation == 0.03
                && light.opacity == 0.7)
        #expect(original.revision == 7 && inner.revision == 7)
        #expect(
            try canonicalTestJSON(original.commands)
                == canonicalTestJSON([DrawCommand.layer(inner), .text(local, "Card", 12, .text, false)]))
    }
    @Test func excessiveNestingIsReturnedUnchangedAndNoncolorCommandsPassThrough() throws {
        let rect = Rect(0, 0, 20, 20)
        let untouched: [DrawCommand] = [
            .backdrop(rect, 4, 10), .image(rect, "image"), .imagePreview(rect, "preview", true),
            .preparedImage(rect, "prepared", 2), .mediaPreview(rect, "video", .video), .clip(rect),
            .clipRounded(rect, 3), .unclip,
        ]
        #expect(
            try canonicalTestJSON(untouched.map { $0.resolvingColors(with: .paper) }) == canonicalTestJSON(untouched))
        var layer = UIDrawingLayer(
            id: "0", revision: 7, width: 20, height: 20, in: rect, commands: [.fill(rect, .panel)])
        for index in 1...UIDrawingLayer.Limits.maximumDepth {
            layer = UIDrawingLayer(
                id: "\(index)", revision: 7, width: 20, height: 20, in: rect,
                commands: [.layer(layer)])
        }
        #expect(UIDrawingLayer.inspect([.layer(layer)]) == nil)
        #expect(
            try canonicalTestJSON([DrawCommand.layer(layer).resolvingColors(with: .light)])
                == canonicalTestJSON([DrawCommand.layer(layer)]))
    }
}
