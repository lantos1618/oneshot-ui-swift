import CoreText
import Testing
@testable import OneShotUI

struct CompositePortLegibilityTests {
    @Test func canvasLineAndVersionBadgeFitsTheFontThatActuallyDrawsIt() throws {
        for width in [320.0, 1000] {
            var model = UIAICanvas(initial: (0..<16).map { "line \($0)" }.joined(separator: "\n"))
            let height = UIAICanvas.measuredHeight(width: width, viewportWidth: width)
            let bounds = Rect(0, 0, width, height)
            model.prepare(id: "canvas", in: bounds, viewport: bounds, at: 0)
            var list = DrawingList<ControlAction>(width: width, height: height)
            model.draw(id: "canvas", into: &list)
            let label = "16 lines · v1 of 1"
            let badge = try #require(
                list.commands.compactMap { command -> (Rect, Double, Bool)? in
                    if case .centerText(let rect, let text, let size, _, let mono) = command,
                        text == label
                    {
                        return (rect, size, mono)
                    }
                    return nil
                }.first)
            #expect(badge.2)
            let line = CTLineCreateWithAttributedString(
                TextTypography.attributed(
                    [StyledTextRun(label, .text)], size: badge.1, mono: badge.2))
            let actualGlyphWidth = CTLineGetTypographicBounds(line, nil, nil, nil)
            #expect(badge.0.width >= actualGlyphWidth)
            let body = try #require(model.layout?.documentBody)
            #expect(body.contains(badge.0))
        }
    }

    @Test func phoneSolutionsKeepWholeLabelsAndAllLinksWhileDesktopKeepsThreeColumns() throws {
        for width in [294.0, 900] {
            var menu = UIMegaMenuFixtures.menu()
            menu.prepare(
                in: Rect(0, 0, width, 420), viewport: Rect(0, 0, width + 40, 1000), at: 0,
                reducedMotion: true)
            menu.open(1, at: 0)
            let content = try #require(menu.content[1])
            #expect(content.links.count == 11)
            if width < 482 {
                #expect(Set(content.links.map { $0.rect.x }).count == 1)
                #expect(
                    content.commands.contains { command in
                        if case .text(_, let text, _, _, _) = command {
                            return text == "Engineering"
                        }
                        return false
                    })
                for link in content.links {
                    #expect(link.rect.width >= UIFeedbackText.width(link.label, size: 13))
                }
                #expect(menu.panelContentHeight > menu.panelTarget.height)
                let scroll = menu.scrollResult(
                    by: 10_000, x: menu.panelTarget.x + 20, y: menu.panelTarget.y + 20, at: 0)
                #expect(scroll.consumedVertical > 0 && scroll.remainderVertical > 0)
            } else {
                #expect(Set(content.links.map { $0.rect.x }) == Set([0.0, 166, 332]))
                #expect(content.links.allSatisfy { $0.rect.width == 150 })
            }
        }
    }
}
