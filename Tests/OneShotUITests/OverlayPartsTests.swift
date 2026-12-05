import Foundation
import Testing

@testable import OneShotUI

private struct OverlayPanelProbe: UIOverlayPartsContent {
    var mounts = 0, unmounts = 0, count = 0, desiredHeight = 120.0, alert = false
    var composition: UIOverlayParts.Content {
        .init(
            parts: [
                .title(id: "caller.title", text: "Caller title"),
                .description(id: "caller.desc", text: "Caller description"), .custom(id: "caller.increment"),
                .footer(id: "caller.footer"), .close(id: "caller.close"),
            ] + (alert ? [.cancel(id: "caller.cancel"), .action(id: "caller.action")] : []), width: 240, side: .top,
            align: .end, sideOffset: 10, arrow: true)
    }
    mutating func mount() { mounts += 1 }
    mutating func unmount() {
        unmounts += 1
        count = 0
    }
    mutating func measure(width: Double, coarse: Bool) -> Double { desiredHeight }
    mutating func prepare(_ c: UIOverlayParts.Context) -> DrawingList<ControlAction> {
        var list = DrawingList<ControlAction>(width: c.bounds.width, height: c.bounds.height)
        list.commands.append(.image(Rect(12, 12, 32, 32), "caller-image"))
        UIControls.button(
            "Count \(count)", in: Rect(12, 50, 100, 32), action: .choose, value: "caller.increment", into: &list)
        UIControls.button("Close", in: Rect(120, 50, 80, 32), action: .choose, value: "caller.close", into: &list)
        return list
    }
    mutating func activate(_ id: String, at time: Double) -> Bool {
        guard id == "caller.increment" else { return false }
        count += 1
        return true
    }
}
@Suite("Composable overlay owners") struct OverlayPartsTests {
    private typealias Root = UIOverlayParts.Root<OverlayPanelProbe>
    private func root(kind: UIOverlayParts.Kind = .dialog, open: Bool? = nil) -> Root {
        .init(
            id: "caller.root", kind: kind, trigger: .init(id: "caller.trigger", label: "Custom trigger"),
            content: .init(), open: open)
    }
    private func prepare(
        _ root: inout Root, at time: Double = 0, anchor: Rect = Rect(100, 200, 50, 30), available: Bool = true,
        reduced: Bool = true
    ) {
        root.prepare(
            anchor: anchor, viewport: Rect(0, 0, 600, 500), at: time, available: available, reducedMotion: reduced)
    }
    @Test func callerClickCanVetoBeforeAnyDefaultOrLifecycle() {
        var r = root()
        prepare(&r)
        let vetoed = r.activate("caller.trigger", at: 0) { $0.preventDefault() }
        #expect(!vetoed)
        #expect(!r.open && r.content.mounts == 0)
        let opened = r.activate("caller.trigger", at: 0)
        #expect(opened)
        prepare(&r)
        let action = r.activate("caller.increment", at: 0)
        #expect(action)
        #expect(r.content.count == 1 && r.content.mounts == 1)
        let closeVeto = r.activate("caller.close", at: 0) { $0.preventDefault() }
        #expect(!closeVeto && r.open)
        let closed = r.activate("caller.close", at: 0)
        #expect(closed)
        prepare(&r, at: 0.11)
        #expect(!r.mounted && r.content.unmounts == 1)
    }
    @Test func controlledOwnerRequestsChangesUntilOwnerSynchronizes() {
        var r = root(open: false)
        prepare(&r)
        let activated = r.activate("caller.trigger", at: 0)
        #expect(activated)
        #expect(!r.open && !r.mounted)
        let effects = r.takeEffects()
        #expect(effects == [.openChanged(owner: "caller.root", open: true)])
        r.synchronizeOpen(true, at: 0)
        prepare(&r)
        #expect(r.open && r.mounted)
        let closed = r.activate("caller.close", at: 0)
        #expect(closed && r.open)
        r.synchronizeOpen(false, at: 0)
        prepare(&r, at: 0.11)
        #expect(!r.mounted)
    }
    @Test func focusIsAnIntentUntilNativeHostAcknowledgesAndStaleRequestsFail() throws {
        var r = root()
        prepare(&r)
        _ = r.activate("caller.trigger", at: 0)
        prepare(&r)
        let request = try #require(r.pendingFocus)
        #expect(request.id == "caller.increment" && r.actualFocus == nil)
        let accepted = r.acknowledgeFocus(request, focused: "caller.increment")
        #expect(accepted && r.actualFocus == "caller.increment")
        let wrapped = r.key("Tab", focused: "caller.close", at: 0)
        #expect(wrapped)
        let next = try #require(r.pendingFocus)
        #expect(next.id == "caller.increment")
        let old = r.acknowledgeFocus(request, focused: "caller.close")
        #expect(!old)
        let closed = r.activate("caller.close", at: 0)
        #expect(closed)
        let obsolete = r.acknowledgeFocus(next, focused: "caller.increment")
        #expect(!obsolete)
        #expect(r.pendingFocus?.id == "caller.trigger")
    }
    @Test func titleDescriptionRegistrationFollowsCallerContentAndDrawIsPure() throws {
        var r = root()
        prepare(&r)
        _ = r.activate("caller.trigger", at: 0)
        prepare(&r, at: 1)
        #expect(r.panelAccessibility.labelledBy == "caller.title" && r.panelAccessibility.describedBy == "caller.desc")
        var a = DrawingList<ControlAction>(width: 600, height: 500)
        var b = a
        r.draw(into: &a)
        r.draw(into: &b)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(try encoder.encode(a) == encoder.encode(b))
        #expect(a.hits.contains { $0.value == "caller.title" && $0.accessibility.only == true })
        #expect(UIDrawingLayer.inspect(a.commands) != nil)
    }
    @Test func allSidesAlignOffsetsClampAndFlipInFiniteViewport() {
        let viewport = Rect(10, 20, 300, 200)
        for side in [UIFloatingSide.top, .bottom, .left, .right] {
            for align in [UIOverlayParts.Align.start, .center, .end] {
                let fit = UIOverlayParts.Placement(
                    anchor: Rect(270, 180, 20, 20), width: 120, height: 80, viewport: viewport, side: side,
                    align: align, gap: 10)
                #expect(viewport.inset(8).contains(fit.rect))
            }
        }
        let fit = UIOverlayParts.Placement(
            anchor: Rect(100, 25, 40, 20), width: 80, height: 70, viewport: viewport, side: .top, align: .center,
            gap: 10)
        #expect(fit.side == .bottom && fit.rect.y == 55)
    }
    @Test func modalStackAdmitsOnlyTopModalAndItsExplicitDescendants() {
        var stack = UIOverlayParts.Stack()
        stack.synchronize("first", open: true)
        stack.synchronize("second", open: true)
        #expect(stack.activeModal == "second" && !stack.admits("first"))
        #expect(stack.admits("popover", ancestors: ["second"]))
        stack.synchronize("second", open: false)
        #expect(stack.activeModal == "first")
        var r = root()
        prepare(&r)
        _ = r.activate("caller.trigger", at: 0)
        prepare(&r)
        let ignored = r.key("Escape", at: 0, topmost: false)
        #expect(!ignored && r.open)
    }
    @Test func offscreenNonmodalProducesNoPhantomButOpenModalSurvivesCardScrolling() {
        var pop = root(kind: .popover)
        prepare(&pop)
        _ = pop.activate("caller.trigger", at: 0)
        prepare(&pop)
        prepare(&pop, at: 1, anchor: Rect(0, -200, 40, 30))
        #expect(!pop.open && !pop.available)
        var output = DrawingList<ControlAction>(width: 600, height: 500)
        pop.draw(into: &output)
        #expect(output.commands.isEmpty && output.hits.isEmpty)
        var modal = root()
        prepare(&modal)
        _ = modal.activate("caller.trigger", at: 0)
        prepare(&modal, at: 1, anchor: Rect(0, -200, 40, 30))
        #expect(modal.open && modal.available)
    }
    @Test func alertRequestsRejectCompletionsFromPreviousOpenLifetime() throws {
        var r = root(kind: .alertDialog)
        r.updateContent { $0.alert = true }
        prepare(&r)
        _ = r.activate("caller.trigger", at: 0)
        prepare(&r)
        let firstAction = r.activate("caller.action", at: 0)
        #expect(firstAction)
        let effects = r.takeEffects()
        let first = try #require(
            effects.compactMap { effect -> UIAsyncAlertDialog.Request? in
                if case .requestConfirm(_, let request) = effect { return request }
                return nil
            }.first)
        let waiting = r.resolve(first, outcome: .pending, at: 0)
        #expect(waiting && r.busy)
        let failed = r.resolve(first, outcome: .failed("Try again"), at: 0)
        #expect(failed && !r.busy && r.error == "Try again")
        _ = r.activate("caller.cancel", at: 0)
        prepare(&r, at: 0.2)
        _ = r.activate("caller.trigger", at: 0.2)
        prepare(&r, at: 0.2)
        _ = r.activate("caller.action", at: 0.2)
        let obsolete = r.resolve(first, outcome: .completed, at: 0.2)
        #expect(!obsolete && r.open)
    }
    @Test func tooltipRecomputesSideAfterAnchorMovesWhilePopoverKeepsItsOpeningSide() {
        let nearTop = Rect(100, 10, 50, 30)
        let nearBottom = Rect(100, 440, 50, 30)
        var tooltip = root(kind: .tooltip)
        prepare(&tooltip, anchor: nearTop)
        _ = tooltip.activate("caller.trigger", at: 0)
        prepare(&tooltip, anchor: nearTop)
        #expect(tooltip.resolvedSide == .bottom)
        prepare(&tooltip, at: 1, anchor: nearBottom)
        #expect(tooltip.resolvedSide == .top)
        var popover = root(kind: .popover)
        prepare(&popover, anchor: nearTop)
        _ = popover.activate("caller.trigger", at: 0)
        prepare(&popover, anchor: nearTop)
        #expect(popover.resolvedSide == .bottom)
        prepare(&popover, at: 1, anchor: nearBottom)
        #expect(popover.resolvedSide == .bottom)
    }
    @Test func unmountDiscardsQueuedFocusAndUnsentConfirmationEffects() {
        var r = root(kind: .alertDialog)
        r.updateContent { $0.alert = true }
        prepare(&r)
        _ = r.activate("caller.trigger", at: 0)
        prepare(&r)
        #expect(r.pendingFocus != nil)
        let action = r.activate("caller.action", at: 0)
        #expect(action)
        r.unmount(at: 0)
        let obsolete = r.takeEffects()
        #expect(obsolete.isEmpty && r.pendingFocus == nil && !r.mounted && !r.alive)
    }
    @Test func lifecycleRejectsLateInputsAndAnimationSettlesOrStopsWhenHidden() {
        var r = root()
        prepare(&r, reduced: false)
        _ = r.activate("caller.trigger", at: 0)
        prepare(&r, at: 0.1, reduced: false)
        #expect(r.isAnimating)
        prepare(&r, at: 1, reduced: false)
        #expect(!r.isAnimating && r.nextDeadline == nil)
        r.unmount(at: 1)
        let stale = r.activate("caller.trigger", at: 2)
        #expect(!stale && !r.mounted)
    }
    @Test func hiddenOwnerPausesMotionAndTallContentCanScrollWithoutNewWindows() {
        var r = root()
        r.updateContent { $0.desiredHeight = 800 }
        prepare(&r)
        _ = r.activate("caller.trigger", at: 0)
        prepare(&r)
        #expect(r.maximumScroll == 332)
        let scrolled = r.scroll(by: 200)
        #expect(scrolled && r.scrollOffset == 200)
        prepare(&r, at: 0.2, available: false, reduced: false)
        #expect(!r.isAnimating && r.open)
    }
}
