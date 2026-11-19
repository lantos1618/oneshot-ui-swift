import Foundation
import Testing
import OneShotUI

struct MegaMenuTests {
    func menu(
        width: Double = 900, viewportWidth: Double? = nil, controlled: UIMegaMenu.Controlled? = nil,
        reduced: Bool = true
    ) -> UIMegaMenu {
        var value = UIMegaMenuFixtures.menu(controlled: controlled)
        UIMegaMenuFixtures.configureChrome(&value, width: width)
        value.prepare(
            in: Rect(20, 30, width, 420), viewport: Rect(0, 0, viewportWidth ?? width + 40, 1000),
            at: 0, reducedMotion: reduced)
        return value
    }
    func buffer(_ value: UIMegaMenu) -> DrawingList<ControlAction> {
        DrawingList(
            width: max(0, value.bounds.x + value.bounds.width),
            height: max(0, value.bounds.y + value.bounds.height))
    }
    func opens(_ effects: [UIMegaMenu.Effect]) -> [String?] {
        effects.compactMap {
            if case .openChanged(let value) = $0 { return Optional<String?>.some(value) }
            return nil
        }
    }
    func focuses(_ effects: [UIMegaMenu.Effect]) -> [String] {
        effects.compactMap {
            if case .focus(let value) = $0 { return value }
            return nil
        }
    }
    @Test func literalControlledShowcaseNeverPretendsAnUnacknowledgedSwitchOrClose() {
        var value = menu(controlled: .init(nil))
        value.synchronize(open: .index(0), at: 1)
        #expect(value.isControlled && value.current == 0)
        value.open(1, at: 2)
        #expect(value.current == 0 && opens(value.takeEffects()) == ["Solutions"])
        value.outside(at: 3)
        #expect(value.current == 0 && opens(value.takeEffects()) == [nil])
        value.synchronize(open: .label("Resources"), at: 4)
        #expect(value.current == 2)
        value.synchronize(open: .index(3), at: 5)
        #expect(value.current == nil)
    }
    @Test func defaultOpenResolvesOnlyPanelBearingLabelsAndIndices() {
        let items = UIMegaMenuFixtures.menu().items
        #expect(UIMegaMenu(items: items, defaultOpen: .label("Solutions")).current == 1)
        #expect(UIMegaMenu(items: items, defaultOpen: .index(3)).current == nil)
        #expect(UIMegaMenu(items: items, defaultOpen: .index(-1)).current == nil)
        #expect(UIMegaMenu(items: items, defaultOpen: .label("Missing")).current == nil)
        #expect(UIMegaMenu(items: items, defaultOpen: .index(1), open: .init(nil)).current == nil)
    }
    @Test func delayedLeaveCanBeCancelledByEnteringThePanelAndCloseOutlivesCurrentBy150ms() {
        var value = menu(reduced: false)
        value.open(0, at: 0)
        value.close(at: 0.2)
        #expect(value.nextDeadline == 0.36)
        value.hover(nil, at: 0.3, insidePanel: true)
        value.advance(at: 0.5, visible: true)
        #expect(value.current == 0 && value.nextDeadline == nil)
        value.close(at: 1)
        value.advance(at: 1.159, visible: true)
        #expect(value.current == 0)
        value.advance(at: 1.161, visible: true)
        #expect(value.current == nil && value.shown == 0)
        value.advance(at: 1.31, visible: true)
        #expect(value.shown == 0)
        value.advance(at: 1.312, visible: true)
        #expect(value.shown == nil)
        // The panel leaves after150ms; its header highlight has its own200ms motion.
        value.advance(at: 1.362, visible: true)
        #expect(!value.isAnimating)
    }
    @Test func repeatedMouseMovesOutsideDoNotKeepPostponingTheLeaveDeadline() {
        var value = menu()
        value.open(0, at: 0)
        value.hover(nil, at: 1)
        let deadline = value.nextDeadline
        for time in [1.02, 1.04, 1.08, 1.1, 1.15] { value.hover(nil, at: time) }
        #expect(value.nextDeadline == deadline)
        value.advance(at: 1.161, visible: true, reducedMotion: true)
        #expect(value.current == nil)
    }
    @Test func focusThenFirstTapDoesNotImmediatelyToggleAnOpenMenu() {
        var value = menu()
        let trigger = value.id(for: .top(0))
        let acceptedAction1 = value.acknowledgeFocus(id: trigger, at: 1)
        #expect(acceptedAction1)
        #expect(value.current == 0)
        let acceptedAction2 = value.activate(trigger, at: 1.35)
        #expect(acceptedAction2 && value.current == 0)
        let acceptedAction3 = value.activate(trigger, at: 1.351)
        #expect(acceptedAction3 && value.current == nil)
    }
    @Test func keyboardRequestsActualFocusAndUsesSpatialPanelNavigation() {
        var value = menu()
        let trigger = value.id(for: .top(0))
        let acceptedAction4 = value.key(.down, focused: trigger, at: 0)
        #expect(acceptedAction4)
        let first = value.id(for: .link(0, "product.0"))
        #expect(
            focuses(value.takeEffects()) == [first] && value.focused == nil
                && value.pendingFocus == first)
        let acceptedAction5 = value.acknowledgeFocus(id: first, at: 0)
        #expect(acceptedAction5)
        let acceptedAction6 = value.key(.right, focused: first, at: 0)
        #expect(acceptedAction6)
        #expect(focuses(value.takeEffects()) == [value.id(for: .link(0, "product.1"))])
        let acceptedAction7 = value.key(.down, focused: first, at: 0)
        #expect(acceptedAction7)
        #expect(focuses(value.takeEffects()) == [value.id(for: .link(0, "product.2"))])
        let acceptedAction8 = value.key(.up, focused: first, at: 0)
        #expect(acceptedAction8)
        #expect(focuses(value.takeEffects()) == [trigger])
    }
    @Test func topArrowsWrapAndPanelLastEntryUsesSourceLinkOrder() {
        var value = menu()
        let first = value.id(for: .top(0))
        let acceptedAction9 = value.key(.left, focused: first, at: 0)
        #expect(acceptedAction9)
        #expect(focuses(value.takeEffects()) == [value.id(for: .top(3))])
        let acceptedAction10 = value.key(.up, focused: first, at: 0)
        #expect(acceptedAction10)
        #expect(focuses(value.takeEffects()) == [value.id(for: .link(0, "flows"))])
        let acceptedAction11 = value.key(.tab, focused: first, at: 0)
        #expect(!acceptedAction11)
        let acceptedAction12 = value.key(.right, focused: first, at: 0, modifiers: .command)
        #expect(!acceptedAction12)
        let acceptedAction13 = value.key(.right, focused: first, at: 0, editing: true)
        #expect(!acceptedAction13)
    }
    @Test func controlledEntryWaitsForAcknowledgmentBeforeRequestingPanelFocus() {
        var value = menu(controlled: .init(nil)), effects: [UIMegaMenu.Effect]
        let acceptedAction14 = value.key(.down, focused: value.id(for: .top(1)), at: 0)
        #expect(acceptedAction14)
        effects = value.takeEffects()
        #expect(opens(effects) == ["Solutions"] && focuses(effects).isEmpty)
        value.synchronize(open: .index(1), at: 1)
        #expect(focuses(value.takeEffects()) == [value.id(for: .link(1, "solution.0.0"))])
    }
    @Test func hiddenOrUnavailableControlledEntryCannotProjectFocusOnLaterAcknowledgment() {
        for unavailable in [false, true] {
            var value = menu(controlled: .init(nil))
            let acceptedAction15 = value.key(.down, focused: value.id(for: .top(1)), at: 0)
            #expect(acceptedAction15)
            #expect(opens(value.takeEffects()) == ["Solutions"])
            let rect = unavailable ? Rect(20, 30, 900, 420) : Rect(20, 2000, 900, 420)
            value.prepare(
                in: rect, viewport: Rect(0, 0, 940, 1000), at: 1, available: !unavailable,
                reducedMotion: true)
            value.synchronize(open: .index(1), at: 2)
            let hidden = value.takeEffects()
            #expect(focuses(hidden).isEmpty && value.pendingFocus == nil)
            #expect(
                !hidden.contains {
                    if case .reveal = $0 { return true }
                    return false
                })
            value.prepare(
                in: Rect(20, 30, 900, 420), viewport: Rect(0, 0, 940, 1000), at: 3, available: true,
                reducedMotion: true)
            #expect(focuses(value.takeEffects()).isEmpty && value.pendingFocus == nil)
        }
    }
    @Test func spaceOnPlainAndPanelLinksRemainsUnhandledWhileButtonSpaceStillWorks() {
        var value = menu()
        let pricing = value.id(for: .top(3)), trigger = value.id(for: .top(0))
        let acceptedAction16 = value.key(.space, focused: pricing, at: 0)
        #expect(!acceptedAction16)
        let acceptedAction17 = value.activate(pricing, at: 0, activation: .space)
        #expect(!acceptedAction17)
        #expect(value.takeEffects().isEmpty)
        let acceptedAction18 = value.key(.space, focused: trigger, at: 1)
        #expect(acceptedAction18 && value.current == 0)
        _ = value.takeEffects()
        let link = value.id(for: .link(0, "product.0"))
        let acceptedAction19 = value.key(.space, focused: link, at: 2)
        #expect(!acceptedAction19)
        let acceptedAction20 = value.activate(link, at: 2, activation: .space)
        #expect(!acceptedAction20)
        #expect(value.takeEffects().isEmpty)
        let acceptedAction21 = value.key(.enter, focused: link, at: 3)
        #expect(acceptedAction21)
        #expect(
            value.takeEffects().contains {
                if case .link(.route("#navigation")) = $0 { return true }
                return false
            })
    }
    @Test func headerActionsKeepSourceReadingOrderInLogicalStopsAndActualHits() {
        var value = menu()
        value.open(0, at: 0)
        let expected = [value.id(for: .action("Sign in")), value.id(for: .action("Get started"))]
        #expect(Array(value.tabStops.dropFirst(4).prefix(2)) == expected)
        var drawing = buffer(value)
        value.draw(into: &drawing)
        #expect(
            drawing.hits.filter { $0.value.hasPrefix("navigation.mega.action.") }.map(\.value)
                == expected)
        value.actionOrder = []
        #expect(
            value.orderedActionIDs == ["Sign in", "Get started"],
            "Fallback follows prepared geometry rather than lexical IDs")
        value.actionOrder = ["Get started", "missing", "Get started", "Sign in"]
        #expect(
            value.orderedActionIDs == ["Get started", "Sign in"],
            "Custom DOM order is explicit, valid and deduplicated")
    }
    @Test func escapeRestoresOnlyAnInsideTriggerAndDoesNotReopenOnActualFocusAck() {
        var value = menu()
        value.open(0, at: 0)
        _ = value.takeEffects()
        value.outside(at: 1, escape: true, focusInside: false)
        #expect(focuses(value.takeEffects()).isEmpty && value.current == nil)
        value.open(1, at: 2)
        _ = value.takeEffects()
        value.outside(at: 3, escape: true, focusInside: true)
        let trigger = value.id(for: .top(1))
        #expect(focuses(value.takeEffects()) == [trigger] && value.current == nil)
        let acceptedAction22 = value.acknowledgeFocus(id: trigger, at: 3)
        #expect(acceptedAction22 && value.current == nil)
        let acceptedAction23 = value.acknowledgeFocus(
            id: value.id(for: .link(1, "solution.0.0")), at: 3)
        #expect(!acceptedAction23)
    }
    @Test func switchingPanelsRejectsLateFocusAcknowledgmentsForHiddenLinks() {
        var value = menu()
        value.open(0, at: 0)
        value.open(1, at: 1)
        let acceptedAction24 = value.acknowledgeFocus(
            id: value.id(for: .link(0, "product.0")), at: 1)
        #expect(!acceptedAction24)
        let acceptedAction25 = value.acknowledgeFocus(
            id: value.id(for: .link(1, "solution.0.0")), at: 1)
        #expect(acceptedAction25)
    }
    @Test func sourcePanelAlignsToTriggerAndClampsInsideNonzeroHost() {
        var value = menu()
        value.open(0, at: 0)
        #expect(value.panelTarget == Rect(152, 94, 728, 212))
        value.open(2, at: 1)
        #expect(value.panelTarget.x >= 28 && value.panelTarget.x + value.panelTarget.width <= 912)
        #expect(value.panelTarget.y == 94 && value.panelTarget.height <= 348)
    }
    @Test func narrowPanelUsesInternalVerticalScrollingAndReturnsOnlyUnconsumedWheelDelta() {
        var value = menu(width: 350, viewportWidth: 390)
        value.open(0, at: 0)
        #expect(value.panelContentHeight > value.panelTarget.height)
        let x = value.panelTarget.x + 20, y = value.panelTarget.y + 20
        let first = value.scrollResult(by: 40, x: x, y: y, at: 0)
        #expect(first.consumedVertical == 40 && first.remainderVertical == 0)
        let end = value.scrollResult(by: 10_000, x: x, y: y, at: 0)
        #expect(end.consumedVertical > 0 && end.remainderVertical > 0)
        let outer = value.scrollResult(by: 12, horizontal: 7, x: x, y: y, at: 0)
        #expect(
            outer.consumedVertical == 0 && outer.remainderVertical == 12
                && outer.remainderHorizontal == 7)
    }
    @Test func tinyHeaderScrollsHorizontallyAndFocusRevealsItsLastTrigger() {
        var value = menu(width: 240, viewportWidth: 280)
        let old = value.topScroll
        let acceptedAction26 = value.key(.end, focused: value.id(for: .top(0)), at: 0)
        #expect(acceptedAction26)
        #expect(value.topScroll > old)
        let acceptedAction27 = value.acknowledgeFocus(id: value.id(for: .top(3)), at: 0)
        #expect(acceptedAction27)
        let r = value.topRects[3]
        #expect(r.x + r.width <= value.navRect.x + value.navRect.width + 0.0001)
        let wheel = value.scrollResult(
            by: 9, horizontal: 10, x: value.navRect.x + 2, y: value.navRect.y + 2, at: 0)
        #expect(wheel.remainderVertical == 9 && wheel.remainderHorizontal == 10)
    }
    @Test func safeLinkEffectsPreserveRouteMiddleClickAndCopyAddressWithoutIO() {
        var value = menu()
        let pricing = value.id(for: .top(3))
        let acceptedAction28 = value.activate(pricing, at: 0)
        #expect(acceptedAction28)
        #expect(
            value.takeEffects().contains {
                if case .link(.route("#pages")) = $0 { return true }
                return false
            })
        let acceptedAction29 = value.activate(pricing, at: 0, activation: .middle)
        #expect(acceptedAction29)
        #expect(
            value.takeEffects().contains {
                if case .link(.navigate("#pages", true, _)) = $0 { return true }
                return false
            })
        let acceptedAction30 = value.activate(pricing, at: 0, activation: .copyAddress)
        #expect(acceptedAction30)
        #expect(
            value.takeEffects().contains {
                if case .link(.copyAddress("#pages")) = $0 { return true }
                return false
            })
        value.items[3].href = "javascript:alert(1)"
        _ = value.activate(pricing, at: 0)
        #expect(value.takeEffects().isEmpty)
    }
    @Test func literalFixtureContainsAllDistinctProductsSolutionsResourcesAndPosts() {
        var value = menu()
        value.open(0, at: 0)
        var product = buffer(value)
        value.draw(into: &product)
        #expect(
            product.hits.filter { $0.accessibilityRole == .link }.map(\.accessibilityLabel)
                .compactMap { $0 }.contains("New: Flows 2.0"))
        value.open(1, at: 1)
        var solutions = buffer(value)
        value.draw(into: &solutions)
        #expect(
            solutions.hits.filter { $0.accessibilityParentID == "navigation.mega.panel" }
                .compactMap(\.accessibilityLabel) == [
                    "Engineering", "Design", "Product", "Finance", "Startups", "Scale-ups",
                    "Enterprise", "Fintech", "Healthcare", "Retail", "Media",
                ])
        value.open(2, at: 2)
        var resources = buffer(value)
        value.draw(into: &resources)
        #expect(
            resources.hits.filter { $0.accessibilityParentID == "navigation.mega.panel" }
                .compactMap(\.accessibilityLabel) == [
                    "Guides", "Changelog", "Community", "Designing calm dashboards",
                    "How we cut p95 by 40%", "A guide to motion",
                ])
    }
    @Test func warmPrepareAndDrawReuseMeasuredContentWithoutCallingProvidersAgain() {
        let counter = MegaMenuMeasureCounter()
        var value = UIMegaMenu(items: [
            .init(
                id: "custom", label: "Custom",
                panel: .init(
                    revision: 7, preferredWidth: 300,
                    measure: { width, _, _ in
                        counter.increment()
                        return .init(
                            width: width, height: 100,
                            commands: [
                                .text(
                                    Rect(0, 0, width, 20), "Arbitrary native panel", 13, .text,
                                    false)
                            ],
                            links: [
                                .init(id: "a", label: "A", href: "#a", rect: Rect(0, 30, width, 30))
                            ])
                    }))
        ])
        value.prepare(
            in: Rect(0, 0, 600, 420), viewport: Rect(0, 0, 600, 700), at: 0, reducedMotion: true)
        value.open(0, at: 0)
        let revision = value.metricRevision
        for _ in 0..<20 {
            value.prepare(
                in: Rect(0, 0, 600, 420), viewport: Rect(0, 0, 600, 700), at: 0, reducedMotion: true
            )
            var list = buffer(value)
            value.draw(into: &list)
        }
        #expect(counter.count == 1 && value.metricRevision == revision)
        value.items[0].panel?.revision = 8
        value.prepare(
            in: Rect(0, 0, 600, 420), viewport: Rect(0, 0, 600, 700), at: 1, reducedMotion: true)
        #expect(counter.count == 2)
    }
    private func independentlyDecodedCommands(reversed: Bool, text: String = "Same payload") throws
        -> [DrawCommand]
    {
        // These objects have deliberately different key order and fresh storage,
        // while their decoded drawing payloads have identical semantics.
        let source =
            reversed
            ? #"[{"text":{"_4":false,"_3":{"role":"text","a":1,"b":0.98,"g":0.98,"r":0.98},"_2":13,"_1":"PAYLOAD","_0":{"height":20,"width":80,"y":0,"x":0}}}]"#
            : #"[{"text":{"_0":{"x":0,"y":0,"width":80,"height":20},"_1":"PAYLOAD","_2":13,"_3":{"r":0.98,"g":0.98,"b":0.98,"a":1,"role":"text"},"_4":false}}]"#
        return try JSONDecoder().decode(
            [DrawCommand].self,
            from: Data(source.replacingOccurrences(of: "PAYLOAD", with: text).utf8))
    }
    private func retainedPayloadMenu(reversed: Bool, changedSlot: Int? = nil) throws -> UIMegaMenu {
        let payloads = try (0..<4).map {
            try independentlyDecodedCommands(
                reversed: reversed, text: changedSlot == $0 ? "Changed payload" : "Same payload")
        }
        let panelCommands = payloads[3]
        var value = UIMegaMenu(
            items: [
                .init(
                    id: "custom", label: "Custom",
                    panel: .init(
                        revision: 7, preferredWidth: 300,
                        measure: { width, _, _ in
                            .init(width: width, height: 100, commands: panelCommands)
                        }))
            ], id: "mega.stable")
        value.brand = .init(width: 80, commands: payloads[0])
        value.actions = .init(width: 80, commands: payloads[1])
        value.underlay = payloads[2]
        value.prepare(
            in: Rect(20, 30, 900, 420), viewport: Rect(0, 0, 940, 1000), at: 0, reducedMotion: true)
        value.open(0, at: 0)
        return value
    }
    private func retainedLayers(_ value: UIMegaMenu) -> [String: UIDrawingLayer] {
        var list = buffer(value)
        value.draw(into: &list)
        return Dictionary(
            uniqueKeysWithValues: list.commands.compactMap { command -> (String, UIDrawingLayer)? in
                if case .layer(let layer) = command { return (layer.id, layer) }
                return nil
            })
    }
    @Test func independentSameOwnerPreparationsKeepStableChromeAndPanelCacheIdentity() throws {
        let original = retainedLayers(try retainedPayloadMenu(reversed: false)),
            expectedIDs = Set([
                "mega.stable.brand", "mega.stable.actions", "mega.stable.underlay",
                "mega.stable.panel.content.custom",
            ])
        #expect(Set(original.keys) == expectedIDs)
        for pass in 0..<24 {
            let independent = retainedLayers(try retainedPayloadMenu(reversed: pass % 2 == 0))
            #expect(Set(independent.keys) == expectedIDs)
            for id in expectedIDs {
                let first = try #require(original[id]), second = try #require(independent[id])
                #expect(try canonicalTestJSON(first.commands) == canonicalTestJSON(second.commands))
                #expect(first.revision == second.revision)
                let a = try #require(first.rasterPlan(scaleX: 1, scaleY: 1)),
                    b = try #require(second.rasterPlan(scaleX: 1, scaleY: 1))
                #expect(
                    UIDrawingLayer.CacheKey(layer: first, plan: a, palette: [1])
                        == UIDrawingLayer.CacheKey(layer: second, plan: b, palette: [1]))
            }
        }
    }
    @Test func changedPayloadInvalidatesOnlyItsRetainedSlotEvenWhenProviderRevisionRestarts() throws
    {
        let original = retainedLayers(try retainedPayloadMenu(reversed: false)),
            slots = [
                "mega.stable.brand", "mega.stable.actions", "mega.stable.underlay",
                "mega.stable.panel.content.custom",
            ]
        for changedSlot in slots.indices {
            let independent = retainedLayers(
                try retainedPayloadMenu(reversed: true, changedSlot: changedSlot))
            for slot in slots.indices {
                let first = try #require(original[slots[slot]]),
                    second = try #require(independent[slots[slot]])
                #expect((first.revision != second.revision) == (slot == changedSlot))
            }
        }
    }
    @Test func panelMorphHasRealIntermediateGeometryAndStopsAfterTheSourceDurations() {
        var value = menu(reduced: false)
        value.open(0, at: 0)
        value.advance(at: 0.5, visible: true)
        let initial = value.panelRect
        value.open(1, at: 1)
        let target = value.panelTarget
        value.advance(at: 1.1, visible: true)
        #expect(
            value.isAnimating && value.panelRect != initial && value.panelRect != target
                && value.slide != 0)
        value.advance(at: 1.401, visible: true)
        #expect(
            !value.isAnimating && value.panelRect == target && value.slide == 0
                && value.nextDeadline == nil)
    }
    @Test func triggerChevronAndHighlightHaveAnInterruptedReducedMotionSafeTransition() {
        var value = menu(reduced: false)
        value.open(0, at: 0)
        value.advance(at: 0.1, visible: true)
        var halfway = buffer(value)
        value.draw(into: &halfway)
        let angle = halfway.commands.compactMap { command -> Double? in
            if case .rotatedIcon(_, let icon, _, let rotation) = command, icon == .chevronDown {
                return rotation
            }
            return nil
        }.first
        #expect(angle != nil && angle! > 0 && angle! < Double.pi)
        value.advance(at: 0.11, visible: false)
        value.advance(at: 0.12, visible: true)
        #expect(!value.isAnimating)
    }
    @Test func reducedMotionDisposalAndInvalidTimesNeverReplayOrRequestOSWork() {
        var value = menu()
        value.open(0, at: 1)
        value.open(1, at: 2)
        #expect(!value.isAnimating)
        let current = value.current
        value.open(2, at: 1)
        value.open(2, at: .nan)
        #expect(value.current == current)
        value.unmount(at: 3)
        value.open(2, at: 4)
        #expect(value.takeEffects().isEmpty && value.nextDeadline == nil && !value.isAnimating)
        let acceptedAction31 = value.acknowledgeFocus(id: value.id(for: .top(0)), at: 4)
        #expect(!acceptedAction31)
    }
    @Test func spatialStepUsesGeometryRatherThanDocumentOrderAndDoesNotWrapAtAnEdge() {
        let rects = [
            Rect(0, 0, 100, 40), Rect(140, 80, 100, 40), Rect(140, 0, 100, 40),
            Rect(0, 80, 100, 40),
        ]
        #expect(UIMegaMenu.spatialStep(rects: rects, from: 0, key: .right) == 2)
        #expect(UIMegaMenu.spatialStep(rects: rects, from: 0, key: .down) == 3)
        #expect(UIMegaMenu.spatialStep(rects: rects, from: 2, key: .right) == nil)
        #expect(UIMegaMenu.spatialStep(rects: rects, from: 0, key: .up) == nil)
    }
    @Test func responsiveDrawingKeepsHitGeometryInsideItsOwnFrameAndBalancedClips() {
        for width in [280.0, 390, 680, 1280] {
            var value = menu(width: width - 40, viewportWidth: width)
            value.open(0, at: 0)
            var list = buffer(value)
            value.draw(into: &list)
            #expect(list.hits.allSatisfy { value.bounds.contains($0.rect) })
            #expect(UIDrawingLayer.inspect(list.commands) != nil)
            var depth = 0
            for command in list.commands {
                switch command {
                case .clip, .clipRounded: depth += 1
                case .unclip: depth -= 1
                default: break
                }
                #expect(depth >= 0)
            }
            #expect(depth == 0)
            #expect(
                list.hits.contains { $0.value == value.id(for: .action("Sign in")) }
                    == (width >= 640))
        }
    }
}

private final class MegaMenuMeasureCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = 0
    var count: Int { lock.withLock { storage } }
    func increment() { lock.withLock { storage += 1 } }
}
