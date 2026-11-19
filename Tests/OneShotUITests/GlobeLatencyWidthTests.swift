import Foundation
import CoreText
import Testing
import OneShotUI

struct GlobeLatencyWidthTests {
    private func width(_ text: String, size: Double, mono: Bool) -> Double {
        let line = CTLineCreateWithAttributedString(
            TextTypography.attributed([StyledTextRun(text, .text)], size: size, mono: mono))
        return CTLineGetTypographicBounds(line, nil, nil, nil)
    }
    @Test func completeSourceLatenciesFitMonospaceDrawingAndLeaveTheirLabelsRoomAt390And1280()
        throws
    {
        let hubs: [UIGlobe.Hub] = [
            .init("London", -0.1, 51.5), .init("New York", -74, 40.7), .init("Zürich", 8.5, 47.4),
            .init("Singapore", 103.8, 1.35), .init("São Paulo", -46.6, -23.5),
        ]
        let routes: [UIGlobe.Route] = [
            .init(from: 0, to: 1, ms: 72), .init(from: 2, to: 3, ms: 164),
            .init(from: 4, to: 0, ms: 187),
        ]
        // Full-row body widths after the gallery's sidebar/card/header insets.
        for (bodyWidth, viewportWidth) in [(294.0, 390.0), (944.0, 1280.0)] {
            var model = UIGlobe(hubs: hubs, routes: routes, land: [])
            model.prepare(width: bodyWidth, viewportWidth: viewportWidth)
            model.advance(at: 0, visible: true, reducedMotion: true)
            let body = Rect(20, 30, bodyWidth, model.contentSize.height),
                layout = try #require(model.layout(in: body))
            var drawing = DrawingList<ControlAction>(width: viewportWidth, height: 2000)
            model.draw(in: body, into: &drawing)
            let latencies = drawing.commands.compactMap {
                command -> (Rect, String, Double, Bool)? in
                if case .rightText(let rect, let text, let size, _, let mono) = command,
                    text.hasSuffix(" ms")
                {
                    return (rect, text, size, mono)
                }
                return nil
            }
            #expect(latencies.map { $0.1 } == ["72 ms", "164 ms", "187 ms"])
            for (i, latency) in latencies.enumerated() {
                let (rect, text, size, mono) = latency, row = layout.rows[i]
                #expect(mono && size == 11 && width(text, size: size, mono: mono) + 1 <= rect.width)
                #expect(
                    row.contains(rect) && abs(rect.x + rect.width - (row.x + row.width - 8)) < 1e-9)
                let hit = try #require(drawing.hits.first { $0.value == "globe.route.\(i)" })
                // Clipping the final row can round its bottom by a few ulps.
                #expect(
                    abs(hit.rect.x - row.x) < 1e-8 && abs(hit.rect.y - row.y) < 1e-8
                        && abs(hit.rect.width - row.width) < 1e-8
                        && abs(hit.rect.height - row.height) < 1e-8)
                let labels = drawing.commands.compactMap {
                    command -> (Rect, String, Double, Bool)? in
                    if case .text(let rect, let text, let size, _, let mono) = command, size == 12,
                        rect.x == row.x + 24, row.contains(rect)
                    {
                        return (rect, text, size, mono)
                    }
                    return nil
                }
                #expect(!labels.isEmpty)
                #expect(
                    labels.allSatisfy { label in
                        width(label.1, size: label.2, mono: label.3) <= label.0.width + 0.001
                            && label.0.x + label.0.width + 8 <= rect.x + 0.001
                    })
            }
            let revision = model.geometryRevision
            model.prepare(width: bodyWidth, viewportWidth: viewportWidth)
            #expect(model.geometryRevision == revision)
        }
    }
}
