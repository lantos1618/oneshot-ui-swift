import Foundation
import Testing
@testable import OneShotUI

@Suite("Native AgentComposer source semantics") struct AgentComposerTests {
    private func prepared(
        _ initial: UIAgentComposer = UIAgentComposerFixtures.model(), width: Double = 1024,
        reduced: Bool = true
    ) -> UIAgentComposer {
        var model = initial
        model.prepare(
            in: Rect(
                0, 0, width, UIAgentComposer.measuredHeight(width: width, viewportWidth: width)),
            viewport: Rect(0, 0, width, 1200), at: 0, reducedMotion: reduced)
        return model
    }
    private func request(_ effects: [UIAgentComposer.Effect]) throws -> UIAgentComposer.Request {
        try #require(
            effects.compactMap {
                if case .send(let request) = $0 { return request }
                return nil
            }.last)
    }
    private func send(_ text: String, to model: inout UIAgentComposer, at time: Double = 0) -> Bool
    {
        model.updateField("ai.composer.input", text: text, at: time)
        return model.submit(at: time)
    }
    @Test func configurableDefaultsMatchTheSource() {
        let model = prepared(UIAgentComposer())
        #expect(model.mode.id == "approve")
        #expect(model.settings.model == "Default model")
        #expect(model.settings.speed == "Normal")
        #expect(model.settings.effort == "Medium")
        #expect(model.settings.temp == 0.7)
        #expect(model.settings.memory && model.settings.cites && model.settings.web)
        #expect(model.files.isEmpty && model.queue.isEmpty && model.messages.isEmpty)
        #expect(!model.canSend)
        #expect(model.placeholder == "Ask anything, or drop files here")
        let fixture = UIAgentComposerFixtures.model()
        #expect(fixture.items.count == 3)
        #expect(fixture.connectors.count == 9)
        #expect(fixture.connectors.filter(\.on).map(\.name) == ["Exa", "GitHub", "Google Drive"])
        #expect(fixture.models.count == 5)
        #expect(fixture.samples[0].files[0].bytes == 248000)
    }
    @Test func sendsExactContextAttachmentsAndSettingsToTheHost() throws {
        var model = prepared()
        model.addContext("Invoice #1042", at: 0)
        model.addContext("Invoice #1042", at: 0)
        model.addFiles(
            [.init(id: "1", name: "report.pdf", mimeType: "application/pdf", bytes: 50)], at: 0)
        let accepted = send("  Summarise  ", to: &model)
        #expect(accepted)
        let request = try request(model.takeEffects())
        #expect(request.draft.text == "Summarise")
        #expect(request.draft.context == ["Invoice #1042"])
        #expect(request.draft.files.first?.name == "report.pdf")
        #expect(request.mode.id == "approve")
        #expect(request.settings == model.settings)
        #expect(request.connectors == ["Exa", "GitHub", "Google Drive"])
        #expect(model.draft.isEmpty && model.files.isEmpty && model.context.isEmpty)
        #expect(model.messages.count == 2)
        #expect(model.busy)
    }
    @Test func queueKeepsTenFollowupsAndRetainsTheEleventhDraft() throws {
        var model = prepared()
        let accepted = send("first", to: &model)
        #expect(accepted)
        _ = try request(model.takeEffects())
        for i in 0..<10 {
            let queued = send("followup \(i)", to: &model)
            #expect(queued)
        }
        let refused = send("keep me", to: &model)
        #expect(!refused)
        #expect(model.queue.count == 10)
        #expect(model.draft == "keep me")
        #expect(model.status == "Queue is full")
        #expect(model.messages.count == 2)
        let removed = model.activate("ai.composer.queue.4", at: 0)
        #expect(removed)
        #expect(model.queue.count == 9)
        #expect(!model.queue.contains { $0.text == "followup 4" })
    }
    @Test func queuedDispatchTakesCurrentSettingsAndAdvancesAfterCompletion() throws {
        var model = prepared()
        _ = send("first", to: &model)
        let first = try request(model.takeEffects())
        _ = send("second", to: &model)
        let changed = model.setModel("Open 70B", at: 0.1)
        #expect(changed)
        let completed = model.complete(
            generation: first.generation, reply: .init(text: "Ready"), at: 0.2)
        #expect(completed)
        let second = try request(model.takeEffects())
        #expect(second.draft.text == "second")
        #expect(second.settings.model == "Open 70B")
        #expect(second.generation > first.generation)
        #expect(model.messages.count == 4)
        #expect(model.queue.isEmpty)
    }
    @Test func nearestModelStepUsesRelativePositionAndKeepsExactNames() {
        #expect(
            UIAgentComposer.nearest(
                ["Off", "Low", "High"], "High", ["Low", "Medium", "High", "Max"]) == "High")
        #expect(
            UIAgentComposer.nearest(
                ["Minimal", "Low", "Medium", "High", "Ultra"], "Max",
                ["Low", "Medium", "High", "Max"]) == "Ultra")
        var model = prepared()
        model.settings.effort = "Max"
        let changed = model.setModel("Reasoner R2", at: 0)
        #expect(changed)
        #expect(model.settings.effort == "Ultra")
        #expect(model.settings.speed == "Normal")
    }
    @Test func approvalDisplaysAuthoritativeActionAndWaitsForHostConfirmation() throws {
        var model = prepared()
        _ = send("send", to: &model)
        let first = try request(model.takeEffects())
        let reply = UIAgentComposerFixtures.response(to: first),
            action = try #require(reply.needsApproval)
        let completed = model.complete(generation: first.generation, reply: reply, at: 0.1)
        #expect(completed)
        #expect(model.waiting)
        #expect(model.messages.last?.action == action)
        #expect(model.placeholder == "Approve or deny above to continue")
        let blocked = send("not yet", to: &model, at: 0.1)
        #expect(!blocked)
        let id = try #require(model.messages.last?.id)
        let decided = model.decide(messageID: id, approved: true, at: 0.2)
        #expect(decided)
        let duplicate = model.decide(messageID: id, approved: false, at: 0.2)
        #expect(!duplicate)
        #expect(model.messages.last?.approval == nil)
        let
            approvals = model.takeEffects().compactMap {
                if case .approval(let value) = $0 { return value }
                return nil
            }, approval = try #require(approvals.first)
        #expect(approval.action == action)
        #expect(approval.approved)
        let stale = model.completeApproval(
            generation: approval.generation + 1, confirmed: true, at: 0.3)
        #expect(!stale)
        let done = model.completeApproval(
            generation: approval.generation, confirmed: false, at: 0.4)
        #expect(done)
        #expect(
            model.messages.last?.approval?.text
                == "Approved. The app hasn’t confirmed that the action ran.")
        #expect(!model.busy)
    }
    @Test func denialAndDemoNeverInventConfirmedExecution() throws {
        for approved in [false, true] {
            var model = prepared()
            _ = send("act", to: &model)
            let first = try request(model.takeEffects())
            let completed = model.complete(
                generation: first.generation,
                reply: .init(
                    needsApproval: .init(tool: "tool", summary: "Exact summary"), demo: true), at: 0
            )
            #expect(completed)
            let id = try #require(model.messages.last?.id)
            let decided = model.decide(messageID: id, approved: approved, at: 0)
            #expect(decided)
            #expect(model.messages.last?.approval?.confirmed == false)
            #expect(model.pendingApproval == nil)
            let remaining = model.takeEffects()
            #expect(
                !remaining.contains {
                    if case .approval = $0 { return true }
                    return false
                })
        }
        let denied = UIAgentComposer.Approval(approved: false, confirmed: true)
        #expect(denied.text == "Not approved. The action was not run.")
    }
    @Test func fixturesUseSourceRiskAndModeRulesWithoutRunningAnything() throws {
        for (mode, text, tool) in [
            ("approve", "create a ticket", nil), ("approve", "email them", Optional("gmail.send")),
            ("ask", "create a ticket", Optional("linear.createIssue")),
            ("yolo", "delete and send", nil),
        ] {
            var model = prepared()
            model.modeID = mode
            _ = send(text, to: &model)
            let request = try request(model.takeEffects()),
                reply = UIAgentComposerFixtures.response(to: request)
            #expect(reply.needsApproval?.tool == tool)
            if tool == "gmail.send" {
                #expect(
                    reply.needsApproval?.recipients == [
                        "ap@northwind.example", "sam.lee@northwind.example",
                    ])
                #expect(reply.needsApproval?.args["attachments"] == .string("none"))
            }
        }
    }
    @Test func sourceAttachmentLimitsNameRejectedFilesAndAllowRepeatedSamples() {
        var model = prepared()
        model.addFiles([.init(id: "big", name: "huge.bin", bytes: 20 * 1024 * 1024 + 1)], at: 0)
        #expect(model.files.isEmpty)
        #expect(model.note == "“huge.bin” is over 20 MB")
        let opened = model.activate("ai.composer.add", at: 0)
        #expect(opened)
        let sample = model.activate("ai.composer.sample.0", at: 0)
        #expect(sample)
        _ = model.activate("ai.composer.add", at: 0)
        _ = model.activate("ai.composer.sample.0", at: 0)
        #expect(model.files.count == 2)
        model.addFiles((0..<25).map { .init(id: "\($0)", name: "\($0).txt") }, at: 0)
        #expect(model.files.count == 20)
        #expect(model.note == "Up to 20 files: 7 weren’t added")
    }
    @Test func filePickerAndClipboardRemainGenerationCheckedHostEffects() throws {
        var model = prepared()
        _ = model.activate("ai.composer.add", at: 0)
        let picked = model.activate("ai.composer.photos", at: 0)
        #expect(picked)
        #expect(model.files.isEmpty)
        let pickedEffects = model.takeEffects()
        #expect(
            pickedEffects.contains(.pickFiles(generation: model.fileGeneration, accept: "image/*")))
        let old = model.fileGeneration
        _ = send("go", to: &model)
        _ = try request(model.takeEffects())
        model.addFiles([.init(id: "late", name: "late.pdf")], generation: old, at: 0.1)
        #expect(model.files.isEmpty)
        model.requestPaste(at: 0.1)
        let pastedEffects = model.takeEffects()
        #expect(pastedEffects.contains(.readClipboard(generation: model.fileGeneration)))
    }
    @Test func selectionPasteAndFinalHiddenNativeSnapshotPreserveText() {
        var model = prepared()
        model.updateField(
            "ai.composer.input", text: "hello world", generation: model.generation,
            selection: NSRange(location: 6, length: 5), at: 0)
        model.paste(text: "there", files: [], generation: model.fileGeneration, at: 0)
        #expect(model.draft == "hello there")
        #expect(model.fields.first?.selection == NSRange(location: 11, length: 0))
        model.updateField("ai.composer.input", text: "hello there", at: 0)
        #expect(model.fields.first?.selection == NSRange(location: 11, length: 0))
        model.prepare(
            in: Rect(0, 0, 1024, 440), viewport: Rect(0, 0, 1024, 1000), at: 0.1, available: false)
        model.updateField("ai.composer.input", text: "final", generation: model.generation, at: 0.1)
        #expect(model.draft == "final")
        #expect(model.fields.isEmpty)
    }
    @Test func markedTextAndModifiedNavigationAreReservedForNativeEditor() {
        var model = prepared()
        model.updateField("ai.composer.input", text: "draft", isComposing: true, at: 0)
        let committed = model.commitField("ai.composer.input", at: 0)
        #expect(!committed)
        let composed = model.key(
            "Enter", focused: "ai.composer.input", at: 0, isEditing: true, isComposing: true)
        #expect(!composed)
        model.updateField("ai.composer.input", text: "draft", isComposing: false, at: 0)
        let newline = model.key(
            "Enter", focused: "ai.composer.input", at: 0, modifiers: [.shift], isEditing: true)
        #expect(!newline)
        #expect(model.messages.isEmpty)
        let stale = model.generation + 1
        model.updateField("ai.composer.input", text: "stale", generation: stale, at: 0)
        #expect(model.draft == "draft")
    }
    @Test func menuRovingStartsAtCheckedModeAndEscapeRestoresTrigger() {
        var model = prepared()
        let opened = model.activate("ai.composer.mode", at: 0)
        #expect(opened)
        #expect(model.panelSelection == 1)
        let openedEffects = model.takeEffects()
        #expect(openedEffects.contains(.focus(id: "ai.composer.modeChoice.1", selectAll: false)))
        model.prepare(
            in: Rect(0, 0, 1024, 440), viewport: Rect(0, 0, 1024, 1000), at: 0, reducedMotion: true)
        let moved = model.key("End", focused: "ai.composer.modeChoice.1", at: 0)
        #expect(moved)
        let chosen = model.key("Enter", focused: "ai.composer.modeChoice.2", at: 0)
        #expect(chosen)
        #expect(model.modeID == "yolo")
        #expect(model.panel == nil)
        _ = model.activate("ai.composer.mode", at: 0)
        _ = model.takeEffects()
        let escaped = model.key("Escape", focused: "ai.composer.modeChoice.2", at: 0)
        #expect(escaped)
        let escapedEffects = model.takeEffects()
        #expect(escapedEffects.contains(.focus(id: "ai.composer.mode", selectAll: false)))
    }
    @Test func settingsSlidersSearchAndSwitchesChangeRealPayloadState() {
        var model = prepared()
        _ = model.activate("ai.composer.settings", at: 0)
        _ = model.activate("ai.composer.advanced", at: 0)
        let changed = model.setSlider("ai.composer.temperature", value: 0.92, at: 0)
        #expect(changed)
        #expect(model.settings.temp == 0.9)
        _ = model.activate("ai.composer.memory", at: 0)
        #expect(!model.settings.memory)
        let stepped = model.setSlider("ai.composer.speed", value: 1, at: 0)
        #expect(stepped)
        #expect(model.settings.speed == "Fast")
        _ = model.activate("ai.composer.manageConnectors", at: 0)
        model.updateField("ai.composer.connectorSearch", text: "mcp", at: 0)
        #expect(model.shownConnectors.map(\.name) == ["Postgres", "Filesystem"])
        _ = model.activate("ai.composer.connector.6", at: 0)
        #expect(model.connectors[6].on)
    }
    @Test func errorsRetryInPlaceAndIgnoreOldProviderGenerations() throws {
        var model = prepared()
        _ = send("question", to: &model)
        let first = try request(model.takeEffects())
        let stale = model.complete(
            generation: first.generation + 1, reply: .init(text: "wrong"), at: 0)
        #expect(!stale)
        let failed = model.fail(generation: first.generation, message: "offline", at: 0)
        #expect(failed)
        let id = try #require(model.messages.last?.id),
            retried = model.retry(messageID: id, at: 0.1)
        #expect(retried)
        let retry = try request(model.takeEffects())
        #expect(retry.generation > first.generation)
        #expect(retry.draft == first.draft)
        #expect(model.messages.count == 2)
        let old = model.complete(generation: first.generation, reply: .init(text: "late"), at: 0.2)
        #expect(!old)
    }
    @Test func streamingUsesSourceWordDelaySkipsAndVisibilityResumption() throws {
        var model = prepared(reduced: false)
        _ = send("hi", to: &model)
        let request = try request(model.takeEffects())
        _ = model.complete(
            generation: request.generation, reply: .init(text: "one two three"), at: 0)
        model.advance(at: 0.039, randomSample: { 0.1 })
        #expect(model.messages.last?.shownText == "")
        model.advance(at: 0.08, randomSample: { 0.9 })
        #expect(model.messages.last?.shownText == "one")
        model.advance(at: 1, visible: false)
        #expect(model.nextDeadline == nil)
        model.advance(at: 10, visible: true)
        #expect(model.messages.last?.shownText == "one")
        model.advance(at: 10.04, randomSample: { 0.9 })
        #expect(model.messages.last?.shownText == "one two")
        model.advance(at: 10.08, reducedMotion: true)
        #expect(model.messages.last?.shownText == "one two three")
        #expect(!model.busy)
        #expect(!model.isAnimating)
    }
    @Test func unmountCancelsBothProvidersAndRejectsLateWork() throws {
        var model = prepared()
        _ = send("hello", to: &model)
        let request = try request(model.takeEffects())
        model.unmount(at: 0.1)
        let unmountedEffects = model.takeEffects()
        #expect(unmountedEffects == [.cancel(request.generation)])
        let late = model.complete(
            generation: request.generation, reply: .init(text: "late"), at: 0.2)
        #expect(!late)
        #expect(model.fields.isEmpty)
        #expect(model.nextDeadline == nil)
        let malformed = model.activate("ai.composer.approve.-1", at: 0.3)
        #expect(!malformed)
    }
    @Test func nativeCommandsOverlaysAndHitFramesAreFiniteAtBothBreakpoints() throws {
        for width in [390.0, 1280] {
            var model = prepared(width: width)
            for tool in ["add", "mode", "connectors", "settings"] {
                let opened = model.activate("ai.composer." + tool, at: 0)
                #expect(opened)
                model.prepare(
                    in: Rect(
                        20, 20, width - 40,
                        UIAgentComposer.measuredHeight(width: width - 40, viewportWidth: width)),
                    viewport: Rect(0, 0, width, 1000), at: 0, reducedMotion: true)
                var drawing = DrawingList<ControlAction>(width: width, height: 1000)
                model.draw(into: &drawing)
                model.drawOverlays(into: &drawing)
                #expect(UIDrawingLayer.inspect(drawing.commands) != nil)
                _ = try JSONEncoder().encode(drawing)
                let hitsFinite = drawing.hits.allSatisfy {
                    [$0.rect.x, $0.rect.y, $0.rect.width, $0.rect.height].allSatisfy { $0.isFinite }
                        && $0.rect.width > 0 && $0.rect.height > 0
                }
                #expect(hitsFinite)
                let panels = try #require(model.layout?.panel)
                #expect(panels.x >= 8 && panels.x + panels.width <= width - 8)
                model.closePanel(at: 0)
            }
        }
    }
    @Test func liveStreamsUseSharedConversationQueueStopAndMetadata() throws {
        var model = prepared(
            UIAgentComposer(items: UIAgentComposerFixtures.items, live: UIAIChatState()))
        model.addContext("Invoice #1042", at: 0)
        _ = send("hello", to: &model)
        let
            sends = model.takeEffects().compactMap {
                if case .live(.send(let request)) = $0 { return request }
                return nil
            }, request = try #require(sends.first)
        #expect(request.messages.last?.metadata?["mode"] == .string("approve"))
        #expect(request.messages.last?.metadata?["context"] == .array([.string("Invoice #1042")]))
        let accepted = model.receive(.textDelta("Hello"), generation: request.generation, at: 0.1)
        #expect(accepted)
        _ = send("followup", to: &model, at: 0.1)
        #expect(model.queue.count == 1)
        let finished = model.finish(generation: request.generation, at: 0.2)
        #expect(finished)
        #expect(model.queue.isEmpty)
        #expect(model.live?.messages.last?.text == "followup")
        model.cancel(at: 0.3)
        let late = model.receive(.textDelta("late"), generation: request.generation, at: 0.4)
        #expect(!late)
    }
    @Test func addSelectionConsumesOnlyTheSelectedDocumentExcerpt() {
        for keyboard in [false, true] {
            var model = prepared()
            model.setDocumentSelection("Q3 revenue", at: 0)
            let handled =
                keyboard
                ? model.key("Enter", focused: "ai.composer.addSelection", at: 0)
                : model.activate("ai.composer.addSelection", at: 0)
            #expect(handled)
            #expect(model.context == ["“Q3 revenue”"])
            #expect(model.selectionText.isEmpty)
            let duplicate = model.activate("ai.composer.addSelection", at: 0)
            #expect(!duplicate)
            #expect(model.context.count == 1)
        }
    }
}
