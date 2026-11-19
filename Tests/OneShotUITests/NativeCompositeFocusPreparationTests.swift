import Foundation
import Testing
@testable import OneShotUI

struct NativeCompositeFocusPreparationTests {
    @Test func megaLogicalTabRevealDoesNotAcknowledgeTheNativeResponder() throws {
        var model = UIMegaMenuFixtures.menu()
        UIMegaMenuFixtures.configureChrome(&model, width: 220, coarse: false)
        model.prepare(
            in: Rect(0, 0, 220, 420), viewport: Rect(0, 0, 220, 600), at: 0, reducedMotion: true)
        let destination = model.id(for: .top(3)), before = model.topScroll
        let prepared = model.prepareFocus(id: destination, at: 1)
        #expect(prepared && model.topScroll > before && model.focused == nil)
        let rect = try #require(model.rect(for: .top(3)))
        #expect(rect.width > 0 && model.navRect.contains(rect))
        let effects = model.takeEffects()
        #expect(
            effects.contains {
                if case .focus(let id) = $0 { return id == destination }
                return false
            })
        let hidden = model.prepareFocus(id: model.id(for: .link(0, "analytics")), at: 2)
        #expect(!hidden && model.focused == nil)
    }
    @Test func canvasTabEntryRevealsARealScrolledAwayCodeLineWithoutFakingFocus() throws {
        var model = UIAICanvas(
            file: "test.html", initial: (0..<100).map { "line \($0)" }.joined(separator: "\n"),
            canRespond: true)
        let bounds = Rect(0, 0, 900, 480)
        model.prepare(in: bounds, viewport: Rect(0, 0, 900, 600), at: 0, reducedMotion: true)
        let body = try #require(model.layout?.documentBody)
        let scrolled = model.scroll(by: 1200, horizontal: 0, x: body.x + 20, y: body.y + 20, at: 1)
        #expect(scrolled.handled && model.codeVertical > 0 && model.activeLine == 0)
        let prepared = model.prepareFocus(id: "ai.canvas.line.0", at: 2)
        #expect(
            prepared && model.codeVertical <= 12 && model.activeLine == 0 && model.focusedID == nil)
        let effects = model.takeEffects()
        #expect(
            effects.contains {
                if case .focus(let id, _) = $0 { return id == "ai.canvas.line.0" }
                return false
            })
        model.prepare(
            in: bounds, viewport: Rect(0, 0, 900, 600), at: 2, available: false, reducedMotion: true
        )
        let unavailable = model.prepareFocus(id: "ai.canvas.line.0", at: 3)
        #expect(!unavailable)
    }
    @Test func readOnlyInitialDocumentCanRevealItsRovingLineWithoutQuestionCapabilities() throws {
        var model = UIAICanvas(
            initial: (0..<100).map { "read-only line \($0)" }.joined(separator: "\n"))
        let bounds = Rect(0, 0, 900, 480)
        model.prepare(in: bounds, viewport: Rect(0, 0, 900, 600), at: 0, reducedMotion: true)
        let body = try #require(model.layout?.documentBody)
        let scrolled = model.scroll(by: 1200, horizontal: 0, x: body.x + 20, y: body.y + 20, at: 1)
        #expect(
            scrolled.handled && model.codeVertical > 0 && !model.canRespond && !model.canExplain)
        _ = model.takeEffects()
        let prepared = model.prepareFocus(id: "ai.canvas.line.0", at: 2),
            effects = model.takeEffects()
        #expect(
            prepared && model.codeVertical <= 12 && model.activeLine == 0 && model.focusedID == nil
                && model.selectedLine == nil)
        #expect(
            effects.count == 2
                && effects.allSatisfy { effect in
                    switch effect {
                    case .focus, .reveal: return true
                    default: return false
                    }
                })
        #expect(model.pending == nil && model.messages.isEmpty && model.draft.isEmpty)
    }
}
