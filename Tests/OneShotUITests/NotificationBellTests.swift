import Foundation
import Testing
import OneShotUI

struct NotificationBellTests {
    let viewport = Rect(0, 0, 600, 800), anchor = Rect(260, 40, 32, 32)
    func notes(_ count: Int = 3) -> [UINotificationBell.Item] {
        (0..<count).map {
            .init(id: "n\($0)", title: "Notification \($0)", body: "Description", time: "now")
        }
    }
    func bell(maximum: Int = 5) -> UINotificationBell {
        var b = UINotificationBell(items: notes(), maximum: maximum)
        b.advance(at: 0)
        b.preparePopup(anchor: anchor, viewport: viewport)
        return b
    }
    func apply(_ b: inout UINotificationBell, at now: Double) -> [UINotificationBell.Effect] {
        let effects = b.takeEffects()
        for effect in effects {
            if case .itemsChanged(let items) = effect { b.synchronize(items: items, at: now) }
        }
        return effects
    }
    @Test func CountUsesAllItemsWhileMaximumOnlyLimitsShownRows() {
        let b = bell(maximum: 1)
        #expect(b.unread == 3 && b.shown.map(\.id) == ["n0"])
        var list = DrawingList<ControlAction>(width: 600, height: 800)
        b.drawTrigger(id: "bell", in: anchor, into: &list)
        #expect(list.hits.first?.accessibilityLabel == "Notifications, 3 unread")
        #expect(
            list.hits.first?.accessibilityControlsID == "bell.panel"
                && list.hits.first?.accessibilityExpanded == false)
    }
    @Test func OpenFocusesFirstEnabledControlAndTabHasNoTrapOrCloseBehavior() {
        var b = bell()
        let opened = b.activate("bell.trigger", id: "bell", at: 0)
        b.preparePopup(anchor: anchor, viewport: viewport)
        let effects = b.takeEffects()
        #expect(
            opened && b.isOpen && b.mounted
                && effects.contains {
                    if case .focus("bell.all") = $0 { return true }
                    return false
                })
        #expect(
            b.focusOrder(id: "bell") == [
                "bell.trigger", "bell.all", "bell.item.n0", "bell.item.n1", "bell.item.n2",
            ])
        let tab = b.key(.tab, from: "bell.item.n2", id: "bell", at: 0)
        #expect(!tab && b.isOpen)
        let escape = b.key(.escape, from: "bell.item.n2", id: "bell", at: 0.1)
        let closed = b.takeEffects()
        #expect(
            escape && !b.isOpen
                && closed.contains {
                    if case .focus("bell.trigger") = $0 { return true }
                    return false
                })
        b.advance(at: 0.3)
        #expect(!b.mounted && b.isAnimating && b.badgeProgress > 0)
        // The source's initial badge appearance lasts400ms independently of
        // the panel's120ms close. Closing the popup does not cancel that badge.
        b.advance(at: 0.41)
        #expect(!b.mounted && !b.isAnimating)
    }
    @Test func SelectionIsControlledAndDoesNotDismissPopover() {
        var b = bell()
        b.setOpen(true, id: "bell", at: 0)
        _ = b.takeEffects()
        let picked = b.activate("bell.item.n1", id: "bell", at: 0.5)
        #expect(picked && !b.items[1].read && b.isOpen)
        let changes = apply(&b, at: 0.5)
        #expect(changes.count == 1 && b.items[1].read && b.unread == 2 && b.isOpen)
        let bad = b.activate("bell.item.stale", id: "bell", at: 0.5)
        #expect(!bad)
    }
    @Test func MarkAllClearsEveryItemAndDotsCascadeInSixtyMillisecondOrder() {
        var b = bell()
        b.setOpen(true, id: "bell", at: 0)
        b.advance(at: 0.5)
        _ = b.takeEffects()
        let all = b.activate("bell.all", id: "bell", at: 0.5)
        _ = apply(&b, at: 0.5)
        b.advance(at: 0.53)
        #expect(all && b.unread == 0 && b.items.allSatisfy(\.read) && b.isOpen)
        #expect(
            b.dotScale(for: "n0")! < 1 && b.dotScale(for: "n1") == 1 && b.dotScale(for: "n2") == 1)
        b.advance(at: 1)
        #expect(!b.isAnimating && b.nextDeadline == nil)
        let disabled = b.activate("bell.all", id: "bell", at: 1)
        #expect(!disabled)
    }
    @Test func UnreadIncreaseShakesForFiveHundredMsAndDigitsRollForSixHundred() {
        var b = bell()
        b.synchronize(items: notes(4), at: 0)
        b.advance(at: 0.2)
        #expect(b.bellRotation != 0 && b.numberProgress > 0 && b.numberProgress < 1)
        b.advance(at: 0.51)
        #expect(b.bellRotation == 0 && b.numberProgress < 1 && b.isAnimating)
        b.advance(at: 0.61)
        #expect(b.numberProgress == 1 && !b.isAnimating && b.displayedDigits == [4])
        b.synchronize(items: notes(2), at: 0.61)
        #expect(b.bellRotation == 0)
    }
    @Test func InterruptedDigitChangesStartAtCurrentFractionAndNewColumnsSnap() {
        var b = bell()
        b.synchronize(items: notes(8), at: 0)
        b.advance(at: 0.15)
        let current = b.displayedDigits
        b.synchronize(items: notes(5), at: 0.15)
        #expect(b.displayedDigits == current)
        b.advance(at: 0.75)
        #expect(b.displayedDigits == [5])
        b.synchronize(items: notes(12), at: 0.75)
        #expect(
            b.displayedDigits.count == 2 && b.displayedDigits[0] == 1 && b.displayedDigits[1] == 5)
    }
    @Test func ReducedKeepsFinitePanelFadeButSnapsDigitsShakeAndReadDots() {
        var b = bell()
        b.advance(at: 0, reducedMotion: true)
        b.setOpen(true, id: "bell", at: 0)
        b.advance(at: 0.075, reducedMotion: true)
        #expect(
            abs(b.panelOpacity - 0.5) < 1e-8 && b.panelScale == 1 && b.panelOffsetY == 0
                && b.isAnimating)
        b.advance(at: 0.2, reducedMotion: true)
        let picked = b.activate("bell.item.n1", id: "bell", at: 0.2)
        _ = apply(&b, at: 0.2)
        #expect(
            picked && b.dotScale(for: "n1") == 0 && b.displayedDigits == [2] && b.bellRotation == 0)
        b.setOpen(false, id: "bell", at: 0.2)
        b.advance(at: 0.25, reducedMotion: true)
        #expect(abs(b.panelOpacity - 0.5) < 1e-8 && b.mounted)
        b.advance(at: 0.31, reducedMotion: true)
        #expect(!b.mounted && !b.isAnimating)
    }
    @Test func HiddenSettlesFiniteEffectsAndCannotReplayOnReturn() {
        var b = bell()
        b.synchronize(items: notes(4), at: 0)
        b.setOpen(true, id: "bell", at: 0)
        b.advance(at: 0.1, visible: false)
        #expect(!b.isAnimating && b.nextDeadline == nil && b.bellRotation == 0)
        b.advance(at: 100, visible: true)
        #expect(!b.isAnimating && b.numberProgress == 1 && b.panelOpacity == 1)
        let unknown = b.activate("other.trigger", id: "bell", at: 100)
        #expect(!unknown)
    }
    @Test func ControlledRemovalShrinksOldRowWithoutStaleActivationAndEmptyIsImmediate() {
        var b = bell()
        b.setOpen(true, id: "bell", at: 0)
        b.advance(at: 0.5)
        b.preparePopup(anchor: anchor, viewport: viewport)
        let old = b.rows.first!.bounds.height
        b.synchronize(items: Array(b.items.dropFirst()), at: 0.5)
        b.advance(at: 0.575)
        b.preparePopup(anchor: anchor, viewport: viewport)
        let exiting = b.rows.first { $0.id == "n0" }!.bounds
        #expect(exiting.height > 0 && exiting.height < old)
        let stale = b.activate("bell.item.n0", id: "bell", at: 0.575)
        #expect(!stale)
        b.advance(at: 0.7)
        b.preparePopup(anchor: anchor, viewport: viewport)
        #expect(b.rows.count == 2)
        b.synchronize(items: [], at: 0.7)
        b.preparePopup(anchor: anchor, viewport: viewport)
        #expect(b.rows.isEmpty && b.unread == 0 && b.isOpen)
    }
    @Test func NarrowPanelWrapsRichTitlesAndLocksPlacementAcrossReadChanges() {
        var b = UINotificationBell(items: [
            .init(
                id: "rich",
                title: [
                    StyledTextRun("Bea Kim ", .text, style: TextStyle(bold: true)),
                    StyledTextRun("shared a very long project name 🧑🏽‍💻", .text),
                ], time: "Yesterday")
        ])
        b.advance(at: 0)
        b.setOpen(true, id: "bell", at: 0)
        let small = Rect(0, 0, 240, 500), bottom = Rect(190, 450, 32, 32)
        b.preparePopup(anchor: bottom, viewport: small)
        let panel = b.popup!, text = b.rows[0].title.flatMap { $0 }.map(\.text).joined()
        #expect(
            panel.width == 208 && panel.x == 16 && panel.y < bottom.y && b.rows[0].title.count > 1)
        #expect(
            text == b.items[0].plainTitle
                && b.rows[0].title.flatMap { $0 }.first?.style?.bold == true)
        b.synchronize(items: [], at: 0.1)
        b.preparePopup(anchor: bottom, viewport: small)
        #expect(b.popup!.y < bottom.y)
    }
    @Test func DrawHasGlobalBackdropAndNoDisabledOrExitingKeyboardTargets() {
        var b = bell()
        b.setOpen(true, id: "bell", at: 0)
        b.advance(at: 1)
        let all = b.activate("bell.all", id: "bell", at: 1)
        _ = apply(&b, at: 1)
        b.advance(at: 2)
        b.preparePopup(anchor: anchor, viewport: viewport)
        var list = DrawingList<ControlAction>(width: 600, height: 800)
        b.drawPopup(id: "bell", viewport: viewport, into: &list)
        #expect(
            all
                && list.commands.contains {
                    if case .backdrop = $0 { return true }
                    return false
                })
        #expect(list.hits.first { $0.value == "bell.all" }?.accessibilityEnabled == false)
        #expect(
            list.hits.first { $0.value == "bell.panel" }?.acceptsInput == false
                && list.hits.filter { $0.acceptsInput }.count == 3)
    }
    @Test func UnchangedPrepareAndDrawDoNotRemeasureAndInvalidClocksDoNothing() {
        var b = bell()
        b.setOpen(true, id: "bell", at: 0)
        b.advance(at: 1)
        b.preparePopup(anchor: anchor, viewport: viewport)
        let metric = b.metricRevision, geometry = b.geometryRevision
        for _ in 0..<20 {
            b.preparePopup(anchor: anchor, viewport: viewport)
            var list = DrawingList<ControlAction>(width: 600, height: 800)
            b.drawPopup(id: "bell", viewport: viewport, into: &list)
        }
        b.synchronize(items: [], at: -1)
        b.advance(at: .nan)
        #expect(
            b.metricRevision == metric && b.geometryRevision == geometry && b.items.count == 3
                && b.lastTime == 1)
    }
    @Test func ReducedDigitSettlementDoesNotReplayWhenMotionIsReenabled() {
        var b = bell()
        b.synchronize(items: notes(8), at: 0)
        b.advance(at: 0.1, reducedMotion: true)
        #expect(b.displayedDigits == [8])
        b.advance(at: 0.12, reducedMotion: false)
        #expect(b.displayedDigits == [8] && b.numberProgress == 1)
        b.synchronize(items: notes(6), at: 0.12)
        b.advance(at: 0.14, visible: false)
        b.advance(at: 0.15, visible: true)
        #expect(b.displayedDigits == [6] && b.numberProgress == 1)
    }

    @Test func RapidOffscreenReturnSettlesEntrancesAndStaleKeysAreRejected() {
        var b = bell()
        b.setOpen(true, id: "bell", at: 0)
        b.advance(at: 0.01, visible: false)
        b.advance(at: 0.02, visible: true)
        #expect(b.rowEntrance(for: "n0") == 1 && b.rowEntrance(for: "n2") == 1 && !b.isAnimating)
        let stale = b.key(.escape, from: "bell.item.n0", id: "bell", at: 0)
        let invalid = b.key(.escape, from: "bell.item.n0", id: "bell", at: .nan)
        #expect(!stale && !invalid && b.isOpen)
    }

    @Test func InitialBadgeAppearsWithoutShakingAndReducedAppearanceHasNoScale() {
        var b = bell()
        #expect(b.badgeProgress == 0 && b.bellRotation == 0 && b.isAnimating)
        b.advance(at: 0.2)
        #expect(b.badgeProgress > 0 && b.bellRotation == 0)
        b.advance(at: 0.4)
        #expect(b.badgeProgress == 1 && !b.isAnimating)
        var reduced = UINotificationBell(items: notes())
        reduced.advance(at: 0, reducedMotion: true)
        #expect(reduced.badgeProgress == 1 && !reduced.isAnimating)
        var toggled = bell()
        toggled.advance(at: 0.01, reducedMotion: true)
        toggled.advance(at: 0.02, reducedMotion: false)
        #expect(toggled.badgeProgress == 1 && !toggled.isAnimating)
    }

}
