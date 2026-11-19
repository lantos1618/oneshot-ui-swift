import Foundation
import CoreText
import Testing
import OneShotUI

struct ToolbarLinksTests {
    @Test func coarseLinkMenuUsesFortyPointRowsAndVerticallyCenteredCaptions() {
        var model = links()
        model.prepare(width: 294, coarse: true)
        model.advance(at: 0, visible: true, reducedMotion: true)
        model.setOpen(true, at: 0)
        var list = DrawingList<ControlAction>(width: 294, height: 500)
        model.drawMenu(
            id: "links", in: Rect(0, 0, 294, 200), viewport: Rect(0, 0, 294, 500), into: &list)
        let rows = list.hits.filter { $0.accessibilityRole == .menuItem }
        #expect(rows.count == 3 && rows.allSatisfy { $0.rect.height >= 40 })
        for (index, title) in ["Inbox", "Projects", "Reports"].enumerated() {
            let text = list.commands.compactMap { command -> Rect? in
                if case .text(let r, let value, _, _, _) = command, value == title { return r }
                return nil
            }.first
            #expect(text != nil)
            if let text, rows.indices.contains(index) {
                #expect(
                    abs(
                        text.y + text.height / 2
                            - (rows[index].rect.y + rows[index].rect.height / 2)) < 1)
            }
        }
    }
    func group(single: Bool = true, deselectable: Bool = false) -> UIToggleGroup {
        UIToggleGroup(
            "Choice",
            items: [
                .init("a", .init("Alpha")), .init("off", .init("Disabled"), enabled: false),
                .init("b", .init("Beta")), .init("c", .init("Gamma")),
            ], selection: single ? .single(deselectable: deselectable) : .multiple, values: ["a"])
    }
    func toolbar() -> UIToolbar {
        let g = group()
        return UIToolbar(
            "Formatting",
            items: [
                .init("pin", .init("Pin"), kind: .toggle),
                .init("a", .init("Alpha"), kind: .toggleItem(group: "g", value: "a")),
                .init("sep", .init(""), kind: .separator),
                .init("off", .init("Disabled"), enabled: false),
                .init("b", .init("Beta"), kind: .toggleItem(group: "g", value: "b")),
                .init(
                    "link", .init("Docs"),
                    kind: .link(.init("docs", .init("Docs"), href: "#docs", behavior: .router))),
            ], groups: ["g": g], pressed: ["pin"])
    }
    func links() -> UILinkButtonGroup {
        UILinkButtonGroup(
            links: [
                .init("pricing", .init("See pricing"), href: "#pages", behavior: .router),
                .init("docs", .init("Docs"), href: "#navigation"),
            ],
            menuLinks: ["Inbox", "Projects", "Reports"].map {
                .init($0.lowercased(), .init($0), href: "#" + $0.lowercased(), behavior: .router)
            })
    }
    @Test func focusStepSkipsDisabledItemsRespectsOrientationLoopAndModifiers() {
        let items = [UIRovingToolbar.Item("a"), .init("disabled", enabled: false), .init("b")]
        #expect(UIRovingToolbar.destination(.right, items: items, focused: "a") == "b")
        #expect(UIRovingToolbar.destination(.left, items: items, focused: "a") == "b")
        #expect(UIRovingToolbar.destination(.right, items: items, focused: "b", loop: false) == "b")
        #expect(UIRovingToolbar.destination(.right, items: items, focused: nil) == "a")
        #expect(UIRovingToolbar.destination(.left, items: items, focused: nil) == "b")
        #expect(UIRovingToolbar.destination(.right, items: items, focused: "disabled") == "b")
        #expect(UIRovingToolbar.destination(.down, items: items, focused: "a") == nil)
        #expect(
            UIRovingToolbar.destination(.down, items: items, focused: "a", orientation: .vertical)
                == "b")
        #expect(
            UIRovingToolbar.destination(.end, items: items, focused: "a", modifiers: .command)
                == nil)
        #expect(UIRovingToolbar.destination(.tab, items: items, focused: "a") == nil)
        #expect(
            UIRovingToolbar.destination(.right, items: [.init("off", enabled: false)], focused: nil)
                == nil)
    }
    @Test func standaloneSingleArrowsSelectAndSelectedClickClearsOnlyWhenDeselectable() {
        var g = group()
        g.focus("a")
        let next = g.key(.right, at: 0)
        #expect(next?.values == ["b"] && g.focused == "b")
        let unchanged = g.activate("b", at: 0)
        #expect(unchanged == nil && g.values == ["b"])
        var clearable = group(deselectable: true)
        let cleared = clearable.activate("a", at: 0)
        #expect(cleared?.values == [] && clearable.values.isEmpty)
        let disabled = g.activate("off", at: 0)
        #expect(disabled == nil && g.values == ["b"])
    }
    @Test func multipleGroupArrowsOnlyFocusAndActivationPreservesClickOrder() {
        var g = group(single: false)
        g.focus("a")
        let moved = g.key(.right, at: 0)
        #expect(moved == nil && g.focused == "b" && g.values == ["a"])
        let toggled = g.key(.space, at: 0)
        #expect(toggled?.values == ["a", "b"])
        _ = g.activate("a", at: 0)
        _ = g.activate("c", at: 0)
        #expect(g.values == ["b", "c"])
    }
    @Test func disabledAndControlledGroupsKeepSelectionWithoutInventedCallbacks() {
        var g = group()
        g.configure(items: g.items, enabled: false)
        let ignored = g.activate("b", at: 1)
        #expect(ignored == nil && g.tabStop == nil && g.values == ["a"])
        g.synchronize(values: ["b", "c"], at: 2)
        #expect(g.values == ["b"])
        g.synchronize(values: ["a"], at: 1)
        #expect(g.values == ["b"])
    }
    @Test func toolbarSpansGroupsAndMovesFocusWithoutSelectingThem() {
        var t = toolbar()
        t.focus("pin")
        _ = t.key(.right, at: 0)
        _ = t.key(.right, at: 0)
        #expect(t.focused == "b" && t.groups["g"]?.values == ["a"])
        let selected = t.key(.space, at: 0)
        #expect(selected == .group("g", ["b"]))
        _ = t.key(.end, at: 0)
        #expect(t.tabStop == "link")
        let tab = t.key(.tab, at: 0)
        #expect(tab == nil && t.tabStop == "link")
        let editing = t.key(.home, at: 0, editing: true)
        #expect(editing == nil && t.tabStop == "link")
    }
    @Test func toolbarReconfigurationClampsEnabledIndexAndKeepsDisabledMetadata() {
        var t = toolbar()
        t.focus("b")
        t.configure(
            items: [
                .init("only", .init("Only")), .init("disabled", .init("Disabled"), enabled: false),
            ], groups: [:], pressed: [], at: 1)
        #expect(t.tabStop == "only")
        let disabled = t.activate("disabled", at: 1)
        #expect(disabled == nil)
    }
    @Test func toolbarAndToggleEffectsSettleHiddenAndReducedWithoutReplay() {
        var t = toolbar()
        t.advance(at: 0, visible: true, reducedMotion: false)
        _ = t.activate("pin", at: 0)
        #expect(t.isAnimating)
        t.advance(at: 0.05, visible: false, reducedMotion: false)
        #expect(!t.isAnimating && t.nextDeadline == nil)
        t.advance(at: 1, visible: true, reducedMotion: false)
        #expect(!t.isAnimating)
        var g = group()
        g.advance(at: 0, visible: true, reducedMotion: false)
        _ = g.activate("b", at: 0)
        #expect(g.isAnimating)
        g.advance(at: 0.05, visible: true, reducedMotion: true)
        g.advance(at: 0.06, visible: true, reducedMotion: false)
        #expect(!g.isAnimating && g.nextDeadline == nil)
    }
    @Test func groupMeasurementsMatchTheSharedButtonTextAndIconInsets() {
        let title = "A deliberately longer caption"
        var g = UIToggleGroup(
            "Long", items: [.init("long", .init(title, icon: .settings))], selection: .multiple)
        g.prepare(width: 600)
        let measured = CTLineGetTypographicBounds(
            CTLineCreateWithAttributedString(
                TextTypography.attributed([.init(title, .text)], size: 12)), nil, nil, nil)
        #expect(g.contentSize.width >= measured + 44)
        var list = DrawingList<ControlAction>(width: 600, height: 100)
        g.draw(id: "long", in: Rect(0, 0, 600, 40), into: &list)
        #expect(
            list.commands.contains {
                if case .centerText(let r, let text, _, _, _) = $0 {
                    return text == title && r.width >= measured
                }
                return false
            })
    }
    @Test func repeatedPrepareAndDrawKeepCachedMetricsAndBoundedHits() {
        var t = toolbar()
        t.prepare(width: 224)
        let revision = t.layoutRevision
        for i in 0..<100 {
            t.advance(at: Double(i), visible: false, reducedMotion: false)
            t.prepare(width: 224)
        }
        #expect(t.layoutRevision == revision)
        var list = DrawingList<ControlAction>(width: 224, height: 500)
        let bounds = Rect(0, 0, 224, t.contentHeight)
        t.draw(id: "tools", in: bounds, into: &list)
        #expect(list.hits.allSatisfy { bounds.contains($0.rect) })
        var clips = 0
        for command in list.commands {
            if case .clip = command { clips += 1 }
            if case .unclip = command { clips -= 1 }
            #expect(clips >= 0)
        }
        #expect(clips == 0)
    }
    @Test func toolbarDrawExportsRealContainerToggleRadioAndLinkSemantics() {
        var t = toolbar()
        t.prepare(width: 400)
        var list = DrawingList<ControlAction>(width: 400, height: 200)
        t.draw(id: "tools", in: Rect(0, 0, 400, t.contentHeight), into: &list)
        #expect(list.hits.contains { $0.accessibilityRole == .toolbar && !$0.acceptsInput })
        #expect(list.hits.contains { $0.accessibilityRole == .radioGroup && !$0.acceptsInput })
        #expect(list.hits.first { $0.value == "tools.pin" }?.accessibilityPressed == true)
        #expect(list.hits.first { $0.value == "tools.pin" }?.accessibilityRole == .toggleButton)
        #expect(list.hits.first { $0.value == "tools.a" }?.accessibilityChecked == true)
        #expect(list.hits.first { $0.value == "tools.link" }?.accessibilityRole == .link)
        #expect(list.hits.first { $0.value == "tools.link" }?.accessibilityURL == "#docs")
        #expect(
            list.hits.contains {
                $0.value == "tools.off" && $0.accessibilityEnabled == false && !$0.acceptsInput
            })
    }
    @Test func compositeNavigationHasOneStopAndLeavesUncheckedFocusedRadioNavigable() {
        var t = toolbar()
        t.focus("b")
        t.prepare(width: 500)
        var list = DrawingList<ControlAction>(width: 500, height: 200)
        list.hits.append(ControlRegion(Rect(0, 0, 10, 10), .choose, "before"))
        t.draw(id: "tools", in: Rect(0, 20, 500, t.contentHeight), into: &list)
        list.hits.append(ControlRegion(Rect(0, 150, 10, 10), .choose, "after"))
        let stops = UICompositeNavigation.collapsing(
            list.hits, stops: ["tools": "tools." + (t.tabStop ?? "")])
        #expect(stops.map(\.value) == ["before", "tools.b", "after"])
        #expect(stops[1].keyboardID == "tools" && stops[1].accessibilityRole == .button)
        #expect(
            list.hits.first { $0.value == "tools.b" }?.accessibilityRole == .radio
                && list.hits.first { $0.value == "tools.b" }?.accessibilityChecked == false)
        #expect(stops[stops.firstIndex { $0.keyboardID == "tools" }! + 1].value == "after")
    }
    @Test func linksKeepRouterDefaultModifierEnterSpaceAndChildFirstContracts() {
        let link = UILinkButton("pricing", .init("Pricing"), href: "#pages", behavior: .router)
        #expect(link.activate() == .route("#pages"))
        #expect(
            link.activate(.enter, modifiers: .command)
                == .navigate("#pages", newContext: true, modifiers: .command))
        #expect(
            link.activate(.primary, modifiers: .option)
                == .navigate("#pages", newContext: false, modifiers: .option))
        #expect(link.activate(.middle) == .navigate("#pages", newContext: true, modifiers: []))
        #expect(link.activate(.space) == nil && link.activate(childPreventedDefault: true) == nil)
        #expect(link.activate(.copyAddress) == .copyAddress("#pages"))
        let docs = UILinkButton("docs", .init("Docs"), href: "#navigation")
        #expect(docs.activate() == .navigate("#navigation", newContext: false, modifiers: []))
    }
    @Test func disabledLoadingAndInvalidLinksExposeMetadataAndProduceNoEffects() {
        for link in [
            UILinkButton("disabled", .init("Disabled"), href: "#docs", enabled: false),
            UILinkButton(
                "loading", .init("Loading"), href: "https://example.invalid", loading: true),
            UILinkButton("bad", .init("Bad"), href: "javascript:alert(1)"),
        ] {
            #expect(link.activate() == nil && link.activate(.copyAddress) == nil)
            var list = DrawingList<ControlAction>(width: 120, height: 40)
            link.draw(in: Rect(0, 0, 120, 36), into: &list)
            #expect(
                list.hits.count == 1 && list.hits[0].accessibilityRole == .link
                    && !list.hits[0].acceptsInput)
        }
    }
    @Test func modifiedEnterOnToolbarLinkRemainsNativeNavigation() {
        var t = toolbar()
        t.focus("link")
        let effect = t.key(.enter, at: 0, modifiers: .command)
        #expect(effect == .link(.navigate("#docs", newContext: true, modifiers: .command)))
    }
    @Test func menuRouterPreventionKeepsMenuOpenAndHoverChangesEnterDestination() {
        var model = links()
        model.setOpen(true, at: 0)
        model.hoverMenu("projects")
        let route = model.key(.enter, at: 1)
        #expect(
            route == .route("#projects") && model.open
                && model.announcement == "Navigated to #projects without a page load")
        let native = model.key(.enter, at: 2, modifiers: .command)
        #expect(
            native == .navigate("#projects", newContext: true, modifiers: .command) && !model.open)
    }
    @Test func menuKeyboardTypeaheadEscapeTabAndCopyDoNotFabricateNavigation() {
        var model = links()
        _ = model.key(.down, at: 0)
        #expect(model.open && model.menu.selection.first == 0)
        model.type("r", at: 0.1)
        #expect(model.menu.selection.first == 2)
        let copy = model.activate("reports", at: 1, activation: .copyAddress)
        #expect(copy == .copyAddress("#reports") && model.open && model.announcement.isEmpty)
        let tab = model.key(.tab, at: 2)
        #expect(tab == nil && !model.open)
        model.setOpen(true, at: 3)
        _ = model.key(.escape, at: 4)
        #expect(!model.open)
    }
    @Test func linkMenuEffectsAreFiniteCachedAndDoNotReplayAfterHiding() {
        var model = links()
        model.prepare(width: 260)
        let revision = model.layoutRevision
        model.advance(at: 0, visible: true, reducedMotion: false)
        model.setOpen(true, at: 0)
        model.advance(at: 0.1, visible: true, reducedMotion: false)
        #expect(model.isAnimating && model.menuOpacity > 0 && model.menuOpacity < 1)
        model.advance(at: 0.2, visible: false, reducedMotion: false)
        model.advance(at: 10, visible: true, reducedMotion: false)
        #expect(!model.isAnimating && model.menuOpacity == 1 && model.nextDeadline == nil)
        for _ in 0..<100 { model.prepare(width: 260) }
        #expect(model.layoutRevision == revision)
        model.advance(at: 11, visible: true, reducedMotion: true)
        model.setOpen(false, at: 11)
        #expect(!model.menuMounted && !model.isAnimating)
    }
    @Test func unrelatedHiddenNativeEditorAnchorsSurviveCompositeNavigation() {
        var native = ControlRegion<ControlAction>(
            Rect(0, 0, 100, 20), .choose, "ghost.text.input", accessibilityHidden: true)
        native.keyboardID = "ghost.text.input"
        let before = ControlRegion<ControlAction>(Rect(0, 30, 20, 20), .choose, "before")
        let result = UICompositeNavigation.collapsing(
            [before, native], stops: ["other": "other.item"])
        #expect(
            result.map(\.value) == ["before", "ghost.text.input"]
                && result.last?.accessibilityHidden == true)
    }

}
