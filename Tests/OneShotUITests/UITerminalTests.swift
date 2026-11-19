import Foundation
import Testing
@testable import OneShotUI

struct UITerminalTests {
    @Test func authoredTypingWaitsAfterEveryUTF16UnitThenPausesAndStreamsOutput() throws {
        var model = UITerminal(
            lines: [.command("ab"), .output([.init("ok", .success)])], delaySamples: [0, 1])
        model.prepare(width: 300, at: 0)
        model.advance(at: 0, visibleFraction: 0.499)
        #expect(!model.seen && model.shown.isEmpty && model.nextDeadline == nil)
        model.advance(at: 1, visibleFraction: 0.5)
        #expect(
            model.seen && model.shown.first?.command == "a" && model.shown.first?.typing == true)
        #expect(abs(try #require(model.nextDeadline) - 1.028) < 0.000001)
        model.advance(at: 1.027)
        #expect(model.shown.first?.command == "a")
        model.advance(at: 1.028)
        #expect(model.shown.first?.command == "ab")
        model.advance(at: 1.445)
        #expect(model.shown.count == 1 && model.shown[0].typing)
        model.advance(at: 1.447)
        #expect(model.shown.count == 2 && !model.shown[0].typing && !model.done)
        #expect(model.outputOpacity(at: 1) < 0.01 && model.isAnimating)
        model.advance(at: 1.647)
        #expect(model.outputOpacity(at: 1) == 1 && !model.isAnimating)
        model.advance(at: 1.707)
        #expect(model.done && model.logText == "❯ ab\nok\n❯ ")
    }

    @Test func hiddenPlaybackContinuesButTheCursorClockPauses() {
        var model = UITerminal(
            lines: [.command("a"), .output([.init("done", .text)])], delaySamples: [0])
        model.prepare(width: 200, at: 0)
        model.advance(at: 0)
        model.advance(at: 0.1, visibleFraction: 0)
        let phase = model.cursorPhase
        model.advance(at: 0.2, visibleFraction: 0)
        #expect(model.cursorPhase == phase && model.shown[0].typing && !model.isAnimating)
        #expect(model.nextDeadline != nil)
        model.advance(at: 2, visibleFraction: 0)
        #expect(
            model.done && model.shown.count == 2 && model.nextDeadline == nil && !model.isAnimating)
        model.advance(at: 3, visibleFraction: 1)
        #expect(model.done && model.nextDeadline != nil)
        model.advance(at: 3.51)
        #expect(!model.cursorVisible && !model.isAnimating)
    }

    @Test func replayRejectsStaleGenerationsAndInvalidTimesWithoutAdvancing() throws {
        var model = UITerminal(lines: [.command("abc")], delaySamples: [0])
        model.prepare(width: 200, at: 0)
        model.advance(at: 0)
        let old = model.generation, replayed = model.replay(at: 0.01)
        let fresh = try #require(replayed)
        model.advance(at: 100, generation: old)
        #expect(
            model.lastTime == 0.01 && model.generation == fresh && model.shown.first?.command == "a"
        )
        model.advance(at: .nan)
        model.advance(at: -1)
        let rejected = model.replay(at: -1)
        #expect(rejected == nil && model.lastTime == 0.01)
        model.advance(at: 0.04, generation: fresh)
        #expect(model.shown.first?.command == "ab")
    }

    @Test func reducedMotionFinishesSynchronouslyAndKeepsSteadyPromptWithoutTimers() {
        var model = UITerminal(lines: [
            .command("abc"), .output([.init("ok", .text)]), .command(""),
        ])
        model.prepare(width: 160, at: 0)
        model.advance(at: 0, reducedMotion: true)
        #expect(model.done && model.shown.count == 3 && model.cursorVisible)
        #expect(model.outputOpacity(at: 1) == 1 && !model.isAnimating && model.nextDeadline == nil)
        let replay = model.replay(at: 1)
        #expect(replay != nil && model.done && model.shown[0].command == "abc")
    }

    @Test func motionPreferenceIsCapturedByEachPlaybackButTheCursorUpdatesLive() {
        var running = UITerminal(
            lines: [.command("abc"), .output([.init("ok", .text)])], delaySamples: [0])
        running.advance(at: 0)
        running.advance(at: 0.01, reducedMotion: true)
        #expect(!running.done && running.shown[0].command == "a" && running.cursorVisible)
        running.advance(at: 0.029, reducedMotion: true)
        #expect(!running.done && running.shown[0].command == "ab")
        let replay = running.replay(at: 0.03)
        #expect(replay != nil && running.done && running.nextDeadline == nil)
    }

    @Test func partiallyVisibleOutputFadesWhileCursorLoopPausesBelowTheSourceThreshold() {
        var model = UITerminal(
            lines: [.command("a"), .output([.init("done", .text)])], delaySamples: [0])
        model.advance(at: 0)
        model.advance(at: 0.1, visibleFraction: 0.49)
        let phase = model.cursorPhase
        model.advance(at: 0.2, visibleFraction: 0.49)
        #expect(model.cursorPhase == phase && !model.visible && !model.isAnimating)
        model.advance(at: 0.4, visibleFraction: 0.49)
        #expect(model.shown.count == 2 && model.isAnimating && !model.visible)
        model.advance(at: 0.45, visibleFraction: 0)
        #expect(!model.isAnimating && model.nextDeadline != nil)
    }

    @Test func unmountInvalidatesCallbacksReplayAndAllFutureScheduling() {
        var model = UITerminal(
            lines: [.command("abc"), .output([.init("ok", .text)])], delaySamples: [0])
        model.prepare(width: 200, at: 0)
        model.advance(at: 0)
        let old = model.generation
        model.unmount(at: 0.01)
        let stopped = model.shown, generation = model.generation,
            revision = model.preparationRevision
        model.advance(at: 100, generation: old)
        model.advance(at: 101)
        let replay = model.replay(at: 102)
        model.prepare(width: 300, at: 103)
        #expect(model.generation > old && model.generation == generation && model.lastTime == 0.01)
        #expect(model.shown == stopped && replay == nil && model.preparationRevision == revision)
        #expect(!model.hasCursor && !model.isAnimating && model.nextDeadline == nil)
        var drawing = DrawingList<ControlAction>(width: 200, height: 400)
        model.draw(id: "terminal", in: Rect(0, 0, 200, model.preferredHeight), into: &drawing)
        #expect(drawing.commands.isEmpty && drawing.hits.isEmpty)
        var fade = UITerminal(lines: [.output([.init("ok", .text)])])
        fade.advance(at: 0)
        #expect(fade.isAnimating)
        fade.unmount(at: 0.01)
        #expect(!fade.isAnimating && fade.nextDeadline == nil)
    }

    @Test func typingUsesJavascriptUTF16SlicesIncludingSurrogatesAndCombiningMarks() {
        var model = UITerminal(lines: [.command("😀e\u{301}")], delaySamples: [0])
        model.prepare(width: 200, at: 0)
        model.advance(at: 0)
        #expect(model.shown[0].command == "�")
        model.advance(at: 0.029)
        #expect(model.shown[0].command == "😀")
        model.advance(at: 0.057)
        #expect(model.shown[0].command == "😀e")
        model.advance(at: 0.085)
        #expect(model.shown[0].command == "😀e\u{301}")
        model.advance(at: 1)
        #expect(model.done)
    }

    @Test func reservationWrapsFinishedStyledContentUpfrontAndWarmDrawingDoesNotMeasure() throws {
        let lines: [UITerminal.Line] = [
            .command("one two three four five six seven eight nine"),
            .output([
                .init("green ", .success),
                .init("a-very-long-unbreakable-output-word\n\nlast", .muted),
            ]),
        ]
        var model = UITerminal(lines: lines)
        model.prepare(width: 105, at: 0)
        let reserved = model.preferredHeight, count = model.reservedRowCount,
            revision = model.preparationRevision
        #expect(reserved > 246 && count > 3)
        #expect(
            model.prepared[1].finished.flatMap(\.runs).map(\.text).joined()
                == lines[1].text.replacingOccurrences(of: "\n", with: ""))
        model.advance(at: 0, reducedMotion: true)
        #expect(model.preferredHeight == reserved)
        let bounds = Rect(7, 9, 105, reserved)
        var first = DrawingList<ControlAction>(width: 120, height: reserved + 20),
            second = DrawingList<ControlAction>(width: 120, height: reserved + 20)
        model.draw(id: "terminal", in: bounds, into: &first)
        model.draw(id: "terminal", in: bounds, into: &second)
        #expect(try canonicalTestJSON(first.commands) == canonicalTestJSON(second.commands))
        #expect(first.hits.filter(\.acceptsInput).map(\.value) == ["terminal.replay"])
        #expect(first.hits.allSatisfy { bounds.contains($0.rect) })
        #expect(model.preparationRevision == revision)
        model.prepare(width: 105, at: 1)
        #expect(model.preparationRevision == revision)
        model.prepare(width: 600, at: 1)
        #expect(model.preferredHeight < reserved && model.preferredHeight >= 246)
        #expect(model.preparationRevision == revision + 1)
    }

    @Test func emptyScriptHasAnImmediateFinalPromptAndCoarseHeaderKeepsReplayContained() {
        var model = UITerminal(lines: [])
        model.prepare(width: 100, coarse: true, at: 0)
        model.advance(at: 0, reducedMotion: true)
        #expect(model.done && model.logText == "❯ " && model.preferredHeight == 256)
        let bounds = Rect(5, 10, 100, model.preferredHeight), layout = model.layout(in: bounds)
        #expect(
            layout.header.height == 44 && layout.replay.width == 36
                && bounds.contains(layout.replay))
        var drawing = DrawingList<ControlAction>(width: 110, height: 300)
        model.draw(id: "terminal", in: bounds, into: &drawing)
        #expect(
            drawing.hits.contains {
                $0.value == "terminal.replay" && $0.accessibilityLabel == "Replay"
            })
    }
}
