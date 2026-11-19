import Testing
import OneShotUI

struct InlineEditTests {
    @Test func enterAndBlurReturnOnlyTrimmedChangedValuesAndRefocusIsConsumedOnce() {
        var model = UIInlineEdit(value: "Original", label: "title", helper: "Edited earlier")
        let began = model.beginEditing()
        #expect(began && model.draft == "Original" && model.isEditing)
        model.updateDraft("  Changed title  ")
        let saved = model.finish(save: true, viaKey: true, at: 1)
        #expect(saved == "Changed title" && !model.isEditing && model.saveCount == 1)
        #expect(model.value == "Original")
        model.synchronize(value: saved!)
        #expect(model.value == "Changed title" && model.draft == "Changed title")
        let refocus = model.consumeTriggerRefocus(), repeated = model.consumeTriggerRefocus()
        #expect(refocus && !repeated)
        #expect(model.helperText == "Saved just now")
        _ = model.beginEditing()
        model.updateDraft("Blur change")
        let blur = model.finish(save: true, at: 2), blurRefocus = model.consumeTriggerRefocus()
        #expect(blur == "Blur change" && !blurRefocus && model.saveCount == 2)
    }

    @Test func escapeEmptyAndUnchangedValuesRestoreTheLatestControlledValueWithoutSaving() {
        var model = UIInlineEdit(value: "Original")
        _ = model.beginEditing()
        model.updateDraft("Draft")
        model.synchronize(value: "External update")
        #expect(model.draft == "Draft" && model.value == "External update")
        let cancelled = model.finish(save: false, viaKey: true, at: 0)
        #expect(cancelled == nil && model.draft == "External update" && model.saveCount == 0)
        _ = model.beginEditing()
        model.updateDraft(" \n ")
        let empty = model.finish(save: true, viaKey: true, at: 1)
        #expect(empty == nil && model.draft == "External update")
        _ = model.beginEditing()
        model.updateDraft("External update")
        let unchanged = model.finish(save: true, at: 2), duplicate = model.finish(save: true, at: 2)
        #expect(unchanged == nil && duplicate == nil && model.saveCount == 0)
        #expect(model.helperText == nil)
    }

    @Test func compositionKeepsMarkedTextAndSettledLimitPreservesWholeGraphemes() {
        var model = UIInlineEdit(value: "")
        _ = model.beginEditing()
        let marked = String(repeating: "👩🏽‍💻", count: 20)
        model.updateDraft(marked, isComposing: true)
        #expect(model.draft == marked)
        let composingEnter = model.finish(save: true, viaKey: true, at: 0)
        #expect(composingEnter == nil && model.isEditing && model.isComposing)
        model.updateDraft(marked, isComposing: false)
        #expect(model.draft.utf16.count <= UIInlineEdit.maximumUTF16Length)
        #expect(!model.draft.isEmpty && model.draft.allSatisfy { String($0) == "👩🏽‍💻" })
        let saved = model.finish(save: true, at: 1)
        #expect(saved == model.draft && !model.isEditing)
    }

    @Test func savedFeedbackSettlesAndReducedMotionShowsTheResolvedStateImmediately() {
        var model = UIInlineEdit(
            value: "Original", helper: "Previously edited", savedHelper: "Title saved")
        _ = model.beginEditing()
        model.updateDraft("Changed")
        _ = model.finish(save: true, at: 2)
        model.synchronize(value: "Changed")
        #expect(model.helperText == "Title saved" && model.isAnimating(at: 2))
        #expect(!model.isAnimating(at: 3) && !model.isAnimating(at: 2, reducedMotion: true))
        let initial = model.presentation(at: 2), settled = model.presentation(at: 3),
            reduced = model.presentation(at: 2, reducedMotion: true)
        #expect(initial.flashOpacity == 1 && initial.textOpacity < 1)
        #expect(settled.flashOpacity == 0 && settled.textOpacity == 1 && settled.textOffset == 0)
        #expect(reduced.flashOpacity == 0 && reduced.textOpacity == 1 && reduced.helperOpacity == 1)
    }

    @Test func drawingRetainsFullAccessibleNamesAndHandsNativeEditorOwnershipToTheHost() {
        var model = UIInlineEdit(
            value: "Q4 planning notes", label: "title", helper: "Last edited 2 h ago")
        let bounds = Rect(0, 0, 160, model.height())
        var trigger = DrawingList<ControlAction>(width: 160, height: 80)
        model.draw(id: "inline", in: bounds, focused: true, into: &trigger)
        #expect(
            trigger.hits.contains {
                $0.value == "inline.edit"
                    && $0.accessibilityLabel == "Q4 planning notes, edit title"
            })
        let layout = model.layout(in: bounds)
        #expect(
            bounds.contains(layout.trigger) && bounds.contains(layout.editor)
                && bounds.contains(layout.helper))
        _ = model.beginEditing()
        var native = DrawingList<ControlAction>(width: 160, height: 80)
        model.draw(id: "inline", in: bounds, nativeEditor: true, into: &native)
        #expect(!native.hits.contains { $0.value == "inline.edit" || $0.value == "inline.draft" })
        #expect(native.hits.contains { $0.accessibilityLabel == "Last edited 2 h ago" })
    }
}
