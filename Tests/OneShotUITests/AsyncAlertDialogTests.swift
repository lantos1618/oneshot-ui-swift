import Foundation
import Testing
import OneShotUI

struct AsyncAlertDialogTests {
    @Test
    func initiallyOpenAlertStartsAppearanceAtFirstInjectedClockAndDoesNotReplayAfterHiddenMount() {
        var visible = UIAsyncAlertDialog(
            title: "Confirm", description: "Description", defaultOpen: true)
        #expect(visible.lastTime == 0 && !visible.isAnimating && visible.nextDeadline == nil)
        visible.advance(at: 100, visible: true, reducedMotion: false)
        #expect(visible.isAnimating && visible.nextDeadline == 100.4)
        visible.advance(at: 100.41, visible: true, reducedMotion: false)
        #expect(!visible.isAnimating && visible.nextDeadline == nil && visible.open)
        var hidden = UIAsyncAlertDialog(
            title: "Confirm", description: "Description", defaultOpen: true)
        hidden.advance(at: 100, visible: false, reducedMotion: false)
        hidden.advance(at: 200, visible: true, reducedMotion: false)
        #expect(hidden.open && !hidden.isAnimating && hidden.nextDeadline == nil)
    }

    func request(_ model: inout UIAsyncAlertDialog, at now: Double) -> UIAsyncAlertDialog.Request? {
        _ = model.activate(.confirm, at: now)
        return model.takeEffects().compactMap {
            if case .requestConfirm(let r) = $0 { return r }
            return nil
        }.first
    }
    @Test func controlledRequestsWaitForHostAndSynchronousConfirmDoesNotShowPending() throws {
        var model = UIAsyncAlertDialog(title: "Delete?", description: "Cannot undo", open: false)
        model.advance(at: 0, visible: true, reducedMotion: false)
        let mutation1 = model.activate(.trigger, at: 0)
        #expect(mutation1)
        let mutation2 = model.takeEffects()
        #expect(!model.open && mutation2 == [.openChanged(true)])
        model.synchronizeOpen(true, at: 0)
        let mutation3 = model.takeEffects()
        #expect(model.open && mutation3 == [.focus(.cancel)])
        let mutation4 = request(&model, at: 0.1)
        let next = try #require(mutation4)
        #expect(!model.pending && model.busy)
        let mutation5 = model.resolve(next, outcome: .completed, at: 0.1)
        #expect(mutation5)
        let mutation6 = model.takeEffects()
        #expect(model.open && !model.pending && mutation6 == [.openChanged(false)])
        model.synchronizeOpen(false, at: 0.1)
        let mutation7 = model.takeEffects()
        #expect(!model.open && model.mounted && mutation7 == [.restoreFocus])
        model.advance(at: 0.31, visible: true, reducedMotion: false)
        let mutation8 = model.takeEffects()
        #expect(!model.mounted && mutation8 == [.exitComplete])
    }
    @Test func pendingDisablesBothActionsAndEscapeButOutsideStillShakes() throws {
        var model = UIAsyncAlertDialog(
            title: "Revoke?", description: "Cannot undo", defaultOpen: true)
        model.advance(at: 0, visible: true, reducedMotion: false)
        _ = model.takeEffects()
        let mutation9 = request(&model, at: 0)
        let next = try #require(mutation9)
        let mutation10 = model.resolve(next, outcome: .pending, at: 0)
        let mutation11 = model.takeEffects()
        #expect(mutation10 && mutation11 == [.focus(.panel)])
        #expect(model.pending && model.focusCandidates == [.panel])
        let mutation12 = model.activate(.cancel, at: 0.1)
        let mutation13 = model.activate(.confirm, at: 0.1)
        #expect(!mutation12 && !mutation13)
        let mutation14 = model.key("Escape", at: 0.1)
        #expect(mutation14 && model.open)
        let mutation15 = model.activate(.outside, at: 0.1)
        #expect(mutation15)
        model.advance(at: 0.17, visible: true, reducedMotion: false)
        #expect(abs(model.shakeX) > 0 && model.open)
        let mutation16 = model.resolve(next, outcome: .failed(nil), at: 0.2)
        #expect(mutation16)
        #expect(model.error == "Something went wrong. Try again.")
        let mutation17 = model.takeEffects()
        #expect(mutation17 == [.announce("Something went wrong. Try again.")])
        #expect(!model.pending && model.open && model.focusCandidates == [.cancel, .confirm])
    }
    @Test func supersededAndUnmountedRequestsCannotCloseNewDialogOrAnnounce() throws {
        var model = UIAsyncAlertDialog(title: "Continue?", description: "Details", open: true)
        let mutation18 = request(&model, at: 0)
        let first = try #require(mutation18)
        let mutation19 = model.resolve(first, outcome: .pending, at: 0)
        #expect(mutation19)
        model.synchronizeOpen(false, at: 0.1)
        model.synchronizeOpen(true, at: 0.2)
        _ = model.takeEffects()
        let mutation20 = model.resolve(first, outcome: .completed, at: 0.3)
        #expect(!mutation20 && model.open)
        let mutation21 = request(&model, at: 0.4)
        let second = try #require(mutation21)
        model.unmount(at: 0.5)
        _ = model.takeEffects()
        let mutation22 = model.resolve(second, outcome: .failed("late"), at: 1)
        #expect(!mutation22)
        let mutation23 = model.takeEffects()
        #expect(model.error == nil && mutation23.isEmpty)
    }
    @Test func callerPreventDefaultAndHiddenPendingDoNotInventWorkOrFrames() throws {
        var model = UIAsyncAlertDialog(
            title: "Continue?", description: "Details", defaultOpen: true)
        let mutation24 = model.activate(.confirm, at: 0, defaultPrevented: true)
        #expect(!mutation24)
        _ = model.takeEffects()
        let mutation25 = request(&model, at: 0)
        let next = try #require(mutation25)
        let mutation26 = model.resolve(next, outcome: .pending, at: 0)
        #expect(mutation26)
        _ = model.takeEffects()
        model.advance(at: 1, visible: false, reducedMotion: false)
        #expect(model.open && model.pending && !model.isAnimating && model.nextDeadline == nil)
        let mutation27 = model.resolve(next, outcome: .completed, at: 1.1)
        #expect(mutation27)
        #expect(!model.open && !model.mounted)
    }
    @Test func modalMetadataViewportMaskAndSemanticGlassSurviveDrawing() throws {
        let viewport = Rect(0, 0, 390, 600)
        var model = UIAsyncAlertDialog(
            title: "Revoke?", description: "Apps stop working", defaultOpen: true)
        model.advance(at: 0, visible: true, reducedMotion: false)
        model.prepare(viewport: viewport)
        let revision = model.layoutRevision
        model.prepare(viewport: viewport)
        #expect(model.layoutRevision == revision)
        let mutation28 = request(&model, at: 0)
        let next = try #require(mutation28)
        let mutation29 = model.resolve(next, outcome: .pending, at: 0)
        #expect(mutation29)
        var list = DrawingList<ControlAction>(width: 390, height: 600)
        model.draw(id: "alert", into: &list)
        #expect(list.hits.first?.value == "alert.outside" && list.hits.first?.rect == viewport)
        let panel = try #require(list.hits.first { $0.value == "alert.dialog" })
        #expect(panel.accessibilityRole == .alertDialog && panel.accessibilityOnly == true)
        #expect(panel.accessibilityModal == true && panel.accessibilityBusy == true)
        #expect(
            list.hits.filter { $0.value == "alert.cancel" || $0.value == "alert.confirm" }
                .allSatisfy { $0.accessibilityEnabled == false && !$0.acceptsInput })
        #expect(
            list.commands.contains {
                if case .backdrop = $0 { return true }
                return false
            })
        #expect(
            list.commands.contains {
                if case .rounded(_, _, let color) = $0 { return color.role == .panel }
                return false
            })
    }
    @Test func smallViewportExposesScrollAndClipsTargets() {
        var model = UIAsyncAlertDialog(
            title: "Revoke the production API key?",
            description: String(repeating: "Apps stop working immediately. ", count: 10),
            defaultOpen: true)
        let viewport = Rect(0, 0, 240, 220)
        model.prepare(viewport: viewport, coarse: true)
        #expect(model.geometry!.maximumScroll > 0)
        let mutation30 = model.scroll(by: 10000)
        #expect(mutation30)
        var list = DrawingList<ControlAction>(width: 240, height: 220)
        model.draw(id: "alert", into: &list)
        #expect(list.hits.contains { $0.value == "alert.confirm" && $0.rect.height == 44 })
        #expect(
            list.hits.allSatisfy {
                $0.rect.x >= 0 && $0.rect.y >= 0 && $0.rect.x + $0.rect.width <= 240
                    && $0.rect.y + $0.rect.height <= 220
            })
    }
}
