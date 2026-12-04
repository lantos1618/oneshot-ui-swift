import Foundation
import Testing

@testable import OneShotUI

struct KanbanTests {
    private var fixture: [UIKanban.Column] {
        [
            .init(
                id: "a", title: "A",
                cards: [
                    .init(id: "1", title: "One", checklist: [.init("First", done: true), .init("Last")]),
                    .init(id: "2", title: "Two"),
                ]),
            .init(id: "b", title: "B", limit: 1, cards: [.init(id: "3", title: "Three")]),
            .init(id: "done", title: "Done", cards: []),
        ]
    }
    private func ready(width: Double = 900, reduced: Bool = true) -> UIKanban {
        var m = UIKanban(defaultValue: fixture)
        m.prepare(in: Rect(20, 30, width, 900), viewport: Rect(0, 0, 1200, 1200), at: 0, reducedMotion: reduced)
        return m
    }
    private func changes(_ effects: [UIKanban.Effect]) -> [[UIKanban.Column]] {
        effects.compactMap {
            if case .change(let value) = $0 { return value }
            return nil
        }
    }
    private func toasts(_ effects: [UIKanban.Effect]) -> [UIKanban.Toast] {
        effects.compactMap {
            if case .toast(let value) = $0 { return value }
            return nil
        }
    }
    private func encode(_ list: DrawingList<ControlAction>) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(list)
    }

    @Test func movesCountIndexWithoutItemAndPreserveAllRichFields() {
        var m = ready()
        let original = m.columns
        let moved = m.moveCard("1", to: "b", index: 0, at: 1)
        #expect(moved && m.columns[0].cards.map(\.id) == ["2"] && m.columns[1].cards.map(\.id) == ["1", "3"])
        #expect(m.columns[1].cards[0] == original[0].cards[0] && original[0].cards.count == 2)
        let movedBack = m.moveCard("1", to: "b", index: 1, at: 2)
        #expect(movedBack && m.columns[1].cards.map(\.id) == ["3", "1"])
        let before = m.columns
        let missing = m.moveCard("missing", to: "b", index: 0, at: 3)
        let target = m.moveCard("1", to: "missing", index: 0, at: 3)
        #expect(!missing && !target && m.columns == before)
        let movedEffects = m.takeEffects()
        #expect(toasts(movedEffects).isEmpty)  // Live slot moves do not spam WIP warnings.
    }
    @Test func columnMovesUseClampedPostRemovalIndexAndDefaultDoneTracksLastColumn() {
        var m = ready()
        _ = m.moveColumn("done", index: 0, at: 1)
        #expect(m.columns.map(\.id) == ["done", "a", "b"] && m.done == 1)
        _ = m.moveColumn("done", index: 999, at: 2)
        #expect(m.columns.map(\.id) == ["a", "b", "done"] && m.done == 0)
        #expect(m.summary == "3 cards · 0 done")
    }
    @Test func controlledRequestsDoNotReplaceDisplayedValueUntilOwnerAcknowledges() throws {
        var m = UIKanban(defaultValue: [], value: fixture)
        m.prepare(in: Rect(0, 0, 900, 900), viewport: Rect(0, 0, 1000, 1000), at: 0, reducedMotion: true)
        let moved = m.moveCard("1", to: "b", index: 0, at: 1)
        let effects = m.takeEffects()
        let request = try #require(changes(effects).last)
        #expect(moved && m.columns == fixture && request[1].cards.map(\.id) == ["1", "3"])
        m.synchronize(value: request, at: 1)
        #expect(m.columns == request && m.controlled)
        m.synchronize(value: fixture, at: 2)
        #expect(m.columns == fixture)
        let stale = m.moveColumn("a", index: 2, at: 1)
        #expect(!stale && m.columns == fixture)
    }
    @Test func ordinaryArrowKeysNavigateOnlyHandlesAndClampAcrossUnevenColumns() {
        var m = ready()
        let down = m.key(.down, from: .card("1"), at: 1)
        let right = m.key(.right, from: .card("2"), at: 1)
        let effects = m.takeEffects()
        #expect(down && right && effects == [.focus(.card("2")), .focus(.card("3"))])
        #expect(m.columns == fixture)
        let child = m.key(.down, from: .item("1", 0), at: 2)
        let reserved = m.key(.right, from: .card("1"), at: 2, meta: true)
        let editing = m.key(.right, from: .card("1"), at: 2, alt: true, isEditing: true)
        #expect(!child && !reserved && !editing)
    }
    @Test func altArrowMovesWarnAtWipAndRefocusSameHandleWhileAltShiftMovesColumn() {
        var m = ready()
        let moved = m.key(.right, from: .card("1"), at: 1, alt: true)
        let effects = m.takeEffects()
        #expect(moved && m.columns[1].cards.map(\.id) == ["1", "3"])
        #expect(
            toasts(effects).first?.title == "WIP limit exceeded"
                && toasts(effects).first?.description == "B has more than 1 card")
        #expect(effects.contains(.focus(.card("1"))))
        let shifted = m.key(.left, from: .card("1"), at: 2, alt: true, shift: true)
        #expect(shifted && m.columns.map(\.id) == ["b", "a", "done"] && m.columns[0].cards.map(\.id) == ["1", "3"])
        let vertical = m.key(.down, from: .card("1"), at: 3, alt: true, shift: true)
        #expect(vertical && m.columns[0].cards.map(\.id) == ["1", "3"])
    }
    @Test func addEditorUsesGenerationCompositionAndCallerIdWhileRemainingOpenAfterAdd() throws {
        var m = ready()
        m.newCard = { title in
            .init(
                id: "ignored", title: "ignored", tag: .init("Eng", tone: .accent), priority: .medium, due: "Nov 20",
                assignees: ["Alex Lee"])
        }
        let opened = m.activate(.add("b"), at: 1)
        let editor = try #require(m.editor)
        #expect(opened && editor.label == "New card in B" && m.editorBounds != nil)
        m.updateEditor(text: "  New task \n", generation: editor.generation, at: 1)
        let composition = m.commitEditor(id: "new", generation: editor.generation, at: 1, isComposing: true)
        let shift = m.commitEditor(id: "new", generation: editor.generation, at: 1, shift: true)
        #expect(!composition && !shift && m.total == 3)
        let committed = m.commitEditor(id: "new", generation: editor.generation, at: 2)
        let card = try #require(m.columns[1].cards.last)
        #expect(
            committed && card.id == "new" && card.title == "New task" && card.tag?.label == "Eng"
                && card.people == ["Alex Lee"])
        #expect(m.editor?.generation == editor.generation && m.editor?.text == "" && m.total == 4)
        let addedEffects = m.takeEffects()
        #expect(toasts(addedEffects).contains { $0.title == "WIP limit exceeded" })
        let empty = m.commitEditor(id: "empty", generation: editor.generation, at: 3)
        #expect(empty && m.editor == nil && m.total == 4)
        _ = m.activate(.add("a"), at: 4)
        let next = try #require(m.editor)
        m.updateEditor(text: "old callback", generation: editor.generation, at: 4)
        m.cancelEditor(generation: editor.generation, at: 4)
        #expect(m.editor == next)
    }
    @Test func checklistOpenControlsOnlyPresentationAndCompletionToastFiresOnAllDone() {
        var m = ready()
        let original = m.columns
        let opened = m.activate(.checklist("1"), at: 1)
        #expect(opened && m.columns == original && m.openChecklists == ["1"])
        let checked = m.toggleItem(cardID: "1", index: 1, at: 1)
        let effects = m.takeEffects()
        #expect(checked && m.columns[0].cards[0].checklist?.allSatisfy(\.done) == true)
        #expect(toasts(effects).first?.title == "Checklist complete" && toasts(effects).first?.description == "One")
        let invalid = m.toggleItem(cardID: "1", index: 9, at: 2)
        #expect(!invalid)
        _ = m.toggleItem(cardID: "1", index: 1, at: 2)
        let uncheckedEffects = m.takeEffects()
        #expect(toasts(uncheckedEffects).isEmpty)
    }
    @Test func mouseThresholdLiveInsertionAndCancelledDropKeepLatestOrder() throws {
        var m = ready()
        let layout = try #require(m.layout)
        let a = layout.columns[0].cards[0].rect
        let b = layout.columns[1].rect
        let down = m.pointerDown(.cardSurface("1"), x: a.x + 10, y: a.y + 10, at: 0)
        let small = m.pointerMove(x: a.x + 13, y: a.y + 10, at: 0.01)
        #expect(down && small && !m.isDragging)
        let moved = m.pointerMove(x: b.x + 20, y: b.y + 45, at: 0.02)
        #expect(moved && m.isDragging && m.columns[1].cards.first?.id == "1" && m.overColumn == "b")
        m.pointerUp(at: 0.03, cancelled: true)
        #expect(!m.isDragging && m.columns[1].cards.first?.id == "1")
        let effects = m.takeEffects()
        #expect(
            effects.contains(.capturePointer(true)) && effects.contains(.capturePointer(false))
                && toasts(effects).count == 1)
    }
    @Test func touchSlopLetsVerticalSwipeGoAndHoldStartsWithoutExtraMovement() throws {
        var m = ready()
        let a = try #require(m.layout?.columns.first?.cards.first?.rect)
        _ = m.pointerDown(.cardSurface("1"), x: a.x + 10, y: a.y + 10, pointer: .touch, at: 0)
        #expect(m.nextDeadline == 0.35)
        let scroll = m.pointerMove(x: a.x + 10, y: a.y + 19, at: 0.1)
        m.advance(at: 0.5, visible: true, reducedMotion: true)
        let swipeEffects = m.takeEffects()
        #expect(!scroll && !m.isDragging && !swipeEffects.contains(.haptic))
        _ = m.pointerDown(.cardSurface("1"), x: a.x + 10, y: a.y + 10, pointer: .touch, at: 1)
        m.advance(at: 1.349, visible: true, reducedMotion: true)
        #expect(!m.isDragging)
        m.advance(at: 1.35, visible: true, reducedMotion: true)
        let holdEffects = m.takeEffects()
        #expect(m.isDragging && holdEffects.contains(.haptic))
        m.pointerUp(at: 1.36)
        let guarded = m.consumeClickGuard(at: 1.5)
        let twice = m.consumeClickGuard(at: 1.51)
        #expect(guarded && !twice)
    }
    @Test func penUsesHoldUnlessTouchActionNoneAndCheckboxControlsNeverStartDrags() throws {
        var m = ready()
        let a = try #require(m.layout?.columns.first?.cards.first?.rect)
        let checkbox = m.pointerDown(.item("1", 0), x: a.x + 10, y: a.y + 10, at: 0)
        #expect(!checkbox)
        _ = m.pointerDown(.card("1"), x: a.x + 10, y: a.y + 10, pointer: .pen, at: 0)
        m.advance(at: 0.35, visible: true, reducedMotion: true)
        #expect(m.isDragging)
        m.cancelPointer(at: 0.4)
        _ = m.pointerDown(.card("1"), x: a.x + 10, y: a.y + 10, pointer: .pen, touchActionNone: true, at: 1)
        _ = m.pointerMove(x: a.x + 15, y: a.y + 10, at: 1.01)
        #expect(m.isDragging)
    }
    @Test func dropLandingDefersWipFeedbackAndHonorsReducedMotion() throws {
        var m = ready(reduced: false)
        let layout = try #require(m.layout)
        let a = layout.columns[0].cards[0].rect
        let b = layout.columns[1].rect
        _ = m.pointerDown(.cardSurface("1"), x: a.x + 8, y: a.y + 8, at: 0)
        _ = m.pointerMove(x: b.x + 20, y: b.y + 45, at: 0.1)
        _ = m.takeEffects()
        m.pointerUp(at: 0.2)
        let pendingEffects = m.takeEffects()
        #expect(m.isDragging && m.ghost != nil && toasts(pendingEffects).isEmpty)
        m.advance(at: 0.399, visible: true)
        #expect(m.isDragging)
        m.advance(at: 0.4, visible: true)
        let droppedEffects = m.takeEffects()
        #expect(!m.isDragging && m.ghost == nil && toasts(droppedEffects).count == 1)
    }
    @Test func newPressFinishesPreviousLandingAndEmitsWipToastOnce() throws {
        var m = ready(reduced: false)
        let layout = try #require(m.layout)
        let source = layout.columns[0].cards[0].rect
        let target = layout.columns[1].rect
        _ = m.pointerDown(.cardSurface("1"), x: source.x + 8, y: source.y + 8, at: 0)
        _ = m.pointerMove(x: target.x + 20, y: target.y + 45, at: 0.1)
        m.pointerUp(at: 0.2)
        let pendingEffects = m.takeEffects()
        #expect(m.ghost != nil && toasts(pendingEffects).isEmpty)

        let next = try #require(m.layout?.columns[0].cards.first?.rect)
        let pressed = m.pointerDown(.cardSurface("2"), x: next.x + 8, y: next.y + 8, at: 0.25)
        let effects = m.takeEffects()
        #expect(pressed && effects.contains(.capturePointer(true)))
        #expect(m.ghost == nil && !m.isDragging)
        #expect(toasts(effects).map(\.title) == ["WIP limit exceeded"])
        m.advance(at: 0.4, visible: true)
        #expect(toasts(m.takeEffects()).isEmpty)
    }
    @Test func horizontalBoardScrollContainsItsRemainderAndVerticalBelongsToParent() throws {
        var m = ready(width: 390)
        let layout = try #require(m.layout)
        #expect(layout.columns.allSatisfy { $0.rect.width >= 220 } && layout.maximumScroll > 0 && layout.rightEdge)
        let result = m.scroll(by: 42, horizontal: 10000, at: 1)
        #expect(
            result.consumedHorizontal == layout.maximumScroll && result.remainderVertical == 42
                && result.remainderHorizontal == 10000 - layout.maximumScroll)
        let edge = m.scroll(by: 0, horizontal: 10, at: 2)
        #expect(!edge.handled && edge.remainderHorizontal == 10 && m.layout?.leftEdge == true)
    }
    @Test func activeDragAutoscrollsBoardAndRequestsOnlyOuterVerticalIntent() throws {
        var m = ready(width: 390)
        let a = try #require(m.layout?.columns.first?.cards.first?.rect)
        let board = try #require(m.layout?.board)
        _ = m.pointerDown(.cardSurface("1"), x: a.x + 10, y: a.y + 10, at: 0)
        _ = m.pointerMove(x: board.x + board.width - 1, y: board.y + 50, at: 0.1)
        _ = m.takeEffects()
        m.advance(at: 0.12, visible: true, reducedMotion: true)
        #expect(m.horizontalScroll > 0)
        _ = m.pointerMove(x: board.x + 10, y: 1, at: 0.13)
        m.advance(at: 0.15, visible: true, reducedMotion: true)
        let edgeEffects = m.takeEffects()
        #expect(
            edgeEffects.contains {
                if case .scrollParent(let delta) = $0 { return delta < 0 }
                return false
            })
    }
    @Test func hiddenOwnerCancelsCaptureAndStaleOrNonfiniteInputCannotChangeBoard() throws {
        var m = ready()
        let a = try #require(m.layout?.columns.first?.cards.first?.rect)
        _ = m.pointerDown(.card("1"), x: a.x + 10, y: a.y + 10, at: 0)
        _ = m.pointerMove(x: a.x + 16, y: a.y + 10, at: 0.1)
        m.advance(at: 0.2, visible: false)
        #expect(!m.isDragging && !m.isAnimating && m.nextDeadline == nil)
        let before = m.columns
        let revision = m.geometryRevision
        let stale = m.moveCard("1", to: "b", index: 0, at: 0.1)
        let nan = m.pointerDown(.card("1"), x: .nan, y: 0, at: 0.3)
        let bad = m.moveColumn("a", index: 1, at: .infinity)
        #expect(!stale && !nan && !bad && m.columns == before && m.geometryRevision == revision)
    }
    @Test func drawIsPureRichMetadataStaysAccessibleAndGhostHasNoExtraControls() throws {
        var m = ready()
        let a = try #require(m.layout?.columns.first?.cards.first?.rect)
        _ = m.activate(.checklist("1"), at: 1)
        m.prepare(in: Rect(20, 30, 900, 900), viewport: Rect(0, 0, 1200, 1200), at: 1, reducedMotion: true)
        let revision = m.geometryRevision
        let time = m.lastTime
        var first = DrawingList<ControlAction>(width: 1200, height: 1200)
        var second = first
        m.draw(into: &first)
        m.draw(into: &second)
        #expect(try encode(first) == encode(second))
        #expect(m.geometryRevision == revision && m.lastTime == time)
        #expect(first.hits.contains { $0.accessibility.role == .checkbox && $0.accessibility.checked == true })
        #expect(first.hits.first { $0.value == "kanban.card.1" }?.accessibility.help?.contains("Alt") == true)
        _ = m.pointerDown(.cardSurface("1"), x: a.x + 10, y: a.y + 10, at: 2)
        _ = m.pointerMove(x: a.x + 20, y: a.y + 10, at: 2.1)
        var overlay = DrawingList<ControlAction>(width: 1200, height: 1200)
        m.drawOverlays(viewport: Rect(0, 0, 1200, 1200), into: &overlay)
        #expect(!overlay.commands.isEmpty && overlay.hits.isEmpty && m.ghost?.rotationRadians == 0)
    }
}

