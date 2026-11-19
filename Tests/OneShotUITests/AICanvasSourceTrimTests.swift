import Testing
@testable import OneShotUI

struct AICanvasSourceTrimTests {
    @Test func sourceWhitespaceTrimsBeforeSuggestionIdentityAndScriptMatching() throws {
        var model = UIAICanvasFixtures.model()
        model.prepare(
            id: "canvas", in: Rect(0, 0, 1000, 480), viewport: Rect(0, 0, 1000, 480), at: 0,
            reducedMotion: true)
        let accepted = model.send("\u{FEFF}\u{00A0}Make it dark\u{2029}", at: 0)
        #expect(accepted)
        let request = try #require(
            model.takeEffects().compactMap { effect -> UIAICanvas.Request? in
                if case .respond(let request) = effect { return request }
                return nil
            }.first)
        #expect(request.prompt == "Make it dark" && model.sent == ["Make it dark"])
        #expect(
            UIAICanvasFixtures.response(to: request).code == UIAICanvasFixtures.scripts.last?.code)
    }
    @Test func NELRemainsANonemptyPromptForBothNativeDrawingAndSubmission() throws {
        var model = UIAICanvas(initial: "anchor", canRespond: true)
        model.prepare(
            id: "canvas", in: Rect(0, 0, 1000, 480), viewport: Rect(0, 0, 1000, 480), at: 0)
        model.updateField("canvas.input", text: "\u{85}", at: 0)
        var list = DrawingList<ControlAction>(width: 1000, height: 480)
        model.draw(id: "canvas", into: &list)
        #expect(list.hits.contains { $0.value == "canvas.send" })
        let accepted = model.commitField("canvas.input", at: 0)
        #expect(accepted)
        let request = try #require(
            model.takeEffects().compactMap { effect -> UIAICanvas.Request? in
                if case .respond(let request) = effect { return request }
                return nil
            }.first)
        #expect(request.prompt == "\u{85}")
    }
}
