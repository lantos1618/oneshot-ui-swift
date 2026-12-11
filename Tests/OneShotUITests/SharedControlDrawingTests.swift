import Foundation
import OneShotUI
import Testing

struct SharedControlDrawingTests {
    private enum Intent: String, UIControlAction {
        case choose, toggle, reset, edit, reveal, retry, sort, adjust
    }
    private let bounds = Rect(0, 0, 320, 200)

    @Test func readOnlyStatusAndRecoveryHaveDistinctTargets() throws {
        var list = DrawingList<Intent>(width: 320, height: 200)
        UIControls.emptyState(
            "Offline", detail: "Check the connection.", in: bounds,
            actionTitle: "Retry", action: .retry, value: "connection", into: &list)
        let status = try #require(list.hits.first { $0.accessibility.role == .staticText })
        #expect(!status.acceptsInput)
        #expect(status.accessibility.label?.contains("Check the connection.") == true)
        #expect(list.hits.filter(\.acceptsInput).map(\.action) == [.retry])
        #expect(list.hits.last?.value == "connection")
    }

    @Test func secretAndCodeFieldsKeepNativeValuesOutOfDrawingCommands() throws {
        var list = DrawingList<Intent>(width: 320, height: 200)
        for native in [false, true] {
            UISecretField.draw(
                "Example-private-value", id: "auth", revealed: native, nativeEditor: native,
                in: Rect(0, 0, 320, 40), editAction: .edit, toggleAction: .reveal, into: &list)
        }
        #expect(list.hits.map(\.action) == [.edit, .reveal, .reveal])
        var code = UIOneTimeCode()
        code.insert("１２３４５６", at: 0, paste: true)
        UIOneTimeCodeField.draw(
            code, in: Rect(0, 60, 320, 48), nativeEditor: true, editAction: .edit, into: &list)
        #expect(code.value == "123456")
        #expect(
            list.hits.suffix(6).allSatisfy { $0.action == .edit && $0.accessibility.hidden == true })
        let serialized = String(decoding: try JSONEncoder().encode(list), as: UTF8.self)
        #expect(!serialized.contains("Example-private-value"))
        #expect(!list.commands.contains { if case .centerText = $0 { true } else { false } })
    }

    @Test func sortingAndAdjustingUseHostActions() {
        var list = DrawingList<Intent>(width: 320, height: 200)
        UITable.draw(
            columns: [.init("name", "Name", sortable: true)], rows: [.init("a", ["Ada"])],
            in: bounds, sortAction: .sort, into: &list)
        UISlider.draw(
            UISliderValue(15), label: "Size", id: "size",
            layout: UISliderLayout(in: Rect(0, 140, 320, 40)), action: .adjust, into: &list)
        #expect(list.hits.filter(\.acceptsInput).map(\.action) == [.sort, .adjust])
        #expect(list.hits.last?.slider?.value == 15)
    }

    @Test func nestedClipsGateSpinnerAnimation() {
        var commands: [DrawCommand] = [
            .clip(bounds), .clipRounded(Rect(0, 0, 20, 20), 4),
            .rotatedIcon(Rect(40, 40, 10, 10), .spinner, .text, 0), .unclip,
        ]
        #expect(!UILoadingIndicator.animate(&commands, in: bounds, at: 1))
        commands.append(.rotatedIcon(Rect(40, 40, 10, 10), .spinner, .text, 0))
        #expect(UILoadingIndicator.animate(&commands, in: bounds, at: 1))
        #expect(!UILoadingIndicator.animate(&commands, in: bounds, at: 1, reduceMotion: true))
    }

    @Test func advancedTabsKeepSeparateTargetsForSharedValuesAndAccessories() throws {
        let tabs = [UITab("a", "First", value: "same"), UITab("b", "Second", value: "same")]
        let nav = UITabNavigation(ids: ["a", "b"], selectedID: "a", disabled: ["b"])
        func draw(width: Double) -> [ControlRegion<ControlAction>] {
            var list = DrawingList<ControlAction>(width: width, height: 36)
            let layout = UITabStripLayout(in: Rect(0, 0, width, 36), count: 2)
            UITabs.drawAdvanced(tabs, navigation: nav, layout: layout, id: "sample", label: "Tabs", into: &list)
            return list.hits
        }
        let rows = draw(width: 480)
        let a = try #require(rows.first { $0.value == "sample.tab.a" })
        let b = try #require(rows.first { $0.value == "sample.tab.b" })
        #expect(a.rect.x < b.rect.x && a.acceptsInput && !b.acceptsInput)
        #expect(rows.contains { $0.value == "sample.close.a" && $0.action == .reset && $0.acceptsInput })
        #expect(!rows.contains { $0.value == "sample.close.b" && $0.acceptsInput })
        #expect(draw(width: 64).contains { $0.value == "sample.overflow" && $0.action == .toggle && $0.acceptsInput })
    }
}
