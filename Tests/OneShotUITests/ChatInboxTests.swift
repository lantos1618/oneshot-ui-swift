import Foundation
import Testing
import OneShotUI

struct ChatInboxTests {
    func conversation(_ id: String = "a", unread: Int? = nil, messages: [UIInboxMessage] = [])
        -> UIInboxConversation
    {
        .init(
            id: id, name: id == "a" ? "Alex" : "Bea", role: "Engineer", location: "London",
            timeZone: "Europe/London", online: true, last: "11:42", unread: unread,
            messages: messages)
    }
    func prepare(
        _ model: inout UIChatInbox, width: Double = 1000, at now: Double = 1, reduced: Bool = true
    ) {
        model.advance(at: now, visible: true, reducedMotion: reduced, wallTime: 0)
        model.prepare(in: Rect(20, 40, width, 480))
    }
    @Test func rawSelectedFallbackAndInitialNarrowListMatchSource() {
        var model = UIChatInbox(
            defaultConversations: [conversation("a", unread: 2), conversation("b")],
            defaultSelected: "unknown")
        prepare(&model, width: 390)
        #expect(model.selectedID == "unknown" && model.current?.id == "a" && model.pane == .list)
        #expect(model.layout?.list != nil && model.layout?.thread == nil)
        var list = DrawingList<ControlAction>(width: 430, height: 600)
        model.draw(into: &list)
        #expect(
            list.hits.filter { $0.accessibilityRole == .option }.allSatisfy {
                $0.accessibilityChecked == false
            })
    }
    @Test func reselectingCurrentOnlyShowsThreadWithoutClearingDraftUnreadOrRequestingFocus() {
        var model = UIChatInbox(defaultConversations: [conversation(unread: 2)])
        model.setDraft("keep me")
        model.select("a", at: 1)
        let effects = model.takeEffects()
        #expect(
            model.pane == .thread && model.draft == "keep me" && model.current?.unread == 2
                && effects.isEmpty)
    }
    @Test func differentConversationClearsDraftUnreadAndRequestsOnlyFinePointerFocus() {
        var model = UIChatInbox(defaultConversations: [
            conversation(), conversation("b", unread: 3),
        ])
        model.setDraft("discard")
        model.select("b", at: 1)
        #expect(
            model.selectedID == "b" && model.draft.isEmpty && model.current?.unread == 0
                && model.direction == 1)
        let effects = model.takeEffects()
        #expect(
            effects.contains {
                if case .focus(.composer, preventScroll: true) = $0 { true } else { false }
            })
        model.select("a", at: 2, coarse: true)
        let coarse = model.takeEffects()
        #expect(!coarse.contains { if case .focus = $0 { true } else { false } })
    }
    @Test func controlledSelectionAndConversationsEmitProposalsWithoutAcceptingThem() {
        let initial = [conversation(), conversation("b", unread: 3)]
        var model = UIChatInbox(conversations: initial, selected: "a")
        model.setDraft("draft")
        model.select("b", at: 1)
        #expect(model.selectedID == "a" && model.conversations == initial && model.draft.isEmpty)
        let effects = model.takeEffects()
        #expect(effects.contains { if case .selectedChanged("b") = $0 { true } else { false } })
        #expect(
            effects.contains {
                if case .conversationsChanged(let list) = $0 { list[1].unread == 0 } else { false }
            })
        model.synchronize(selected: "b", at: 2)
        #expect(model.current?.id == "b")
    }
    @Test func emptySearchShowsAllAndOnlyNamesAreFilteredCaseInsensitively() {
        var model = UIChatInbox(defaultConversations: [
            conversation(),
            conversation("b", messages: [.init(id: "m", from: .them, text: "Alex")]),
        ])
        model.setQuery("")
        #expect(model.shown.count == 2)
        model.setQuery("  ALEX  ")
        #expect(model.shown.map(\.id) == ["a"])
        model.setQuery("Engineer")
        #expect(model.shown.isEmpty)
    }
    @Test func noCallbackSendIsImmediateTrimmedAndUsesInjectedWallTime() {
        var model = UIChatInbox(defaultConversations: [conversation()])
        model.setDraft("  hello \n")
        let request = model.send(messageID: "m", at: 1, wallTime: 0)
        #expect(
            request == nil && model.current?.messages.last?.text == "hello"
                && model.current?.messages.last?.status == nil && model.draft.isEmpty)
        #expect(model.pendingRequests.isEmpty)
        let effects = model.takeEffects()
        #expect(!effects.contains { if case .send = $0 { true } else { false } })
    }
    @Test func controlledLatestProposalsComposeBeforeHostRendersAndCallbackPrecedesDataChange()
        throws
    {
        var model = UIChatInbox(conversations: [conversation()], sendMode: .pending)
        model.setDraft("first")
        let sentFirst = model.send(messageID: "one", at: 1, wallTime: 0),
            first = try #require(sentFirst)
        model.setDraft("second")
        let sentSecond = model.send(messageID: "two", at: 2, wallTime: 0),
            second = try #require(sentSecond)
        #expect(model.conversations[0].messages.isEmpty)
        let effects = model.takeEffects()
        let proposals = effects.compactMap { effect -> [UIInboxConversation]? in
            if case .conversationsChanged(let list) = effect { return list }
            return nil
        }
        #expect(proposals.last?.first?.messages.map(\.id) == ["one", "two"])
        if case .send(let request) = effects[0] {
            #expect(request == first)
        } else {
            Issue.record("Source calls send before setList")
        }
        let completed = model.complete(first, result: .success(()), at: 3)
        #expect(completed)
        let latest = model.takeEffects().compactMap { effect -> [UIInboxConversation]? in
            if case .conversationsChanged(let list) = effect { return list }
            return nil
        }.last
        #expect(
            latest?.first?.messages[0].status == nil
                && latest?.first?.messages[1].status == .sending)
        #expect(second.generation > first.generation)
    }
    @Test func rejectionRetryAndGenerationGuardsPreserveMessageIdentity() throws {
        var model = UIChatInbox(defaultConversations: [conversation()], sendMode: .pending)
        model.setDraft("hello")
        let sent = model.send(messageID: "m", at: 1, wallTime: 0), request = try #require(sent)
        let failed = model.complete(request, result: .failure(.rejected), at: 2)
        #expect(failed && model.current?.messages.last?.status == .failed)
        let retried = model.retry(conversationID: "a", messageID: "m", at: 3, wallTime: 0),
            retry = try #require(retried)
        #expect(
            retry.generation > request.generation && model.current?.messages.count == 1
                && model.current?.messages[0].status == .sending)
        let stale = model.complete(request, result: .success(()), at: 4)
        #expect(!stale)
        let done = model.complete(retry, result: .success(()), at: 4)
        #expect(done && model.current?.messages[0].status == nil)
    }
    @Test func sendCapDropsOldestButControlledHostInputIsNotSilentlyTruncated() {
        let messages = (0..<510).map { UIInboxMessage(id: "m\($0)", from: .them, text: "\($0)") }
        var model = UIChatInbox(defaultConversations: [conversation(messages: messages)])
        #expect(model.current?.messages.count == 510)
        model.setDraft("new")
        _ = model.send(messageID: "new", at: 1, wallTime: 0)
        #expect(
            model.current?.messages.count == 500 && model.current?.messages.first?.id == "m11"
                && model.current?.messages.last?.id == "new")
    }
    @Test func sourceBreakpointsAndComposerGeometryUseActualComponentWidth() throws {
        var model = UIChatInbox(defaultConversations: [conversation()])
        for width in [619.0, 620, 859, 860, 1000] {
            prepare(&model, width: width)
            let g = try #require(model.layout)
            #expect(g.bounds.height == 480)
            if width < 620 {
                #expect(g.mode == .narrow && g.thread == nil)
            } else if width < 860 {
                #expect(g.mode == .twoPanes && g.list?.width == 220 && g.details == nil)
            } else {
                #expect(g.mode == .threePanes && g.list?.width == 260 && g.details?.width == 240)
            }
            if g.thread != nil {
                #expect(
                    g.composerEditor.x + g.composerEditor.width <= g.send.x
                        && g.log.y + g.log.height <= g.composer.y)
            }
        }
    }
    @Test func nativeGlyphSuppressionIsIndependentForSearchAndComposer() {
        var model = UIChatInbox(defaultConversations: [conversation()])
        prepare(&model)
        var list = DrawingList<ControlAction>(width: 1100, height: 600)
        model.draw(nativeEditors: [.search], into: &list)
        #expect(list.hits.first { $0.value == "chat.inbox.search" }?.accessibilityHidden == true)
        #expect(list.hits.first { $0.value == "chat.inbox.composer" }?.accessibilityHidden == false)
        let texts = list.commands.compactMap { command -> String? in
            if case .text(_, let text, _, _, _) = command { return text }
            return nil
        }
        #expect(!texts.contains("Search") && texts.contains("Write a message"))
    }
    @Test func localTimeUsesInjectedClockCachesBetweenThirtySecondTicksAndPausesHidden() {
        var model = UIChatInbox(defaultConversations: [conversation()])
        model.advance(at: 1, visible: true, reducedMotion: true, wallTime: 0)
        let label = model.localTime, revision = model.localTimeRevision
        #expect(label != "–" && model.nextDeadline == 31)
        model.advance(at: 20, visible: true, reducedMotion: true, wallTime: 19000)
        #expect(model.localTime == label && model.localTimeRevision == revision)
        model.advance(at: 31, visible: true, reducedMotion: true, wallTime: 30000)
        #expect(model.localTimeRevision == revision + 1)
        model.advance(at: 32, visible: false, reducedMotion: false, wallTime: 999999)
        #expect(model.nextDeadline == nil && !model.isAnimating)
    }
    @Test func messageStatusAndOtherConversationChangesReuseMeasuredText() {
        var model = UIChatInbox(defaultConversations: [
            conversation(messages: [.init(id: "m", from: .me, text: "A measured line")]),
            conversation("b"),
        ])
        prepare(&model)
        let revision = model.textMetricRevision
        prepare(&model, at: 2)
        #expect(model.textMetricRevision == revision)
        var list = model.conversations
        list[1].unread = 3
        model.synchronize(conversations: list, at: 3)
        prepare(&model, at: 3)
        #expect(model.textMetricRevision == revision)
        list = model.conversations
        list[0].messages[0].status = .failed
        model.synchronize(conversations: list, at: 4)
        prepare(&model, at: 4)
        #expect(model.textMetricRevision == revision)
    }
    @Test
    func conversationAvatarDoesNotStealWholeOptionPointerTargetAndAllOptionsRemainTabCandidates()
        throws
    {
        var model = UIChatInbox(defaultConversations: [conversation(), conversation("b")])
        prepare(&model)
        var list = DrawingList<ControlAction>(width: 1100, height: 600)
        model.draw(into: &list)
        let option = try #require(list.hits.first { $0.value == "chat.inbox.conversation.a" }),
            point = (option.rect.x + 24, option.rect.y + 24)
        let target = list.hits.last { $0.acceptsInput && $0.rect.contains(point.0, point.1) }
        #expect(target?.value == option.value)
    }
    @Test func optionalCallProfileAreRealCallbacksAndDefaultHasNoInventedActions() {
        var plain = UIChatInbox(defaultConversations: [conversation()])
        prepare(&plain)
        plain.call()
        plain.profile()
        let plainEffects = plain.takeEffects()
        #expect(
            plainEffects.allSatisfy { if case .revealThreadBottom = $0 { true } else { false } })
        var enabled = UIChatInbox(
            defaultConversations: [conversation()], allowsCall: true, allowsProfile: true)
        enabled.call()
        enabled.profile()
        let effects = enabled.takeEffects()
        #expect(
            effects.contains { if case .call(let c) = $0 { c.id == "a" } else { false } }
                && effects.contains { if case .profile = $0 { true } else { false } })
    }
    @Test func unmountCancelsPendingOwnershipAndInvalidClocksCannotMutateState() throws {
        var model = UIChatInbox(defaultConversations: [conversation()], sendMode: .pending)
        model.setDraft("hello")
        let sent = model.send(messageID: "m", at: 2, wallTime: 0), request = try #require(sent)
        model.unmount(at: 3)
        let accepted = model.complete(request, result: .success(()), at: 4)
        #expect(!accepted && model.pendingRequests.isEmpty)
        let old = model.conversations
        model.synchronize(conversations: [], at: .nan)
        model.select("b", at: 1)
        #expect(model.conversations == old && model.lastTime == 3)
    }
    @Test func immediateCallbackEmitsSendBeforeProposalWithoutPendingOwnership() throws {
        var model = UIChatInbox(defaultConversations: [conversation()], sendMode: .immediate)
        model.setDraft("  immediate  ")
        let sent = model.send(messageID: "m", at: 1, wallTime: 0), request = try #require(sent),
            effects = model.takeEffects(), first = try #require(effects.first)
        #expect(
            request.text == "immediate" && model.pendingRequests.isEmpty
                && model.current?.messages.last?.status == nil)
        if case .send(let effectRequest) = first {
            #expect(effectRequest == request)
        } else {
            Issue.record("Expected synchronous source onSend before list update")
        }
        let completed = model.complete(request, result: .failure(.rejected), at: 2)
        #expect(!completed)
    }
    @Test func keyboardActivationRespectsCompositionModifiersAndInvalidClock() {
        var model = UIChatInbox(defaultConversations: [
            conversation(), conversation("b", unread: 3),
        ])
        let composing = model.key(.enter, conversationID: "b", at: 1, isComposing: true)
        let shortcut = model.key(.space, conversationID: "b", at: 1, modifiers: [.command])
        let invalid = model.key(.enter, conversationID: "b", at: .nan)
        let rejectedEffects = model.takeEffects()
        #expect(!composing && !shortcut && !invalid)
        #expect(model.selectedID == "a" && rejectedEffects.isEmpty)
        let activated = model.key(.space, conversationID: "b", at: 1, coarse: true)
        #expect(activated)
        #expect(model.selectedID == "b" && model.current?.unread == 0 && model.pane == .thread)
    }
    @Test func selectedTimeZoneUsesTheCachedInjectedTickWithoutReadingWallTime() {
        var a = conversation(), b = conversation("b")
        a.timeZone = "UTC"
        b.timeZone = "America/New_York"
        var model = UIChatInbox(defaultConversations: [a, b])
        model.advance(at: 1, visible: true, reducedMotion: true, wallTime: 0)
        #expect(model.localTime == "00:00")
        model.select("b", at: 2)
        model.advance(at: 2, visible: true, reducedMotion: true, wallTime: 999999)
        #expect(model.localTime == "19:00" && model.nextDeadline == 31)
        model.select("a", at: 3)
        model.advance(at: 3, visible: true, reducedMotion: true, wallTime: 999999)
        #expect(model.localTime == "00:00")
    }
    @Test func threadScrollClampsAndTypingDoesNotAnimateOutsideItsViewport() throws {
        let messages = (0..<100).map {
            UIInboxMessage(id: "m\($0)", from: .them, text: "A long thread line")
        }
        var model = UIChatInbox(defaultConversations: [conversation(messages: messages)])
        prepare(&model, reduced: false)
        model.setTyping(["a"], at: 2)
        prepare(&model, at: 2, reduced: false)
        #expect(model.maximumThreadScroll > 0)
        _ = model.scrollThread(by: -1e9)
        model.advance(at: 3, visible: true, reducedMotion: false, wallTime: 0)
        model.prepare(in: Rect(20, 40, 1000, 480))
        #expect(model.threadOffset == 0 && !model.typingIsVisible && !model.isAnimating)
        let scrolled = model.scrollThread(by: 1e9)
        #expect(scrolled && model.threadOffset == model.maximumThreadScroll)
        #expect(model.typingIsVisible && model.isAnimating)
        let boundary = model.scrollThread(by: 1), invalid = model.scrollThread(by: .infinity)
        #expect(!boundary && !invalid)
        model.advance(at: 4, visible: false, reducedMotion: false, wallTime: nil)
        #expect(!model.isAnimating && model.nextDeadline == nil)
    }

    @Test func queryAndDraftTrimUseExactECMAScriptWhitespaceBoundaries() {
        var model = UIChatInbox(defaultConversations: [conversation()])
        model.setDraft("\u{FEFF}\u{200A}\u{2028}")
        #expect(!model.canSend)
        model.setQuery("\u{FEFF} Alex \u{FEFF}")
        #expect(model.shown.map(\.id) == ["a"])
        model.setDraft("\u{FEFF} hello \u{FEFF}")
        _ = model.send(messageID: "bom", at: 1, wallTime: 0)
        #expect(model.current?.messages.last?.text == "hello")
        // NEL is Foundation whitespace but is not JS String.trim whitespace.
        model.setDraft("\u{0085}")
        #expect(model.canSend)
        _ = model.send(messageID: "nel", at: 2, wallTime: 0)
        #expect(model.current?.messages.last?.text == "\u{0085}")
        model.setQuery("\u{0085}Alex")
        #expect(model.shown.isEmpty)
    }

}
