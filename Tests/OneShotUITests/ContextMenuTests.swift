import Testing
import OneShotUI

struct ContextMenuTests {
    let items: [UIMenuItem] = [
        .init("label", "Document", kind: .label), .init("open", "Open details"),
        .init("disabled", "Unavailable", enabled: false),
        .init("rule", "", kind: .separator),
        .init("preview", "Show preview", kind: .checkbox(true)),
        .init(
            "sort", "Sort by",
            children: [
                .init("name", "Name", kind: .radio(group: "sort", selected: true)),
                .init("date", "Date", kind: .radio(group: "sort", selected: false)),
            ]),
    ]
    @Test func navigationSkipsDisabledRowsAndTypeaheadCycles() {
        var menu = UIMenuState(items)
        #expect(menu.selection == [1])
        menu.move(1)
        #expect(menu.selection == [4])
        menu.move(-1)
        #expect(menu.selection == [1])
        menu.move(-1)
        #expect(menu.selection == [5])
        menu.type("s", at: 1)
        #expect(menu.selection == [4])
        menu.type("s", at: 1.1)
        #expect(menu.selection == [5])
        menu.type("o", at: 3)
        #expect(menu.selection == [1])
    }
    @Test func selectionMaintainsCheckboxRadioAndSubmenuContracts() {
        var menu = UIMenuState(items)
        menu.highlight(4, level: 0)
        let toggle = menu.activate()
        #expect(
            toggle?.id == "preview" && toggle?.closesMenu == false && menu.items[4].checked == false
        )
        menu.highlight(5, level: 0)
        #expect(menu.openSubmenu() && menu.selection == [5, 0])
        menu.move(1)
        let radio = menu.activate()
        #expect(radio?.id == "date" && radio?.closesMenu == false)
        #expect(menu.items[5].children.map(\.checked) == [false, true])
        #expect(menu.closeSubmenu() && menu.selection == [5])
        menu.highlight(1, level: 0)
        #expect(menu.activate()?.closesMenu == true)
    }
    @Test func panelsFlipOverlapAndRevealLongLists() {
        let area = Rect(0, 0, 390, 300)
        let root = UIMenuPanelLayout(
            items: items, selected: 1, at: Rect(380, 290, 0, 0), viewport: area)
        #expect(area.inset(8).contains(root.rect))
        let child = UIMenuPanelLayout(
            items: items, selected: 1, at: root.rows[5], viewport: area, submenu: true)
        #expect(area.inset(8).contains(child.rect))
        let many = (0..<100).map { UIMenuItem("\($0)", "Row \($0)") }
        let long = UIMenuPanelLayout(
            items: many, selected: 99, at: Rect(10, 10, 0, 0), viewport: area)
        #expect(long.rect.contains(long.rows[99]) && long.rect.height <= 284)
    }
    @Test func disabledRowsHaveNoDispatchTargetsAndChecksExposeState() {
        var list = DrawingList<ControlAction>(width: 300, height: 300)
        let layout = UIMenuPanelLayout(
            items: items, selected: 1, at: Rect(8, 8, 0, 0), viewport: Rect(0, 0, 300, 300))
        UIContextMenu.draw(items, selected: 1, layout: layout, into: &list)
        #expect(list.hits.count == 3 && !list.hits.contains { $0.value == "menu.2" })
        #expect(list.hits.first { $0.value == "menu.4" }?.accessibilityChecked == true)
        #expect(list.hits.allSatisfy { $0.accessibilityRole == .menuItem })
    }
}
