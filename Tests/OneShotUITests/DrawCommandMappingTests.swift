import Foundation
import Testing

@testable import OneShotUI

struct DrawCommandMappingTests {
    private func encoded(_ commands: [DrawCommand]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(commands)
    }
    private static let r = Rect(10, 20, 30, 40), ink = Ink(0.2, 0.4, 0.6, 0.8), a = UIChartVertex(0, 0),
        b = UIChartVertex(1, 1)
    private static let stops = [UIGradientStop(0, ink), UIGradientStop(1, ink)],
        runs = [StyledTextRun("run", ink, style: TextStyle(bold: true))]
    private static let layer = UIDrawingLayer(
        id: "layer", revision: 3, width: 30, height: 40, in: r, rotation: 0.1, opacity: 0.8,
        commands: [.fill(Rect(0, 0, 30, 40), ink)])
    /// One command of every case. `caseName` has no `default`, so a new case fails to compile here.
    private static let everyCase: [DrawCommand] = [
        .backdrop(r, 4, 0.8), .layer(layer), .fill(r, ink), .linearGradient(r, a, b, stops),
        .radialGradient(r, a, 0.2, b, 0.7, stops),
        .marks([UIBatchMark(1, 2, 3, opacity: 0.5)], .circle, ink), .ellipse(r, ink), .rounded(r, 4, ink),
        .roundedStroke(r, 4, 2, ink),
        .text(r, "t", 12, ink, false), .wordmark(r, "w", ink), .rightText(r, "t", 12, ink, true),
        .centerText(r, "t", 12, ink, false), .styledText(r, runs, 12, false),
        .line(1, 2, 3, 4, 2, ink), .arc(r, 0, 1, 2, ink), .triangle(1, 2, 3, 4, 5, 6, ink),
        .triangleStrip([a, b], ink),
        .image(r, "i"), .mediaPreview(r, "m", .video), .imagePreview(r, "p", true), .preparedImage(r, "k", 0.8),
        .tintedImage(r, "t", ink), .imageGlow(r, "g", 4, ink),
        .icon(r, .close, ink), .rotatedIcon(r, .close, ink, 0.5), .clip(r), .clipRounded(r, 4), .unclip,
    ]
    private static func caseName(_ command: DrawCommand) -> String {
        switch command {
        case .backdrop: "backdrop"
        case .layer: "layer"
        case .fill: "fill"
        case .linearGradient: "linearGradient"
        case .radialGradient: "radialGradient"
        case .marks: "marks"
        case .ellipse: "ellipse"
        case .rounded: "rounded"
        case .roundedStroke: "roundedStroke"
        case .text: "text"
        case .wordmark: "wordmark"
        case .rightText: "rightText"
        case .centerText: "centerText"
        case .styledText: "styledText"
        case .line: "line"
        case .arc: "arc"
        case .triangle: "triangle"
        case .triangleStrip: "triangleStrip"
        case .image: "image"
        case .mediaPreview: "mediaPreview"
        case .imagePreview: "imagePreview"
        case .preparedImage: "preparedImage"
        case .tintedImage: "tintedImage"
        case .imageGlow: "imageGlow"
        case .icon: "icon"
        case .rotatedIcon: "rotatedIcon"
        case .clip: "clip"
        case .clipRounded: "clipRounded"
        case .unclip: "unclip"
        }
    }
    /// Every case scaled by `s` about the origin, moved by (dx,dy), and faded by `f`.
    private static func expected(dx: Double, dy: Double, s: Double, f: Double) -> [DrawCommand] {
        let m = Rect(r.x * s + dx, r.y * s + dy, r.width * s, r.height * s)
        let c = ink.opacity(f)
        let faded = stops.map { UIGradientStop($0.location, $0.ink.opacity(f)) }
        func p(_ x: Double, _ y: Double) -> UIChartVertex { .init(x * s + dx, y * s + dy) }
        let pa = p(0, 0)
        let pb = p(1, 1)
        let l1 = p(1, 2)
        let l2 = p(3, 4)
        let l3 = p(5, 6)
        return [
            .backdrop(m, 4 * s, 0.8 * f),
            .layer(
                UIDrawingLayer(
                    id: "layer", revision: 3, width: 30, height: 40, in: m, rotation: 0.1, opacity: 0.8 * f,
                    commands: layer.commands)), .fill(m, c),
            .linearGradient(m, a, b, faded), .radialGradient(m, a, 0.2, b, 0.7, faded),
            .marks([UIBatchMark(l1.x, l1.y, 3 * s, opacity: 0.5)], .circle, c), .ellipse(m, c), .rounded(m, 4 * s, c),
            .roundedStroke(m, 4 * s, 2 * s, c),
            .text(m, "t", 12 * s, c, false), .wordmark(m, "w", c), .rightText(m, "t", 12 * s, c, true),
            .centerText(m, "t", 12 * s, c, false),
            .styledText(m, [StyledTextRun("run", c, style: TextStyle(bold: true))], 12 * s, false),
            .line(l1.x, l1.y, l2.x, l2.y, 2 * s, c), .arc(m, 0, 1, 2 * s, c),
            .triangle(l1.x, l1.y, l2.x, l2.y, l3.x, l3.y, c), .triangleStrip([pa, pb], c),
            .image(m, "i"), .mediaPreview(m, "m", .video), .imagePreview(m, "p", true), .preparedImage(m, "k", 0.8 * f),
            .tintedImage(m, "t", c), .imageGlow(m, "g", 4 * s, c),
            .icon(m, .close, c), .rotatedIcon(m, .close, c, 0.5), .clip(m), .clipRounded(m, 4 * s), .unclip,
        ]
    }
    @Test func sampleCoversEveryCase() {
        #expect(Set(Self.everyCase.map(Self.caseName)).count == Self.everyCase.count)
        #expect(Self.everyCase.count == 29)
    }
    @Test func opacityFadesEveryPaintChannelAndKeepsGeometry() throws {
        #expect(
            try encoded(Self.everyCase.map { $0.opacity(0.5) }) == encoded(Self.expected(dx: 0, dy: 0, s: 1, f: 0.5)))
        #expect(try encoded(Self.everyCase.map { $0.opacity(1) }) == encoded(Self.everyCase))
        #expect(try encoded(Self.everyCase.map { $0.opacity(.nan) }) == encoded(Self.everyCase))
        #expect(try encoded(Self.everyCase.map { $0.opacity(2) }) == encoded(Self.everyCase))
    }
    @Test func mapRectsMovesEveryCaseAndScalesLengths() throws {
        let moved = Self.everyCase.map {
            $0.mapRects(
                { Rect($0.x * 2 + 5, $0.y * 2 + 7, $0.width * 2, $0.height * 2) },
                point: { .init($0.x * 2 + 5, $0.y * 2 + 7) }, length: { $0 * 2 })
        }
        #expect(try encoded(moved) == encoded(Self.expected(dx: 5, dy: 7, s: 2, f: 1)))
    }
    @Test func feedbackAppendMovesAndFadesEveryCase() throws {
        var source = DrawingList<ControlAction>(width: 100, height: 100)
        source.commands = Self.everyCase
        var list = DrawingList<ControlAction>(width: 100, height: 100)
        UIFeedbackDrawing.append(source, dx: 5, dy: 7, opacity: 0.5, clip: Rect(0, 0, 100, 100), into: &list)
        #expect(try encoded(list.commands) == encoded(Self.expected(dx: 5, dy: 7, s: 1, f: 0.5)))
    }
    @Test func accordionTranslationMovesEveryCase() throws {
        #expect(
            try encoded(Self.everyCase.map { UIComposableAccordionCommands.translated($0, x: 5, y: 7) })
                == encoded(Self.expected(dx: 5, dy: 7, s: 1, f: 1)))
    }
}