struct KanbanAdditionalBehaviorTests {
    @Test func pointerColumnReorderUsesHorizontalMidpointsAndKeepsPreviewCloneStable() throws {
        let columns: [UIKanban.Column] = [
            .init(id: "a", title: "A", cards: [.init(id: "1", title: "One")]), .init(id: "b", title: "B"),
            .init(id: "c", title: "C"),
        ]
        var model = UIKanban(defaultValue: columns)
        model.prepare(in: Rect(0, 0, 900, 500), viewport: Rect(0, 0, 1000, 1000), at: 0, reducedMotion: true)
        let layout = try #require(model.layout)
        let header = layout.columns[0].header
        let last = layout.columns[2].rect
        let pressed = model.pointerDown(.column("a"), x: header.x + 10, y: header.y + 10, at: 0)
        let moved = model.pointerMove(x: last.x + last.width - 20, y: header.y + 10, at: 0.1)
        let preview = try #require(model.dragPreview)
        #expect(pressed && moved && model.columns.map(\.id) == ["b", "c", "a"] && model.done == 1)
        #expect(
            preview.sourceBounds.width == layout.columns[0].rect.width
                && preview.sourceBounds.height == layout.columns[0].rect.height)
        model.pointerUp(at: 0.2, cancelled: true)
        #expect(model.columns.map(\.id) == ["b", "c", "a"] && model.dragPreview == nil)
    }
    @Test func zeroWipIsDisabledLegacyAssigneeFallbackAndOneWayScrollHintAreSourceCompatible() throws {
        let cards: [UIKanban.Card] = [
            .init(id: "1", title: "One", assignee: "Alex Lee"),
            .init(id: "2", title: "Two", assignees: [], assignee: "Bea Kim"),
            .init(id: "3", title: "Three", assignee: ""),
        ]
        var model = UIKanban(defaultValue: [
            .init(id: "a", title: "A", limit: 0, cards: cards), .init(id: "b", title: "B", cards: []),
        ])
        #expect(cards.map(\.people) == [["Alex Lee"], [], []] && !model.columns[0].overLimit)
        model.prepare(in: Rect(0, 0, 300, 900), viewport: Rect(0, 0, 400, 1000), at: 0, reducedMotion: true)
        var before = DrawingList<ControlAction>(width: 400, height: 1000)
        model.draw(into: &before)
        #expect(
            before.commands.contains {
                if case .text(_, let text, _, _, _) = $0 { return text == "More columns →" }
                return false
            })
        _ = model.scroll(by: 0, horizontal: 100, at: 1)
        _ = model.scroll(by: 0, horizontal: -100, at: 2)
        var after = DrawingList<ControlAction>(width: 400, height: 1000)
        model.draw(into: &after)
        #expect(model.horizontalScroll == 0 && model.scrollTouched)
        #expect(
            !after.commands.contains {
                if case .text(_, let text, _, _, _) = $0 { return text == "More columns →" }
                return false
            })
    }
    @Test func focusRevealScrollsInnerBoardBeforeReturningOuterPageRect() throws {
        var model = UIKanban(defaultValue: [
            .init(id: "a", title: "A", cards: [.init(id: "1", title: "One")]), .init(id: "b", title: "B", cards: []),
            .init(id: "c", title: "C", cards: [.init(id: "3", title: "Three")]),
        ])
        model.prepare(in: Rect(20, 30, 320, 900), viewport: Rect(0, 0, 400, 1000), at: 0, reducedMotion: true)
        let revealed = model.reveal(.card("3"), at: 1)
        let rect = try #require(revealed)
        let layout = try #require(model.layout)
        #expect(
            model.horizontalScroll > 0 && rect.x >= layout.board.x
                && rect.x + rect.width <= layout.board.x + layout.board.width)
        #expect(rect == layout.columns[2].cards[0].rect)
    }
}

