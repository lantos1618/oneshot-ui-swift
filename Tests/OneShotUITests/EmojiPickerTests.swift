import Foundation
import Testing
import OneShotUI

struct EmojiPickerTests {
    @Test func curatedCatalogAndSparseKeywordSearchMatchPinnedData() {
        #expect(
            UIEmojiCatalog.categories.map(\.name) == [
                "Smileys", "Gestures", "Nature", "Food", "Objects",
            ])
        #expect(UIEmojiCatalog.categories.allSatisfy { $0.emoji.count == 32 })
        #expect(UIEmojiCatalog.all.count == 160 && Set(UIEmojiCatalog.all).count == 160)
        #expect(UIEmojiCatalog.all.first == "😀" && UIEmojiCatalog.all.last == "✅")
        var picker = UIEmojiPicker()
        picker.updateQuery(" \u{FEFF}YeS\n", at: 0)
        // Pinned w.includes(term) also matches “yes” inside the names' “eyes”.
        #expect(picker.results == ["😊", "😍", "👍", "👀", "✅"] && picker.status == "5 results")
        picker.updateQuery("koala", at: 1)
        #expect(picker.results.isEmpty && UIEmojiCatalog.name("🐨").contains("koala"))
        picker.updateQuery("🚀", at: 2)
        #expect(
            picker.results.isEmpty,
            "Unicode labels and the glyph itself must not expand the authored keyword dictionary")
        picker.updateQuery(" smile ", at: 3)
        #expect(picker.results == ["😀", "🙂", "😊"])
        picker.updateQuery(" not a keyword ", at: 4)
        #expect(
            picker.status == "No emoji found for “not a keyword”"
                && picker.announcement == picker.status)
    }
    @Test func categoryKeysLoopClearSearchAndLeaveOneCategoryTabStop() {
        var picker = UIEmojiPicker()
        picker.updateQuery("yes", at: 0)
        let left = picker.key(.left, from: .category(0), at: 1)
        #expect(left == .focus(.category(4)) && picker.category == 4 && picker.query.isEmpty)
        let right = picker.key(.right, from: .category(4), at: 2)
        let end = picker.key(.end, from: .category(0), at: 3)
        let home = picker.key(.home, from: .category(4), at: 4)
        #expect(
            right == .focus(.category(0)) && end == .focus(.category(4))
                && home == .focus(.category(0)))
        picker.prepare(width: 300)
        picker.updateQuery("yes", at: 5)
        picker.prepare(width: 300)
        var list = DrawingList<ControlAction>(width: 300, height: 400)
        picker.draw(in: Rect(0, 0, 300, picker.contentHeight), into: &list)
        let tabs = list.hits.filter { $0.accessibilityRole == .tab }
        #expect(tabs.count == 5 && tabs.allSatisfy { $0.accessibilityChecked == false })
        #expect(picker.navigationStops()["emoji.picker.categories"] == "emoji.picker.category.0")
    }
    @Test func gridRowEdgesAndHomeEndNeverWrap() {
        var picker = UIEmojiPicker()
        let right = picker.key(.right, from: .cell(.main, 7), at: 0)
        let left = picker.key(.left, from: .cell(.main, 8), at: 1)
        let down = picker.key(.down, from: .cell(.main, 31), at: 2)
        let home = picker.key(.home, from: .cell(.main, 13), at: 3)
        let end = picker.key(.end, from: .cell(.main, 13), at: 4)
        #expect(right == .focus(.cell(.main, 7)) && left == .focus(.cell(.main, 8)))
        #expect(
            down == .focus(.cell(.main, 31)) && home == .focus(.cell(.main, 8))
                && end == .focus(.cell(.main, 15)))
    }
    @Test func recentAndMainRowsLinkByColumnAndRetainRawStop() {
        var picker = UIEmojiPicker(recent: ["🚀", "❤️", "👍"])
        let down = picker.key(.down, from: .cell(.recent, 2), at: 0)
        let up = picker.key(.up, from: .cell(.main, 7), at: 1)
        #expect(down == .focus(.cell(.main, 2)) && up == .focus(.cell(.recent, 2)))
        _ = picker.focus(.cell(.main, 29), at: 2)
        picker.updateQuery("yes", at: 3)
        #expect(picker.focusOrder == [.category(0), .search, .cell(.main, 4)])
        picker.updateQuery("nothing matches", at: 4)
        #expect(picker.focusOrder == [.category(0), .search])
        picker.updateQuery("", at: 5)
        #expect(picker.focusOrder.last == .cell(.main, 29))
    }
    @Test func searchEditingAndMarkedCommandsRemainNative() {
        var picker = UIEmojiPicker()
        picker.updateQuery("yes", isComposing: true, at: 0)
        let escape = picker.key(.escape, from: .search, at: 1)
        let pick = picker.activate(.cell(.main, 0), at: 1)
        #expect(escape == nil && pick == nil)
        picker.updateQuery("yes", isComposing: false, at: 2)
        let enter = picker.key(.enter, from: .search, at: 2),
            arrow = picker.key(.down, from: .search, at: 2)
        let close = picker.key(.escape, from: .search, at: 2)
        #expect(enter == nil && arrow == nil && close == .close)
        let selected = picker.key(.space, from: .cell(.main, 1), at: 2)
        #expect(selected == .pick("😍"))
    }
    @Test func insertionUsesUtf16CaretAndPreservesWholeEmojiGraphemes() {
        var input = UIEmojiInput()
        input.update(text: "A👩🏽‍💻B", selection: NSRange(location: 1, length: "👩🏽‍💻".utf16.count), at: 0)
        let result = input.pick("✌️", at: 0)
        #expect(
            result?.edit.text == "A✌️B" && result?.edit.selection == NSRange(location: 3, length: 0))
        input.update(text: "A👩🏽‍💻B", selection: NSRange(location: 3, length: 0), at: 1)
        let appended = input.pick("🚀", at: 1)
        #expect(appended?.edit.text == "A👩🏽‍💻🚀B")
        #expect(appended?.edit.selection.location == 1 + "👩🏽‍💻🚀".utf16.count)
        input.update(text: "🇺🇸Z", selection: NSRange(location: 1, length: 1), at: 2)
        let flag = input.pick("❤️", at: 2)
        #expect(flag?.edit.text == "❤️Z" && flag?.edit.selection.location == 2)
    }
    @Test func genuineMarkedInputCannotBeReplacedByPickerOrEscape() {
        var input = UIEmojiInput()
        input.update(
            text: "に", selection: NSRange(location: 1, length: 0), isComposing: true, at: 0)
        let open = input.setOpen(true, at: 1), pick = input.pick("😀", at: 1),
            escape = input.dismiss(.escape, at: 1)
        #expect(
            open == nil && pick == nil && escape == nil && input.text == "に"
                && input.reactions.isEmpty)
        input.update(text: "日", selection: NSRange(location: 1, length: 0), at: 2)
        let chosen = input.pick("😀", at: 2)
        #expect(chosen?.edit.text == "日😀")
    }
    @Test func recentHasEightUniqueLatestPicksWhileReactionOrderIsFirstInsertion() {
        var input = UIEmojiInput()
        for (index, emoji) in ["😀", "👍", "🚀", "❤️", "🔥", "🎉", "🐶", "🍕", "✅"].enumerated() {
            _ = input.pick(emoji, at: Double(index))
        }
        _ = input.pick("👍", at: 10)
        #expect(input.recent == ["👍", "✅", "🍕", "🐶", "🎉", "🔥", "❤️", "🚀"])
        #expect(input.reactions.map(\.emoji) == ["😀", "👍", "🚀", "❤️", "🔥", "🎉", "🐶", "🍕", "✅"])
        #expect(input.reactions[1].count == 2)
        let text = input.text, recent = input.recent
        input.unreact("👍", at: 11)
        input.unreact("😀", at: 12)
        #expect(input.reactions.first?.emoji == "👍" && input.reactions.first?.count == 1)
        #expect(
            input.text == text && input.recent == recent,
            "Unreact never removes inserted text or recent history")
    }
    @Test func newMountAutofocusAndDismissalEffectsMatchSource() {
        var input = UIEmojiInput()
        input.advance(at: 0, visible: true, reducedMotion: true)
        let focus = input.setOpen(true, at: 0)
        #expect(focus == .picker(.search) && input.isOpen)
        let outside = input.dismiss(.outside, at: 1)
        #expect(outside == nil && input.isPresented)
        input.advance(at: 1.2, visible: true, reducedMotion: true)
        #expect(!input.isPresented)
        let coarse = input.setOpen(true, at: 2, coarse: true)
        #expect(coarse == nil)
        let escape = input.dismiss(.escape, at: 3)
        #expect(escape == .trigger && !input.isOpen)
    }
    @Test func rapidReopenRetainsMountedSearchButCompletedExitResetsIt() {
        var input = UIEmojiInput()
        input.advance(at: 0, visible: true, reducedMotion: false)
        _ = input.setOpen(true, at: 0)
        input.advance(at: 0.4, visible: true, reducedMotion: false)
        input.updateSearch("yes", at: 0.4)
        _ = input.dismiss(.outside, at: 0.4)
        input.advance(at: 0.45, visible: true, reducedMotion: false)
        let before = input.popupOpacity
        let focus = input.setOpen(true, at: 0.45)
        #expect(
            focus == nil && input.picker.query == "yes"
                && abs(before - input.popupOpacity) < 0.000001)
        input.advance(at: 1, visible: true, reducedMotion: false)
        _ = input.dismiss(.outside, at: 1)
        input.advance(at: 1.2, visible: true, reducedMotion: false)
        let fresh = input.setOpen(true, at: 1.2)
        #expect(
            fresh == .picker(.search) && input.picker.query.isEmpty && input.picker.category == 0)
    }
    @Test func reducedAndHiddenMotionsSettleWithoutReplayOrIdleDeadlines() {
        var input = UIEmojiInput()
        input.advance(at: 0, visible: true, reducedMotion: false)
        _ = input.setOpen(true, at: 0)
        input.setTriggerPressed(true, at: 0)
        input.advance(at: 0.04, visible: false, reducedMotion: false)
        #expect(
            !input.isAnimating && input.popupOpacity == 1 && input.triggerScale == 0.85
                && input.nextDeadline == nil)
        input.advance(at: 0.05, visible: true, reducedMotion: false)
        #expect(!input.isAnimating && input.popupOpacity == 1)
        _ = input.dismiss(.outside, at: 0.05)
        input.advance(at: 0.06, visible: true, reducedMotion: true)
        #expect(input.isPresented && input.isAnimating && input.popupScale == 1)
        input.advance(at: 0.2, visible: true, reducedMotion: true)
        input.advance(at: 0.21, visible: true, reducedMotion: false)
        #expect(!input.isPresented && !input.isAnimating)
    }
    @Test func reducedPopupKeepsSource150And100MillisecondFadesWithoutTravel() {
        var input = UIEmojiInput()
        input.advance(at: 0, visible: true, reducedMotion: true)
        _ = input.setOpen(true, at: 0)
        #expect(input.popupOpacity == 0 && input.popupScale == 1 && input.isAnimating)
        input.advance(at: 0.075, visible: true, reducedMotion: true)
        #expect(abs(input.popupOpacity - 0.5) < 0.000001 && input.popupScale == 1)
        let anchor = Rect(20, 40, 294, 36), viewport = Rect(0, 0, 334, 600),
            popup = input.preparePopup(anchor: anchor, viewport: viewport)
        #expect(popup?.offsetY == 0)
        input.advance(at: 0.2, visible: true, reducedMotion: true)
        _ = input.dismiss(.outside, at: 0.2)
        input.advance(at: 0.25, visible: true, reducedMotion: true)
        #expect(
            input.isPresented && input.isAnimating && input.popupOpacity > 0
                && input.popupOpacity < 1 && input.popupScale == 1)
        input.advance(at: 0.31, visible: true, reducedMotion: true)
        #expect(!input.isPresented && !input.isAnimating)
    }
    @Test func wrappedReactionFlightsRetainFullActiveHitsAndReleaseHeightWhenSettled() {
        var input = UIEmojiInput()
        let emoji = ["😀", "👍", "🚀", "❤️", "🔥", "🎉", "🐶", "🍕"]
        for value in emoji { _ = input.pick(value, at: 0) }
        input.prepare(width: 100)
        let before = input.contentHeight
        input.advance(at: 1, visible: true, reducedMotion: false)
        input.unreact("😀", at: 1)
        input.unreact("👍", at: 1)
        input.prepare(width: 100)
        let during = input.contentHeight
        #expect(input.isAnimating && during >= before)
        var list = DrawingList<ControlAction>(width: 100, height: during)
        input.draw(in: Rect(0, 0, 100, during), into: &list)
        let active = list.hits.filter { $0.value.hasPrefix("forms.emoji.reaction.") }
        #expect(
            active.count == 6 && active.allSatisfy { $0.rect.height == 23 && $0.rect.width > 0 })
        #expect(active.allSatisfy { Rect(0, 0, 100, during).contains($0.rect) })
        input.advance(at: 1.2, visible: true, reducedMotion: false)
        #expect(input.isAnimating && input.contentHeight == during)
        let revision = input.layoutRevision
        input.advance(at: 1.5, visible: true, reducedMotion: false)
        #expect(
            !input.isAnimating && input.contentHeight < during && input.layoutRevision > revision)
        let settledRevision = input.layoutRevision
        input.prepare(width: 100)
        #expect(
            input.layoutRevision == settledRevision,
            "Settling presentation extent does not remeasure unchanged rows")
    }
    @Test func firstChipIsSettledLaterChipsAndCountsHaveFiniteEffects() {
        var input = UIEmojiInput()
        input.advance(at: 0, visible: true, reducedMotion: false)
        _ = input.pick("👍", at: 0)
        #expect(input.reactionPresentation["👍"]?.opacity == 1)
        _ = input.pick("🚀", at: 0)
        #expect(input.reactionPresentation["🚀"]?.opacity == 0 && input.isAnimating)
        input.advance(at: 0.4, visible: true, reducedMotion: false)
        _ = input.pick("👍", at: 0.4)
        #expect(input.reactionPresentation["👍"]?.countOffset == -1)
        input.unreact("🚀", at: 0.4)
        #expect(input.reactionPresentation["🚀"] != nil)
        input.advance(at: 1, visible: true, reducedMotion: false)
        #expect(input.reactionPresentation["🚀"] == nil && !input.isAnimating)
        input.unreact("👍", at: 1)
        input.unreact("👍", at: 1)
        #expect(input.reactions.isEmpty && input.reactionPresentation.isEmpty)
    }
    @Test func staleAndNonfiniteInputClocksCannotEditOrReopen() {
        var input = UIEmojiInput()
        input.advance(at: 10, visible: true, reducedMotion: true)
        input.update(text: "stale", selection: NSRange(location: 0, length: 0), at: 9)
        let stale = input.pick("😀", at: 9), nan = input.setOpen(true, at: .nan)
        input.advance(at: .infinity, visible: false, reducedMotion: false)
        #expect(
            stale == nil && nan == nil && input.text.isEmpty && input.lastTime == 10
                && input.visible)
    }
    @Test func popupFlipsOncePerOpenAndRequestsPageRevealWhenNeitherSideFits() {
        var input = UIEmojiInput()
        input.advance(at: 0, visible: true, reducedMotion: true)
        _ = input.setOpen(true, at: 0)
        let viewport = Rect(0, 0, 500, 600), anchor = Rect(200, 500, 250, 36)
        let up = input.preparePopup(anchor: anchor, viewport: viewport)
        #expect(up?.side == .top && up?.bounds.y == 500 - 8 - input.picker.contentHeight)
        input.updateSearch("no matches", at: 1)
        let retained = input.preparePopup(anchor: Rect(200, 150, 250, 36), viewport: viewport)
        #expect(retained?.side == .top, "Search changes and scroll do not flip a mounted popup")
        _ = input.dismiss(.outside, at: 2)
        _ = input.setOpen(true, at: 2)
        let tight = input.preparePopup(
            anchor: Rect(0, 70, 180, 36), viewport: Rect(0, 0, 220, 160), coarse: true)
        #expect(
            tight?.side == .bottom && tight?.needsPageReveal == true && tight?.bounds.width == 188)
        input.acknowledgePageReveal()
        let acknowledged = input.popup(anchor: Rect(0, 70, 180, 36), viewport: Rect(0, 0, 220, 160))
        #expect(acknowledged?.needsPageReveal == false)
    }
    @Test func gridScrollingContainsBoundaryAndRevealsFocusedOffscreenCell() {
        var picker = UIEmojiPicker()
        picker.prepare(width: 300, viewportHeight: 180, coarse: true)
        let end = picker.focus(.cell(.main, 31), at: 0)
        #expect(end == .focus(.cell(.main, 31)) && picker.mainScroll > 0)
        let bottom = picker.scrollMain(by: 1000), boundary = picker.scrollMain(by: 1)
        #expect(bottom && boundary)
        picker.prepare(width: 300, viewportHeight: 800, coarse: true)
        #expect(picker.mainScroll == 0)
        let ordinary = picker.scrollMain(by: 1)
        #expect(!ordinary)
    }
    @Test func unchangedHiddenPrepareReusesMeasuredLayoutAndCellNames() {
        var input = UIEmojiInput()
        _ = input.pick("❤️", at: 0)
        input.prepare(width: 294)
        let anchor = Rect(20, 40, 294, 36), viewport = Rect(0, 0, 334, 600)
        _ = input.setOpen(true, at: 0)
        _ = input.preparePopup(anchor: anchor, viewport: viewport)
        let inputRevision = input.layoutRevision, pickerRevision = input.picker.layoutRevision
        for _ in 0..<500 {
            input.advance(at: 0, visible: false, reducedMotion: false)
            input.prepare(width: 294)
            _ = input.preparePopup(anchor: anchor, viewport: viewport)
        }
        #expect(
            input.layoutRevision == inputRevision && input.picker.layoutRevision == pickerRevision
                && !input.isAnimating)
    }
    @Test func allCellsKeepFullAccessibleNamesInSourceOrderIncludingOffscreen() {
        var picker = UIEmojiPicker(recent: ["❤️"])
        picker.prepare(width: 188, viewportHeight: 160, coarse: true)
        var list = DrawingList<ControlAction>(width: 188, height: 400)
        picker.draw(id: "p", in: Rect(0, 0, 188, picker.contentHeight), into: &list)
        let cells = list.hits.filter { $0.value.hasPrefix("p.main.") }
        #expect(
            cells.count == 32
                && cells.map(\.accessibilityLabel)
                    == picker.results.map { Optional(UIEmojiCatalog.name($0)) }
        )
        #expect(
            cells.contains {
                $0.accessibilityOnly == true && $0.rect.width == 0 && $0.accessibilityHidden != true
            })
        #expect(
            list.hits.filter {
                $0.accessibilityRole == .group || $0.accessibilityRole == .staticText
            }.allSatisfy { !$0.acceptsInput })
        #expect(list.hits.first { $0.value == "p.recent.0" }?.accessibilityLabel == "red heart")
        #expect(list.hits.first { $0.value == "p.search" }?.accessibilityHidden == true)
        let navigation = UICompositeNavigation.collapsing(
            list.hits, stops: picker.navigationStops(id: "p"))
        #expect(
            navigation.filter { $0.keyboardID == "p.categories" }.count == 1
                && navigation.filter { $0.keyboardID == "p.grid" }.count == 1)
    }
    @Test func popupEmitsTransformedBackdropAndNativeSearchGeometry() {
        var input = UIEmojiInput()
        input.advance(at: 0, visible: true, reducedMotion: false)
        _ = input.setOpen(true, at: 0)
        let anchor = Rect(20, 40, 294, 36), viewport = Rect(0, 0, 334, 600)
        _ = input.preparePopup(anchor: anchor, viewport: viewport)
        input.advance(at: 0.05, visible: true, reducedMotion: false)
        let popup = input.popup(anchor: anchor, viewport: viewport)
        var list = DrawingList<ControlAction>(width: 334, height: 600)
        input.drawPopup(anchor: anchor, viewport: viewport, into: &list)
        let backdrops = list.commands.compactMap { command -> (Rect, Double)? in
            if case .backdrop(let rect, _, let opacity) = command { return (rect, opacity) }
            return nil
        }
        #expect(backdrops.count == 1 && backdrops.first?.1 == popup?.opacity)
        #expect(
            popup?.searchEditor.width == max(0, (popup?.bounds.width ?? 0) - 40)
                * (popup?.scale ?? 0))
        #expect(
            list.hits.contains {
                $0.value == "forms.emoji.picker.search" && $0.accessibilityHidden == true
            })
    }
    @Test func pickerActivationReturnsOneNativeEditAndClosesWithoutLosingRecents() {
        var input = UIEmojiInput()
        input.advance(at: 0, visible: true, reducedMotion: true)
        _ = input.setOpen(true, at: 0)
        let effect = input.activatePicker(.cell(.main, 0), at: 0)
        if case .some(.edit(let edit, let focus)) = effect {
            #expect(edit.text == "😀" && edit.selection.location == 2 && focus == .editor)
        } else {
            Issue.record("Expected one native edit effect")
        }
        #expect(!input.isOpen && input.recent == ["😀"] && input.reactions.first?.count == 1)
        let repeated = input.activatePicker(.cell(.main, 0), at: 0)
        #expect(repeated == nil, "A closed picker cannot deliver a stale AX/pointer selection")
    }
}
