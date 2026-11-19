import Testing
import OneShotUI

struct NavigationTests {
    @Test func pageTokensClampAndHandleLargeTotalsWithoutIteration() {
        #expect(UIPagination(page: 5, total: 20).tokens == [1, nil, 4, 5, 6, nil, 20])
        #expect(UIPagination(page: 0, total: 0).tokens == [1])
        #expect(UIPagination(page: 1, total: 20).tokens == [1, 2, nil, 20])
        #expect(
            UIPagination(page: Int.max, total: Int.max).tokens == [1, nil, Int.max - 1, Int.max])
    }
    @Test func paginationHasBoundedTargetsAndOnlyCurrentSelection() {
        var list = DrawingList<ControlAction>(width: 294, height: 60)
        UIPagination(page: 1, total: 20).draw(id: "pages", in: Rect(0, 0, 294, 32), into: &list)
        #expect(!list.hits.contains { $0.value == "pages.previous" })
        #expect(list.hits.filter { $0.accessibilityChecked == true }.map(\.value) == ["pages.1"])
        #expect(list.hits.allSatisfy { Rect(0, 0, 294, 32).contains($0.rect) })
    }
    @Test func breadcrumbsWrapAndCurrentLocationIsStatic() {
        var list = DrawingList<ControlAction>(width: 180, height: 100)
        UIBreadcrumbs.draw(
            [
                .init("root", "Workspace"), .init("project", "Project"),
                .init("doc", "Planning notes"),
            ], id: "path", in: Rect(0, 0, 180, 96), into: &list)
        #expect(list.hits.count == 3 && list.hits.last?.accessibilityRole == .staticText)
        #expect(list.hits.allSatisfy { Rect(0, 0, 180, 96).contains($0.rect) })
    }
    @Test func wizardBackFinishAndRestartMatchTheReference() {
        var state = UIWizardState([
            .init("Details", "One"), .init("Review", "Two"), .init("Done", "Three"),
        ])
        state.back()
        #expect(state.current == 0)
        state.next(at: 1)
        #expect(state.current == 1 && state.previous == 0)
        state.back(at: 2)
        #expect(state.current == 0 && state.direction == -1)
        state.next()
        state.next()
        #expect(state.last)
        state.back()
        #expect(state.last)
        state.next()
        #expect(state.current == 0 && state.revision == 5)
        var list = DrawingList<ControlAction>(width: 294, height: 160)
        UIWizard.draw(
            state, id: "wizard", in: Rect(0, 0, 294, 160), reduceMotion: true, into: &list)
        #expect(
            list.hits.filter { $0.accessibilityRole != .staticText }.map(\.value) == ["wizard.next"]
        )
    }
}
