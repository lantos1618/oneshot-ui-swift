import Foundation
import Testing
import OneShotUI

@Suite("Assistant message name and avatar")
struct AIMessageHeaderTests {
    private func assistant(_ id: String = "a") -> UIAIMessage {
        UIAIMessage(id: id, role: .assistant, parts: [.text(.init(text: "Answer"))], status: .done)
    }

    @Test func defaultHeaderUsesSourceDotGapAndNameTypography() throws {
        let message = assistant(), layout = UIChatMessage.layout(message, in: Rect(20, 10, 400, 0))
        let row = try #require(layout.blocks.first { $0.kind == .name })
        #expect(layout.header == UIChatMessage.Header())
        #expect(row.rect.height == 17)
        var drawing = DrawingList<ControlAction>(width: 440, height: 200)
        UIChatMessageDrawing.draw(message, layout: layout, into: &drawing)
        let dots: [Rect] = drawing.commands.compactMap { (command: DrawCommand) -> Rect? in
            if case .ellipse(let rect, let ink) = command, ink == .accent { return rect }
            return nil
        }
        let dot = try #require(dots.first)
        #expect(dots.count == 1 && dot == Rect(20, 14.5, 8, 8))
        let labels: [Rect] = drawing.commands.compactMap { (command: DrawCommand) -> Rect? in
            if case .text(let rect, "Assistant", let size, let ink, let mono) = command {
                #expect(size == 12 && ink == .muted && !mono)
                return rect
            }
            return nil
        }
        let name = try #require(labels.first)
        #expect(name.x == dot.x + dot.width + 6 && name.y == 10)
        #expect(name.width == row.rect.width - 14)
    }

