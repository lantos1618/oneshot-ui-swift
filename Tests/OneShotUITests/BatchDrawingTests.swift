import Foundation
import OneShotUI
import Testing

struct BatchDrawingTests {
    private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.000001 }
    @Test func thousandsOfCenteredMarksProduceOneFlatMeshWithSixVerticesEach() {
        let marks = (0..<2237).map {
            UIBatchMark(Double($0 % 100), Double($0 / 100), 1.5, opacity: 0.5)
        }
        var resolutions = 0
        let vertices = UIBatchDrawing.vertices(
            marks, ink: .text.opacity(0.4),
            resolveInk: { ink in
                resolutions += 1
                return Ink(0.8, 0.6, 0.2, ink.a)
            })
        #expect(vertices.count == 2237 * 6 && resolutions == 1)
        #expect(
            vertices[0].position == .init(-0.75, -0.75) && vertices[2].position == .init(0.75, 0.75)
        )
        #expect(vertices[0].uv == .init(0, 0) && vertices[2].uv == .init(1, 1))
        #expect(
            vertices.allSatisfy {
                close($0.ink.a, 0.2) && close($0.ink.r, 0.16) && $0.ink.role == nil
            })
    }
    @Test func clippedMarksRetainCircleUVAndRejectInvalidOrInvisibleGeometry() {
        let marks = [
            UIBatchMark(10, 10, 10), UIBatchMark(200, 200, 5), UIBatchMark(.nan, 0, 2),
            UIBatchMark(0, 0, -2), UIBatchMark(0, 0, 2, opacity: .nan),
            UIBatchMark(0, 0, 2, opacity: 0),
        ]
        let vertices = UIBatchDrawing.vertices(
            marks, ink: Ink(1, 0, 0, 0.5), clip: Rect(10, 5, 20, 10))
        #expect(
            vertices.count == 6 && vertices[0].position == .init(10, 5)
                && vertices[0].uv == .init(0.5, 0))
        #expect(vertices[2].position == .init(15, 15) && vertices[2].uv == .init(1, 1))
        #expect(vertices.allSatisfy { $0.ink == Ink(0.5, 0, 0, 0.5) })
        #expect(UIBatchDrawing.vertices([.init(0, 0, 2)], ink: Ink(.infinity, 0, 0)).isEmpty)
        #expect(
            UIBatchDrawing.vertices([.init(0, 0, 2)], ink: .text, clip: Rect(0, 0, .infinity, 1))
                .isEmpty)
    }
    @Test func radialConcentricGeometryUsesRadiiInMinimumDimensionUnits() throws {
        let g = try #require(
            UIRadialGradient.Geometry(
                in: Rect(10, 20, 200, 100), from: .init(0.5, 0.5), fromRadius: 0,
                to: .init(0.5, 0.5), toRadius: 0.5))
        #expect(close(try #require(g.progress(at: .init(110, 70))), 0))
        #expect(close(try #require(g.progress(at: .init(135, 70))), 0.5))
        #expect(close(try #require(g.progress(at: .init(160, 70))), 1))
        #expect(close(try #require(g.progress(at: .init(210, 70))), 2))
        #expect(close(try #require(g.progress(at: .init(110, 95))), 0.5))
    }
    @Test func focalTwoCircleProgressMatchesKnownInterpolatedCircles() throws {
        let box = Rect(0, 0, 200, 200),
            g = try #require(
                UIRadialGradient.Geometry(
                    in: box, from: .init(0.325, 0.325), fromRadius: 0.05, to: .init(0.5, 0.5),
                    toRadius: 0.5))
        // At t=.5: center=(82.5,82.5), radius=55. This is not a concentric approximation.
        let t = try #require(g.progress(at: .init(137.5, 82.5)))
        #expect(close(t, 0.5))
        #expect(close(try #require(g.progress(at: .init(75, 65))), 0))
        #expect(close(try #require(g.progress(at: .init(200, 100))), 1))
        #expect(g.progress(at: .init(.nan, 0)) == nil)
    }
    @Test func coneLinearDegeneracyZeroRadiiAndIdenticalCirclesHaveFiniteConsistentResults() throws
    {
        // |delta| == radiusDelta, so the quadratic coefficient is exactly zero.
        let linear = UIRadialGradient.progress(
            relative: .init(1, 0), delta: .init(1, 0), radius: 0, radiusDelta: 1)
        #expect(close(try #require(linear), 0.5))
        #expect(
            UIRadialGradient.progress(
                relative: .init(0, 1), delta: .init(0, 0), radius: 1, radiusDelta: 0) == nil)
        #expect(
            UIRadialGradient.progress(
                relative: .init(1, 0), delta: .init(0, 0), radius: 0, radiusDelta: 0) == nil)
        #expect(
            UIRadialGradient.progress(
                relative: .init(0, 1), delta: .init(1, 0), radius: 0, radiusDelta: 0) == nil)
        #expect(
            UIRadialGradient.progress(
                relative: .init(0, 0), delta: .init(1, 0), radius: 0, radiusDelta: 1) == nil)
        #expect(
            UIRadialGradient.Geometry(
                in: Rect(0, 0, 0, 1), from: .init(0, 0), fromRadius: 0, to: .init(1, 1), toRadius: 1
            ) == nil)
        #expect(
            UIRadialGradient.Geometry(
                in: Rect(0, 0, 10, 10), from: .init(0, 0), fromRadius: -1, to: .init(1, 1),
                toRadius: 1) == nil)
        let far = UIRadialGradient.progress(
            relative: .init(1e100, 0), delta: .init(0, 0), radius: 0, radiusDelta: 1e99)
        #expect(close(try #require(far), 10))
    }
    @Test
    func radialStopsResolveThemeBeforePremultiplicationPreserveHardDuplicatesAndFixDescendingStops()
        throws
    {
        var count = 0
        let stops = try #require(
            UIRadialGradient.resolvedStops(
                [
                    .init(0, .accent.opacity(0)), .init(0.5, .accent), .init(0.25, .danger),
                    .init(1, .danger),
                ],
                resolveInk: { ink in
                    count += 1
                    return ink.role == .accent ? Ink(1, 0, 0, ink.a) : Ink(0, 0, 1, ink.a)
                }))
        #expect(count == 4 && stops.map(\.location) == [0, 0.5, 0.5, 1])
        #expect(stops[0].ink == Ink(0, 0, 0, 0))
        #expect(UIRadialGradient.color(at: 0.5, stops: stops) == Ink(0, 0, 1))
        #expect(UIRadialGradient.color(at: -100, stops: stops) == Ink(0, 0, 0, 0))
        #expect(UIRadialGradient.color(at: 100, stops: stops) == Ink(0, 0, 1))
        let middle = try #require(UIRadialGradient.color(at: 0.25, stops: stops))
        #expect(middle == Ink(0.5, 0, 0, 0.5))
        #expect(UIRadialGradient.resolvedStops([.init(.nan, .accent)]) == nil)
        #expect(UIRadialGradient.resolvedStops([.init(0, Ink(0, 0, 0, .nan))]) == nil)
        #expect(UIRadialGradient.color(at: .nan, stops: stops) == nil)
    }
    @Test func newCommandsRoundTripCodableWithRolesAndMarkOpacity() throws {
        let commands: [DrawCommand] = [
            .marks([.init(3, 4, 2, opacity: 0.3)], .circle, .accent.opacity(0.5)),
            .radialGradient(
                Rect(0, 0, 20, 20), .init(0.325, 0.325), 0.05, .init(0.5, 0.5), 0.5,
                [.init(0, .panel), .init(1, .line)]),
        ]
        let encoded = try canonicalTestJSON(commands),
            decoded = try JSONDecoder().decode([DrawCommand].self, from: encoded)
        #expect(try canonicalTestJSON(decoded) == encoded)
        guard case .marks(let marks, let shape, let ink) = decoded[0] else {
            Issue.record("Marks changed command kind")
            return
        }
        #expect(marks == [.init(3, 4, 2, opacity: 0.3)] && shape == .circle && ink.role == .accent)
    }
    @Test func feedbackTransformsCentersAndSizesButAppliesGlobalOpacityOnlyToInk() {
        var source = DrawingList<ControlAction>(width: 100, height: 100),
            output = DrawingList<ControlAction>(width: 300, height: 300)
        source.commands = [
            .marks([.init(10, 20, 4, opacity: 0.3)], .square, .text.opacity(0.5)),
            .radialGradient(
                Rect(10, 20, 50, 60), .init(0.325, 0.325), 0.05, .init(0.5, 0.5), 0.5,
                [.init(0, .panel), .init(1, .line)]),
        ]
        UIFeedbackDrawing.append(
            source, dx: 3, dy: 4, scale: 2, opacity: 0.25, clip: Rect(0, 0, 300, 300), into: &output
        )
        guard case .marks(let marks, let shape, let ink) = output.commands[0],
            case .radialGradient(let rect, let from, let r0, let to, let r1, let stops) =
                output.commands[1]
        else {
            Issue.record("Feedback lost batch commands")
            return
        }
        #expect(marks == [.init(23, 44, 8, opacity: 0.3)] && shape == .square && ink.a == 0.125)
        #expect(
            rect == Rect(23, 44, 100, 120) && from == .init(0.325, 0.325) && to == .init(0.5, 0.5)
                && r0 == 0.05 && r1 == 0.5)
        #expect(stops.allSatisfy { $0.ink.a == 0.25 } && stops[0].ink.role == .panel)
    }
}
