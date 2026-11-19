import Testing
import OneShotUI

struct CitationTests {
    private var source: UICitationSource {
        .init(
            title: "Product analytics", url: "https://analytics.example.com/funnel",
            snippet: "Last 30 days, 4,210 sessions.")
    }

    @Test func hoverAndFocusUseSourceDelaysAndPinnedPreviewSurvivesLeavingTheWrapper() {
        var citation = UICitation(number: 1, source: source)
        citation.update(hovered: true, focused: false, at: 0)
        #expect(citation.deadline == 0.3 && !citation.isOpen)
        _ = citation.advance(at: 0.29)
        #expect(!citation.isOpen)
        _ = citation.advance(at: 0.3)
        #expect(citation.isOpen)
        citation.update(hovered: false, focused: false, at: 0.4)
        #expect(citation.deadline == 0.55)
        citation.update(hovered: false, focused: true, at: 0.5)
        citation.activate(at: 0.6)
        #expect(citation.pinned && citation.isOpen)
        citation.update(hovered: false, focused: false, at: 0.7)
        _ = citation.advance(at: 100)
        #expect(citation.pinned && citation.isOpen && citation.deadline == nil)
        citation.activate(at: 100)
        #expect(!citation.pinned && !citation.isOpen)
    }

    @Test func escapeAndOutsideDismissalSuppressImmediateReopeningUntilTheTriggerIsLeft() {
        var citation = UICitation(number: 1, source: source)
        citation.update(hovered: true, focused: true, at: 0)
        citation.activate(at: 0.1)
        citation.dismiss(at: 0.2)
        citation.update(hovered: true, focused: true, at: 1)
        _ = citation.advance(at: 2)
        #expect(!citation.isOpen && citation.deadline == nil)
        citation.update(hovered: false, focused: false, at: 3)
        citation.update(hovered: true, focused: false, at: 4)
        _ = citation.advance(at: 4.3)
        #expect(citation.isOpen)
        citation.dismiss(at: .nan)
        citation.dismiss(at: 3)
        #expect(citation.isOpen)
    }

    @Test func previewPreservesMetadataAndFitsViewportEdgesWithVerticalFlip() {
        var citation = UICitation(number: 1, source: source)
        citation.preparePreview(viewportWidth: 320)
        let viewport = Rect(0, 0, 320, 400)
        let top = citation.previewLayout(anchor: Rect(296, 4, 16, 16), viewport: viewport)
        #expect(top.side == .bottom && viewport.inset(8).contains(top.bounds))
        #expect(top.bounds.x + top.bounds.width <= 312)
        let lower = citation.previewLayout(anchor: Rect(8, 380, 16, 16), viewport: viewport)
        #expect(lower.side == .top && lower.bounds.y + lower.bounds.height <= 374)
        #expect(lower.titleLines.joined() == "Product analytics")
        #expect(lower.snippetLines.joined().contains("4,210 sessions."))
        #expect(citation.source.domainLabel == "analytics.example.com")
        #expect(
            UICitationSource(title: "Relative", url: "/notes/source").domainLabel == "/notes/source"
        )
        #expect(
            UICitationSource(
                title: "Labelled", url: "https://example.com", domain: "Research notes"
            ).domainLabel == "Research notes")
        #expect(
            UICitationSource(title: "Empty label", url: "https://example.com", domain: "")
                .domainLabel == "")
    }

    @Test func entranceAndExitSettleWhileReducedMotionShowsTheFinalStateImmediately() {
        var citation = UICitation(number: 1, source: source)
        citation.activate(at: 0)
        let initial = citation.presentation(at: 0, side: .top)
        let opening = citation.presentation(at: 0.05, side: .top)
        let reduced = citation.presentation(at: 0, side: .top, reducedMotion: true)
        #expect(initial.opacity == 0 && initial.scale == 0.97 && initial.offset == 4)
        #expect(opening.opacity > 0 && opening.opacity <= 1)
        #expect(reduced.opacity == 1 && reduced.scale == 1 && reduced.offset == 0)
        #expect(!citation.isAnimating(at: 2))
        citation.dismiss(at: 2)
        let exit = citation.presentation(at: 2.06, side: .bottom)
        #expect(exit.opacity > 0 && exit.opacity < 1 && exit.offset < 0)
        #expect(!citation.isAnimating(at: 2.13))
        #expect(citation.presentation(at: 2, side: .top, reducedMotion: true).opacity == 0)
    }

    @Test func triggerAndPreviewExportExpandedAndFullSourceAccessibilitySemantics() {
        var citation = UICitation(number: 2, source: source)
        citation.activate(at: 0)
        var list = DrawingList<ControlAction>(width: 320, height: 400)
        citation.drawTrigger(
            id: "citation.1", in: Rect(40, 180, 16, 16), focused: true, into: &list)
        citation.drawPreview(
            id: "citation.1", anchor: Rect(40, 180, 16, 16), viewport: Rect(0, 0, 320, 400),
            at: 1, reducedMotion: true, into: &list)
        #expect(list.hits.first?.accessibilityLabel == "Source 2: Product analytics")
        #expect(list.hits.first?.accessibilityExpanded == true)
        #expect(
            list.hits.last?.value == "citation.1.preview"
                && list.hits.last?.accessibilityRole == .staticText)
        #expect(
            list.hits.last?.accessibilityLabel?.contains("Last 30 days, 4,210 sessions.") == true)
        citation.dismiss(at: 1)
        var closed = DrawingList<ControlAction>(width: 320, height: 400)
        citation.drawPreview(
            id: "citation.1", anchor: Rect(40, 180, 16, 16), viewport: Rect(0, 0, 320, 400),
            at: 2, into: &closed)
        #expect(closed.commands.isEmpty && closed.hits.isEmpty)
    }
}
