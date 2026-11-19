import Testing
import OneShotUI

struct HoldToConfirmTests {
    @Test func repeatedDownAndSubsequentFramesNeverConfirmTwice() {
        var model = UIHoldToConfirm()
        let firstPressStarted = model.begin(at: 10, input: .keyboard)
        let repeatedPressStarted = model.begin(at: 10.8, input: .keyboard)
        #expect(firstPressStarted && !repeatedPressStarted)
        #expect(model.nextDeadline == 11.2)
        let earlyFrameConfirmed = model.advance(at: 11.1)
        let deadlineFrameConfirmed = model.advance(at: 11.2)
        #expect(!earlyFrameConfirmed && deadlineFrameConfirmed)
        #expect(model.phase == .done)
        let duplicateFrameConfirmed = model.advance(at: 11.3)
        let completedReleaseConfirmed = model.release(at: 11.4, input: .keyboard)
        let pressedDuringSuccess = model.begin(at: 12, input: .pointer)
        let resetFrameConfirmed = model.advance(at: 13.2)
        #expect(
            !duplicateFrameConfirmed && !completedReleaseConfirmed && !pressedDuringSuccess
                && !resetFrameConfirmed)
        #expect(model.phase == .idle)
        let secondPressStarted = model.begin(at: 14, input: .pointer)
        let secondHoldConfirmed = model.advance(at: 15.2)
        #expect(secondPressStarted && secondHoldConfirmed)
    }

    @Test func earlyReleaseUnwindsAndRetryResumesOnlyRemainingFill() {
        var model = UIHoldToConfirm(duration: 1)
        let firstPressStarted = model.begin(at: 0, input: .pointer)
        let earlyReleaseConfirmed = model.release(at: 0.5, input: .pointer)
        #expect(firstPressStarted && !earlyReleaseConfirmed)
        #expect(model.phase == .cancelled)
        #expect(abs(model.presentation(at: 0.5).progress - 0.5) < 0.000001)
        let residual = model.presentation(at: 0.6).progress
        #expect(residual > 0 && residual < 0.5)
        let retryStarted = model.begin(at: 0.6, input: .pointer)
        #expect(retryStarted)
        #expect(abs((model.nextDeadline ?? 0) - (0.6 + 1 - residual)) < 0.000001)
        let earlyRetryFrameConfirmed = model.advance(at: 1)
        let retryFrameConfirmed = model.advance(at: 1.6)
        let repeatedRetryFrameConfirmed = model.advance(at: 1.7)
        #expect(!earlyRetryFrameConfirmed && retryFrameConfirmed && !repeatedRetryFrameConfirmed)
    }

    @Test func lossOfCaptureCancelsWithoutConfirmingAndOtherInputCannotRelease() {
        var model = UIHoldToConfirm()
        let keyboardPressStarted = model.begin(at: 0, input: .keyboard)
        let foreignReleaseConfirmed = model.release(at: 0.8, input: .pointer)
        #expect(keyboardPressStarted && !foreignReleaseConfirmed)
        #expect(model.phase == .holding && model.activeInput == .keyboard)
        model.cancel(at: 2)
        #expect(model.phase == .cancelled)
        let cancelledFrameConfirmed = model.advance(at: 10)
        #expect(!cancelledFrameConfirmed)
        #expect(model.nextDeadline == nil)
        #expect(model.presentation(at: 10).progress == 0)
        let nextPressStarted = model.begin(at: 11, input: .pointer)
        #expect(nextPressStarted)
        model.setEnabled(false, at: 11.2)
        #expect(model.phase == .cancelled)
        let disabledPressStarted = model.begin(at: 12, input: .pointer)
        let disabledFrameConfirmed = model.advance(at: 20)
        #expect(!disabledPressStarted && !disabledFrameConfirmed)
    }

    @Test func delayedReleaseConfirmsAndReduceMotionStillRequiresTheHoldDeadline() {
        var model = UIHoldToConfirm(duration: 0.01, resetAfter: 2)
        #expect(model.duration == 0.5)
        let firstPressStarted = model.begin(at: 3, input: .pointer)
        #expect(firstPressStarted)
        #expect(!model.isAnimating(at: 3.1, reduceMotion: true))
        let earlyFrameConfirmed = model.advance(at: 3.49)
        let deadlineReleaseConfirmed = model.release(at: 3.5, input: .pointer)
        #expect(!earlyFrameConfirmed && deadlineReleaseConfirmed)
        #expect(model.presentation(at: 3.6, reduceMotion: true).scale == 1)
        #expect(model.nextDeadline == 5.5)
        let resetFrameConfirmed = model.advance(at: 5.5)
        #expect(!resetFrameConfirmed && model.phase == .idle)
        let invalidPressStarted = model.begin(at: .nan, input: .keyboard)
        let keyboardPressStarted = model.begin(at: 6, input: .keyboard)
        let backwardFrameConfirmed = model.advance(at: 5)
        let infiniteFrameConfirmed = model.advance(at: .infinity)
        #expect(
            !invalidPressStarted && keyboardPressStarted && !backwardFrameConfirmed
                && !infiniteFrameConfirmed)
        #expect(model.activeInput == .keyboard)
        let keyboardHoldConfirmed = model.advance(at: 6.5)
        #expect(keyboardHoldConfirmed)
    }

    @Test func geometryAndAccessibilityKeepAStableButtonDuringPop() {
        var model = UIHoldToConfirm(duration: 0.5)
        let pressStarted = model.begin(at: 0, input: .pointer)
        let holdConfirmed = model.advance(at: 0.5)
        #expect(pressStarted && holdConfirmed)
        let bounds = Rect(20, 30, 180, 60)
        var list = DrawingList<ControlAction>(width: 240, height: 120)
        model.draw(id: "hold", in: bounds, at: 0.65, focused: true, into: &list)
        let button = list.hits.first { $0.value == "hold" }
        #expect(button?.rect == UIHoldToConfirm.layout(in: bounds).button)
        #expect(button?.accessibilityLabel == "Deleted")
        #expect(button?.accessibilityHelp?.contains("Space or Return") == true)
        #expect(list.hits.first { $0.value == "hold.status" }?.accessibilityLabel == "Deleted")
        #expect(model.presentation(at: 0.65).scale > 1)
        model.setEnabled(false, at: 0.7)
        var disabled = DrawingList<ControlAction>(width: 240, height: 120)
        model.draw(id: "hold", in: bounds, at: 0.8, status: nil, into: &disabled)
        #expect(disabled.hits.isEmpty)
    }
}
