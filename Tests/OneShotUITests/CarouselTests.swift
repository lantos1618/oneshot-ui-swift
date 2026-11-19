import Testing
import OneShotUI
import CoreText

struct CarouselTests {
    private func model(count: Int = 5) -> UICarousel {
        UICarousel(
            slides: (0..<count).map {
                .init(
                    imagePath: "slide-\($0).png", imageDescription: "Artwork \($0)",
                    title: "Slide \($0)", caption: "Caption \($0)")
            })
    }
    @Test func longTitleWrapUsesTheRenderedBoldFontInBothBreakpoints() {
        for compact in [false, true] {
            for width in stride(from: 180.0, through: 400.0, by: 11) {
                var carousel = UICarousel(slides: [
                    .init(
                        imagePath: nil, imageDescription: "Art",
                        title: "WWWW pricing benchmarks and yearly commitment 2026")
                ])
                carousel.prepare(width: width, compact: compact)
                carousel.advance(at: 0, visible: true, reducedMotion: true)
                var list = DrawingList<ControlAction>(width: width, height: 400)
                carousel.draw(
                    id: "carousel", in: Rect(0, 0, width, carousel.height(width: width)), at: 0,
                    compact: compact, reducedMotion: true, into: &list)
                let lines = list.commands.compactMap {
                    command -> (Rect, [StyledTextRun], Double)? in
                    if case .styledText(let rect, let runs, let size, _) = command {
                        return (rect, runs, size)
                    }
                    return nil
                }
                #expect(!lines.isEmpty)
                for (rect, runs, size) in lines {
                    let line = CTLineCreateWithAttributedString(
                        TextTypography.attributed(runs, size: size))
                    #expect(CTLineGetTypographicBounds(line, nil, nil, nil) <= rect.width + 0.001)
                }
            }
        }
    }
    @Test func arrowsDotsAndExtremeIndicesWrapLikeTheSource() {
        var carousel = model()
        let changed = carousel.select(-1, at: 1, reducedMotion: true)
        #expect(changed && carousel.selectedIndex == 4 && carousel.position == 4)
        _ = carousel.key(.right, at: 2, reducedMotion: true)
        #expect(carousel.selectedIndex == 0)
        _ = carousel.key(.left, at: 3, reducedMotion: true)
        #expect(carousel.selectedIndex == 4)
        _ = carousel.select(12, at: 4, reducedMotion: true)
        #expect(carousel.selectedIndex == 2)
        _ = carousel.select(Int.min, at: 5, reducedMotion: true)
        #expect(carousel.selectedIndex == ((Int.min % 5) + 5) % 5)
        _ = carousel.select(Int.max, at: 6, reducedMotion: true)
        #expect(carousel.selectedIndex == Int.max % 5)
    }
    @Test func wheelSelectionUsesSlideWidthPlusTwelveAndSnapsAfterAnIdleDeadline() {
        var carousel = model()
        let bounds = Rect(0, 0, 300, carousel.height(width: 300)), pitch = 312.0
        #expect(carousel.layout(in: bounds).pitch == pitch)
        let moved = carousel.scroll(by: pitch * 0.6, in: bounds, at: 10)
        #expect(moved && abs(carousel.position - 0.6) < 0.0001 && carousel.selectedIndex == 1)
        #expect(carousel.nextDeadline == 10.12)
        carousel.advance(at: 10.11)
        #expect(abs(carousel.position - 0.6) < 0.0001)
        carousel.advance(at: 10.12)
        #expect(
            carousel.nextDeadline == nil && carousel.targetIndex == 1
                && carousel.isAnimating(at: 10.13))
        carousel.advance(at: 12)
        #expect(abs(carousel.position - 1) < 0.0001 && !carousel.isAnimating(at: 12))
        let invalid = carousel.scroll(by: .nan, in: bounds, at: 13)
        #expect(!invalid && carousel.nextDeadline == nil)
        _ = carousel.scroll(by: 100_000, in: bounds, at: 14, reducedMotion: true)
        #expect(carousel.position == 4)
        let beyond = carousel.scroll(by: 10, in: bounds, at: 15)
        #expect(!beyond && carousel.position == 4)
    }
    @Test func verticalTouchIntentPassesToThePageAndSidewaysInputSnapsWithoutMouseGrab() {
        var carousel = model()
        let bounds = Rect(0, 0, 300, carousel.height(width: 300))
        let mouse = carousel.beginPointer(x: 250, y: 50, in: bounds, at: 1, kind: .mouse)
        #expect(!mouse && !carousel.isDragging)
        _ = carousel.beginPointer(x: 250, y: 50, in: bounds, at: 2)
        let vertical = carousel.movePointer(x: 254, y: 90, in: bounds, at: 2.1)
        let verticalEnd = carousel.endPointer(at: 2.2)
        #expect(!vertical && !verticalEnd && carousel.position == 0)
        _ = carousel.beginPointer(x: 250, y: 50, in: bounds, at: 3)
        let sideways = carousel.movePointer(x: 70, y: 54, in: bounds, at: 3.1)
        #expect(sideways && carousel.isDragging && carousel.selectedIndex == 1)
        let ended = carousel.endPointer(at: 3.2, reducedMotion: true)
        #expect(ended && !carousel.isDragging && carousel.position == 1)
        _ = carousel.beginPointer(x: 150, y: 50, in: bounds, at: 4)
        let tap = carousel.endPointer(at: 4.1)
        #expect(!tap && carousel.position == 1)
    }
    @Test func visibilityAndReducedMotionFinishFiniteWorkWithoutAutoplay() {
        var carousel = model()
        carousel.advance(at: 100, visible: false)
        #expect(!carousel.hasEntered && !carousel.isAnimating(at: 100))
        carousel.advance(at: 101)
        #expect(carousel.hasEntered && carousel.isAnimating(at: 101.1))
        carousel.advance(at: 102)
        #expect(
            !carousel.isAnimating(at: 102) && carousel.position == 0 && carousel.nextDeadline == nil
        )
        _ = carousel.select(4, at: 103)
        carousel.advance(at: 103.05)
        #expect(carousel.position > 0 && carousel.position < 4)
        carousel.advance(at: 104, visible: false)
        #expect(
            carousel.position == 4 && carousel.selectedIndex == 4 && !carousel.isAnimating(at: 104))
        carousel.advance(at: 200)
        #expect(
            carousel.position == 4 && carousel.nextDeadline == nil && !carousel.isAnimating(at: 200)
        )
        _ = carousel.select(2, at: 201, reducedMotion: true)
        #expect(carousel.position == 2 && !carousel.isAnimating(at: 201, reducedMotion: true))
    }
    @Test func drawingExposesCurrentSlideAndSourceControlsAtSharedFrames() {
        var carousel = model()
        carousel.prepare(width: 300, compact: false)
        _ = carousel.select(2, at: 1, reducedMotion: true)
        let bounds = Rect(10, 20, 300, carousel.height(width: 300))
        var list = DrawingList<ControlAction>(width: 320, height: 220)
        carousel.draw(
            id: "carousel", in: bounds, at: 2, focused: "carousel.dot.2", compact: false,
            reducedMotion: true, into: &list)
        #expect(list.hits.count == 8 && list.hits.allSatisfy { bounds.contains($0.rect) })
        #expect(
            list.hits.first { $0.value == "carousel.track" }?.accessibilityLabel?.contains(
                "Slide 3 of 5. Slide 2. Caption 2. Artwork 2") == true)
        #expect(
            list.hits.first { $0.value == "carousel.previous" }?.accessibilityLabel
                == "Previous slide")
        #expect(list.hits.first { $0.value == "carousel.next" }?.accessibilityLabel == "Next slide")
        #expect(
            list.hits.filter { $0.accessibilityChecked == true }.map(\.value) == ["carousel.dot.2"])
        #expect(carousel.layout(in: bounds, compact: false).previous.width == 36)
        let coarse = carousel.layout(
            in: Rect(0, 0, 300, carousel.height(width: 300, coarse: true)), coarse: true)
        #expect(coarse.dots.allSatisfy { $0.height == 32 })
        #expect(
            list.commands.contains {
                if case .styledText(_, let runs, _, _) = ($0) {
                    return runs.map(\.text).joined() == "Slide 2"
                }
                return false
            })
    }
    @Test func movingTrackDrawsAtMostTwoContentFramesAndResizingRetainsLogicalPosition() {
        var carousel = model(count: 200)
        let bounds = Rect(0, 0, 300, carousel.height(width: 300))
        _ = carousel.scroll(by: 312 * 1.25, in: bounds, at: 1)
        var list = DrawingList<ControlAction>(width: 300, height: 200)
        carousel.draw(id: "carousel", in: bounds, at: 1.1, into: &list)
        let frames = list.commands.compactMap { command -> Rect? in
            if case .image(let rect, _) = command { return rect }
            return nil
        }
        #expect(frames.count == 2 && frames.allSatisfy { $0.width == 300 && $0.height == 150 })
        #expect(abs(frames[1].x - frames[0].x - 312) < 0.0001)
        #expect(list.commands.count < 150 && list.hits.count < 20)
        let larger = Rect(0, 0, 600, carousel.height(width: 600))
        #expect(carousel.position == 1.25 && carousel.layout(in: larger).pitch == 612)
    }
    @Test func customNativeContentAndEmptyOrInvalidGeometryStayBounded() {
        var carousel = model(count: 1)
        carousel.prepare(width: 200)
        let bounds = Rect(0, 0, 200, carousel.height(width: 200))
        var seen: [Int] = [], list = DrawingList<ControlAction>(width: 200, height: 150)
        carousel.draw(
            id: "custom", in: bounds, at: 1, reducedMotion: true,
            content: { index, frame, buffer in
                seen.append(index)
                buffer.fill(frame, .accent)
            }, into: &list)
        #expect(
            seen == [0]
                && !list.commands.contains {
                    if case .image = $0 { return true }
                    return false
                })
        var empty = model(count: 0)
        let changed = empty.select(1, at: 1)
        #expect(!changed && !empty.isAnimating(at: 1) && empty.height(width: .nan) == 0)
        var hidden = DrawingList<ControlAction>(width: 100, height: 100)
        empty.draw(id: "empty", in: Rect(0, 0, .nan, 100), at: 1, into: &hidden)
        #expect(hidden.commands.isEmpty && hidden.hits.isEmpty)
        let badScroll = carousel.scroll(by: 10, in: Rect(0, 0, 100, 1), at: 2)
        #expect(!badScroll)
    }
    @Test func tinyPositiveHeightClipsAllDrawingAndOmitsUndersizedArrowChrome() {
        var carousel = model()
        let bounds = Rect(0, 0, 300, 29)
        carousel.prepare(width: 300)
        var list = DrawingList<ControlAction>(width: 300, height: 29)
        carousel.draw(
            id: "tiny", in: bounds, at: 1, focused: "tiny.previous", reducedMotion: true,
            into: &list)
        if case .clip(let clip) = list.commands.first {
            #expect(clip == bounds)
        } else {
            Issue.record("Every carousel draw must establish its caller bounds clip")
        }
        if case .unclip = list.commands.last {
        } else {
            Issue.record("The caller bounds clip must be balanced")
        }
        #expect(
            !list.commands.contains {
                if case .rotatedIcon = $0 { return true }
                return false
            })
        #expect(
            !list.commands.contains {
                if case .ellipse = $0 { return true }
                return false
            })
        #expect(!list.hits.contains { $0.value == "tiny.previous" || $0.value == "tiny.next" })
        #expect(list.hits.allSatisfy { bounds.contains($0.rect) })
        var depth = 0
        for command in list.commands {
            switch command {
            case .clip, .clipRounded: depth += 1
            case .unclip: depth -= 1
            default: break
            }
            #expect(depth >= 0)
        }
        #expect(depth == 0)
    }

}
