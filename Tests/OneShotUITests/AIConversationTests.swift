import Foundation
#if canImport(CoreText)
    import CoreText
#endif
import Testing
import OneShotUI

@Suite("Prompt attachment preview lifecycle") struct AIPromptPreviewTests {
    @Test func onlyCurrentImageFilesUseHostPreparedPixels() {
        let file = UIAIFilePart(id: "image", name: "photo.png", mediaType: "image/png", size: 120)
        var prompt = UIPromptInput(files: [file])
        prompt.setAttachmentPreview(id: "missing", key: "foreign")
        #expect(prompt.previewKeys.isEmpty)
        prompt.setAttachmentPreview(id: "image", key: "native-preview")
        let layout = prompt.layout(in: Rect(0, 0, 300, 0))
        var list = DrawingList<ControlAction>(width: 300, height: layout.bounds.height)
        UIPromptInputDrawing.draw(prompt, layout: layout, into: &list)
        #expect(
            list.commands.contains {
                if case .preparedImage(_, "native-preview", _) = $0 { return true }
                return false
            })
        let draft = prompt.takeDraft(busy: false)
        #expect(draft?.files.first?.id == "image" && prompt.files.isEmpty)
        #expect(prompt.previewKeys["image"] == "native-preview")
        prompt.setAttachmentPreview(id: "image", key: "late")
        #expect(prompt.previewKeys["image"] == "native-preview")
        prompt.advance(at: 0.151)
        #expect(prompt.previewKeys.isEmpty)
    }
}

