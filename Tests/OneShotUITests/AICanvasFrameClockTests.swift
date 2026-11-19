import Testing
@testable import OneShotUI

struct AICanvasFrameClockTests {
    @Test func repeatedPreparationCannotConsumeEmptyAddedRowsWithoutANewFrame() throws {
        var model = UIAICanvas(initial: "anchor", canRespond: true)
        let bounds = Rect(0, 0, 1000, 480)
        model.prepare(id: "canvas", in: bounds, viewport: bounds, at: 0)
        let sent = model.send("edit", at: 0.1)
        #expect(sent)
        let request = try #require(
            model.takeEffects().compactMap { effect -> UIAICanvas.Request? in
                if case .respond(let request) = effect { return request }
                return nil
            }.first)
        let completed = model.complete(
            generation: request.generation, reply: .init("Done", code: "\n\nanchor"), at: 1)
        #expect(completed)
        let first = try #require(model.edit)
        #expect(first.rows[first.typing].text.isEmpty)
        for _ in 0..<8 { model.prepare(id: "canvas", in: bounds, viewport: bounds, at: 1) }
        #expect(
            model.edit?.typing == first.typing && model.edit?.characters == 0
                && model.edit?.phase == .type)
        model.advance(at: 1.016)
        let second = try #require(model.edit)
        #expect(
            second.typing == first.typing + 1 && second.characters == 0 && second.phase == .type)
        let revision = model.revision
        for _ in 0..<8 { model.prepare(id: "canvas", in: bounds, viewport: bounds, at: 1.016) }
        #expect(
            model.edit?.typing == second.typing && model.edit?.characters == 0
                && model.revision == revision)
        model.advance(at: 1.032)
        #expect(model.edit?.phase == .hold)
    }
}
