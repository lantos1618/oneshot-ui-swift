import Testing
import OneShotUI

struct ImageCompareTests {
    private func fixture(position: Double = 50) -> UIImageCompare {
        UIImageCompare(
            before: .init(
                path: "before.png", description: "Grayscale mountain landscape",
                aspectRatio: 4.0 / 3),
            after: .init(
                path: "after.png", description: "Warm-colored mountain landscape",
                aspectRatio: 4.0 / 3),
            position: position
        )
    }

    @Test func clippingNeverResizesOrMovesEitherImage() {
        var model = fixture()
        let bounds = Rect(20, 30, 300, 300), first = model.layout(in: bounds)
        _ = model.setPosition(25)
        let quarter = model.layout(in: bounds)
        _ = model.setPosition(75)
        let threeQuarters = model.layout(in: bounds)
        #expect(first.frame == Rect(20, 67.5, 300, 225))
        #expect(
            first.beforeImage == quarter.beforeImage
                && quarter.beforeImage == threeQuarters.beforeImage)
        #expect(
            first.afterImage == quarter.afterImage && quarter.afterImage == threeQuarters.afterImage
        )
        #expect(quarter.beforeClip.width == 75 && threeQuarters.beforeClip.width == 225)
        #expect(bounds.contains(threeQuarters.frame))
    }

    @Test func mouseCaptureWorksAnywhereAndClampsDraggingBeyondBothEnds() {
        var model = fixture()
        let bounds = Rect(10, 20, 300, 225)
        let began = model.beginPointer(x: 70, y: 100, in: bounds)
        #expect(began && model.isDragging && model.position == 20)
        let moved = model.movePointer(x: 500, y: 100, in: bounds)
        #expect(moved && model.position == 100)
        _ = model.movePointer(x: -500, y: 100, in: bounds)
        #expect(model.position == 0)
        model.cancelPointer()
        #expect(!model.isDragging)
        let ignored = model.movePointer(x: 200, y: 100, in: bounds)
        #expect(!ignored && model.position == 0)
    }

    @Test func touchVerticalIntentLeavesThePageFreeAndSidewaysIntentCaptures() {
        var model = fixture()
        let bounds = Rect(0, 0, 300, 225)
        let pending = model.beginPointer(x: 30, y: 60, in: bounds, kind: .touch)
        #expect(!pending && !model.isDragging)
        let vertical = model.movePointer(x: 32, y: 90, in: bounds)
        #expect(!vertical && !model.isDragging && model.position == 50)
        let cancelledTap = model.endPointer(x: 32, y: 90, in: bounds)
        #expect(!cancelledTap && model.position == 50)
        _ = model.beginPointer(x: 30, y: 60, in: bounds, kind: .touch)
        let sideways = model.movePointer(x: 60, y: 62, in: bounds)
        #expect(sideways && model.isDragging && model.position == 20)
        _ = model.endPointer(x: 60, y: 62, in: bounds)
        #expect(!model.isDragging)
        _ = model.beginPointer(x: 240, y: 60, in: bounds, kind: .touch)
        let tap = model.endPointer(x: 240, y: 60, in: bounds)
        #expect(tap && model.position == 80)
    }

    @Test func introUsesOnlyVisibleTimeAndInputFreezesItsCurrentPosition() {
        var model = fixture()
        model.advance(at: 100, visible: false)
        #expect(!model.hasEntered && !model.isAnimating)
        model.advance(at: 101)
        model.advance(at: 101.35)
        #expect(abs(model.displayedPosition - 66.5) < 0.00001)
        model.advance(at: 102, visible: false)
        model.advance(at: 900, visible: true)
        #expect(abs(model.displayedPosition - 66.5) < 0.00001)
        _ = model.key(.right)
        #expect(abs(model.position - 71.5) < 0.00001 && !model.isAnimating)
        model.advance(at: 901)
        #expect(abs(model.position - 71.5) < 0.00001)

        var completed = fixture()
        completed.advance(at: 0)
        completed.advance(at: 2)
        #expect(completed.displayedPosition == 50 && !completed.isAnimating)
        var reduced = fixture()
        reduced.advance(at: 0, reducedMotion: true)
        #expect(reduced.displayedPosition == 50 && !reduced.isAnimating)
    }

    @Test func keyboardAndNativeSliderValuesShareFivePercentLimits() {
        var model = fixture()
        _ = model.key(.home)
        #expect(model.position == 0)
        _ = model.key(.left)
        #expect(model.position == 0)
        _ = model.key(.right)
        #expect(model.position == 5 && model.sliderValue.step == 5)
        _ = model.key(.end)
        #expect(model.position == 100)
        _ = model.key(.right)
        #expect(model.position == 100)
        _ = model.setPosition(model.sliderValue.adjusting(by: -1).value)
        #expect(model.position == 95)
        let invalid = model.setPosition(.nan)
        #expect(!invalid && model.position == 95)
    }

    @Test func drawingKeepsImageDescriptionsAndASingleNativeSlider() {
        var model = fixture(position: 25)
        _ = model.setPosition(25)
        var list = DrawingList<ControlAction>(width: 300, height: 225)
        model.draw(id: "media.compare", in: Rect(0, 0, 300, 225), focused: true, into: &list)
        let images = list.commands.compactMap { command -> (Rect, String)? in
            if case .image(let rect, let path) = command { return (rect, path) }
            return nil
        }
        #expect(images.count == 2 && images.map { $0.1 } == ["after.png", "before.png"])
        #expect(images[0].0 == images[1].0)
        let sliders = list.hits.filter { $0.slider != nil }
        #expect(sliders.count == 1 && sliders[0].keyboardID == "slider:media.compare")
        #expect(
            sliders[0].slider?.value == 25 && sliders[0].slider?.minimum == 0
                && sliders[0].slider?.maximum == 100)
        #expect(
            list.hits.contains {
                $0.accessibilityLabel == "Before image, Grayscale mountain landscape"
            })
        #expect(
            list.hits.contains {
                $0.accessibilityLabel == "After image, Warm-colored mountain landscape"
            })
        #expect(list.hits.allSatisfy { Rect(0, 0, 300, 225).contains($0.rect) })
    }
}
