import Foundation
import Testing

@testable import OneShotUI

@Suite("Rich text document and source policies") struct RichTextEditorTests {
    @Test func sanitizerDropsExecutableAndEmbeddedContentAndAttributes() {
        let source =
            "<!--ignored--><h1 onclick='run()'>Title</h1><div class='x'>A <span style='color:red'>plain</span><img src='https://tracker'> word<script>if (a < b) steal()</script> after</div><svg><text>bad</text></svg><iframe src='x'>bad</iframe><textarea>bad</textarea>"
        #expect(UIRichTextHTML.sanitize(source) == "<h2>Title</h2><p>A plain word after</p>")
        let aliases = "<h4>Small</h4><strike>x</strike><del>y</del><ins>z</ins>"
        #expect(UIRichTextHTML.sanitize(aliases) == "<h3>Small</h3><s>x</s><s>y</s><u>z</u>")
    }
    @Test func sanitizerLinksAndEntitiesUseOneBoundary() {
        let html =
            "<p>&lt;x&gt; &amp; &quot;q&quot; &#39;a&#39; &nbsp;</p><a href='jav&#x61;script:run()' target='_blank'>bad</a><a href='java&#10;script:run()'>also bad</a><a href='/docs?q=1&amp;x=2' style='color:red'>Docs</a>"
        #expect(
            UIRichTextHTML.sanitize(html)
                == "<p>&lt;x&gt; &amp; \"q\" 'a' &nbsp;</p>badalso bad<a href=\"/docs?q=1&amp;x=2\">Docs</a>")
        #expect(UIRichTextHTML.safeHref("data:text/html,hello") == nil)
        #expect(UIRichTextHTML.safeHref("file:///tmp/a") == nil)
        #expect(UIRichTextHTML.sanitize(UIRichTextHTML.sanitize(html)) == UIRichTextHTML.sanitize(html))
    }
    @Test func typedLinkPrefixMatchesSourceIncludingRelativeAndRejectedSchemes() {
        for value in [
            "/docs", "#top", "?q", "./x", "../x", "https://example.com", "http://example.com", "mailto:a@example.com",
            "tel:+123",
        ] { #expect(UIRichTextHTML.richTextHref(" \(value) ") == value) }
        #expect(UIRichTextHTML.richTextHref("example.com") == "https://example.com")
        #expect(UIRichTextHTML.richTextHref("javascript:alert(1)") == "https://javascript:alert(1)")
    }
    @Test func authoredBlocksRetainInlineMarksAndOriginalSanitizedHTML() {
        let html =
            "<h2>Launch notes</h2><p>New <b>pricing page</b>, <i>20%</i>.</p><ul><li>Legal review is done</li><li>Images are final</li></ul><blockquote>Ship small, ship often.</blockquote>"
        let doc = UIRichTextDocument(html: html)
        #expect(doc.html == html)
        #expect(doc.blocks.map(\.kind) == [.h2, .paragraph, .unorderedListItem, .unorderedListItem, .blockquote])
        #expect(doc.blocks[1].runs.contains { $0.text == "pricing page" && $0.marks.bold })
        #expect(doc.blocks[1].runs.contains { $0.text == "20%" && $0.marks.italic })
        #expect(!doc.isEmpty && doc.readMinutes == 1)
        #expect(UIRichTextDocument(html: "<h2></h2>").isEmpty == false)
        #expect(UIRichTextDocument(html: "<p><br></p>").isEmpty)
    }
    @Test func importedHTMLWhitespaceAndNestedQuoteParagraphsRenderAsWrittenText() {
        let doc = UIRichTextDocument(
            html:
                "<p>  A   <b>word</b> </p>\n  <blockquote><p>Quoted <i>words</i></p></blockquote>\n<pre>  code\n  next</pre>"
        )
        #expect(doc.blocks.map(\.kind) == [.paragraph, .blockquote, .pre])
        #expect(
            doc.blocks[0].text == "A word" && doc.blocks[1].text == "Quoted words"
                && doc.blocks[2].text == "  code\u{2028}  next")
    }
    @Test func formatRangeSplitsRunsAndUndoRestoresSelection() {
        var model = UIRichTextEditor(defaultValue: "<p>Hello world</p>")
        model.select(.init(6, 5))
        let formatted = model.perform(.bold, at: 0.1)
        #expect(formatted)
        #expect(model.document.html == "<p>Hello <b>world</b></p>" && model.selection == .init(6, 5))
        let undone = model.undoEdit(at: 0.2)
        #expect(undone)
        #expect(model.document.html == "<p>Hello world</p>" && model.selection == .init(6, 5))
        let redone = model.undoEdit(at: 0.3, redo: true)
        #expect(redone)
        #expect(model.document.marks(at: 7).bold)
    }
    @Test func mixedSelectionFormattingAppliesToTheWholeSelection() {
        var model = UIRichTextEditor(defaultValue: "<p><b>one</b> two</p>")
        model.select(.init(0, 7))
        #expect(!model.active.contains(.bold))
        _ = model.perform(.bold, at: 0)
        let allBold = model.document.blocks[0].runs.allSatisfy(\.marks.bold)
        #expect(allBold)
    }
    @Test func collapsedFormattingChangesTypingMarksAndNativeEchoPreservesThem() {
        var model = UIRichTextEditor(defaultValue: "<p>Hello</p>")
        model.select(.init(5))
        let toggled = model.perform(.bold, at: 0)
        #expect(toggled && model.typingMarks.bold)
        let document = model.document
        model.acceptNative(
            document: document, selection: .init(5), composing: false, typingMarks: .init(bold: true), at: 0.1)
        #expect(model.typingMarks.bold && model.active.contains(.bold))
        let inserted = model.insertText("!", at: 0.2)
        #expect(inserted)
        #expect(model.document.html == "<p>Hello<b>!</b></p>" && model.selection == .init(6))
    }
    @Test func blockCommandsToggleAndMarkdownConsumesOnlyAnExactLineMarker() {
        for (marker, kind) in [
            ("#", UIRichTextBlock.Kind.h2), ("##", .h3), ("-", .unorderedListItem), ("*", .unorderedListItem),
            ("1.", .orderedListItem), (">", .blockquote),
        ] {
            var model = UIRichTextEditor(defaultValue: "<p>\(marker)</p>")
            model.select(.init(marker.utf16.count))
            let handled = model.markdownSpace(at: 0)
            #expect(handled && model.document.blocks[0].kind == kind && model.document.plainText.isEmpty)
        }
        var ordinary = UIRichTextEditor(defaultValue: "<p>text #</p>")
        ordinary.select(.init(6))
        let handled = ordinary.markdownSpace(at: 0)
        #expect(!handled)
        ordinary.select(.init(0))
        let heading = ordinary.perform(.h2, at: 1)
        #expect(heading && ordinary.document.blocks[0].kind == .h2)
        let paragraph = ordinary.perform(.h2, at: 2)
        #expect(paragraph && ordinary.document.blocks[0].kind == .paragraph)
    }
    @Test func inlineCodeRequiresSelectionThenCollapsesAfterInsertion() {
        var model = UIRichTextEditor(defaultValue: "<p>some code</p>")
        model.select(.init(0))
        _ = model.perform(.code, at: 0)
        #expect(!model.typingMarks.code)
        model.select(.init(5, 4))
        _ = model.perform(.code, at: 1)
        #expect(model.document.html == "<p>some <code>code</code></p>" && model.selection == .init(9))
    }
    @Test func returnMakesParagraphAfterHeadingAndContinuesOrExitsLists() {
        var heading = UIRichTextEditor(defaultValue: "<h2>Title</h2>")
        heading.select(.init(5))
        _ = heading.insertParagraph(at: 0)
        #expect(heading.document.blocks.map(\.kind) == [.h2, .paragraph] && heading.selection == .init(6))
        var list = UIRichTextEditor(defaultValue: "<ul><li>Item</li></ul>")
        list.select(.init(4))
        _ = list.insertParagraph(at: 0)
        #expect(list.document.blocks.map(\.kind) == [.unorderedListItem, .unorderedListItem])
        _ = list.insertParagraph(at: 1)
        #expect(list.document.blocks.map(\.kind) == [.unorderedListItem, .paragraph])
    }
    @Test func linksUseSavedSelectionAndCollapsedLinkInsertsTypedLabel() {
        var model = UIRichTextEditor(defaultValue: "<p>Hello world</p>")
        model.select(.init(6, 5))
        _ = model.perform(.link, at: 0)
        #expect(model.linkDraft == "")
        _ = model.applyLink("example.com", at: 1)
        #expect(model.document.html == "<p>Hello <a href=\"https://example.com\">world</a></p>")
        model.select(.init(7))
        _ = model.perform(.link, at: 2)
        #expect(!model.document.html.contains("<a"))
        model.select(.init(11))
        _ = model.perform(.link, at: 3)
        _ = model.applyLink(" /docs ", at: 4)
        #expect(model.document.html.contains("<a href=\"/docs\">/docs</a>") && model.selection == .init(16))
    }
    @Test func foreignPasteIsLiteralAndDropSanitizesHTMLOrFallsBackToText() {
        var model = UIRichTextEditor()
        _ = model.insertForeign(plainText: "<b>literal</b>", html: "<b>rich</b>", isDrop: false, time: 0)
        #expect(model.document.plainText == "<b>literal</b>" && !model.document.blocks[0].runs[0].marks.bold)
        model.select(.init(0, model.document.plainText.utf16.count))
        _ = model.insertForeign(
            plainText: "fallback", html: "<p><b>safe</b><script>bad()</script><img src='x'></p>", isDrop: true, time: 1)
        #expect(model.document.plainText == "safe" && model.document.marks(at: 0).bold)
        model.select(.init(0, 4))
        _ = model.insertForeign(plainText: "fallback", html: "<script>bad</script>", isDrop: true, time: 2)
        #expect(model.document.plainText == "fallback")
        let ignored = model.insertForeign(plainText: nil, html: nil, isDrop: true, time: 3)
        #expect(!ignored)
    }
    @Test func droppedBlockRetainsItsKindWhilePlainInsertionRetainsDestinationKind() {
        var model = UIRichTextEditor()
        _ = model.insertForeign(plainText: "Title", html: "<h2>Title</h2>", isDrop: true, time: 0)
        #expect(model.document.blocks[0].kind == .h2 && model.document.html == "<h2>Title</h2>")
        model.select(.init(5))
        _ = model.insertText("!", at: 1)
        #expect(model.document.blocks[0].kind == .h2 && model.document.html == "<h2>Title!</h2>")
    }
    @Test func unlinkAndCodeRemovalSpanAllContiguousDifferentlyFormattedRuns() {
        var link = UIRichTextEditor(defaultValue: "<p><a href='/docs'>one <b>two</b> three</a> tail</p>")
        link.select(.init(1))
        _ = link.perform(.link, at: 0)
        #expect(link.document.plainText == "one two three tail" && !link.document.html.contains("<a"))
        var code = UIRichTextEditor(defaultValue: "<p><code>one <b>two</b> three</code> tail</p>")
        code.select(.init(1))
        _ = code.perform(.code, at: 0)
        #expect(!code.document.html.contains("<code") && !code.document.html.contains("<b>"))
    }
    @Test func rangeClampingNeverSplitsEmojiAndMultilineReplacementKeepsSuffix() {
        let range = UIRichTextRange(2, 1).clamped(in: "A😀B")
        #expect(Range(range.nsRange, in: "A😀B") != nil)
        var document = UIRichTextDocument(html: "<p>First</p><p>Last</p>")
        let caret = document.replace(.init(2, 6), with: .plain("X\nY"))
        #expect(document.plainText == "FiX\nYst" && caret == .init(5))
    }
    @Test func debounceFlushesOnceAndIgnoresStaleAsyncSaveResults() {
        var model = UIRichTextEditor()
        _ = model.insertText("A", at: 0)
        model.advance(at: 0.69)
        #expect(model.takeDeliveries().isEmpty)
        model.advance(at: 0.7)
        let first = model.takeDeliveries()
        #expect(first.count == 1)
        model.beginSaving(revision: first[0].revision)
        #expect(model.visibleSaveState == .saving)
        _ = model.insertText("B", at: 0.8)
        model.completeSaving(revision: first[0].revision, succeeded: true)
        #expect(model.visibleSaveState == .idle)
        model.unmount()
        let last = model.takeDeliveries()
        #expect(last.count == 1 && last[0].html == "<p>AB</p>")
        model.unmount()
        #expect(model.takeDeliveries().isEmpty)
    }
    @Test func nativeCompositionDefersDocumentEmissionAndCommands() {
        var model = UIRichTextEditor(defaultValue: "<p>A</p>")
        model.acceptNative(document: .plain("A未"), selection: .init(2), composing: true, at: 0)
        let ignored = model.perform(.bold, at: 0.1)
        #expect(!ignored && model.document.plainText == "A" && model.nextDeadline == nil)
        model.acceptNative(document: .plain("A未"), selection: .init(2), composing: false, at: 0.2)
        #expect(model.document.plainText == "A未" && model.nextDeadline != nil)
        model.flush()
        #expect(model.takeDeliveries().count == 1)
    }
    @Test func motionRetainsBubbleExitAndWaitsBetweenSaveStates() {
        let rect = Rect(20, 20, 136, 38)
        var motion = UIRichTextEditorMotion()
        motion.advance(bubble: rect, save: .idle, at: 0)
        #expect(motion.isAnimating && motion.bubblePose.opacity == 0 && motion.bubblePose.offsetY == 4)
        motion.advance(bubble: rect, save: .saving, at: 0.15)
        #expect(motion.bubblePose.opacity > 0 && motion.displayedSave == .saving)
        motion.advance(bubble: nil, save: .saved, at: 0.31)
        #expect(motion.bubbleRect != nil && motion.displayedSave == .saving)
        motion.advance(bubble: nil, save: .saved, at: 0.47)
        #expect(motion.bubbleRect == nil && motion.displayedSave == .saved)
        motion.advance(bubble: nil, save: .saved, at: 0.8)
        #expect(!motion.isAnimating && motion.savePose == .init())
        motion.advance(bubble: rect, save: .error, at: 1, reducedMotion: true)
        #expect(!motion.isAnimating && motion.bubblePose == .init() && motion.displayedSave == .error)
        motion.advance(bubble: rect, save: .saved, at: 2, available: false)
        #expect(!motion.isAnimating && motion.bubbleRect == nil)
    }
    @Test func preparedWidthAndContentGrowInsteadOfIntroducingNestedScroll() {
        let doc = UIRichTextDocument(html: "<p>" + String(repeating: "Long document words. ", count: 80) + "</p>")
        let wide = UIRichTextEditorDrawing.prepare(doc, width: 900)
        let narrow = UIRichTextEditorDrawing.prepare(doc, width: 310)
        #expect(narrow.height > wide.height && wide.height > 200)
        let model = UIRichTextEditor()
        let small = model.layout(in: Rect(0, 0, 200, 0), coarse: true)
        #expect(small.tools.count == 12 && small.toolbar.height > 48 && small.body.height >= 200)
        #expect(small.tools.allSatisfy { $0.rect.x >= 0 && $0.rect.x + $0.rect.width <= 200 })
    }
}

