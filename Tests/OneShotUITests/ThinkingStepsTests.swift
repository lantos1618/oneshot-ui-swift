import Testing
import OneShotUI
import Foundation
#if canImport(CoreText)
    import CoreText
#endif

struct ThinkingStepsTests {
    private var fixture: [UIThinkingStep] {
        [
            .init("Read", detail: "Read the request", duration: 1),
            .init(
                "Search", detail: "Find supporting evidence", sources: ["Docs", "Release notes"],
                duration: 2),
        ]
    }

    @Test func hostVisibilityPausesTheClockAndReplayClearsCompletion() {
        var model = UIThinkingSteps(steps: fixture, autoPlay: true)
        model.advance(at: 100, visible: false)
        #expect(!model.hasStarted && model.current == -1)
        model.advance(at: 101)
        model.advance(at: 101.5)
        #expect(model.elapsed == 0.5 && model.current == 0 && model.isRunning)
        model.advance(at: 102, visible: false)
        model.advance(at: 900, visible: false)
        model.advance(at: 901, visible: true)
        #expect(model.elapsed == 0.5 && model.current == 0)
        model.advance(at: 902)
        #expect(model.elapsed == 1.5 && model.current == 1 && model.times == [1])
        model.advance(at: 903.5)
        #expect(model.completed && !model.isAnimating && model.times == [1, 2])
        let inspected = model.selectCompleted(0)
        #expect(inspected && model.selectedIndex == 0)
        model.replay(at: 910)
        #expect(
            model.current == 0 && model.elapsed == 0 && model.times.isEmpty
                && model.selectedIndex == nil && model.isRunning)
        model.advance(at: 909)
        model.advance(at: .nan)
        #expect(model.elapsed == 0)
    }

    @Test func detailWordsPrecedeSourceChipsAndCompletedWorkCanBeInspectedDuringPlayback() {
        let steps = [
            UIThinkingStep(
                "First", detail: "Read these words", sources: ["Docs", "Notes"], duration: 1),
            UIThinkingStep("Second", detail: "Still running", duration: 2),
        ]
        var model = UIThinkingSteps(steps: steps, autoPlay: true)
        model.replay(at: 0)
        model.advance(at: 0.06)
        #expect(model.visibleWordCount == 1 && model.visibleSourceCount == 0)
        model.advance(at: 0.12)
        #expect(model.visibleWordCount == 3 && model.visibleSourceCount == 0)
        model.advance(at: 0.4)
        #expect(model.visibleSourceCount == 1)
        model.advance(at: 1.01)
        #expect(model.current == 1 && model.status(at: 0) == .done)
        let selected = model.selectCompleted(0)
        #expect(selected && model.isRunning && model.selectedIndex == 0)
        #expect(model.visibleWordCount == 3 && model.visibleSourceCount == 2)
        let invalid = model.selectCompleted(1)
        #expect(!invalid && model.selectedIndex == 0)
        let deselected = model.selectCompleted(0)
        #expect(deselected && model.selectedIndex == nil)
    }

    @Test func reducedMotionCompletesWithoutTimersAndAutoCollapseUsesVisibleTime() {
        var reduced = UIThinkingSteps(steps: fixture, autoPlay: true, autoCollapse: true)
        reduced.advance(at: 0, reducedMotion: true)
        #expect(reduced.completed && !reduced.isRunning && !reduced.isOpen && !reduced.isAnimating)
        #expect(reduced.elapsed == 0 && reduced.times == [0, 0])

        var model = UIThinkingSteps(steps: fixture, autoPlay: true, autoCollapse: true)
        model.advance(at: 0)
        model.advance(at: 3)
        #expect(model.completed && model.isOpen && model.isAnimating)
        model.advance(at: 3.5)
        model.advance(at: 4, visible: false)
        model.advance(at: 100, visible: true)
        #expect(model.isOpen)
        model.advance(at: 101)
        #expect(!model.isOpen && !model.isAnimating)
    }

    @Test func expandedHeightStaysStableAcrossTypingInspectionAndReplay() {
        let steps = [
            UIThinkingStep("Short", detail: "Brief detail.", duration: 1),
            UIThinkingStep(
                "Long",
                detail: String(repeating: "All the evidence stays readable. ", count: 10)
                    + "endmarker",
                sources: ["A very long source label that needs wrapping", "Second source"],
                duration: 2),
        ]
        var model = UIThinkingSteps(steps: steps, autoPlay: true)
        for width in [180.0, 294, 700] {
            model.prepare(width: width)
            let initial = model.expandedHeight(width: width)
            model.replay(at: 0)
            model.advance(at: 0.4)
            #expect(model.expandedHeight(width: width) == initial)
            model.advance(at: 100)
            let selected = model.selectCompleted(1)
            #expect(selected && model.expandedHeight(width: width) == initial)
            let bounds = Rect(0, 0, width, initial)
            let geometry = model.layout(in: bounds)
            #expect(geometry.detail.map { bounds.contains($0) } == true)
            var list = DrawingList<ControlAction>(width: width, height: initial)
            model.draw(id: "thought", in: bounds, into: &list)
            let text = list.commands.compactMap { command -> String? in
                if case .text(_, let value, _, _, _) = command { return value }
                return nil
            }.joined()
            #expect(text.contains("endmarker"))
            #expect(
                list.hits.contains {
                    $0.accessibilityLabel == "Source, A very long source label that needs wrapping"
                })
            #expect(
                list.hits.contains {
                    $0.value == "thought.detail"
                        && $0.accessibilityLabel?.contains("endmarker") == true
                })
            model.toggleOpen()
            #expect(model.height(width: width) == 40)
            var closed = DrawingList<ControlAction>(width: width, height: initial)
            model.draw(id: "thought", in: bounds, into: &closed)
            #expect(closed.hits.map(\.value) == ["thought.header"])
            #expect(closed.commands.count < 15)
            model.replay(at: 101)
            #expect(model.isOpen && model.expandedHeight(width: width) == initial)
        }
    }

    @Test func staticStatusesAndUnicodeTypingExposeNativeSemantics() {
        var model = UIThinkingSteps(
            steps: [
                .init("Waiting", detail: "Full static detail", status: .pending),
                .init("Failure", detail: "Why it failed", status: .failed),
            ],
            summary: "Request progress"
        )
        model.setStatus(.active, at: 0)
        #expect(
            model.headerTitle == "Request progress" && model.status(at: 0) == .active
                && model.status(at: 1) == .failed)
        var list = DrawingList<ControlAction>(width: 300, height: 300)
        model.draw(id: "static", in: Rect(0, 0, 300, 300), reducedMotion: true, into: &list)
        #expect(
            list.hits.first?.value == "static.header"
                && list.hits.first?.accessibilityExpanded == true)
        #expect(
            list.hits.contains { $0.accessibilityLabel == "Waiting" && $0.value == "In progress" })
        #expect(list.hits.contains { $0.accessibilityLabel == "Failure" && $0.value == "Failed" })

        var typed = UIThinkingSteps(
            steps: [.init("Unicode", detail: "👩🏽‍💻 café fin", duration: 2)], autoPlay: true)
        typed.replay(at: 0)
        typed.advance(at: 0.075)
        var unicode = DrawingList<ControlAction>(width: 220, height: 300)
        typed.draw(id: "unicode", in: Rect(0, 0, 220, 300), into: &unicode)
        let details = unicode.commands.compactMap { command -> String? in
            if case .text(_, let text, _, _, _) = command { return text }
            return nil
        }.joined()
        #expect(details.contains("👩🏽‍💻 café") && !details.contains("fin"))
    }

    @Test func nearWrapSourceLabelsScaleTextIconAndPaddingWithoutClipping() {
        #if canImport(CoreText)
            func textWidth(_ text: String, size: Double, mono: Bool = false) -> Double {
                CTLineGetTypographicBounds(
                    CTLineCreateWithAttributedString(
                        TextTypography.attributed(
                            [StyledTextRun(text, .text)], size: size, mono: mono)), nil, nil, nil)
            }
            let prefix = "WWWW MMMM revenue",
                label =
                    prefix + " comparison evidence notes and source material for the next review"
            // The prefix is within a fraction of a point of the wrapping boundary.
            let cases = [
                (textWidth(prefix, size: 11) + 44 + 26 + 0.25, label), (180.0, label),
                (294.0, label), (700.0, "Revenue comparison notes"),
            ]
            for (width, label) in cases {
                var model = UIThinkingSteps(
                    steps: [.init("Probe", sources: [label], duration: 2)], autoPlay: true)
                model.prepare(width: width)
                model.replay(at: 0)
                var previousLines: [String]?
                for (time, scale) in [(0.22, 0.85), (0.33, 0.925), (0.44, 1.0)] {
                    model.advance(at: time)
                    let height = model.expandedHeight(width: width)
                    var drawing = DrawingList<ControlAction>(width: width, height: height)
                    model.draw(id: "scaled", in: Rect(0, 0, width, height), into: &drawing)
                    let noteIndex = drawing.commands.firstIndex {
                        if case .icon(_, .note, _) = $0 { return true }
                        return false
                    }!
                    guard case .icon(let icon, .note, _) = drawing.commands[noteIndex],
                        case .roundedStroke(let chip, _, let stroke, _) = drawing.commands[
                            noteIndex - 1]
                    else {
                        Issue.record("Source chip must retain its icon and entrance border")
                        continue
                    }
                    let lines = drawing.commands.dropFirst(noteIndex + 1).compactMap {
                        command -> (Rect, String, Double, Bool)? in
                        if case .text(let bounds, let text, let size, _, let mono) = command {
                            return (bounds, text, size, mono)
                        }
                        return nil
                    }
                    if width == 700 { #expect(lines.count == 1) } else { #expect(lines.count > 1) }
                    #expect(
                        abs(stroke - scale) < 1e-8 && abs(icon.width - 10 * scale) < 1e-8
                            && abs(icon.height - 10 * scale) < 1e-8)
                    #expect(
                        abs(icon.x - chip.x - 7 * scale) < 1e-8
                            && abs(icon.y - chip.y - 6 * scale) < 1e-8)
                    let fits = lines.allSatisfy { bounds, text, size, mono in
                        abs(size - 11 * scale) < 1e-8 && !mono
                            && textWidth(text, size: size, mono: mono) <= bounds.width + 0.01
                            && bounds.x >= chip.x && bounds.y >= chip.y
                            && bounds.x + bounds.width <= chip.x + chip.width + 0.01
                            && bounds.y + bounds.height <= chip.y + chip.height + 0.01
                    }
                    let measurements = lines.map { bounds, text, size, mono in
                        "\(String(reflecting:text)): font=\(size), glyphs=\(textWidth(text,size:size,mono:mono)), bounds=\(bounds.width)"
                    }.joined(separator: "; ")
                    #expect(fits, "width=\(width), scale=\(scale): \(measurements)")
                    if width == 700 {
                        let natural =
                            ceil(
                                max(textWidth(label, size: 11), textWidth(label, size: 9.35) / 0.85)
                            ) + 26
                        #expect(abs(chip.width - natural * scale) < 1e-8)
                    }
                    for (index, line) in lines.enumerated() {
                        #expect(abs(line.0.x - chip.x - 22 * scale) < 1e-8)
                        #expect(abs(line.0.y - chip.y - (4 + Double(index) * 14) * scale) < 1e-8)
                        #expect(
                            abs(chip.x + chip.width - line.0.x - line.0.width - 4 * scale) < 1e-8)
                    }
                    let rendered = lines.map { $0.1 }
                    let normalized = rendered.joined(separator: " ").split(whereSeparator: {
                        $0.isWhitespace
                    }).joined(separator: " ")
                    #expect(normalized == label)
                    if let previousLines { #expect(rendered == previousLines) }
                    previousLines = rendered
                }
            }
        #endif
    }
}
