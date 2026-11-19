import Foundation
import Testing
import OneShotUI

struct MobileTabBarTests {
    func items(_ count: Int = 3) -> [UIMobileTabBar.Item] {
        [
            .init("a", "Home", icon: .home), .init("b", "Inbox", icon: .inbox, count: count),
            .init("c", "Profile", icon: .system(.person)),
        ]
    }
    func bar(value: String? = nil, action: Bool = true) -> UIMobileTabBar {
        var b = UIMobileTabBar(items: items(), value: value, onAction: action)
        b.advance(at: 0, visible: true, reducedMotion: false)
        b.prepare(width: 300, at: 0)
        b.advance(at: 0.5, visible: true, reducedMotion: false)
        return b
    }
    @Test func uncontrolledDefaultAndControlledRequestsHaveDistinctOwnership() {
        var b = UIMobileTabBar(items: items(), defaultValue: "c")
        b.prepare(width: 300, at: 0)
        #expect(b.value == "c")
        let picked = b.select("b", at: 1)
        let effects = b.takeEffects()
        #expect(picked && b.value == "b" && effects == [.valueChanged("b")])
        var controlled = bar(value: "a")
        let request = controlled.select("c", at: 1)
        let requested = controlled.takeEffects()
        #expect(request && controlled.value == "a" && requested == [.valueChanged("c")])
        controlled.setValue("c", at: 1)
        #expect(controlled.value == "c")
        controlled.setValue("absent", at: 2)
        #expect(
            controlled.selectedIndex == nil
                && controlled.layout(in: Rect(0, 0, 300, 64)).indicator == nil)
        controlled.setValue(nil, at: 3)
        #expect(controlled.value == "a")
    }
    @Test func arbitraryItemsAndOddCenterInsertionUseCallerWidthAndSafeArea() {
        let many = (0..<7).map { UIMobileTabBar.Item("\($0)", "Item \($0)", count: $0) }
        var b = UIMobileTabBar(items: many, onAction: true, safeAreaBottom: 34)
        b.prepare(width: 800, at: 0)
        let g = b.layout(in: Rect(10, 20, 800, 98))
        #expect(
            b.preferredHeight == 98 && g.tabs.count == 7 && g.tabs[3].x == 310 && g.tabs[4].x == 510
        )
        #expect(g.action == Rect(438, 20, 44, 44))
        #expect(
            g.tabs.allSatisfy {
                $0.y == 20 && $0.height == 64
                    && $0.y + $0.height <= g.bounds.y + g.bounds.height - 34
            })
        #expect(b.focusOrder(id: "bar")[4] == "bar.action")
        b.update(items: many, onAction: false, at: 1)
        let noAction = b.layout(in: Rect(10, 20, 800, 98))
        #expect(noAction.action == nil && noAction.tabs.count == 7)
    }
    @Test func indicatorRetargetStartsAtSampledPositionAndBounceOnlyStartsForChange() {
        var b = bar()
        let initial = b.layout(in: Rect(0, 0, 300, 64)).indicator!
        _ = b.select("b", at: 1)
        b.advance(at: 1.1, visible: true, reducedMotion: false)
        let mid = b.layout(in: Rect(0, 0, 300, 64)).indicator!, bounce = b.iconOffset(for: "b")
        #expect(mid.x != initial.x && bounce < 0 && bounce >= (-4))
        _ = b.select("c", at: 1.1)
        let retarget = b.layout(in: Rect(0, 0, 300, 64)).indicator!
        #expect(abs(mid.x - retarget.x) < 1e-9)
        b.advance(at: 1.6, visible: true, reducedMotion: false)
        #expect(!b.isAnimating && b.iconOffset(for: "c") == 0)
        _ = b.select("c", at: 2)
        #expect(!b.isAnimating && b.iconOffset(for: "c") == 0)
    }
    @Test func badgesRetainOldCountDuringExitAndRetargetReappearanceWithoutJump() {
        var b = bar()
        #expect(b.badge(for: "b")?.count == 3 && b.badge(for: "b")?.scale == 1)
        b.update(items: items(0), at: 1)
        b.advance(at: 1.03, visible: true, reducedMotion: false)
        let exiting = b.badge(for: "b")!
        #expect(exiting.exiting && exiting.count == 3 && exiting.scale < 1 && exiting.scale > 0)
        b.update(items: items(9), at: 1.03)
        #expect(
            abs(b.badge(for: "b")!.scale - exiting.scale) < 1e-9 && b.badge(for: "b")?.count == 9)
        b.advance(at: 1.5, visible: true, reducedMotion: false)
        #expect(b.badge(for: "b")?.scale == 1)
        b.update(items: items(0), at: 2)
        b.advance(at: 2.21, visible: true, reducedMotion: false)
        #expect(b.badge(for: "b") == nil && !b.isAnimating)
    }
    @Test func sourceButtonsHaveCurrentPageDescriptionAndOrdinarySequentialStops() {
        var b = bar()
        var list = DrawingList<ControlAction>(width: 400, height: 160)
        b.draw(id: "bar", in: Rect(20, 30, 300, 64), into: &list)
        let buttons = list.hits.filter { $0.acceptsInput }
        #expect(buttons.count == 4 && buttons.allSatisfy { $0.accessibilityRole == .button })
        #expect(
            buttons.first { $0.value == b.tabID("a", id: "bar") }?.accessibilityValueDescription
                == "Current page")
        #expect(
            buttons.first { $0.value == b.tabID("b", id: "bar") }?.accessibilityLabel
                == "Inbox, 3 new")
        let arrow = b.key(target: b.tabID("a", id: "bar"), key: .right, id: "bar", at: 1)
        let enter = b.key(target: b.tabID("b", id: "bar"), key: .enter, id: "bar", at: 1)
        #expect(!arrow && enter && b.value == "b" && b.focusedTarget == nil)
        let focus = b.focusNavigationTarget(b.tabID("b", id: "bar"), id: "bar", at: 1)
        #expect(focus && b.focusedTarget == b.tabID("b", id: "bar"))
    }
    @Test func actionIsTypedAndFiniteWithSampledRotationAndScale() {
        var b = bar()
        let fired = b.activateAction(at: 1)
        b.advance(at: 1.175, visible: true, reducedMotion: false)
        // Global CSS ease-out puts the second half beyond its 0.9 keyframe at
        // the wall-clock midpoint; the three-frame rotation is already 90°.
        #expect(
            fired && abs(b.actionRotation - Double.pi / 2) < 0.0001 && b.actionScale > 0.9
                && b.actionScale < 1 && b.isAnimating)
        let effects = b.takeEffects()
        #expect(effects == [.action])
        b.advance(at: 1.36, visible: true, reducedMotion: false)
        #expect(!b.isAnimating && b.actionScale == 1 && b.nextDeadline == nil)
        b.update(items: items(), onAction: false, at: 2)
        let absent = b.activateAction(at: 2)
        #expect(!absent)
    }
    @Test func reducedHiddenAndDisposedClocksSettleAndInvalidInputsDoNothing() {
        var b = bar()
        _ = b.select("b", at: 1)
        _ = b.activateAction(at: 1)
        b.advance(at: 1.01, visible: true, reducedMotion: true)
        #expect(!b.isAnimating && b.iconOffset(for: "b") == 0)
        b.advance(at: 2, visible: true, reducedMotion: false)
        _ = b.select("c", at: 2)
        b.advance(at: 2.01, visible: false, reducedMotion: false)
        var hidden = DrawingList<ControlAction>(width: 400, height: 150)
        b.draw(id: "bar", in: Rect(0, 10, 300, 64), into: &hidden)
        #expect(hidden.hits.isEmpty && !b.isAnimating)
        b.advance(at: 20, visible: true, reducedMotion: false)
        #expect(!b.isAnimating)
        let stale = b.select("a", at: 1), nan = b.select("a", at: .nan),
            unknown = b.select("missing", at: 21)
        #expect(!stale && !nan && !unknown && b.value == "c")
        b.unmount(at: 21)
        let disposed = b.select("a", at: 22), effects = b.takeEffects()
        #expect(!disposed && effects.isEmpty && !b.isMounted && b.focusOrder(id: "bar").isEmpty)
        var list = DrawingList<ControlAction>(width: 400, height: 150)
        b.draw(id: "bar", in: Rect(0, 0, 300, 64), into: &list)
        #expect(list.commands.isEmpty && list.hits.isEmpty)
    }
    @Test func geometryRevisionStaysStableAcrossTimeAndScrollOrigins() {
        var b = bar()
        let revision = b.layoutRevision
        for i in 1...100 {
            b.prepare(width: 300, at: Double(i))
            _ = b.layout(in: Rect(10, Double(i), 300, 64))
        }
        #expect(b.layoutRevision == revision)
        b.prepare(width: .nan, at: 101)
        #expect(b.layoutRevision == revision)
    }
}
