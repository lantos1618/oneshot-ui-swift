import Foundation
import Testing
import OneShotUI

@Suite("ShortcutSheet pinned display and dialog contracts") struct ShortcutSheetTests {
    let groups: [UIShortcutGroup] = [
        .init(
            "General", items: [.init("Command palette", ["⌘", "K"]), .init("Shortcuts", ["?"])]),
        .init("Navigation", items: [.init("Go to inbox", ["G", "I"])]),
        .init("Editing", items: [.init("Save", ["⌘", "S"])]),
    ]
    let viewport = Rect(0, 0, 900, 700), anchor = Rect(20, 30, 80, 24)
    @Test func inlineDefaultAndExplicitColumnsFollowViewportBreakpoint() {
        let one = UIShortcutSheet(groups: groups), two = UIShortcutSheet(groups: groups, columns: 2)
        let defaultWide = one.measure(width: 600, viewportWidth: 900),
            wide = two.measure(width: 600, viewportWidth: 640),
            narrow = two.measure(width: 600, viewportWidth: 639)
        #expect(defaultWide.columnCount == 1 && wide.columnCount == 2 && narrow.columnCount == 1)
        #expect(wide.sections[0].bounds.y == wide.sections[1].bounds.y)
        #expect(wide.sections[2].bounds.y > wide.sections[0].bounds.y)
        #expect(defaultWide.height == narrow.height && wide.height < defaultWide.height)
        let row = wide.sections[0].rows[0]
        #expect(row.keyRects.count == 2 && row.keyRects[0].x < row.keyRects[1].x)
        #expect(
            abs(row.keyRects[1].x + row.keyRects[1].width - wide.sections[0].bounds.width) < 0.001)
        #expect(!wide.sections[0].rows.last!.separator)
    }
    @Test func inlineSectionsAndBindingsAreReadableButNeverKeyboardTargets() throws {
        let model = UIShortcutSheet(groups: groups),
            layout = model.measure(width: 300, viewportWidth: 900)
        var list = DrawingList<ControlAction>(width: 300, height: layout.height)
        model.draw(layout: layout, id: "sheet", in: Rect(0, 0, 300, layout.height), into: &list)
        #expect(
            list.hits.filter { $0.accessibilityRole == .group }.map(\.accessibilityLabel) == [
                "General", "Navigation", "Editing",
            ])
        #expect(
            list.hits.allSatisfy {
                $0.accessibilityOnly == true && $0.keyboardID == nil && !$0.acceptsInput
            })
        #expect(list.hits.contains { $0.accessibilityLabel == "Command palette: ⌘ K" })
        let first = try #require(
            list.commands.first {
                if case .centerText(_, "⌘", 11, _, true) = $0 { return true }
                return false
            })
        if case .centerText(_, let text, _, _, let mono) = first { #expect(text == "⌘" && mono) }
    }
    @Test func controlledRequestsWaitForOwnerAndCloseAutofocusIsOnlyTabStop() {
        var model = UIShortcutSheetDialog(groups: groups)
        model.prepare(anchor: anchor, viewport: viewport, at: 0)
        let opened = model.activate("shortcuts.trigger", at: 0), requests = model.takeEffects()
        #expect(
            opened && !model.open && requests.contains(.openChanged(owner: "shortcuts", open: true))
        )
        model.synchronizeOpen(true, at: 0)
        let focus = model.takeEffects().compactMap {
            if case .focus(let r) = $0 { return r.id }
            return nil
        }
        #expect(
            model.open && focus == ["shortcuts.close"]
                && model.root.focusCandidates == ["shortcuts.close"])
        let tab = model.key("Tab", focused: "outside.field", at: 0.1, modifiers: [.shift]),
            tabEffects = model.takeEffects()
        #expect(
            tab
                && tabEffects.contains {
                    if case .focus(let r) = $0 { return r.id == "shortcuts.close" }
                    return false
                })
        let escape = model.key("Escape", at: 0.2), closeRequests = model.takeEffects()
        #expect(
            escape && model.open
                && closeRequests.contains(.openChanged(owner: "shortcuts", open: false)))
        model.synchronizeOpen(false, at: 0.2)
        let restore = model.takeEffects().contains {
            if case .restoreFocus(let r) = $0 { return r.id == "shortcuts.trigger" }
            return false
        }
        #expect(restore && !model.open && model.mounted)
        model.prepare(anchor: anchor, viewport: viewport, at: 0.41)
        #expect(!model.mounted && !model.isAnimating && model.nextDeadline == nil)
    }
    @Test func optionalQuestionMarkIgnoresFieldsComposingReservedModifiersAndPreventedEvents() {
        var model = UIShortcutSheetDialog(groups: groups, hotkey: true)
        model.prepare(anchor: anchor, viewport: viewport, at: 0)
        let editing = model.key("?", at: 0, isEditing: true),
            composing = model.key("?", at: 0, isComposing: true)
        let command = model.key("?", at: 0, modifiers: [.command]),
            prevented = model.key("?", at: 0, defaultPrevented: true)
        let listed = model.key("K", at: 0), effects = model.takeEffects()
        #expect(!editing && !composing && !command && !prevented && !listed && effects.isEmpty)
        let toggle = model.key("?", at: 0, modifiers: [.shift]), request = model.takeEffects()
        #expect(toggle && request == [.openChanged(owner: "shortcuts", open: true)])
        model.synchronizeOpen(true, at: 0)
        _ = model.takeEffects()
        let close = model.key("?", at: 0), closeRequest = model.takeEffects()
        #expect(
            close && model.open && closeRequest == [.openChanged(owner: "shortcuts", open: false)])
        var disabled = UIShortcutSheetDialog(groups: groups)
        disabled.prepare(anchor: anchor, viewport: viewport, at: 0)
        let off = disabled.key("?", at: 0)
        #expect(!off)
    }
    @Test func defaultDialogIs640WithResponsiveColumnsAndSafeScrollableClose() {
        var model = UIShortcutSheetDialog(groups: groups, open: true)
        model.prepare(anchor: anchor, viewport: viewport, at: 0)
        #expect(model.root.panel.width == 640 && model.root.content.sheetLayout?.columnCount == 2)
        #expect(
            model.root.content.sheetLayout?.sections.map(\.title) == [
                "General", "Navigation", "Editing",
            ])
        model.prepare(anchor: anchor, viewport: Rect(0, 0, 320, 160), at: 1, coarse: true)
        #expect(
            model.root.panel.x == 16 && model.root.panel.width == 288
                && model.root.panel.height <= 128)
        #expect(model.root.content.sheetLayout?.columnCount == 1 && model.root.maximumScroll > 0)
        let tab = model.key("Tab", at: 1),
            close = model.root.presentedRect(model.root.content.close)
        #expect(
            tab && close.width > 0 && close.height > 0 && close.y >= 16
                && close.y + close.height <= 144)
        #expect(model.root.content.close.height == 32)
    }
    @Test func modalPaintContainsGlassAndSemanticDialogAndExitRemovesAllHits() {
        var model = UIShortcutSheetDialog(groups: groups, open: true)
        model.prepare(anchor: anchor, viewport: viewport, at: 0)
        model.prepare(anchor: anchor, viewport: viewport, at: 1)
        var list = DrawingList<ControlAction>(width: 900, height: 700)
        model.draw(into: &list)
        #expect(
            list.hits.contains {
                $0.value == "shortcuts.panel" && $0.accessibilityRole == .dialog
                    && $0.accessibilityModal == true
                    && $0.accessibilityLabel == "Keyboard shortcuts"
            })
        #expect(list.hits.contains { $0.value == "shortcuts.outside" && $0.rect == viewport })
        #expect(
            list.hits.filter { $0.accessibilityRole == .button }.map(\.value) == ["shortcuts.close"]
        )
        #expect(
            list.commands.contains {
                if case .backdrop(let bounds, _, let opacity) = $0 {
                    return bounds == model.modalBounds && opacity == 1
                }
                return false
            })
        #expect(
            list.commands.allSatisfy {
                if case .layer(let layer) = $0 {
                    return !layer.commands.contains {
                        if case .backdrop = $0 { return true }
                        return false
                    }
                }
                return true
            })
        model.synchronizeOpen(false, at: 1)
        var exiting = DrawingList<ControlAction>(width: 900, height: 700)
        model.draw(into: &exiting)
        #expect(model.mounted && exiting.hits.isEmpty && !exiting.commands.isEmpty)
    }
    @Test func hiddenAndReducedMotionHaveFiniteDeadlinesAndUnmountRejectsLateInput() {
        var model = UIShortcutSheetDialog(groups: groups, open: true)
        model.prepare(anchor: anchor, viewport: viewport, at: 10, reducedMotion: true)
        #expect(model.isAnimating && model.nextDeadline == 10.15)
        model.prepare(anchor: anchor, viewport: viewport, at: 10.2, reducedMotion: true)
        #expect(!model.isAnimating && model.nextDeadline == nil)
        model.prepare(anchor: anchor, viewport: viewport, at: 11, available: false)
        #expect(model.open && !model.isAnimating && model.nextDeadline == nil)
        model.unmount(at: 12)
        let late = model.activate("shortcuts.trigger", at: 13)
        #expect(!late && !model.mounted && !model.open)
    }
}
