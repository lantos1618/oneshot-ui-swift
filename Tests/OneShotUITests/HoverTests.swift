import Testing
import OneShotUI

struct HoverTests {
    @Test func delaysCancellationAndEscapeSuppression() {
        var tip = UIHoverIntent()
        tip.update(active: true, at: 1)
        tip.advance(at: 1.39)
        #expect(!tip.isOpen)
        tip.update(active: false, at: 1.39)
        tip.advance(at: 2)
        #expect(!tip.isOpen && tip.deadline == nil)
        tip.update(active: true, at: 3)
        tip.advance(at: 3.4)
        #expect(tip.isOpen)
        #expect(tip.opacity(at: 3.4) < 0.001 && tip.opacity(at: 3.52) > 0.999)
        #expect(tip.opacity(at: 3.4, reduceMotion: true) == 1)
        tip.dismiss(at: 3.6)
        tip.update(active: true, at: 5)
        #expect(!tip.isOpen && tip.deadline == nil)
        tip.update(active: false, at: 6)
        tip.update(active: true, at: 7)
        tip.advance(at: 7.41)
        #expect(tip.isOpen)
    }
    @Test func crossingGapPinningAndTouchTimeout() {
        var card = UIHoverIntent(openDelay: 0.3, closeDelay: 0.15)
        card.update(active: true, at: 0)
        card.advance(at: 0.31)
        #expect(card.isOpen)
        card.update(active: false, at: 1)
        card.update(active: true, at: 1.1)
        card.advance(at: 1.2)
        #expect(card.isOpen)
        card.togglePin(at: 2)
        card.update(active: false, at: 3)
        card.advance(at: 5)
        #expect(card.isOpen && card.pinned)
        card.dismiss(at: 6)
        #expect(!card.isOpen && !card.pinned && card.deadline == nil)
        card.tap(at: 8, autoHide: 2.5)
        #expect(card.isOpen)
        card.advance(at: 10.49)
        #expect(card.isOpen)
        card.advance(at: 10.5)
        #expect(!card.isOpen)
    }
    @Test func floatingPanelsFlipAndStayWithinNarrowViewport() {
        let viewport = Rect(0, 44, 390, 516)
        let top = UIFloatingLayout(
            anchor: Rect(360, 50, 20, 30), width: 280, height: 176, viewport: viewport)
        #expect(top.side == .bottom && viewport.inset(8).contains(top.rect))
        let bottom = UIFloatingLayout(
            anchor: Rect(2, 520, 20, 30), width: 280, height: 176, viewport: viewport, side: .bottom
        )
        #expect(bottom.side == .top && viewport.inset(8).contains(bottom.rect))
        let tiny = UIFloatingLayout(
            anchor: Rect(10, 10, 30, 30), width: 280, height: 176, viewport: Rect(0, 0, 100, 100))
        #expect(Rect(0, 0, 100, 100).contains(tiny.rect))
    }
    @Test func tooltipDoesNotCaptureInputAndProfileReusesCallerData() {
        var list = DrawingList<ControlAction>(width: 400, height: 400)
        let layout = UIFloatingLayout(
            anchor: Rect(30, 240, 100, 36), width: 280, height: 176, viewport: Rect(0, 0, 400, 400))
        UITooltip.draw("Useful help", layout: layout, into: &list)
        #expect(list.hits.isEmpty)
        let person = UIHoverProfile(
            name: "Sam", initials: "S", subtitle: "Research", bio: "Testing native UI",
            statistics: "3 projects", actionTitle: "Open profile", online: false)
        UIHoverCard.draw(person, id: "person", layout: layout, into: &list)
        #expect(
            list.hits.contains {
                $0.value == "person.message" && $0.accessibilityLabel == "Open profile"
            })
        #expect(
            list.hits.contains {
                $0.accessibilityRole == .staticText
                    && $0.accessibilityLabel?.contains("Sam. Offline") == true
            })
    }
}
