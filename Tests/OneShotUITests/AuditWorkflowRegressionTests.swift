import Foundation
import Testing

@testable import OneShotUI

@Suite("Audit workflow regressions")
struct AuditWorkflowRegressionTests {
    @Test func longToolIdentityRemainsOneToolAcrossStreamEvents() throws {
        let id = String(repeating: "call", count: 75)
        var messages = UIAIStream.apply(.toolStart(id: id, name: "lookup"), to: [])
        messages = UIAIStream.apply(.toolArgsDelta(id: id, delta: "{\"n\":1}"), to: messages)
        messages = UIAIStream.apply(.toolResult(id: id, result: .bool(true)), to: messages)
        #expect(messages[0].parts.count == 1)
        guard case .tool(let tool) = messages[0].parts[0] else {
            Issue.record("Missing tool")
            return
        }
        #expect(tool.id == id && tool.args == .object(["n": .number(1)]))
        #expect(tool.result == .bool(true) && tool.state == .done)
    }

    @Test func rejectedComposerFocusDoesNotConsumeTimeOrEmitEffects() {
        var model = UIAgentComposer()
        model.prepare(
            in: Rect(0, 0, 1024, 300), viewport: Rect(0, 0, 1024, 1200),
            at: 0, reducedMotion: true)
        _ = model.takeEffects()
        let rejected = model.prepareFocus(id: "other.input", at: 10)
        let effects = model.takeEffects()
        #expect(!rejected)
        #expect(model.focusedID == nil && effects.isEmpty)
        // A rejected event at a later time must not reject this valid earlier event.
        let accepted = model.prepareFocus(id: "ai.composer.input", at: 1)
        #expect(accepted)
        #expect(model.focusedID == "ai.composer.input")
    }

    @Test func longSourceChipsStayAboveMessageActions() throws {
        let message = UIAIMessage(
            id: "sources", role: .assistant,
            parts: (0..<4).map {
                .source(
                    .init(
                        url: "https://example.com/\($0)",
                        title: String(repeating: "Long source title ", count: 4)))
            }, status: .done)
        let layout = UIChatMessage.layout(message, in: Rect(10, 20, 426, 0))
        var drawing = DrawingList<ControlAction>(width: 500, height: 600)
        UIChatMessageDrawing.draw(message, layout: layout, into: &drawing)
        let sources = drawing.hits.filter { $0.value.contains(".source.") }
        let actions = try #require(layout.blocks.first { if case .actions = $0.kind { true } else { false } })
        #expect(sources.count == 4)
        #expect(sources.allSatisfy { $0.rect.y + $0.rect.height <= actions.rect.y })
        for pair in zip(sources, sources.dropFirst()) {
            #expect(pair.0.rect.y < pair.1.rect.y)
        }
    }

    @Test func livePresentationRemovesHeaderAndFeedbackAndInvalidatesHeight() {
        let message = UIAIMessage(
            id: "answer", role: .assistant,
            parts: [.text(.init(text: "Hello"))], status: .done)
        let bounds = Rect(0, 0, 500, 600)
        var conversation = UIConversation()
        conversation.synchronize(messages: [message], in: bounds)
        let previous = conversation.contentHeight
        conversation.synchronize(
            messages: [message], in: bounds,
            presentation: .init(showsHeader: false, showsFeedback: false))
        let layout = conversation.layout(messages: [message], in: bounds)
        #expect(conversation.contentHeight < previous)
        #expect(!layout.items[0].message.blocks.contains { if case .name = $0.kind { true } else { false } })
        var drawing = DrawingList<ControlAction>(width: 500, height: 600)
        UIChatMessageDrawing.draw(message, layout: layout.items[0].message, into: &drawing)
        #expect(!drawing.hits.contains { $0.value.contains(".rate.") })
        #expect(drawing.hits.contains { $0.value.contains(".copy.") })
    }

    @Test func paymentReceiptUsesSubmittedOrderAfterCartChanges() throws {
        var checkout = UICheckout(
            items: [.init(id: "item", name: "Item", detail: "", price: 10, qty: 1)],
            vatRate: 0, defaultDetails: .init(email: "a@example.test"), currentYear: 2026, currentMonth: 11)
        checkout.advance(at: 0, visible: true, reducedMotion: true)
        checkout.activate("next", at: 0)
        checkout.activate("next", at: 0)
        _ = checkout.input(field: "card", text: "4242424242424242", selection: NSRange(location: 16, length: 0), at: 0)
        _ = checkout.input(field: "expiry", text: "1229", selection: NSRange(location: 4, length: 0), at: 0)
        _ = checkout.input(field: "cvc", text: "123", selection: NSRange(location: 3, length: 0), at: 0)
        checkout.activate("pay", at: 0)
        let requests = checkout.takeEffects().compactMap { effect -> UInt64? in
            if case .pay(let id, _, _) = effect { return id }
            return nil
        }
        let request = try #require(requests.last)
        checkout.activate("back", at: 0)
        checkout.activate("back", at: 0)
        checkout.activate("qty.item.plus", at: 0)
        #expect(checkout.total == 20)
        checkout.resolvePayment(id: request, outcome: .success, at: 0)
        #expect(checkout.completedOrder?.total == 10)
        #expect(checkout.paidText == "€10.00 paid")
        let completion = checkout.takeEffects()
        #expect(completion.contains { if case .completed(let order) = $0 { order.total == 10 } else { false } })
    }

    @Test func initialWorkStateHonorsStationCapacity() throws {
        let graph = try UIWorkflowMachinesGraph([
            .init(
                "worker",
                .init(
                    name: "Worker", event: "work", start: "work",
                    states: [
                        .init(
                            "work",
                            .init(
                                line: "line", station: "only", label: "Work", work: 1, next: .state("done")))
                    ]))
        ])
        let engine = try UIWorkflowMachinesEngine(graph: graph, order: ["worker"], options: .init(lap: (0, 0)))
        engine.fire("worker")
        engine.fire("worker")
        engine.tick(0)
        let tokens = engine.jobs.flatMap(\.tokens)
        #expect(tokens.filter { $0.phase == .work }.count == 1)
        #expect(tokens.filter { $0.phase == .queue }.count == 1)
        for _ in 0..<40 { engine.tick(0.1) }
        #expect(engine.jobs.count == 2 && engine.jobs.allSatisfy(\.done))
    }
}
