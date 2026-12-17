import Foundation
import OneShotUI
import Testing

private enum SourceAppAction: String, UIControlAction {
    case choose, toggle, reset, openSource
}
private struct SourceAppBuffer: UISelectableDrawing {
    var commands: [DrawCommand] = []
    var hits: [ControlRegion<SourceAppAction>] = []
    var textDocuments: [UISelectableDocument] = []
}

struct UISourceTextTests {
    @Test func rendersIntoAnAppOwnedBufferAndRetainsItsActions() throws {
        var list = SourceAppBuffer()
        UIControls.button("Open", in: Rect(0, 0, 100, 32), action: .openSource, value: "file-1", into: &list)
        UISourceTextRenderer().draw(text: "let n = 42", path: "file.swift", in: Rect(0, 40, 300, 100), into: &list)
        #expect(list.hits.count == 1 && list.hits[0].action == .openSource && list.hits[0].value == "file-1")
        let document = try #require(list.textDocuments.first)
        #expect(document.text == "let n = 42" && document.viewport == Rect(0, 40, 300, 100))
        #expect(document.lines.count == 1 && document.lines[0].start == 0)
        #expect(
            list.commands.contains {
                if case .styledText(_, let runs, _, _) = $0 {
                    runs.contains { $0.text == "42" && $0.ink == .source(.number) }
                } else {
                    false
                }
            })
    }

    @Test func layoutNormalizesLineEndingsAndTracksUTF16StartsWithoutLosingCompactText() {
        let full = UISourceTextLayout("🗡️\r\n\ta\rfinal\n")
        #expect(full.text == "🗡️\n\ta\nfinal\n")
        #expect(full.lines == ["🗡️", "\ta", "final", ""])
        #expect(full.starts == [0, 4, 7, 13] && full.height == 112)
        let compact = UISourceTextLayout("🗡️\r\n\ta\rfinal\n", compact: true)
        #expect(compact.text == full.text && compact.lines == Array(full.lines.dropLast()))
        #expect(compact.starts == [0, 4, 7] && compact.height == 76)
        #expect(UISourceTextLayout("", compact: true).lines == [""])
    }

    @Test func expandedTabsMapVisibleUTF16PositionsBackToLogicalSource() {
        let original = "\ta🗡️\tb"
        let expanded = UISourceTextRenderer.expandedSelectionLine(original)
        #expect(expanded.text == "    a🗡️  b")
        #expect(expanded.offsets == [0, 0, 0, 0, 1, 2, 3, 4, 5, 5, 6, 7])
        let line = UISelectableLine(
            rect: Rect(0, 0, 100, 20), text: expanded.text, start: 10, size: 12, mono: true, offsets: expanded.offsets)
        #expect(line.documentOffset(at: -5) == 10 && line.documentOffset(at: 4) == 11)
        #expect(line.documentOffset(at: 999) == 10 + original.utf16.count)
        #expect(line.displayOffset(at: 11) == 4 && line.displayOffset(at: 15) == 8)
        let plain = UISelectableLine(rect: line.rect, text: "abc", start: 20, size: 12, mono: true)
        #expect(plain.documentOffset(at: 999) == 23 && plain.displayOffset(at: 999) == 3)
        #expect(UISourceTextRenderer.expandTabs("a\tb\t") == "a   b   ")
        #expect(UISourceTextRenderer.expandTabs("a\tb", width: 2) == "a b")
        #expect(UISourceTextRenderer.expandTabs("a\tb", width: 0) == "a b")
    }

    @Test func lexerPreservesExistingKeywordCommentAndStringRules() {
        var lexer = UISourceHighlighter(path: "file.swift")
        let source = "let count = 42 // explain this"
        let runs = lexer.highlight(source)
        #expect(runs.map(\.text).joined() == source)
        #expect(runs.contains { $0.text == "let" && $0.ink == .source(.keyword) })
        #expect(runs.contains { $0.text == "42" && $0.ink == .source(.number) })
        #expect(runs.contains { $0.text == "// explain this" && $0.ink == .source(.comment) })
        #expect(lexer.highlight("\"// literal\"").first?.ink == .source(.string))
        _ = lexer.highlight("/* opening")
        let continued = lexer.highlight("still comment */ let n = 5")
        #expect(continued.first?.text == "still comment */" && continued.first?.ink == .source(.comment))
        #expect(continued.contains { $0.text == "let" && $0.ink == .source(.keyword) })
        var shell = UISourceHighlighter(path: "script.sh")
        #expect(
            shell.highlight("# comment") == [
                StyledTextRun("# comment", .source(.comment), style: TextStyle(italic: true))
            ])
        for path: String? in [nil, "file.unknown"] {
            var plain = UISourceHighlighter(path: path)
            #expect(plain.highlight(source) == [StyledTextRun(source, .text)])
        }
    }

    @Test func identifiesSymbolsAndKeepsLiteralContentsIntact() {
        var lexer = UISourceHighlighter(path: "main.swift")
        let source = #"let v: Value = make(false, 3, "call()") // done"#
        let runs = lexer.highlight(source)
        #expect(runs.map(\.text).joined() == source)
        for (text, role): (String, ColorRole) in [
            ("let", .keyword), ("Value", .type), ("make", .function), ("false", .type), ("3", .number),
            (#""call()""#, .string), ("=", .punctuation), ("// done", .comment),
        ] {
            #expect(runs.contains { $0.text == text && $0.ink.role == role })
        }
        #expect(runs.last?.style?.italic == true)
    }

    @Test func clippingRetainsFullTextAndReplaysCommentStateFromHiddenLines() throws {
        let text = "/* comment\ncontinued\nstill comment */ let n = 5\nlast"
        var list = UISelectableDrawingList<SourceAppAction>(width: 300, height: 20)
        let rect = Rect(10, 20, 300, 20)
        UISourceTextRenderer().draw(text: text, path: "file.swift", in: rect, scroll: 40, into: &list)
        let document = try #require(list.textDocuments.first)
        #expect(document.text == text && document.viewport == rect)
        #expect(document.lines.count == 2 && document.lines[0].start == "/* comment\ncontinued\n".utf16.count)
        #expect(document.lines[0].text == "still comment */ let n = 5")
        let runs = try #require(
            list.commands.compactMap {
                if case .styledText(_, let runs, _, _) = $0 { runs } else { nil as [StyledTextRun]? }
            }.first)
        #expect(
            runs.first?.ink == .source(.comment) && runs.contains { $0.text == "let" && $0.ink == .source(.keyword) })
        if case .clip(let clipped) = list.commands.first {
            #expect(clipped == rect)
        } else {
            Issue.record("Missing clip")
        }
        if case .unclip = list.commands.last {} else { Issue.record("Missing unclip") }
        var selection = UITextSelection(document: document, offset: text.utf16.count)
        selection.focus = 0
        #expect(selection.selectedText == text)
    }

    @Test func widthLimitsOnlyGeometryAndLargeScrollCanShowTrailingPadding() throws {
        let text = String(repeating: "x", count: 1000)
        var narrow = UISelectableDrawingList<SourceAppAction>(width: 80, height: 20)
        UISourceTextRenderer().draw(text: text, path: nil, in: Rect(0, 0, 80, 20), lineNumbers: false, into: &narrow)
        let document = try #require(narrow.textDocuments.first)
        #expect(document.text == text && document.lines[0].text.count < text.count)
        #expect(document.lines[0].rect == Rect(16, 12, 52, 20))
        #expect(!narrow.commands.contains { if case .rightText = $0 { true } else { false } })
        for path: String? in [nil, "test.swift"] {
            var padding = UISelectableDrawingList<SourceAppAction>(width: 300, height: 4)
            UISourceTextRenderer().draw(
                text: "one line", path: path, in: Rect(0, 0, 300, 4), scroll: 1_000_000, into: &padding)
            #expect(padding.textDocuments.count == 1 && padding.textDocuments[0].lines.isEmpty)
        }
        var empty = SourceAppBuffer()
        UISourceTextRenderer().draw(text: text, path: nil, in: Rect(0, 0, 0, 100), into: &empty)
        #expect(empty.commands.isEmpty && empty.textDocuments.isEmpty)
    }

    @Test func standaloneBufferAndLegacyDocumentShapeRoundTrip() throws {
        var list = UISelectableDrawingList<SourceAppAction>(width: 300, height: 100)
        UISourceTextRenderer().draw(text: "\tlet n = 1", path: "file.swift", in: Rect(0, 0, 300, 100), into: &list)
        let encoder = JSONEncoder()
        let decoded = try JSONDecoder().decode(
            UISelectableDrawingList<SourceAppAction>.self, from: encoder.encode(list))
        #expect(decoded.textDocuments[0].lines[0].offsets == list.textDocuments[0].lines[0].offsets)
        let legacy = Data(
            #"{"id":"legacy","text":"a","viewport":{"x":0,"y":0,"width":100,"height":20},"lines":[{"rect":{"x":0,"y":0,"width":100,"height":20},"text":"a","start":0,"size":12,"mono":true}]}"#
                .utf8)
        let document = try JSONDecoder().decode(UISelectableDocument.self, from: legacy)
        #expect(document.id == "legacy" && document.preservesSelectionOnUpdate == nil)
        #expect(document.lines[0].offsets == nil && document.lines[0].runs == nil)
        let fields = try #require(JSONSerialization.jsonObject(with: encoder.encode(document)) as? [String: Any])
        #expect(Set(fields.keys) == Set(["id", "text", "viewport", "lines"]))
        let lines = try #require(fields["lines"] as? [[String: Any]])
        #expect(Set(lines[0].keys) == Set(["rect", "text", "start", "size", "mono"]))
    }

    @Test func streamingReconciliationPreservesUTF16SelectionsAndRejectsReplacements() {
        func document(_ text: String, id: String = "transcript:chat", streaming: Bool = true) -> UISelectableDocument {
            var result = UISelectableDocument(text: text, viewport: Rect(0, 0, 500, 500), lines: [])
            result.id = id
            result.preservesSelectionOnUpdate = streaming
            return result
        }
        let body = "Keep 👩🏽‍💻 café é intact."
        let initial = "Assistant · Writing\n" + body
        var selection = UITextSelection(
            document: document(initial), offset: (initial as NSString).range(of: body).location)
        selection.focus = initial.utf16.count
        let appended = selection.reconcile(with: document(initial + "\nNext part"))
        #expect(appended)
        #expect(selection.selectedText == body)
        let completed = selection.reconcile(with: document("Assistant\n" + body + "\nNext part"))
        #expect(completed)
        #expect(selection.selectedText == body && selection.range.location == "Assistant\n".utf16.count)
        let savedText = selection.text
        let savedAnchor = selection.anchor
        let savedFocus = selection.focus
        let replaced = selection.reconcile(with: document("Assistant\nDifferent response\nNext part"))
        #expect(!replaced)
        let switched = selection.reconcile(with: document(selection.text, id: "transcript:other"))
        #expect(!switched)
        let untracked = selection.reconcile(with: document(selection.text + "!", streaming: false))
        #expect(!untracked)
        #expect(selection.text == savedText && selection.anchor == savedAnchor && selection.focus == savedFocus)
        selection.anchor = savedFocus
        selection.focus = savedAnchor
        let reversed = selection.reconcile(with: document("Changed header\n" + body + "\nNext part"))
        #expect(reversed)
        #expect(selection.selectedText == body && selection.anchor > selection.focus)
        let unchanged = selection.reconcile(with: document(selection.text, streaming: false))
        #expect(unchanged)
    }
}
