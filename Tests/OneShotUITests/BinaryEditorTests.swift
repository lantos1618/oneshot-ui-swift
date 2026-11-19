import Foundation
import Testing
import OneShotUI

struct BinaryEditorTests {
    private func prepared(
        _ bytes: [UInt8], cursor: Int? = nil, selection: UIByteRange? = nil,
        controlled: Bool = false, readOnly: Bool = false
    ) -> UIBinaryHexEditor {
        var m = UIBinaryHexEditor(
            buffer: UIBinaryBuffer(bytes), cursor: cursor, selection: selection,
            selectionControlled: controlled, readOnly: readOnly)
        m.prepare(id: "h", in: Rect(0, 0, 900, 600), viewport: Rect(0, 0, 900, 600), at: 0)
        return m
    }
    @Test func eachNibbleIsOneUndoGroupAndOriginalSourceNeverChanges() {
        var m = prepared([0, 1, 2])
        let first = m.key("A", focused: "h.grid", at: 0),
            second = m.key("5", focused: "h.grid", at: 0)
        #expect(
            first && second && m.byte(at: 0) == 0xA5 && m.cursor == 1 && m.buffer.byte(at: 0) == 0)
        m.undo(at: 0)
        #expect(m.byte(at: 0) == 0xA0)
        m.undo(at: 0)
        #expect(m.byte(at: 0) == 0 && m.patch.isEmpty)
        m.redo(at: 0)
        m.redo(at: 0)
        #expect(m.byte(at: 0) == 0xA5)
        m.revert(at: 0)
        #expect(m.patch.isEmpty)
        m.undo(at: 0)
        #expect(m.byte(at: 0) == 0xA5)
    }
    @Test func controlledCursorSelectionAndOffsetModeRequireParentAcknowledgment() {
        var m = prepared([0, 1, 2], cursor: 0, selection: nil, controlled: true)
        let moved = m.key("ArrowRight", focused: "h.grid", at: 0, modifiers: [.shift])
        let effects = m.takeEffects()
        #expect(moved && m.cursor == 0 && m.selection == nil)
        #expect(
            effects.contains(.cursorChange(1)) && effects.contains(.selectionChange(.init(0, 2))))
        m.synchronize(cursor: 1, selection: .init(0, 2), selectionControlled: true, at: 0)
        #expect(m.cursor == 1 && m.selection == UIByteRange(0, 2))
    }
    @Test func sparseSearchImmediatelyCorrectsOriginalHitsAndPatchIntroducedMatches() {
        var m = prepared([65, 66, 65, 66, 0])
        m.setQuery("41 42", at: 0)
        m.advance(at: 0.159, visible: true)
        #expect(m.matches.isEmpty)
        m.advance(at: 0.16, visible: true)
        #expect(m.matches == [0, 2])
        let changed = m.overwrite([(0, 0)], at: 0.16)
        m.advance(at: 0.32, visible: true)
        #expect(changed && m.matches == [2])
        m.undo(at: 0.32)
        m.advance(at: 0.48, visible: true)
        #expect(m.matches == [0, 2])
        m.jumpMatch(at: 0.48)
        #expect(m.cursor == 0)
        m.jumpMatch(at: 0.48)
        #expect(m.cursor == 2)
        m.jumpMatch(at: 0.48)
        #expect(m.cursor == 0)
    }
    @Test func IMECompositionDoesNotScheduleIncompleteSearchOrConsumeGridKeys() {
        var m = prepared([65, 66])
        m.setQuery("41", at: 0)
        m.setQuery("4", isComposing: true, at: 0.1)
        #expect(m.nextDeadline == nil)
        m.advance(at: 1, visible: true)
        #expect(m.matches.isEmpty)
        let handled = m.key("A", focused: "h.grid", at: 1, isComposing: true)
        #expect(!handled && m.patch.isEmpty)
        m.setQuery("41", isComposing: false, at: 1)
        #expect(m.nextDeadline == 1.16)
    }
    @Test func copyReadsEffectiveBytesAndRequiresGenerationMatchedRealAcknowledgment() throws {
        var m = prepared([65, 66, 67])
        let changed = m.overwrite([(1, 90)], at: 0)
        m.select(.init(0, 3), at: 0)
        m.copy(.text, at: 0)
        let effects = m.takeEffects(),
            request = try #require(
                effects.compactMap { effect -> UIBinaryHexEditor.CopyRequest? in
                    if case .clipboardWrite(let r) = effect { return r }
                    return nil
                }.last)
        #expect(changed && request.text == "AZC" && m.copyNote == nil)
        m.acknowledgeCopy(request.generation + 1, success: true, at: 0)
        #expect(m.copyNote == nil)
        m.acknowledgeCopy(request.generation, success: false, at: 0)
        #expect(m.copyNote == "Couldn’t copy")
        m.advance(at: 1.5, visible: true)
        #expect(m.copyNote == nil)
    }
    @Test func virtualizationPreservesByteExactLogicalScrollBeyondPhysicalCapAndWheelRemainder()
        throws
    {
        var m = UIBinaryHexEditor(buffer: UIBinaryBuffer(Data(repeating: 0, count: 8_000_000)))
        m.prepare(id: "h", in: Rect(0, 0, 700, 600), viewport: Rect(0, 0, 700, 600), at: 0)
        m.goTo(7_999_999, at: 0)
        m.prepare(id: "h", in: Rect(0, 0, 700, 600), viewport: Rect(0, 0, 700, 600), at: 0)
        let layout = try #require(m.layout)
        #expect(
            layout.physicalExtent == 8_000_000 && m.logicalTop > 8_000_000
                && m.preparedRows.count < 40)
        let result = m.scroll(by: 1000, at: 0)
        #expect(
            result.remainderVertical > 0
                && result.consumedVertical + result.remainderVertical == 1000)
        #expect(m.preparedRows.contains { $0.cells.contains { $0.offset == 7_999_999 } })
    }
    @Test func readOnlyMalformedAndStaleInputsLeaveSparseStateUnchanged() {
        var m = prepared([1, 2], readOnly: true)
        let changed = m.overwrite([(0, 3)], at: 0)
        #expect(!changed && m.patch.isEmpty)
        var n = prepared([1, 2])
        n.advance(at: 10, visible: true)
        let stale = n.overwrite([(0, 3)], at: 9), nan = n.overwrite([(0, 3)], at: .nan),
            invalid = n.overwrite([(Int.max, 3)], at: 10)
        #expect(!stale && !nan && !invalid && n.lastTime == 10 && n.patch.isEmpty)
    }
    @Test func contextMenuRejectsStaleGenerationAndRevertRemainsUndoable() throws {
        var m = prepared([1, 2, 3])
        let changed = m.overwrite([(0, 9)], at: 0),
            opened = m.openContextMenu(x: 150, y: 100, at: 0)
        let menu = try #require(m.menu),
            revert = try #require(menu.items.first { $0.command == .revert })
        let stale = m.activateMenu(generation: menu.generation + 1, itemID: revert.id, at: 0),
            done = m.activateMenu(generation: menu.generation, itemID: revert.id, at: 0)
        #expect(changed && opened && !stale && done && m.patch.isEmpty)
        m.undo(at: 0)
        #expect(m.byte(at: 0) == 9)
    }
}
