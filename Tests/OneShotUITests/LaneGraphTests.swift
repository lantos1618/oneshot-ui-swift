import Foundation
import Testing
import OneShotUI

struct LaneGraphTests {
    typealias Node = UILaneItem<Int>
    func node(_ id: String, _ parents: [String] = [], time: Double? = nil, group: String? = nil)
        -> Node
    { .init(id, parents: parents, time: time, group: group, content: 0) }
    @Test func childrenPrecedeParentsEvenWhenDatesDisagreeAndFirstDuplicateWins() {
        let layout = UILaneLayout([
            node("root", time: 900), node("child", ["root"], time: 1),
            node("child", ["absent"], time: 999), node("other", time: 800),
        ])
        #expect(layout.rows.map(\.node.id) == ["other", "child", "root"])
        #expect(layout.rows[1].parents == [2] && layout.rows[2].children == [1])
    }
    @Test func selfAndDuplicateKnownLinksDropButUnknownStubsRemain() {
        let layout = UILaneLayout(
            [node("c", ["c", "p", "p", "missing", "missing"]), node("p")],
            options: .init(order: .input))
        #expect(layout.rows[0].parents == [1, -1, -1])
        #expect(layout.rows[0].edges.filter { $0.kind == .missing }.count == 2)
        #expect(layout.rows[1].children == [0])
    }
    @Test func inputUpPreservesAuthoredRunOrderAndFlipsTheEdgeHalves() {
        let nodes = [
            node("plan"), node("a", ["plan"]), node("b", ["plan"]), node("join", ["a", "b"]),
        ]
        let layout = UILaneLayout(nodes, options: .init(order: .input, direction: .up))
        #expect(layout.rows.map(\.node.id) == nodes.map(\.id))
        #expect(layout.rows[3].parents == [1, 2] && layout.rows[0].children == [1, 2])
        #expect(layout.rows[3].edges.contains { $0.half == .top && $0.parent == 1 })
    }
    @Test func pinnedFirstParentChainKeepsReservedLaneThroughFanIn() {
        let nodes = [
            node("merge", ["main", "side"]), node("side", ["base"], group: "feature"),
            node("main", ["base"], group: "main"), node("base"),
        ]
        let layout = UILaneLayout(nodes, options: .init(order: .input, pin: ["main"]))
        #expect(layout.rows[layout.rowOf("main")].lane == 0)
        #expect(layout.rows[layout.rowOf("base")].lane == 0)
        #expect(layout.laneCount >= 2)
    }
    @Test func cyclesTerminateWithBackLinksAsMissingStubsAndAncestryIsBounded() {
        let layout = UILaneLayout(
            [node("a", ["b"]), node("b", ["a"])], options: .init(order: .input))
        #expect(layout.rows.count == 2)
        #expect(layout.rows.flatMap(\.edges).contains { $0.kind == .missing })
        #expect(layout.ancestry(of: 0) == Set([0, 1]))
    }
    @Test func colorHashUsesSourceUTF16AndAllPaletteIndicesRemainValid() {
        #expect(UILanes.hash("") == 0x811c9dc5)
        #expect(UILanes.hash("a") == 0xe40c292c)
        let custom: [Ink] = [.success, .danger]
        let layout = UILaneLayout(
            [node("a", ["p"], group: "🌲"), node("p")],
            options: .init(pin: ["one", "two", "three"], palette: custom))
        #expect(layout.rows.allSatisfy { (0..<custom.count).contains($0.color) })
        #expect(UILanes.gutterWidth(laneCount: 10, laneWidth: 14, cap: 2) == 50)
    }
    @Test func parentAndChildKeysUseFirstParentLaneWithShiftAlternative() {
        let layout = UILaneLayout(
            [node("m", ["a", "b"]), node("a", ["r"]), node("b", ["r"]), node("r")],
            options: .init(order: .input))
        var graph = UILaneGraph(layout: layout)
        graph.prepare(width: 300, height: 96)
        #expect(graph.target(.left) == 1 && graph.target(.left, shift: true) == 2)
        graph.synchronizeActive(3)
        #expect(graph.target(.right) == 1 && graph.target(.right, shift: true) == 1)
        let ignored = graph.key(.up, modifiers: .command), tab = graph.key(.tab),
            ime = graph.key(.down, isComposing: true)
        #expect(!ignored && !tab && !ime && graph.active == 3)
        let home = graph.key(.home)
        #expect(home && graph.active == 0)
    }
    @Test func controlledActivityAndSelectionEmitWithoutMutatingProps() {
        var graph = UILaneGraph(
            layout: UILaneLayout([node("a"), node("b")]), selected: ["a"],
            controlledSelection: true, controlledActive: true)
        graph.prepare(width: 200, height: 64)
        graph.activate(1)
        #expect(graph.active == 0 && graph.selected == ["a"])
        let effects = graph.takeEffects()
        #expect(effects.contains { if case .selected("b") = $0 { true } else { false } })
        #expect(effects.contains { if case .active(1) = $0 { true } else { false } })
    }
    @Test func fiftyThousandRowsLayoutAndDrawingStayViewportBounded() {
        let nodes = (0..<50000).map { node("n\($0)", $0 < 49999 ? ["n\($0+1)"] : []) }
        var graph = UILaneGraph(layout: UILaneLayout(nodes, options: .init(order: .input)))
        graph.prepare(width: 400, height: 320)
        _ = graph.scroll(by: 600000)
        #expect(graph.layout.rows.count == 50000 && graph.renderedIndices().count <= 30)
        var list = DrawingList<ControlAction>(width: 400, height: 320), drawn: [Int] = []
        graph.draw(
            in: Rect(0, 0, 400, 320),
            renderRow: { row, _, r, out in
                drawn.append(row.index)
                out.text(row.node.id, r.x, r.y, r.width, size: 12)
            }, into: &list)
        #expect(drawn.count <= 11 && list.commands.count < 500 && list.hits.count <= 32)
        #expect(list.hits.contains { $0.value == "lanes.row.n0" && $0.accessibilityOnly == true })
        #expect(
            list.hits.allSatisfy { $0.accessibilityRole == .row || $0.accessibilityRole == .group })
    }
    @Test func automaticHeightChangesKeepReaderRowAndEndAnchorFollowsOnlyWhenPinned() throws {
        let nodes = (0..<50).map { node("n\($0)") }
        var graph = UILaneGraph(layout: UILaneLayout(nodes, options: .init(order: .input)))
        graph.prepare(width: 300, height: 100, rowHeight: nil, estimateRowHeight: 40)
        _ = graph.scroll(by: 400)
        let before = try #require(graph.rowRect(10, in: Rect(0, 0, 300, 100)))
        graph.measureRows(["n0": 140])
        let after = try #require(graph.rowRect(10, in: Rect(0, 0, 300, 100)))
        #expect(after.y == before.y && graph.scrollOffset == 500)
        let revision = graph.metricRevision
        graph.prepare(width: 300, height: 100, rowHeight: nil, estimateRowHeight: 40)
        let stabilized = graph.metricRevision
        graph.prepare(width: 300, height: 100, rowHeight: nil, estimateRowHeight: 40)
        #expect(stabilized >= revision && graph.metricRevision == stabilized)
        var bottom = UILaneGraph(
            layout: UILaneLayout(nodes, options: .init(order: .input)), anchor: .end)
        bottom.prepare(width: 300, height: 100, rowHeight: nil, estimateRowHeight: 40)
        bottom.measureRows(["n0": 200])
        #expect(bottom.scrollOffset == bottom.maximumScroll)
        _ = bottom.scroll(by: -200)
        let old = bottom.scrollOffset
        bottom.replace(
            layout: UILaneLayout(nodes + [node("new")], options: .init(order: .input)), at: 0)
        #expect(bottom.scrollOffset == old && bottom.scrollOffset < bottom.maximumScroll)
    }
    @Test func insertionPreservesScrolledIdentityAndFreshClockSettlesHiddenReducedOrExpired() {
        let old = (0..<30).map { node("n\($0)") }
        var graph = UILaneGraph(layout: UILaneLayout(old, options: .init(order: .input)))
        graph.prepare(width: 300, height: 96)
        graph.advance(at: 1, visible: true, reducedMotion: false)
        _ = graph.scroll(by: 320)
        graph.replace(
            layout: UILaneLayout([node("new")] + old, options: .init(order: .input)), at: 2)
        #expect(graph.scrollOffset == 352 && graph.rowRect(11, in: Rect(0, 0, 300, 96))?.y == 0)
        #expect(graph.isAnimating && graph.rowState(0).opacity == 0)
        graph.advance(at: 2.2, visible: true, reducedMotion: false)
        #expect(graph.rowState(0).opacity == 1)
        graph.advance(at: 3.3, visible: true, reducedMotion: false)
        #expect(!graph.isAnimating && graph.nextDeadline == nil)
        graph.replace(
            layout: UILaneLayout([node("next"), node("new")] + old, options: .init(order: .input)),
            at: 4)
        graph.advance(at: 4, visible: false, reducedMotion: false)
        #expect(!graph.isAnimating)
        let offset = graph.scrollOffset
        graph.replace(layout: UILaneLayout(old), at: .nan)
        graph.advance(at: 2, visible: true, reducedMotion: false)
        #expect(graph.scrollOffset == offset && graph.lastTime == 4)
    }
    @Test func keyboardCopyKeepsOffscreenActiveRawRowMetadataUnchanged() throws {
        var graph = UILaneGraph(
            layout: UILaneLayout((0..<50).map { node("n\($0)") }, options: .init(order: .input)))
        graph.prepare(width: 300, height: 96)
        _ = graph.scroll(by: 900)
        var list = DrawingList<ControlAction>(width: 300, height: 96)
        graph.draw(id: "g", in: Rect(0, 0, 300, 96), renderRow: { _, _, _, _ in }, into: &list)
        let original = try #require(list.hits.first { $0.value == "g.row.n0" }),
            copy = try #require(
                graph.navigationCandidates(list.hits, id: "g").first { $0.value == original.value })
        #expect(original.accessibilityRole == .row && original.accessibilityOnly == true)
        #expect(
            copy.accessibilityRole == .button && copy.accessibilityOnly == false
                && copy.keyboardID == original.keyboardID)
        graph.revealRow(graph.active)
        #expect(graph.scrollOffset == 0)
    }
    @Test func foldedCrossingsAndMissingStubsUseFiniteDashedSourceGutterGeometry() {
        let parents = (0..<12).map { "p\($0)" }
        let layout = UILaneLayout([node("merge", parents)] + parents.map { node($0) })
        let row = layout.rows[layout.rowOf("merge")],
            crossings = UILaneDrawing.strokes(row, height: 32, cap: 2)
        // Source lanes.tsx462/470: a line is folded only when BOTH ends are
        // beyond cap. Merge edges starting in lane0 retain their solid color.
        #expect(layout.laneCount >= 10 && !crossings.contains(where: \.dashed))
        let through = UILaneDrawing.strokes(layout.rows[layout.rowOf("p0")], height: 32, cap: 2)
        #expect(through.contains { $0.dashed && $0.ink.role == .muted })
        let shallow = UILaneLayout([node("shallow", ["not-loaded"])])
        let missing = UILaneDrawing.strokes(shallow.rows[0], height: 32, cap: 2)
        #expect(missing.contains { $0.dashed && $0.ink.role != .muted })
        let strokes = crossings + through + missing
        #expect(
            strokes.flatMap(\.points).allSatisfy {
                $0.x.isFinite && $0.y.isFinite && $0.y >= 0 && $0.y <= 32
            })
    }
}
