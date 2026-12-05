import Foundation
import Testing

@testable import OneShotUI

struct MapBorderBatchTests {
    private func twiceArea(_ a: UIChartVertex, _ b: UIChartVertex, _ c: UIChartVertex) -> Double {
        (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
    }
    private func triangles(_ strip: [UIChartVertex]) -> [[UIChartVertex]] {
        guard strip.count >= 3 else { return [] }
        return (2..<strip.count).compactMap { i in
            let a = strip[i - 2]
            let b = strip[i - 1]
            let c = strip[i]
            return abs(twiceArea(a, b, c)) > 1e-10 ? [a, b, c] : nil
        }
    }
    private func area(_ strip: [UIChartVertex]) -> Double {
        triangles(strip).reduce(0) { $0 + abs(twiceArea($1[0], $1[1], $1[2])) / 2 }
    }
    /// Direct reference to the existing renderer's per-line vertex geometry.
    private func reference(_ path: UIGeographyPath, width: Double) -> [[UIChartVertex]] {
        var result: [[UIChartVertex]] = []
        for ring in path.contours {
            for i in ring.indices {
                let a = ring[i]
                let b = ring[(i + 1) % ring.count]
                let length = hypot(b.x - a.x, b.y - a.y)
                guard length.isFinite, length > 0 else { continue }
                let dx = -(b.y - a.y) / length * width / 2
                let dy = (b.x - a.x) / length * width / 2
                let p = UIChartVertex(a.x + dx, a.y + dy)
                let q = UIChartVertex(b.x + dx, b.y + dy)
                let r = UIChartVertex(a.x - dx, a.y - dy)
                let s = UIChartVertex(b.x - dx, b.y - dy)
                result.append([p, q, r])
                result.append([q, s, r])
            }
        }
        return result
    }
    private func sameVertices(_ a: [UIChartVertex], _ b: [UIChartVertex]) -> Bool {
        a.count == b.count && a.allSatisfy { b.contains($0) }
    }

    @Test func normalAndHighlightStripsMatchExistingButtQuadsWithoutBridgeTriangles() {
        let path = UIGeographyPath(svg: "M0,0L10,0L10,10L0,10ZM30,0L36,0L33,4Z")
        for (strip, width) in [(path.borderStrip, 0.5), (path.highlightBorderStrip, 0.9)] {
            let actual = triangles(strip)
            let expected = reference(path, width: width)
            #expect(actual.count == 14 && actual.count == expected.count && strip.count == 6 * 7 - 2)
            for (a, b) in zip(actual, expected) { #expect(sameVertices(a, b)) }
            // Connector triangles have exactly zero area even between islands.
            let degenerate = (2..<strip.count).filter {
                abs(twiceArea(strip[$0 - 2], strip[$0 - 1], strip[$0])) <= 1e-10
            }
            #expect(degenerate.count == 4 * 6)
            #expect(actual.allSatisfy { t in t.allSatisfy { $0.x < 11 } || t.allSatisfy { $0.x > 29 } })
        }
        let square = UIGeographyPath(svg: "M0,0L10,0L10,10L0,10Z")
        #expect(abs(area(square.borderStrip) - 20) < 1e-9)
        #expect(abs(area(square.highlightBorderStrip) - 36) < 1e-9)
    }

    @Test func holesConcavityAndDisjointIslandFillsRemainUnchangedAndEachContourGetsAClosedStroke() {
        let path = UIGeographyPath(svg: "M0,0L10,0L10,10L0,10ZM2,2L2,8L8,8L8,2ZM20,0L22,0L22,2L20,2Z")
        #expect(path.contours.count == 3 && triangles(path.borderStrip).count == 24)
        #expect(abs(area(path.strip) - 68) < 1e-9 && abs(area(path.borderStrip) - 36) < 1e-9)
        #expect(abs(area(path.highlightBorderStrip) - 64.8) < 1e-9)
        #expect(path.contains(.init(1, 5)) && !path.contains(.init(5, 5)) && path.contains(.init(21, 1)))
        let concave = UIGeographyPath(svg: "M0,0L10,0L10,10L6,10L6,4L4,4L4,10L0,10Z")
        #expect(abs(area(concave.strip) - 88) < 1e-9)
        #expect(concave.contains(.init(2, 8)) && !concave.contains(.init(5, 8)))
        #expect(triangles(concave.borderStrip).count == 16)
    }

    @Test func invalidAndRepeatedPointPathsHaveFiniteBoundedCaches() {
        let repeated = UIGeographyPath(svg: "M0,0L0,0L10,0L10,10L0,10Z")
        #expect(repeated.borderStrip.count == 22 && triangles(repeated.borderStrip).count == 8)
        #expect(abs(area(repeated.borderStrip) - 20) < 1e-9)
        for svg in [
            "", "M0,0Q5,8 10,0Z", "M0,0LNaN,2L3,4Z", "M0,0L0,0L0,0Z",
            "M0,0L1,0L" + String(repeating: "9", count: 400) + ",1Z",
        ] {
            let path = UIGeographyPath(svg: svg)
            #expect(path.borderStrip.isEmpty && path.highlightBorderStrip.isEmpty)
            #expect(path.borderStrip.allSatisfy { $0.x.isFinite && $0.y.isFinite })
        }
    }

    @Test func mapBorderRoleAlphaWidthsAndSelectedOverlayMatchPreviousLineCommands() throws {
        let world = UIWorldMap.WorldData(
            width: 20, height: 10,
            countries: [
                .init(id: "a", name: "Alpha", path: "M0,0L10,0L10,10L0,10Z"),
                .init(id: "b", name: "Beta", path: "M10,0L20,0L20,10L10,10Z"),
            ])
        var map = UIWorldMap(data: ["Alpha": ["v": 10], "Beta": ["v": 2]], metrics: [.init("v", "Value")], map: world)
        map.prepare(width: 900)
        map.advance(at: 1, visible: true, reducedMotion: true)
        map.hover(.country("a"), at: 1)
        let bounds = Rect(20, 30, 900, map.contentSize.height)
        let layout = try #require(map.layout(in: bounds))
        var list = DrawingList<ControlAction>(width: 1000, height: 1000)
        map.draw(in: bounds, into: &list)
        let borders = list.commands.compactMap { command -> ([UIChartVertex], Ink)? in
            guard case .triangleStrip(let points, let ink) = command, ink.role == .panel || ink.role == .text else {
                return nil
            }
            return (points, ink)
        }
        #expect(borders.count == 3 && borders.map { $0.1.role } == [.panel, .panel, .text])
        #expect(borders[0].1 == Ink.panel.opacity(map.opacity(country: 0)))
        #expect(borders[1].1 == Ink.panel.opacity(map.opacity(country: 1)) && borders[2].1 == Ink.text)
        let transform: (UIChartVertex) -> UIChartVertex = {
            .init(layout.map.x + $0.x * layout.scale, layout.map.y + $0.y * layout.scale)
        }
        #expect(borders[0].0 == world.countries[0].geometry.borderStrip.map(transform))
        #expect(borders[2].0 == world.countries[0].geometry.highlightBorderStrip.map(transform))
        #expect(abs(area(borders[0].0) - 20 * layout.scale * layout.scale) < 1e-6)
        #expect(abs(area(borders[2].0) - 36 * layout.scale * layout.scale) < 1e-6)
        #expect(
            !list.commands.contains {
                if case .line = $0 { return true }
                return false
            })
    }

    @Test func completeWorldDrawBudgetAndPreparedMetricCachesRemainStable() throws {
        let world = UIGeographyData.world
        var values: [String: [String: Double]] = [:]
        for (i, country) in world.countries.enumerated() { values[country.name] = ["v": Double(i + 1)] }
        var map = UIWorldMap(data: values, metrics: [.init("v", "Value")], hubs: [.init("Hub", 100, 100)])
        map.prepare(width: 900)
        map.advance(at: 0, visible: true)
        map.advance(at: 2, visible: true)
        let bounds = Rect(0, 0, 900, map.contentSize.height)
        let revision = map.geometryRevision
        let metrics = map.metricRevision
        let time = map.lastTime
        let normalCaches = world.countries.map { $0.geometry.borderStrip }
        let highlightCaches = world.countries.map { $0.geometry.highlightBorderStrip }
        var first = DrawingList<ControlAction>(width: 1000, height: 1000)
        var second = first
        map.draw(in: bounds, into: &first)
        map.draw(in: bounds, into: &second)
        #expect(world.countries.count == 175 && first.commands.count <= 1500)
        let borderCount = first.commands.filter {
            if case .triangleStrip(_, let ink) = $0 { return ink.role == .panel }
            return false
        }.count
        #expect(borderCount == world.countries.filter { !$0.geometry.borderStrip.isEmpty }.count)
        #expect(
            first.commands.filter {
                if case .line = $0 { return true }
                return false
            }.isEmpty)
        #expect(map.geometryRevision == revision && map.metricRevision == metrics && map.lastTime == time)
        #expect(
            world.countries.map { $0.geometry.borderStrip } == normalCaches
                && world.countries.map { $0.geometry.highlightBorderStrip } == highlightCaches)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(try encoder.encode(first) == encoder.encode(second))
    }
}
