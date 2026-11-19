import Testing
import Foundation
import OneShotUI

struct GhostSuggestedTests {
    @Test func ghostMatchesFirstLongerPrefixAndAcceptsTheActualSuggestionCaseAndWhitespace() {
        var input = UIGhostTextInput(
            value: "thanks",
            suggestions: ["Thanks for the quick turnaround!", "Thanks, I’ll look today."])
        #expect(
            input.completion == "Thanks for the quick turnaround!"
                && input.rest == " for the quick turnaround!")
        let accepted = input.accept(at: 0)
        #expect(
            accepted == "Thanks for the quick turnaround!" && input.value == accepted
                && !input.suggestionAvailable)
        #expect(input.scale() == 1.02 && input.isAnimating)
        input.advance(at: 2)
        #expect(!input.isAnimating)
        _ = input.update("", at: 3)
        #expect(input.completion == nil)
        _ = input.update("Thanks for the quick turnaround!", at: 4)
        #expect(input.completion == nil)
    }
    @Test func ghostEmptySuggestionArrayOverridesProviderAndMarkedTextCannotBeAccepted() {
        var input = UIGhostTextInput(value: "A", suggestions: [], suggest: { _ in " suffix" })
        #expect(input.completion == nil)
        input.configure(suggestions: nil, suggest: { _ in " suffix" }, at: 0)
        #expect(input.completion == "A suffix")
        _ = input.update("あ", isComposing: true, at: 1)
        let blocked = input.accept(at: 1)
        #expect(blocked == nil && input.rest == nil)
        _ = input.update("あ", isComposing: false, at: 2)
        let accepted = input.accept(at: 2, reducedMotion: true)
        #expect(accepted == "あ suffix" && !input.isAnimating)
        var decomposed = UIGhostTextInput(value: "é", suggestions: ["e\u{301} suffix"])
        #expect(decomposed.completion == nil)
        _ = decomposed.update("e\u{301}", at: 0)
        #expect(decomposed.rest == " suffix")
        _ = decomposed.update("🙂", at: 0)
        decomposed.configure(suggestions: ["🙂 hello"], at: 0)
        #expect(decomposed.rest == " hello")
    }
    @Test func ghostAnnouncementsDebounceAndCancelStaleCompletionsWithoutAnimatingOffscreen() {
        var input = UIGhostTextInput(value: "T", suggestions: ["Thanks!"])
        input.advance(at: 0)
        #expect(input.announcementDeadline == 0.6 && input.announcement.isEmpty)
        _ = input.update("Th", at: 0.2)
        #expect(input.announcementDeadline == 0.6)
        _ = input.update("Z", at: 0.4)
        input.advance(at: 1)
        #expect(input.announcement.isEmpty && input.announcementDeadline == nil)
        _ = input.update("T", at: 2)
        input.advance(at: 2.6)
        #expect(input.announcement == "Suggestion: Thanks!. Press Tab to accept.")
        _ = input.accept(at: 3)
        input.advance(at: 3.1, visible: false)
        #expect(!input.isAnimating)
    }
    @Test func ghostDrawingUsesRealEditorModeAndClickableAccessibleHint() {
        let input = UIGhostTextInput(
            value: "Thanks", suggestions: ["Thanks for the quick turnaround!"])
        var list = DrawingList<ControlAction>(width: 320, height: 100)
        input.draw(in: Rect(0, 0, 320, 66), into: &list)
        #expect(
            list.hits.first?.value == "ghost.text.input"
                && list.hits.first?.accessibilityHidden == true)
        #expect(list.hits.last?.value == "ghost.text.accept")
        #expect(
            list.hits.last?.accessibilityLabel
                == "Accept suggestion: Thanks for the quick turnaround!")
    }
    @Test func wordDiffMatchesPinnedReferenceTiePreferenceCaseFoldingAndShortIslands() {
        #expect(
            UISuggestedEdit.wordDiff("alpha beta", "beta alpha") == [
                .init(.added, "beta "), .init(.equal, "alpha"), .init(.removed, "beta"),
            ])
        #expect(
            UISuggestedEdit.wordDiff("old and stale", "new and fresh") == [
                .init(.removed, "old and stale"), .init(.added, "new and fresh"),
            ])
        #expect(
            UISuggestedEdit.wordDiff("HELLO world!", "hello world!") == [
                .init(.equal, "hello world!")
            ])
        #expect(
            UISuggestedEdit.wordDiff("Keep sentence. Old end!", "Keep sentence. New ending!") == [
                .init(.equal, "Keep sentence. "), .init(.removed, "Old end"),
                .init(.added, "New ending"), .init(.equal, "!"),
            ])
        #expect(
            UISuggestedEdit.wordDiff("red cat", "blue dog", maxCells: 0) == [
                .init(.removed, "red cat"), .init(.added, "blue dog"),
            ])
        #expect(UISuggestedEdit.wordDiff("\u{FEFF}Hello", "hello") == [.init(.equal, "hello")])
    }
    @Test func rewriteRequestLifecycleRejectsStaleOutcomesAndSupportsFailureRetryAcceptAndUndo() {
        var edit = UISuggestedEdit(before: "Old words.", supportsRequest: true)
        let first = edit.beginRequest(at: 0)!
        let failed = edit.resolve(first, outcome: .failure, at: 1)
        #expect(failed && edit.phase == .failed)
        let second = edit.beginRequest(at: 2)!
        let stale = edit.resolve(first, outcome: .success("Stale"), at: 3)
        let resolved = edit.resolve(second, outcome: .success("New words."), at: 3)
        #expect(!stale && resolved && edit.phase == .review)
        let accepted = edit.decide(accept: true, at: 4)
        #expect(accepted == .accepted && edit.phase == .applied)
        let undo = edit.undo(at: 5)
        #expect(undo && edit.phase == .review && edit.after == "New words.")
        let rejected = edit.decide(accept: false, at: 6)
        #expect(rejected == .rejected && edit.phase == .idle)
        let third = edit.beginRequest(at: 7)!
        edit.reset(at: 8)
        let afterReset = edit.resolve(third, outcome: .success("Late"), at: 9)
        #expect(!afterReset && edit.phase == .idle && edit.after == nil)
        var other = UISuggestedEdit(before: "Old words.", supportsRequest: true)
        _ = other.beginRequest(at: 0)
        let wrongInstance = other.resolve(first, outcome: .success("Wrong instance"), at: 1)
        #expect(!wrongInstance)
    }
    @Test func providedAfterRejectRemainsInReviewAndEmptyRewriteIsARealResult() {
        var given = UISuggestedEdit(before: "Remove me", after: "")
        #expect(given.phase == .review && given.after == "")
        let rejected = given.decide(accept: false, at: 0)
        #expect(rejected == .rejected && given.phase == .review)
        let accepted = given.decide(accept: true, at: 1)
        #expect(accepted == .accepted && given.phase == .applied)
        let ignored = given.beginRequest(at: 2)
        #expect(ignored == nil)
    }
    @Test func rewriteMotionPausesOffscreenAndReducedMotionSettlesEveryFiniteEffect() {
        var edit = UISuggestedEdit(before: "Old sentence.", after: "New sentence.")
        edit.advance(at: 0, visible: true)
        #expect(edit.changeOpacity(0) == 0 && edit.isAnimating)
        edit.advance(at: 0.1, visible: true)
        let partial = edit.changeOpacity(0)
        edit.advance(at: 1, visible: false)
        edit.advance(at: 100, visible: true)
        #expect(edit.changeOpacity(0) == partial)
        edit.advance(at: 101, visible: true)
        #expect(edit.changeOpacity(0) == 1 && !edit.isAnimating)
        _ = edit.decide(accept: true, at: 102)
        edit.advance(at: 102, visible: true, reducedMotion: true)
        #expect(edit.paragraphScale == 1 && !edit.isAnimating)
    }
    @Test func rewriteLayoutReservesTallestStateAndFullDiffTextHasAccessibleActionButtons() {
        var edit = UISuggestedEdit(
            before: "🙂 Old words with more detail and a longer sentence.", after: "🙂 New sentence.")
        edit.prepare(width: 224)
        let maximum = edit.maximumHeight(width: 224)
        var list = DrawingList<ControlAction>(width: 224, height: 500)
        edit.advance(at: 0, visible: true, reducedMotion: true)
        edit.draw(in: Rect(0, 0, 224, 500), into: &list)
        #expect(list.hits.contains { $0.value == "suggested.edit.accept" })
        #expect(list.hits.contains { $0.value == "suggested.edit.reject" })
        #expect(list.hits.first?.accessibilityLabel == edit.segments.map(\.text).joined())
        #expect(edit.layout(in: Rect(0, 0, 224, 0)).bounds.height <= maximum)
        _ = edit.decide(accept: true, at: 1)
        #expect(edit.layout(in: Rect(0, 0, 224, 0)).bounds.height <= maximum)
        var applied = DrawingList<ControlAction>(width: 224, height: 500)
        edit.draw(in: Rect(0, 0, 224, 500), into: &applied)
        #expect(applied.hits.contains { $0.value == "suggested.edit.undo" })
    }
    @Test func ghostCompositionClearsPublishedAnnouncementsAndReturningSuggestionAnnouncesAgain() {
        var input = UIGhostTextInput(value: "T", suggestions: ["Thanks!"])
        input.advance(at: 0)
        input.advance(at: 0.6)
        let message = input.announcement
        #expect(!message.isEmpty)
        _ = input.update("T", isComposing: true, at: 1)
        #expect(input.announcement.isEmpty && input.announcementDeadline == nil)
        _ = input.update("T", isComposing: false, at: 2)
        input.advance(at: 2.6)
        #expect(input.announcement == message)
        input.cancelAnnouncements()
        #expect(input.announcement.isEmpty && input.announcementDeadline == nil)
    }
    @Test func ghostLongSuffixUsesClippedTextWithoutFabricatingAnEllipsis() {
        let input = UIGhostTextInput(value: "T", suggestions: ["Thanks for the quick turnaround!"])
        var list = DrawingList<ControlAction>(width: 100, height: 100)
        input.draw(in: Rect(0, 0, 100, 66), into: &list)
        #expect(
            list.commands.contains { command in
                if case .styledText(_, let runs, _, _) = command {
                    return runs.map(\.text).joined() == input.rest
                }
                return false
            })
        #expect(
            !list.commands.contains { command in
                if case .text(_, let text, _, _, _) = command { return text == input.rest }
                return false
            })
    }
    @Test func cancelledRequestsAllowReopeningAndRejectTheCancelledOutcome() {
        var edit = UISuggestedEdit(before: "Old words.", supportsRequest: true)
        let cancelled = edit.beginRequest(at: 0)!
        edit.cancelRequests()
        #expect(edit.phase == .idle && !edit.isAnimating)
        let replacement = edit.beginRequest(at: 1)!
        let stale = edit.resolve(cancelled, outcome: .success("Cancelled"), at: 2)
        let resolved = edit.resolve(replacement, outcome: .success("Replacement"), at: 2)
        #expect(!stale && resolved)
        edit.reset(at: 1)
        #expect(edit.phase == .review && edit.after == "Replacement")
        edit.reset(at: 3)
        #expect(edit.phase == .idle && edit.after == nil)
    }
    @Test func reducedMotionSettlesFiniteEffectsWithoutReplayingWhenDisabled() {
        var edit = UISuggestedEdit(before: "Old sentence.", after: "New sentence.")
        edit.advance(at: 0, visible: true, reducedMotion: true)
        edit.advance(at: 0.01, visible: true, reducedMotion: false)
        #expect(edit.changeOpacity(0) == 1 && edit.changeOpacity(1) == 1 && !edit.isAnimating)
        _ = edit.decide(accept: true, at: 1)
        edit.advance(at: 1, visible: true, reducedMotion: true)
        edit.advance(at: 1.01, visible: true, reducedMotion: false)
        #expect(edit.paragraphScale == 1 && !edit.isAnimating)
    }

    @Test func hiddenGhostAnnouncementsDoNotKeepExpiredLogicalWakes() {
        var input = UIGhostTextInput(value: "T", suggestions: ["Thanks!"])
        input.advance(at: 0)
        input.advance(at: 1, visible: false)
        #expect(input.announcementDeadline == nil && input.announcement.isEmpty)
        input.advance(at: 10, visible: false)
        #expect(input.announcementDeadline == nil)
        input.advance(at: 20, visible: true)
        #expect(input.announcementDeadline == 20.6 && input.announcement.isEmpty)
        input.advance(at: 20.6, visible: true)
        #expect(input.announcement == "Suggestion: Thanks!. Press Tab to accept.")
    }

}
