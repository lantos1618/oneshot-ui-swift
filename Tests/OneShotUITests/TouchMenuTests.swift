import Testing
import OneShotUI

struct TouchMenuTests {
    @Test func touchRowsRemainReachableWhenScrolled() {
        let items = (0..<20).map { UIMenuItem("row-\($0)", "Row \($0)") }
        let view = Rect(0, 0, 320, 260)
        let top = UIMenuPanelLayout(
            items: items, selected: -1, at: .init(280, 20, 0, 0), viewport: view,
            minimumRowHeight: 44, scrollOffset: 0)
        let bottom = UIMenuPanelLayout(
            items: items, selected: -1, at: .init(280, 20, 0, 0), viewport: view,
            minimumRowHeight: 44, scrollOffset: 10000)
        #expect(top.rows.allSatisfy { $0.height == 44 })
        #expect(bottom.rows.last!.y + 44 <= bottom.rect.y + bottom.rect.height - 3)
        let desktop = UIMenuPanelLayout(
            items: items, selected: 0, at: .init(0, 0, 0, 0), viewport: view)
        #expect(desktop.rows[0].height == 32)
    }
}
