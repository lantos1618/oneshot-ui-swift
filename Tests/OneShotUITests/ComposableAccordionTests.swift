import Foundation
import Testing
@testable import OneShotUI

private struct AccordionProbe: UIComposableAccordionPanel {
    var count = 0, mounts = 0, unmounts = 0, prepares = 0, desiredHeight = 80.0
    mutating func mount() { mounts += 1 }
    mutating func unmount() {
        unmounts += 1
        count = 0
    }
    mutating func measure(width: Double, coarse: Bool) -> Double {
        desiredHeight + (width < 120 ? 30 : 0)
    }
    mutating func prepare(_ context: UIComposableAccordionPanelContext) -> DrawingList<
        ControlAction
    > {
        prepares += 1
        var list = DrawingList<ControlAction>(
            width: context.bounds.width, height: context.bounds.height)
        list.commands.append(
            .rounded(Rect(0, 0, context.bounds.width, context.bounds.height), 4, .accent))
        var hit = ControlRegion<ControlAction>(
            Rect(0, 0, context.bounds.width, context.bounds.height), .toggle,
            context.id + ".counter", accessibilityLabel: "Count \(count)",
            accessibilityRole: .checkbox, accessibilityChecked: count > 0)
        hit.keyboardID = hit.value
        list.hits.append(hit)
        return list
    }
    mutating func activate(_ value: String, at time: Double) -> Bool {
        guard value.hasSuffix(".counter") else { return false }
        count += 1
        return true
    }
}
private struct AccordionImageProbe: UIComposableAccordionPanel {
    mutating func measure(width: Double, coarse: Bool) -> Double { 1600 }
    mutating func prepare(_ context: UIComposableAccordionPanelContext) -> DrawingList<
        ControlAction
    > {
        var list = DrawingList<ControlAction>(width: context.bounds.width, height: 1600)
        list.commands = [
            .image(Rect(0, 0, context.bounds.width, 1600), "caller-image"),
            .preparedImage(Rect(0, 0, context.bounds.width, 1600), "caller-prepared-image", 0),
        ]
        var separator = ControlRegion<ControlAction>(
            Rect(0, 0, context.bounds.width, 32), .choose, context.id + ".separator",
            accessibilityLabel: "Caller separator", accessibilityRole: .separator)
        separator.keyboardID = separator.value
        separator.accessibilityOrientation = .horizontal
        separator.accessibilityValueDescription = "Half"
        separator.accessibilityKeyShortcuts = "PageUp PageDown"
        list.hits = [separator]
        return list
    }
}
private struct AccordionRasterProbe: UIComposableAccordionPanel {
    var title = "First", image = "caller-image", checked = false
    mutating func measure(width: Double, coarse: Bool) -> Double { 80 }
    mutating func unmount() {
        title = "First"
        image = "caller-image"
        checked = false
    }
    mutating func prepare(_ context: UIComposableAccordionPanelContext) -> DrawingList<
        ControlAction
    > {
        var list = DrawingList<ControlAction>(width: context.bounds.width, height: 80)
        // These fixed local commands distinguish semantic/hit changes from
        // actual raster changes, including image and prepared-image identities.
        list.commands = [
            .text(Rect(0, 0, 90, 20), title, 13, .text, false), .image(Rect(0, 20, 20, 20), image),
            .preparedImage(Rect(20, 20, 20, 20), image, 0),
        ]
        var hit = ControlRegion<ControlAction>(
            Rect(0, 0, 90, 40), .toggle, context.id + ".toggle", accessibilityLabel: "Toggle",
            accessibilityRole: .checkbox, accessibilityChecked: checked)
        hit.keyboardID = hit.value
        list.hits = [hit]
        return list
    }
    mutating func activate(_ value: String, at time: Double) -> Bool {
        guard value.hasSuffix(".toggle") else { return false }
        checked.toggle()
        return true
    }
}
@Suite("Composable accordion primitives") struct ComposableAccordionTests {
    private typealias Model = UIComposableAccordion<AccordionProbe>
    private func model(mode: Model.Mode = .single(collapsible: true), controlled: [String]? = nil)
        -> Model
    {
        .init(
            items: [
                .init(value: "a", title: "First", content: .init()),
                .init(value: "b", title: "Retained", forceMount: true, content: .init()),
                .init(
                    value: "c", title: "Disabled", badge: "Soon", disabled: true, content: .init()),
            ], mode: mode, defaultValue: ["a"], value: controlled)
    }
    private func prepare(
        _ m: inout Model, at time: Double = 0, width: Double = 300, reduced: Bool = false,
        viewport: Rect? = nil, available: Bool = true
    ) {
        _ = m.measure(width: width, at: time)
        m.prepare(
            in: Rect(10, 20, width, 1000), viewport: viewport ?? Rect(0, 0, 1000, 2000), at: time,
            available: available, reducedMotion: reduced)
    }
    @Test func arbitraryInteractivePanelSurvivesForcedCloseWhileOrdinaryPanelUnmounts() {
        var m = model()
        prepare(&m)
        #expect(m.mounted == ["a", "b"])
        #expect(m.items[0].content.mounts == 1)
        #expect(m.items[1].content.mounts == 1)
        let opened = m.activate("data.accordion.parts.trigger.b", at: 0.1)
        #expect(opened)
        prepare(&m, at: 0.5)
        #expect(m.items[0].content.unmounts == 1)
        #expect(m.mounted == ["b"])
        let changed = m.activate("data.accordion.parts.panel.b.counter", at: 0.5)
        #expect(changed)
        #expect(m.items[1].content.count == 1)
        let closed = m.activate("data.accordion.parts.trigger.b", at: 0.6)
        #expect(closed)
        var closing = DrawingList<ControlAction>(width: 1000, height: 2000)
        m.draw(into: &closing)
        #expect(!closing.hits.contains { $0.value.hasPrefix("data.accordion.parts.panel.b") })
        #expect(m.items[1].content.count == 1)
        prepare(&m, at: 1)
        #expect(m.mounted == ["b"])
        #expect(m.items[1].content.unmounts == 0)
        let reopened = m.activate("data.accordion.parts.trigger.b", at: 1.1)
        #expect(reopened)
        prepare(&m, at: 1.5)
        #expect(m.items[1].content.count == 1)
        #expect(m.items[1].content.mounts == 1)
    }
    @Test func controlledSingleAndUncontrolledMultipleMatchRootSemantics() {
        var c = model(controlled: ["a"])
        prepare(&c, reduced: true)
        let proposed = c.toggle("b", at: 0)
        #expect(proposed)
        #expect(c.open == ["a"])
        #expect(c.takeEffects() == [.valueChanged(["b"])])
        let updated = c.setValue(["b"], at: 0)
        #expect(updated)
        #expect(c.open == ["b"])
        var multiple = model(mode: .multiple)
        prepare(&multiple, reduced: true)
        let opened = multiple.toggle("b", at: 0)
        #expect(opened)
        #expect(multiple.open == ["a", "b"])
        let closed = multiple.toggle("a", at: 0)
        #expect(closed)
        #expect(multiple.open == ["b"])
        var fixed = model(mode: .single(collapsible: false))
        prepare(&fixed)
        let denied = fixed.toggle("a", at: 0)
        #expect(!denied)
        #expect(fixed.open == ["a"])
    }
    @Test func immediateClosureInvalidatesActualFocusAndCancelsQueuedPanelFocus() {
        var m = model()
        prepare(&m, reduced: true)
        let opened = m.toggle("b", at: 0)
        #expect(opened)
        let id = "data.accordion.parts.panel.b.counter", request = m.prepareFocus(id: id, at: 0)
        #expect(request)
        #expect(m.focusedID == nil)
        m.focus(id, at: 0)
        #expect(m.focusedID == id)
        let closed = m.toggle("b", at: 0)
        #expect(closed)
        #expect(m.focusedID == nil)
        let effects = m.takeEffects()
        #expect(effects.contains(.invalidateFocus(id: id)))
        #expect(!effects.contains(.focus(id: id)))
        let stale = m.activate(id, at: 0)
        #expect(!stale)
    }
    @Test func disabledNavigationAndEditingAreIndependentOfSelection() {
        var m = model()
        prepare(&m)
        let denied = m.activate("data.accordion.parts.trigger.c", at: 0)
        #expect(!denied)
        let down = m.key("ArrowDown", focused: "data.accordion.parts.trigger.a", at: 0)
        #expect(down)
        #expect(m.open == ["a"])
        #expect(m.focusedID == nil)
        #expect(m.takeEffects() == [.focus(id: "data.accordion.parts.trigger.b")])
        let end = m.key("End", focused: "data.accordion.parts.trigger.a", at: 0)
        #expect(end)
        #expect(m.takeEffects() == [.focus(id: "data.accordion.parts.trigger.b")])
        let composing = m.key(
            "Enter", focused: "data.accordion.parts.trigger.a", at: 0, isComposing: true)
        #expect(!composing)
        let editing = m.key(
            "Enter", focused: "data.accordion.parts.trigger.a", at: 0, isEditing: true)
        #expect(!editing)
        m.setDisabled(true, at: 0)
        let blocked = m.key("ArrowDown", focused: "data.accordion.parts.trigger.a", at: 0)
        #expect(!blocked)
    }
    @Test func animationClipsBothVisualPanelAndInteractiveRegions() throws {
        var m = model()
        prepare(&m)
        let opened = m.toggle("b", at: 0.1)
        #expect(opened)
        prepare(&m, at: 0.2)
        let row = try #require(m.layout?.rows.first { $0.value == "b" })
        #expect(row.progress > 0 && row.progress < 1)
        #expect(row.clip.height < row.panel.height)
        var list = DrawingList<ControlAction>(width: 1000, height: 2000)
        m.draw(into: &list)
        let hit = try #require(
            list.hits.first { $0.value == "data.accordion.parts.panel.b.counter" })
        #expect(hit.rect.y == row.clip.y)
        #expect(row.clip.contains(hit.rect, tolerance: 1e-9))
        #expect(m.isAnimating)
        #expect(m.nextDeadline != nil)
        let closed = m.toggle("b", at: 0.21)
        #expect(closed)
        list.hits = []
        list.commands = []
        m.draw(into: &list)
        #expect(!list.hits.contains { $0.value.hasPrefix("data.accordion.parts.panel.b") })
        prepare(&m, at: 0.6, reduced: true)
        #expect(!m.isAnimating)
        #expect(m.nextDeadline == nil)
    }
    @Test func contentDimensionsAndNarrowWidthRemeasureOutsideDraw() throws {
        var m = model()
        prepare(&m)
        let before = m.height
        let resized = m.updateContent("a", at: 0) { $0.desiredHeight = 180 }
        #expect(resized)
        #expect(m.height == before)
        #expect(m.isAnimating)
        prepare(&m, at: 0.16)
        #expect(abs(m.height - (before + 96.5)) < 0.0001)
        prepare(&m, at: 0.32)
        #expect(m.height == before + 100)
        prepare(&m, at: 0.32, width: 90, reduced: true)
        #expect(m.height > before + 100)
        let prepares = m.items.map(\.content.prepares)
        var a = DrawingList<ControlAction>(width: 1000, height: 2000), b = a
        m.draw(into: &a)
        m.draw(into: &b)
        #expect(m.items.map(\.content.prepares) == prepares)
        #expect(try canonicalTestJSON(a) == canonicalTestJSON(b))
        #expect(UIDrawingLayer.inspect(a.commands) != nil)
    }
    @Test func viewportClipsHitsAndUnavailableRemovesSemanticsAndDeadlines() {
        var m = model()
        prepare(&m, viewport: Rect(0, 20, 1000, 75))
        var list = DrawingList<ControlAction>(width: 1000, height: 100)
        m.draw(into: &list)
        #expect(list.hits.allSatisfy { $0.rect.y >= 20 && $0.rect.y + $0.rect.height <= 95 })
        let opened = m.toggle("b", at: 0)
        #expect(opened)
        prepare(&m, at: 0.1, available: false)
        list.hits = []
        list.commands = []
        m.draw(into: &list)
        #expect(list.hits.isEmpty)
        #expect(list.commands.isEmpty)
        #expect(m.nextDeadline == nil)
    }
    @Test func copiesIsolatePanelStateAndLifecycleAndRejectStaleInput() {
        var original = model()
        prepare(&original, reduced: true)
        var copy = original
        let opened = copy.toggle("b", at: 1)
        #expect(opened)
        let count = copy.activate("data.accordion.parts.panel.b.counter", at: 1)
        #expect(count)
        #expect(original.items[1].content.count == 0)
        #expect(original.open == ["a"])
        let stale = copy.toggle("a", at: 0)
        #expect(!stale)
        copy.unmount(at: 2)
        #expect(copy.mounted.isEmpty)
        #expect(original.mounted == ["a", "b"])
        let disposed = copy.toggle("a", at: 3)
        #expect(!disposed)
    }
    @Test func disabledRootAndItemGateTriggersWhileOpenPanelChildrenStayIndependent() {
        var m = Model(
            items: [
                .init(value: "locked", title: "Locked trigger", disabled: true, content: .init())
            ], defaultValue: ["locked"])
        prepare(&m, reduced: true)
        let id = "data.accordion.parts.panel.locked.counter"
        let denied = m.activate("data.accordion.parts.trigger.locked", at: 0)
        #expect(!denied)
        let clicked = m.activate(id, at: 0)
        #expect(clicked)
        #expect(m.items[0].content.count == 1)
        m.focus(id, at: 0)
        m.setDisabled(true, at: 0)
        #expect(m.focusedID == id)
        let keyboard = m.key("Enter", focused: id, at: 0)
        #expect(keyboard)
        #expect(m.items[0].content.count == 2)
        var list = DrawingList<ControlAction>(width: 1000, height: 2000)
        m.draw(into: &list)
        #expect(list.hits.first { $0.value == id }?.acceptsInput == true)
        #expect(
            list.hits.first { $0.value == "data.accordion.parts.trigger.locked" }?.acceptsInput
                == false)
        var controlled = Model(
            items: [
                .init(value: "locked", title: "Locked trigger", disabled: true, content: .init())
            ], value: ["locked"], disabled: true)
        prepare(&controlled, reduced: true)
        let active = controlled.activate(id, at: 0)
        #expect(active)
        #expect(controlled.items[0].content.count == 1)
    }
    @Test func pinnedContentHeightOpacityAndChevronUseIndependentTimings() throws {
        var m = model()
        prepare(&m)
        let opened = m.toggle("b", at: 0)
        #expect(opened)
        prepare(&m, at: 0.15)
        let forced = try #require(m.layout?.rows.first { $0.value == "b" })
        // Numerically sampled from the pinned cubic curves, rather than from the
        // implementation helper: height(.5), opacity(.5), chevron(.75).
        #expect(abs(forced.progress - 0.9613825478) < 0.000001)
        #expect(abs(forced.opacity - 0.8024033876) < 0.000001)
        #expect(abs(forced.chevronProgress - 0.9593677367) < 0.000001)
        prepare(&m, at: 0.16)
        let ordinary = try #require(m.layout?.rows.first { $0.value == "a" })
        #expect(abs(ordinary.progress - 0.035) < 0.000001)
        #expect(abs(ordinary.opacity - 0.035) < 0.000001)
        prepare(&m, at: 0.2)
        #expect(m.layout?.rows.first { $0.value == "b" }?.chevronProgress == 1)
        #expect((m.layout?.rows.first { $0.value == "b" }?.progress ?? 1) < 1)
        prepare(&m, at: 0.3)
        #expect(m.layout?.rows.first { $0.value == "b" }?.progress == 1)
        #expect(m.mounted.contains("a"))
        #expect(m.isAnimating)
        prepare(&m, at: 0.32)
        #expect(!m.mounted.contains("a"))
        #expect(!m.isAnimating)
        #expect(m.nextDeadline == nil)
    }
    @Test func heightRetargetAndLifecycleSettleWithoutLosingRetainedPanelState() throws {
        var m = model()
        prepare(&m)
        let growth = m.updateContent("a", at: 0) { $0.desiredHeight = 180 }
        #expect(growth)
        prepare(&m, at: 0.08)
        let first = try #require(m.layout?.rows.first { $0.value == "a" })
        #expect(abs(first.clip.height - (92 + 67.4)) < 0.0001)
        let retarget = m.updateContent("a", at: 0.08) { $0.desiredHeight = 280 }
        #expect(retarget)
        #expect(m.layout?.rows.first { $0.value == "a" }?.clip.height == first.clip.height)
        prepare(&m, at: 0.4)
        #expect(m.layout?.rows.first { $0.value == "a" }?.clip.height == 292)
        let opened = m.toggle("b", at: 0.41)
        #expect(opened)
        prepare(&m, at: 0.45, reduced: true)
        let retained = try #require(m.layout?.rows.first { $0.value == "b" })
        #expect(retained.progress == 1 && retained.opacity == 1 && retained.chevronProgress == 1)
        #expect(!m.isAnimating)
        let count = m.activate("data.accordion.parts.panel.b.counter", at: 0.45)
        #expect(count)
        prepare(&m, at: 0.46, available: false)
        #expect(m.nextDeadline == nil)
        #expect(m.items[1].content.count == 1)
    }
    @Test func largeArbitraryImagePanelsKeepOpacityThroughBoundedVisibleTilesAndMetadata() throws {
        typealias Images = UIComposableAccordion<AccordionImageProbe>
        var m = Images(
            items: [.init(value: "images", title: "Images", forceMount: true, content: .init())],
            mode: .single(collapsible: true))
        m.prepare(in: Rect(0, 0, 1400, 2000), viewport: Rect(0, 0, 1400, 400), at: 0)
        let opened = m.toggle("images", at: 0)
        #expect(opened)
        m.prepare(in: Rect(0, 0, 1400, 2000), viewport: Rect(0, 0, 1400, 400), at: 0.15)
        var wide = DrawingList<ControlAction>(width: 1400, height: 400)
        m.draw(into: &wide)
        let layers = wide.commands.compactMap {
            if case .layer(let layer) = $0 { return layer }
            return nil
        }
        #expect(layers.count == 3)
        #expect(
            layers.allSatisfy {
                $0.width <= 512 && $0.height <= 512 && abs($0.opacity - 0.8024033876) < 0.000001
                    && $0.rasterPlan(scaleX: 2, scaleY: 2) != nil
            })
        #expect(
            layers.allSatisfy { layer in
                layer.commands.contains {
                    if case .image = $0 { return true }
                    return false
                }
                    && layer.commands.contains {
                        if case .preparedImage = $0 { return true }
                        return false
                    }
            })
        let separator = try #require(wide.hits.first { $0.value.hasSuffix(".separator") })
        #expect(separator.accessibilityOrientation == .horizontal)
        #expect(separator.accessibilityValueDescription == "Half")
        #expect(separator.accessibilityKeyShortcuts == "PageUp PageDown")
        m.prepare(in: Rect(0, 0, 300, 2000), viewport: Rect(0, 0, 300, 400), at: 0.15)
        var narrow = DrawingList<ControlAction>(width: 300, height: 400)
        m.draw(into: &narrow)
        let single = try #require(
            narrow.commands.compactMap {
                if case .layer(let layer) = $0 { return layer }
                return nil
            }.first)
        #expect(single.opacity == layers.first?.opacity)
        #expect(UIDrawingLayer.inspect(wide.commands) != nil)
        var again = DrawingList<ControlAction>(width: 300, height: 400)
        m.draw(into: &again)
        let first = try canonicalTestJSON(narrow), second = try canonicalTestJSON(again)
        #expect(first == second)
    }
    @Test func rasterRevisionsTrackCommandsWithoutTrackingScrollFocusHitsOrMotion() throws {
        typealias Raster = UIComposableAccordion<AccordionRasterProbe>
        func layers(_ model: Raster) -> [UIDrawingLayer] {
            var list = DrawingList<ControlAction>(width: 1000, height: 1000)
            model.draw(into: &list)
            return list.commands.compactMap {
                if case .layer(let layer) = $0 { return layer }
                return nil
            }
        }
        func revisions(_ model: Raster) -> [String: UInt64] {
            Dictionary(uniqueKeysWithValues: layers(model).map { ($0.id, $0.revision) })
        }
        let a = "data.accordion.parts.panel.a.tile.0.0",
            b = "data.accordion.parts.panel.b.tile.0.0", viewport = Rect(0, 0, 1000, 1000)
        var m = Raster(
            items: [
                .init(value: "a", title: "A", forceMount: true, content: .init()),
                .init(value: "b", title: "B", forceMount: true, content: .init()),
            ], mode: .multiple, defaultValue: ["a", "b"])
        m.prepare(in: Rect(0, 0, 300, 1000), viewport: viewport, at: 0)
        let initial = revisions(m), firstPosition = layers(m).first?.destination
        #expect(initial.count == 2)
        m.prepare(in: Rect(15, 25, 300, 1000), viewport: viewport, at: 1)
        #expect(revisions(m) == initial)
        #expect(layers(m).first?.destination != firstPosition)
        m.focus("data.accordion.parts.panel.a.toggle", at: 1)
        #expect(revisions(m) == initial)
        let semantic = m.activate("data.accordion.parts.panel.a.toggle", at: 1)
        #expect(semantic)
        #expect(m.items[0].content.checked)
        #expect(revisions(m) == initial)
        let content = m.updateContent("a", at: 2) { $0.title = "Changed" }
        #expect(content)
        let changed = revisions(m)
        #expect((changed[a] ?? 0) > (initial[a] ?? 0))
        #expect(changed[b] == initial[b])
        let identical = m.updateContent("a", at: 3) { $0.title = "Changed" }
        #expect(identical)
        #expect(revisions(m) == changed)
        let image = m.updateContent("a", at: 4) { $0.image = "replacement-image" }
        #expect(image)
        let replaced = revisions(m)
        #expect((replaced[a] ?? 0) > (changed[a] ?? 0))
        #expect(replaced[b] == changed[b])
        let beforeClose = layers(m), closed = m.toggle("a", at: 5)
        #expect(closed)
        m.prepare(in: Rect(15, 25, 300, 1000), viewport: viewport, at: 5.15)
        #expect(revisions(m) == replaced)
        let closing = try #require(layers(m).first { $0.id == a })
        #expect(abs(closing.opacity - (1 - 0.8024033876)) < 0.000001)
        #expect(
            layers(m).first { $0.id == b }?.destination
                != beforeClose.first { $0.id == b }?.destination)
        m.prepare(in: Rect(15, 25, 300, 1000), viewport: viewport, at: 5.32)
        let reopened = m.toggle("a", at: 6)
        #expect(reopened)
        m.prepare(in: Rect(15, 25, 300, 1000), viewport: viewport, at: 6.15)
        #expect(revisions(m) == replaced)
        #expect(abs((layers(m).first { $0.id == a }?.opacity ?? 0) - 0.8024033876) < 0.000001)
    }
    @Test func trueUnmountRefreshesRasterGenerationWhileCopiesKeepTheirOwnIdentity() throws {
        typealias Raster = UIComposableAccordion<AccordionRasterProbe>
        func revision(_ model: Raster) -> UInt64? {
            var list = DrawingList<ControlAction>(width: 1000, height: 1000)
            model.draw(into: &list)
            return list.commands.compactMap {
                if case .layer(let layer) = $0 { return layer.revision }
                return nil
            }.first
        }
        let viewport = Rect(0, 0, 1000, 1000), bounds = Rect(0, 0, 300, 1000)
        var original = Raster(
            items: [.init(value: "a", title: "A", content: .init())],
            mode: .single(collapsible: true), defaultValue: ["a"])
        original.prepare(in: bounds, viewport: viewport, at: 0)
        let initial = try #require(revision(original))
        var copy = original
        let change = copy.updateContent("a", at: 0) { $0.title = "Copy" }
        #expect(change)
        #expect((revision(copy) ?? 0) > initial)
        #expect(revision(original) == initial)
        let closed = original.toggle("a", at: 0)
        #expect(closed)
        original.prepare(in: bounds, viewport: viewport, at: 0.32)
        #expect(original.mounted.isEmpty)
        let reopened = original.toggle("a", at: 1)
        #expect(reopened)
        original.prepare(in: bounds, viewport: viewport, at: 1.16)
        #expect((revision(original) ?? 0) > initial)
        let afterRemount = revision(original)
        original.prepare(in: bounds, viewport: viewport, at: 1.32)
        #expect(revision(original) == afterRemount)
        #expect(copy.items[0].content.title == "Copy")
        #expect(original.items[0].content.title == "First")
    }
    @Test func malformedGeometryDoesNotPartiallyPrepare() {
        var m = model()
        m.prepare(in: Rect(0, 0, .nan, 10), viewport: Rect(0, 0, 100, 100), at: 0)
        #expect(m.layout == nil)
        #expect(m.mounted.isEmpty)
        m.prepare(in: Rect(0, 0, 16385, 10), viewport: Rect(0, 0, 100, 100), at: 0)
        #expect(m.layout == nil)
    }
}
