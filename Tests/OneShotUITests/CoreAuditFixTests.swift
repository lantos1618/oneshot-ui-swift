import Foundation
import Testing
@testable import OneShotUI

struct CoreAuditFixTests {
    @Test func pathologicalRegexInterruptsInsideSingleMatch() {
        let regex = UIDataGridSearch.compile("(a|aa)+$")
        #expect(regex.error.isEmpty)
        let start = ContinuousClock.now
        let result = regex.boundedMatches(
            in: String(repeating: "a", count: 499) + "!",
            deadline: start + .seconds(UIDataGridSearch.budgetSeconds))
        #expect(result.expired && result.matches.isEmpty)
        #expect(start.duration(to: .now) < .seconds(1))
        #expect(UIDataGridSearch.compile("a+").matches(in: "baaa").first?.length == 3)
        var grid = UIDataGrid(columns: [.init(key: "text", label: "Text")], rows: (0..<20).map {
            .init(key: .number(Int64($0)), values: ["text": .text(String(repeating: "a", count: 499) + "!")])
        })
        _ = grid.setSearchDraft("(a|aa)+$", at: 0)
        let began = ContinuousClock.now
        _ = grid.advance(to: 0.2)
        #expect(began.duration(to: .now) < .seconds(1))
        #expect(grid.projection.searchedRows == 0 && grid.projection.truncatedAt == 0)
        #expect(!grid.projection.searchError.isEmpty && grid.projection.hits == 0)
    }

    @Test func unclosedQuotesCannotReplaceAValidFilter() throws {
        let columns = UIDataGridFixtures.bigColumns
        for query in [#"customer contains "unfinished"#, #"customer contains unfinished""#] {
            if case .success = UIDataGridFilter.parse(query, columns: columns) {
                Issue.record("Accepted an unmatched quote: \(query)")
            }
        }
        let valid = try UIDataGridFilter.parse(#"customer contains "a\"b""#, columns: columns).get()
        #expect(valid.children.first?.conditions.first?.value == "a\"b")
    }

    @Test func customPhoneCountryRecognizesItsOwnInternationalPrefix() {
        let india = UIPhoneCountry("IN", "India", "", "+91", "XXXXX XXXXX")
        for raw in ["+919876543210", "00919876543210"] {
            var state = UIPhoneInputState(country: india)
            let edit = state.edit(raw, selection: NSRange(location: raw.utf16.count, length: 0),
                                  original: "", originalSelection: NSRange(location: 0, length: 0))
            #expect(edit.accepted && state.country == india && state.internationalValue == "+919876543210")
        }
    }

    @Test func currencyRoundTripsCustomAndPastedLocaleSeparators() {
        for (currency, raw, display) in [
            (UICurrency("CUSTOM", group: "_", decimal: ":"), "1_234:56", "1_234:56"),
            (UICurrency("CUSTOM", group: "__", decimal: "::"), "1__234::56", "1__234::56"),
            (UICurrency.examples[1], "1,234.56", "1.234,56"),
            (UICurrency.examples[2], "1.234,56", "1,234.56"),
        ] {
            var state = UICurrencyInputState(currency: currency)
            let edit = state.edit(raw, selection: NSRange(location: raw.utf16.count, length: 0),
                                  original: "", originalSelection: NSRange(location: 0, length: 0))
            #expect(edit.accepted && state.amount == "1234.56" && state.display == display)
            let roundTrip = state.edit(display, selection: NSRange(location: 2, length: 0),
                                       original: display, originalSelection: NSRange(location: 2, length: 0))
            #expect(roundTrip.accepted && state.amount == "1234.56")
        }
    }

    @Test func changedOptionsRefreshSelectedLabelsAndRetainRemovedSelections() {
        var model = UIAsyncOptions(options: [.init(title: "Old", value: "a")], value: ["a"], hasLoader: false)
        model.setOptions([.init(title: "New", value: "a")], at: 0)
        #expect(model.label(of: "a") == "New" && model.text == "New")
        #expect(model.list.first?.title == "New")
        model.setOptions([], at: 1)
        #expect(model.label(of: "a") == "New")
    }

    @Test func binaryEditsAndUndoSurviveTabsAndResponsiveChanges() {
        var view = UIBinaryView(buffer: UIBinaryBuffer([UInt8(1), 2]))
        let wide = Rect(0, 0, 1000, 900), narrow = Rect(0, 0, 600, 900)
        view.prepare(id: "v", in: wide, viewport: wide, at: 0)
        let edited = view.overwrite([(0, 9)], at: 0)
        #expect(edited)
        view.prepare(id: "v", in: narrow, viewport: narrow, at: 1)
        #expect(view.hex.byte(at: 0) == 9 && view.hex.canUndo)
        let mapSelected = view.activate("v.tab.map", at: 2)
        #expect(mapSelected)
        let hexSelected = view.activate("v.tab.hex", at: 3)
        #expect(hexSelected)
        view.prepare(id: "v", in: narrow, viewport: narrow, at: 3)
        #expect(view.hex.byte(at: 0) == 9 && view.hex.canUndo)
        let undone = view.key("z", focused: "v.hex.grid", at: 4, modifiers: [.command])
        #expect(undone)
        #expect(view.hex.byte(at: 0) == 1 && view.hex.canRedo)
        let redone = view.key("z", focused: "v.hex.grid", at: 5, modifiers: [.command, .shift])
        #expect(redone)
        #expect(view.hex.byte(at: 0) == 9)
    }

    private enum Action: String, UIControlAction { case choose, toggle, reset }
    @Test func actionRemappingPreservesEveryTransportField() throws {
        var source = ControlRegion<ControlAction>(Rect(1, 2, 3, 4), .activate, "payload",
            accessibilityLabel: "Label", accessibilityRole: .separator,
            accessibilityChecked: false, accessibilityHidden: true)
        source.accessibilityParentID = "parent"
        source.accessibilityLevel = 2
        source.accessibilityHelp = "help"
        source.accessibilityValue = 3
        source.accessibilityMinimum = 1
        source.accessibilityMaximum = 10
        source.accessibilityOrientation = .vertical
        source.accessibilityValueDescription = "three"
        source.accessibilityKeyShortcuts = "x"
        source.accessibilityPressed = false
        source.accessibilityURL = "https://example.com"
        source.accessibilityEnabled = false
        source.accessibilityOnly = true
        source.accessibilityControlsID = "controls"
        source.accessibilityActiveDescendantID = "active"
        source.accessibilityBusy = true
        source.accessibilityModal = false
        source.accessibilityPositionInSet = 1
        source.accessibilitySetSize = 4
        source.accessibilityMultiselectable = true
        source.accessibilityExpanded = false
        source.keyboardID = "keyboard"
        source.slider = .init(3)
        let mapped = source.remapped(to: Action.self)
        var before = try #require(JSONSerialization.jsonObject(with: canonicalTestJSON(source)) as? [String: Any])
        var after = try #require(JSONSerialization.jsonObject(with: canonicalTestJSON(mapped)) as? [String: Any])
        before.removeValue(forKey: "action")
        after.removeValue(forKey: "action")
        #expect(NSDictionary(dictionary: before).isEqual(to: after))
        #expect(mapped.action == .choose)
        for action in [ControlAction.choose, .toggle, .reset] {
            source.action = action
            #expect(source.remapped(to: Action.self).action.rawValue == action.rawValue)
        }
    }
}
