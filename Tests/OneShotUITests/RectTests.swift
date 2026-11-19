import Foundation
import Testing
import OneShotUI

struct RectTests {
    @Test func fittingAndClippingRetainUsableGeometryAtNarrowSizes() {
        let viewport = Rect(10, 20, 120, 60)
        let image = viewport.fitting(aspectRatio: 4)
        #expect(image == Rect(10, 35, 120, 30) && viewport.contains(image))
        let cropped = Rect(-20, 30, 70, 100).clipped(to: viewport)
        #expect(cropped == Rect(10, 30, 40, 50))
        #expect(Rect(500, 500, 10, 10).clipped(to: viewport).width == 0)
        #expect(viewport.fitting(aspectRatio: .nan).width == 0)
    }
}
