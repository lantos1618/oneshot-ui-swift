import Testing
import OneShotUI
import CoreText

/// Title wrapping must use the same weight as the rendered preview.
struct CitationBoldTitleTests {
    @Test func previewTitleFitsWhenMeasuredInTheBoldFaceActuallyDrawn() {
        let title = "Pricing benchmarks WWWW 2026 and minimum yearly commitment"
        for viewportWidth in stride(from: 140.0, through: 280.0, by: 3) {
            var citation = UICitation(
                number: 1, source: .init(title: title, domain: "reports.example"))
            citation.preparePreview(viewportWidth: viewportWidth)
            let layout = citation.previewLayout(
                anchor: Rect(20, 40, 17, 17), viewport: Rect(0, 0, viewportWidth, 600))
            #expect(layout.titleLines.joined() == title)
            for text in layout.titleLines {
                let line = CTLineCreateWithAttributedString(
                    TextTypography.attributed(
                        [StyledTextRun(text, .text, style: TextStyle(bold: true))], size: 13))
                #expect(
                    CTLineGetTypographicBounds(line, nil, nil, nil) <= layout.bounds.width - 24
                        + 0.001)
            }
        }
    }
}
