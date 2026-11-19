import Foundation
import Testing
@testable import OneShotUI

@Suite("Native model comparison") struct ModelComparisonTests {
    private func prepared(
        _ m: UIModelComparison = UIModelComparisonFixtures.model(), width: Double = 1024,
        reduced: Bool = false
    ) -> UIModelComparison {
        var m = m
        let height = m.measure(width: width, viewportWidth: width)
        m.prepare(
            in: Rect(0, 0, width, height), viewport: Rect(0, 0, width, 1600), at: 0,
            reducedMotion: reduced)
        return m
    }
    private func vote(_ effects: [UIModelComparison.Effect]) throws -> UIModelComparison.VoteRequest
    {
        try #require(
            effects.compactMap {
                if case .vote(let q) = $0 { return q }
                return nil
            }.last)
    }
    @Test func exactFixtureDataAndThreeDistinctPlaybackTimings() {
        let models = UIModelComparisonFixtures.models
        #expect(models.map(\.name) == ["Fast", "Balanced", "Deep"])
        #expect(models.map(\.tier) == ["Speed tier", "Default tier", "Reasoning tier"])
        #expect(models.map(\.firstToken) == [0.2, 0.5, 1.4])
        #expect(models.map(\.speed) == [22, 12, 7])
        #expect(models.map(\.tps) == [210, 96, 44])
        #expect(models.map(\.cost) == ["$0.0004", "$0.002", "$0.011"])
        #expect(models.map(\.colorToken) == ["var(--c4)", "var(--accent)", "var(--c3)"])
        #expect(
            UIModelComparisonFixtures.prompt
                == "Summarise why our yearly plan should be 20% cheaper, in two sentences.")
        #expect(
            models[0].text
                == "A 20% yearly discount matches what most SaaS companies offer. It is worth it because yearly customers churn much less, so you earn the discount back quickly."
        )
        #expect(
            models[1].text
                == "Twenty percent off yearly is the market norm, so it won’t look unusual. Because annual customers churn about 3× less and your yearly users stay ~31 months, the discount pays for itself within the first quarter."
        )
        #expect(
            models[2].text
                == "Price the yearly plan at €19/month (20% off). It aligns with the median benchmark, and with annual churn 3.4× lower and a 31-month average lifetime in your data, expected revenue per customer rises roughly 40% despite the discount."
        )
    }
    @Test func automaticRunWaitsForThirtyPercentAndRunsOnlyOnce() {
        var m = UIModelComparisonFixtures.model()
        let h = m.measure(width: 900)
        m.prepare(in: Rect(0, 0, 900, h), viewport: Rect(0, 0, 900, h * 0.29), at: 0)
        #expect(m.generation == 0)
        #expect(!m.seen)
        m.prepare(in: Rect(0, 0, 900, h), viewport: Rect(0, 0, 900, h * 0.31), at: 1)
        #expect(m.generation == 1)
        #expect(m.ranAutomatically)
        #expect(m.streams.allSatisfy { $0.phase == .thinking })
        m.prepare(in: Rect(0, 2000, 900, h), viewport: Rect(0, 0, 900, 1000), at: 2)
        m.prepare(in: Rect(0, 0, 900, h), viewport: Rect(0, 0, 900, 1000), at: 3)
        #expect(m.generation == 1)
    }
    @Test func concurrentStreamsRevealFirstWordAtLatencyAndCompleteAfterLastWordDelay() {
        var m = prepared()
        #expect(m.streams.allSatisfy { $0.phase == .thinking })
        m.advance(at: 0.199)
        #expect(m.streams[0].words == 0)
        m.advance(at: 0.2)
        #expect(m.streams[0].text == "A")
        #expect(m.streams[0].phase == .streaming)
        #expect(m.streams[1].phase == .thinking)
        m.advance(at: 0.5)
        #expect(m.streams[1].text == "Twenty")
        #expect(m.streams[0].words == 7)
        m.advance(at: 1.4)
        #expect(m.streams[2].text == "Price")
        #expect(m.streams[1].words == 11)
        let count = UIModelComparisonFixtures.models[0].text.components(separatedBy: " ").count,
            lastWord = 0.2 + Double(count - 1) / 22, done = 0.2 + Double(count) / 22
        m.advance(at: lastWord)
        #expect(m.streams[0].words == count)
        #expect(m.streams[0].phase == .streaming)
        m.advance(at: done)
        #expect(m.streams[0].phase == .done)
        #expect(m.streams[0].text == m.models[0].text)
        #expect(m.streams[2].phase == .streaming)
        m.advance(at: 100)
        #expect(m.streams.allSatisfy { $0.phase == .done })
        #expect(m.nextDeadline == nil)
        #expect(!m.isAnimating)
    }
    @Test func playbackContinuesOffscreenWhileDecorativeMotionStops() {
        var m = prepared()
        m.advance(at: 0.3, visible: false)
        #expect(m.streams[0].words > 0)
        #expect(!m.isAnimating)
        #expect(m.nextDeadline != nil)
        m.advance(at: 20, visible: false)
        #expect(m.streams.allSatisfy { $0.phase == .done })
        #expect(m.nextDeadline == nil)
    }
    @Test func replaySupersedesStreamsButDoesNotCancelSourcePendingVote() throws {
        var m = prepared()
        let marked = m.vote(for: 1, at: 0.1)
        #expect(marked)
        let q = try vote(m.takeEffects())
        m.advance(at: 0.8)
        let replayed = m.run(at: 0.8)
        #expect(replayed)
        #expect(m.generation == 2)
        #expect(m.winner == nil)
        #expect(m.streams.allSatisfy { $0.phase == .thinking })
        #expect(m.pendingVote == q)
        let ack = m.completeVote(generation: q.generation, result: .recorded, at: 0.9)
        #expect(ack)
        #expect(
            m.takeEffects().contains(
                .toast(
                    .init(
                        title: "Vote recorded", description: "Balanced wins this round",
                        success: true))))
    }
    @Test func latestVoteWinsAndFalseOrUndefinedIsSilentWhileFailureKeepsOptimisticWinner() throws {
        var m = prepared()
        let first = m.vote(for: 0, at: 0)
        #expect(first)
        let old = try vote(m.takeEffects())
        let second = m.vote(for: 2, at: 0.1)
        #expect(second)
        let effects = m.takeEffects(), q = try vote(effects)
        #expect(effects.contains(.cancelVote(old.generation)))
        let stale = m.completeVote(generation: old.generation, result: .recorded, at: 0.2)
        #expect(!stale)
        #expect(m.takeEffects().isEmpty)
        let fail = m.completeVote(generation: q.generation, result: .failed, at: 0.3)
        #expect(fail)
        #expect(m.winner == 2)
        #expect(
            m.takeEffects().contains(
                .toast(
                    .init(
                        title: "Vote not recorded", description: "The app reported a problem.",
                        success: false))))
        let third = m.vote(for: 1, at: 0.4)
        #expect(third)
        let silent = try vote(m.takeEffects())
        let unconfirmed = m.completeVote(
            generation: silent.generation, result: .unconfirmed, at: 0.5)
        #expect(unconfirmed)
        #expect(m.takeEffects().isEmpty)
        #expect(m.winner == 1)
    }
    @Test func noVoteProviderStillSelectsWinnerWithoutClaimingPersistence() {
        var m = prepared(.init(prompt: "Q", models: UIModelComparisonFixtures.models))
        let selected = m.vote(for: 1, at: 0)
        #expect(selected)
        #expect(m.winner == 1)
        #expect(m.pendingVote == nil)
        #expect(m.takeEffects().isEmpty)
    }
    @Test func cancellationAndDisposalInvalidateLateVoteAcknowledgements() throws {
        var m = prepared()
        let first = m.vote(for: 0, at: 0)
        #expect(first)
        let q = try vote(m.takeEffects())
        m.cancelVote(at: 0.1)
        #expect(m.takeEffects().contains(.cancelVote(q.generation)))
        let ack = m.completeVote(generation: q.generation, result: .recorded, at: 0.2)
        #expect(!ack)
        let next = m.vote(for: 1, at: 0.3)
        #expect(next)
        let q2 = try vote(m.takeEffects())
        m.unmount(at: 0.4)
        #expect(m.takeEffects().contains(.cancelVote(q2.generation)))
        let late = m.completeVote(generation: q2.generation, result: .recorded, at: 1)
        #expect(!late)
        #expect(m.nextDeadline == nil)
    }
    @Test func reducedMotionCompletesAllWordsImmediatelyAndKeepsExactData() {
        let m = prepared(reduced: true)
        #expect(m.streams.map(\.text) == m.models.map(\.text))
        #expect(m.streams.allSatisfy { $0.phase == .done })
        #expect(!m.isAnimating)
        #expect(m.nextDeadline == nil)
    }
    @Test func fullAnswerReservationKeepsFramesStableAndGlobalBreakpointControlsStacking() throws {
        var m = prepared()
        let before = try #require(m.layout)
        m.advance(at: 1.6)
        #expect(m.layout == before)
        m.advance(at: 100)
        #expect(m.layout == before)
        let h = m.measure(width: 700, viewportWidth: 1280)
        m.prepare(in: Rect(10, 20, 700, h), viewport: Rect(0, 0, 1280, 1000), at: 101)
        let wide = try #require(m.layout)
        #expect(!wide.stacked)
        #expect(wide.columns[0].bounds.y == wide.columns[2].bounds.y)
        let narrow = prepared(width: 390)
        #expect(narrow.layout?.stacked == true)
        let c = try #require(narrow.layout?.columns)
        #expect(c[1].bounds.y >= c[0].bounds.y + c[0].bounds.height)
        #expect(narrow.layout?.run.width == 366)
    }
    @Test func keyboardRespectsNativeEditingAndFocusIsOnlyAcknowledgedByHost() {
        var m = prepared()
        let wanted = m.prepareFocus(id: "ai.comparison.vote.1", at: 0)
        #expect(wanted)
        #expect(m.focusedID == nil)
        #expect(m.takeEffects().contains(.focus(id: "ai.comparison.vote.1")))
        m.focus("ai.comparison.vote.1", at: 0)
        #expect(m.focusedID == "ai.comparison.vote.1")
        let blocked = m.key("Enter", focused: "ai.comparison.vote.1", at: 0, isComposing: true)
        #expect(!blocked)
        let editing = m.key(" ", focused: "ai.comparison.vote.1", at: 0, isEditing: true)
        #expect(!editing)
        let chosen = m.key(" ", focused: "ai.comparison.vote.1", at: 0)
        #expect(chosen)
        #expect(m.winner == 1)
        let scroll = m.scroll(by: 80, horizontal: 9, at: 0)
        #expect(!scroll.handled)
        #expect(scroll.remainderVertical == 80)
        #expect(scroll.remainderHorizontal == 9)
    }
    @Test func drawIsPureBalancedAndExposesPressedVotesWithReservedAnswerSemantics() throws {
        for width in [390.0, 1280] {
            var m = prepared(width: width)
            let selected = m.vote(for: 1, at: 0.1)
            #expect(selected)
            var a = DrawingList<ControlAction>(width: width, height: 1600), b = a
            m.draw(into: &a)
            m.draw(into: &b)
            let first = try canonicalTestJSON(a), second = try canonicalTestJSON(b)
            #expect(first == second)
            #expect(UIDrawingLayer.inspect(a.commands) != nil)
            #expect(a.hits.filter { $0.value.hasPrefix("ai.comparison.vote.") }.count == 3)
            #expect(
                a.hits.first { $0.value == "ai.comparison.vote.1" }?.accessibilityPressed == true)
            #expect(
                a.hits.filter { $0.accessibilityRole == .staticText }.allSatisfy {
                    $0.accessibilityOnly == true
                })
        }
    }
    @Test func malformedGeometryCannotPartiallyPrepareOrIndexUnmeasuredRows() {
        var m = UIModelComparisonFixtures.model()
        m.prepare(in: Rect(0, 0, 16385, 300), viewport: Rect(0, 0, 1000, 1000), at: 0)
        #expect(m.layout == nil)
        m.prepare(
            in: Rect(0, 0, 900, 300), viewport: Rect(0, 0, 1000, 1000), viewportWidth: .nan, at: 0)
        #expect(m.layout == nil)
        #expect(m.generation == 0)
    }
    @Test func invalidAndStaleClocksCannotAlterState() {
        var m = prepared()
        m.advance(at: 1)
        let revision = m.revision, streams = m.streams
        m.advance(at: .nan)
        let stale = m.run(at: 0)
        #expect(!stale)
        let bad = m.vote(for: 5, at: 2)
        #expect(!bad)
        #expect(m.revision == revision)
        #expect(m.streams == streams)
    }
}
