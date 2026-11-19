import Foundation
import Testing

@testable import OneShotUI

struct ControlRegionRemappingTests {
    private enum HostAction: String, UIControlAction {
        case select = "choose"
        case flip = "toggle"
        case restore = "reset"

        static let choose = Self.select
        static let toggle = Self.flip
        static let reset = Self.restore
    }

    private struct Panel: UIComposableAccordionPanel, UIOverlayPartsContent {
        let hit: ControlRegion<ControlAction>
        var composition: UIOverlayParts.Content { .init(parts: []) }

        func mount() {}
        func unmount() {}
        func activate(_ value: String, at time: Double) -> Bool { false }
        func measure(width: Double, coarse: Bool) -> Double { 60 }
        func prepare(_ context: UIComposableAccordionPanelContext) -> DrawingList<ControlAction> {
            drawing(in: context.bounds)
        }
        func prepare(_ context: UIOverlayParts.Context) -> DrawingList<ControlAction> { drawing(in: context.bounds) }

        private func drawing(in bounds: Rect) -> DrawingList<ControlAction> {
            var list = DrawingList<ControlAction>(width: bounds.width, height: bounds.height)
            list.hits.append(hit)
            return list
        }
    }

    private func region() -> ControlRegion<ControlAction> {
        var hit = ControlRegion<ControlAction>(
            Rect(3, 5, 80, 24), .toggle, "adjust",
            accessibilityLabel: "Pane size", accessibilityRole: .separator,
            accessibilityChecked: false, accessibilityHidden: false
        )
        hit.accessibilityParentID = "pane"
        hit.accessibilityLevel = 2
        hit.accessibilityHelp = "Use the arrow keys"
        hit.accessibilityValue = 42
        hit.accessibilityMinimum = 10
        hit.accessibilityMaximum = 90
        hit.accessibilityOrientation = .vertical
        hit.accessibilityValueDescription = "42 percent"
        hit.accessibilityKeyShortcuts = "Home End"
        hit.accessibilityPressed = true
        hit.accessibilityURL = "https://example.invalid/panes"
        hit.accessibilityEnabled = false
        hit.accessibilityOnly = false
        hit.accessibilityControlsID = "contents"
        hit.accessibilityActiveDescendantID = "contents.option"
        hit.accessibilityBusy = true
        hit.accessibilityModal = false
        hit.accessibilityPositionInSet = 3
        hit.accessibilitySetSize = 8
        hit.accessibilityMultiselectable = true
        hit.accessibilityExpanded = false
        hit.keyboardID = "resize-pane"
        hit.slider = UISliderValue(0.42, range: 0.1...0.9, step: 0.05, accessibilityScale: 100, snapsToStep: false)
        return hit
    }

    @Test func calendarPreservesAllRegionMetadataWhileChoosingHostAction() throws {
        let source = region()
        let today = try #require(UICalendarDate(year: 2026, month: 11, day: 19))
        var calendar = UICalendarScheduler(today: today)
        calendar.preparedHits = [source]
        var list = DrawingList<HostAction>(width: 300, height: 180)
        calendar.draw(into: &list)

        let mapped = try #require(list.hits.first)
        #expect(mapped.action == .select)
        #expect(mapped.keyboardID == source.keyboardID)
        #expect(mapped.accessibilityControlsID == source.accessibilityControlsID)
        #expect(mapped.accessibilityActiveDescendantID == source.accessibilityActiveDescendantID)
        #expect(!mapped.acceptsInput)
        #expect(mapped.slider == source.slider)

        var expected = source
        expected.action = .choose
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(try encoder.encode(mapped) == encoder.encode(expected))
    }

    @Test(arguments: [ControlAction.activate, .choose, .toggle, .reset])
    func accordionAndOverlayTranslateEachAction(_ action: ControlAction) throws {
        var source = region()
        source.action = action
        let panel = Panel(hit: source)
        let viewport = Rect(0, 0, 600, 500)
        var accordion = UIComposableAccordion(
            items: [.init(value: "panel", title: "Panel", content: panel)], defaultValue: ["panel"])
        accordion.prepare(in: Rect(10, 20, 300, 200), viewport: viewport, at: 0, reducedMotion: true)
        var overlay = UIOverlayParts.Root(
            id: "overlay", kind: .dialog, trigger: .init(id: "open", label: "Open"), content: panel, defaultOpen: true)
        overlay.prepare(anchor: Rect(10, 20, 80, 30), viewport: viewport, at: 0, available: true, reducedMotion: true)

        var list = DrawingList<HostAction>(width: viewport.width, height: viewport.height)
        accordion.draw(into: &list)
        overlay.draw(into: &list)

        let hits = list.hits.filter { $0.value == source.value }
        let row = try #require(accordion.layout?.rows.first)
        let expectedAction: HostAction =
            switch action {
            case .activate, .choose: .select
            case .toggle: .flip
            case .reset: .restore
            }
        #expect(hits.map(\.action) == [expectedAction, expectedAction])
        #expect(
            hits.map(\.rect) == [
                Rect(row.panel.x + source.rect.x, row.panel.y + source.rect.y, source.rect.width, source.rect.height),
                overlay.presentedRect(source.rect),
            ])
        #expect(hits.map(\.accessibilityParentID) == [source.accessibilityParentID, source.accessibilityParentID])
    }
}
