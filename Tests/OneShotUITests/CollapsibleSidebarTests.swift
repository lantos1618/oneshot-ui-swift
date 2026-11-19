import Foundation
import Testing
@testable import OneShotUI

struct CollapsibleSidebarTests {
    private let entries: [UICollapsibleSidebar.Entry] = [
        .item(.init("home", "Home", icon: .workspace)),
        .item(.init("inbox", "Inbox", icon: .message, count: 4)), .heading("Workspace"),
        .item(.init("settings", "Settings", icon: .settings, badge: "New")),
    ]
    private func prepare(
        _ model: inout UICollapsibleSidebar, width: Double = 700, at time: Double = 0,
        reduced: Bool = true, coarse: Bool = false, visible: Bool = true
    ) {
        model.prepare(
            in: Rect(20, 40, width, 400), viewport: Rect(0, visible ? 0 : 1000, 1000, 800),
            at: time, reducedMotion: reduced, coarse: coarse)
    }
    @Test func firstMeasurementControlsNarrowDefaultsOnlyOnce() {
        var implicit = UICollapsibleSidebar(items: entries)
        prepare(&implicit, width: 439)
        #expect(
            implicit.collapsed && implicit.layout?.sidebar.width == 60
                && implicit.layout?.main.x == 80)
        let effects = implicit.takeEffects()
        #expect(effects == [.collapsedChanged(true)])
        prepare(&implicit, width: 700, at: 1)
        #expect(implicit.collapsed)
        var wide = UICollapsibleSidebar(items: entries)
        prepare(&wide, width: 440)
        prepare(&wide, width: 439, at: 1)
        #expect(!wide.collapsed && wide.layout?.overlay == true)
        var explicit = UICollapsibleSidebar(items: entries, defaultCollapsed: false)
        prepare(&explicit, width: 330)
        #expect(
            !explicit.collapsed && explicit.layout?.overlay == true
                && explicit.layout?.main.width == 270)
    }
    @Test func selectionAndCollapseControlledIntentsStayIndependent() {
        var model = UICollapsibleSidebar(items: entries, value: "home", collapsed: false)
        prepare(&model, width: 330)
        let selected = model.activate("nav.sidebar.item.inbox", at: 1)
        #expect(selected && model.value == "home" && !model.collapsed && model.focusedID == nil)
        let effects = model.takeEffects()
        #expect(
            effects == [
                .selectionChanged("inbox"), .focus("nav.sidebar.item.inbox"),
                .collapsedChanged(true),
            ])
        model.synchronize(value: "inbox", at: 2)
        model.synchronize(collapsed: true, at: 2)
        prepare(&model, width: 330, at: 2.251)
        #expect(model.value == "inbox" && model.collapsed && model.panel?.item?.value == "inbox")
        model.focus("nav.sidebar.item.inbox", at: 3)
        #expect(model.focusedID == "nav.sidebar.item.inbox")
        var uncontrolled = UICollapsibleSidebar(items: entries, defaultCollapsed: false)
        prepare(&uncontrolled, width: 330)
        let picked = uncontrolled.activate("nav.sidebar.item.inbox", at: 1)
        #expect(picked && uncontrolled.value == "inbox" && uncontrolled.collapsed)
    }
    @Test func outsideShieldAndHotkeyRespectVisibilityEditingAndModifiers() {
        var model = UICollapsibleSidebar(items: entries, defaultCollapsed: false)
        prepare(&model, width: 330)
        let outside = model.activate("nav.sidebar.outside", at: 1)
        #expect(outside && model.collapsed)
        let edited = model.key("[", at: 2, isEditing: true),
            composed = model.key("[", at: 2, isComposing: true),
            modified = model.key("[", at: 2, modifiers: .command)
        #expect(!edited && !composed && !modified && model.collapsed)
        let shifted = model.key("[", at: 2.1, modifiers: .shift)
        #expect(shifted && !model.collapsed)
        let alt = model.key("[", at: 2.2, modifiers: .option),
            control = model.key("[", at: 2.2, modifiers: .control)
        #expect(!alt && !control && !model.collapsed)
        let toggled = model.key("[", at: 3)
        #expect(toggled && model.collapsed)
        prepare(&model, width: 330, at: 4, visible: false)
        let hidden = model.key("[", at: 5)
        #expect(!hidden && !model.visible && model.nextDeadline == nil)
        var disabled = UICollapsibleSidebar(items: entries, hotkey: nil)
        prepare(&disabled)
        let ignored = disabled.key("[", at: 1)
        #expect(!ignored)
    }
    @Test func delayedTooltipsUseRealClockAndCancelOnLeaveOrUnavailable() {
        var model = UICollapsibleSidebar(items: entries, defaultCollapsed: true)
        prepare(&model)
        model.hover("nav.sidebar.item.inbox", at: 1)
        #expect(model.tooltip == nil && model.nextDeadline == 1.08)
        prepare(&model, at: 1.079)
        #expect(model.tooltip == nil)
        prepare(&model, at: 1.08)
        #expect(model.tooltip?.text == "Inbox")
        model.hover(nil, at: 1.1)
        #expect(model.tooltip != nil && model.isAnimating && model.nextDeadline != nil)
        prepare(&model, at: 1.201)
        #expect(model.tooltip == nil && model.nextDeadline == nil)
        model.hover("nav.sidebar.toggle", at: 2)
        #expect(model.nextDeadline == 2.3)
        prepare(&model, at: 2.3)
        #expect(model.tooltip?.text == "Expand [")
        prepare(&model, at: 3, coarse: true)
        prepare(&model, at: 3.101, coarse: true)
        #expect(model.tooltip == nil)
        model.focus("nav.sidebar.item.home", at: 4)
        prepare(&model, at: 4.08, coarse: true)
        #expect(model.tooltip?.text == "Home")
        model.prepare(
            in: Rect(20, 40, 700, 400), viewport: Rect(0, 0, 1000, 800), at: 5, available: false)
        #expect(model.tooltip == nil && model.focusedID == nil && model.nextDeadline == nil)
    }
    @Test func hostContentHitsShareMainAndViewportClippingWithoutTouchingPriorHits() throws {
        var model = UICollapsibleSidebar(items: entries)
        prepare(&model)
        let viewport = Rect(0, 0, 500, 300)
        model.prepare(in: Rect(20, 40, 700, 400), viewport: viewport, at: 1, reducedMotion: true)
        var list = DrawingList<ControlAction>(width: 1000, height: 800)
        list.hits.append(ControlRegion(Rect(0, 0, 10, 10), .choose, "prior"))
        model.draw(into: &list) { _, list in
            list.hits.append(
                ControlRegion(
                    Rect(0, 0, 1000, 1000), .choose, "host.partial",
                    accessibilityLabel: "Host partial", accessibilityRole: .button))
            list.hits.append(
                ControlRegion(
                    Rect(0, 0, 50, 30), .choose, "host.hidden", accessibilityLabel: "Hidden",
                    accessibilityRole: .button))
        }
        let partial = try #require(list.hits.first { $0.value == "host.partial" })
        #expect(
            partial.rect == Rect(240, 40, 260, 260) && list.hits.first?.value == "prior"
                && list.hits.first?.rect == Rect(0, 0, 10, 10))
        #expect(!list.hits.contains { $0.value == "host.hidden" })
        let picked = model.activate("nav.sidebar.item.inbox", at: 2)
        #expect(picked)
        var exiting = DrawingList<ControlAction>(width: 1000, height: 800)
        model.draw(into: &exiting) { _, list in
            list.hits.append(ControlRegion(Rect(240, 50, 50, 30), .choose, "host.exiting"))
        }
        #expect(!exiting.hits.contains { $0.value == "host.exiting" })
    }
    @Test func tooltipEntranceRetainedExitReversalAndScrollFlipUseFiniteHostTime() throws {
        var model = UICollapsibleSidebar(items: entries, defaultCollapsed: true)
        prepare(&model, reduced: false)
        model.hover("nav.sidebar.item.inbox", at: 1)
        prepare(&model, at: 1.08, reduced: false)
        let start = try #require(model.tooltip)
        #expect(
            start.opacity == 0 && start.offsetX == -4 && start.offsetY == 0 && model.isAnimating)
        prepare(&model, at: 1.14, reduced: false)
        let middle = try #require(model.tooltip)
        #expect(
            middle.opacity > 0 && middle.opacity < 1 && middle.offsetX > -4 && middle.offsetX < 0)
        model.hover(nil, at: 1.14)
        let leaving = try #require(model.tooltip)
        #expect(leaving.opacity == middle.opacity && leaving.offsetX == middle.offsetX)
        model.hover("nav.sidebar.item.inbox", at: 1.15)
        prepare(&model, at: 1.23, reduced: false)
        let reversed = try #require(model.tooltip)
        #expect(reversed.opacity > 0 && reversed.opacity < middle.opacity && model.isAnimating)
        prepare(&model, at: 1.351, reduced: false)
        #expect(model.tooltip?.opacity == 1 && model.tooltip?.offsetX == 0 && !model.isAnimating)
        model.prepare(
            in: Rect(930, 40, 700, 400), viewport: Rect(0, 0, 1000, 800), at: 2,
            reducedMotion: false)
        #expect(model.tooltip?.side == .left)
        model.prepare(
            in: Rect(930, 40, 700, 400), viewport: Rect(0, 0, 1000, 800), at: 2.121,
            reducedMotion: false)
        let flipped = try #require(model.tooltip)
        #expect(
            flipped.bounds.x + flipped.bounds.width <= 940 && flipped.opacity == 1
                && flipped.offsetX == 0 && !model.isAnimating)
        model.hover(nil, at: 3)
        #expect(model.tooltip != nil && model.isAnimating)
        model.prepare(
            in: Rect(930, 40, 700, 400), viewport: Rect(0, 0, 1000, 800), at: 3.121,
            reducedMotion: false)
        #expect(model.tooltip == nil && !model.isAnimating && model.nextDeadline == nil)
    }
    @Test func reducedTooltipUsesAlphaOnlyAndDrawDoesNotAdvanceIt() throws {
        var model = UICollapsibleSidebar(items: entries, defaultCollapsed: true)
        prepare(&model)
        model.focus("nav.sidebar.item.home", at: 1)
        prepare(&model, at: 1.08)
        #expect(
            model.tooltip?.opacity == 0 && model.tooltip?.offsetX == 0
                && model.tooltip?.offsetY == 0)
        prepare(&model, at: 1.155)
        let before = try #require(model.tooltip), deadline = model.nextDeadline
        var list = DrawingList<ControlAction>(width: 1000, height: 800)
        model.drawOverlays(into: &list)
        model.drawOverlays(into: &list)
        #expect(
            model.tooltip == before && model.nextDeadline == deadline && before.opacity > 0
                && before.opacity < 1)
        prepare(&model, at: 1.231)
        model.focus(nil, at: 2)
        #expect(model.tooltip?.opacity == 1 && model.isAnimating)
        prepare(&model, at: 2.101)
        #expect(model.tooltip == nil && !model.isAnimating && model.nextDeadline == nil)
    }
    @Test func finiteMotionWaitsForOldPanelThenEntersNewPanel() throws {
        var model = UICollapsibleSidebar(items: entries)
        prepare(&model, reduced: false)
        let select = model.activate("nav.sidebar.item.inbox", at: 1)
        #expect(select && model.panelPhase == .exiting && model.panel?.item?.value == "home")
        prepare(&model, at: 1.04, reduced: false)
        #expect(model.panel?.item?.value == "home" && (model.panel?.opacity ?? 1) < 1)
        prepare(&model, at: 1.081, reduced: false)
        #expect(model.panel?.item?.value == "inbox" && model.panelPhase == .entering)
        prepare(&model, at: 1.301, reduced: false)
        #expect(model.panelPhase == .stable && model.panel?.opacity == 1)
        let toggle = model.activate("nav.sidebar.toggle", at: 2)
        #expect(toggle)
        prepare(&model, at: 2.151, reduced: false)
        let geometry = try #require(model.layout)
        #expect(geometry.labelOpacity == 0 && geometry.sidebar.width != 60 && model.isAnimating)
        prepare(&model, at: 2.401, reduced: false)
        #expect(
            model.layout?.sidebar.width == 60 && !model.isAnimating && model.nextDeadline == nil)
        let open = model.key("[", at: 3)
        #expect(open)
        prepare(&model, at: 3.01, reduced: true)
        #expect(model.layout?.sidebar.width == 220 && !model.isAnimating)
    }
    @Test func reducedPanelFadesKeepWaitOrderWithoutSpatialMotionAndHiddenWorkStops() {
        var model = UICollapsibleSidebar(items: entries)
        prepare(&model)
        let selected = model.activate("nav.sidebar.item.inbox", at: 1)
        #expect(selected && model.panelPhase == .exiting && model.isAnimating)
        prepare(&model, at: 1.05)
        #expect(model.panel?.item?.value == "home" && model.panel?.offsetY == 0)
        prepare(&model, at: 1.101)
        #expect(
            model.panel?.item?.value == "inbox" && model.panelPhase == .entering
                && model.panel?.offsetY == 0)
        prepare(&model, at: 1.251)
        #expect(!model.isAnimating && model.nextDeadline == nil)
        let next = model.activate("nav.sidebar.item.settings", at: 2)
        #expect(next)
        prepare(&model, at: 2.01, visible: false)
        #expect(
            model.panel?.item?.value == "settings" && !model.isAnimating
                && model.nextDeadline == nil)
    }
    @Test func missingSelectionFallsBackOnlyForMainContentAndEmptyInputIsSafe() {
        var model = UICollapsibleSidebar(items: entries, defaultValue: "missing")
        prepare(&model)
        #expect(
            model.value == "missing" && model.current?.value == "home"
                && model.panel?.item?.value == "home")
        let unknown = model.activate("nav.sidebar.item.missing", at: 1)
        #expect(!unknown)
        var empty = UICollapsibleSidebar(items: [])
        prepare(&empty)
        #expect(
            empty.current == nil && empty.panel?.item == nil && empty.layout?.rows.isEmpty == true)
        empty.synchronize(items: entries, at: 1)
        prepare(&empty, at: 1.251)
        #expect(
            empty.current?.value == "home" && empty.value == nil
                && empty.panel?.item?.value == "home")
    }
    @Test func portableChromeAndHostContentCarryAccessibilityAndCoarseGeometry() throws {
        var model = UICollapsibleSidebar(
            items: entries, title: "Northwind", user: .init("Alex Lee", detail: "Pro plan"))
        prepare(&model, coarse: true)
        var list = DrawingList<ControlAction>(width: 1000, height: 800)
        model.draw(into: &list) { panel, list in
            list.text(
                "Host: " + (panel.item?.label ?? ""), panel.bounds.x, panel.bounds.y,
                panel.bounds.width)
        }
        let nav = try #require(list.hits.first { $0.value == "nav.sidebar.navigation" }),
            toggle = try #require(list.hits.first { $0.value == "nav.sidebar.toggle" })
        #expect(
            nav.accessibilityLabel == "Northwind navigation" && nav.accessibilityOnly == true
                && toggle.accessibilityExpanded == true)
        #expect(
            list.hits.filter { $0.value.hasPrefix("nav.sidebar.item.") }.allSatisfy {
                $0.rect.height == 36 && $0.accessibilityRole == .button
            })
        #expect(
            list.hits.first { $0.value == "nav.sidebar.item.home" }?.accessibilityValueDescription
                == "Current page")
        #expect(
            list.hits.first { $0.value == "nav.sidebar.item.inbox" }?.accessibilityValueDescription
                == "4 unread")
        let good = model.layout
        model.prepare(in: Rect(0, 0, .nan, 400), viewport: Rect(0, 0, 1000, 800), at: 1)
        #expect(model.layout == good)
        model.unmount(at: 2)
        let rejected = model.activate("nav.sidebar.toggle", at: 3)
        #expect(!rejected && model.layout == nil && model.nextDeadline == nil && !model.isAnimating)
    }
}
