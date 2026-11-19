import Testing
import OneShotUI

struct ListTests {
    @Test func stableIdentityAdditionAndStaleActions() {
        var state = UIListState([.init("a", "One"), .init("a", "Duplicate"), .init("b", "Two")])
        #expect(state.items.count == 2)
        let empty = state.add(" \n ", id: "empty"), duplicate = state.add("Another", id: "a")
        #expect(!empty && !duplicate)
        let added = state.add(" Café 👩🏽‍💻 ", id: "new", at: 1)
        #expect(added && state.items.last?.title == "Café 👩🏽‍💻")
        let toggled = state.toggle("new")
        #expect(toggled && state.items.last?.done == true)
        let removed = state.remove("new", at: 2, position: 68)
        let staleRemoval = state.remove("new", at: 2), staleToggle = state.toggle("new")
        #expect(removed && !staleRemoval && !staleToggle)
        #expect(state.removals.first?.position == 68)
        state.advance(at: 2.16)
        #expect(state.removals.isEmpty)
    }
    @Test func movePreservesItemAndClampsAtBothEdges() {
        var state = UIListState([
            .init("a", "One"), .init("b", "Two", done: true), .init("c", "Three"),
        ])
        let last = state.move("b", to: 100)
        #expect(last && state.items.map(\.id) == ["a", "c", "b"])
        #expect(state.items.last?.done == true)
        let first = state.move("b", to: -100)
        #expect(first && state.items.map(\.id) == ["b", "a", "c"])
        let unchanged = state.move("b", to: 0), unknown = state.move("unknown", to: 0)
        #expect(!unchanged && !unknown)
    }
    @Test func exitRowsNeverDispatchAndReducedMotionIsImmediate() {
        var state = UIListState([.init("a", "One"), .init("b", "Two")])
        state.remove("a", at: 1)
        var list = DrawingList<ControlAction>(width: 320, height: 168)
        UITaskList.draw(
            state, id: "tasks", draft: "", in: Rect(0, 0, 320, 168), at: 1.05, into: &list)
        #expect(!list.hits.contains { $0.value.hasSuffix(".a") })
        #expect(
            list.hits.contains { $0.value == "tasks.toggle.b" && $0.accessibilityRole == .checkbox }
        )
        #expect(UITaskList.errorOffset(at: 1.1, began: 1, reduceMotion: true) == 0)
        #expect(UITaskList.errorOffset(at: 2, began: 1, reduceMotion: false) == 0)
    }
    @Test func scrollingKeepsOnlyFullyVisibleRowsInteractive() {
        let state = UIListState((0..<30).map { .init("\($0)", "Task \($0)") })
        var list = DrawingList<ControlAction>(width: 294, height: 168)
        let layout = UITaskListLayout(in: Rect(0, 0, 294, 168))
        UITaskList.draw(
            state, id: "tasks", draft: "", in: Rect(0, 0, 294, 168),
            scroll: state.scroll(1e6, height: layout.rows.height), at: 1, into: &list)
        let rowHits = list.hits.filter {
            $0.value.hasPrefix("tasks.toggle.") || $0.value.hasPrefix("tasks.remove.")
        }
        #expect(rowHits.allSatisfy { layout.rows.contains($0.rect) })
        #expect(rowHits.contains { $0.value == "tasks.toggle.29" })
    }
}
