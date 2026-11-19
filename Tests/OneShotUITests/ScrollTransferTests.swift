import Testing
import OneShotUI

struct ScrollTransferTests {
    @Test func childConsumesOnlyItsAvailableDistance() {
        let down = UIScrollTransfer(delta: 60, offset: 80, maximum: 100)
        #expect(down.offset == 100 && down.remainder == 40)
        let up = UIScrollTransfer(delta: -60, offset: 20, maximum: 100)
        #expect(up.offset == 0 && up.remainder == -40)
        let inside = UIScrollTransfer(delta: 10, offset: 20, maximum: 100)
        #expect(inside.offset == 30 && inside.remainder == 0)
    }
    @Test func emptyAndBoundaryChildrenPassScrollingToTheirParent() {
        #expect(UIScrollTransfer(delta: 40, offset: 0, maximum: -10).remainder == 40)
        #expect(UIScrollTransfer(delta: -40, offset: 0, maximum: 100).remainder == -40)
        #expect(UIScrollTransfer(delta: 40, offset: 100, maximum: 100).remainder == 40)
        #expect(UIScrollTransfer(delta: .nan, offset: 0, maximum: 100).offset == 0)
    }
}
