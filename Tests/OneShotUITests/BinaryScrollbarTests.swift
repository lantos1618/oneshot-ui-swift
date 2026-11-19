import Foundation
import Testing
import OneShotUI

struct BinaryScrollbarTests {
    private func model(width: Double = 294, large: Bool = true, coarse: Bool = false)
        -> UIBinaryHexEditor
    {
        var m = UIBinaryHexEditor(
            buffer: UIBinaryBuffer(Data(repeating: 0, count: large ? 8_000_000 : 4096)),
            bytesPerRow: 32, inspector: .none, toolbar: false)
        m.prepare(
            id: "h", in: Rect(20, 30, width, 500), viewport: Rect(0, 0, 1200, 1200), at: 0,
            coarse: coarse)
        return m
    }
    @Test func pureGeometryHasExactEndpointsClampedGrabAndPageTargets() throws {
        let bar = try #require(
            UIBinaryScrollbar(
                axis: .vertical, in: Rect(20, 30, 10, 300), physicalExtent: 8_000_000,
                viewportExtent: 340, value: 0))
        #expect(
            bar.thumb == Rect(20, 30, 10, 24) && bar.physicalMaximum == 7_999_660 && bar.page == 340
        )
        #expect(bar.value(atX: 25, y: 42, grabOffset: 12) == 0)
        #expect(bar.value(atX: 25, y: 318, grabOffset: 12) == bar.physicalMaximum)
        #expect(bar.value(atX: 25, y: 10000, grabOffset: 12) == bar.physicalMaximum)
        #expect(bar.value(atX: 25, y: -10000, grabOffset: 12) == 0)
        #expect(bar.pageTarget(atX: 25, y: 200) == 340)
        #expect(bar.pageTarget(atX: 25, y: 40) == nil)
        let middle = try #require(
            UIBinaryScrollbar(
                axis: .horizontal, in: Rect(0, 0, 300, 10), physicalExtent: 1000,
                viewportExtent: 100, value: 450))
        #expect(
            middle.thumb == Rect(135, 0, 30, 10) && middle.pageTarget(atX: 10, y: 5) == 350
                && middle.pageTarget(atX: 290, y: 5) == 550)
    }
    @Test func fractionalThumbRoundTripSnapsOnlyArithmeticEndpointError() throws {
        let
            bar = try #require(
                UIBinaryScrollbar(
                    axis: .horizontal, in: Rect(20.1, 30.2, 284.3, 10),
                    physicalExtent: 803.123456789, viewportExtent: 294, value: 0)),
            center = bar.thumb.x + bar.thumb.width / 2, y = bar.thumb.y + bar.thumb.height / 2,
            grab = try #require(bar.grabOffset(atX: center, y: y)),
            end = bar.track.x + bar.track.width - bar.thumb.width / 2
        #expect(bar.value(atX: end, y: y, grabOffset: grab) == bar.physicalMaximum)
        #expect(bar.value(atX: end.nextDown, y: y, grabOffset: grab) == bar.physicalMaximum)
        #expect(bar.value(atX: center.nextUp, y: y, grabOffset: grab) == 0)
        let before = try #require(bar.value(atX: end - 0.001, y: y, grabOffset: grab))
        #expect(before < bar.physicalMaximum && before > 0)
    }
    @Test func malformedPureGeometryAndNonfinitePointerDeclineWithoutCommands() throws {
        #expect(
            UIBinaryScrollbar(
                axis: .vertical, in: Rect(0, 0, 10, .nan), physicalExtent: 1000,
                viewportExtent: 100, value: 0) == nil)
        #expect(
            UIBinaryScrollbar(
                axis: .vertical, in: Rect(0, 0, 10, 100), physicalExtent: 100, viewportExtent: 100,
                value: 0) == nil)
        #expect(
            UIBinaryScrollbar(
                axis: .vertical, in: Rect(0, 0, 10, 100), physicalExtent: .infinity,
                viewportExtent: 100, value: 0) == nil)
        #expect(
            UIBinaryScrollbar(
                axis: .vertical, in: Rect(0, 0, 10, 100), physicalExtent: 1000, viewportExtent: 0,
                value: 0) == nil)
        let bar = try #require(
            UIBinaryScrollbar(
                axis: .vertical, in: Rect(0, 0, 10, 100), physicalExtent: 1000, viewportExtent: 100,
                value: 0))
        #expect(
            bar.value(atX: .nan, y: 20, grabOffset: 0) == nil
                && bar.value(atX: 5, y: 20, grabOffset: .infinity) == nil)
        var list = DrawingList<ControlAction>(width: 100, height: 100)
        bar.draw(id: "bar", clip: Rect(.nan, 0, 10, 100), into: &list)
        #expect(list.hits.isEmpty && list.commands.isEmpty)
    }
    @Test func thumbEndTraversesCappedPhysicalSpaceAndPreparesActualLastByte() throws {
        //32bytes/row needs16MiB to exceed8Mlogical pixels; use16bytes/row here.
        var m = UIBinaryHexEditor(
            buffer: UIBinaryBuffer(Data(repeating: 0, count: 8_000_000)), inspector: .none,
            toolbar: false)
        let bounds = Rect(20, 30, 294, 500), viewport = Rect(0, 0, 1200, 1200)
        m.prepare(id: "h", in: bounds, viewport: viewport, at: 0)
        let bar = try #require(m.scrollbars.first { $0.axis == .vertical }),
            layout = try #require(m.layout), x = bar.thumb.x + bar.thumb.width / 2,
            y = bar.thumb.y + bar.thumb.height / 2
        #expect(layout.physicalExtent == 8_000_000 && layout.scrollRatio > 1)
        let down = m.pointerDown(x: x, y: y, at: 0), started = m.takeEffects(),
            drag = m.pointerMove(
                x: x, y: bar.track.y + bar.track.height - bar.thumb.height / 2, at: 1)
        #expect(
            down && drag && m.isDraggingScrollbar && m.isCapturing
                && started.contains(.capturePointer(true)) && m.logicalTop == layout.maximumTop)
        m.pointerUp(at: 1)
        let ended = m.takeEffects()
        m.prepare(id: "h", in: bounds, viewport: viewport, at: 1)
        #expect(
            !m.isDraggingScrollbar && !m.isCapturing && ended.contains(.capturePointer(false))
                && m.preparedRows.count < 40)
        #expect(
            m.preparedRows.contains { $0.cells.contains { $0.offset == 7_999_999 } }
                && m.cursor == 0 && m.selection == nil)
        let remainder = m.scroll(by: 120, at: 1)
        #expect(remainder.consumedVertical == 0 && remainder.remainderVertical == 120)
        let fine = m.scroll(by: -20, at: 1)
        #expect(fine.consumedVertical == -20 && m.logicalTop == layout.maximumTop - 20)
    }
    @Test func physicalPageClicksDifferFromFineWheelAndNeverAlterSelection() throws {
        var m = UIBinaryHexEditor(
            buffer: UIBinaryBuffer(Data(repeating: 0, count: 8_000_000)), inspector: .none,
            toolbar: false)
        m.prepare(id: "h", in: Rect(20, 30, 294, 500), viewport: Rect(0, 0, 1200, 1200), at: 0)
        let bar = try #require(m.scrollbars.first { $0.axis == .vertical }),
            g = try #require(m.layout),
            accepted = m.pointerDown(
                x: bar.track.x + bar.track.width / 2, y: bar.track.y + bar.track.height - 1, at: 0),
            effects = m.takeEffects()
        #expect(accepted && !m.isDraggingScrollbar && !effects.contains(.capturePointer(true)))
        #expect(
            abs(m.logicalTop - bar.page * g.scrollRatio) < 1e-7 && m.cursor == 0
                && m.selection == nil)
        let before = m.logicalTop, wheel = m.scroll(by: 20, at: 0)
        #expect(wheel.consumedVertical == 20 && m.logicalTop == before + 20)
    }
    @Test func horizontalThumbUsesPhysicalWidthAndPartialWheelRemainder() throws {
        var m = model(large: false)
        let bar = try #require(m.scrollbars.first { $0.axis == .horizontal }),
            g = try #require(m.layout), x = bar.thumb.x + bar.thumb.width / 2,
            y = bar.thumb.y + bar.thumb.height / 2
        let endpoint = bar.track.x + bar.track.width - bar.thumb.width / 2,
            maximum = g.contentWidth - g.grid.width,
            grab = try #require(bar.grabOffset(atX: x, y: y)),
            projected = try #require(bar.value(atX: endpoint, y: y, grabOffset: grab))
        #expect(
            projected == maximum,
            "Projected endpoint \(projected), expected \(maximum), difference \(maximum-projected), endpoint \(endpoint), grab \(grab), travel \(bar.travel)"
        )
        let down = m.pointerDown(x: x, y: y, at: 0), move = m.pointerMove(x: endpoint, y: y, at: 0)
        m.pointerUp(at: 0)
        #expect(down, "Thumbcenter x=\(x),y=\(y), track=\(bar.track), thumb=\(bar.thumb)")
        #expect(move, "Horizontal thumbdrag rejected at endpoint \(endpoint)")
        #expect(
            m.horizontal == maximum,
            "Horizontal \(m.horizontal), expected \(maximum), remaining \(maximum-m.horizontal)")
        #expect(m.cursor == 0)
        let transfer = m.scroll(by: 0, horizontal: 30, at: 0)
        #expect(
            transfer.consumedHorizontal == 0,
            "At end consumed \(transfer.consumedHorizontal), offset \(m.horizontal), maximum \(maximum)"
        )
        #expect(
            transfer.remainderHorizontal == 30,
            "At end remainder \(transfer.remainderHorizontal), expected30")
        #expect(m.cell(atX: bar.track.x + 1, y: bar.track.y + 1) == nil)
    }
    @Test func scrollbarHitsAreClippedAboveGridAndContainFiniteThemedAtoms() throws {
        var m = model(large: false), g = try #require(m.layout)
        let viewport = Rect(g.grid.x, g.grid.y + 90, g.grid.width, 90)
        m.prepare(id: "h", in: g.bounds, viewport: viewport, at: 0)
        g = try #require(m.layout)
        var list = DrawingList<ControlAction>(width: 1200, height: 1200)
        m.draw(id: "h", in: g.bounds, into: &list)
        let hits = list.hits.filter { $0.value.contains(".scrollbar.") }
        #expect(
            hits.count == 1 && hits[0].value == "h.scrollbar.vertical"
                && hits[0].rect.y == viewport.y && hits[0].rect.height == 90)
        #expect(
            hits.allSatisfy {
                viewport.contains($0.rect) && $0.acceptsInput && $0.accessibilityHidden == true
            })
        #expect(
            list.hits.last(where: { $0.rect.contains(hits[0].rect.x + 1, hits[0].rect.y + 1) })?
                .value == "h.scrollbar.vertical")
        _ = try JSONEncoder().encode(list)
        let bar = try #require(m.scrollbars.first { $0.axis == .vertical }),
            outside = m.pointerDown(
                x: bar.thumb.x + bar.thumb.width / 2, y: bar.thumb.y + bar.thumb.height / 2, at: 0)
        #expect(!outside && !m.isDraggingScrollbar)
    }
    @Test func staleAndNaNInputCannotMutateOrCancelCapturedDrag() throws {
        var m = model(large: false)
        let bar = try #require(m.scrollbars.first { $0.axis == .vertical }),
            down = m.pointerDown(
                x: bar.thumb.x + bar.thumb.width / 2, y: bar.thumb.y + bar.thumb.height / 2, at: 10)
        _ = m.takeEffects()
        let top = m.logicalTop,
            stale = m.pointerMove(x: bar.thumb.x, y: bar.track.y + bar.track.height, at: 9),
            nan = m.pointerMove(x: bar.thumb.x, y: .nan, at: 11)
        m.pointerUp(at: .nan)
        #expect(
            down && !stale && !nan && m.lastTime == 10 && m.logicalTop == top
                && m.isDraggingScrollbar)
        m.cancelPointer(at: 10)
        let effects = m.takeEffects()
        #expect(!m.isDraggingScrollbar && effects == [.capturePointer(false)])
    }
    @Test func hiddenOwnerAndRemovedAxisReleaseCaptureWithoutChangingByteCursor() throws {
        var m = model(large: false)
        let bar = try #require(m.scrollbars.first { $0.axis == .horizontal }),
            down = m.pointerDown(
                x: bar.thumb.x + bar.thumb.width / 2, y: bar.thumb.y + bar.thumb.height / 2, at: 0)
        _ = m.takeEffects()
        m.prepare(id: "h", in: Rect(20, 30, 2000, 500), viewport: Rect(0, 0, 3000, 1200), at: 1)
        let effects = m.takeEffects()
        #expect(
            down && !m.isDraggingScrollbar && effects.contains(.capturePointer(false))
                && m.cursor == 0)
        var hidden = model(large: false)
        let v = try #require(hidden.scrollbars.first { $0.axis == .vertical }),
            started = hidden.pointerDown(
                x: v.thumb.x + v.thumb.width / 2, y: v.thumb.y + v.thumb.height / 2, at: 0)
        _ = hidden.takeEffects()
        hidden.advance(at: 1, visible: false)
        let released = hidden.takeEffects()
        #expect(started && !hidden.isDraggingScrollbar && released.contains(.capturePointer(false)))
    }
    @Test func optionalScrollbarKeyboardAndSnapshotCopiesDoNotMoveSharedByteCursor() throws {
        var original = model(large: false), copy = original
        let end = copy.key("End", focused: "h.scrollbar.vertical", at: 0),
            g = try #require(copy.layout)
        #expect(
            end && copy.logicalTop == g.maximumTop && original.logicalTop == 0
                && original.cursor == 0 && copy.cursor == 0)
        let home = copy.key("Home", focused: "h.scrollbar.vertical", at: 0),
            reserved = copy.key("End", focused: "h.scrollbar.vertical", at: 0, modifiers: .command)
        #expect(home && !reserved && copy.logicalTop == 0)
        let bar = try #require(original.scrollbars.first { $0.axis == .vertical }),
            down = original.pointerDown(
                x: bar.thumb.x + bar.thumb.width / 2, y: bar.thumb.y + bar.thumb.height / 2, at: 0)
        original.cancelPointer(at: 0)
        #expect(down && !copy.isDraggingScrollbar)
    }
    @Test func reusableEntropyCaptureDistinguishesMouseOwnershipFromTouchTap() throws {
        var strip = UIEntropyMap(entropy: [0, 8], length: 1024, size: 200)
        strip.prepare(id: "e", in: Rect(0, 0, 300, 500), viewport: Rect(0, 0, 1000, 1000), at: 0)
        let g = try #require(strip.layout)
        let down = strip.pointerDown(x: g.plot.x + 1, y: g.plot.y + 1, at: 0)
        #expect(down && strip.isCapturing)
        strip.cancel(at: 0)
        #expect(!strip.isCapturing)
        let touch = strip.pointerDown(x: g.plot.x + 1, y: g.plot.y + 1, touch: true, at: 0)
        #expect(touch && !strip.isCapturing)
        strip.cancel(at: 0)
    }

}
