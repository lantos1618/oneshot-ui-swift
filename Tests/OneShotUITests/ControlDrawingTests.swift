import Foundation
import Testing
import OneShotUI

private enum ExampleAction: String, UIControlAction {
    case choose, toggle, reset, openDocument
}
struct ControlDrawingTests {
    @Test func controlsRetainCallerActionsAndStableTargetsThroughMotion() throws {
        let bounds = Rect(12, 20, 160, 36)
        var list = DrawingList<ExampleAction>(width: 360, height: 220)
        UIControls.button(
            "Open", in: bounds, pressProgress: 0.8, action: .openDocument, value: "doc-7",
            into: &list)
        #expect(
            list.hits[0].action == .openDocument && list.hits[0].value == "doc-7"
                && list.hits[0].rect == bounds)
        let shape = try #require(
            list.commands.compactMap {
                if case .rounded(let r, _, _) = $0 { return r }
                return nil
            }.first)
        #expect(shape.width < bounds.width)
        let encoded = try JSONEncoder().encode(list)
        let decoded = try JSONDecoder().decode(DrawingList<ExampleAction>.self, from: encoded)
        #expect(decoded.hits[0].action == .openDocument)
    }
    @Test func loadingAndDisabledControlsCannotDispatchAndSelectionExposesItsState() {
        var list = DrawingList<ControlAction>(width: 360, height: 240)
        UIControls.button(
            "Saving…", in: Rect(12, 12, 140, 36), loading: true, action: .activate, into: &list)
        UIControls.checkbox(
            "Disabled", checked: true, in: Rect(12, 60, 300, 36), state: .disabled, into: &list)
        #expect(list.hits.isEmpty)
        UIControls.checkbox("Enabled", checked: true, in: Rect(12, 110, 300, 36), into: &list)
        #expect(
            list.hits[0].action == .toggle && list.hits[0].accessibilityChecked == true
                && list.hits[0].accessibilityRole == .checkbox)
        UIControls.radio("Choice", selected: true, in: Rect(12, 160, 300, 36), into: &list)
        #expect(
            list.hits[1].action == .choose && list.hits[1].accessibilityChecked == true
                && list.hits[1].accessibilityRole == .radio)
    }
}
