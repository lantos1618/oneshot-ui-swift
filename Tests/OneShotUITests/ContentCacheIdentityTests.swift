import Foundation
import Testing

@testable import OneShotUI

struct ContentCacheIdentityTests {
    private func canonical(_ commands: [DrawCommand]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(commands)
    }
    private func key(_ layer: UIDrawingLayer) throws -> UIDrawingLayer.CacheKey {
        let plan = try #require(layer.rasterPlan(scaleX: 2, scaleY: 2))
        return UIDrawingLayer.CacheKey(layer: layer, plan: plan, palette: [])
    }
    private func ghost(_ model: UIKanban) throws -> UIDrawingLayer {
        var drawing = DrawingList<ControlAction>(width: 1000, height: 1000)
        model.drawOverlays(id: "reused-board", viewport: Rect(0, 0, 1000, 1000), into: &drawing)
        return try #require(
            drawing.commands.compactMap {
                if case .layer(let layer) = $0 { return layer }
                return nil
            }.first)
    }
    private func dragging(_ title: String) throws -> UIKanban {
        var model = UIKanban(defaultValue: [.init(id: "a", title: "A", cards: [.init(id: "card", title: title)])])
        model.prepare(in: Rect(0, 0, 700, 700), viewport: Rect(0, 0, 1000, 1000), at: 0)
        let rect = try #require(model.layout?.columns.first?.cards.first?.rect)
        let x = rect.x + rect.width / 2
        let y = rect.y + rect.height / 2
        let down = model.pointerDown(.card("card"), x: x, y: y, at: 0)
        let moved = model.pointerMove(x: x + 10, y: y, at: 0.1)
        #expect(down && moved)
        return model
    }
    @Test func resetBoardWithDifferentCapturedPixelsCannotReuseOldGhostTexture() throws {
        let first = try dragging("Alpha")
        let second = try dragging("Bravo")
        let identical = try dragging("Alpha")
        let a = try ghost(first)
        let b = try ghost(second)
        let copy = try ghost(identical)
        #expect(a.id == b.id && a.width == b.width && a.height == b.height)
        #expect(first.dragPreview?.generation == 1 && second.dragPreview?.generation == 1)
        #expect(try canonical(a.commands) != canonical(b.commands))
        #expect(try key(a) != key(b))
        #expect(try key(a) == key(copy))
        #expect(first.columns.first?.cards.first?.title == "Alpha")
    }
    @Test func pointerAndLandingFramesKeepOneImmutableContentKey() throws {
        var model = try dragging("Alpha")
        let before = try #require(model.dragPreview)
        let first = try ghost(model)
        let moved = model.pointerMove(
            x: before.destinationRect.x + before.destinationRect.width / 2 + 30,
            y: before.destinationRect.y + before.destinationRect.height / 2 + 10, at: 0.2)
        let after = try #require(model.dragPreview)
        let second = try ghost(model)
        #expect(moved && before.destinationRect != after.destinationRect)
        #expect(before.generation == after.generation && before.contentRevision == after.contentRevision)
        #expect(try canonical(before.commands) == canonical(after.commands))
        #expect(try key(first) == key(second))
        model.pointerUp(at: 0.3)
        let landing = try ghost(model)
        model.advance(at: 0.35, visible: true)
        let landingLater = try ghost(model)
        #expect(landing.destination != landingLater.destination)
        #expect(try key(first) == key(landing) && key(landing) == key(landingLater))
    }
    @Test func anotherCaptureKeepsPublicCounterButRevisionsRemainSnapshotSpecific() throws {
        var model = try dragging("Alpha")
        let first = try #require(model.dragPreview)
        model.pointerUp(at: 0.2, cancelled: true)
        let rect = try #require(model.layout?.columns.first?.cards.first?.rect)
        let x = rect.x + rect.width / 2
        let y = rect.y + rect.height / 2
        let down = model.pointerDown(.card("card"), x: x, y: y, at: 1)
        let moved = model.pointerMove(x: x + 10, y: y, at: 1.1)
        let second = try #require(model.dragPreview)
        #expect(down && moved && first.generation == 1 && second.generation == 2)
        #expect(try canonical(first.commands) == canonical(second.commands))
        #expect(first.contentRevision != second.contentRevision)
    }
    private func root(name: String = "Alpha", role: String = "Lead", nested: Bool = false) -> UIOrgChart.Node {
        let leaf = UIOrgChart.Node("b", "Bea", role: "Designer")
        let a = UIOrgChart.Node("a", "Alex", role: "Engineer", children: nested ? [leaf] : [])
        return .init("root", name, role: role, children: nested ? [a] : [a, leaf])
    }
    private func chart(_ root: UIOrgChart.Node) -> UIOrgChart {
        var model = UIOrgChart(root: root)
        model.prepare(width: 900)
        model.advance(at: 0, visible: true, reducedMotion: true)
        return model
    }
    private func card(_ model: UIOrgChart, focused: String? = nil, hovered: String? = nil) throws -> UIDrawingLayer {
        var drawing = DrawingList<ControlAction>(width: 1000, height: 1000)
        model.draw(
            id: "reused-chart", in: Rect(0, 0, 900, model.contentSize.height), focused: focused, hovered: hovered,
            into: &drawing)
        return try #require(
            drawing.commands.compactMap {
                if case .layer(let layer) = $0, layer.id == "reused-chart.card.root" { return layer }
                return nil
            }.first)
    }
    @Test func coldChartsWithSameIDsAndMetricsIncludeNamesRolesAndTreeShapeInKeys() throws {
        let original = chart(root())
        let name = chart(root(name: "Bravo"))
        let role = chart(root(role: "Chief"))
        let tree = chart(root(nested: true))
        let copy = chart(root())
        let a = try card(original)
        let b = try card(name)
        let c = try card(role)
        let d = try card(tree)
        let same = try card(copy)
        #expect(
            original.metricRevision == name.metricRevision && original.metricRevision == role.metricRevision
                && original.metricRevision == tree.metricRevision)
        #expect(a.id == b.id && a.width == b.width && a.height == b.height)
        #expect(try canonical(a.commands) != canonical(b.commands))
        #expect(try canonical(a.commands) != canonical(c.commands))
        #expect(try canonical(a.commands) != canonical(d.commands))
        #expect(try key(a) != key(b) && key(a) != key(c) && key(a) != key(d))
        #expect(try key(a) == key(same))
    }
    @Test func orgMotionKeepsContentKeyWhileFocusAndReplacementInvalidateIt() throws {
        var model = chart(root())
        let first = try card(model)
        let focused = try card(model, focused: "reused-chart.node.root")
        model.advance(at: 1, visible: true, reducedMotion: true)
        let warm = try card(model)
        #expect(try key(first) == key(warm))
        #expect(try key(first) != key(focused))
        model.replaceRoot(root(name: "Bravo"), at: 2)
        model.prepare(width: 900)
        model.advance(at: 2, visible: true, reducedMotion: true)
        let replaced = try card(model)
        #expect(try canonical(first.commands) != canonical(replaced.commands))
        #expect(try key(first) != key(replaced))
    }
}