@Suite("AI conversation and prompt primitives") struct AIConversationTests {
    private func messages(_ count: Int, prefix: String = "m") -> [UIAIMessage] {
        (0..<count).map {
            .init(
                id: "\(prefix)\($0)", role: $0 % 2 == 0 ? .user : .assistant,
                parts: [.text(.init(text: "Earlier message \($0) with content"))], status: .done)
        }
    }
    @Test func virtualWindowBoundedMeasurementAndPrependAnchor() {
        let bounds = Rect(0, 0, 650, 400)
        var log = UIConversation(), all = messages(200)
        log.synchronize(messages: all, in: bounds)
        let initial = log.layout(messages: all, in: bounds)
        #expect(
            initial.virtualized && log.measuredCount < 40 && initial.items.count < 20 && log.pinned)
        let moved = log.scroll(delta: -600)
        #expect(moved.remainder == 0 && !log.pinned)
        log.synchronize(messages: all, in: bounds)
        let before = log.layout(messages: all, in: bounds), anchor = before.items.first!
        let anchorID = all[anchor.index].id, y = anchor.rect.y
        all = messages(200, prefix: "older") + all
        log.synchronize(messages: all, in: bounds)
        let after = log.layout(messages: all, in: bounds)
        let held = after.items.first { all[$0.index].id == anchorID }
        #expect(held != nil && abs((held?.rect.y ?? 10000) - y) < 0.001 && log.measuredCount < 40)
        all[all.count - 1].parts = [
            .text(.init(text: String(repeating: "Growing stream. ", count: 100)))
        ]
        all[all.count - 1].status = .streaming
        let oldOffset = log.offset
        log.synchronize(messages: all, in: bounds)
        #expect(log.offset == oldOffset && !log.pinned)
        log.jump()
        log.synchronize(messages: all, in: bounds)
        #expect(log.pinned && abs(log.offset - (log.contentHeight - 400)) < 0.001)
    }
    @Test func exactWheelRemainderAndThreshold() {
        var log = UIConversation()
        let all = messages(80), bounds = Rect(0, 0, 500, 400)
        log.synchronize(messages: all, in: bounds)
        let before = log.offset, top = log.scroll(delta: -100000)
        #expect(top.offset == 0 && top.remainder == -100000 + before && !log.pinned)
        let bottom = log.scroll(delta: 100000)
        #expect(
            bottom.offset == max(0, log.contentHeight - 400) && bottom.remainder > 0 && log.pinned)
        let handled = log.key("PageUp")
        #expect(handled && !log.pinned)
    }
    @Test func sourcePartsReasoningAndDeniedToolsRenderAsData() throws {
        let message = UIAIMessage(
            id: "m", role: .assistant,
            parts: [
                .reasoning(.init(text: "Thinking", state: .streaming)),
                .tool(
                    .init(
                        id: "t", name: "calendar", state: .denied, result: .string("must not show"),
                        approval: .init(approved: false))),
                .source(.init(url: "https://example.com", title: "Reference")),
                .text(.init(text: "Answer [1]")),
            ], status: .done)
        let layout = UIChatMessage.layout(message, in: Rect(0, 0, 500, 0), expanded: ["m.part.1"])
        var list = DrawingList<ControlAction>(width: 500, height: 700)
        UIChatMessageDrawing.draw(message, layout: layout, expanded: ["m.part.1"], into: &list)
        let data = try JSONEncoder().encode(list), encoded = String(decoding: data, as: UTF8.self)
        #expect(
            encoded.contains("Denied. The tool was not run.") && !encoded.contains("must not show"))
        #expect(layout.blocks.contains { $0.kind == .reasoning && $0.rect.height > 34 })
        #expect(list.hits.contains { $0.value == "chat.source.m.0" })
        var reasoning = UIChatReasoning()
        reasoning.synchronize(streaming: true, at: 0)
        reasoning.toggle(streaming: true)
        #expect(!reasoning.isOpen(streaming: true))
        reasoning.synchronize(streaming: false, at: 2.2)
        #expect(reasoning.label(streaming: false, at: 3) == "Thought for 2s")
        let guardCard = UIChatApproval(at: 1)
        #expect(!guardCard.armed(at: 1.49) && guardCard.armed(at: 1.5))
    }
    @Test func promptAcceptanceUTF16SelectionDraftAndModel() {
        var prompt = UIPromptInput(
            models: [.init("fast", "Fast"), .init("deep", "Deep")], maxFiles: 2, maxFileSize: 100,
            accept: "image/*,.pdf")
        let good = UIAIFilePart(id: "image", name: "a.png", mediaType: "image/png", size: 50),
            pdf = UIAIFilePart(id: "pdf", name: "brief.PDF", mediaType: "application/pdf", size: 99)
        let rejected = prompt.addFiles(
            [
                good, .init(name: "large.png", mediaType: "image/png", size: 101),
                .init(name: "code.js", mediaType: "text/javascript", size: 10), pdf,
                .init(name: "extra.pdf", mediaType: "application/pdf", size: 10),
            ], at: 0)
        #expect(prompt.files.count == 2 && rejected.map(\.reason) == [.size, .type, .count])
        prompt.update("Hi 🪼", selection: NSRange(location: 3, length: 2))
        #expect(prompt.selection == NSRange(location: 3, length: 2))
        let changed = prompt.setModel("deep"), invalid = prompt.setModel("unknown"),
            draft = prompt.takeDraft(busy: false)
        #expect(
            changed && !invalid && prompt.model == "deep" && draft?.files.count == 2
                && prompt.text.isEmpty && prompt.files.isEmpty)
        prompt.advance(at: 4)
        #expect(prompt.note.isEmpty && prompt.noteDeadline == nil)
        prompt.drag(enter: true)
        prompt.drag(enter: true)
        prompt.drag(enter: false)
        #expect(prompt.isDropping)
        prompt.endDrag()
        #expect(!prompt.isDropping)
    }
}

