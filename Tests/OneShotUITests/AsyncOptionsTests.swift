import Foundation
import Testing
import OneShotUI

struct AsyncOptionsTests {
    func issue(_ model: inout UIAsyncOptions, at now: Double = 0) -> UIAsyncOptions.Request {
        model.focus(at: now)
        model.advance(at: now + 0.2, visible: true, reducedMotion: false)
        return model.takeEffects().compactMap {
            if case .load(let request) = $0 { return request }
            return nil
        }.last!
    }
    @Test func emptyQueryRetainsStaticAndCreatedOptionsLikeSourceIncludes() {
        var model = UIAsyncOptions(
            mode: .multiple,
            options: [UIChoice(title: "Beta", value: "b"), UIChoice(title: "Alpha", value: "a")],
            hasLoader: false, creatable: true)
        #expect(model.list.map(\.value) == ["b", "a"])
        model.input("alp", at: 0)
        #expect(model.list.first?.value == "a")
        model.input("Fresh", at: 0.1)
        let create = model.list.firstIndex { $0.value == UIAsyncOptions.createValue }!
        let created = model.pick(create, at: 0.1)
        #expect(created && model.query.isEmpty && model.list.map(\.value) == ["b", "a", "Fresh"])
        model.input("   ", at: 0.2)
        #expect(
            model.query.isEmpty && model.list.map(\.value) == ["b", "a", "Fresh"]
                && model.selection == ["Fresh"])
    }
    @Test func loadingStartsImmediatelyButProviderRunsOnlyAfterDebounce() {
        var model = UIAsyncOptions(minChars: 1)
        model.advance(at: 0, visible: true, reducedMotion: false)
        model.focus(at: 0)
        #expect(
            model.short && model.status == .idle
                && model.statusMessage == "Type at least 1 character")
        model.input("  Lo  ", at: 0.1)
        let initial = model.takeEffects()
        #expect(
            model.status == .loading && model.busy && model.query == "Lo"
                && abs((model.nextDeadline ?? 0) - 0.3) < 0.0001)
        #expect(initial == [.inputChanged("  Lo  ")])
        model.advance(at: 0.299, visible: true, reducedMotion: false)
        let early = model.takeEffects()
        #expect(early.isEmpty)
        model.advance(at: 0.31, visible: true, reducedMotion: false)
        let effects = model.takeEffects()
        #expect(effects == [.load(.init(generation: 1, query: "Lo"))] && model.nextDeadline == nil)
    }
    @Test func supersedingQueryCancelsIssuedGenerationAndDropsLateResultsOrErrors() {
        var model = UIAsyncOptions()
        let request = issue(&model)
        model.input("second", at: 0.3)
        let changed = model.takeEffects()
        #expect(changed.contains(.cancel(request.generation)) && model.status == .loading)
        let stale = model.complete(
            request, result: .success([UIChoice(title: "Wrong", value: "wrong")]), at: 0.4)
        #expect(!stale && !model.list.contains { $0.title == "Wrong" })
        model.advance(at: 0.6, visible: true, reducedMotion: false)
        let current = model.takeEffects().compactMap {
            if case .load(let r) = $0 { return r }
            return nil
        }.last!
        let accepted = model.complete(
            current, result: .success([UIChoice(title: "Second", value: "second")]), at: 0.7)
        #expect(accepted && model.status == .done && model.list.map(\.value) == ["second"])
        let duplicate = model.complete(current, result: .failure(.init("late")), at: 0.8)
        #expect(!duplicate && model.status == .done)
    }
    @Test func closingDuringDebounceDoesNotInventProviderCancellation() {
        var model = UIAsyncOptions()
        model.focus(at: 0)
        model.blur(at: 0.1)
        model.advance(at: 10, visible: false, reducedMotion: false)
        let effects = model.takeEffects()
        #expect(
            effects.isEmpty && model.status == .idle && !model.mounted && model.nextDeadline == nil
                && !model.isAnimating)
    }
    @Test func completedProviderStillReceivesSourceAbortSignalOnClose() {
        var model = UIAsyncOptions()
        let request = issue(&model)
        _ = model.complete(request, result: .success([]), at: 0.3)
        _ = model.takeEffects()
        model.blur(at: 0.4)
        let cancelled = model.takeEffects()
        #expect(cancelled == [.cancel(request.generation)])
    }
    @Test func sourceRetainsCompletedRemoteItemsDuringNextLoadingAndMergesStaticDeduplicated() {
        let a = UIChoice(title: "Alpha", value: "a"), b = UIChoice(title: "Beta", value: "b")
        var model = UIAsyncOptions(
            options: [a, b], defaultOptions: [UIChoice(title: "Remote A", value: "a")])
        let first = issue(&model)
        _ = model.complete(
            first, result: .success([UIChoice(title: "Remote B", value: "b")]), at: 0.3)
        model.input("Alpha", at: 0.4)
        #expect(model.status == .loading && model.list.map(\.title) == ["Remote B", "Alpha"])
        #expect(model.option(of: "b")?.title == "Remote B")
        var
            colors = UIAsyncOptions(
                mode: .multiple,
                defaultOptions: [UIChoice(title: "Alpha", value: "a", dot: .danger)], value: ["a"]),
            layout = UIAsyncOptionsLayout()
        layout.prepare(colors, width: 200, at: 0, visible: false, reducedMotion: false)
        let request = issue(&colors)
        _ = colors.complete(
            request, result: .success([UIChoice(title: "Alpha", value: "a", dot: .accent)]), at: 0.3
        )
        layout.prepare(colors, width: 200, at: 0.3, visible: false, reducedMotion: false)
        #expect(
            layout.chips.first?.dot == .accent,
            "Remembered provider metadata updates even when its label is unchanged")
    }
    @Test func errorRetryIsDebouncedAndFailedCallbackBelongsToCurrentRequest() {
        var model = UIAsyncOptions()
        let request = issue(&model)
        _ = model.complete(request, result: .failure(.init("Network error")), at: 0.3)
        let effects = model.takeEffects()
        #expect(
            model.statusMessage == "Couldn’t load results"
                && model.announcement == "Couldn’t load results. Press Enter to retry."
                && effects == [.loadFailed("Network error")])
        let retry = model.key(.enter, at: 0.4)
        #expect(retry && model.status == .loading && abs((model.nextDeadline ?? 0) - 0.6) < 0.0001)
    }
    @Test func singleBlurAndTwoEscapesRestoreLabelWhileEmptyCommitClearsValue() {
        var model = UIAsyncOptions(
            defaultOptions: [UIChoice(title: "London", value: "london")], value: ["london"])
        model.input("unpicked", at: 0)
        model.blur(at: 0.1)
        #expect(model.text == "London" && model.selection == ["london"])
        model.input("other", at: 0.2)
        let closed = model.key(.escape, at: 0.3)
        #expect(closed && model.text == "other")
        let committed = model.key(.escape, at: 0.4)
        #expect(committed && model.text == "London")
        model.input("   ", at: 0.5)
        model.blur(at: 0.6)
        #expect(model.selection.isEmpty && model.serializedValues == [""])
    }
    @Test func multipleKeepsQueryOpenAndRememberedLabelsAcrossSearches() {
        var model = UIAsyncOptions(
            mode: .multiple, defaultOptions: [UIChoice(title: "Grace Hopper", value: "grace")])
        model.focus(at: 0)
        model.input("Grace", at: 0.1)
        let picked = model.pick(0, at: 0.2)
        #expect(picked && model.open && model.text == "Grace" && model.selection == ["grace"])
        model.input("other", at: 0.3)
        #expect(model.label(of: "grace") == "Grace Hopper")
        let noRemove = model.key(.backspace, at: 0.4)
        #expect(!noRemove && model.selection == ["grace"])
        model.input("", at: 0.5)
        let removed = model.key(.backspace, at: 0.6)
        #expect(removed && model.selection.isEmpty)
    }
    @Test func controlledSelectionOnlyChangesAfterOwnerSynchronization() {
        var model = UIAsyncOptions(
            mode: .multiple, defaultOptions: [UIChoice(title: "Ada", value: "ada")],
            controlled: true)
        model.focus(at: 0)
        let picked = model.pick(0, at: 0.1)
        let effects = model.takeEffects()
        #expect(picked && model.selection.isEmpty && effects.contains(.selectionChanged(["ada"])))
        model.synchronizeSelection(["ada"], at: 0.2)
        #expect(model.selection == ["ada"] && model.list.first?.selected == true)
    }
    @Test func creatableSuppressesChosenLabelAndSupportsSynchronousNativeOverride() {
        var model = UIAsyncOptions(
            mode: .multiple, defaultOptions: [UIChoice(title: "Ada", value: "ada")], value: ["ada"],
            creatable: true)
        model.input("ada", at: 0)
        #expect(!model.list.contains { $0.value == UIAsyncOptions.createValue })
        model.input("New Person", at: 0.1)
        let index = model.list.firstIndex { $0.value == UIAsyncOptions.createValue }!
        let picked = model.pick(
            index, createdOption: UIChoice(title: "New person", value: "person-42"), at: 0.2)
        #expect(
            picked && model.open && model.query.isEmpty && model.selection == ["ada", "person-42"]
                && model.label(of: "person-42") == "New person")
        let effects = model.takeEffects()
        #expect(
            effects.contains {
                if case .created(let option) = $0 { return option.value == "person-42" }
                return false
            })
    }
    @Test func inputKeysClampSkipDisabledLeaveHomeEndSpaceToCaretAndProtectIME() {
        var model = UIAsyncOptions(
            options: [
                UIChoice(title: "A", enabled: false, value: "a"), UIChoice(title: "B", value: "b"),
                UIChoice(title: "C", value: "c"),
            ], hasLoader: false)
        #expect(model.list.map(\.value) == ["a", "b", "c"] && model.active == 0)
        model.focus(at: 0)
        let first = model.key(.down, at: 0)
        #expect(first && model.active == 1)
        _ = model.key(.down, at: 0)
        _ = model.key(.down, at: 0)
        #expect(model.active == 2)
        let ime = model.key(.enter, at: 0, isComposing: true), home = model.key(.home, at: 0),
            space = model.key(.space, at: 0)
        #expect(!ime && !home && !space && model.selection.isEmpty && model.active == 2)
        let chosen = model.key(.enter, at: 0)
        #expect(chosen && model.selection == ["c"] && !model.open)
    }
    @Test func lockedRequiredResetAndBadClocksPreserveNativeFormSemantics() {
        var model = UIAsyncOptions(value: ["unknown"])
        model.configure(readOnly: true, required: true, at: 10)
        model.focus(at: 11)
        model.input("bad", at: 12)
        #expect(!model.open && model.text == "unknown" && model.valid)
        model.configure(disabled: true, at: 13)
        #expect(model.serializedValues.isEmpty)
        model.configure(at: 14)
        model.input("new", at: 15)
        let before = model.text
        model.input("backwards", at: 14)
        model.focus(at: .nan)
        #expect(model.lastTime == 15 && model.text == before)
        model.reset(to: ["default"], at: 16)
        #expect(model.text == "default" && !model.open)
    }
    @Test func virtualListKeepsActiveBoundedRowsAndUnchangedMetricsDoNotRebuild() {
        var model = UIAsyncOptions(
            options: (0..<10_000).map { UIChoice(title: "Product \($0)", value: "sku-\($0)") },
            hasLoader: false)
        model.prepare(viewportHeight: 212)
        let revision = model.metricRevision
        for i in 0..<500 {
            model.advance(at: Double(i), visible: false, reducedMotion: false)
            model.prepare(viewportHeight: 212)
        }
        #expect(
            model.metricRevision == revision && model.renderedIndices().count < 30
                && !model.isAnimating)
        model.hover(9_999)
        #expect(model.active == 0 && !model.open, "Closed rows cannot receive pointer hover")
        model.focus(at: 500)
        #expect(model.open && model.list.count == 10_000)
        model.hover(9_999)
        model.reveal(center: false)
        #expect(
            model.renderedIndices().contains(9_999) && model.scrollOffset == model.maximumScroll)
        let boundary = model.scroll(by: 1)
        #expect(!boundary)
    }
    @Test func finitePopupRowsPickAndReducedLifecyclesSettleWithoutIdleFrames() {
        var model = UIAsyncOptions(options: [UIChoice(title: "A", value: "a")], hasLoader: false)
        model.advance(at: 0, visible: true, reducedMotion: false)
        model.focus(at: 0)
        #expect(model.isAnimating && model.panelOpacity == 0)
        model.advance(at: 1, visible: true, reducedMotion: false)
        #expect(!model.isAnimating && model.panelOpacity == 1)
        let picked = model.pick(0, at: 1)
        #expect(picked && model.mounted && model.isAnimating)
        model.advance(at: 2, visible: true, reducedMotion: false)
        #expect(!model.mounted && !model.isAnimating && model.fieldScale == 1)
        model.advance(at: 3, visible: true, reducedMotion: true)
        model.focus(at: 3)
        model.advance(at: 3.075, visible: true, reducedMotion: true)
        #expect(
            abs(model.panelOpacity - 0.5) < 0.0001 && model.panelY == 0 && model.panelScale == 1)
        model.unmount(at: 3.1)
        #expect(!model.isAnimating && !model.mounted)
    }
    @Test func popupReversalStartsFromItsDisplayedOpacityScaleAndPosition() {
        var model = UIAsyncOptions(hasLoader: false)
        model.advance(at: 0, visible: true, reducedMotion: false)
        model.focus(at: 0)
        model.setOpen(false, at: 0.1)
        model.advance(at: 0.15, visible: true, reducedMotion: false)
        let opacity = model.panelOpacity, scale = model.panelScale, y = model.panelY
        model.focus(at: 0.15)
        #expect(
            abs(model.panelOpacity - opacity) < 0.00001 && abs(model.panelScale - scale) < 0.00001
                && abs(model.panelY - y) < 0.00001)
        model.advance(at: 1, visible: true, reducedMotion: false)
        #expect(!model.isAnimating && model.panelOpacity == 1 && model.panelY == 0)
    }
    @Test func customMessagesAndCreateCaptionsUseCachedNativeMeasurements() {
        var empty = UIAsyncOptions(hasLoader: false, emptyMessage: { "No inventory matches " + $0 })
        empty.input("a very long nonexistent inventory search", at: 0)
        empty.prepare(viewportHeight: 212, width: 100)
        #expect(
            empty.statusLines.count > 1 && empty.statusMessage.hasPrefix("No inventory matches"))
        let revision = empty.statusMetricRevision
        for i in 1...100 {
            empty.advance(at: Double(i), visible: false, reducedMotion: false)
            empty.prepare(viewportHeight: 212, width: 100)
        }
        #expect(empty.statusMetricRevision == revision)
        var create = UIAsyncOptions(hasLoader: false, creatable: true, createLabel: { "Add " + $0 })
        create.input("New", at: 0)
        #expect(create.list.first?.title == "Add New")
    }
    @Test func switchingToReducedMotionDuringExitKeepsItsFiniteOpacityClockAlive() {
        var model = UIAsyncOptions(hasLoader: false)
        model.advance(at: 0, visible: true, reducedMotion: false)
        model.focus(at: 0)
        model.advance(at: 0.5, visible: true, reducedMotion: false)
        model.setOpen(false, at: 1)
        model.advance(at: 1.02, visible: true, reducedMotion: true)
        #expect(
            model.mounted && model.panelOpacity > 0 && model.isAnimating
                && model.nextDeadline == nil)
        model.advance(at: 1.2, visible: true, reducedMotion: true)
        #expect(!model.mounted && model.panelOpacity == 0 && !model.isAnimating)
    }
    @Test func createOverrideThatResolvesToChosenValueDoesNotEmitAnUnchangedSelectionCallback() {
        var model = UIAsyncOptions(
            mode: .multiple, defaultOptions: [UIChoice(title: "Existing", value: "id")],
            value: ["id"], controlled: true, creatable: true)
        model.input("Another label", at: 0)
        _ = model.takeEffects()
        let index = model.list.firstIndex { $0.value == UIAsyncOptions.createValue }!
        let picked = model.pick(
            index, createdOption: UIChoice(title: "Another label", value: "id"), at: 0)
        let effects = model.takeEffects()
        #expect(picked && model.selection == ["id"] && model.query.isEmpty)
        #expect(
            !effects.contains {
                if case .selectionChanged = $0 { return true }
                return false
            })
        #expect(effects.contains(.inputChanged("")) && model.label(of: "id") == "Another label")
    }
    @Test func wrappedMultiChipFlightsRetainFullPointerBoundsUntilTheirPresentationSettles() {
        let choices = (0..<8).map { UIChoice(title: "Person \($0)", value: "p\($0)") }
        var
            model = UIAsyncOptions(
                mode: .multiple, defaultOptions: choices, value: choices.map(\.value)),
            layout = UIAsyncOptionsLayout()
        layout.prepare(model, width: 100, at: 0, visible: true, reducedMotion: false)
        model.remove("p0", at: 1)
        model.remove("p1", at: 1)
        layout.prepare(model, width: 100, at: 1, visible: true, reducedMotion: false)
        let held = layout.fieldHeight
        var list = DrawingList<ControlAction>(width: 100, height: held)
        UIAsyncOptionsDrawing.drawField(
            model, layout: layout, id: "m", in: Rect(0, 0, 100, held), label: "People",
            placeholder: "Search", into: &list)
        let buttons = list.hits.filter { $0.value.hasPrefix("m.remove.") }
        #expect(
            buttons.count == 6 && buttons.allSatisfy { $0.rect.height == 24 && $0.rect.width > 0 })
        layout.advance(at: 1.2, visible: true, reducedMotion: false)
        #expect(layout.fieldHeight == held)
        layout.advance(at: 1.5, visible: true, reducedMotion: false)
        #expect(layout.fieldHeight < held && !layout.isAnimating)
        let revision = layout.revision
        layout.prepare(model, width: 100, at: 2, visible: false, reducedMotion: false)
        #expect(layout.revision == revision)
    }
    @Test func chipPresenceFlipAndMetricsAreBoundedAndRetargetFromDisplayedRect() {
        var
            model = UIAsyncOptions(
                mode: .multiple,
                defaultOptions: [
                    UIChoice(title: "Long first", value: "a"),
                    UIChoice(title: "Second", value: "b"),
                ], value: ["a", "b"]), layout = UIAsyncOptionsLayout()
        layout.prepare(model, width: 200, at: 0, visible: true, reducedMotion: false)
        #expect(!layout.isAnimating)
        model.remove("a", at: 1)
        layout.prepare(model, width: 200, at: 1, visible: true, reducedMotion: false)
        #expect(layout.isAnimating && layout.chips.contains { $0.value == "a" && $0.exited != nil })
        layout.advance(at: 1.1, visible: true, reducedMotion: false)
        let displayed = layout.rect(layout.chips.first { $0.value == "b" }!)
        layout.prepare(model, width: 160, at: 1.1, visible: true, reducedMotion: false)
        #expect(layout.chips.first { $0.value == "b" }?.from == displayed)
        layout.advance(at: 2, visible: true, reducedMotion: false)
        let revision = layout.revision
        for i in 1...500 {
            layout.prepare(
                model, width: 160, at: 2 + Double(i), visible: false, reducedMotion: false)
        }
        #expect(!layout.isAnimating && layout.chips.count == 1 && layout.revision == revision)
    }
}
