import Foundation
import Testing

@testable import OneShotUI

struct UICodeTabsTests {
    @Test func authoredExamplesPreserveEveryByteAndLanguageIncludingResponse() {
        let examples = UICodeTabs.examples
        #expect(examples.map(\.label) == ["JavaScript", "Python", "cURL", "Response"])
        #expect(examples.map(\.language) == [.js, .py, .sh, .json])
        let expected: [String] = [
            "const res = await fetch('https://api.example.com/v1/flows/run', {\n  method: 'POST',\n  headers: { Authorization: `Bearer ${process.env.API_KEY}` },\n  body: JSON.stringify({ flow: 'csv-import', file: 'orders-nov.csv' }),\n});\nconst run = await res.json();\nconsole.log(run.id, run.status);",
            "import os, requests\n\nres = requests.post(\n    \"https://api.example.com/v1/flows/run\",\n    headers={\"Authorization\": f\"Bearer {os.environ['API_KEY']}\"},\n    json={\"flow\": \"csv-import\", \"file\": \"orders-nov.csv\"},\n)\nrun = res.json()\nprint(run[\"id\"], run[\"status\"])",
            "curl https://api.example.com/v1/flows/run \\\n  -H \"Authorization: Bearer $API_KEY\" \\\n  -H \"Content-Type: application/json\" \\\n  -d '{\"flow\": \"csv-import\", \"file\": \"orders-nov.csv\"}'",
            "{\n  \"id\": \"run_8f2k1\",\n  \"status\": \"running\",\n  \"steps\": 6,\n  \"started_at\": \"2026-11-07T09:30:00Z\",\n  \"retries\": 3,\n  \"dry_run\": false\n}",
        ]
        for (tab, text) in zip(examples, expected) { #expect(tab.code.utf16.elementsEqual(text.utf16)) }
        var model = UICodeTabs()
        model.prepare(width: 600, at: 0)
        #expect(model.rowCount == 7)
        _ = model.select("Python", at: 0)
        #expect(model.rowCount == 9)
        _ = model.select("cURL", at: 0)
        #expect(model.rowCount == 4)
        _ = model.select("Response", at: 0)
        #expect(model.rowCount == 8)
    }

    @Test func automaticKeysWrapRequestFocusAndControlledValuesWaitForTheHost() {
        var model = UICodeTabs()
        model.prepare(width: 180, at: 0)
        model.advance(at: 0)
        let left = model.key(.left, at: 0.1)
        #expect(left)
        #expect(model.selectedLabel == "Response")
        let effects = model.drainEffects()
        #expect(effects.contains(.valueChanged("Response")) && effects.contains(.focus("Response")))
        let right = model.key(.right, at: 0.2)
        #expect(right && model.selectedLabel == "JavaScript")
        let end = model.key(.end, at: 0.3)
        #expect(end && model.selectedLabel == "Response")
        let home = model.key(.home, at: 0.4)
        #expect(home && model.selectedLabel == "JavaScript")
        let modified = model.key(.right, at: 0.5, meta: true)
        let enter = model.key(.enter, at: 0.5)
        #expect(!modified && !enter)
        var controlled = UICodeTabs(value: "absent")
        controlled.prepare(width: 180, at: 0)
        controlled.advance(at: 0)
        #expect(controlled.value == "absent" && controlled.selectedLabel == "JavaScript")
        let moved = controlled.key(.right, at: 0.1)
        #expect(moved)
        #expect(controlled.selectedLabel == "JavaScript")
        let controlledEffects = controlled.drainEffects()
        #expect(controlledEffects.contains(.valueChanged("Python")))
        controlled.setValue("Python", at: 0.2)
        #expect(controlled.selectedLabel == "Python")
        controlled.setValue(nil, at: 0.3)
        #expect(controlled.selectedLabel == "JavaScript")
    }

    @Test func interruptedHeightStartsAtTheCurrentPresentationAndMotionCanSettleImmediately() {
        var model = UICodeTabs()
        model.prepare(width: 600, at: 10)
        model.advance(at: 10)
        let start = model.preferredHeight
        _ = model.select("Python", at: 10)
        #expect(model.preferredHeight == start && model.isAnimating)
        model.advance(at: 10.08)
        let interrupted = model.preferredHeight
        #expect(interrupted > start)
        _ = model.select("cURL", at: 10.08)
        #expect(abs(model.preferredHeight - interrupted) < 0.000001)
        model.advance(at: 10.16)
        #expect(model.preferredHeight < interrupted)
        model.advance(at: 10.16, reducedMotion: true)
        #expect(model.preferredHeight == 40 + 20 + 4 * 19.8 && !model.isAnimating)
        _ = model.select("Response", at: 10.2)
        #expect(model.panelOpacity == 1 && model.panelY == 0 && !model.isAnimating)
        model.advance(at: 10.3, reducedMotion: false)
        _ = model.select("Python", at: 10.4)
        model.advance(at: 10.45, visible: false)
        #expect(!model.isAnimating && model.preferredHeight == model.maximumHeight)
        let settled = model.preferredHeight
        model.advance(at: .nan)
        model.advance(at: 9)
        #expect(model.preferredHeight == settled && model.lastTime == 10.45)
    }

    @Test func copyDispatchAndAcknowledgementUseExactSelectedPayloadAndOwnTheirTimer() {
        var model = UICodeTabs()
        model.prepare(width: 800, at: 0)
        model.advance(at: 0)
        _ = model.select("Response", at: 1)
        let response = model.requestCopy(at: 1)!
        #expect(response.text.utf16.elementsEqual(UICodeTabs.examples[3].code.utf16))
        #expect(model.feedback == .idle && model.nextDeadline == nil)
        _ = model.select("Python", at: 2)
        #expect(model.pendingCopy?.text == response.text)
        model.acknowledgeCopy(response.generation, success: true, at: 3)
        #expect(model.feedback == .copied && model.nextDeadline == 4.5)
        model.advance(at: 4.499)
        #expect(model.feedback == .copied)
        model.advance(at: 4.5)
        #expect(model.feedback == .idle && model.nextDeadline == nil)
        let old = model.requestCopy(at: 5)!
        let fresh = model.requestCopy(at: 6)!
        let cancellations = model.drainEffects()
        #expect(cancellations.contains(.cancelCopy(old.generation)))
        model.acknowledgeCopy(old.generation, success: true, at: 7)
        #expect(model.pendingCopy == fresh && model.feedback == .idle)
        model.acknowledgeCopy(fresh.generation, success: false, at: 8)
        #expect(model.feedback == .failed && model.nextDeadline == 9.5)
        let failureEffects = model.drainEffects()
        #expect(failureEffects.contains(.announcement("Couldn’t copy")))
        let pending = model.requestCopy(at: 9)!
        model.cancelCopy()
        model.acknowledgeCopy(pending.generation, success: true, at: 10)
        #expect(model.feedback == .idle && model.nextDeadline == nil && model.pendingCopy == nil)
    }

    @Test func syntaxPreservesUTF16AndTheSourceLongLineAndNewlineRules() {
        let samples: [(UICodeTabs.Language, String)] = [
            (.js, "const café = '👩🏽‍💻 e\u{301}'; // comment"),
            (.py, "print(f\"👨‍👧 {value}\") # comment"),
            (.sh, "  curl 'https://é.example/😀' -H \"$API_KEY\""),
            (.json, "{\"emoji\":\"😀 e\u{301}\",\"count\":-42,\"ok\":true}"),
        ]
        for (language, text) in samples {
            let runs = UICodeTabs.highlight(text, language: language)
            #expect(runs.flatMap { $0.text.utf16 }.elementsEqual(text.utf16))
            #expect(runs.contains { $0.ink != .text })
        }
        let long = String(repeating: "😀", count: 1001)
        #expect(UICodeTabs.highlight(long) == [StyledTextRun(long, .text)])
        #expect(UICodeTabs.highlight("consté").first == StyledTextRun("const", .danger))
        #expect(UICodeTabs.highlight("١٢", language: .json) == [StyledTextRun("١٢", .text)])
        #expect(UICodeTabs.highlight("fn\u{FEFF}()").first == StyledTextRun("fn", .accent))
        #expect(UICodeTabs.highlight("fn\u{85}()").allSatisfy { $0.ink == .text })
        var model = UICodeTabs(tabs: [.init(label: "Unicode", code: "é\ne\u{301}\r\n\n")])
        model.prepare(width: 180, at: 0)
        #expect(model.rowCount == 3)
        #expect(model.highlightedRuns(at: 1).map(\.text).joined().utf16.elementsEqual("e\u{301}\r".utf16))
        let copy = model.requestCopy(at: 0)
        #expect(copy?.text.utf16.elementsEqual("é\ne\u{301}\r\n\n".utf16) == true)
    }

    @Test func manualTabScrollSurvivesWarmPreparationUntilSelectionChanges() {
        var model = UICodeTabs()
        model.prepare(width: 160, at: 0)
        model.advance(at: 0, reducedMotion: true)
        let moved = model.scrollTabs(by: 80, at: 0)
        let offset = model.navigation.scrollOffset
        #expect(moved && offset > 0 && model.selectedLabel == "JavaScript")
        model.prepare(width: 160, at: 0)
        #expect(model.navigation.scrollOffset == offset)
        _ = model.select("Response", at: 1)
        let responseOffset = model.navigation.scrollOffset
        #expect(responseOffset > offset)
        model.prepare(width: 160, at: 1)
        #expect(model.navigation.scrollOffset == responseOffset)
        _ = model.select("JavaScript", at: 2)
        #expect(model.navigation.scrollOffset == 0)
    }

    @Test func narrowClipsBoundedRowsAndScrollResidualPreserveOuterPageInput() {
        let text = (0..<5000).map { "const line\($0) = '" + String(repeating: "long ", count: 30) + "';" }.joined(
            separator: "\n")
        var model = UICodeTabs(tabs: [
            .init(label: "Long", code: text, language: .js), .init(label: "Short", code: "ok"),
        ])
        model.prepare(width: 120, at: 0)
        model.advance(at: 0, reducedMotion: true)
        let bounds = Rect(10, 20, 120, 120)
        let g = model.layout(in: bounds)
        #expect(g.maximumCodeScrollX > 0 && g.maximumCodeScrollY > 0)
        let scroll = model.scrollCode(dx: 100_000, dy: 200_000, in: bounds)
        #expect(scroll.changed && scroll.remainderX > 0 && scroll.remainderY > 0)
        #expect(scroll.consumedX == g.maximumCodeScrollX && scroll.consumedY == g.maximumCodeScrollY)
        let edge = model.scrollCode(dx: 11, dy: 17, in: bounds)
        #expect(!edge.changed && edge.remainderX == 11 && edge.remainderY == 17)
        var list = DrawingList<ControlAction>(width: 140, height: 160)
        model.draw(id: "code.tabs", in: bounds, into: &list)
        #expect(list.commands.count < 100)
        #expect(list.hits.allSatisfy { bounds.contains($0.rect) })
        #expect(list.hits.first { $0.value == "code.tabs.code" }?.accessibility.only == false)
        _ = model.select("Short", at: 1)
        #expect(model.scrollX == 0 && model.scrollY == 0)
        for width in [1.0, 12, 32, 80, 294, 800] {
            model.prepare(width: width, viewportWidth: 800, at: 1)
            let r = Rect(7, 9, width, 100)
            var drawn = DrawingList<ControlAction>(width: width + 20, height: 120)
            model.draw(id: "code.tabs", in: r, into: &drawn)
            #expect(drawn.hits.allSatisfy { r.contains($0.rect) })
        }
    }

    @Test func warmDrawsAreDeterministicAndEmptyTabsRenderNothing() throws {
        var model = UICodeTabs(defaultValue: "Response")
        model.prepare(width: 700, at: 0)
        model.advance(at: 0, reducedMotion: true)
        let revision = model.preparationRevision
        let bounds = Rect(0, 0, 700, model.preferredHeight)
        var a = DrawingList<ControlAction>(width: 700, height: bounds.height)
        var b = DrawingList<ControlAction>(width: 700, height: bounds.height)
        model.draw(id: "code.tabs", in: bounds, into: &a)
        model.draw(id: "code.tabs", in: bounds, into: &b)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(try encoder.encode(a.commands) == encoder.encode(b.commands))
        #expect(model.preparationRevision == revision)
        #expect(
            a.hits.filter { $0.accessibility.role == .tab && $0.accessibility.checked == true }.map(
                \.accessibility.label) == ["Response"])
        let modelID = model.tabID("Response", id: "code.tabs")
        #expect(model.label(forTabID: modelID, id: "code.tabs") == "Response")
        var empty = UICodeTabs(tabs: [])
        empty.prepare(width: 700, at: 0)
        var list = DrawingList<ControlAction>(width: 700, height: 200)
        empty.draw(id: "empty", in: Rect(0, 0, 700, 200), into: &list)
        let emptyCopy = empty.requestCopy(at: 0)
        #expect(empty.preferredHeight == 0 && empty.selectedLabel == nil && emptyCopy == nil)
        #expect(list.commands.isEmpty && list.hits.isEmpty)
    }
}
