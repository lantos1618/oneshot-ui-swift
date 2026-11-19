import Foundation
import Testing
@testable import OneShotUI

@Suite("Saved form snapshots and source save bar") struct UnsavedChangesTests {
    @Test func snapshotsResetAndExplicitComparatorRetainValueSemantics() {
        var f = UIFormDraft(["name": "Alex", "email": "alex@example.com"])
        #expect(!f.dirty)
        f.set(["name": "Lex", "email": "alex@example.com"])
        #expect(f.dirty)
        f.reset()
        #expect(!f.dirty && f.values["name"] == "Alex")
        f.set(["name": "Lee"])
        f.commit()
        #expect(!f.dirty && f.saved == ["name": "Lee"])
        var byCount = UIFormDraft([1, 2], equals: { $0.count == $1.count })
        byCount.set([3, 4])
        #expect(!byCount.dirty)
        byCount.set([3])
        #expect(byCount.dirty)
    }
    @Test func savesCaptureClickSnapshotAndOnlyMatchingAcknowledgementCommits() throws {
        var f = UIFormDraft("initial")
        f.set("first")
        let requestSaveResult1 = f.requestSave()
        let request = try #require(requestSaveResult1)
        f.set("second")
        let requestSaveResult2 = f.requestSave()
        #expect(requestSaveResult2 == nil)
        let acknowledgeSaveResult3 = f.acknowledgeSave(
            generation: request.generation + 1, result: .saved)
        #expect(!acknowledgeSaveResult3 && f.saving)
        let acknowledgeSaveResult4 = f.acknowledgeSave(
            generation: request.generation, result: .saved)
        #expect(acknowledgeSaveResult4)
        #expect(f.saved == "first" && f.values == "second" && f.dirty && !f.saving)
        let acknowledgeSaveResult5 = f.acknowledgeSave(
            generation: request.generation, result: .saved)
        #expect(!acknowledgeSaveResult5)
        let requestSaveResult6 = f.requestSave()
        let retry = try #require(requestSaveResult6)
        let acknowledgeSaveResult7 = f.acknowledgeSave(
            generation: retry.generation, result: .failed("offline"))
        #expect(acknowledgeSaveResult7)
        #expect(f.saved == "first" && f.dirty)
        f.reset()
        #expect(f.values == "first")
        f.dispose()
        f.set("resurrect")
        let requestSaveResult8 = f.requestSave()
        #expect(requestSaveResult8 == nil && f.values == "first")
    }
    @Test func profileDefaultsValidationAndResetMatchAuthoredExample() throws {
        var p = UIProfileDraft()
        p.advance(at: 0, visible: true, reducedMotion: false)
        #expect(
            p.values.name == "Alex Lee" && p.values.email == "alex@northwind.io"
                && p.values.role == "Admin" && p.values.tz == "Europe/Zurich" && p.values.notify)
        p.input("bad", field: .email, at: 0.1)
        let saveResult9 = p.save(at: 0.2)
        #expect(saveResult9 == nil && p.bad && p.shake == 1 && !p.saving)
        let takeEffectsResult10 = p.takeEffects()
        #expect(takeEffectsResult10 == [.announce("Check the email address")])
        p.advance(at: 0.235, visible: true, reducedMotion: false)
        #expect(abs(p.mailShakeX + 3) < 0.0001 && p.bar.shakeX != 0)
        p.input("ok@b.c", field: .email, isComposing: true, at: 0.3)
        #expect(!p.bad && p.dirty)
        p.reset(at: 0.4)
        #expect(!p.dirty && !p.bad && p.values.email == "alex@northwind.io")
        #expect(UIProfileDraft.validEmail("x@y.z") && UIProfileDraft.validEmail("x@y@z.a"))
        #expect(
            !UIProfileDraft.validEmail("x@.z") && !UIProfileDraft.validEmail(" x@y.z")
                && !UIProfileDraft.validEmail("x@y.\u{FEFF}z"))
    }
    @Test func localSaveKeepsEditsDuringLatencyAndExternalFailureCanRetry() throws {
        var p = UIProfileDraft()
        p.advance(at: 0, visible: true, reducedMotion: true)
        p.input("Before", field: .name, at: 0.1)
        let saveResult11 = p.save(at: 0.2)
        let first = try #require(saveResult11)
        #expect(abs((p.nextDeadline ?? 0) - 1) < 0.00001)
        p.input("During", field: .name, at: 0.3)
        p.reset(at: 0.4)
        #expect(p.values.name == "During")
        p.advance(at: 0.999, visible: false, reducedMotion: true)
        #expect(p.saving && !p.isAnimating)
        p.advance(at: 1, visible: false, reducedMotion: true)
        #expect(!p.saving && p.draft.saved.name == "Before" && p.values.name == "During" && p.dirty)
        let takeEffectsResult12 = p.takeEffects()
        #expect(
            takeEffectsResult12 == [.toast(title: "Profile saved", description: "Changes are live")]
        )
        let acknowledgeSaveResult13 = p.acknowledgeSave(
            generation: first.generation, result: .saved, at: 1.1)
        #expect(!acknowledgeSaveResult13)
        let saveResult14 = p.save(at: 1.2, local: false)
        let second = try #require(saveResult14)
        #expect(p.nextDeadline == nil)
        let acknowledgeSaveResult15 = p.acknowledgeSave(
            generation: second.generation, result: .failed("Offline"), at: 1.3)
        #expect(acknowledgeSaveResult15 && p.dirty)
        let takeEffectsResult16 = p.takeEffects()
        #expect(takeEffectsResult16 == [.announce("Offline")])
        let saveResult17 = p.save(at: 1.4, local: false)
        #expect(saveResult17 != nil)
        p.unmount(at: 1.5)
        p.advance(at: 10, visible: true, reducedMotion: false)
        let saveResult18 = p.save(at: 10)
        #expect(p.disposed && p.nextDeadline == nil && !p.isAnimating && saveResult18 == nil)
    }
    @Test func nativeFocusRequiresRealAckAndResetInvalidatesQueuedTextCallbacks() {
        var p = UIProfileDraft()
        p.advance(at: 0, visible: true, reducedMotion: true)
        let g = p.generation
        p.requestFocus(.email, at: 0.1)
        let takeEffectsResult19 = p.takeEffects()
        #expect(
            p.focused == nil && p.pendingFocus == .email && takeEffectsResult19 == [.focus(.email)])
        let acknowledgeFocusResult20 = p.acknowledgeFocus(.email, generation: g + 1, at: 0.2)
        #expect(!acknowledgeFocusResult20)
        let acknowledgeFocusResult21 = p.acknowledgeFocus(.email, generation: g, at: 0.2)
        #expect(acknowledgeFocusResult21)
        p.input("bad", field: .email, at: 0.3)
        p.reset(at: 0.4)
        let acknowledgeFocusResult22 = p.acknowledgeFocus(.email, generation: g, at: 0.5)
        #expect(p.generation > g && !acknowledgeFocusResult22)
        p.advance(at: 0.6, visible: false, reducedMotion: false)
        #expect(p.focused == nil && p.pendingFocus == nil)
    }
    @Test func barEntryExitReducedAndHiddenClocksAreFinite() {
        var b = UIUnsavedChangesBar()
        b.prepare(open: true, at: 0)
        #expect(b.mounted && b.y == 80 && b.isAnimating)
        b.prepare(open: true, at: 0.4)
        #expect(abs(b.y) < 0.00001 && !b.isAnimating)
        b.prepare(open: false, at: 0.5)
        #expect(b.mounted)
        b.prepare(open: false, at: 0.71)
        #expect(!b.mounted && abs(b.y - 80) < 0.00001)
        b.prepare(open: true, saving: true, shake: 1, at: 1, visible: false)
        #expect(b.y == 0 && !b.isAnimating && b.shakeX == 0)
        b.prepare(open: true, saving: true, at: 2, reducedMotion: true)
        #expect(!b.isAnimating && b.spinnerAngle == 0)
        b.prepare(open: false, at: .nan)
        #expect(b.open)
        b.dispose()
        b.prepare(open: true, at: 3)
        #expect(!b.mounted)
        let g = UIUnsavedChangesBar.Layout(in: Rect(0, 0, 260, 200))
        #expect(
            g.save.width == 104 && g.reset.width == 58 && g.message.width >= 0
                && g.save.x + g.save.width <= 248)
    }
    @Test func profileSourceStringComparisonUsesCodeUnits() {
        var p = UIProfileDraft()
        p.advance(at: 0, visible: true, reducedMotion: true)
        p.input("\u{E9}", field: .name, at: 0.1)
        _ = p.save(at: 0.2)
        p.advance(at: 1, visible: true, reducedMotion: true)
        p.input("e\u{301}", field: .name, at: 1.1)
        #expect(p.dirty)
    }
    @Test func sourceResetMovesThumbWithoutReplayingUserClickPop() {
        var p = UIProfileDraft()
        p.advance(at: 0, visible: true, reducedMotion: false)
        p.input("Name only", field: .name, at: 0.1)
        p.reset(at: 0.2)
        #expect(p.notifyScale == 1 && p.notifyPosition == 1)
        p.setNotify(false, at: 0.3)
        #expect(abs(p.notifyScale - 1.3) < 0.00001)
        p.advance(at: 0.7, visible: true, reducedMotion: false)
        #expect(abs(p.notifyPosition) < 0.00001)
        p.reset(at: 0.8)
        #expect(p.notifyScale == 1 && abs(p.notifyPosition) < 0.00001)
        p.advance(at: 1.2, visible: true, reducedMotion: false)
        #expect(abs(p.notifyPosition - 1) < 0.00001 && p.notifyScale == 1)
    }
    @Test func sourceMessageFadesOnFirstMountAndEveryRemount() {
        var b = UIUnsavedChangesBar()
        b.prepare(open: true, at: 0)
        #expect(b.messageOpacity == 0)
        b.prepare(open: true, at: 0.15)
        #expect(abs(b.messageOpacity - 0.5) < 0.00001)
        b.prepare(open: false, at: 0.4)
        b.prepare(open: false, at: 0.7)
        #expect(!b.mounted)
        b.prepare(open: true, at: 0.8)
        #expect(b.messageOpacity == 0)
        b.prepare(open: true, at: 0.95)
        #expect(abs(b.messageOpacity - 0.5) < 0.00001)
    }

}
