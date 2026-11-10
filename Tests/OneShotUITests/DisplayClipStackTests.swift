import Testing
import OneShotUI

struct DisplayClipStackTests {
    @Test func nestedClipsIntersectAndRestoreTheirParent() {
        let viewport = Rect(0, 0, 100, 100)
        var stack = DisplayClipStack(viewport: viewport)
        stack.consume(.clip(Rect(10, 20, 80, 90)))
        #expect(stack.current == Rect(10, 20, 80, 80))
        stack.consume(.clipRounded(Rect(50, 0, 100, 60), 8))
        #expect(stack.current == Rect(50, 20, 40, 40))
        stack.consume(.fill(Rect(0, 0, 200, 200), .background))
        #expect(stack.current == Rect(50, 20, 40, 40))
        stack.consume(.unclip)
        #expect(stack.current == Rect(10, 20, 80, 80))
        stack.consume(.unclip)
        stack.consume(.unclip)
        #expect(stack.current == viewport)
    }

    @Test func disjointClipHasNoVisibleArea() {
        var stack = DisplayClipStack(viewport: Rect(0, 0, 100, 100))
        stack.consume(.clip(Rect(150, 150, 20, 20)))
        #expect(stack.current.width == 0)
        #expect(stack.current.height == 0)
        stack.consume(.unclip)
        #expect(stack.current == Rect(0, 0, 100, 100))
    }
}