    @Test func customHeaderExpandsRowAndCallbackReplacesOnlyTheAvatar() throws {
        let message = assistant(),
            header = UIChatMessage.Header(
                name: "Research assistant", avatarWidth: 24, avatarHeight: 48)
        let layout = UIChatMessage.layout(message, in: Rect(10, 20, 500, 0), header: header)
        let row = try #require(layout.blocks.first { $0.kind == .name }),
            body = try #require(layout.blocks.first { $0.kind == .text })
        #expect(row.rect.height == 48 && body.rect.y == row.rect.y + 48 + 8)
        var drawing = DrawingList<ControlAction>(width: 520, height: 200), avatars: [Rect] = []
        UIChatMessageDrawing.draw(
            message, layout: layout,
            avatarRenderer: { (rect: Rect, list: inout DrawingList<ControlAction>) -> Void in
                avatars.append(rect)
                list.commands.append(.rounded(rect, 4, .success))
            }, into: &drawing)
        #expect(avatars == [Rect(10, 20, 24, 48)])
        #expect(
            !drawing.commands.contains { (command: DrawCommand) -> Bool in
                if case .ellipse = command { return true }
                return false
            })
        let names: [Rect] = drawing.commands.compactMap { (command: DrawCommand) -> Rect? in
            if case .text(let rect, "Research assistant", _, _, _) = command { return rect }
            return nil
        }
        #expect(names.first == Rect(40, 35.5, 440, 17))
        #expect(
            drawing.hits.allSatisfy { (hit: ControlRegion<ControlAction>) -> Bool in
                !hit.value.contains("avatar")
            })
    }

    @Test func callbackContentAndNewHitsAreClippedWithoutTouchingExistingHits() throws {
        let message = assistant(), header = UIChatMessage.Header(avatarWidth: 24, avatarHeight: 32)
        let layout = UIChatMessage.layout(message, in: Rect(10, 20, 500, 0), header: header)
        var drawing = DrawingList<ControlAction>(width: 520, height: 200)
        let existing = Rect(300, 150, 80, 30)
        drawing.hits.append(.init(existing, .choose, "existing"))
        UIChatMessageDrawing.draw(
            message, layout: layout,
            avatarRenderer: { (rect: Rect, list: inout DrawingList<ControlAction>) -> Void in
                let oversized = rect.inset(-10)
                list.commands.append(.fill(oversized, .success))
                list.hits.append(.init(oversized, .choose, "custom-avatar"))
            }, into: &drawing)
        let avatar = try #require(drawing.hits.first { $0.value == "custom-avatar" })
        #expect(avatar.rect == Rect(10, 20, 24, 32))
        #expect(drawing.hits.first { $0.value == "existing" }?.rect == existing)
        let clipIndex = try #require(
            drawing.commands.firstIndex { (command: DrawCommand) -> Bool in
                if case .clip(let rect) = command { return rect == avatar.rect }
                return false
            })
        #expect(drawing.commands.indices.contains(clipIndex + 2))
        if case .fill(let rect, let ink) = drawing.commands[clipIndex + 1] {
            #expect(rect == avatar.rect.inset(-10) && ink == .success)
        } else {
            Issue.record("Expected custom avatar content inside clip")
        }
        if case .unclip = drawing.commands[clipIndex + 2] {
        } else {
            Issue.record("Expected avatar clip to end before message content")
        }
    }

    @Test func fullyClippedAvatarChildrenCannotReceiveInputOrAccessibilityFocus() throws {
        let message = assistant(), layout = UIChatMessage.layout(message, in: Rect(10, 20, 500, 0))
        var drawing = DrawingList<ControlAction>(width: 520, height: 200)
        UIChatMessageDrawing.draw(
            message, layout: layout,
            avatarRenderer: { (rect: Rect, list: inout DrawingList<ControlAction>) -> Void in
                list.hits.append(
                    .init(Rect(rect.x + 100, rect.y + 100, 20, 20), .choose, "outside"))
            }, into: &drawing)
        let hidden = try #require(drawing.hits.first { $0.value == "outside" })
        #expect(
            !hidden.acceptsInput && hidden.accessibilityHidden == true
                && hidden.accessibilityEnabled == false)
    }

    @Test func explicitDrawingHeaderCanOverrideNameWithoutChangingGeometry() {
        let message = assistant(), header = UIChatMessage.Header(name: "Ada")
        let layout = UIChatMessage.layout(message, in: Rect(0, 0, 400, 0))
        var drawing = DrawingList<ControlAction>(width: 400, height: 200)
        UIChatMessageDrawing.draw(message, layout: layout, header: header, into: &drawing)
        #expect(
            drawing.commands.contains { (command: DrawCommand) -> Bool in
                if case .text(_, "Ada", 12, _, false) = command { return true }
                return false
            })
        #expect(
            !drawing.commands.contains { (command: DrawCommand) -> Bool in
                if case .text(_, "Assistant", _, _, _) = command { return true }
                return false
            })
    }

    @Test func avatarDimensionsAreFiniteBoundedAndFitNarrowRows() throws {
        let invalid = UIChatMessage.Header(avatarWidth: .nan, avatarHeight: .infinity)
        #expect(invalid.avatarWidth == 8 && invalid.avatarHeight == 8)
        let header = UIChatMessage.Header(name: "", avatarWidth: 1e300, avatarHeight: -12)
        #expect(
            header.avatarWidth == UIChatMessage.Header.maximumAvatarDimension
                && header.avatarHeight == 0)
        #expect(
            UIChatMessage.Header(avatarWidth: -.infinity, avatarHeight: -.infinity)
                == UIChatMessage.Header())
        let message = assistant(),
            large = UIChatMessage.Header(avatarWidth: 1000, avatarHeight: 1000)
        let layout = UIChatMessage.layout(message, in: Rect(0, 0, 20, 0), header: large)
        #expect(layout.blocks.first?.rect.height == 256)
        var drawing = DrawingList<ControlAction>(width: 20, height: 400), avatar: Rect?
        UIChatMessageDrawing.draw(
            message, layout: layout,
            avatarRenderer: { (rect: Rect, list: inout DrawingList<ControlAction>) -> Void in
                avatar = rect
                list.commands.append(.fill(rect, .accent))
            }, into: &drawing)
        let actual = try #require(avatar)
        #expect(abs(actual.width - 18.8) < 0.001 && actual.height == 256)
        #expect(
            [actual.x, actual.y, actual.width, actual.height, layout.height].allSatisfy {
                (value: Double) -> Bool in value.isFinite
            })
        _ = try JSONEncoder().encode(drawing)
        let hidden = UIChatMessage.Header(avatarWidth: 0, avatarHeight: 0)
        let hiddenLayout = UIChatMessage.layout(message, in: Rect(0, 0, 400, 0), header: hidden)
        var called = false
        UIChatMessageDrawing.draw(
            message, layout: hiddenLayout,
            avatarRenderer: { (_: Rect, _: inout DrawingList<ControlAction>) -> Void in
                called = true
            }, into: &drawing)
        #expect(!called)
    }

    @Test func userAndSystemMessagesDoNotDrawAssistantHeaders() {
        for role in [UIAIRole.user, .system] {
            let message = UIAIMessage(
                id: "other", role: role, parts: [.text(.init(text: "Context"))])
            let header = UIChatMessage.Header(
                name: "Must not appear", avatarWidth: 100, avatarHeight: 100)
            let ordinary = UIChatMessage.layout(message, in: Rect(0, 0, 400, 0)),
                custom = UIChatMessage.layout(message, in: Rect(0, 0, 400, 0), header: header)
            #expect(
                ordinary.height == custom.height && !custom.blocks.contains { $0.kind == .name })
            var drawing = DrawingList<ControlAction>(width: 400, height: 200), called = false
            UIChatMessageDrawing.draw(
                message, layout: custom, header: header,
                avatarRenderer: { (_: Rect, _: inout DrawingList<ControlAction>) -> Void in
                    called = true
                }, into: &drawing)
            #expect(!called)
            #expect(
                !drawing.commands.contains { (command: DrawCommand) -> Bool in
                    if case .text(_, "Must not appear", _, _, _) = command { return true }
                    return false
                })
        }
    }

    @Test func conversationCachesIncludeNameAndAvatarGeometry() throws {
        let messages = [assistant("a"), assistant("b")], bounds = Rect(0, 0, 500, 400)
        var conversation = UIConversation(), measurements = 0
        let measure: (String, Double) -> Double = { (_: String, _: Double) -> Double in
            measurements += 1
            return 20
        }
        conversation.synchronize(messages: messages, in: bounds, measureText: measure)
        let originalHeight = conversation.contentHeight
        #expect(conversation.measuredCount == 2 && measurements == 2)
        conversation.synchronize(messages: messages, in: bounds, measureText: measure)
        #expect(conversation.measuredCount == 0 && measurements == 2)
        let renamed = UIChatMessage.Header(name: "Ada")
        conversation.synchronize(
            messages: messages, in: bounds, headers: ["a": renamed], measureText: measure)
        #expect(conversation.measuredCount == 1 && conversation.contentHeight == originalHeight)
        let taller = UIChatMessage.Header(name: "Ada", avatarWidth: 32, avatarHeight: 64)
        conversation.synchronize(
            messages: messages, in: bounds, headers: ["a": taller], measureText: measure)
        #expect(
            conversation.measuredCount == 1 && conversation.contentHeight == originalHeight + 47)
        let layout = conversation.layout(messages: messages, in: bounds, measureText: measure)
        let a = try #require(layout.items.first { $0.index == 0 }),
            b = try #require(layout.items.first { $0.index == 1 })
        #expect(a.message.header == taller && a.message.blocks.first?.rect.height == 64)
        #expect(b.message.header == UIChatMessage.Header())
        #expect(a.rect.height == a.message.height && b.rect.y == a.rect.y + a.rect.height + 12)
        conversation.synchronize(
            messages: messages, in: bounds, headers: ["a": taller], measureText: measure)
        #expect(conversation.measuredCount == 0)
        conversation.synchronize(messages: messages, in: bounds, measureText: measure)
        #expect(conversation.measuredCount == 1 && conversation.contentHeight == originalHeight)
    }

    @Test func headerChangesPreserveBoundedVirtualizedMeasurement() throws {
        let messages: [UIAIMessage] = (0..<300).map { (index: Int) -> UIAIMessage in
            assistant("m\(index)")
        }
        let bounds = Rect(0, 0, 500, 350),
            lastHeader = UIChatMessage.Header(name: "Latest", avatarWidth: 32, avatarHeight: 48)
        var headers: [String: UIChatMessage.Header] = ["m299": lastHeader],
            conversation = UIConversation()
        conversation.synchronize(messages: messages, in: bounds, headers: headers)
        #expect(conversation.measuredCount < 40)
        let bottom = conversation.layout(messages: messages, in: bounds),
            last = try #require(bottom.items.last)
        #expect(
            bottom.virtualized && bottom.items.count < 20 && last.index == 299
                && last.message.header == lastHeader)
        conversation.synchronize(messages: messages, in: bounds, headers: headers)
        #expect(conversation.measuredCount == 0)
        let firstHeader = UIChatMessage.Header(name: "Earliest", avatarWidth: 64, avatarHeight: 80)
        headers["m0"] = firstHeader
        conversation.synchronize(messages: messages, in: bounds, headers: headers)
        #expect(conversation.measuredCount == 0)
        _ = conversation.key("Home")
        conversation.synchronize(messages: messages, in: bounds, headers: headers)
        #expect(conversation.measuredCount < 40)
        let top = conversation.layout(messages: messages, in: bounds),
            first = try #require(top.items.first)
        #expect(
            first.index == 0 && first.message.header == firstHeader
                && first.message.blocks.first?.rect.height == 80)
    }
}

