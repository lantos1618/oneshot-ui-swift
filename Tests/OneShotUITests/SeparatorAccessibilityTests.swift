import Foundation
import OneShotUI
import Testing

struct SeparatorAccessibilityTests {
    @Test func dividerPositionAndKeyboardContractSurviveTransport() throws {
        let divider = ControlRegion<ControlAction>(
            Rect(100, 0, 7, 300), .choose, "split.divider",
            accessibility: .init(
                label: "Resize explorer", role: .separator, orientation: .vertical, valueDescription: "26 percent",
                keyShortcuts: "ArrowLeft ArrowRight PageUp PageDown Enter"),
            slider: UISliderValue(26, range: 0...100, step: 1, snapsToStep: false))
        let copy = try JSONDecoder().decode(ControlRegion<ControlAction>.self, from: JSONEncoder().encode(divider))
        #expect(copy.accessibility.role == .separator && copy.accessibility.orientation == .vertical)
        #expect(
            copy.accessibility.valueDescription == "26 percent"
                && copy.accessibility.keyShortcuts == divider.accessibility.keyShortcuts)
        #expect(copy.slider?.value == 26 && copy.acceptsInput)
        let legacy = Data(#"{"rect":{"x":0,"y":0,"width":7,"height":300},"action":"choose","value":"old"}"#.utf8)
        let old = try JSONDecoder().decode(ControlRegion<ControlAction>.self, from: legacy)
        #expect(
            old.accessibility.orientation == nil && old.accessibility.valueDescription == nil
                && old.accessibility.keyShortcuts == nil)
    }
}
