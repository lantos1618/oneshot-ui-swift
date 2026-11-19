import Foundation
import Testing
import OneShotUI

struct SeparatorAccessibilityTests {
    @Test func dividerPositionAndKeyboardContractSurviveTransport() throws {
        var divider = ControlRegion<ControlAction>(
            Rect(100, 0, 7, 300), .choose, "split.divider", accessibilityLabel: "Resize explorer",
            accessibilityRole: .separator)
        divider.slider = UISliderValue(26, range: 0...100, step: 1, snapsToStep: false)
        divider.accessibilityOrientation = .vertical
        divider.accessibilityValueDescription = "26 percent"
        divider.accessibilityKeyShortcuts = "ArrowLeft ArrowRight PageUp PageDown Enter"
        let copy = try JSONDecoder().decode(
            ControlRegion<ControlAction>.self, from: JSONEncoder().encode(divider))
        #expect(copy.accessibilityRole == .separator && copy.accessibilityOrientation == .vertical)
        #expect(
            copy.accessibilityValueDescription == "26 percent"
                && copy.accessibilityKeyShortcuts == divider.accessibilityKeyShortcuts)
        #expect(copy.slider?.value == 26 && copy.acceptsInput)
        let legacy = Data(
            #"{"rect":{"x":0,"y":0,"width":7,"height":300},"action":"choose","value":"old"}"#.utf8)
        let old = try JSONDecoder().decode(ControlRegion<ControlAction>.self, from: legacy)
        #expect(
            old.accessibilityOrientation == nil && old.accessibilityValueDescription == nil
                && old.accessibilityKeyShortcuts == nil)
    }
}
