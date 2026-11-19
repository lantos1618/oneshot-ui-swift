import Testing
import OneShotUI

struct DiffTests {
    private static let before = """
        export const flow = createFlow({
          name: 'csv-import',
          retries: 0,
          timeout: 30,
        });

        flow.on('error', (e) => console.error(e));
        """
    private static let after = """
        export const flow = createFlow({
          name: 'csv-import',
          retries: 3,
          backoff: 'exponential',
          timeout: 30,
        });

        flow.on('error', (e) => report(e, { flow: 'csv-import' }));
        """
    private func fixture() -> UIDiff {
        UIDiff(
            before: Self.before, after: Self.after, filename: "flow.config.ts", hunk: "createFlow")
    }

    @Test func sourceFixturePreservesNumbersStatsAndSplitAlignment() {
        let model = fixture()
        #expect(model.rows.count == 10 && model.pairs.count == 8)
        #expect(model.additions == 3 && model.deletions == 2)
        #expect(
            model.rows.map(\.kind) == [
                .equal, .equal, .removed, .added, .added, .equal, .equal, .equal, .removed, .added,
            ])
        #expect(model.rows[2].beforeLine == 3 && model.rows[2].afterLine == nil)
        #expect(model.rows[4].beforeLine == nil && model.rows[4].afterLine == 4)
        #expect(model.rows[5].beforeLine == 4 && model.rows[5].afterLine == 5)
        #expect(model.pairs[2].before.kind == .removed && model.pairs[2].after.kind == .added)
        #expect(
            model.pairs[3].before.kind == .blank
                && model.pairs[3].after.text == "  backoff: 'exponential',")
        #expect(model.maximumHeight == 60 + 11 * UIDiff.lineHeight)
        var list = DrawingList<ControlAction>(width: 800, height: model.maximumHeight)
        model.draw(id: "diff", in: Rect(0, 0, 800, model.maximumHeight), into: &list)
        #expect(
            list.hits.first { $0.value == "diff.pane.unified" }?.accessibilityLabel?.contains(
                "@@ -1,7 +1,8 @@ createFlow") == true)
    }

    @Test func lineSplittingAndUTF16IdentityMatchTheSourceRatherThanNormalizingInput() {
        #expect(UIDiff.lines(of: "").isEmpty)
        #expect(UIDiff.lines(of: "\n") == [""])
        #expect(UIDiff.lines(of: "one\n\n") == ["one", ""])
        #expect(UIDiff.lines(of: "a\r\nb\r\n") == ["a\r", "b\r"])
        let rows = UIDiff.lineDiff(before: ["é"], after: ["e\u{301}"])
        #expect(rows.map(\.kind) == [.removed, .added])
        #expect(Array(rows[0].text.utf16) != Array(rows[1].text.utf16))
        let empty = UIDiff(before: "", after: "")
        var list = DrawingList<ControlAction>(width: 300, height: 80)
        empty.draw(id: "empty", in: Rect(0, 0, 300, 80), into: &list)
        #expect(
            list.hits.first { $0.value == "empty.pane.unified" }?.accessibilityLabel?.contains(
                "@@ -0,0 +0,0 @@") == true)
    }

    @Test func LCSTiesAndBoundedFallbackRetainCommonEndsWithoutQuadraticAllocation() {
        let ties = UIDiff.lineDiff(before: ["A", "B"], after: ["B", "A"])
        #expect(ties.map(\.kind) == [.removed, .equal, .added])
        let before = ["start", "A", "B", "tail"], after = ["start", "B", "A", "tail"]
        let fallback = UIDiff.lineDiff(before: before, after: after, maxCells: 8)
        #expect(fallback.map(\.kind) == [.equal, .removed, .removed, .added, .added, .equal])
        let exact = UIDiff.lineDiff(before: before, after: after, maxCells: 9)
        #expect(exact.map(\.kind) == [.equal, .removed, .equal, .added, .equal])
        let insertion = UIDiff.lineDiff(before: [], after: ["only"], maxCells: 0)
        #expect(insertion.count == 1 && insertion[0].afterLine == 1 && insertion[0].kind == .added)
    }

    @Test func responsiveUnifiedViewPreservesPickedModeAndHasFiniteReducedMotionAwareFade() {
        var model = fixture()
        let changed = model.select(.split, at: 10)
        #expect(changed && model.mode(forWidth: 560) == .split)
        #expect(model.mode(forWidth: 559) == .unified && model.selectedMode == .split)
        #expect(model.layout(in: Rect(0, 0, 559, model.maximumHeight)).modes.width == 0)
        #expect(
            model.layout(in: Rect(0, 0, 560, model.maximumHeight)).panes.map(\.pane) == [
                .before, .after,
            ])
        #expect(model.mode(forWidth: 800) == .split)
        #expect(model.transition(at: 10) == 0 && abs(model.transition(at: 10.1) - 0.5) < 0.0001)
        #expect(model.isAnimating(at: 10.1) && !model.isAnimating(at: 10.3))
        #expect(
            model.transition(at: 10.1, reducedMotion: true) == 1
                && !model.isAnimating(at: 10.1, reducedMotion: true))
        _ = model.moveMode(.next, at: 11)
        #expect(model.selectedMode == .unified)
        _ = model.moveMode(.previous, at: 12)
        #expect(model.selectedMode == .split)
        _ = model.moveMode(.home, at: 13)
        #expect(model.selectedMode == .unified)
        _ = model.moveMode(.end, at: 14)
        #expect(model.selectedMode == .split)
    }

    @Test func copyAlwaysUsesExactAfterPayloadReportsFailureAndResetsOnRevision() {
        let after = "  café 👩🏽‍💻\r\n\t--flag  \n\n"
        var model = UIDiff(before: "old", after: after)
        var captured: [String] = []
        let failed = model.copy(at: 1) {
            captured.append($0)
            return false
        }
        #expect(!failed && model.feedback(at: 1.1) == .failed)
        let succeeded = model.copy(at: 2) {
            captured.append($0)
            return true
        }
        #expect(succeeded && model.feedback(at: 2.1) == .copied)
        #expect(
            captured == [after, after]
                && captured.allSatisfy { Array($0.utf16) == Array(after.utf16) })
        #expect(model.feedbackDeadline == 3.5 && model.feedback(at: 3.5) == .idle)
        _ = model.copy(at: 4, using: { _ in false })
        var list = DrawingList<ControlAction>(width: 800, height: model.maximumHeight)
        model.draw(id: "diff", in: Rect(0, 0, 800, model.maximumHeight), at: 4.1, into: &list)
        #expect(
            list.hits.first { $0.value == "diff.copy" }?.accessibilityLabel
                == "Couldn’t copy new version")
        #expect(
            list.hits.first { $0.value == "diff.copy" }?.accessibilityHelp?.contains("retry")
                == true)
        model.update(before: "old", after: "next")
        #expect(model.feedbackDeadline == nil && model.feedback(at: 4.2) == .idle)
        let untimed = model.copy(
            at: .nan,
            using: {
                captured.append($0)
                return true
            })
        #expect(untimed && captured.last == "next" && model.feedback(at: 5) == .idle)
    }

    @Test func panesOwnIndependentBoundedHorizontalOffsetsAndNoVerticalScrollState() {
        var model = UIDiff(
            before: String(repeating: "old ", count: 100),
            after: String(repeating: "new ", count: 100), defaultMode: .split)
        let rect = Rect(0, 0, 800, model.maximumHeight), layout = model.layout(in: rect)
        #expect(layout.panes.allSatisfy { $0.maximumScroll > 0 })
        let scrolled = model.scrollCode(by: 100_000, in: rect, pane: .before)
        #expect(
            scrolled && model.offsets[.before] == layout.panes[0].maximumScroll
                && model.offsets[.after] == nil)
        let beyond = model.scrollCode(by: 1, in: rect, pane: .before)
        #expect(!beyond)
        _ = model.scrollCode(by: 50, in: rect, pane: .after)
        #expect(model.offsets[.after] == 50)
        let invalid = model.scrollCode(by: .nan, in: rect, pane: .after)
        #expect(!invalid && model.offsets[.after] == 50)
        let hidden = model.scrollCode(by: 10, in: Rect(0, 0, 300, rect.height), pane: .before)
        #expect(!hidden)
        _ = model.scrollCode(by: -100_000, in: rect, pane: .before)
        #expect(model.offsets[.before] == 0)
    }

    @Test func preparationCallsHighlighterOnlyForRevisionsAndRejectsAlteredText() {
        var calls = 0
        func highlight(_ lines: [String], _ language: UIDiff.Language?) -> [[StyledTextRun]] {
            calls += 1
            return lines.enumerated().map { index, text in
                [StyledTextRun(index == 0 ? "corrupt" : text, .accent)]
            }
        }
        var model = UIDiff(before: "one\ntwo", after: "one\nthree", highlight: highlight)
        #expect(calls == 2)
        for _ in 0..<3 {
            var list = DrawingList<ControlAction>(width: 800, height: model.maximumHeight)
            model.draw(id: "diff", in: Rect(0, 0, 800, model.maximumHeight), into: &list)
            let runs = list.commands.compactMap { command -> [StyledTextRun]? in
                if case .styledText(_, let runs, _, true) = command { return runs }
                return nil
            }.flatMap { $0 }
            #expect(!runs.contains { $0.text == "corrupt" })
            #expect(runs.contains { $0.text == "one" && $0.ink == .text })
            #expect(runs.contains { $0.text == "two" && $0.ink == .accent })
        }
        #expect(calls == 2)
        model.update(before: "next", after: "revision", highlight: highlight)
        #expect(calls == 4)
        #expect(UIDiff.Language.infer(filename: "flow.TSX") == .ts)
        #expect(UIDiff.Language.infer(filename: "README.md") == nil)
    }

    @Test func viewportCullingKeepsDrawingBoundedAndTargetsInsideVisibleArea() {
        let source = (1...2000).map { "let value\($0) = \($0)" }.joined(separator: "\n")
        let model = UIDiff(before: source, after: source),
            rect = Rect(0, 0, 800, model.maximumHeight)
        let visible = Rect(0, 10_000, 800, 100)
        var list = DrawingList<ControlAction>(width: 800, height: 100)
        model.draw(id: "diff", in: rect, visible: visible, into: &list)
        #expect(list.commands.count < 35)
        #expect(!list.hits.contains { $0.value == "diff.copy" || $0.accessibilityRole == .radio })
        #expect(list.hits.count == 1 && list.hits.allSatisfy { visible.contains($0.rect) })
        #expect(list.hits.first?.accessibilityLabel?.contains("value2000") == true)
        var hidden = DrawingList<ControlAction>(width: 800, height: 100)
        model.draw(id: "diff", in: rect, visible: Rect(0, -100, 800, 10), into: &hidden)
        #expect(hidden.commands.isEmpty && hidden.hits.isEmpty)
    }
}
