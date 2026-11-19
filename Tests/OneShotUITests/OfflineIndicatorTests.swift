import Foundation
import Testing
import OneShotUI

struct OfflineIndicatorTests {
    @Test func mountIsSettledSilentAndControlled() {
        var offline = UIOfflineIndicator(online: false)
        #expect(offline.mode == .offline && offline.left == 5 && offline.announcement.isEmpty)
        #expect(!offline.isAnimating && offline.nextDeadline == nil)
        let outcome0 = offline.advance(at: 10)
        #expect(outcome0 == nil && offline.nextDeadline == 11)
        var online = UIOfflineIndicator(online: true)
        let outcome1 = online.advance(at: 100)
        #expect(outcome1 == nil && online.mode == .hidden && !online.isPresented)
        #expect(online.nextDeadline == nil && online.announcement.isEmpty)
    }
    @Test func automaticRetryReportsIntentWithoutInventingSuccess() {
        var model = UIOfflineIndicator(online: false)
        _ = model.advance(at: 0)
        for i in 1...4 {
            let outcome2 = model.advance(at: Double(i))
            #expect(outcome2 == nil && model.left == Double(5 - i))
        }
        let outcome3 = model.advance(at: 5)
        #expect(outcome3 == .automatic)
        #expect(model.retrying && model.left == 5 && model.mode == .offline && !model.online)
        #expect(model.announcement.isEmpty)
        let outcome4 = model.advance(at: 6)
        #expect(outcome4 == nil && !model.retrying && model.left == 4)
        for i in 7...9 { _ = model.advance(at: Double(i)) }
        let outcome5 = model.advance(at: 10)
        #expect(outcome5 == .automatic && model.mode == .offline)
    }
    @Test func pausePreservesCountAndManualRetryStillWorks() {
        var model = UIOfflineIndicator(online: false)
        _ = model.advance(at: 0)
        _ = model.advance(at: 1)
        _ = model.advance(at: 1.5, paused: true)
        #expect(model.left == 4 && model.nextDeadline == nil)
        let outcome6 = model.retry(at: 2)
        #expect(outcome6 == .manual && model.retrying && model.left == 5)
        _ = model.advance(at: 3, paused: true, reducedMotion: true)
        #expect(!model.retrying && model.nextDeadline == nil && !model.isAnimating)
        _ = model.advance(at: 100, paused: false)
        #expect(model.left == 5 && model.nextDeadline == 101)
        _ = model.advance(at: 100.9)
        #expect(model.left == 5)
        _ = model.advance(at: 101)
        #expect(model.left == 4)
    }
    @Test func hiddenHasNoWakeOrFramesAndDoesNotReplayCountdown() {
        var model = UIOfflineIndicator(online: false, retryEvery: 2)
        _ = model.advance(at: 0)
        _ = model.advance(at: 1)
        _ = model.advance(at: 1.1, visible: false)
        #expect(model.nextDeadline == nil && !model.isAnimating && model.left == 1)
        _ = model.advance(at: 90, visible: false)
        #expect(model.left == 1 && model.mode == .offline)
        _ = model.advance(at: 100)
        #expect(model.left == 1 && model.nextDeadline == 101)
        let outcome7 = model.advance(at: 101)
        #expect(outcome7 == .automatic)
        model.suspend()
        #expect(model.nextDeadline == nil && !model.isAnimating)
    }
    @Test func actualTransitionsAnnounceOnlyStateAndBackHidesAfter2200ms() {
        var model = UIOfflineIndicator(online: true, backMessage: "Back online. Synced 3 changes.")
        _ = model.advance(at: 0)
        let outcome8 = model.synchronize(online: false, at: 1)
        #expect(outcome8)
        #expect(model.announcement == UIOfflineIndicator.offlineAnnouncement)
        _ = model.advance(at: 1.5)
        let outcome9 = model.retry(at: 1.6)
        #expect(outcome9 == .manual)
        #expect(model.announcement == UIOfflineIndicator.offlineAnnouncement)
        let outcome10 = model.synchronize(online: true, at: 2)
        #expect(outcome10)
        #expect(model.mode == .back && model.announcement == "Back online. Synced 3 changes.")
        _ = model.advance(at: 4.19)
        #expect(model.mode == .back)
        _ = model.advance(at: 4.2)
        #expect(model.mode == .hidden && model.announcement.isEmpty && model.isPresented)
        _ = model.advance(at: 4.46)
        #expect(!model.isPresented && !model.isAnimating && model.nextDeadline == nil)
        let outcome11 = model.retry(at: 5)
        #expect(outcome11 == nil)
    }
    @Test func backDeadlineIsNotPausedAndOffscreenExpiryNeedsNoTimer() {
        var model = UIOfflineIndicator(online: false)
        _ = model.advance(at: 0)
        _ = model.synchronize(online: true, at: 1)
        _ = model.advance(at: 1.1, visible: false, paused: true)
        #expect(model.nextDeadline == nil && model.mode == .back)
        _ = model.advance(at: 20, visible: true, paused: true)
        #expect(model.mode == .hidden && !model.isPresented && model.nextDeadline == nil)
    }
    @Test func interruptedBackAndRepeatedRetryReplaceTheirDeadlines() {
        var model = UIOfflineIndicator(online: false)
        _ = model.advance(at: 0)
        _ = model.retry(at: 0.2)
        _ = model.retry(at: 0.8)
        _ = model.advance(at: 1.3, paused: true)
        #expect(model.retrying)
        _ = model.synchronize(online: true, at: 1.4)
        _ = model.synchronize(online: false, at: 1.5)
        _ = model.advance(at: 5, paused: true, reducedMotion: true)
        #expect(model.mode == .offline && model.left == 5 && !model.retrying)
        #expect(model.announcement == UIOfflineIndicator.offlineAnnouncement)
    }
    @Test func retryPropChangeKeepsCountUntilNextRetryAndSupportsFractionalPolicy() {
        var model = UIOfflineIndicator(online: false, retryEvery: 2.5)
        _ = model.advance(at: 0)
        _ = model.advance(at: 1)
        #expect(model.left == 1.5)
        model.configure(retryEvery: 12, backMessage: "Restored.", at: 1.2)
        #expect(model.left == 1.5 && model.nextDeadline == 2.2 && model.countdownDigits == 2)
        _ = model.advance(at: 2.2)
        #expect(model.left == 0.5)
        let outcome12 = model.advance(at: 3.2)
        #expect(outcome12 == .automatic && model.left == 12)
        var zero = UIOfflineIndicator(online: false, retryEvery: 0)
        _ = zero.advance(at: 0)
        let outcome13 = zero.advance(at: 1)
        #expect(outcome13 == .automatic && zero.left == 0)
    }
    @Test func lateAndInvalidClockInputsDoNotBurstOrRegressState() {
        var model = UIOfflineIndicator(online: false, retryEvery: 1)
        _ = model.advance(at: 0)
        let outcome14 = model.advance(at: 1000)
        #expect(outcome14 == .automatic)
        let outcome15 = model.advance(at: 1000)
        #expect(outcome15 == nil && model.nextDeadline == 1001)
        let outcome16 = model.advance(at: 999)
        let outcome17 = model.advance(at: .nan)
        #expect(outcome16 == nil && outcome17 == nil)
        let outcome18 = model.retry(at: .infinity)
        let outcome19 = model.synchronize(online: true, at: 900)
        #expect(outcome18 == nil && !outcome19)
        #expect(model.mode == .offline && model.left == 1)
    }
    @Test func reducedMotionSettlesEffectsButRetainsLogicalRetries() {
        var model = UIOfflineIndicator(online: true)
        _ = model.advance(at: 0, reducedMotion: true)
        _ = model.synchronize(online: false, at: 1, reducedMotion: true)
        #expect(!model.isAnimating && model.isPresented && model.nextDeadline == 2)
        _ = model.retry(at: 1.1)
        #expect(!model.isAnimating && model.retrying)
        _ = model.synchronize(online: true, at: 1.2, reducedMotion: true)
        _ = model.advance(at: 3.41, reducedMotion: true)
        #expect(!model.isPresented && !model.isAnimating)
    }
    @Test func drawingKeepsGeometryStableAndCountdownOutOfAccessibility() {
        var model = UIOfflineIndicator(online: false, retryEvery: 10)
        model.prepare(width: 320)
        let rect = Rect(10, 20, 320, 190), initial = model.layout(in: rect)
        var list = DrawingList<ControlAction>(width: 340, height: 240)
        model.draw(id: "offline", in: rect, into: &list)
        #expect(
            list.hits.count == 2
                && list.hits.contains {
                    $0.value == "offline.retry" && $0.accessibilityLabel == "Retry now"
                })
        #expect(
            list.hits.contains {
                $0.accessibilityRole == .staticText
                    && $0.accessibilityLabel == UIOfflineIndicator.offlineMessage
            })
        #expect(!list.hits.contains { $0.accessibilityLabel?.contains("Retrying in") == true })
        _ = model.advance(at: 0)
        _ = model.advance(at: 1)
        _ = model.retry(at: 1.1)
        #expect(model.layout(in: rect).countdown == initial.countdown)
        _ = model.synchronize(online: true, at: 2, reducedMotion: true)
        list.commands = []
        list.hits = []
        model.draw(id: "offline", in: rect, into: &list)
        #expect(model.layout(in: rect).bounds == initial.bounds)
        #expect(list.hits.count == 1 && list.hits[0].accessibilityLabel == "Back online.")
        model.prepare(width: 160)
        #expect(model.layout(in: rect).bounds.height >= initial.bounds.height)
    }
    @Test func manualRetryAndRepeatedConnectivityPreserveExistingCadences() {
        var model = UIOfflineIndicator(online: false)
        _ = model.advance(at: 0)
        let manual = model.retry(at: 0.2)
        #expect(manual == .manual && model.nextDeadline == 1)
        _ = model.advance(at: 1)
        #expect(model.left == 4 && model.retrying)
        let restored = model.synchronize(online: true, at: 1.1)
        let unchanged = model.synchronize(online: true, at: 2)
        #expect(
            restored && !unchanged && model.mode == .back
                && abs((model.nextDeadline ?? 0) - 3.3) < 0.000001)
        model.configure(retryEvery: 5, backMessage: "Restored.", at: 2.1)
        #expect(
            model.announcement == "Restored." && abs((model.nextDeadline ?? 0) - 3.3) < 0.000001)
        _ = model.advance(at: 3.31)
        #expect(model.mode == .hidden && model.announcement.isEmpty)
    }

}