@Suite("Source typing dots")
struct AITypingDotsTests {
    @Test func sourceKeyframesRepeatWithPerSegmentEaseInOut() {
        let start = UITypingDots.sample(dot: 0, at: 0),
            peak = UITypingDots.sample(dot: 0, at: 0.35), end = UITypingDots.sample(dot: 0, at: 0.7)
        #expect(start == .init(opacity: 0.4, offsetY: 0))
        #expect(peak == .init(opacity: 1, offsetY: -4))
        #expect(end == start)
        let rising = UITypingDots.sample(dot: 0, at: 0.175),
            falling = UITypingDots.sample(dot: 0, at: 0.525)
        #expect(abs(rising.opacity - 0.7) < 0.000001 && abs(rising.offsetY + 2) < 0.000001)
        #expect(
            abs(falling.opacity - rising.opacity) < 0.000001
                && abs(falling.offsetY - rising.offsetY) < 0.000001)
        let eased = UITypingDots.sample(dot: 0, at: 0.0875)
        // CSS ease-in-out(.42,0,.58,1) at .25 is approximately .12916.
        #expect(abs(eased.opacity - (0.4 + 0.6 * 0.1291619)) < 0.000001)
        #expect(abs(eased.offsetY - (-4 * 0.1291619)) < 0.000001)
    }

    @Test func positiveStaggerRetainsBaseStyleBeforeEachDelay() {
        let before = UITypingDots.samples(at: 0)
        #expect(before.count == 3 && before[0].opacity == 0.4)
        #expect(before[1] == .init(opacity: 0.6, offsetY: 0) && before[2] == before[1])
        let second = UITypingDots.samples(at: 0.12)
        #expect(
            second[1] == .init(opacity: 0.4, offsetY: 0)
                && second[2] == .init(opacity: 0.6, offsetY: 0))
        for index in 0..<3 {
            let sample = UITypingDots.sample(dot: index, at: 0.35 + Double(index) * 0.12)
            #expect(abs(sample.opacity - 1) < 0.000001 && abs(sample.offsetY + 4) < 0.000001)
        }
        let wave = UITypingDots.samples(at: 0.35)
        #expect(wave[0].offsetY < wave[1].offsetY && wave[1].offsetY < wave[2].offsetY)
    }

    @Test func reducedInvalidAndNegativeTimesStayStationaryAndFinite() {
        let still = UITypingDots.Sample(opacity: 0.6, offsetY: 0)
        for time in [Double.nan, .infinity, -.infinity, -1] {
            #expect(UITypingDots.samples(at: time) == [still, still, still])
        }
        for time in [0.0, 0.35, 1000, Double.greatestFiniteMagnitude] {
            #expect(UITypingDots.samples(at: time, reducedMotion: true) == [still, still, still])
            let samples = UITypingDots.samples(at: time)
            #expect(
                samples.allSatisfy { (sample: UITypingDots.Sample) -> Bool in
                    sample.opacity.isFinite && sample.offsetY.isFinite && sample.opacity >= 0.4
                        && sample.opacity <= 1 && sample.offsetY >= (-4) && sample.offsetY <= 0
                })
        }
    }

    @Test func scriptedChatSharesTheVisibleClockAndSourceSamples() {
        var chat = UIAssistantChat(defaultTurns: [])
        chat.advance(at: 0, visible: true)
        #expect(chat.typingTime == 0 && chat.typingDots == [0.4, 0.6, 0.6])
        chat.advance(at: 0.35, visible: true)
        #expect(chat.typingTime == 0.35)
        #expect(chat.typingDots == UITypingDots.samples(at: chat.typingTime).map(\.opacity))
        chat.advance(at: 10, visible: false)
        chat.advance(at: 20, visible: true)
        #expect(chat.typingTime == 0.35)
        chat.advance(at: 20.1, visible: true, reducedMotion: true)
        #expect(abs(chat.typingTime - 0.45) < 0.000001 && chat.typingDots == [0.6, 0.6, 0.6])
        let time = chat.typingTime
        chat.advance(at: .nan, visible: true)
        #expect(chat.typingTime == time)
    }

    @Test func drawingUsesSourceGeometryAndOnePassiveStatusGroup() throws {
        var drawing = DrawingList<ControlAction>(width: 120, height: 80)
        UITypingDotsDrawing.draw(
            in: Rect(10, 20, 100, 22), id: "progress", label: "Teammate is typing", time: 0.35,
            into: &drawing)
        let dots: [(Rect, Ink)] = drawing.commands.compactMap {
            (command: DrawCommand) -> (Rect, Ink)? in
            if case .ellipse(let rect, let ink) = command { return (rect, ink) }
            return nil
        }
        #expect(dots.count == 3)
        #expect(dots[0].0 == Rect(10, 22, 6, 6))
        #expect(dots[1].0.x == 20 && dots[2].0.x == 30)
        #expect(
            dots.allSatisfy { (dot: (Rect, Ink)) -> Bool in
                dot.0.width == 6 && dot.0.height == 6 && dot.1.role == .muted
            })
        #expect(dots[0].1.a == 1)
        let status = try #require(drawing.hits.first)
        #expect(
            drawing.hits.count == 1 && status.value == "progress"
                && status.rect == Rect(10, 20, 100, 22))
        #expect(
            status.accessibilityLabel == "Teammate is typing" && status.accessibilityRole == .group
                && status.accessibilityBusy == true)
        #expect(status.accessibilityOnly == true && !status.acceptsInput)
        _ = try JSONEncoder().encode(drawing)
    }

    @Test func emptyStreamingMessageUsesSharedTypingTimeAndReducedMotion() throws {
        let message = UIAIMessage(id: "waiting", role: .assistant, parts: [], status: .streaming)
        let layout = UIChatMessage.layout(message, in: Rect(0, 0, 400, 0)),
            typing = try #require(layout.blocks.first { $0.kind == .typing })
        var drawing = DrawingList<ControlAction>(width: 400, height: 200)
        UIChatMessageDrawing.draw(message, layout: layout, typingTime: 0.35, into: &drawing)
        let dots: [Rect] = drawing.commands.compactMap { (command: DrawCommand) -> Rect? in
            if case .ellipse(let rect, let ink) = command, ink.role == .muted { return rect }
            return nil
        }
        #expect(typing.rect.height == UITypingDots.height)
        #expect(dots.count == 3 && dots.first?.y == typing.rect.y + 2)
        #expect(
            drawing.hits.contains { (hit: ControlRegion<ControlAction>) -> Bool in
                hit.value == "chat.typing.waiting"
                    && hit.accessibilityLabel == "Assistant is typing"
                    && hit.accessibilityBusy == true && !hit.acceptsInput
            })
        var reduced = DrawingList<ControlAction>(width: 400, height: 200)
        UIChatMessageDrawing.draw(
            message, layout: layout, typingTime: 0.35, reducedMotion: true, into: &reduced)
        let still: [(Rect, Ink)] = reduced.commands.compactMap {
            (command: DrawCommand) -> (Rect, Ink)? in
            if case .ellipse(let rect, let ink) = command, ink.role == .muted { return (rect, ink) }
            return nil
        }
        #expect(
            still.count == 3
                && still.allSatisfy { (dot: (Rect, Ink)) -> Bool in
                    dot.0.y == typing.rect.y + 6 && dot.1.a == 0.6
                })
        let visible = UIAIMessage(
            id: "answer", role: .assistant, parts: [.text(.init(text: "Answer"))],
            status: .streaming)
        let done = UIAIMessage(id: "done", role: .assistant, parts: [], status: .done)
        #expect(
            !UIChatMessage.layout(visible, in: Rect(0, 0, 400, 0)).blocks.contains {
                $0.kind == .typing
            })
        #expect(
            !UIChatMessage.layout(done, in: Rect(0, 0, 400, 0)).blocks.contains {
                $0.kind == .typing
            })
    }
}
