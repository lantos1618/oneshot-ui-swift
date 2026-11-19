import Foundation
import Testing
@testable import OneShotUI

@Suite("Data grid filter grammar and rg search") struct UIDataGridFilterSearchTests {
    var columns: [UIDataGrid.Column] { UIDataGridFixtures.bigColumns }
    @Test func nestedGrammarRoundTripEscapesAndCanonicalOptions() throws {
        let query = #"status is active AND (mrr >= 500 OR customer contains "a\"b\\c")"#
        let parsed = try UIDataGridFilter.parse(query, columns: columns, rootID: "root").get()
        #expect(parsed.id == "root")
        #expect(parsed.children[0].conditions[0].value == "Active")
        let text = UIDataGridFilter.serialize(parsed, columns: columns)
        #expect(text == #"status is Active AND (mrr ≥ 500 OR customer contains "a\"b\\c")"#)
        let again = try UIDataGridFilter.parse(text, columns: columns, rootID: "root").get()
        #expect(parsed == again)
        let encoded = try canonicalTestJSON(parsed)
        #expect(
            try canonicalTestJSON(JSONDecoder().decode(UIDataGrid.FilterGroup.self, from: encoded))
                == encoded)
    }
    @Test func mixedJoinUnknownFieldsMissingValuesAndOptionErrors() {
        for query in [
            "status is Active AND plan is Pro OR country is GB", "__proto__ is anything",
            "constructor contains x", "mrr > nope", "status is invalid", "mrr >", "(mrr > 1",
            "mrr > 1)",
        ] {
            switch UIDataGridFilter.parse(query, columns: columns) {
            case .success: Issue.record("Unexpected valid query: \(query)")
            case .failure: break
            }
        }
        let contains = UIDataGridFilter.parse("status contains invalid", columns: columns)
        if case .failure(let e) = contains {
            Issue.record("contains should accept free option text: \(e)")
        }
    }
    @Test func invalidDraftLeavesLastValidTreeAndEmptyClears() throws {
        var g = UIDataGridFixtures.basic()
        let before = g.filter
        let invalid = UIDataGridFilter.parse("mrr > nope", columns: columns, rootID: before.id)
        if case .success(let tree) = invalid { g.setFilter(tree) }
        #expect(g.filter == before)
        let empty = try UIDataGridFilter.parse(" ", columns: columns, rootID: before.id).get()
        g.setFilter(empty)
        #expect(g.filter.children.isEmpty)
    }
    @Test func numericIncompleteIgnoredAndChangingFieldResetsDefaults() {
        let c = UIDataGrid.Condition(id: "a", field: "mrr", op: ">", value: "invalid")
        let tree = UIDataGrid.FilterGroup(children: [.condition(c)])
        var o = UIDataGrid.Options()
        o.filter = tree
        let g = UIDataGrid(
            columns: columns, rows: Array(UIDataGridFixtures.bigRows.prefix(2)), options: o)
        #expect(g.projection.rows.count == 2)
        let next = UIDataGridFilter.updateCondition(
            tree, id: "a", field: "status", columns: columns)
        #expect(
            next.children[0].conditions[0]
                == .init(id: "a", field: "status", op: "is", value: "Active"))
        let number = UIDataGridFilter.defaultCondition(field: "mrr", columns: columns, id: "b")
        #expect(number.op == ">")
        #expect(number.value.isEmpty)
    }
    @Test func blockReparentRejectsDescendantAndFlattenPreservesConditions() throws {
        let tree = try UIDataGridFilter.parse(
            "mrr > 5 AND (status is Active OR plan is Pro)", columns: columns, rootID: "root"
        ).get()
        guard case .group(let child) = tree.children[1] else {
            Issue.record("Missing nested group")
            return
        }
        let cycle = UIDataGridFilter.move(root: tree, node: child.id, into: child.id, index: 0)
        #expect(cycle == nil)
        let moved = UIDataGridFilter.move(
            root: tree, node: tree.children[0].id, into: child.id, index: 1)
        #expect(moved?.children.count == 1)
        #expect(moved?.children[0].conditions.count == 3)
        let flat = UIDataGridFilter.flatten(tree)
        #expect(flat.join == .and)
        #expect(flat.children.count == 3)
        let removed = UIDataGridFilter.remove(tree, id: child.id)
        #expect(removed.children.count == 1)
    }
    @Test func parserDepthIsBounded() {
        let query =
            String(repeating: "(", count: 80) + "mrr > 1" + String(repeating: ")", count: 80)
        if case .success = UIDataGridFilter.parse(query, columns: columns) {
            Issue.record("Unbounded recursive parse")
        }
    }
    @Test func rgFlagsSmartCaseLiteralWholeWordAndUTF16Ranges() {
        let smart = UIDataGridSearch.compile("alex")
        #expect(smart.matches(in: "Alex ALEX alex").count == 3)
        let upper = UIDataGridSearch.compile("Alex")
        #expect(upper.matches(in: "Alex ALEX alex").count == 1)
        let explicit = UIDataGridSearch.compile("rg -i -w -F 'a.b'")
        #expect(explicit.matches(in: "A.B aXb xa.b a.bx").count == 1)
        let sensitive = UIDataGridSearch.compile("-s alex")
        #expect(sensitive.matches(in: "Alex alex").count == 1)
        let utf16 = UIDataGridSearch.compile("x").matches(in: "😀x")
        #expect(utf16 == [.init(location: 2, length: 1)])
        let ascii = UIDataGridSearch.compile("-w x")
        #expect(ascii.matches(in: "éxé").count == 1)
    }
    @Test func riskyPatternsQueryAndCellLimitsZeroWidth() {
        for pattern in ["(a+)+", ".*.*.*", "(\\w+\\s?)+"] {
            #expect(!UIDataGridSearch.compile(pattern).error.isEmpty)
        }
        #expect(
            UIDataGridSearch.compile(String(repeating: "😀", count: 101)).error
                == "Search is limited to 200 characters")
        #expect(
            UIDataGridSearch.compile("needle").matches(
                in: String(repeating: "x", count: 500) + "needle"
            ).isEmpty)
        #expect(
            UIDataGridSearch.compile("(?=a)").matches(in: "aa") == [
                .init(location: 0, length: 0), .init(location: 1, length: 0),
            ])
        #expect(!UIDataGridSearch.compile("[").error.isEmpty)
    }
    @Test func debounceRejectsStaleTimeSearchesHiddenColumnsAndInvalidRegexKeepsBase() {
        var o = UIDataGrid.Options()
        o.hiddenColumns = ["company"]
        var g = UIDataGrid(
            columns: columns, rows: Array(UIDataGridFixtures.bigRows.prefix(10)), options: o)
        let initial = g.queryBuildCount
        let typed = g.setSearchDraft("Meridian", at: 1)
        #expect(typed)
        let early = g.advance(to: 1.149)
        #expect(early)
        #expect(g.queryBuildCount == initial)
        let ready = g.advance(to: 1.151)
        #expect(ready)
        #expect(g.projection.rows.count > 0)
        #expect(
            g.projection.rows.allSatisfy {
                g.cellText($0, g.column("company")!).contains("Meridian")
            })
        #expect(g.projection.marks.values.contains { $0["company"] != nil })
        let stale = g.setSearchDraft("broken", at: 0)
        #expect(!stale)
        let nan = g.advance(to: .nan)
        #expect(!nan)
        let invalid = g.setSearchDraft("[", at: 2)
        #expect(invalid)
        _ = g.advance(to: 2.2)
        #expect(!g.projection.searchError.isEmpty)
        #expect(g.projection.rows.count == 10)
    }
    final class BudgetClock: @unchecked Sendable {
        let lock = NSLock()
        var calls = 0
        func next() -> Double {
            lock.lock()
            defer { lock.unlock() }
            calls += 1
            return calls == 1 ? 0 : 0.121
        }
    }
    @Test func deterministicSourceBudgetChecksEveryEightRowsAndRetainsPartialMatches() {
        let clock = BudgetClock()
        var o = UIDataGrid.Options()
        o.searchClock = { clock.next() }
        var g = UIDataGrid(
            columns: [.init(key: "name", label: "Name")],
            rows: (0..<24).map { .init(key: .number(Int64($0)), values: ["name": .text("match")]) },
            options: o)
        _ = g.setSearchDraft("match", at: 0)
        _ = g.advance(to: 0.2)
        #expect(g.projection.rows.count == 8)
        #expect(g.projection.hits == 8)
        #expect(g.projection.truncatedAt == 8)
        #expect(g.projection.searchedRows == 8)
    }
    @Test func serverSearchOnlyMarksWithoutRemovingLoadedRows() {
        var o = UIDataGrid.Options()
        o.server = true
        var g = UIDataGrid(
            columns: [.init(key: "n", label: "Name")],
            rows: [
                .init(key: .number(1), values: ["n": .text("match")]),
                .init(key: .number(2), values: ["n": .text("other")]),
            ], options: o)
        _ = g.setSearchDraft("match", at: 0)
        _ = g.advance(to: 0.2)
        #expect(g.projection.rows.count == 2)
        #expect(g.projection.hits == 1)
        #expect(g.projection.marks.count == 1)
    }
    @Test func escapeClearsImmediatelyAtSameCausalTime() {
        var g = UIDataGridFixtures.basic()
        _ = g.setSearchDraft("Alex", at: 1)
        _ = g.advance(to: 1.2)
        #expect(g.searchQuery == "Alex")
        let cleared = g.clearSearch(at: 1.2)
        #expect(cleared)
        #expect(g.searchDraft.isEmpty)
        #expect(g.searchQuery.isEmpty)
        #expect(g.nextDeadline == nil)
        #expect(g.lastTime == 1.2)
    }

}