@Suite("Source sent user attachments") struct AIUserAttachmentTests {
    private func text(_ commands: [DrawCommand]) -> [String] {
        commands.compactMap {
            switch $0 {
            case .text(_, let text, _, _, _), .centerText(_, let text, _, _, _),
                .rightText(_, let text, _, _, _):
                return text
            case .styledText(_, let runs, _, _): return runs.map(\.text).joined()
            default: return nil
            }
        }
    }
    @Test func filesPrecedeOneJoinedTextBubbleRegardlessOfPartOrder() throws {
        let message = UIAIMessage(
            id: "u", role: .user,
            parts: [
                .text(.init(text: "First paragraph")),
                .file(
                    .init(id: "pdf", name: "report.pdf", mediaType: "application/pdf", size: 248000)
                ), .text(.init(text: "")),
                .file(.init(id: "img", name: "photo.png", mediaType: "image/png", size: 800)),
                .text(.init(text: "Second paragraph")),
            ], status: .done)
        let
            layout = UIChatMessage.layout(
                message, in: Rect(20, 10, 800, 0), measureText: { _, _ in 10000 }),
            files = layout.blocks.filter { $0.kind == .file },
            bubbles = layout.blocks.filter { $0.kind == .text }
        #expect(files.count == 2 && bubbles.count == 1)
        #expect(files.map(\.partIndex) == [1, 3])
        let bubble = try #require(bubbles.first), last = try #require(files.last)
        #expect(abs(last.rect.x + last.rect.width - 820) < 0.001)
        #expect(bubble.rect.y == last.rect.y + 48 + 6)
        #expect(abs(bubble.rect.x + bubble.rect.width - 820) < 0.001)
        #expect(layout.height < 300)
        var drawing = DrawingList<ControlAction>(width: 840, height: 500)
        UIChatMessageDrawing.draw(message, layout: layout, into: &drawing)
        let shown = text(drawing.commands).joined()
        #expect(shown.contains("First paragraph") && shown.contains("Second paragraph"))
        #expect(shown.components(separatedBy: "First paragraph").count == 2)
        #expect(shown.components(separatedBy: "Second paragraph").count == 2)
    }
    @Test func maximumWidthTilesWrapInSourceOrderAndAlignEachRowToTheRight() {
        let
            files = (0..<3).map {
                UIAIPart.file(
                    .init(
                        id: "\($0)", name: String(repeating: "long-name-", count: 12) + "\($0).pdf",
                        size: 20))
            }, message = UIAIMessage(id: "u", role: .user, parts: files)
        let layout = UIChatMessage.layout(message, in: Rect(15, 20, 390, 0)),
            tiles = layout.blocks.filter { $0.kind == .file }
        #expect(tiles.count == 3 && tiles.map(\.partIndex) == [0, 1, 2])
        #expect(tiles.map(\.rect.height) == [48, 48, 48])
        #expect(tiles.map(\.rect.width) == [220, 220, 220])
        #expect(tiles.map(\.rect.y) == [20, 74, 128])
        #expect(layout.height == 156)
        let aligned = tiles.allSatisfy { abs($0.rect.x + $0.rect.width - 405) < 0.001 }
        #expect(aligned)
    }
    @Test func hostPreparedImagesAreFortyPointsAndNonImageFilesKeepExtensionFallback() throws {
        let message = UIAIMessage(
            id: "u", role: .user,
            parts: [
                .file(
                    .init(
                        id: "image", name: "photo.png", mediaType: "image/png",
                        url: "file:///not-opened/photo.png", size: 120)),
                .file(
                    .init(
                        id: "pdf", name: "report.pdf", mediaType: "application/pdf",
                        url: "https://not-fetched.example/report.pdf", size: 248000)),
            ])
        let layout = UIChatMessage.layout(message, in: Rect(0, 0, 800, 0))
        var drawing = DrawingList<ControlAction>(width: 800, height: 400)
        UIChatMessageDrawing.draw(
            message, layout: layout,
            previewKeys: ["image": "host-preview", "pdf": "ignored-preview"], into: &drawing)
        let
            previews = drawing.commands.compactMap { command -> (Rect, String)? in
                if case .preparedImage(let rect, let key, _) = command { return (rect, key) }
                return nil
            }, preview = try #require(previews.first)
        #expect(previews.count == 1 && preview.1 == "host-preview")
        #expect(preview.0.width == 40 && preview.0.height == 40)
        #expect(text(drawing.commands).contains("PDF"))
        #expect(!text(drawing.commands).contains("PNG"))
        let encoded = String(decoding: try JSONEncoder().encode(drawing), as: UTF8.self)
        #expect(!encoded.contains("not-opened") && !encoded.contains("not-fetched"))
        #expect(UIDrawingLayer.inspect(drawing.commands) != nil)
    }
    @Test func missingPreviewUsesBoundedExtensionAndSizesUseSourceDecimalUnits() {
        let cases: [(String, Int, String)] = [
            ("empty.", 0, "0 B"), ("README", 999, "999 B"), ("a.verylongextension", 1000, "1 KB"),
            ("b.pdf", 1_234_567, "1.2 MB"), ("c.pdf", 1_000_000_000, "1.0 GB"),
        ]
        let message = UIAIMessage(
            id: "u", role: .user,
            parts: cases.enumerated().map { index, value in
                .file(
                    .init(
                        id: "\(index)", name: value.0, mediaType: "image/png",
                        url: "https://not-fetched.example/image", size: value.1))
            })
        let layout = UIChatMessage.layout(message, in: Rect(0, 0, 1600, 0))
        var drawing = DrawingList<ControlAction>(width: 1600, height: 500)
        UIChatMessageDrawing.draw(message, layout: layout, into: &drawing)
        let shown = text(drawing.commands), sizesShown = cases.allSatisfy { shown.contains($0.2) }
        #expect(sizesShown)
        #expect(shown.contains("FILE") && shown.contains("READ") && shown.contains("VERY"))
        #expect(
            !drawing.commands.contains {
                if case .preparedImage = $0 { return true }
                return false
            })
    }
    @Test func longNamesTruncateVisuallyButRemainAccessibleAndTinyWidthsStayFinite() throws {
        let name = String(repeating: "合同😀", count: 100) + ".pdf",
            message = UIAIMessage(
                id: "u", role: .user, parts: [.file(.init(id: "f", name: name, size: 80))])
        for width in [20.0, 100, 390] {
            let layout = UIChatMessage.layout(message, in: Rect(0, 0, width, 0))
            var drawing = DrawingList<ControlAction>(width: width, height: 200)
            UIChatMessageDrawing.draw(message, layout: layout, into: &drawing)
            let label = try #require(drawing.hits.first)
            #expect(label.accessibilityLabel == name + ", 80 B")
            #expect(label.accessibilityOnly == true && !label.acceptsInput)
            let finite = drawing.hits.allSatisfy {
                [$0.rect.x, $0.rect.y, $0.rect.width, $0.rect.height].allSatisfy { $0.isFinite }
            }
            #expect(finite)
            _ = try JSONEncoder().encode(drawing)
        }
    }
    #if canImport(CoreText)
        @Test func filenameLabelsFitTheirActualBoldGlyphs() {
            for width in [390.0, 1280] {
                let message = UIAIMessage(
                    id: "files", role: .user,
                    parts: [
                        .file(.init(name: "Brief.pdf", size: 24576)),
                        .file(
                            .init(
                                name: "Launch moodboard with a deliberately long filename.png",
                                mediaType: "image/png", size: 524288)),
                    ])
                let layout = UIChatMessage.layout(message, in: Rect(0, 0, width, 0))
                var drawing = DrawingList<ControlAction>(width: width, height: 400)
                UIChatMessageDrawing.draw(message, layout: layout, into: &drawing)
                var names: [String] = []
                for command in drawing.commands {
                    guard case .styledText(let rect, let runs, let size, let mono) = command,
                        runs.contains(where: { $0.style?.bold == true })
                    else { continue }
                    let line = CTLineCreateWithAttributedString(
                        TextTypography.attributed(runs, size: size, mono: mono))
                    let glyphWidth = CTLineGetTypographicBounds(line, nil, nil, nil)
                    #expect(glyphWidth <= rect.width + 0.001)
                    names.append(runs.map(\.text).joined())
                }
                #expect(names.contains("Brief.pdf"))
                #expect(names.contains(where: { $0.hasSuffix("…") }))
            }
        }
    #endif
    @Test func assistantAndSystemKeepTheirExistingMessageBlocks() {
        let
            assistant = UIAIMessage(
                id: "a", role: .assistant,
                parts: [.text(.init(text: "Answer")), .file(.init(name: "answer.txt"))],
                status: .done), layout = UIChatMessage.layout(assistant, in: Rect(0, 0, 500, 0))
        #expect(layout.blocks.map(\.kind) == [.name, .text, .file, .actions])
        #expect(layout.blocks.first { $0.kind == .file }?.rect.height == 38)
        let system = UIAIMessage(id: "s", role: .system, parts: [.text(.init(text: "Context"))])
        #expect(
            UIChatMessage.layout(system, in: Rect(0, 0, 500, 0)).blocks.map(\.kind) == [.system])
    }
}

