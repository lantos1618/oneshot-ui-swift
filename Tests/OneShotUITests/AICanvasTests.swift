import Foundation
import Testing
@testable import OneShotUI

@Suite("Native AI canvas") struct AICanvasTests {
    private func prepared(
        _ model: UIAICanvas = UIAICanvasFixtures.model(), width: Double = 1024,
        reduced: Bool = false
    ) -> UIAICanvas {
        var model = model
        model.prepare(
            in: Rect(0, 0, width, UIAICanvas.measuredHeight(width: width)),
            viewport: Rect(0, 0, width, 1000), at: 0, reducedMotion: reduced)
        return model
    }
    private func request(_ effects: [UIAICanvas.Effect]) throws -> UIAICanvas.Request {
        try #require(
            effects.compactMap { effect in
                switch effect {
                case .respond(let q), .explain(let q): return q
                default: return nil
                }
            }.last)
    }
    @Test func genericDefaultsAreEmptyAndDisconnected() {
        let model = prepared(UIAICanvas())
        #expect(model.file == "untitled.html")
        #expect(model.versions == [""])
        #expect(model.messages.isEmpty)
        #expect(!model.canRespond)
        #expect(!model.canExplain)
        #expect(model.fields.first?.enabled == false)
        #expect(model.nextSuggestion == nil)
    }
    @Test func fixtureContainsThreeWholeDocumentsAndPureCSSRadioToggle() {
        let model = prepared()
        #expect(model.file == "pricing-card.html")
        #expect(model.messages.first?.text == UIAICanvasFixtures.intro)
        #expect(
            UIAICanvasFixtures.scripts.map(\.prompt) == [
                "Make the button rounder", "Add a monthly / yearly toggle", "Make it dark",
            ])
        #expect(
            UIAICanvasFixtures.initial.contains(
                "padding: 10px; border: 0; border-radius: var(--r-md, 8px)"))
        #expect(!UIAICanvasFixtures.initial.contains("id=\"yr\""))
        let toggle = UIAICanvasFixtures.scripts[1].code
        #expect(toggle.contains("#yr:checked ~ .p-mo, #mo:checked ~ .p-yr { display: none; }"))
        #expect(toggle.contains("Yearly −20%"))
        #expect(toggle.contains("$19<span class=\"muted\">/mo, billed yearly"))
        #expect(!toggle.contains("<script"))
        #expect(
            UIAICanvasFixtures.scripts[2].code.contains(
                "background: var(--primary); color: var(--on-primary)"))
        #expect(model.canRespond && !model.canExplain)
    }
    @Test func oldViewedLineContextAndLatestDocumentReachProviderSeparately() throws {
        var model = prepared(.init(initial: "old line", canRespond: true), reduced: true)
        let acceptedAction1 = model.send("edit", at: 0)
        #expect(acceptedAction1)
        let first = try request(model.takeEffects())
        let acceptedAction2 = model.complete(
            generation: first.generation, reply: .init("Done", code: "new line"), at: 0)
        #expect(acceptedAction2)
        #expect(model.current == 1)
        model.selectVersion(0, at: 1)
        let acceptedAction3 = model.send("Explain line 1", at: 1)
        #expect(acceptedAction3)
        let q = try request(model.takeEffects())
        #expect(q.latestCode == "new line")
        #expect(q.context.line == 1)
        #expect(q.context.lineText == "old line")
    }
    @Test func explicitExplainerTakesPrecedenceAndExplainOnlySendsImmediately() throws {
        var model = prepared(
            .init(initial: "<button>Go</button>", canRespond: false, canExplain: true))
        model.askLine(1, at: 0)
        let effects = model.takeEffects(), q = try request(effects)
        #expect(q.prompt == "Explain line 1: <button>Go</button>")
        #expect(effects.contains(.explain(q)))
        #expect(model.draft.isEmpty)
        #expect(model.busy)
        let acceptedAction4 = model.complete(
            generation: q.generation, reply: .init("Button"), at: 0.1)
        #expect(acceptedAction4)
        model.advance(at: 0.2, randomSample: { 1 })
        #expect(!model.busy)
    }
    @Test func askLineUsesFortyUTF16UnitsAndRequestsRealFocusOnly() {
        var model = prepared(
            .init(initial: String(repeating: "a", count: 39) + "😀tail", canRespond: true))
        model.askLine(1, at: 0)
        #expect(model.draft.hasPrefix("Explain line 1: " + String(repeating: "a", count: 39)))
        #expect(model.draft.hasSuffix("…"))
        #expect(model.focusedID == nil)
        #expect(model.takeEffects().contains(.focus(id: "ai.canvas.input", selectAll: false)))
        model.focus("ai.canvas.input", at: 0.1)
        #expect(model.focusedID == "ai.canvas.input")
    }
    @Test func staleCompletionAndUnmountCannotCommitOrAcknowledgeClipboard() throws {
        var model = prepared()
        let acceptedAction5 = model.send("Make it dark", at: 0)
        #expect(acceptedAction5)
        let q = try request(model.takeEffects())
        let acceptedAction6 = model.complete(
            generation: q.generation + 1, reply: .init("Wrong", code: "wrong"), at: 0.1)
        #expect(!acceptedAction6)
        #expect(model.versions.count == 1)
        model.unmount(at: 0.2)
        #expect(model.takeEffects().contains(.cancelRequest(q.generation)))
        let acceptedAction7 = model.complete(
            generation: q.generation, reply: .init("Late", code: "late"), at: 0.3)
        #expect(!acceptedAction7)
        #expect(model.versions.count == 1)
        #expect(model.fields.isEmpty)
        #expect(model.nextDeadline == nil)
    }
    @Test func retryUsesSamePromptContextAndFreshGeneration() throws {
        var model = prepared(.init(initial: "old", canRespond: true))
        let acceptedAction8 = model.send("explain line 1 please", at: 0)
        #expect(acceptedAction8)
        let q = try request(model.takeEffects())
        let acceptedAction9 = model.fail(generation: q.generation, message: "Offline", at: 0.1)
        #expect(acceptedAction9)
        let failed = try #require(model.messages.last)
        #expect(failed.text == "Couldn’t get a reply.")
        #expect(!model.busy)
        let acceptedAction10 = model.retry(message: failed.id, at: 0.2)
        #expect(acceptedAction10)
        let retried = try request(model.takeEffects())
        #expect(retried.generation > q.generation)
        #expect(retried.prompt == q.prompt)
        #expect(retried.context == q.context)
        #expect(model.messages.count == 2)
    }
    @Test func editConsumesAtMostOneAddedRowBoundaryPerFrame() throws {
        var model = prepared(.init(initial: "", canRespond: true))
        let acceptedAction11 = model.send("edit", at: 0)
        #expect(acceptedAction11)
        let q = try request(model.takeEffects())
        let acceptedAction12 = model.complete(
            generation: q.generation, reply: .init("Ready", code: "abcd\nlong next line"), at: 0)
        #expect(acceptedAction12)
        let initial = try #require(model.edit)
        model.advance(at: 10)
        let stepped = try #require(model.edit)
        #expect(stepped.typing > initial.typing)
        #expect(stepped.typing < stepped.rows.count)
        #expect(stepped.characters == 0)
        #expect(model.versions.count == 1)
        model.advance(at: 20)
        #expect(model.edit?.phase == .hold)
        model.advance(at: 20.35)
        #expect(model.edit?.phase == .collapse)
        model.advance(at: 20.66)
        #expect(model.edit == nil)
        #expect(model.versions.last == "abcd\nlong next line")
        #expect(model.messages.last?.tool?.version == 2)
    }
    @Test func sourceWordStreamSkipsInjectedTicksAndKeepsBusyUntilCompletion() throws {
        var model = prepared(.init(initial: "", canRespond: true))
        let acceptedAction13 = model.send("hello", at: 0)
        #expect(acceptedAction13)
        let q = try request(model.takeEffects())
        let acceptedAction14 = model.complete(
            generation: q.generation, reply: .init("one two three"), at: 0)
        #expect(acceptedAction14)
        model.advance(at: 0.020, randomSample: { 0.1 })
        #expect(model.messages.last?.shownText == "")
        #expect(model.busy)
        model.advance(at: 0.040, randomSample: { 0.9 })
        #expect(model.messages.last?.shownText == "one")
        #expect(model.busy)
        model.advance(at: 0.060, randomSample: { 0.9 })
        #expect(model.messages.last?.shownText == "one two")
        model.advance(at: 0.080, randomSample: { 0.9 })
        #expect(model.messages.last?.shownText == "one two three")
        #expect(!model.busy)
    }
    @Test func nullReplyBecomesNoChangeAndReducedMotionCommitsWithoutFrames() throws {
        var model = prepared(.init(initial: "old", canRespond: true), reduced: true)
        let acceptedAction15 = model.send("edit", at: 0)
        #expect(acceptedAction15)
        let q = try request(model.takeEffects())
        let acceptedAction16 = model.complete(
            generation: q.generation, reply: .init("", code: "new"), at: 0)
        #expect(acceptedAction16)
        #expect(model.versions == ["old", "new"])
        #expect(model.messages.last?.text == "No change.")
        #expect(!model.busy)
        #expect(!model.isAnimating)
    }
    @Test func compositionAndNativeFieldGenerationReserveTextEditingKeys() {
        var model = prepared()
        model.updateField(
            "ai.canvas.input", text: "Make it dark", isComposing: true, generation: 2, at: 0)
        #expect(model.draft.isEmpty)
        model.updateField(
            "ai.canvas.input", text: "Make it dark", isComposing: true, generation: 1, at: 0)
        let acceptedAction17 = model.commitField("ai.canvas.input", at: 0)
        #expect(!acceptedAction17)
        let acceptedAction18 = model.key(
            "Enter", focused: "ai.canvas.input", at: 0, isEditing: true, isComposing: true)
        #expect(!acceptedAction18)
        #expect(!model.busy)
    }
    @Test func copyExportsViewedVersionAndOnlyAcknowledgmentChangesFeedback() throws {
        var model = prepared(.init(initial: "original", canRespond: true), reduced: true)
        let acceptedAction19 = model.send("edit", at: 0)
        #expect(acceptedAction19)
        let q = try request(model.takeEffects())
        let acceptedAction20 = model.complete(
            generation: q.generation, reply: .init("done", code: "new"), at: 0)
        #expect(acceptedAction20)
        model.selectVersion(0, at: 0.1)
        let acceptedAction21 = model.activate("ai.canvas.copy", at: 0.1)
        #expect(acceptedAction21)
        let writes = model.takeEffects().compactMap { effect -> (UInt64, String)? in
            if case .copy(let g, let text) = effect { return (g, text) }
            return nil
        }
        let write = try #require(writes.last)
        #expect(write.1 == "original")
        #expect(model.copyNote == nil)
        model.acknowledgeCopy(write.0 + 1, success: true, at: 0.2)
        #expect(model.copyNote == nil)
        model.acknowledgeCopy(write.0, success: false, at: 0.3)
        #expect(model.copyNote == "Couldn’t copy")
    }
    @Test func rovingLinesDoNotWrapAndScrollingReturnsOnlyRemainder() throws {
        let text = (0..<100).map { "line \($0)" }.joined(separator: "\n")
        var model = prepared(.init(initial: text, canRespond: true), width: 390)
        model.focus("ai.canvas.line.0", at: 0)
        let acceptedAction22 = model.key("ArrowUp", focused: "ai.canvas.line.0", at: 0)
        #expect(acceptedAction22)
        #expect(model.activeLine == 0)
        let acceptedAction23 = model.key("End", focused: "ai.canvas.line.0", at: 0)
        #expect(acceptedAction23)
        #expect(model.activeLine == 99)
        let g = try #require(model.layout)
        let scrolled = model.scroll(
            by: 1_000_000, horizontal: 0, x: g.documentBody.x + 10, y: g.documentBody.y + 10,
            at: 0.1)
        #expect(scrolled.remainderVertical > 0)
        #expect(scrolled.consumedVertical + scrolled.remainderVertical == 1_000_000)
        let boundary = model.scroll(
            by: 40, horizontal: 0, x: g.documentBody.x + 10, y: g.documentBody.y + 10, at: 0.2)
        #expect(boundary.consumedVertical == 0)
        #expect(boundary.remainderVertical == 40)
    }
    @Test func preparedNativeFieldsAndGlobalBreakpointsHaveExactBodyFrames() throws {
        var model = UIAICanvasFixtures.model()
        model.prepare(
            in: Rect(30, 50, 700, 480), viewport: Rect(0, 0, 1280, 1000), viewportWidth: 1280, at: 0
        )
        let wide = try #require(model.layout)
        #expect(!wide.narrow)
        #expect(wide.chat.height == 480)
        #expect(wide.document.x > wide.chat.x)
        #expect(wide.input.contains(try #require(model.fields.first).contentFrame))
        model.prepare(
            in: Rect(0, 0, 390, 780), viewport: Rect(0, 0, 390, 1000), viewportWidth: 390, at: 0.1)
        let narrow = try #require(model.layout)
        #expect(narrow.narrow)
        #expect(narrow.chat.height == 340)
        #expect(narrow.document.height == 440)
    }
    @Test func longDocumentsDrawOnlyVisibleRowsAndBalancedFiniteCommands() throws {
        let text = (0..<2000).map { "<div>Row \($0)</div>" }.joined(separator: "\n")
        let model = prepared(.init(initial: text, canRespond: true), width: 1024)
        var list = DrawingList<ControlAction>(width: 1024, height: 480)
        model.draw(into: &list)
        let firstLine = try #require(list.hits.first { $0.value == "ai.canvas.line.0" })
        #expect(firstLine.accessibilityLabel == "Line 1: <div>Row 0</div>")
        #expect(list.commands.contains { command in
            if case .styledText(_, let runs, _, _) = command {
                return runs.map(\.text).joined() == "<div>Row 0</div>"
            }
            return false
        })
        #expect(list.commands.count < 300)
        #expect(UIDrawingLayer.inspect(list.commands) != nil)
        _ = try JSONEncoder().encode(list)
        #expect(list.hits.filter { $0.value.hasPrefix("ai.canvas.line.") }.count < 30)
    }
    @Test func sourceHighlightBoundAndTokenIdentityPreserveUnicodeText() {
        let lines = [
            ".card { color: var(--fg); width: 280px; }", "<button class=\"cta\">Go</button>",
            "/* <broken comment", "\"😀\" " + String(repeating: "a", count: 2100),
        ]
        for line in lines {
            #expect(
                UIAICanvasHighlight.runs(line).map(\.text).joined().utf16.elementsEqual(line.utf16))
        }
        #expect(UIAICanvasHighlight.runs(lines[3]).count == 1)
    }
    @Test func invalidOrStaleClocksDoNotMutatePendingWork() throws {
        var model = prepared()
        let acceptedAction24 = model.send("Make it dark", at: 1)
        #expect(acceptedAction24)
        let q = try request(model.takeEffects())
        let revision = model.revision
        let acceptedAction25 = model.complete(
            generation: q.generation, reply: .init("bad"), at: 0.5)
        #expect(!acceptedAction25)
        model.advance(at: .nan)
        #expect(model.revision == revision)
        #expect(model.pending == q)
    }
    @Test func sentSuggestionIdentityUsesUTF16LikeBrowserStrings() throws {
        let first = "é", second = "e\u{301}"
        var model = prepared(.init(canRespond: true, suggestions: [first, second]), reduced: true)
        let acceptedAction26 = model.send(first, at: 0)
        #expect(acceptedAction26)
        let q = try request(model.takeEffects())
        let acceptedAction27 = model.complete(generation: q.generation, reply: nil, at: 0)
        #expect(acceptedAction27)
        let next = try #require(model.nextSuggestion)
        #expect(next.utf16.elementsEqual(second.utf16))
        #expect(!next.utf16.elementsEqual(first.utf16))
    }
    @Test func disposalDropsUndrainedFocusClipboardAndProviderEffects() throws {
        var focused = prepared()
        focused.askLine(1, at: 0)
        focused.unmount(at: 0.1)
        #expect(focused.takeEffects().isEmpty)
        var copied = prepared()
        let acceptedAction28 = copied.activate("ai.canvas.copy", at: 0)
        #expect(acceptedAction28)
        copied.unmount(at: 0.1)
        #expect(copied.takeEffects().isEmpty)
        var pending = prepared()
        let acceptedAction29 = pending.send("Make it dark", at: 0)
        #expect(acceptedAction29)
        let generation = try #require(pending.pending?.generation)
        pending.unmount(at: 0.1)
        #expect(pending.takeEffects() == [.cancelRequest(generation)])
        let acceptedAction30 = pending.complete(
            generation: generation, reply: .init("late", code: "late"), at: 0.2)
        #expect(!acceptedAction30)
    }
    @Test func unavailabilityDropsOldAndNewFocusRevealIntents() throws {
        var model = prepared(width: 390)
        model.askLine(1, at: 0)
        model.advance(at: 0.1, visible: false)
        #expect(model.takeEffects().isEmpty)
        model.advance(at: 0.2, visible: true)
        let acceptedAction31 = model.send("Make it dark", at: 0.2)
        #expect(acceptedAction31)
        let q = try request(model.takeEffects())
        model.advance(at: 0.3, visible: false)
        let acceptedAction32 = model.complete(
            generation: q.generation, reply: .init("Edited", code: "new"), at: 0.4)
        #expect(acceptedAction32)
        #expect(model.takeEffects().isEmpty)
    }
    @Test func sameWidthCoarseChangesRefreshRetryAndToolGeometry() throws {
        var model = prepared(.init(initial: "old", canRespond: true), reduced: true)
        let acceptedAction33 = model.send("edit", at: 0)
        #expect(acceptedAction33)
        let q = try request(model.takeEffects())
        let acceptedAction34 = model.fail(generation: q.generation, message: "Offline", at: 0.1)
        #expect(acceptedAction34)
        let bounds = Rect(0, 0, 1024, 480), viewport = Rect(0, 0, 1024, 480)
        model.prepare(in: bounds, viewport: viewport, at: 0.1, reducedMotion: true, coarse: false)
        var fine = DrawingList<ControlAction>(width: 1024, height: 480)
        model.draw(into: &fine)
        let retryID = "ai.canvas.retry.\(try #require(model.messages.last?.id))"
        #expect(fine.hits.first { $0.value == retryID }?.rect.height == 30)
        model.prepare(in: bounds, viewport: viewport, at: 0.2, reducedMotion: true, coarse: true)
        var coarse = DrawingList<ControlAction>(width: 1024, height: 480)
        model.draw(into: &coarse)
        #expect(coarse.hits.first { $0.value == retryID }?.rect.height == 44)
        #expect(UIDrawingLayer.inspect(coarse.commands) != nil)
        model.prepare(in: bounds, viewport: viewport, at: 0.3, reducedMotion: true, coarse: true)
        var warm = DrawingList<ControlAction>(width: 1024, height: 480)
        model.draw(into: &warm)
        #expect(
            warm.hits.first { $0.value == retryID }?.rect
                == coarse.hits.first { $0.value == retryID }?.rect)
        let failedID = try #require(model.messages.last?.id)
        let acceptedAction35 = model.retry(message: failedID, at: 0.4)
        #expect(acceptedAction35)
        let retried = try request(model.takeEffects())
        let acceptedAction36 = model.complete(
            generation: retried.generation, reply: .init("Done", code: "new"), at: 0.5)
        #expect(acceptedAction36)
        model.prepare(in: bounds, viewport: viewport, at: 0.5, reducedMotion: true, coarse: false)
        #expect(model.logRows.last?.toolFrame.height == 64)
        model.prepare(in: bounds, viewport: viewport, at: 0.6, reducedMotion: true, coarse: true)
        #expect(model.logRows.last?.toolFrame.height == 72)
    }
}
