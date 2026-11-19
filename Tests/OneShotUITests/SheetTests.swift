import Testing
import OneShotUI

struct SheetTests {
    @Test func readingDirectionAndResponsiveEdgesMatchReference() {
        let viewport = Rect(0, 44, 920, 736)
        #expect(UISheetLayout(in: viewport, side: .end).panel == Rect(540, 44, 380, 736))
        #expect(UISheetLayout(in: viewport, side: .end, rightToLeft: true).edge == .left)
        #expect(UISheetLayout(in: viewport, side: .left, rightToLeft: true).edge == .left)
        #expect(UISheetLayout(in: Rect(0, 0, 639, 560)).edge == .bottom)
        #expect(UISheetLayout(in: Rect(0, 0, 640, 560)).edge == .right)
        #expect(UISheetLayout(in: Rect(0, 0, 390, 560), responsive: false).edge == .right)
        let narrow = UISheetLayout(in: Rect(0, 0, 390, 300), contentHeight: 500)
        #expect(narrow.panel.height == 255 && narrow.panel.y == 45)
    }
    @Test func transitionAndDragAreBounded() {
        let area = Rect(0, 0, 900, 700)
        #expect(UISheetLayout(in: area, side: .left, progress: 0).panel.x == -380)
        #expect(UISheetLayout(in: area, side: .right, progress: 0).panel.x == 900)
        #expect(UISheetLayout(in: area, side: .bottom, progress: 0).panel.y == 700)
        #expect(UISheetLayout(in: area, side: .bottom, drag: 42).panel.y == 362)
        #expect(!UISheetLayout.dismissesDrag(distance: 90, velocity: 500))
        #expect(UISheetLayout.dismissesDrag(distance: 91, velocity: 0))
        #expect(UISheetLayout.dismissesDrag(distance: 1, velocity: 501))
    }
    @Test func modalTargetsReplaceBackgroundAndNeverEscapeViewport() {
        let viewport = Rect(0, 0, 390, 560),
            layout = UISheetLayout(in: Rect(0, 0, 390, 560), progress: 0.2)
        var list = DrawingList<ControlAction>(width: 390, height: 560)
        UIControls.button(
            "Background", in: Rect(0, 0, 100, 40), action: .activate, value: "background",
            into: &list)
        UISheet.draw(
            "Settings", description: "Local preferences", id: "sheet", layout: layout,
            viewport: viewport, progress: 0.2, into: &list
        ) { layout, list in
            UIControls.checkbox(
                "Autosave", checked: true, in: layout.body, value: "autosave", into: &list)
        }
        #expect(!list.hits.contains { $0.value == "background" })
        #expect(list.hits.allSatisfy { viewport.contains($0.rect) })
        UISheet.draw(
            "Settings", description: "", id: "sheet", layout: layout, viewport: viewport,
            progress: 0.2, interactive: false, into: &list
        ) { _, _ in }
        #expect(list.hits.isEmpty)
    }
}
