import Testing
@testable import OneShotUI

struct CompactAudioTests {
    private func request(_ effects: [UIAudioTrack.Effect]) -> UIAudioTrack.Request? {
        effects.compactMap {
            if case .request(let value) = $0 { return value }
            return nil
        }.last
    }
    @Test func playbackRequiresRealAcknowledgmentAndRejectsLateSeekAndReleasedResource() throws {
        var track = UIAudioTrack(source: "fixture.wav", duration: 24)
        let playing = track.toggle(at: 1)
        #expect(playing && !track.snapshot.playing && !track.snapshot.ready)
        let play = try #require(request(track.takeEffects()))
        let seekSent = track.send(.seek(12), at: 2)
        #expect(seekSent)
        let seek = try #require(request(track.takeEffects()))
        let stale = track.acknowledge(
            play, snapshot: .init(ready: true, playing: true, duration: 24), at: 3)
        #expect(!stale)
        let accepted = track.acknowledge(
            seek, snapshot: .init(ready: true, playing: true, time: 12, duration: 24), at: 3)
        #expect(accepted && track.snapshot.time == 12)
        let copy = track
        let released = track.send(.release, at: 4)
        #expect(released)
        let late = track.acknowledge(
            seek, snapshot: .init(ready: true, playing: true, time: 13, duration: 24), at: 5)
        #expect(!late && !track.snapshot.ready && !track.snapshot.playing && copy.snapshot.playing)
    }
    @Test func voiceScrubPreservesVerticalTouchScrollAndCancelledMouseDragStopsSeeking() throws {
        var voice = UICompactAudioPlayer(
            source: "fixture.wav", duration: 24, style: .voice, peaks: [0.2, 0.8])
        voice.prepare(
            in: Rect(0, 0, 280, 46), viewport: Rect(0, 0, 400, 400), at: 0, reducedMotion: true)
        _ = voice.takeTrackEffects()
        let g = try #require(voice.layout), x = g.seek.x + g.seek.width / 2, y = g.seek.y + 10
        let touch = voice.pointerDown(x: x, y: y, touch: true, at: 1)
        #expect(touch)
        let vertical = voice.pointerMove(x: x + 2, y: y + 20, at: 2)
        #expect(!vertical && !voice.isCapturing)
        let verticalEffects = voice.takeTrackEffects()
        #expect(verticalEffects.isEmpty)
        let down = voice.pointerDown(x: x, y: y, at: 3)
        #expect(down && voice.isCapturing)
        let seek = try #require(request(voice.takeTrackEffects()))
        #expect(seek.operation == .seek(12))
        let cancelled = voice.pointerUp(x: x + 20, y: y, cancelled: true, at: 4)
        #expect(cancelled && !voice.isCapturing)
        let cancelEffects = voice.takeTrackEffects()
        #expect(cancelEffects.isEmpty)
        let moved = voice.pointerMove(x: x + 50, y: y, at: 5)
        #expect(!moved)
    }
    @Test func keyboardEndAvoidsImmediateEndedAndBackwardClockCannotChangeRate() throws {
        var voice = UICompactAudioPlayer(source: "fixture.wav", duration: 24, style: .voice)
        voice.prepare(
            in: Rect(0, 0, 280, 46), viewport: Rect(0, 0, 400, 400), at: 0, reducedMotion: true)
        _ = voice.takeTrackEffects()
        let end = voice.key("End", control: "seek", at: 2)
        #expect(end)
        let endEffects = voice.takeTrackEffects()
        #expect(request(endEffects)?.operation == .seek(23.9))
        let stale = voice.activate("speed", at: 1), staleEffects = voice.takeTrackEffects()
        #expect(!stale && staleEffects.isEmpty)
    }
    @Test func miniHasNoWaveformAnimationAndPartialViewportClipsEveryInteractiveRegion() throws {
        var mini = UICompactAudioPlayer(source: "fixture.wav", title: "Night Drive", duration: 24)
        let viewport = Rect(20, 0, 40, 30)
        mini.prepare(in: Rect(0, 0, 80, 50), viewport: viewport, at: 0)
        #expect(!mini.isAnimating && mini.nextDeadline == nil)
        var list = DrawingList<ControlAction>(width: 80, height: 50)
        mini.draw(id: "mini", into: &list)
        #expect(!list.hits.isEmpty)
        #expect(list.hits.allSatisfy { viewport.contains($0.rect) })
        let denied = mini.pointerDown(x: 10, y: 29, at: 1)
        #expect(!denied)
    }
}
