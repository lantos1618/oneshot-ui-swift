import Foundation
import Testing
@testable import OneShotUI

struct VoiceInputTests {
    @Test func suppliedWordsAndSingleNormalizedResult() {
        var voice = UIVoiceInput(transcript: "  Move\n the meeting   to three ")
        voice.advance(at: 0)
        let began = voice.toggle(at: 0)
        #expect(began && voice.listening)
        voice.advance(at: 0.379)
        #expect(voice.heard.isEmpty)
        voice.advance(at: 0.38)
        #expect(voice.heard == "Move")
        voice.advance(at: 0.76)
        #expect(voice.heard == "Move the")
        let stopped = voice.toggle(at: 0.8)
        #expect(stopped && voice.final == "Move the meeting to three")
        let effects = voice.takeEffects()
        #expect(
            effects == [.listening(true), .result("Move the meeting to three"), .listening(false)])
        voice.advance(at: 2)
        let later = voice.takeEffects()
        #expect(later.isEmpty && !voice.isAnimating && voice.nextDeadline == nil)
    }
    @Test func controlledProposalDoesNotPretendHostAccepted() {
        var voice = UIVoiceInput(transcript: "hello", listening: false)
        voice.advance(at: 0)
        _ = voice.toggle(at: 0.1)
        let proposedStart = voice.takeEffects()
        #expect(!voice.listening && proposedStart == [.listening(true)])
        voice.synchronize(listening: true, at: 0.2)
        #expect(voice.listening)
        _ = voice.toggle(at: 0.3)
        #expect(voice.listening && voice.final == nil)
        let proposedStop = voice.takeEffects()
        #expect(proposedStop == [.listening(false)])
        voice.synchronize(transcript: " hello\n world ", listening: false, at: 0.4)
        let result = voice.takeEffects()
        #expect(voice.final == "hello world" && result == [.result("hello world")])
        voice.synchronize(listening: false, at: 0.5)
        let repeated = voice.takeEffects()
        #expect(repeated.isEmpty)
    }
    @Test func exactBarsVisibilityAndFiniteSettle() {
        var voice = UIVoiceInput(transcript: "three")
        voice.advance(at: 0)
        _ = voice.toggle(at: 0)
        voice.advance(at: 0.2)
        let bars = voice.bars(in: Rect(0, 0, 240, 32))
        #expect(bars.count == 28 && bars[0].width == 3 && bars[1].x - bars[0].x == 7)
        #expect(UIVoiceInput.peaks[0] == 6.0 / 32 && UIVoiceInput.peaks[3] == 27.0 / 32)
        voice.advance(at: 0.3, visible: false)
        #expect(!voice.isAnimating)
        voice.advance(at: 1, visible: true)
        _ = voice.toggle(at: 1)
        #expect(voice.finalOpacity == 0.4 && voice.finalBlur == 2)
        voice.advance(at: 1.35)
        #expect(voice.finalProgress == 1 && !voice.isAnimating)
        voice.unmount(at: 2)
        let accepted = voice.toggle(at: 3)
        #expect(!accepted && voice.nextDeadline == nil)
    }
    @Test func copyDoesNotShareListeningOrEffects() {
        var a = UIVoiceInput(transcript: "Move the meeting")
        a.advance(at: 0)
        var b = a
        _ = b.toggle(at: 0.1)
        b.advance(at: 0.5)
        #expect(!a.listening && a.heard.isEmpty && b.heard == "Move")
        let ae = a.takeEffects(), be = b.takeEffects()
        #expect(ae.isEmpty && be == [.listening(true)])
    }
    @Test func offscreenWordsKeepFiniteDeadlinesAndPresentationSettles() {
        var voice = UIVoiceInput(transcript: "one two three", listening: true)
        voice.advance(at: 100, visible: false, reducedMotion: true)
        #expect(voice.heard == "one two three" && voice.nextDeadline == nil && !voice.isAnimating)
        voice.advance(at: 102, visible: false, reducedMotion: true)
        #expect(voice.heard == "one two three" && voice.nextDeadline == nil && !voice.isAnimating)
        voice.synchronize(listening: false, at: 103)
        voice.advance(at: 104, visible: true, reducedMotion: false)
        #expect(voice.finalProgress == 1 && !voice.isAnimating && voice.nextDeadline == nil)
    }
}
