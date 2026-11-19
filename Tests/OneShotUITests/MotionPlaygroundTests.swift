import Foundation
import Testing
import OneShotUI

struct MotionPlaygroundTests {
    @Test func defaultsPresetsAndSteppedControlsMatchThePinnedSpecimen() {
        var model = UIMotionPlayground()
        #expect(
            model.type == .spring && model.bounce == 0.25 && model.duration == 0.45 && !model.side)
        #expect(
            UIMotionPlayground.presets.map(\.name) == ["Snappy", "Default", "Bouncy", "Gentle"])
        #expect(UIMotionPlayground.presets.map(\.bounce) == [0.1, 0.25, 0.55, 0])
        #expect(UIMotionPlayground.presets.map(\.duration) == [0.3, 0.45, 0.6, 0.9])
        #expect(
            model.bounceControl.minimum == 0 && model.bounceControl.maximum == 0.8
                && model.bounceControl.step == 0.05)
        #expect(
            model.durationControl.minimum == 0.1 && model.durationControl.maximum == 1.5
                && model.durationControl.step == 0.05)
        let bounceChanged = model.setBounce(0.79999, at: 0)
        let durationChanged = model.setDuration(100, at: 0)
        #expect(bounceChanged && durationChanged && model.bounce == 0.8 && model.duration == 1.5)
        let badBounce = model.setBounce(.nan, at: 0)
        let badTime = model.setDuration(0.3, at: .nan)
        #expect(!badBounce && !badTime)
    }

    @Test func debounceReplacesPendingReplayAndInitialVisibilityPlaysOnlyOnce() {
        var model = UIMotionPlayground()
        let hidden = model.advance(at: 0, visible: false)
        #expect(!hidden && !model.hasBeenSeen && model.nextDeadline == nil && !model.isAnimating)
        _ = model.advance(at: 1, visible: true)
        #expect(model.hasBeenSeen && model.nextDeadline == 1.3)
        _ = model.advance(at: 1.29, visible: true)
        #expect(model.replayCount == 0)
        _ = model.advance(at: 1.3, visible: true)
        #expect(model.replayCount == 1 && model.side && model.isAnimating)
        _ = model.setBounce(0.4, at: 1.4)
        _ = model.setBounce(0.5, at: 1.5)
        #expect(model.nextDeadline == 1.62)
        _ = model.advance(at: 1.61, visible: true)
        #expect(model.replayCount == 1)
        _ = model.advance(at: 1.62, visible: true)
        #expect(model.replayCount == 2 && !model.side)
        _ = model.advance(at: 5, visible: false)
        #expect(!model.isAnimating)
        _ = model.advance(at: 10, visible: true)
        #expect(model.replayCount == 2 && model.nextDeadline == nil && !model.isAnimating)
    }

    @Test func easeDisablesBounceButPresetsRetainTheCurrentTransitionType() {
        var model = UIMotionPlayground()
        let switched = model.setType(.ease, at: 0)
        let ignored = model.setBounce(0.8, at: 0)
        let preset = model.selectPreset(2, at: 0)
        #expect(switched && !ignored && preset && model.type == .ease)
        #expect(
            model.bounce == 0.55 && model.duration == 0.6
                && model.isSelected(UIMotionPlayground.presets[2]))
        let sameDuration = UIMotionPlayground.Preset("Same duration", bounce: 0, duration: 0.6)
        #expect(model.isSelected(sameDuration))
        _ = model.advance(at: 0, visible: true)
        #expect(model.replayCount == 0 && model.nextDeadline == 0.3)
        _ = model.advance(at: 0.3, visible: true)
        #expect(model.replayCount == 1)
        _ = model.advance(at: 0.6, visible: true)
        #expect(model.presentation.box > 0.9 && model.presentation.box < 1)
        _ = model.advance(at: 0.9, visible: true)
        #expect(
            model.presentation.box == 1 && model.presentation.cardScale == 1 && !model.isAnimating)
    }

    @Test func firstStageEntryReplaysAfterHiddenAdjustmentsAndReplacesTheirPendingTimer() {
        var playedHidden = UIMotionPlayground()
        _ = playedHidden.selectPreset(2, at: 0)
        _ = playedHidden.advance(at: 0, visible: false)
        #expect(playedHidden.replayCount == 1 && playedHidden.side && !playedHidden.hasBeenSeen)
        _ = playedHidden.advance(at: 1, visible: true)
        #expect(
            playedHidden.replayCount == 1 && playedHidden.hasBeenSeen
                && playedHidden.nextDeadline == 1.3)
        _ = playedHidden.advance(at: 1.29, visible: true)
        #expect(playedHidden.replayCount == 1)
        _ = playedHidden.advance(at: 1.3, visible: true)
        #expect(playedHidden.replayCount == 2 && !playedHidden.side)

        var pendingAdjustment = UIMotionPlayground()
        _ = pendingAdjustment.setDuration(0.8, at: 0)
        #expect(pendingAdjustment.nextDeadline == 0.12)
        _ = pendingAdjustment.advance(at: 0.05, visible: true)
        #expect(pendingAdjustment.replayCount == 0 && pendingAdjustment.nextDeadline == 0.35)
        _ = pendingAdjustment.advance(at: 0.12, visible: true)
        #expect(pendingAdjustment.replayCount == 0)
        _ = pendingAdjustment.advance(at: 0.35, visible: true)
        #expect(pendingAdjustment.replayCount == 1 && pendingAdjustment.duration == 0.8)
    }

    @Test func fullBounceRangeKeepsChangingAndEveryFlightSettlesAtItsDuration() {
        func samples(bounce: Double) -> [Double] {
            var model = UIMotionPlayground(bounce: bounce, duration: 0.6)
            _ = model.advance(at: 0, visible: true)
            _ = model.replay(at: 0)
            var result: [Double] = []
            for index in 0...120 {
                _ = model.advance(at: Double(index) * 0.6 / 120, visible: true)
                result.append(model.presentation.box)
            }
            #expect(
                !model.isAnimating && model.presentation.box == 1 && model.presentation.knob == 1)
            #expect(model.presentation.cardOpacity == 1 && model.presentation.badgeScale == 1)
            return result
        }
        let gentle = samples(bounce: 0), middle = samples(bounce: 0.65),
            highest = samples(bounce: 0.8)
        #expect(gentle.allSatisfy { $0 >= 0 && $0 <= 1 })
        #expect(zip(gentle, gentle.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(middle.max()! > 1.2 && highest.max()! > middle.max()!)
        #expect(zip(middle, highest).contains { abs($0 - $1) > 0.1 })
    }

    @Test func rapidReplayPreservesBoxPositionAndRestartsFiniteCardAndBadgeEntrances() {
        var model = UIMotionPlayground(bounce: 0.55, duration: 0.6)
        _ = model.advance(at: 0, visible: true)
        _ = model.replay(at: 0)
        _ = model.advance(at: 0.08, visible: true)
        let position = model.presentation.box
        _ = model.replay(at: 0.08)
        #expect(model.presentation.box == position && !model.side)
        #expect(
            model.presentation.cardScale == 0.8 && model.presentation.cardOpacity == 0
                && model.presentation.badgeScale == 0)
        _ = model.advance(at: 0.68, visible: true)
        #expect(model.presentation.box == 0 && model.presentation.knob == 0 && !model.isAnimating)
        let presentation = model.presentation
        let invalidReplay = model.replay(at: .nan)
        let staleFrame = model.advance(at: 0.5, visible: false)
        #expect(
            !invalidReplay && !staleFrame && model.presentation == presentation && model.isVisible)
    }

    @Test func hiddenStagesNeverRequestFramesAndReduceMotionSnapsAllFourExamples() {
        var model = UIMotionPlayground()
        _ = model.advance(at: 0, visible: true)
        _ = model.replay(at: 0)
        _ = model.advance(at: 0.1, visible: false)
        #expect(!model.isAnimating)
        _ = model.advance(at: 1, visible: true)
        #expect(!model.isAnimating && model.presentation.box == 1)
        _ = model.replay(at: 2, reducedMotion: true)
        #expect(!model.isAnimating && model.presentation.box == 0 && model.presentation.knob == 0)
        #expect(
            model.presentation.cardScale == 1 && model.presentation.cardOpacity == 1
                && model.presentation.badgeScale == 1)
        _ = model.setDuration(0.8, at: 3)
        _ = model.advance(at: 3.12, visible: true, reducedMotion: true)
        #expect(
            model.side && model.presentation.box == 1 && !model.isAnimating
                && model.nextDeadline == nil)
    }

    @Test func codeCopyUsesExactNativePayloadAndReportsFailureWithoutFalseSuccess() {
        var model = UIMotionPlayground()
        #expect(
            model.snippet
                == "var motion = UIMotionPlayground(\n    type: .spring,\n    bounce: 0.25,\n    duration: 0.45\n)\nmotion.replay(at: clock)"
        )
        var received = ""
        let failed = model.copy(at: 0) {
            received = $0
            return false
        }
        #expect(
            !failed && received == model.snippet && model.copyFeedback == .failed
                && model.nextDeadline == 1.5)
        _ = model.advance(at: 1.5, visible: false)
        #expect(model.copyFeedback == .idle)
        let copied = model.copy(at: 2) {
            received = $0
            return true
        }
        #expect(copied && model.copyFeedback == .copied)
        _ = model.setType(.ease, at: 2)
        #expect(model.copyFeedback == .idle && model.snippet.contains("type: .ease"))
    }

    @Test func invalidAndStaleCopyTimesNeverInvokeTheClipboardWriter() {
        var model = UIMotionPlayground()
        var calls = 0
        let invalid = model.copy(at: .nan) { _ in
            calls += 1
            return true
        }
        let infinite = model.copy(at: .infinity) { _ in
            calls += 1
            return true
        }
        #expect(
            !invalid && !infinite && calls == 0 && model.copyFeedback == .idle
                && model.nextDeadline == nil)
        let valid = model.copy(at: 10) { _ in
            calls += 1
            return true
        }
        #expect(valid && calls == 1 && model.copyFeedback == .copied && model.nextDeadline == 11.5)
        let stale = model.copy(at: 9) { _ in
            calls += 1
            return true
        }
        #expect(!stale && calls == 1 && model.copyFeedback == .copied && model.nextDeadline == 11.5)
    }

    @Test func layoutAndSliderAccessibilityStayWithinNarrowAndWideFrames() {
        var model = UIMotionPlayground()
        for width in [294.0, 916] {
            let height = model.height(width: width), frame = Rect(20, 30, width, height)
            let layout = model.layout(in: frame)
            #expect(
                layout.bounds.height == height
                    && layout.stage.y + layout.stage.height <= frame.y + frame.height)
            var drawing = DrawingList<ControlAction>(width: width + 40, height: height + 60)
            model.draw(id: "motion", in: frame, into: &drawing)
            #expect(
                drawing.hits.allSatisfy {
                    $0.rect.x >= 20 && $0.rect.y >= 30
                        && $0.rect.x + $0.rect.width <= frame.x + frame.width + 0.001
                        && $0.rect.y + $0.rect.height <= frame.y + frame.height + 0.001
                })
            let sliders = drawing.hits.filter { $0.slider != nil }
            #expect(sliders.count == 2)
            let modes = drawing.hits.filter { $0.value.hasPrefix("motion.type.") }
            #expect(modes.count == 2 && modes.allSatisfy { $0.accessibilityRole == .radio })
            #expect(modes.first { $0.value == "motion.type.spring" }?.accessibilityChecked == true)
            #expect(modes.first { $0.value == "motion.type.ease" }?.accessibilityChecked == false)
            #expect(
                sliders.map(\.keyboardID) == ["slider:motion.bounce", "slider:motion.duration"])
            #expect(
                drawing.hits.first { $0.value == "motion.switch" }?.accessibilityChecked == false)
        }
        _ = model.setType(.ease, at: 0)
        var drawing = DrawingList<ControlAction>(width: 294, height: 800)
        model.draw(id: "motion", in: Rect(0, 0, 294, 800), into: &drawing)
        #expect(drawing.hits.first { $0.value == "motion.type.ease" }?.accessibilityChecked == true)
        #expect(
            drawing.hits.first { $0.value == "motion.type.spring" }?.accessibilityChecked == false)
        #expect(!drawing.hits.contains { $0.keyboardID == "slider:motion.bounce" })
        #expect(drawing.hits.contains { $0.keyboardID == "slider:motion.duration" })
    }
}
