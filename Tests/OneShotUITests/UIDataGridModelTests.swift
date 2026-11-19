import Foundation
import Testing
@testable import OneShotUI

@Suite("Data grid reusable model") struct UIDataGridModelTests {
    func row(_ id: Int64, _ name: String, _ n: Double, _ category: String = "A") -> UIDataGrid.Row {
        .init(
            key: .number(id),
            values: [
                "id": .number(Double(id)), "name": .text(name), "n": .number(n),
                "category": .text(category),
            ], label: name)
    }
    var columns: [UIDataGrid.Column] {
        [
            .init(key: "id", label: "ID", kind: .number, editable: false),
            .init(key: "name", label: "Customer"), .init(key: "n", label: "Amount", kind: .number),
            .init(key: "category", label: "Category"),
        ]
    }
    func normalizedHash(_ rows: [UIDataGrid.Row]) -> UInt64 {
        var h: UInt64 = 14_695_981_039_346_656_037
        for row in rows {
            let line =
                ["id", "name", "company", "plan", "status", "country", "mrr", "seats", "joined"].map
            { row.values[$0]?.rawText ?? "" }.joined(separator: "|") + "\n"
            for b in line.utf8 { h = (h ^ UInt64(b)) &* 1_099_511_628_211 }
        }
        return h
    }
    @Test func exactSourceFixtureRecipesAndWholeTableHashes() {
        let basic = UIDataGridFixtures.basicRows, big = UIDataGridFixtures.bigRows,
            server = UIDataGridFixtures.serverRows
        #expect(basic.count == 36)
        #expect(big.count == 50_000)
        #expect(server.count == 12_000)
        #expect(normalizedHash(basic) == 681321131411210643)
        #expect(normalizedHash(big) == 8633185210343025379)
        #expect(normalizedHash(server) == 8233615490878460826)
        #expect(big.reduce(0.0) { $0 + ($1.values["mrr"]?.finiteNumber ?? 0) } == 225780710)
        #expect(basic[0].values["joined"] == .date(.init(year: 2025, month: 2, day: 15)))
        #expect(big[49_999].values["name"] == .text("Jo Diaz"))
        #expect(big[49_999].values["joined"] == .date(.init(year: 2021, month: 3, day: 17)))
        #expect(Array(big.prefix(12_000)) == server)
    }
    @Test func controlledRowsEmitWithoutPretendingToPersist() {
        var o = UIDataGrid.Options()
        o.controlled = [.rows]
        var grid = UIDataGrid(columns: columns, rows: [row(1, "Old", 4)], options: o)
        let result = grid.commitEdit(row: .number(1), column: "name", text: "New")
        #expect(result == .accepted)
        #expect(grid.rows[0].values["name"] == .text("Old"))
        let effects = grid.takeEffects()
        var proposed: [UIDataGrid.Row] = []
        for e in effects { if case .rowsChanged(let rows) = e { proposed = rows } }
        #expect(proposed.first?.values["name"] == .text("New"))
        grid.acknowledgeRows(proposed)
        #expect(grid.rows[0].values["name"] == .text("New"))
    }
    @Test func editValidationAndCustomParser() {
        var grid = UIDataGrid(
            columns: columns, rows: [row(1, "Old", 4)],
            parsers: [
                "name": { s in
                    s.count < 3 ? .failure(.init("Too short")) : .success(.text(s.uppercased()))
                }
            ])
        let bad = grid.commitEdit(row: .number(1), column: "n", text: " ")
        #expect(bad == .rejected("Enter a number for Amount"))
        let invalid = grid.commitEdit(row: .number(1), column: "n", text: "NaN")
        #expect(invalid == .rejected("Amount needs a number"))
        let badName = grid.commitEdit(row: .number(1), column: "name", text: "x")
        #expect(badName == .rejected("Too short"))
        let accepted = grid.commitEdit(row: .number(1), column: "name", text: "new")
        #expect(accepted == .accepted)
        #expect(grid.rows[0].values["name"] == .text("NEW"))
        let fractional = grid.commitEdit(row: .number(1), column: "n", text: "1.25")
        #expect(fractional == .accepted)
        #expect(grid.rows[0].values["n"] == .number(1.25))
        let id = grid.commitEdit(row: .number(1), column: "id", text: "2")
        #expect(id == .notEditable)
    }
    @Test func includeExcludePageAndQueryInvalidation() {
        var o = UIDataGrid.Options()
        o.server = true
        o.pageSize = 2
        var g = UIDataGrid(columns: columns, rows: [row(1, "a", 1), row(2, "b", 2)], options: o)
        g.setServerStatus(loading: false, error: nil, total: 100)
        g.selectPage(true)
        #expect(g.pageSelection == .all)
        #expect(g.selectedCount == 2)
        g.selectAll()
        #expect(g.selection.mode == .exclude)
        #expect(g.selectedCount == 100)
        g.toggleRow(.number(2), on: false)
        #expect(g.selectedCount == 99)
        #expect(g.pageSelection == .some)
        g.setSort(.init(key: "id", dir: 1))
        #expect(g.selection == .init())
        #expect(g.pageSelection == .none)
    }
    @Test func rangesUseOpenGroupKeyboardOrderAndFirstNumericTotals() {
        var o = UIDataGrid.Options()
        o.groupable = ["category"]
        var g = UIDataGrid(
            columns: columns,
            rows: [row(1, "a", 100, "A"), row(2, "b", 200, "A"), row(10, "c", 1, "B")], options: o)
        g.setGroupBy("category")
        guard case .group(let first)? = g.projection.displayRows.first else {
            Issue.record("Missing group")
            return
        }
        #expect(first.value == "B")
        #expect(first.sums["n"] == 1)
        g.toggleGroup("B")
        #expect(g.projection.navigationKeys == [.number(1), .number(2)])
        g.toggleRow(.number(1), on: true)
        g.toggleRow(.number(2), on: true, shift: true)
        #expect(g.selection.keys == [.number(1), .number(2)])
        g.selectGroup("B", on: true)
        #expect(g.isSelected(.number(10)))
    }
    @Test func transformedProjectionAndCheckboxAreCachedAcrossFrames() {
        var g = UIDataGridFixtures.big()
        let query = g.queryBuildCount, projection = g.projectionBuildCount,
            geometry = g.geometryRevision
        for i in 0..<120 {
            let accepted = g.advance(to: Double(i) / 60)
            #expect(accepted)
            _ = g.pageSelection
            _ = g.projection.displayRows.count
        }
        #expect(g.queryBuildCount == query)
        #expect(g.projectionBuildCount == projection)
        g.toggleRow(.number(1), on: true)
        let resized = g.resizeColumn("name", width: 190)
        #expect(resized)
        #expect(g.geometryRevision == geometry)
        #expect(g.queryBuildCount == query)
        g.setPageSize(100)
        g.setPage(2)
        #expect(g.queryBuildCount == query)
        #expect(g.projection.pageRows.count == 100)
        #expect(g.projection.pageRows.first?.key == .number(201))
    }
    @Test func columnsRemainVisibleMoveWithinZonesAndResetPreservesResize() {
        var o = UIDataGrid.Options()
        o.pinnedColumns = .init(left: ["id", "name"], right: ["n"])
        var g = UIDataGrid(columns: columns, options: o)
        let crossed = g.moveColumn("name", step: 1)
        #expect(!crossed)
        let moved = g.moveColumn("name", step: -1)
        #expect(moved)
        #expect(g.visibleColumns.map(\.key) == ["name", "id", "category", "n"])
        for key in ["id", "name", "n"] {
            let hidden = g.setHidden(key, hidden: true)
            #expect(hidden)
        }
        let finalHidden = g.setHidden("category", hidden: true)
        #expect(!finalHidden)
        let rejected = g.resizeColumn("name", width: .nan)
        #expect(!rejected)
        let resized = g.resizeColumn("name", width: 2)
        #expect(resized)
        #expect(g.widths["name"] == 60)
        g.resetColumns()
        #expect(g.visibleColumns.count == 4)
        #expect(g.widths["name"] == 60)
    }
    @Test func emptyCellsSortLastBothDirectionsAndCyclesClear() {
        let rows = [row(1, "a", 2), .init(key: .number(2), values: ["n": .null]), row(3, "c", 1)]
        var g = UIDataGrid(columns: columns, rows: rows)
        g.cycleSort("n")
        #expect(g.projection.rows.map(\.key) == [.number(3), .number(1), .number(2)])
        g.cycleSort("n")
        #expect(g.projection.rows.map(\.key) == [.number(1), .number(3), .number(2)])
        g.cycleSort("n")
        #expect(g.sort == nil)
    }
    @Test func deleteUndoPreservesConcurrentEditsAndNewRows() {
        var g = UIDataGrid(
            columns: columns, rows: [row(1, "a", 1), row(2, "b", 2), row(3, "c", 3)])
        g.toggleRow(.number(2), on: true)
        g.deleteSelected()
        #expect(g.rows.map(\.key) == [.number(1), .number(3)])
        _ = g.commitEdit(row: .number(3), column: "name", text: "updated")
        g.acknowledgeRows(g.rows + [row(4, "new", 4)])
        g.undoDelete()
        #expect(g.rows.map(\.key) == [.number(1), .number(2), .number(3), .number(4)])
        #expect(g.row(.number(3))?.values["name"] == .text("updated"))
    }
    @Test func csvQuotesFormulaEscapingAndActualSaveAcknowledgment() {
        let cols: [UIDataGrid.Column] = [
            .init(key: "name", label: "Name"), .init(key: "n", label: "Number", kind: .number),
        ]
        var o = UIDataGrid.Options()
        o.label = "Customers (test)"
        var g = UIDataGrid(
            columns: cols, rows: [row(1, "=SUM(A1)", -2), row(2, " a,\"b\" ", 3)], options: o)
        g.selectAll()
        _ = g.takeEffects()
        g.requestExport()
        let effects = g.takeEffects()
        let requests = effects.compactMap {
            if case .export(let r) = $0 { return r }
            return nil as UIDataGrid.ExportRequest?
        }
        guard let request = requests.first else {
            Issue.record("Missing CSV effect")
            return
        }
        #expect(request.csv == "\u{feff}Name,Number\r\n'=SUM(A1),-2\r\n\" a,\"\"b\"\" \",3")
        #expect(request.filename == "customers-test.csv")
        #expect(
            !effects.contains {
                if case .toast = $0 { return true }
                return false
            })
        let stale = g.acknowledgeExport(generation: request.generation + 1, success: true)
        #expect(!stale)
        let saved = g.acknowledgeExport(generation: request.generation, success: false)
        #expect(saved)
        let completion = g.takeEffects()
        #expect(
            completion.contains {
                if case .toast(let t) = $0 { return t.warning }
                return false
            })
    }
    @Test func keySelectionAndTreeCodableRoundTrip() throws {
        let s = UIDataGrid.Selection(mode: .exclude, keys: [.number(1), .string("1")])
        let encoded = try JSONEncoder().encode(s)
        #expect(try JSONDecoder().decode(UIDataGrid.Selection.self, from: encoded) == s)
        #expect(s.keys.count == 2)
        let row = row(2, "a", 4)
        #expect(
            try JSONDecoder().decode(UIDataGrid.Row.self, from: JSONEncoder().encode(row)) == row)
    }
    @Test func controlledPresentationAndQueriesOnlyEmitProposals() {
        var o = UIDataGrid.Options()
        o.controlled = [
            .filter, .sort, .selection, .page, .pageSize, .columnOrder, .hiddenColumns,
            .pinnedColumns,
        ]
        o.pageSize = 1
        var g = UIDataGrid(columns: columns, rows: [row(1, "a", 1), row(2, "b", 2)], options: o)
        g.setSort(.init(key: "n", dir: -1))
        g.setPage(1)
        g.setPageSize(2)
        g.setSelection(.init(keys: [.number(1)]))
        let hidden = g.setHidden("name", hidden: true)
        #expect(hidden)
        g.setPin("name", side: .right)
        #expect(g.sort == nil)
        #expect(g.page == 0)
        #expect(g.pageSize == 1)
        #expect(g.selection.keys.isEmpty)
        #expect(g.visibleColumns.contains { $0.key == "name" })
        #expect(g.pin(for: "name") == nil)
        g.acknowledgeSort(.init(key: "n", dir: -1))
        g.acknowledgeSelection(.init(keys: [.number(1)]))
        g.acknowledgeColumns(hidden: ["name"], pinned: .init(right: ["n"]))
        #expect(g.sort?.dir == -1)
        #expect(g.isSelected(.number(1)))
        #expect(!g.visibleColumns.contains { $0.key == "name" })
        #expect(g.pin(for: "n") == .right)
    }
    @Test func customGroupSummaryAndSourceCurrencyPrecision() throws {
        var g = UIDataGridFixtures.basic()
        g.setFilter(.init())
        g.setGroupBy("status")
        let groups = g.projection.displayRows.compactMap {
            if case .group(let summary) = $0 { return summary }
            return nil as UIDataGrid.GroupSummary?
        }
        #expect(groups.count == 4)
        #expect(
            groups.allSatisfy {
                $0.summary?.contains(" · Seats ") == true
                    && $0.summary?.contains(" · Avg €") == true
            })
        let first = g.rows[0].key
        let result = g.commitEdit(row: first, column: "mrr", text: "1.23456")
        #expect(result == .accepted)
        let row = try #require(g.row(first)), col = try #require(g.column("mrr"))
        #expect(g.cellText(row, col) == "€1.235")
        #expect(row.values["mrr"] == .number(1.23456))
    }

}