struct KanbanControlledRejectionTests {
    @Test func aRejectedControlledMoveDoesNotLeakIntoLaterChecklistRequests() throws {
        let value: [UIKanban.Column] = [
            .init(id: "a", title: "A", cards: [.init(id: "1", title: "One", checklist: [.init("Item")])]),
            .init(id: "b", title: "B"),
        ]
        var model = UIKanban(value: value)
        let bounds = Rect(0, 0, 900, 900)
        let viewport = Rect(0, 0, 1000, 1000)
        model.prepare(in: bounds, viewport: viewport, at: 0, reducedMotion: true)
        _ = model.moveCard("1", to: "b", index: 0, at: 1)
        _ = model.takeEffects()
        // The controlled owner renders its unchanged value, declining the move.
        model.prepare(in: bounds, viewport: viewport, at: 1, reducedMotion: true)
        let toggled = model.toggleItem(cardID: "1", index: 0, at: 2)
        let effects = model.takeEffects()
        let proposal = try #require(
            effects.compactMap {
                if case .change(let columns) = $0 { return columns }
                return nil
            }.last)
        #expect(toggled && model.columns == value && proposal[0].cards.first?.id == "1" && proposal[1].cards.isEmpty)
        #expect(proposal[0].cards.first?.checklist?.first?.done == true)
    }
}
