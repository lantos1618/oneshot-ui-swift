import Testing

@testable import OneShotUI

@Suite("Data grid selection revisions and per-toast Undo") struct UIDataGridSelectionUndoTests {
    var columns: [UIDataGrid.Column] { [.init(key: "name", label: "Name")] }
    func row(_ id: Int64, _ name: String) -> UIDataGrid.Row { .init(key: .number(id), values: ["name": .text(name)]) }
    func undoGeneration(_ effects: [UIDataGrid.Effect]) -> UInt64? {
        effects.compactMap {
            if case .toast(let toast) = $0 { return toast.undoGeneration }
            return nil
        }.last
    }
    @Test func selectionRevisionDistinguishesEqualCountDifferentKeysWithoutGeometryWork() {
        var g = UIDataGrid(columns: columns, rows: [row(1, "A"), row(2, "B")])
        let geometry = g.geometryRevision
        let queries = g.queryBuildCount
        g.setSelection(.init(keys: [.number(1)]))
        let first = g.selectionRevision
        g.setSelection(.init(keys: [.number(2)]))
        #expect(g.selectionRevision == first + 1)
        #expect(g.geometryRevision == geometry)
        #expect(g.queryBuildCount == queries)
        let current = g.selectionRevision
        g.setSelection(g.selection)
        #expect(g.selectionRevision == current)
        g.acknowledgeSelection(.init(mode: .exclude, keys: [.number(2)]))
        #expect(g.selectionRevision == current + 1)
        #expect(g.pageSelection == .some)
    }
    @Test func controlledSelectionVersionAdvancesOnlyOnActualAcknowledgment() {
        var o = UIDataGrid.Options()
        o.controlled = [.selection]
        var g = UIDataGrid(columns: columns, rows: [row(1, "A")], options: o)
        let before = g.selectionRevision
        let proposal = UIDataGrid.Selection(keys: [.number(1)])
        g.setSelection(proposal)
        #expect(g.selectionRevision == before)
        #expect(g.selection.keys.isEmpty)
        g.acknowledgeSelection(proposal)
        #expect(g.selectionRevision == before + 1)
        #expect(g.pageSelection == .all)
        g.acknowledgeSelection(proposal)
        #expect(g.selectionRevision == before + 1)
    }
    @Test func olderToastUndoRestoresOnlyItsDeletionAndKeepsLaterChanges() {
        var g = UIDataGrid(columns: columns, rows: [row(1, "A"), row(2, "B"), row(3, "C")])
        g.toggleRow(.number(1), on: true)
        g.deleteSelected()
        let first = undoGeneration(g.takeEffects())
        g.toggleRow(.number(2), on: true)
        g.deleteSelected()
        let second = undoGeneration(g.takeEffects())
        #expect(first != nil)
        #expect(second != nil)
        #expect(first != second)
        let edited = g.commitEdit(row: .number(3), column: "name", text: "Updated")
        #expect(edited == .accepted)
        g.acknowledgeRows(g.rows + [row(4, "New")])
        guard let first, let second else { return }
        g.undoDelete(generation: first)
        #expect(g.rows.map(\.key) == [.number(1), .number(3), .number(4)])
        #expect(g.row(.number(2)) == nil)
        #expect(g.row(.number(3))?.values["name"] == .text("Updated"))
        g.undoDelete(generation: second)
        #expect(g.rows.map(\.key) == [.number(2), .number(3), .number(1), .number(4)])
        let after = g.rows
        g.undoDelete(generation: first)
        #expect(g.rows == after)
    }
    @Test func retainedUndoActionsAreBoundedAndLatestConvenienceDoesNotUseExpiredSnapshot() {
        var g = UIDataGrid(columns: columns, rows: (1...52).map { row(Int64($0), String($0)) })
        var ids: [UInt64] = []
        for i in 1...51 {
            g.toggleRow(.number(Int64(i)), on: true)
            g.deleteSelected()
            if let id = undoGeneration(g.takeEffects()) { ids.append(id) }
        }
        #expect(ids.count == 51)
        #expect(g.rows.map(\.key) == [.number(52)])
        g.undoDelete(generation: ids[0])
        #expect(g.rows.count == 1)
        g.undoDelete(generation: ids[50])
        #expect(g.rows.map(\.key) == [.number(51), .number(52)])
        g.undoDelete()
        #expect(g.rows.map(\.key) == [.number(50), .number(51), .number(52)])
    }
}
