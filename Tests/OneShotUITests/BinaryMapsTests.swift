import Foundation
import Testing
import OneShotUI

struct BinaryMapsTests {
    private let bounds = Rect(0, 0, 300, 700), viewport = Rect(0, 0, 1200, 1200)
    @Test func mapCachesOriginalMetricsAcrossCursorPaletteAndGeometryChanges() throws {
        let source = UIBinaryBuffer((0..<45056).map { UInt8(truncatingIfNeeded: $0) })
        var map = UIByteMap(buffer: source)
        map.prepare(id: "m", in: bounds, viewport: viewport, at: 0)
        let revision = map.metricRevision, geometry = map.geometryRevision
        map.synchronize(cursor: 1000, selection: .init(1000, 1500), at: 1)
        map.prepare(id: "m", in: bounds, viewport: viewport, at: 1)
        #expect(
            map.metricRevision == revision && map.geometryRevision == geometry
                && map.bytesPerCell == 3 && map.used == 15019)
        map.setPalette(.init(resolveInk: { $0.role == .muted ? Ink(0, 0, 0) : $0 }), at: 2)
        map.prepare(id: "m", in: bounds, viewport: viewport, at: 2)
        #expect(map.metricRevision == revision && map.geometryRevision == geometry + 1)
        var list = DrawingList<ControlAction>(width: 1200, height: 1200)
        map.draw(id: "m", into: &list)
        let surface = try #require(list.hits.first { $0.value == "m.surface" })
        #expect(surface.accessibilityRole == .group && surface.rect.width > 0)
        let layers = list.commands.compactMap { command -> UIDrawingLayer? in
            if case .layer(let layer) = command { return layer }
            return nil
        }
        let layer = try #require(layers.first)
        let cells = layer.commands.flatMap { command -> [UIBatchMark] in
            if case .marks(let marks, .square, _) = command { return marks }
            return []
        }
        // Order seven covers 128 × 128 Hilbert cells, including trailing empty cells.
        #expect(cells.count == 16_384 && layer.width > 0 && layer.height > 0)
        #expect(list.commands.count < 100 && UIDrawingLayer.inspect(list.commands) != nil)
    }
    @Test func zoomKeepsSourceClampsAndZeroNonfiniteOrStaleWheelDoesNothing() {
        var map = UIByteMap(buffer: UIBinaryBuffer(Data(repeating: 0, count: 100000)))
        map.prepare(id: "m", in: bounds, viewport: viewport, at: 10)
        let zero = map.wheelZoom(deltaY: 0, x: 150, y: 150, at: 11),
            nan = map.wheelZoom(deltaY: .nan, x: 150, y: 150, at: 11),
            stale = map.wheelZoom(deltaY: -100, x: 150, y: 150, at: 9)
        #expect(!zero && !nan && !stale && map.lastTime == 10 && map.zoom == nil)
        map.zoom(around: 99999, factor: 4, at: 11)
        #expect(map.zoom == UIByteRange(75000, 100000))
        map.prepare(id: "m", in: bounds, viewport: viewport, at: 11)
        map.zoom(around: 99999, factor: 4, at: 11)
        #expect(map.viewRange.count == 16384)
        map.resetZoom(at: 11)
        #expect(map.zoom == nil)
    }
    @Test func HilbertKeyboardUsesPhysicalRowsAndCellEnterIsActualSelection() throws {
        var map = UIByteMap(buffer: UIBinaryBuffer((0..<16).map { UInt8($0) }), order: 2, size: 128)
        map.prepare(id: "m", in: bounds, viewport: viewport, at: 0)
        // Pinned order2 starts (0,0),(1,0),(1,1),(0,1): unlike
        // order1, physical Down is distance3, whereas curve Right is1.
        let one = UIBinaryAlgorithms.hilbertXY(order: 2, distance: 1),
            three = UIBinaryAlgorithms.hilbertXY(order: 2, distance: 3)
        #expect(one.x == 1 && one.y == 0 && three.x == 0 && three.y == 1)
        let home = map.key("Home", at: 0), down = map.key("ArrowDown", at: 0)
        #expect(home && down && map.activeOffset == 3)
        let enter = map.key("Enter", at: 0), effects = map.takeEffects()
        #expect(enter && effects.contains(.select(3)))
        let reset = map.key("Home", at: 0), right = map.key("ArrowRight", at: 0)
        #expect(reset && right && map.activeOffset == 1)
        let moved = map.key("End", at: 0)
        #expect(moved && map.activeOffset == 15)
        let g = try #require(map.layout), xy = UIBinaryAlgorithms.hilbertXY(order: 2, distance: 3),
            selected = map.selectCell(
                x: g.canvas.x + g.pad + (Double(xy.x) + 0.5) * g.cell,
                y: g.canvas.y + g.pad + (Double(xy.y) + 0.5) * g.cell, at: 0)
        let selectedEffects = map.takeEffects()
        #expect(selected && selectedEffects.contains(.select(3)))
    }
    @Test func mapModesPreserveClassFractionsStringsAndSmallestSection() {
        let buffer = UIBinaryBuffer([0, 65, 1, 255, 65, 66, 67, 68]),
            sections = [
                UIBinarySection("outer", offset: 0, size: 8),
                UIBinarySection("inner", offset: 4, size: 2),
            ]
        var map = UIByteMap(
            buffer: buffer, sections: sections, order: 1, bytesPerCell: 4, defaultMode: .class)
        map.prepare(id: "m", in: bounds, viewport: viewport, at: 0)
        #expect(Array(map.metrics.prefix(4)) == [0.25, 0.25, 0.25, 0.25])
        map.setMode(.strings, at: 0)
        map.prepare(id: "m", in: bounds, viewport: viewport, at: 0)
        #expect(map.metrics == [0, 1])
        map.setMode(.sections, at: 0)
        map.prepare(id: "m", in: bounds, viewport: viewport, at: 0)
        #expect(map.metrics == [0, 1])
    }
    @Test func stripFoldsMeanAndMaximumThenMouseDragSelectsWindowAlignedRange() throws {
        var map = UIEntropyMap(entropy: [0, 8, 4, 8], length: 2048, size: 2)
        map.prepare(id: "e", in: Rect(0, 0, 300, 500), viewport: viewport, at: 0)
        #expect(map.buckets.count == 2 && map.buckets[0].mean == 4 && map.buckets[0].maximum == 8)
        // A second geometry large enough to express a deliberate mouse drag.
        map.setSize(200, at: 0)
        map.prepare(id: "e", in: Rect(0, 0, 300, 500), viewport: viewport, at: 0)
        let g = try #require(map.layout)
        let down = map.pointerDown(x: g.plot.x + 10, y: g.plot.y + 5, at: 0),
            move = map.pointerMove(x: g.plot.x + 10, y: g.plot.y + g.plot.height - 5, at: 0)
        map.pointerUp(x: g.plot.x + 10, y: g.plot.y + g.plot.height - 5, at: 0)
        let effects = map.takeEffects()
        #expect(
            down && move && effects.contains(.capturePointer(true))
                && effects.contains(.capturePointer(false))
                && effects.contains(.select(.init(0, 2048))))
    }
    @Test func stripTouchPicksRegionWithoutMouseCaptureAndShiftKeysPreviewUntilEnter() throws {
        var map = UIEntropyMap(entropy: [0, 7.5, 7.5, 0], length: 2048, size: 200)
        map.prepare(id: "e", in: bounds, viewport: viewport, at: 0)
        let g = try #require(map.layout)
        let down = map.pointerDown(x: g.plot.x + 5, y: g.plot.y + 75, touch: true, at: 0)
        map.pointerUp(x: g.plot.x + 5, y: g.plot.y + 75, at: 0)
        let effects = map.takeEffects()
        #expect(
            down && effects.contains(.select(.init(512, 1536)))
                && !effects.contains(.capturePointer(true)))
        let home = map.key("Home", at: 0), end = map.key("End", shift: true, at: 0)
        #expect(home && end && map.preview == UIByteRange(0, 2048))
        let enter = map.key("Enter", at: 0), committed = map.takeEffects()
        #expect(enter && committed.contains(.select(.init(0, 2048))))
    }
    @Test func binaryCompositionKeepsOriginalEntropyAfterSparseEditingAndSharesSelection() {
        let source = UIBinaryBuffer(Array(repeating: UInt8(0), count: 4096))
        var view = UIBinaryView(buffer: source, sections: [.init("a", offset: 100, size: 200)])
        let height = view.measuredHeight(width: 1000, viewportWidth: 1000)
        view.prepare(id: "v", in: Rect(0, 0, 1000, height), viewport: viewport, at: 0)
        let entropy = view.entropy, changed = view.overwrite([(100, 255)], at: 0),
            selected = view.activate("v.section.0", at: 0)
        #expect(
            changed && selected && view.cursor == 100 && view.selection == UIByteRange(100, 300)
                && view.hex.selection == view.selection && view.map.selection == view.selection
                && view.strip.selection == view.selection)
        #expect(
            view.entropy == entropy && view.buffer.byte(at: 100) == 0
                && view.hex.byte(at: 100) == 255)
    }
}
