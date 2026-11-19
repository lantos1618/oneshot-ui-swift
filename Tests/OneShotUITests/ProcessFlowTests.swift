import Testing
import OneShotUI

struct ProcessFlowTests {
    let rect = Rect(10, 20, 444, 242)
    @Test func stagesRunInOrderParallelTasksCompleteIndividuallyAndFlightsPrecedeNodes() {
        var flow = UIProcessFlow.example()
        let accepted = flow.run(at: 10)
        #expect(accepted)
        #expect(flow.status("source") == .running)
        flow.advance(at: 11.35)
        #expect(flow.status("source") == .done && flow.status("validate") == .waiting)
        #expect(flow.edgeProgress("check") != nil && flow.edgeProgress("inspect") != nil)
        flow.advance(at: 13.1)
        #expect(flow.status("validate") == .done && flow.status("review") == .running)
        #expect(flow.counts["validate"] == 127)
        flow.advance(at: 20)
        #expect(flow.completed && !flow.running)
        #expect(flow.status("review") == .warning && flow.status("publish") == .done)
        #expect(flow.counts["publish"] == 127 && flow.elapsed == flow.totalDuration)
    }
    @Test func resetCancelsFutureAdvancesWithoutResettingPositionsOrView() {
        var flow = UIProcessFlow.example()
        flow.prepare(in: rect)
        flow.select("source")
        flow.nudgeSelected(dx: 20, dy: 10)
        flow.pan(dx: 12, dy: 8)
        let position = flow.positions["source"], offset = flow.offset, started = flow.run(at: 0)
        #expect(started)
        flow.reset(at: 0.2)
        flow.advance(at: 100)
        #expect(
            !flow.running && !flow.completed && flow.counts.isEmpty
                && flow.status("source") == .waiting)
        #expect(
            flow.positions["source"] == position && flow.offset == offset
                && flow.selected == "source")
    }
    @Test func pointerZoomPreservesWorldAnchorAndDragUsesScale() throws {
        var flow = UIProcessFlow.example()
        flow.prepare(in: rect)
        let canvas = flow.canvasRect(in: rect),
            pointer = UIStatePoint(canvas.x + 100, canvas.y + 80),
            wx = (pointer.x - canvas.x - flow.offset.x) / flow.scale,
            wy = (pointer.y - canvas.y - flow.offset.y) / flow.scale
        flow.zoom(by: 1.6, at: pointer, in: rect)
        #expect(abs((pointer.x - canvas.x - flow.offset.x) / flow.scale - wx) < 0.000001)
        #expect(abs((pointer.y - canvas.y - flow.offset.y) / flow.scale - wy) < 0.000001)
        flow.fit(in: rect)
        let box = try #require(flow.screenBox("source", in: rect)),
            start = UIStatePoint(box.x + box.width / 2, box.y + box.height / 2),
            origin = try #require(flow.positions["source"]), scale = flow.scale,
            began = flow.beginDrag(at: start, in: rect)
        #expect(began && flow.selected == "source")
        flow.drag(to: UIStatePoint(start.x + 20, start.y + 10))
        flow.endDrag()
        #expect(abs((flow.positions["source"]?.x ?? 0) - origin.x - 20 / scale) < 0.000001)
        #expect(!flow.isDragging)
        flow.zoom(by: 1000, at: pointer, in: rect)
        #expect(flow.scale == 2)
        flow.zoom(by: 0.0001, at: pointer, in: rect)
        #expect(flow.scale == 0.2)
    }
    @Test func backgroundPanSelectionKeyboardAndResetRemainIndependent() {
        var flow = UIProcessFlow.example()
        flow.prepare(in: rect)
        let canvas = flow.canvasRect(in: rect), point = UIStatePoint(canvas.x + 2, canvas.y + 2),
            offset = flow.offset, began = flow.beginDrag(at: point, in: rect)
        #expect(began && flow.selected == nil)
        flow.drag(to: UIStatePoint(point.x + 31, point.y - 12))
        flow.endDrag()
        #expect(flow.offset == UIStatePoint(offset.x + 31, offset.y - 12))
        let first = flow.moveSelection(1)
        #expect(first == "source")
        let second = flow.moveSelection(1)
        #expect(second == "validate")
        let before = flow.positions["validate"], handled = flow.key(.right, in: rect, at: 0)
        #expect(handled)
        #expect(flow.positions["validate"]?.x == (before?.x ?? 0) + 12)
        #expect(
            flow.accessibilitySummary.contains("4 nodes")
                && flow.accessibilitySummary.contains("Validate"))
        #expect(flow.accessibilitySummary.contains("Selected Validate, waiting"))
    }
    @Test func reducedMotionSuppressesTokensAndDrawingStaysClipped() {
        var flow = UIProcessFlow.example()
        flow.prepare(in: rect)
        let began = flow.run(at: 0)
        #expect(began)
        flow.advance(at: 1.2, reducedMotion: true)
        #expect(flow.edgeProgress("check", reducedMotion: true) == nil)
        for width in [294.0, 444.0] {
            let bounds = Rect(10, 20, width, 242)
            flow.prepare(in: bounds)
            var list = DrawingList<ControlAction>(width: width + 20, height: 280)
            flow.draw(id: "flow", in: bounds, at: 1.2, reducedMotion: true, into: &list)
            #expect(list.hits.allSatisfy { bounds.contains($0.rect) })
            #expect(
                list.hits.contains {
                    $0.value == "flow.canvas"
                        && $0.accessibilityLabel?.contains("Process flow") == true
                })
            #expect(list.hits.filter { $0.value.contains(".node.") }.count == 4)
            #expect(
                list.hits.filter { $0.value.contains(".node.") }.allSatisfy {
                    $0.accessibilityHidden == true
                })
            #expect(
                list.hits.filter { !$0.value.contains(".node.") && $0.value != "flow.canvas" }
                    .allSatisfy { $0.rect.width >= 30 && $0.rect.height >= 30 })
            #expect(list.commands.count < 800)
        }
    }
    @Test func fitRecoversDistantDraggedNodesWithoutChangingManualZoomLimits() {
        var flow = UIProcessFlow.example()
        let bounds = Rect(0, 0, 294, 242)
        flow.prepare(in: bounds)
        flow.select("source")
        flow.nudgeSelected(dx: -2_000, dy: 700)
        flow.fit(in: bounds)
        let canvas = flow.canvasRect(in: bounds)
        #expect(flow.scale < 0.2)
        #expect(
            flow.nodes.allSatisfy { node in
                flow.screenBox(node.id, in: bounds).map { canvas.contains($0) } ?? false
            })
        flow.zoom(
            by: 1, at: UIStatePoint(canvas.x + canvas.width / 2, canvas.y + canvas.height / 2),
            in: bounds)
        #expect(flow.scale == 0.2)
    }
    @Test func malformedGraphsAndNonMonotonicTimeAreRejected() {
        #expect(throws: UIProcessFlowError.self) {
            try UIProcessFlow(nodes: [], edges: [], steps: [])
        }
        let node = UIProcessFlow.Node("a", "A", box: Rect(0, 0, 100, 60))
        #expect(throws: UIProcessFlowError.self) {
            try UIProcessFlow(
                nodes: [node], edges: [.init("e", from: "a", to: "missing")], steps: [])
        }
        #expect(throws: UIProcessFlowError.self) {
            try UIProcessFlow(
                nodes: [node], edges: [], steps: [.init("Bad", tasks: [.init("a", duration: .nan)])]
            )
        }
        var flow = UIProcessFlow.example()
        let began = flow.run(at: 1)
        #expect(began)
        flow.advance(at: 1.5)
        let elapsed = flow.elapsed
        flow.advance(at: 1.2)
        #expect(flow.elapsed == elapsed)
        let again = flow.run(at: 2)
        #expect(!again)
    }
}
