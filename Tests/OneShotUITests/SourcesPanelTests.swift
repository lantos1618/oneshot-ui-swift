import Testing
import OneShotUI
import CoreText
import Foundation

struct SourcesPanelTests {
    private var sources: [UICitationSource] {
        [
            .init(
                title: "Benchmark", domain: "reports.example",
                snippet: "A complete benchmark excerpt.", letter: "B"),
            .init(
                title: "Retention", url: "https://growth.example/annual",
                snippet: "Annual customers stay longer.", color: .success),
        ]
    }

    @Test func parserKeepsUnknownReferencesVerbatimAndMapsRepeatedUnicodeAdjacentCitations() {
        let parts = UISourcesPanel.parse(
            "🙂[1] again [01], missing [0] [3] [999999999999999999999999] [x] [２], then [2]",
            sourceCount: 2)
        #expect(
            parts == [
                .text("🙂"), .citation(source: 0, occurrence: 0), .text(" again "),
                .citation(source: 0, occurrence: 1),
                .text(", missing [0] [3] [999999999999999999999999] [x] [２], then "),
                .citation(source: 1, occurrence: 2),
            ])
        #expect(UISourcesPanel.parse("[1]", sourceCount: 0) == [.text("[1]")])
    }

    @Test func transientHighlightOverridesPinnedPairAndCardsExpandIndependently() {
        var panel = UISourcesPanel(answer: "Read [1] and [2] then [1].", sources: sources)
        let opened = panel.activateCitation(0, at: 0, reducedMotion: true)
        #expect(opened == 0 && panel.openIndices == [0] && panel.activeIndex == 0)
        panel.highlight(1)
        #expect(panel.activeIndex == 1)
        panel.highlight(nil)
        #expect(panel.activeIndex == 0)
        let second = panel.toggleSource(1, at: 1, reducedMotion: true)
        #expect(second && panel.openIndices == [0, 1] && panel.activeIndex == 1)
        let closed = panel.toggleSource(0, at: 2, reducedMotion: true)
        #expect(closed && panel.openIndices == [1] && panel.activeIndex == 0)
        let reopened = panel.activateCitation(2, at: 3, reducedMotion: true)
        #expect(reopened == 0 && panel.openIndices == [0, 1])
        #expect(panel.sourceIndex(for: "sources.panel.citation.2") == 0)
        #expect(panel.sourceIndex(for: "sources.panel.card.1") == 1)
        #expect(panel.sourceIndex(for: "sources.panel.card.1.extra") == nil)
    }

    @Test func activationAlwaysNudgesButNeverTogglesClosedAndMotionHasAFiniteEnd() {
        var panel = UISourcesPanel(answer: "Proof [1].", sources: sources)
        _ = panel.activateCitation(0, at: 0)
        #expect(panel.nudgeOffset(for: 0, at: 0) == 0)
        #expect(panel.nudgeOffset(for: 0, at: 0.25) == (-4))
        _ = panel.activateCitation(0, at: 0.25)
        #expect(panel.openIndices == [0] && panel.nudgeOffset(for: 0, at: 0.25) == 0)
        panel.advance(at: 3)
        #expect(!panel.isAnimating && panel.nudgeOffset(for: 0, at: 3) == 0)
        let ignored = panel.toggleSource(0, at: 1)
        #expect(!ignored && panel.openIndices == [0])
        _ = panel.activateCitation(0, at: 4, reducedMotion: true)
        #expect(!panel.isAnimating && panel.nudgeOffset(for: 0, at: 4, reducedMotion: true) == 0)
    }

    @Test func actualInlineGeometryWrapsAndResponsiveCardsUseThe560PointContainerBoundary() {
        var panel = UISourcesPanel(
            answer: "🙂 Evidence [1] and a second citation [2] with an unknown [8] kept as text.",
            sources: sources)
        panel.prepare(width: 320)
        let stacked = panel.layout(in: Rect(20, 30, 320, 0), reducedMotion: true)
        #expect(stacked.isStacked && stacked.citations.count == 2)
        #expect(stacked.cards[0].bounds.y > stacked.answer.y + stacked.answer.height)
        #expect(stacked.citations.allSatisfy { stacked.answer.contains($0.bounds) })
        let maximum = panel.maximumHeight(width: 320)
        _ = panel.activateCitation(0, at: 0, reducedMotion: true)
        _ = panel.activateCitation(1, at: 0, reducedMotion: true)
        #expect(panel.layout(in: Rect(0, 0, 320, 0), reducedMotion: true).bounds.height == maximum)
        panel.prepare(width: 560)
        let split = panel.layout(in: Rect(0, 0, 560, 0), reducedMotion: true)
        #expect(!split.isStacked && split.answer.width == 268 && split.cards[0].bounds.width == 280)
        #expect(split.cards[0].bounds.y == split.answer.y && split.cards[0].bounds.x == 280)
    }

    @Test func drawingExportsLinkedButtonsAndFullExpandedSnippetWithoutAddingURLActions() {
        var panel = UISourcesPanel(
            answer: "Read [1] for context and [2] for evidence.", sources: sources)
        panel.prepare(width: 600)
        _ = panel.activateCitation(0, at: 0, reducedMotion: true)
        var list = DrawingList<ControlAction>(width: 600, height: 600)
        panel.draw(
            in: Rect(0, 0, 600, 600), focused: "sources.panel.card.0", reducedMotion: true,
            into: &list)
        #expect(
            list.hits.first?.value == "sources.panel.answer"
                && list.hits.first?.accessibilityRole == .staticText)
        #expect(list.hits.filter { $0.value.hasPrefix("sources.panel.citation.") }.count == 2)
        let cards = list.hits.filter { $0.value.hasPrefix("sources.panel.card.") }
        #expect(
            cards.count == 2 && cards[0].accessibilityExpanded == true
                && cards[1].accessibilityExpanded == false)
        #expect(cards[0].accessibilityHelp == "A complete benchmark excerpt.")
        #expect(cards.allSatisfy { $0.action == .choose })
    }

    @Test func controlledPropsReparseReferencesAndPreserveIndexBasedState() {
        var panel = UISourcesPanel(answer: "[1]", sources: sources)
        _ = panel.activateCitation(0, at: 0, reducedMotion: true)
        panel.synchronize(
            answer: "Replaced [1], absent [2].",
            sources: [.init(title: "Replacement", domain: "Internal")])
        panel.prepare(width: 300)
        #expect(
            panel.parts == [
                .text("Replaced "), .citation(source: 0, occurrence: 0), .text(", absent [2]."),
            ])
        #expect(panel.openIndices == [0] && panel.pinnedIndex == 0)
        #expect(panel.layout(in: Rect(0, 0, 300, 0), reducedMotion: true).cards.count == 1)
    }

    @Test func sourceTitleWrappingUsesTheSameBoldFaceAsDrawingAtWidthBoundaries() {
        let title = "Pricing benchmarks WWWW 2026 and minimum yearly commitment"
        for width in stride(from: 180.0, through: 300.0, by: 3) {
            var panel = UISourcesPanel(
                answer: "Evidence [1].", sources: [.init(title: title, domain: "reports.example")])
            panel.prepare(width: width)
            let card = panel.layout(in: Rect(0, 0, width, 0)).cards[0]
            #expect(card.titleLines.joined() == title)
            for text in card.titleLines {
                let line = CTLineCreateWithAttributedString(
                    TextTypography.attributed(
                        [StyledTextRun(text, .text, style: TextStyle(bold: true))], size: 13))
                #expect(CTLineGetTypographicBounds(line, nil, nil, nil) <= width - 76 + 0.001)
            }
        }
    }

    @Test func rightToLeftAndMixedParagraphsUseVisualGlyphBoundsForTextAndInlineCitations() {
        for answer in [
            "مرحبا بالعالم [1] هذا دليل إضافي [2].", "English ثم العربية [1] ثم English [2] نهاية.",
            "עברית לפני [1] ואחרי [2] סוף.",
        ] {
            var panel = UISourcesPanel(answer: answer, sources: sources)
            panel.prepare(width: 320)
            let layout = panel.layout(in: Rect(0, 0, 320, 0))
            #expect(layout.citations.count == 2)
            #expect(layout.citations.allSatisfy { layout.answer.contains($0.bounds) })
            var list = DrawingList<ControlAction>(width: 320, height: 600)
            panel.draw(in: Rect(0, 0, 320, 600), into: &list)
            let texts = list.commands.compactMap { command -> (Rect, String)? in
                if case .text(let bounds, let text, 14, _, _) = command { return (bounds, text) }
                return nil
            }
            let expected = panel.parts.compactMap { part -> String? in
                if case .text(let text) = part { return text }
                return nil
            }.joined()
            #expect(texts.reduce(0) { $0 + $1.1.utf16.count } == expected.utf16.count)
            for (rect, text) in texts
            where !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                #expect(rect.width > 1)
                #expect(
                    rect.x >= layout.answer.x + 15
                        && rect.x + rect.width <= layout.answer.x + layout.answer.width - 14)
                #expect(
                    layout.citations.allSatisfy { citation in
                        rect.y + rect.height <= citation.bounds.y
                            || citation.bounds.y + citation.bounds.height <= rect.y
                            || rect.x + rect.width <= citation.bounds.x
                            || citation.bounds.x + citation.bounds.width <= rect.x
                    })
            }
        }
    }
}
