import Foundation
import Testing

@testable import OneShotUI

@Suite("Data grid fake provider lifecycle") struct UIDataGridServerTests {
    @Test func sourceLatencyAndInitialRequest() {
        var server = UIDataGridFixtures.server(at: 10)
        #expect(server.trips == 1)
        #expect(server.loading)
        #expect(server.grid.rows.isEmpty)
        #expect(server.activeRequest?.deadline == 10.25)
        let query = UIDataGridServer.Query(sort: nil, filter: .init(), q: "abc", offset: 50, limit: 50)
        #expect(abs(UIDataGridServer.delay(for: query) - 0.45) < 0.000001)
        let early = server.advance(to: 10.249)
        #expect(early)
        #expect(server.grid.rows.isEmpty)
        let ready = server.advance(to: 10.251)
        #expect(ready)
        #expect(server.grid.rows.count == 50)
        #expect(server.grid.rowCount == 12_000)
        #expect(!server.loading)
        #expect(server.grid.sort == .init(key: "mrr", dir: -1))
        #expect(!server.grid.canDelete)
    }
    @Test func togglingFailureCapturesNextRequestRetainsRowsAndRetryClearsFailure() {
        var s = UIDataGridFixtures.server(at: 0)
        s.setFail(true)
        #expect(s.trips == 1)
        _ = s.advance(to: 0.3)
        #expect(s.grid.rows.count == 50)
        let previous = s.grid.rows
        s.grid.setPage(1)
        let incoming = s.grid.takeEffects()
        _ = s.consumeGridEffects(incoming, at: 0.4)
        #expect(s.trips == 2)
        #expect(s.activeRequest?.fail == true)
        #expect(s.grid.rows == previous)
        let deadline = s.activeRequest?.deadline ?? 0
        _ = s.advance(to: deadline + 0.01)
        #expect(s.grid.rows == previous)
        #expect(s.grid.error == "503 Service Unavailable: the customers API timed out.")
        let retried = s.retry(at: deadline + 0.02)
        #expect(retried)
        #expect(!s.fail)
        #expect(s.loading)
        #expect(s.grid.error == nil)
        let retryDeadline = s.activeRequest?.deadline ?? 0
        _ = s.advance(to: retryDeadline + 0.01)
        #expect(!s.loading)
        #expect(s.grid.rows.count == 50)
        #expect(s.grid.rows != previous)
    }
    @Test func replacementCancelsPriorGenerationAndStaleCompletionDoesNotAdvanceClock() {
        var s = UIDataGridFixtures.server(at: 0)
        guard let old = s.activeRequest else {
            Issue.record("Missing request")
            return
        }
        s.grid.setSort(.init(key: "id", dir: 1))
        let effects = s.grid.takeEffects()
        _ = s.consumeGridEffects(effects, at: 0.01)
        #expect(s.activeRequest?.generation != old.generation)
        let before = s.lastTime
        let stale = s.complete(.success(.init(rows: [], total: 0)), generation: old.generation, at: 1000)
        #expect(!stale)
        #expect(s.lastTime == before)
        #expect(s.loading)
        let cancellations = s.takeEffects()
        #expect(
            cancellations.contains {
                if case .cancel(let generation) = $0 { return generation == old.generation }
                return false
            })
        let deadline = s.activeRequest?.deadline ?? 0
        _ = s.advance(to: deadline + 0.01)
        #expect(s.grid.rows.first?.key == .number(1))
    }
    @Test func infiniteFirstHundredAppendHundredAndDeduplicate() {
        var s = UIDataGridFixtures.server(at: 0)
        let changed = s.setMode(.infinite, at: 0.01)
        #expect(changed)
        #expect(s.grid.infinite)
        #expect(!s.grid.paged)
        #expect(s.activeRequest?.query.limit == 100)
        _ = s.advance(to: 0.3)
        #expect(s.grid.rows.count == 100)
        let more = s.loadMore(at: 0.31)
        #expect(more)
        #expect(s.activeRequest?.query.offset == 100)
        #expect(s.activeRequest?.query.limit == 100)
        let second = s.loadMore(at: 0.32)
        #expect(!second)
        let deadline = s.activeRequest?.deadline ?? 0
        _ = s.advance(to: deadline + 0.01)
        #expect(s.grid.rows.count == 200)
        #expect(Set(s.grid.rows.map(\.key)).count == 200)
        let another = s.loadMore(at: deadline + 0.02)
        #expect(another)
        guard let request = s.activeRequest else {
            Issue.record("Load more did not start a request")
            return
        }
        let accepted = s.complete(
            .success(.init(rows: Array(s.grid.rows.prefix(10)), total: 12_000)), generation: request.generation,
            at: deadline + 0.03)
        #expect(accepted)
        #expect(s.grid.rows.count == 200)
    }
    @Test func removalCancellationIsSeparateFromOffscreenAndIgnoresFutureCompletions() {
        var s = UIDataGridFixtures.server(at: 0)
        let request = s.activeRequest
        let cancel = s.cancel(at: 0.1)
        #expect(cancel)
        #expect(s.nextDeadline == nil)
        let late = s.complete(
            .success(.init(rows: UIDataGridFixtures.basicRows, total: 36)), generation: request?.generation ?? 0,
            at: 0.3)
        #expect(!late)
        let resume = s.advance(to: 1)
        #expect(!resume)
        #expect(s.grid.rows.isEmpty)
    }
    @Test func providerPlainSubstringDoesNotInterpretRGAndIDHasNoDisplayPrefix() {
        let rows = Array(UIDataGridFixtures.serverRows.prefix(20))
        let columns = UIDataGridFixtures.bigColumns
        let plain = UIDataGridServer.response(
            rows: rows, columns: columns, query: .init(sort: nil, filter: .init(), q: "meridian", offset: 0, limit: 100)
        )
        #expect(plain.total > 0)
        let rg = UIDataGridServer.response(
            rows: rows, columns: columns,
            query: .init(sort: nil, filter: .init(), q: "rg -i meridian", offset: 0, limit: 100))
        #expect(rg.total == 0)
        let prefix = UIDataGridServer.response(
            rows: rows, columns: columns, query: .init(sort: nil, filter: .init(), q: "#1", offset: 0, limit: 100))
        #expect(prefix.total == 0)
        let numeric = UIDataGridServer.response(
            rows: rows, columns: columns,
            query: .init(sort: .init(key: "id", dir: -1), filter: .init(), q: "", offset: 0, limit: 2))
        #expect(numeric.rows.map(\.key) == [.number(20), .number(19)])
    }
    @Test func providerUsesRawCaseSensitiveOrderingDistinctFromClientLocale() {
        let cols: [UIDataGrid.Column] = [.init(key: "name", label: "Name")]
        let rows: [UIDataGrid.Row] = [
            .init(key: .number(1), values: ["name": .text("a10")]),
            .init(key: .number(2), values: ["name": .text("A2")]),
            .init(key: .number(3), values: ["name": .text("a2")]),
        ]
        let response = UIDataGridServer.response(
            rows: rows, columns: cols,
            query: .init(sort: .init(key: "name", dir: 1), filter: .init(), q: "", offset: 0, limit: 3))
        #expect(response.rows.map(\.key) == [.number(2), .number(1), .number(3)])
        var o = UIDataGrid.Options()
        o.sort = .init(key: "name", dir: 1)
        let client = UIDataGrid(columns: cols, rows: rows, options: o)
        #expect(client.projection.rows.last?.key == .number(1))
    }
    @Test func sourceQueryChangeDebounceResetsPageAndExcludeSelection() {
        var s = UIDataGridFixtures.server(at: 0)
        _ = s.advance(to: 0.3)
        s.grid.setPage(2)
        var effects = s.grid.takeEffects()
        _ = s.consumeGridEffects(effects, at: 0.31)
        s.grid.selectAll()
        effects = s.grid.takeEffects()
        _ = s.consumeGridEffects(effects, at: 0.32)
        #expect(s.grid.selection.mode == .exclude)
        let trips = s.trips
        _ = s.grid.setSearchDraft("Meridian", at: 0.4)
        _ = s.advance(to: 0.54)
        #expect(s.trips == trips)
        _ = s.advance(to: 0.56)
        #expect(s.trips == trips + 1)
        #expect(s.grid.page == 0)
        #expect(s.grid.selection.mode == .include)
        #expect(s.activeRequest?.query.q == "Meridian")
        #expect(s.activeRequest?.query.offset == 0)
    }
    @Test func serverControlledEditingHasNoProviderPersistence() {
        var s = UIDataGridFixtures.server(at: 0)
        _ = s.advance(to: 0.3)
        guard let first = s.grid.rows.first else {
            Issue.record("The initial response did not provide an editable row")
            return
        }
        let before = first.values["name"]
        let edit = s.grid.commitEdit(row: first.key, column: "name", text: "Changed")
        #expect(edit == .accepted)
        let effects = s.grid.takeEffects()
        _ = s.consumeGridEffects(effects, at: 0.31)
        #expect(s.grid.row(first.key)?.values["name"] == before)
        #expect(s.trips == 1)
    }
}
