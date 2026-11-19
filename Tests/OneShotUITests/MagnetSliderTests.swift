import Foundation
import Testing
import OneShotUI

struct MagnetSliderTests {
    @Test func pointsCaptureThenHoldBeyondCaptureUntilReleaseAndStrengthScalesBoth() {
        let options = UIMagnet.Options(range: 0...150, step: 1, pixels: 300)
        let mark: [UIMagnet.Mark] = [.point(100, label: "Max", strength: 1.5)]
        let captured = UIMagnet.resolve(105, marks: mark, options: options, at: 0)
        #expect(captured.value == 100 && captured.captured && !captured.released)
        let held = UIMagnet.resolve(
            112, marks: mark, state: captured.state, options: options, at: 1)
        #expect(held.value == 100 && !held.captured && !held.released)
        let released = UIMagnet.resolve(
            114, marks: mark, state: held.state, options: options, at: 2)
        #expect(released.value == 114 && released.snapped == nil && released.released)
    }
    @Test func crowdedCaptureAndReleaseRadiiLeaveIntermediateValuesReachable() {
        let options = UIMagnet.Options(range: 0...100, pixels: 100),
            marks: [UIMagnet.Mark] = [.point(50), .point(55)]
        let captured = UIMagnet.resolve(51, marks: marks, options: options)
        let held = UIMagnet.resolve(52, marks: marks, state: captured.state, options: options)
        let free = UIMagnet.resolve(52.6, marks: marks, state: held.state, options: options)
        #expect(captured.value == 50 && held.value == 50)
        #expect(free.value == 52.6 && free.released && free.snapped == nil)
        let other = UIMagnet.resolve(54, marks: marks, state: free.state, options: options)
        #expect(other.value == 55 && other.captured)
    }
    @Test func zoneEdgesAndCenterProduceDifferentMarksAndKeyboardStops() {
        let options = UIMagnet.Options(range: 0...100, step: 1, pixels: 400)
        let edges: [UIMagnet.Mark] = [.zone(from: 60, to: 40, label: "Band")]
        let center: [UIMagnet.Mark] = [.zone(from: 40, to: 60, label: "Band", pull: .center)]
        let edge = UIMagnet.resolve(41, marks: edges, options: options)
        let middle = UIMagnet.resolve(45, marks: center, options: options)
        let outerQuarter = UIMagnet.resolve(44, marks: center, options: options)
        #expect(edge.value == 40 && edge.snapped?.kind == .edge)
        #expect(
            middle.value == 50 && middle.snapped?.kind == .center && middle.snapped?.label == "Band"
        )
        #expect(outerQuarter.value == 44 && outerQuarter.snapped == nil)
        #expect(UIMagnet.stops(edges, options: options) == [40, 60])
        #expect(UIMagnet.stops(center, options: options) == [40, 50, 60])
        #expect(UIMagnet.next(40, direction: 1, marks: center, options: options) == 50)
        #expect(UIMagnet.next(60, direction: 1, marks: center, options: options) == nil)
    }
    @Test func insideZoneIsContinuousMonotonicAndViscousWithoutSticking() {
        let options = UIMagnet.Options(range: 0...100, pixels: 240)
        let marks: [UIMagnet.Mark] = [.zone(from: 40, to: 60, label: "Band", pull: .inside)]
        let values = (0...1000).map {
            UIMagnet.resolve(Double($0) / 10, marks: marks, options: options).value
        }
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(values[0] == 0 && values[1000] == 100 && values[300] == 30 && values[700] == 70)
        let a = UIMagnet.resolve(45, marks: marks, options: options),
            b = UIMagnet.resolve(55, marks: marks, options: options)
        #expect(
            abs(a.value - 46.6666666667) < 0.000001
                && abs((b.value - a.value) - 20.0 / 3) < 0.000001)
        #expect(a.snapped == nil && b.snapped == nil && a.zone?.pull == .inside)
        #expect(UIMagnet.at(a.value, marks: marks, options: options).label == "Band")
        #expect(UIMagnet.stops(marks, options: options) == [40, 60])
    }
    @Test func smoothedFlickPassesThroughAndPauseForgetsItsVelocity() {
        let options = UIMagnet.Options(range: 0...100, pixels: 240)
        let marks: [UIMagnet.Mark] = [.point(50)]
        let start = UIMagnet.resolve(0, marks: marks, options: options, at: 0)
        let flick = UIMagnet.resolve(
            49, marks: marks, state: start.state, options: options, at: 0.01)
        #expect(flick.fast && flick.value == 49 && flick.snapped == nil)
        let pause = UIMagnet.resolve(49, marks: marks, state: flick.state, options: options, at: 1)
        #expect(!pause.fast && pause.value == 50 && pause.captured)
        let broad: [UIMagnet.Mark] = [.point(50, radius: 100)]
        let captured = UIMagnet.resolve(50, marks: broad, options: options, at: 0)
        let released = UIMagnet.resolve(
            70, marks: broad, state: captured.state, options: options, at: 0.01)
        #expect(released.fast && released.released && released.snapped == nil)
    }
    @Test func bypassSkipsBothCaptureAndViscosityAndCoarseRadiiAreLarger() {
        let fine = UIMagnet.Options(range: 0...100, pixels: 240)
        let coarse = UIMagnet.Options(range: 0...100, pixels: 240, radius: 12, release: 26)
        let marks: [UIMagnet.Mark] = [.point(50)]
        let mouse = UIMagnet.resolve(54, marks: marks, options: fine)
        let touch = UIMagnet.resolve(54, marks: marks, options: coarse)
        #expect(mouse.snapped == nil && touch.value == 50)
        let bypass = UIMagnet.resolve(
            52, marks: marks, state: touch.state, options: coarse, bypass: true)
        #expect(bypass.value == 52 && bypass.released && bypass.snapped == nil)
        let inside: [UIMagnet.Mark] = [.zone(from: 40, to: 60, pull: .inside)]
        let free = UIMagnet.resolve(40, marks: inside, options: fine, bypass: true)
        let sticky = UIMagnet.resolve(40, marks: inside, options: fine)
        #expect(free.value == 40 && sticky.value > 40)
    }
    @Test func sourceFixtureAndKeyboardUseTheExactMarksWithoutPointerCapture() {
        var demo = UIMagnetSliderDemo()
        #expect(
            demo.volume.value == 30 && demo.volume.bounds.maximum == 150
                && demo.volume.bounds.step == 1)
        #expect(
            demo.price.lower.value == 240 && demo.price.upper.value == 760
                && demo.price.minGap == 50)
        #expect(demo.volume.stops == [0, 25, 40, 50, 60, 75, 100])
        _ = demo.volume.key(.pageUp, at: 0, reducedMotion: true)
        #expect(demo.volume.value == 40 && demo.volume.currentLabel == "Recommended 40–60%")
        #expect(demo.volume.lastSnap == nil && demo.snapStatus == "Free")
        _ = demo.volume.key(.right, at: 1, reducedMotion: true)
        #expect(demo.volume.value == 41)
        _ = demo.volume.key(.right, at: 2, command: true, reducedMotion: true)
        #expect(demo.volume.value == 50)
        _ = demo.volume.setValue(100, at: 3, reducedMotion: true)
        _ = demo.volume.key(.pageUp, at: 4, reducedMotion: true)
        #expect(demo.volume.value == 115)
        _ = demo.volume.key(.end, at: 5, reducedMotion: true)
        #expect(demo.volume.value == 150)
        _ = demo.setPull(.inside)
        #expect(demo.pull == .inside && demo.volume.stops == [0, 25, 40, 50, 60, 75, 100])
    }
    @Test func touchCaptureFeedbackDebouncesToTheLatestMarkAndPublishesOnce() {
        var model = UIMagnetSliderDemo().volume
        _ = model.advance(at: 0, visible: true)
        _ = model.beginDrag(rawValue: 99, pixels: 300, at: 0, touch: true)
        #expect(model.value == 100 && model.hapticRevision == 1 && model.announcementRevision == 0)
        _ = model.drag(rawValue: 74, pixels: 300, at: 0.2, touch: true)
        #expect(model.value == 75 && model.hapticRevision == 2)
        _ = model.advance(at: 0.54, visible: true)
        #expect(model.announcementRevision == 0)
        _ = model.advance(at: 0.56, visible: true)
        #expect(model.announcement == "Snapped to 75%" && model.announcementRevision == 1)
        _ = model.advance(at: 0.8, visible: true)
        #expect(model.announcementRevision == 1)
        model.endDrag(at: 0.8)
        #expect(model.lastSnap?.value == 75)
    }
    @Test func releasedOrInterruptedMarksCannotPublishStaleSnapAnnouncements() {
        var model = UIMagnetSliderDemo().volume
        _ = model.beginDrag(rawValue: 99, pixels: 300, at: 0)
        _ = model.drag(rawValue: 114, pixels: 300, at: 0.2, option: true)
        _ = model.advance(at: 0.5, visible: true)
        #expect(model.value == 114 && model.lastSnap == nil && model.announcementRevision == 0)
        model.endDrag(at: 0.6)
        _ = model.beginDrag(rawValue: 100, pixels: 300, at: 1)
        _ = model.advance(at: 1.1, visible: false)
        _ = model.advance(at: 2, visible: true)
        #expect(
            model.announcementRevision == 0 && model.nextDeadline == nil && !model.isDragging
                && !model.isAnimating)
    }
    @Test func nativeSettleIsFiniteHiddenAndReducedMotionNeedNoFrames() {
        var model = UIMagnetSliderDemo().volume
        _ = model.advance(at: 0, visible: true)
        _ = model.beginDrag(rawValue: 99, pixels: 300, at: 0)
        #expect(model.value == 100 && model.shownValue == 30 && model.isAnimating)
        _ = model.advance(at: 0.1, visible: true)
        #expect(model.shownValue > 30 && model.shownValue < 100)
        model.endDrag(at: 0.1)
        _ = model.advance(at: 0.5, visible: true)
        #expect(model.shownValue == 100 && model.thumbScale == 1 && !model.isAnimating)
        _ = model.beginDrag(rawValue: 25, pixels: 300, at: 1, reducedMotion: true)
        _ = model.advance(at: 1, visible: true, reducedMotion: true)
        #expect(model.value == 25 && model.shownValue == 25 && !model.isAnimating)
        _ = model.drag(
            rawValue: 30, pixels: 300, at: 1.1, additionalTouches: 1, reducedMotion: true)
        #expect(model.value == 30 && model.lastSnap == nil)
    }
    @Test func priceRangeHonorsMinimumGapAndCapturesTheOtherThumbBoundary() {
        var price = UIMagnetSliderDemo().price
        _ = price.key(.pageUp, thumb: .lower, at: 0, reducedMotion: true)
        #expect(price.lower.value == 250 && price.upper.value == 760)
        _ = price.beginDrag(.lower, rawValue: 709, pixels: 300, at: 1, reducedMotion: true)
        #expect(price.lower.value == 710 && price.lower.currentLabel == "Closest allowed")
        _ = price.drag(rawValue: 900, pixels: 300, at: 2, option: true, reducedMotion: true)
        #expect(price.lower.value == 710 && price.upper.value - price.lower.value >= 50)
        price.endDrag(at: 3, reducedMotion: true)
        #expect(price.lower.currentLabel == nil)
        _ = price.setValue(0, thumb: .upper, at: 4, reducedMotion: true)
        #expect(price.upper.value == 760)
        let before = price.lower.value
        let stale = price.setValue(0, thumb: .lower, at: 3)
        let invalid = price.beginDrag(.upper, rawValue: .nan, pixels: 300, at: 5)
        #expect(!stale && !invalid && price.lower.value == before && price.dragging == nil)
    }
    @Test func drawingKeepsHitGeometrySharedAndNamesAllThreeNativeSliders() {
        let demo = UIMagnetSliderDemo(),
            volume = UISliderLayout(
                track: Rect(28, 73, 278, 6), hitRect: Rect(20, 60, 294, 32), thumbDiameter: 16)
        var drawing = DrawingList<ControlAction>(width: 334, height: 350)
        demo.volume.drawTrack(id: "volume", label: "Volume", in: volume, into: &drawing)
        demo.price.drawTrack(
            id: "price", label: "Price", in: UISliderLayout(in: Rect(20, 200, 294, 32)),
            into: &drawing)
        #expect(drawing.hits.count == 3)
        #expect(
            drawing.hits.map(\.keyboardID) == [
                "slider:volume", "slider:price.lower", "slider:price.upper",
            ])
        #expect(
            drawing.hits.map(\.accessibilityLabel) == ["Volume", "Minimum price", "Maximum price"])
        #expect(
            drawing.hits.allSatisfy {
                $0.slider != nil && $0.rect.x >= 20 && $0.rect.x + $0.rect.width <= 314
            })
        #expect(drawing.hits[0].slider?.maximum == 150 && drawing.hits[1].slider?.step == 10)
        #expect(
            drawing.commands.contains {
                if case .rounded(_, _, let color) = $0 {
                    return color.role == .accent && color.a == 0.22
                }
                return false
            })
    }
    @Test func rangeGapMayFitOffGridWithoutLyingAboutItsAccessibilityValue() {
        let fitted = UIMagnetRangeSlider(
            lower: 3, upper: 3, range: 0...10, step: 3, minGap: 2, marks: [])
        #expect(fitted.lower.value == 3 && fitted.upper.value == 5)
        #expect(fitted.upper.configuration.value == 5 && !fitted.upper.configuration.snapsToStep)
        var clamped = UIMagnetRangeSlider(
            lower: 3, upper: 6, range: 0...10, step: 3, minGap: 2, marks: [])
        _ = clamped.beginDrag(
            .lower, rawValue: 6, pixels: 240, at: 0, option: true, reducedMotion: true)
        #expect(clamped.lower.value == 4 && clamped.lower.configuration.value == 4)
        var drawing = DrawingList<ControlAction>(width: 300, height: 100)
        clamped.drawTrack(
            id: "range", label: "Range", in: UISliderLayout(in: Rect(0, 30, 300, 32)),
            into: &drawing)
        #expect(drawing.hits[0].slider?.value == 4 && drawing.hits[0].value == "4.0")
    }
    @Test func rangesNarrowerThanOneUseTheWholeTrackForPresentation() {
        let range = UIMagnetRangeSlider(
            lower: 0.125, upper: 0.375, range: 0...0.5, step: 0.125, minGap: 0.125, marks: [])
        let layout = UISliderLayout(track: Rect(10, 30, 100, 4), hitRect: Rect(0, 16, 120, 32))
        var drawing = DrawingList<ControlAction>(width: 120, height: 80)
        range.drawTrack(id: "range", label: "Range", in: layout, into: &drawing)
        let centers = drawing.commands.compactMap { command -> Double? in
            if case let .ellipse(rect, ink) = command, ink.role == .text {
                return rect.x + rect.width / 2
            }
            return nil
        }
        #expect(centers == [35, 85])
    }
    @Test func bubblePresenceEntersExitsAndReversesWithFiniteHostClockedPoses() {
        var model = UIMagnetSliderDemo().volume
        _ = model.setValue(100, at: 0, reducedMotion: true)
        _ = model.advance(at: 0, visible: true, focused: true)
        #expect(model.bubbleLabel == "100%, no boost" && model.bubblePose(at: 0).opacity == 0)
        _ = model.advance(at: 0.1, visible: true, focused: true)
        let entering = model.bubblePose(at: 0.1)
        #expect(
            entering.opacity > 0 && entering.opacity < 1 && entering.scale > 0.9
                && entering.scale < 1)
        _ = model.advance(at: 0.25, visible: true, focused: true)
        #expect(model.bubblePose(at: 0.25).opacity == 1 && !model.isAnimating)
        _ = model.advance(at: 0.3, visible: true, focused: false)
        _ = model.advance(at: 0.35, visible: true, focused: false)
        let exiting = model.bubblePose(at: 0.35)
        #expect(exiting.opacity > 0 && exiting.opacity < 1 && model.bubbleLabel == "100%, no boost")
        _ = model.advance(at: 0.4, visible: true, focused: false)
        #expect(model.bubbleLabel == nil && !model.isAnimating && model.nextDeadline == nil)
        _ = model.advance(at: 0.45, visible: true, focused: true)
        _ = model.advance(at: 0.5, visible: true, focused: false)
        let before = model.bubblePose(at: 0.52)
        _ = model.advance(at: 0.52, visible: true, focused: true)
        #expect(abs(model.bubblePose(at: 0.52).opacity - before.opacity) < 0.000001)
        _ = model.advance(at: 1, visible: false, focused: false)
        #expect(model.bubbleLabel == nil && !model.isAnimating && model.nextDeadline == nil)
    }
    @Test func changedBubbleLabelsReflowWithinBothTrackEdgesAndReduceMotionSnapsPresence() {
        var model = UIMagnetSlider(value: 100, marks: [.point(100, label: "Short")])
        _ = model.advance(at: 0, visible: true, focused: true, reducedMotion: true)
        let layout = UISliderLayout(
            track: Rect(8, 60, 164, 6), hitRect: Rect(0, 47, 180, 32), thumbDiameter: 16)
        let short = model.bubbleLayout(at: 172, in: layout, time: 0, reducedMotion: true)
        #expect(short?.pose.opacity == 1 && short?.pose.scale == 1 && !model.isAnimating)
        let label = "A much longer labelled recommendation, including café 👩🏽‍💻 and the final words."
        model.replaceMarks([.point(100, label: label)])
        _ = model.advance(at: 1, visible: true, focused: true, reducedMotion: true)
        let long = model.bubbleLayout(at: 172, in: layout, time: 1, reducedMotion: true)
        #expect(
            long != nil && long!.lines.count > 1 && long!.lines.last?.contains("words.") == true)
        #expect(long!.rect.x >= 0 && long!.rect.x + long!.rect.width <= 180)
        let left = model.bubbleLayout(at: 8, in: layout, time: 1, reducedMotion: true)
        #expect(left!.rect.x >= 0 && left!.rect.x + left!.rect.width <= 180)
        _ = model.advance(at: 2, visible: true, focused: false, reducedMotion: true)
        #expect(
            model.bubbleLabel == nil
                && model.bubbleLayout(at: 8, in: layout, time: 2, reducedMotion: true) == nil
                && !model.isAnimating)
    }
    @Test func sharedRollingReadoutIsFiniteAndSnapsWhenHiddenOrMotionIsReduced() {
        var model = UIMagnetSliderDemo().volume
        _ = model.advance(at: 0, visible: true)
        _ = model.setValue(150, at: 1)
        #expect(
            model.previousFormattedValue == "30%" && model.numberProgress(at: 1) == 0
                && model.isAnimating)
        var drawing = DrawingList<ControlAction>(width: 150, height: 60)
        let rect = Rect(20, 30, 100, 20)
        model.drawReadout(in: rect, at: 1.2, into: &drawing)
        #expect(
            drawing.commands.contains { command in
                if case let .centerText(box, text, _, _, _) = command {
                    return text.first?.wholeNumberValue != nil && abs(box.y - rect.y) > 0.01
                }
                return false
            })
        _ = model.advance(at: 1.41, visible: true)
        #expect(
            model.numberProgress(at: 1.41) == 1 && model.previousFormattedValue == "150%"
                && !model.isAnimating && model.nextDeadline == nil)
        _ = model.setValue(25, at: 2, reducedMotion: true)
        #expect(model.numberProgress(at: 2, reducedMotion: true) == 1 && !model.isAnimating)
        _ = model.setValue(50, at: 3)
        _ = model.advance(at: 3.05, visible: false)
        _ = model.advance(at: 4, visible: true)
        #expect(
            model.numberProgress(at: 4) == 1 && model.previousFormattedValue == "50%"
                && !model.isAnimating && model.nextDeadline == nil)
    }
    @Test func pointerFocusHidesTheReleasedBubbleUntilKeyboardInteraction() {
        var model = UIMagnetSliderDemo().volume
        _ = model.setValue(100, at: 0, reducedMotion: true)
        _ = model.advance(at: 0, visible: true, focused: true, reducedMotion: true)
        _ = model.beginDrag(rawValue: 100, pixels: 300, at: 1, reducedMotion: true)
        model.endDrag(at: 1.1, reducedMotion: true)
        _ = model.advance(at: 1.2, visible: true, focused: true, reducedMotion: true)
        #expect(model.bubbleLabel == nil)
        _ = model.key(.left, at: 2, reducedMotion: true)
        _ = model.key(.right, at: 2.1, reducedMotion: true)
        #expect(
            model.bubbleLabel == "100%, no boost"
                && model.bubblePose(at: 2.1, reducedMotion: true).opacity == 1 && !model.isAnimating
        )
    }
}
