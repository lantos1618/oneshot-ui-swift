import Foundation
import Testing
import OneShotUI

struct AnchoredCommentsTests {
    typealias Model = UIAnchoredComments
    func thread(_ id: String = "t", mine: [String] = [], count: Int = 2, resolved: Bool = false)
        -> Model.Thread
    {
        .init(
            id: id,
            messages: [.init(id: "m", author: "Bea Kim", text: "First message", time: "2 h")],
            reactions: ["👍": count], mine: mine, resolved: resolved)
    }
    func model(controlled: Bool = false) -> Model {
        Model(
            doc: [
                [.text("Before "), .anchor(thread: "t", text: "anchored words"), .text(" after.")]
            ], threads: controlled ? [thread()] : nil, defaultThreads: [thread()], me: "Alex Lee")
    }
    @Test func emptyControlledValueDoesNotFallBackToDefaultsAndChangesAreProposals() {
        let empty = Model(doc: [], threads: [], defaultThreads: [thread()], me: "You")
        #expect(empty.controlled && empty.threads.isEmpty)
        var m = model(controlled: true)
        m.advance(at: 1, visible: true, reducedMotion: false)
        let reacted = m.react(thread: "t", emoji: "👍", at: 1)
        let events = m.takeEffects()
        #expect(reacted && m.threads[0].reactions["👍"] == 2 && m.threads[0].mine.isEmpty)
        let proposed = events.compactMap { event -> [Model.Thread]? in
            if case .changed(let value) = event { value } else { nil }
        }.last
        #expect(proposed?.first?.reactions["👍"] == 3)
        if let proposed { m.synchronizeThreads(proposed, at: 1) }
        #expect(m.threads[0].mine == ["👍"])
    }
    @Test func reactionRemovalDeletesZeroAndReplaysFiniteSourceSpring() {
        var m = Model(doc: [], defaultThreads: [thread(mine: ["👍"], count: 1)], me: "You")
        m.prepare(width: 300)
        m.advance(at: 1, visible: true, reducedMotion: false)
        let first = m.react(thread: "t", emoji: "👍", at: 1)
        #expect(first && m.threads[0].reactions["👍"] == nil && m.threads[0].mine.isEmpty)
        #expect(m.reactionScale(thread: "t", emoji: "👍") == 0.8)
        var maximum = 0.0
        for frame in 1...20 {
            m.advance(at: 1 + Double(frame) / 60, visible: true, reducedMotion: false)
            maximum = max(maximum, m.reactionScale(thread: "t", emoji: "👍"))
        }
        #expect(maximum > 1 && maximum < 1.2)
        m.advance(at: 1.36, visible: true, reducedMotion: false)
        #expect(!m.isAnimating && m.reactionScale(thread: "t", emoji: "👍") == 1)
    }
    @Test func repliesTrimSourceWhitespaceAndPreserveNativeCompositionUntilCommit() {
        var m = model()
        m.updateDraft("\u{FEFF}  Hello 👩🏽‍💻  \n", thread: "t", isComposing: true)
        let marked = m.reply(thread: "t", id: "r1", createdAt: 1000, at: 1)
        #expect(!marked && m.threads[0].messages.count == 1)
        m.updateDraft("\u{FEFF}  Hello 👩🏽‍💻  \n", thread: "t", isComposing: false)
        let sent = m.reply(thread: "t", id: "r1", createdAt: 1000, at: 1)
        #expect(sent && m.threads[0].messages.last?.text == "Hello 👩🏽‍💻")
        #expect(
            m.threads[0].messages.last?.author == "Alex Lee"
                && m.threads[0].messages.last?.createdAt == 1000 && m.drafts["t"] == "")
    }
    @Test func whitespaceAndUnknownOrResolvedSubmissionDoNotCreateMessages() {
        var m = model()
        m.updateDraft(" \n\t", thread: "t")
        let empty = m.reply(thread: "t", id: "r", createdAt: 0, at: 1)
        let missing = m.reply(thread: "missing", id: "r", createdAt: 0, at: 1)
        _ = m.resolve(thread: "t", resolved: true, at: 1)
        m.updateDraft("Kept draft", thread: "t")
        let closed = m.reply(thread: "t", id: "r", createdAt: 0, at: 1)
        #expect(
            !empty && !missing && !closed && m.threads[0].messages.count == 1
                && m.drafts["t"] == "Kept draft")
    }
    @Test func undoPatchesLatestThreadWithoutDiscardingLaterRepliesOrReactions() {
        var m = model()
        _ = m.resolve(thread: "t", resolved: true, at: 1)
        var external = m.threads
        external[0].messages.append(.init(id: "external", author: "Dana", text: "Added later"))
        external[0].reactions["👀"] = 4
        m.synchronizeThreads(external, at: 2)
        let undone = m.undoResolve(thread: "t", at: 3)
        #expect(
            undone && !m.threads[0].resolved && m.threads[0].messages.count == 2
                && m.threads[0].reactions["👀"] == 4)
    }
    @Test func anchorsRevealAndFocusRealReplyOnlyForFinePointerAndUnresolvedThread() {
        var fine = model()
        let selected = fine.focusAnchor(paragraph: 0, run: 1, at: 1)
        let effects = fine.takeEffects()
        #expect(selected && fine.hot == "t")
        #expect(effects.contains { if case .focusReply("t") = $0 { true } else { false } })
        #expect(
            effects.contains {
                if case .revealThread("t", smooth: true) = $0 { true } else { false }
            })
        var coarse = model()
        _ = coarse.focusAnchor(paragraph: 0, run: 1, at: 1, coarse: true)
        let touch = coarse.takeEffects()
        #expect(!touch.contains { if case .focusReply = $0 { true } else { false } })
        _ = coarse.resolve(thread: "t", resolved: true, at: 1)
        _ = coarse.takeEffects()
        _ = coarse.focusAnchor(paragraph: 0, run: 1, at: 2)
        let closed = coarse.takeEffects()
        #expect(!closed.contains { if case .focusReply = $0 { true } else { false } })
    }
    @Test func missingThreadAnchorStillGetsHotWithoutInventingReplyTarget() {
        var m = Model(doc: [[.anchor(thread: "missing", text: "Missing thread")]], me: "You")
        let result = m.focusAnchor(paragraph: 0, run: 0, at: 1)
        let effects = m.takeEffects()
        #expect(result && m.hot == "missing" && effects.isEmpty)
    }
    @Test func touchDoesNotHoverAndOnlyAnchorBlurClearsFocusHotState() {
        var m = model()
        m.hover(thread: "t", touch: true, at: 1)
        #expect(m.hot == nil)
        m.focus(.anchor(paragraph: 0, run: 1), at: 1)
        m.focus(nil, at: 1)
        #expect(m.hot == nil)
        m.focus(.input("t"), at: 1)
        m.focus(nil, at: 1)
        #expect(m.hot == "t")
        m.hover(thread: nil, at: 1)
        #expect(m.hot == nil)
    }
    @Test func resolvedOpacityUsesFiniteMotionAndReducedMotionSnapsMotionkitParts() {
        var m = model()
        m.prepare(width: 300)
        m.advance(at: 1, visible: true, reducedMotion: false)
        _ = m.resolve(thread: "t", resolved: true, at: 1)
        #expect(m.isAnimating)
        m.advance(at: 1.21, visible: true, reducedMotion: false)
        #expect(!m.isAnimating)
        _ = m.resolve(thread: "t", resolved: false, at: 2)
        m.advance(at: 2, visible: true, reducedMotion: true)
        #expect(!m.isAnimating)
    }
    @Test func messagePresenceSuppressesInitialEntranceRetainsExitsThenReleasesHeight() {
        var m = model()
        m.prepare(width: 300)
        m.advance(at: 1, visible: true, reducedMotion: false)
        #expect(!m.isAnimating)
        var next = m.threads
        next[0].messages.append(.init(id: "new", author: "Alex", text: "New reply"))
        m.synchronizeThreads(next, at: 1)
        m.prepare(width: 300)
        let expanded = m.contentHeight
        #expect(m.isAnimating)
        m.advance(at: 1.5, visible: true, reducedMotion: false)
        m.synchronizeThreads([thread()], at: 2)
        m.prepare(width: 300)
        #expect(m.contentHeight == expanded && m.isAnimating)
        m.advance(at: 2.16, visible: true, reducedMotion: false)
        m.prepare(width: 300)
        #expect(m.contentHeight < expanded)
        m.advance(at: 2.6, visible: true, reducedMotion: false)
        #expect(!m.isAnimating)
    }
    @Test func reducedMessagePresenceKeeps150msEntryAnd100msExitFade() {
        var m = model()
        m.prepare(width: 300)
        m.advance(at: 1, visible: true, reducedMotion: true)
        var next = m.threads
        next[0].messages.append(.init(id: "new", author: "Alex", text: "New reply"))
        m.synchronizeThreads(next, at: 1)
        m.prepare(width: 300)
        m.advance(at: 1.075, visible: true, reducedMotion: true)
        var list = DrawingList<ControlAction>(width: 300, height: 1000)
        m.draw(in: Rect(0, 0, 300, m.contentHeight), into: &list)
        let alpha = list.commands.compactMap { command -> Double? in
            if case .text(_, "New reply", _, let ink, _) = command { ink.a } else { nil }
        }.first
        #expect(alpha.map { abs($0 - 0.5) < 0.001 } == true && m.isAnimating)
        m.advance(at: 1.16, visible: true, reducedMotion: true)
        m.synchronizeThreads([thread()], at: 2)
        m.prepare(width: 300)
        m.advance(at: 2.11, visible: true, reducedMotion: true)
        m.prepare(width: 300)
        #expect(!m.isAnimating)
    }
    @Test func newlyMountedThreadDoesNotAnimateItsInitialMessages() {
        var m = model()
        m.prepare(width: 300)
        m.advance(at: 1, visible: true, reducedMotion: false)
        m.synchronizeThreads(m.threads + [thread("other")], at: 1)
        m.prepare(width: 300)
        #expect(!m.isAnimating)
    }
    @Test func columnSwitchUses620ComponentWidthAndExactly300PointThreadColumn() throws {
        var m = model()
        m.prepare(width: 619)
        let narrow = try #require(m.layout(in: Rect(0, 0, 619, m.contentHeight)))
        #expect(
            narrow.stacked && narrow.threads[0].frame.y > narrow.document.y + narrow.document.height
        )
        m.prepare(width: 620)
        let wide = try #require(m.layout(in: Rect(0, 0, 620, m.contentHeight)))
        #expect(!wide.stacked && wide.threads[0].frame.width == 300 && wide.document.width == 304)
    }
    @Test func wrappedAnchorsKeepOriginalUTF16RangesAndOneAccessibleTarget() throws {
        let prefix = "A 👩🏽‍💻 café ", marked = "long highlighted words that wrap across lines 🇬🇧"
        var m = Model(
            doc: [[.text(prefix), .anchor(thread: "t", text: marked), .text(" tail")]],
            defaultThreads: [thread()], me: "You")
        m.prepare(width: 170)
        let layout = try #require(m.layout(in: Rect(20, 40, 170, m.contentHeight))),
            anchor = try #require(layout.anchors.first)
        #expect(
            anchor.range == NSRange(location: prefix.utf16.count, length: marked.utf16.count)
                && anchor.fragments.count > 1)
        #expect(
            anchor.fragments.allSatisfy {
                $0.width > 0 && $0.y >= layout.document.y
                    && $0.y + $0.height <= layout.document.y + layout.document.height
            })
        var list = DrawingList<ControlAction>(width: 300, height: 1000)
        m.draw(in: layout.bounds, into: &list)
        let hits = list.hits.filter { $0.value == "collab.comments.anchor.0.1" }
        #expect(
            hits.count == anchor.fragments.count
                && hits.filter { $0.accessibilityHidden != true }.count == 1)
    }
    @Test func nativeEditorSharesNudgeOpacityAndSuppressesOnlyItsOwnText() throws {
        var m = model()
        m.prepare(width: 700)
        m.advance(at: 1, visible: true, reducedMotion: false)
        _ = m.focusAnchor(paragraph: 0, run: 1, at: 1)
        m.advance(at: 1.08, visible: true, reducedMotion: false)
        let body = Rect(10, 20, 700, m.contentHeight),
            input = try #require(m.nativeInputs(in: body).first),
            card = try #require(m.layout(in: body)?.threads.first)
        #expect(input.frame.x == card.editor?.x && input.alpha == 1 && m.nudge(thread: "t") < 0)
        var list = DrawingList<ControlAction>(width: 1000, height: 1000)
        m.draw(in: body, nativeInputs: [input.id], into: &list)
        #expect(list.hits.contains { $0.value == input.id && $0.accessibilityHidden == true })
        #expect(
            !list.commands.contains {
                if case .text(_, "Reply…", _, _, _) = $0 { true } else { false }
            })
    }
    @Test func draftOnlyEnablesSubmitAndDoesNotRemeasureStaticContent() {
        var m = model()
        m.prepare(width: 300)
        let revision = m.metricRevision
        m.updateDraft("Typing", thread: "t")
        m.prepare(width: 300)
        #expect(m.metricRevision == revision)
        var list = DrawingList<ControlAction>(width: 300, height: 1000)
        m.draw(in: Rect(0, 0, 300, m.contentHeight), into: &list)
        #expect(list.hits.contains { $0.value == "collab.comments.thread.t.reply" })
        m.updateDraft(" ", thread: "t")
        var empty = DrawingList<ControlAction>(width: 300, height: 1000)
        m.draw(in: Rect(0, 0, 300, m.contentHeight), into: &empty)
        #expect(!empty.hits.contains { $0.value == "collab.comments.thread.t.reply" })
    }
    @Test func hiddenAndUnchangedPreparationDoesNoNewLayoutWorkAndSettlesAllFlights() {
        var m = model()
        m.prepare(width: 300)
        m.advance(at: 1, visible: true, reducedMotion: false)
        _ = m.react(thread: "t", emoji: "👍", at: 1)
        m.prepare(width: 300)
        m.advance(at: 1.01, visible: false, reducedMotion: false)
        let metrics = m.metricRevision, layout = m.layoutRevision
        for frame in 1...100 {
            m.advance(at: 2 + Double(frame), visible: false, reducedMotion: false)
            m.prepare(width: 300)
        }
        #expect(
            m.metricRevision == metrics && m.layoutRevision == layout && !m.isAnimating
                && m.nextDeadline == nil)
    }
    @Test func sourceTrimAndCompositionDisableTheActualSubmitTarget() {
        var m = model()
        m.prepare(width: 300)
        for (draft, composing) in [("\u{FEFF} \n", false), ("Marked text", true)] {
            m.updateDraft(draft, thread: "t", isComposing: composing)
            #expect(!m.canReply(thread: "t"))
            var list = DrawingList<ControlAction>(width: 300, height: 1000)
            m.draw(in: Rect(0, 0, 300, m.contentHeight), into: &list)
            #expect(!list.hits.contains { $0.value == "collab.comments.thread.t.reply" })
        }
        m.updateDraft("Committed text", thread: "t")
        #expect(m.canReply(thread: "t"))
    }
    @Test func ecmaScriptTrimPreservesNELWhileRemovingBOMAndLineTerminators() {
        var m = model()
        m.updateDraft("\u{FEFF}\u{2028}\u{2029} ", thread: "t")
        #expect(!m.canReply(thread: "t"))
        m.updateDraft("\u{FEFF}\u{0085}\u{FEFF}", thread: "t")
        #expect(m.canReply(thread: "t"))
        let accepted = m.reply(thread: "t", id: "nel", createdAt: 0, at: 1)
        #expect(accepted && m.threads[0].messages.last?.text == "\u{0085}")
    }
    @Test func reactionAccessibilityExposesSourcePressedStateOnAButton() throws {
        var m = model()
        m.prepare(width: 300)
        _ = m.react(thread: "t", emoji: "👍", at: 1)
        m.prepare(width: 300)
        var list = DrawingList<ControlAction>(width: 300, height: 1000)
        m.draw(in: Rect(0, 0, 300, m.contentHeight), into: &list)
        let hit = try #require(
            list.hits.first { $0.value == "collab.comments.thread.t.reaction.👍" })
        #expect(
            hit.accessibilityRole == .button && hit.accessibilityPressed == true
                && hit.accessibilityChecked == nil)
        #expect(hit.accessibilityLabel == "React 👍, 3")
    }
    @Test func reductionChangesAfterTheDeadlineDoNotRestartCompletedPresence() {
        var m = model()
        m.prepare(width: 300)
        m.advance(at: 1, visible: true, reducedMotion: false)
        var next = m.threads
        next[0].messages.append(.init(id: "new", author: "Alex", text: "New reply"))
        m.synchronizeThreads(next, at: 1)
        m.prepare(width: 300)
        m.advance(at: 2, visible: true, reducedMotion: true)
        #expect(!m.isAnimating && m.nextDeadline == nil)
        m.synchronizeThreads([thread()], at: 3)
        m.prepare(width: 300)
        m.advance(at: 4, visible: true, reducedMotion: false)
        m.prepare(width: 300)
        #expect(!m.isAnimating && m.nextDeadline == nil)
    }
    @Test func wrappedHeaderMetadataEndsBeforeTheMessageBody() throws {
        var m = Model(
            doc: [],
            defaultThreads: [
                .init(
                    id: "t",
                    messages: [
                        .init(
                            id: "m", author: "A long author name", text: "Body",
                            time: "35 minutes ago")
                    ])
            ], me: "You")
        m.prepare(width: 190)
        let message = try #require(
            m.layout(in: Rect(0, 0, 190, m.contentHeight))?.threads.first?.messages.first)
        #expect(message.header.height == 36 && message.body.y >= message.header.y + 36)
    }
    @Test func staleAndNonfiniteClocksCannotChangeOwnedData() {
        var m = model()
        m.advance(at: 100, visible: true, reducedMotion: false)
        let before = m.threads, old = m.react(thread: "t", emoji: "👍", at: 1),
            nan = m.resolve(thread: "t", resolved: true, at: .nan)
        #expect(!old && !nan && m.threads == before && m.lastTime == 100)
    }
    @Test func explicitTimeWinsAndISOParsingHappensAtTheValueBoundary() {
        let iso = Model.Message(
            id: "a", author: "A", text: "X", createdAtISO: "2026-11-08T12:00:00Z")
        #expect(iso.createdAt != nil)
        #expect(
            Model.time(
                .init(id: "a", author: "A", text: "X", time: "2 h", createdAt: 0), reference: 1000)
                == "2 h")
        #expect(
            Model.time(.init(id: "a", author: "A", text: "X", createdAt: 0), reference: 86400000)
                == "yesterday")
        #expect(
            Model.time(.init(id: "a", author: "A", text: "X", createdAt: 1000), reference: 1000)
                == "now")
    }
}