@Suite("Finite stable message entrances") struct AIChatMessageMotionTests {
    @Test func firstVisibleMessagesEnterAndSettleAtTheExactSourceDuration() throws {
        var motion = UIChatMessageMotion()
        motion.synchronize(ids: ["u", "a"], at: 2, visible: true, reducedMotion: false)
        let start = motion.pose(id: "u", at: 2), middle = motion.pose(id: "u", at: 2.1),
            deadline = try #require(motion.nextDeadline)
        #expect(start.opacity == 0 && start.offsetY == 10 && motion.isAnimating)
        #expect(middle.opacity > 0 && middle.opacity <= 1 && abs(middle.offsetY) < 10)
        #expect(deadline > 2 && deadline <= 2.4)
        motion.synchronize(ids: ["u", "a"], at: 2.4, visible: true, reducedMotion: false)
        let end = motion.pose(id: "u", at: 2.4)
        #expect(end.opacity == 1 && end.offsetY == 0)
        #expect(!motion.isAnimating && motion.nextDeadline == nil)
    }
    @Test func streamChunksAndVirtualRemountsNeverRestartAStableID() {
        var motion = UIChatMessageMotion()
        motion.synchronize(ids: ["a"], at: 0, visible: true, reducedMotion: false)
        let before = motion.pose(id: "a", at: 0.2)
        motion.synchronize(ids: ["a"], at: 0.2, visible: true, reducedMotion: false)
        let after = motion.pose(id: "a", at: 0.2)
        #expect(before.opacity == after.opacity && before.offsetY == after.offsetY)
        motion.synchronize(ids: [], at: 0.21, visible: true, reducedMotion: false)
        #expect(!motion.isAnimating)
        motion.synchronize(ids: ["a"], at: 0.22, visible: true, reducedMotion: false)
        let remounted = motion.pose(id: "a", at: 0.22)
        #expect(remounted.opacity == 1 && remounted.offsetY == 0)
        #expect(!motion.isAnimating)
        motion.synchronize(ids: ["a", "new"], at: 0.3, visible: true, reducedMotion: false)
        #expect(
            motion.pose(id: "a", at: 0.3).opacity == 1
                && motion.pose(id: "new", at: 0.3).opacity == 0)
    }
    @Test func hiddenAndReducedMotionSettleCurrentAndNewIDsWithoutLaterReplay() {
        var motion = UIChatMessageMotion()
        motion.synchronize(ids: ["a"], at: 0, visible: true, reducedMotion: false)
        motion.synchronize(ids: ["a", "hidden"], at: 0.1, visible: false, reducedMotion: false)
        #expect(!motion.isAnimating && motion.nextDeadline == nil)
        motion.synchronize(ids: ["a", "hidden"], at: 1, visible: true, reducedMotion: false)
        #expect(motion.pose(id: "hidden", at: 1).opacity == 1 && !motion.isAnimating)
        motion.synchronize(
            ids: ["a", "hidden", "reduced"], at: 1.1, visible: true, reducedMotion: true)
        #expect(motion.pose(id: "reduced", at: 1.1).offsetY == 0 && motion.nextDeadline == nil)
        motion.synchronize(
            ids: ["a", "hidden", "reduced"], at: 1.2, visible: true, reducedMotion: false)
        #expect(!motion.isAnimating)
    }
    @Test func staleAndInvalidSynchronizationsDoNotRememberOrRestartIDs() {
        var motion = UIChatMessageMotion()
        motion.synchronize(ids: ["a"], at: 1, visible: true, reducedMotion: false)
        motion.synchronize(ids: ["b"], at: 0.5, visible: false, reducedMotion: true)
        motion.synchronize(ids: ["b"], at: .nan, visible: false, reducedMotion: true)
        #expect(motion.lastTime == 1 && motion.visible && !motion.reducedMotion)
        motion.synchronize(ids: ["a", "b"], at: 1.1, visible: true, reducedMotion: false)
        #expect(motion.pose(id: "b", at: 1.1).opacity == 0)
        let invalid = motion.pose(id: "a", at: .nan), current = motion.pose(id: "a", at: 1.1)
        #expect(invalid.opacity == current.opacity && invalid.offsetY == current.offsetY)
    }
    @Test func conversationVirtualizationMeasuresOnlyVisibleFilesWhileMotionSeesAllIDs() {
        let
            all = (0..<200).map { index in
                UIAIMessage(
                    id: "m\(index)", role: .user,
                    parts: [
                        .file(.init(id: "f\(index)", name: "report.pdf", size: 248000)),
                        .text(.init(text: "Message \(index)")),
                    ])
            }, bounds = Rect(0, 0, 600, 350)
        var conversation = UIConversation(), motion = UIChatMessageMotion()
        motion.synchronize(ids: all.map(\.id), at: 0, visible: true, reducedMotion: false)
        conversation.synchronize(messages: all, in: bounds)
        #expect(conversation.measuredCount < 40)
        _ = conversation.scroll(delta: -10000)
        conversation.synchronize(messages: all, in: bounds)
        motion.synchronize(ids: all.map(\.id), at: 0.4, visible: true, reducedMotion: false)
        #expect(!motion.isAnimating && motion.nextDeadline == nil)
        let shown = conversation.layout(messages: all, in: bounds).items
        #expect(shown.count < 20)
        let settled = shown.allSatisfy { motion.pose(id: all[$0.index].id, at: 0.4).opacity == 1 }
        #expect(settled)
    }
}