@Suite("Rich text nested structure") struct RichTextStructureTests {
    private let source = "<blockquote><h2>Plan</h2><ul><li>Outer<ul><li>Inner</li></ul></li></ul></blockquote>"
    @Test func nestedParagraphAndContainerDimensionsSurviveInlineMutation() {
        var document = UIRichTextDocument(html: source)
        #expect(document.blocks.map(\.text) == ["Plan", "Outer", "Inner"])
        #expect(document.blocks.map(\.paragraphStyle) == [.h2, .paragraph, .paragraph])
        #expect(document.blocks.map(\.listDepth) == [0, 1, 2])
        let allQuoted = document.blocks.allSatisfy(\.isQuoted)
        #expect(allQuoted)
        let paths = document.blocks.map(\.containers)
        document.transformMarks(in: .init(5, 5)) { $0.bold = true }
        #expect(document.blocks.map(\.containers) == paths)
        #expect(
            document.html
                == "<blockquote><h2>Plan</h2><ul><li><b>Outer</b><ul><li>Inner</li></ul></li></ul></blockquote>")
    }
    @Test func attributedCharacterEditRetainsNestedListsQuotesAndHeading() {
        let document = UIRichTextDocument(html: source)
        let storage = NSMutableAttributedString(attributedString: UIRichTextAttributedDocument.attributed(document))
        let start = (storage.string as NSString).range(of: "Inner").location
        storage.insert(
            NSAttributedString(string: "New ", attributes: storage.attributes(at: start, effectiveRange: nil)),
            at: start)
        let decoded = UIRichTextAttributedDocument.document(from: storage)
        #expect(decoded.html == source.replacingOccurrences(of: "Inner", with: "New Inner"))
        #expect(decoded.blocks.map(\.containers) == document.blocks.map(\.containers))
        #expect(decoded.blocks[0].paragraphStyle == .h2 && decoded.blocks[0].isQuoted)
        storage.deleteCharacters(in: NSRange(location: start, length: 4))
        let restored = UIRichTextAttributedDocument.document(from: storage)
        #expect(restored.html == source)
    }
    @Test func attributedBridgeRetainsMarksAndFinalEmptyParagraphMetadata() {
        var document = UIRichTextDocument(
            html:
                "<blockquote><ol><li><h3><b><i><u><s><code><a href='/docs'>A😀</a></code></s></u></i></b></h3></li><li></li></ol></blockquote>"
        )
        document.transformMarks(in: .init(0, 3)) { $0.bold = true }
        let last = document.blocks.last!
        let typing = UIRichTextAttributedDocument.attributes(for: last, marks: .init())
        let decoded = UIRichTextAttributedDocument.document(
            from: UIRichTextAttributedDocument.attributed(document), typingAttributes: typing)
        #expect(decoded.blocks == document.blocks)
        #expect(decoded.html == document.html)
        #expect(decoded.marks(at: 0).href == "/docs" && decoded.marks(at: 0).code)
    }
    @Test func blockEditsAgreeAtCaretsAndExclusiveSelectionEnds() {
        let source = UIRichTextDocument(html: "<p>A😀</p><p></p><p>B</p>")
        #expect(source.plainText == "A😀\n\nB")
        let cases: [(UIRichTextRange, [Int])] = [
            (.init(2), [0]), (.init(3), [0]), (.init(4), [1]), (.init(0, 4), [0]), (.init(3, 2), [0, 1]),
            (.init(3, 3), [0, 1, 2]),
        ]
        for (range, expected) in cases {
            var kinds = source
            kinds.transformBlocks(in: range) { $0 = .h3 }
            var structure = source
            structure.transformStructure(in: range) {
                $0.paragraphStyle = .h3
                $0.runs = [.init("Changed text length")]
            }
            var formatting = source
            formatting.format(.h3, in: range)
            for edited in [kinds, structure, formatting] {
                #expect(edited.blocks.indices.filter { edited.blocks[$0].paragraphStyle == .h3 } == expected)
                #expect(edited.html.contains("<h3>"))
            }
        }
    }
    @Test func headingAndListCommandsRetainTheOtherStructuralDimensions() {
        var model = UIRichTextEditor(defaultValue: source)
        model.select(.init(11, 5))
        let heading = model.perform(.h3, at: 0)
        #expect(
            heading && model.active.contains(.h3) && model.active.contains(.blockquote)
                && model.active.contains(.insertUnorderedList))
        #expect(model.document.html == source.replacingOccurrences(of: "Inner", with: "<h3>Inner</h3>"))
        model.select(.init(5, 5))
        let ordered = model.perform(.insertOrderedList, at: 1)
        #expect(ordered)
        #expect(
            model.document.blocks[1].listKind == .orderedListItem
                && model.document.blocks[2].listKind == .unorderedListItem)
        #expect(
            model.document.html
                == "<blockquote><h2>Plan</h2><ol><li>Outer<ul><li><h3>Inner</h3></li></ul></li></ol></blockquote>")
        let undone = model.undoEdit(at: 2)
        #expect(undone && model.document.html == source.replacingOccurrences(of: "Inner", with: "<h3>Inner</h3>"))
    }
    @Test func returnContinuesNestedListAndEmptyReturnOutdentsOneLevel() {
        var model = UIRichTextEditor(defaultValue: source)
        model.select(.init(16))
        let split = model.insertParagraph(at: 0)
        #expect(split && model.document.blocks.map(\.listDepth) == [0, 1, 2, 2])
        #expect(model.document.html == source.replacingOccurrences(of: "Inner</li>", with: "Inner</li><li></li>"))
        let outdent = model.insertParagraph(at: 1)
        #expect(outdent && model.document.blocks.map(\.listDepth) == [0, 1, 2, 1])
        #expect(
            model.document.html
                == "<blockquote><h2>Plan</h2><ul><li>Outer<ul><li>Inner</li></ul></li><li></li></ul></blockquote>")
        let exit = model.insertParagraph(at: 2)
        #expect(exit && model.document.blocks.last?.isQuoted == true && model.document.blocks.last?.listDepth == 0)
        #expect(
            model.document.html
                == "<blockquote><h2>Plan</h2><ul><li>Outer<ul><li>Inner</li></ul></li></ul><p></p></blockquote>")
    }
    @Test func returnBeforeChildSubtreeKeepsChildrenWithTheirParent() {
        var model = UIRichTextEditor(defaultValue: source)
        model.select(.init(10))
        let split = model.insertParagraph(at: 0)
        #expect(
            split && model.document.blocks.map(\.text) == ["Plan", "Outer", "Inner", ""] && model.selection == .init(17)
        )
        #expect(
            model.document.html
                == "<blockquote><h2>Plan</h2><ul><li>Outer<ul><li>Inner</li></ul></li><li></li></ul></blockquote>")
    }
    @Test func splittingInsideParentReparentsChildSubtreeWithoutDuplicatingItems() {
        var model = UIRichTextEditor(defaultValue: source)
        model.select(.init(7))
        let split = model.insertParagraph(at: 0)
        #expect(split && model.document.blocks.map(\.text) == ["Plan", "Ou", "ter", "Inner"])
        #expect(
            model.document.html
                == "<blockquote><h2>Plan</h2><ul><li>Ou</li><li>ter<ul><li>Inner</li></ul></li></ul></blockquote>")
    }
    @Test func paragraphCommandInsideNestedListRetainsBothContainers() {
        var model = UIRichTextEditor(defaultValue: source)
        model.select(.init(11, 5))
        let heading = model.perform(.h3, at: 0)
        let paragraph = model.perform(.p, at: 1)
        #expect(heading && paragraph)
        #expect(model.document.html == source.replacingOccurrences(of: "Inner", with: "<p>Inner</p>"))
        #expect(model.document.blocks[2].listDepth == 2 && model.document.blocks[2].isQuoted)
    }
    @Test func deletingAcrossNestedListAndQuoteBoundaryUsesFirstParagraphStructure() {
        let input = source + "<p>Tail</p>"
        let expected = "<blockquote><h2>Plan</h2><ul><li>Ouil</li></ul></blockquote>"
        var document = UIRichTextDocument(html: input)
        let caret = document.replace(.init(7, 12), with: .plain(""))
        #expect(document.html == expected && caret == .init(7))
        let storage = NSMutableAttributedString(
            attributedString: UIRichTextAttributedDocument.attributed(UIRichTextDocument(html: input)))
        storage.deleteCharacters(in: NSRange(location: 7, length: 12))
        let decoded = UIRichTextAttributedDocument.document(from: storage)
        #expect(decoded.html == expected)
        #expect(UIRichTextDocument(html: decoded.html).plainText == decoded.plainText)
    }
    @Test func adjacentListsKeepTheirIdentityAndIndependentNumbering() {
        let source = "<ol><li>A<ol><li>Nested</li></ol></li><li>B</li></ol><ol><li>C</li></ol>"
        let original = UIRichTextDocument(html: source)
        let roundtrip = UIRichTextAttributedDocument.document(from: UIRichTextAttributedDocument.attributed(original))
        #expect(roundtrip.html == source)
        let prepared = UIRichTextEditorDrawing.prepare(roundtrip, width: 500)
        #expect(prepared.markers.map { $0.0 } == ["1.", "1.", "2.", "1."])
        #expect(prepared.markers[1].1.x > prepared.markers[0].1.x)
    }
}
