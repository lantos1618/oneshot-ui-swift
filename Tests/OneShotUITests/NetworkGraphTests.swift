import Foundation
import Testing

@testable import OneShotUI

struct NetworkGraphTests {
    @Test func seededSimulationIsDeterministicAcrossFrameRatesAndCools() {
        var a = UINetworkGraph.example()
        var b = a
        let before = a.positions
        for _ in 0..<60 { a.advance(delta: 1.0 / 60) }
        for _ in 0..<30 { b.advance(delta: 1.0 / 30) }
        #expect(a.positions == b.positions)
        #expect(a.positions != before)
        for _ in 0..<400 { a.advance(delta: 1.0 / 60) }
        #expect(!a.isAnimating)
        let stopped = a.positions
        let changed = a.advance(delta: 1)
        #expect(!changed && a.positions == stopped)
        a.reheat()
        #expect(a.isAnimating)
    }
    @Test func nodeAndEdgeIDsAreStableAndInvalidTopologyIsFiltered() {
        let nodes: [UINetworkGraph.Node] = [
            .init("a", "A", group: "One"), .init("a", "Duplicate", group: "Other"), .init("b", "B", group: "Two"),
            .init("", "Invalid", group: "Other"),
        ]
        let edges: [UINetworkGraph.Edge] = [
            .init("ab", from: "a", to: "b"), .init("reverse", from: "b", to: "a"), .init("self", from: "a", to: "a"),
            .init("missing", from: "a", to: "c"),
        ]
        let graph = UINetworkGraph(nodes: nodes, edges: edges)
        #expect(graph.nodes.map(\.id) == ["a", "b"])
        #expect(graph.edges.map(\.id) == ["ab"])
        #expect(graph.neighbours(of: "a") == ["b"])
        #expect(graph.neighbours(of: "b") == ["a"])
        #expect(graph.summary(of: "a") == "A, One, 1 connection. Connected to B")
    }
    @Test func dragUsesViewCoordinatesPinsWhileAdvancingAndReheatsOnRelease() throws {
        var graph = UINetworkGraph.example()
        let rect = Rect(20, 50, 294, 242)
        graph.resize(width: 294, height: 214)
        graph.advance(delta: 0, reducedMotion: true)
        let start = try #require(graph.point(for: "app", in: rect))
        #expect(graph.hit(x: start.x, y: start.y, in: rect) == "app")
        let accepted = graph.beginDrag("app", x: start.x, y: start.y, in: rect)
        #expect(accepted)
        let moved = graph.drag(x: 120, y: 120, in: rect)
        #expect(moved)
        let pinned = try #require(graph.positions["app"])
        graph.advance(delta: 0.1)
        #expect(graph.positions["app"] == pinned)
        #expect(graph.selectedID == "app" && graph.draggingID == "app")
        let movedToEdge = graph.drag(x: 100_000, y: -100_000, in: rect)
        #expect(movedToEdge)
        let edge = try #require(graph.point(for: "app", in: rect))
        #expect(rect.contains(edge.x, edge.y))
        graph.endDrag()
        #expect(graph.draggingID == nil && graph.isAnimating)
        let invalid = graph.beginDrag("missing", x: 100, y: 100, in: rect)
        #expect(!invalid)
    }
    @Test func reducedMotionSettlesImmediatelyAndResizingPreservesFiniteBoundedNodes() {
        var graph = UINetworkGraph.example()
        for width in [294.0, 444.0] {
            graph.resize(width: width, height: 214)
            let changed = graph.advance(delta: 0, reducedMotion: true)
            #expect(changed)
            #expect(!graph.isAnimating)
            let rect = Rect(10, 20, width, 242)
            let canvas = UINetworkGraph.canvas(in: rect)
            for node in graph.nodes {
                let point = graph.point(for: node.id, in: rect)!
                #expect(point.x.isFinite && point.y.isFinite && canvas.contains(point.x, point.y))
            }
            #expect(graph.hit(x: -100, y: -100, in: rect) == nil)
        }
    }
    @Test func selectionHoverAndDrawingExposeNeighboursAndNativeSemantics() {
        var graph = UINetworkGraph.example()
        graph.advance(delta: 0, reducedMotion: true)
        graph.select("api")
        #expect(graph.activeID == "api")
        graph.hover("data")
        #expect(graph.activeID == "data")
        graph.hover(nil)
        #expect(graph.activeID == "api")
        var list = DrawingList<ControlAction>(width: 444, height: 242)
        graph.draw(id: "network", in: Rect(0, 0, 444, 242), focused: true, into: &list)
        #expect(list.hits.filter { $0.accessibility.role == .group }.count == 1)
        #expect(list.hits.filter { $0.accessibility.role == .button }.count == graph.nodes.count)
        #expect(list.hits.filter { $0.accessibility.hidden != true }.count == 1)
        #expect(list.hits.first?.accessibility.label?.contains("API, Services") == true)
        #expect(list.hits.contains { $0.value == "network.node.api" && $0.accessibility.checked == true })
        let edges = list.commands.compactMap { command -> (Double, Double)? in
            if case .line(_, _, _, _, let width, let ink) = command { return (width, ink.a) }
            return nil
        }
        #expect(edges.contains { $0.0 == 1.8 } && edges.contains { $0.1 < 0.5 })
        #expect(
            list.commands.filter {
                if case .clip = $0 { return true }
                return false
            }.count
                == list.commands.filter {
                    if case .unclip = $0 { return true }
                    return false
                }.count)
        graph.select("api", toggle: true)
        #expect(graph.selectedID == nil)
        graph.hover("missing")
        #expect(graph.activeID == nil)
    }
    @Test func seedChangesShuffleAndEmptyOrInvalidInputsStaySafe() {
        var graph = UINetworkGraph.example()
        var same = graph
        graph.shuffle(seed: 42)
        same.shuffle(seed: 42)
        #expect(graph.positions == same.positions)
        let initial = graph.positions
        graph.shuffle()
        same.shuffle()
        #expect(graph.positions == same.positions && graph.positions != initial)
        same.shuffle(seed: 43)
        #expect(graph.positions != same.positions)
        let unchanged = graph.positions
        let nan = graph.advance(delta: .nan)
        #expect(!nan && graph.positions == unchanged)
        var empty = UINetworkGraph(nodes: [], edges: [], width: .nan, height: .infinity)
        let advanced = empty.advance(delta: 1)
        #expect(!advanced && !empty.isAnimating && empty.positions.isEmpty)
        let drag = empty.beginDrag("none", x: 0, y: 0, in: Rect(0, 0, 0, 0))
        #expect(!drag)
    }
}
