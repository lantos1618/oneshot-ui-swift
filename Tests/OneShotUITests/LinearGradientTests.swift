import Foundation
import Testing
import OneShotUI

struct LinearGradientTests {
    let box = Rect(10, 20, 200, 100), red = Ink(1, 0, 0), blue = Ink(0, 0, 1)
    func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.000001 }
    func area(_ mesh: [UILinearGradient.Vertex]) -> Double {
        stride(from: 0, to: mesh.count, by: 3).reduce(0) { value, index in
            let a = mesh[index].position, b = mesh[index + 1].position, c = mesh[index + 2].position
            return value + abs((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)) / 2
        }
    }
    @Test func cssCardinalAnglesAndObliqueMagicCornersAreNormalized() {
        let up = UILinearGradient.endpoints(in: box, cssAngle: 0),
            right = UILinearGradient.endpoints(in: box, cssAngle: 90)
        #expect(up.0 == .init(0.5, 1) && up.1 == .init(0.5, 0))
        #expect(right.0 == .init(0, 0.5) && right.1 == .init(1, 0.5))
        let down = UILinearGradient.endpoints(in: box, cssAngle: 180),
            left = UILinearGradient.endpoints(in: box, cssAngle: 270)
        #expect(down.0 == .init(0.5, 0) && down.1 == .init(0.5, 1))
        #expect(left.0 == .init(1, 0.5) && left.1 == .init(0, 0.5))
        let diagonal = UILinearGradient.endpoints(in: box, cssAngle: 135)
        #expect(close(diagonal.0.x, 0.125) && close(diagonal.0.y, -0.25))
        #expect(close(diagonal.1.x, 0.875) && close(diagonal.1.y, 1.25))
        let shifted = UILinearGradient.endpoints(in: Rect(-900, 333, 200, 100), cssAngle: 495)
        #expect(close(shifted.0.x, diagonal.0.x) && close(shifted.1.y, diagonal.1.y))
    }
    @Test func perStopTrianglesCoverTheWholeRectangleAtEveryAngle() {
        for angle in [0.0, 12, 45, 90, 135, 180, 271, 359] {
            let ends = UILinearGradient.endpoints(in: box, cssAngle: angle)
            let mesh = UILinearGradient.mesh(
                in: box, from: ends.0, to: ends.1,
                stops: [.init(0, red), .init(0.37, .success), .init(1, blue)])
            #expect(mesh.count > 0 && mesh.count % 3 == 0 && mesh.count <= 36)
            #expect(close(area(mesh), box.width * box.height))
            #expect(
                mesh.allSatisfy {
                    box.contains($0.position.x, $0.position.y)
                        && [$0.ink.r, $0.ink.g, $0.ink.b, $0.ink.a].allSatisfy(\.isFinite)
                })
        }
    }
    @Test func duplicateLocationsPreserveHardStopsWithoutCrossingTriangles() {
        let stops: [UIGradientStop] = [
            .init(0, red), .init(0.5, red), .init(0.5, blue), .init(1, blue),
        ]
        let mesh = UILinearGradient.mesh(
            in: box, from: .init(0, 0.5), to: .init(1, 0.5), stops: stops)
        #expect(close(area(mesh), 20000))
        for index in stride(from: 0, to: mesh.count, by: 3) {
            let triangle = Array(mesh[index..<index + 3]), xs = triangle.map(\.position.x)
            #expect(xs.allSatisfy { $0 <= 110 } || xs.allSatisfy { $0 >= 110 })
            #expect(triangle.allSatisfy { $0.ink == red } || triangle.allSatisfy { $0.ink == blue })
        }
        let edge = mesh.filter { close($0.position.x, 110) }
        #expect(edge.contains { $0.ink == red } && edge.contains { $0.ink == blue })
    }
    @Test func themedColorsResolveBeforePremultipliedInterpolation() {
        var resolutions = 0
        let mesh = UILinearGradient.mesh(
            in: box, from: .init(0, 0.5), to: .init(1, 0.5),
            stops: [.init(0, Ink.accent.opacity(0)), .init(1, Ink.accent.opacity(1))],
            clip: Rect(110, 20, 100, 100),
            resolveInk: { ink in
                resolutions += 1
                return Ink(0.8, 0.4, 0.2, ink.a)
            })
        #expect(resolutions == 2 && close(area(mesh), 10000))
        let middle = mesh.filter { close($0.position.x, 110) }
        #expect(
            !middle.isEmpty
                && middle.allSatisfy {
                    close($0.ink.r, 0.4) && close($0.ink.g, 0.2) && close($0.ink.b, 0.1)
                        && close($0.ink.a, 0.5) && $0.ink.role == nil
                })
        let transparentRed = UILinearGradient.mesh(
            in: box, from: .init(0, 0.5), to: .init(1, 0.5),
            stops: [.init(0, Ink(1, 0, 0, 0)), .init(1, blue)], clip: Rect(110, 20, 100, 100))
        #expect(
            transparentRed.filter { close($0.position.x, 110) }.allSatisfy {
                $0.ink.r == 0 && close($0.ink.b, 0.5) && close($0.ink.a, 0.5)
            })
    }
    @Test func clippingPreservesOriginalGradientCoordinates() {
        let mesh = UILinearGradient.mesh(
            in: box, from: .init(0, 0.5), to: .init(1, 0.5),
            stops: [.init(0, red), .init(1, blue)], clip: Rect(60, 30, 50, 40))
        #expect(close(area(mesh), 2000))
        #expect(mesh.allSatisfy { Rect(60, 30, 50, 40).contains($0.position.x, $0.position.y) })
        #expect(
            mesh.filter { close($0.position.x, 60) }.allSatisfy {
                close($0.ink.r, 0.75) && close($0.ink.b, 0.25)
            })
    }
    @Test func stopExtensionsAndCssDescendingFixupRemainPiecewiseExact() {
        let mesh = UILinearGradient.mesh(
            in: box, from: .init(0, 0.5), to: .init(1, 0.5),
            stops: [.init(0.25, red), .init(0.75, blue)])
        #expect(close(area(mesh), 20000))
        #expect(mesh.filter { $0.position.x < 60 }.allSatisfy { $0.ink == red })
        #expect(mesh.filter { $0.position.x > 160 }.allSatisfy { $0.ink == blue })
        let reversed = UILinearGradient.mesh(
            in: box, from: .init(0, 0.5), to: .init(1, 0.5),
            stops: [.init(0.75, red), .init(0.25, blue)])
        #expect(reversed.filter { $0.position.x < 160 }.allSatisfy { $0.ink == red })
        #expect(reversed.filter { $0.position.x > 160 }.allSatisfy { $0.ink == blue })
    }
    @Test func invalidAndDegenerateInputsDoNotEmitNonfiniteVertices() {
        let stops: [UIGradientStop] = [.init(0, red), .init(1, blue)]
        #expect(
            UILinearGradient.mesh(
                in: Rect(0, 0, 0, 1), from: .init(0, 0), to: .init(1, 1), stops: stops
            ).isEmpty)
        #expect(
            UILinearGradient.mesh(in: box, from: .init(.nan, 0), to: .init(1, 1), stops: stops)
                .isEmpty)
        #expect(
            UILinearGradient.mesh(
                in: box, from: .init(0, 0), to: .init(1, 1), stops: [.init(.infinity, red)]
            ).isEmpty)
        #expect(
            UILinearGradient.mesh(
                in: box, from: .init(0, 0), to: .init(1, 1), stops: [.init(0, Ink(.nan, 0, 0))]
            ).isEmpty)
        let solid = UILinearGradient.mesh(
            in: box, from: .init(0.5, 0.5), to: .init(0.5, 0.5), stops: stops)
        #expect(
            solid.count == 6 && solid.allSatisfy { $0.ink == blue } && close(area(solid), 20000))
        let invalidAngle = UILinearGradient.endpoints(in: box, cssAngle: .nan)
        #expect(invalidAngle.0 == .init(0.5, 0.5) && invalidAngle.1 == .init(0.5, 0.5))
        let extreme = UILinearGradient.mesh(
            in: box, from: .init(0, 0.5), to: .init(1, 0.5),
            stops: [
                .init(-Double.greatestFiniteMagnitude, red),
                .init(Double.greatestFiniteMagnitude, blue),
            ])
        #expect(
            !extreme.isEmpty && extreme.allSatisfy { close($0.ink.r, 0.5) && close($0.ink.b, 0.5) })
    }
    @Test func gradientCommandsAndRolesRoundTripCodable() throws {
        let stops: [UIGradientStop] = [
            .init(location: 0, ink: .accent), .init(0.5, .success), .init(0.5, .danger),
        ]
        let command = DrawCommand.linearGradient(box, .init(0, 0.5), .init(1, 0.5), stops)
        let decoded = try JSONDecoder().decode(
            DrawCommand.self, from: JSONEncoder().encode(command))
        guard case .linearGradient(let rect, let from, let to, let values) = decoded else {
            Issue.record("Gradient command changed kind")
            return
        }
        #expect(rect == box && from == .init(0, 0.5) && to == .init(1, 0.5) && values == stops)
    }
    @Test func feedbackTransformsOnlyGradientRectAndScalesStopOpacity() {
        var source = DrawingList<ControlAction>(width: 200, height: 100),
            output = DrawingList<ControlAction>(width: 500, height: 500)
        source.commands = [
            .linearGradient(
                Rect(10, 20, 100, 50), .init(0.125, -0.25), .init(0.875, 1.25),
                [.init(0, .accent), .init(1, .success)])
        ]
        UIFeedbackDrawing.append(
            source, dx: 3, dy: 4, scale: 2, opacity: 0.25, clip: Rect(0, 0, 500, 500), into: &output
        )
        guard case .linearGradient(let rect, let from, let to, let stops) = output.commands[0]
        else {
            Issue.record("Gradient was dropped")
            return
        }
        #expect(
            rect == Rect(23, 44, 200, 100) && from == .init(0.125, -0.25)
                && to == .init(0.875, 1.25))
        #expect(
            stops.map(\.location) == [0, 1] && stops.allSatisfy { $0.ink.a == 0.25 }
                && stops[0].ink.role == .accent)
    }
}
