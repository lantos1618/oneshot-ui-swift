import Foundation
import Testing
@testable import OneShotUI

struct AssistantChatTests {
    @Test func exactFixturesAndDefaultMRRTurn() {
        let chat = UIAssistantChat()
        #expect(
            chat.turns.count == 1 && chat.turns[0].phase == .done
                && chat.turns[0].script.part == .chart)
        #expect(UIAssistantChat.demoMRR.count == 11 && UIAssistantChat.demoMRR.last == 41300)
        #expect(UIAssistantChat.demoCustomers[2].values["status"] == .text("Trial"))
        #expect(
            UIAssistantChat.demoResponse("summary").versions.count == 2
                && UIAssistantChat.demoResponse("draft").part == .approval)
        #expect(UIAssistantChat.demoResponse("blockers").part == .checklist)
    }
    @Test func phasesStopRetryAndStaleCopy() {
        var chat = UIAssistantChat(defaultTurns: [])
        chat.advance(at: 0)
        let accepted = chat.submit("Summarise this week", at: 0)
        #expect(accepted && chat.busy && chat.turns[0].phase == .dots)
        chat.advance(at: 0.65)
        #expect(chat.turns[0].phase == .tool)
        chat.advance(at: 1.65)
        #expect(chat.turns[0].phase == .stream && chat.turns[0].shown == "This")
        chat.advance(at: 1.75)
        let stopped = chat.stop(at: 1.75)
        #expect(stopped && chat.turns[0].stopped && chat.turns[0].text.hasPrefix("This week:"))
        let id = chat.turns[0].id
        let retried = chat.restream(id, at: 2)
        #expect(retried && chat.turns[0].version == 1)
        chat.advance(at: 4)
        #expect(chat.turns[0].phase == .done && !chat.turns[0].stopped)
        let copied = chat.copy(id, at: 4)
        #expect(copied)
        let effects = chat.takeEffects(),
            request = effects.compactMap {
                if case .clipboardWrite(let r) = $0 { return r }
                return nil
            }.first!
        let stale = chat.completeCopy(generation: request.generation + 1, success: true, at: 4.1)
        #expect(!stale && chat.copyFeedback.isEmpty)
        let ack = chat.completeCopy(generation: request.generation, success: true, at: 4.2)
        #expect(ack && chat.copyFeedback[id] == true)
        chat.advance(at: 5.7)
        #expect(chat.copyFeedback.isEmpty)
    }
    @Test func commandFilteringKeepsArgumentsAndVersionCycles() {
        var chat = UIAssistantChat(defaultTurns: [])
        chat.updateText("/CH Q4")
        #expect(chat.matches.map(\.cmd) == ["/chart"])
        let chose = chat.chooseCommand(0, at: 0)
        #expect(chose && chat.turns[0].question == "Chart MRR this year Q4")
        chat.advance(at: 100)
        let stop = chat.stop(at: 100)
        #expect(!stop && !chat.busy)
        let rated = chat.rate(chat.turns[0].id, rating: 1)
        #expect(rated && chat.turns[0].rating == 1)
        _ = chat.rate(chat.turns[0].id, rating: 1)
        #expect(chat.turns[0].rating == 0)
        chat.unmount(at: 101)
        let after = chat.submit("anything", at: 102)
        #expect(!after && chat.nextDeadline == nil)
    }
    @Test func valueCopyAndRichInteractivity() {
        var a = UIAssistantChat()
        var b = a
        _ = b.submit("Top customers table", at: 0)
        #expect(a.turns.count == 1 && b.turns.count == 2)
        let ae = a.takeEffects()
        #expect(ae.isEmpty)
        var rich = UIAssistantChatRichContent()
        rich.prepare(turns: b.turns, width: 500, at: 0, visible: true, reducedMotion: false)
        _ = rich.toggle(0, turn: 1)
        _ = rich.toggle(1, turn: 1)
        _ = rich.toggle(2, turn: 1)
        #expect(rich.checks[1]?.count == 3 && rich.isAnimating)
        _ = rich.approval("edit", turn: 1)
        rich.updateDraft("A changed draft", turn: 1)
        _ = rich.approval("send", turn: 1)
        rich.prepare(turns: b.turns, width: 500, at: 0.9, visible: true, reducedMotion: false)
        #expect(rich.approvals[1]?.body == "A changed draft" && rich.approvals[1]?.phase == "sent")
        rich.prepare(turns: b.turns, width: 500, at: 2, visible: false, reducedMotion: false)
        #expect(!rich.isAnimating && rich.nextDeadline == nil)
    }
    @Test func hiddenAndReducedPlaybackNeverLeavesPastDeadline() {
        var chat = UIAssistantChat(defaultTurns: [])
        chat.advance(at: 100, visible: false, reducedMotion: true)
        _ = chat.submit("summary", at: 100)
        chat.advance(at: 110, visible: false, reducedMotion: true)
        #expect(chat.nextDeadline == nil && !chat.isAnimating && chat.turns[0].phase == .done)
        chat.advance(at: 111, visible: true, reducedMotion: false)
        #expect(!chat.isAnimating && chat.presentation(chat.turns[0].id).partOpacity == 1)
        chat.updateText("/chart")
        chat.setPopup(false)
        chat.updateText("/chart")
        #expect(!chat.popup)
    }
}
