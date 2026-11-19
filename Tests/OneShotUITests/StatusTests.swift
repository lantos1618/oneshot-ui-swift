import Testing
import Foundation
import OneShotUI

struct StatusTests {
    @Test func badgeSizesUseMeasuredUnicodeLabelsAndStaticSemantics() {
        var list = DrawingList<ControlAction>(width: 320, height: 80)
        let small = UIBadge.draw(
            "Ready", tone: .success, size: .small, dot: true, id: "ready", in: Rect(0, 0, 180, 18),
            into: &list)
        let large = UIBadge.draw(
            "準備完了", tone: .accent, id: "unicode", in: Rect(0, 30, 180, 20), into: &list)
        #expect(small.height == 18 && large.height == 20)
        #expect(
            UIBadge.width("Ready for a much longer task", size: .small, dot: true) > small.width)
        #expect(large.width > 20 && large.width < 180)
        #expect(list.hits.map(\.value) == ["ready", "unicode"])
        #expect(list.hits.map(\.accessibilityLabel) == ["Ready", "準備完了"])
        #expect(list.hits.allSatisfy { $0.accessibilityRole == .staticText && $0.rect.width > 0 })
    }
    @Test func deltaRespectsMeaningLocaleAndRejectsNonFiniteValues() {
        #expect(UIDeltaBadge(3.2).isGood && !UIDeltaBadge(3.2, lowerIsBetter: true).isGood)
        #expect(UIDeltaBadge(-3.2, lowerIsBetter: true).isGood)
        #expect(UIDeltaBadge(3.2).label(locale: Locale(identifier: "de_DE")) == "▲ 3,2%")
        #expect(UIDeltaBadge(.infinity).label() == nil && UIDeltaBadge(.nan).label() == nil)
        var list = DrawingList<ControlAction>(width: 100, height: 20)
        UIDeltaBadge(-2.4).draw(id: "delta", in: Rect(0, 0, 100, 20), into: &list)
        #expect(list.hits.first?.accessibilityLabel?.hasSuffix(", worse") == true)
    }
    @Test func bannerWrapsAndDismissalImmediatelyRemovesTargets() {
        let text = "Explore the new controls, try their motion, and share feedback."
        let narrow = UIBannerLayout(text, in: Rect(0, 0, 294, 0)),
            wide = UIBannerLayout(text, in: Rect(0, 0, 800, 0))
        #expect(narrow.bounds.height > wide.bounds.height)
        #expect(narrow.bounds.contains(narrow.message) && narrow.bounds.contains(narrow.close))
        #expect(narrow.visibleHeight(0) == 0 && narrow.visibleHeight(1) == narrow.bounds.height)
        var list = DrawingList<ControlAction>(width: 294, height: 150)
        let height = UIBanner.draw(
            text, id: "banner", open: false, in: Rect(0, 0, 294, 0), progress: 0.5, into: &list)
        #expect(height == narrow.bounds.height / 2 && list.hits.isEmpty)
        var hidden = DrawingList<ControlAction>(width: 294, height: 150)
        let zero = UIBanner.draw(
            text, id: "banner", open: false, in: Rect(0, 0, 294, 0), into: &hidden)
        #expect(zero == 0 && hidden.commands.isEmpty && hidden.hits.isEmpty)
    }
    @Test func bannerOptionalBadgeAndFiniteInterruptedMotion() {
        let layout = UIBannerLayout("Ready", badge: nil, in: Rect(0, 0, 300, 0))
        #expect(layout.badge == nil && layout.message.x == 12)
        var spring = ControlSpring(1, style: UIBanner.motionStyle)
        spring.retarget(0, at: 0)
        spring.advance(to: 0.08)
        let middle = spring.value
        spring.retarget(1, at: 0.08)
        #expect(spring.value == middle)
        spring.advance(to: 2)
        #expect(!spring.isAnimating && spring.value == 1)
        spring.retarget(0, at: 2, reducedMotion: true)
        #expect(spring.value == 0 && !spring.isAnimating)
    }
}
