import Foundation
import Testing
import OneShotUI

struct AsyncAccessibilityTransportTests {
    @Test func legacyRegionsDecodeWithoutAsyncMetadata() throws {
        let json = Data(
            #"{"rect":{"x":0,"y":0,"width":100,"height":36},"action":"choose","value":"input"}"#
                .utf8)
        let hit = try JSONDecoder().decode(ControlRegion<ControlAction>.self, from: json)
        #expect(
            hit.acceptsInput && hit.accessibilityControlsID == nil
                && hit.accessibilityActiveDescendantID == nil)
        #expect(
            hit.accessibilityBusy == nil && hit.accessibilityPositionInSet == nil
                && hit.accessibilitySetSize == nil && hit.accessibilityMultiselectable == nil)
    }
    @Test func nativeEditorRelationshipsAndVirtualOptionMetadataSurviveTransport() throws {
        var input = ControlRegion<ControlAction>(
            Rect(0, 0, 200, 36), .choose, "input", accessibilityRole: .combobox,
            accessibilityHidden: true)
        input.accessibilityExpanded = true
        input.accessibilityControlsID = "results"
        input.accessibilityActiveDescendantID = "result.9999"
        input.accessibilityBusy = true
        var list = ControlRegion<ControlAction>(
            Rect(0, 42, 200, 200), .choose, "results", accessibilityRole: .listbox)
        list.accessibilityOnly = true
        list.accessibilityMultiselectable = true
        list.accessibilityBusy = true
        var option = ControlRegion<ControlAction>(
            Rect(0, 42, 0, 0), .choose, "result.9999", accessibilityLabel: "Webcam · SKU 20000",
            accessibilityRole: .option, accessibilityChecked: true)
        option.accessibilityOnly = true
        option.accessibilityEnabled = true
        option.accessibilityParentID = "results"
        option.accessibilityPositionInSet = 10_000
        option.accessibilitySetSize = 10_000
        var disabled = option
        disabled.accessibilityEnabled = false
        let decoded = try JSONDecoder().decode(
            [ControlRegion<ControlAction>].self,
            from: JSONEncoder().encode([input, list, option, disabled]))
        #expect(
            decoded[0].accessibilityRole == .combobox && decoded[0].accessibilityHidden == true
                && decoded[0].accessibilityExpanded == true)
        #expect(
            decoded[0].accessibilityControlsID == "results"
                && decoded[0].accessibilityActiveDescendantID == "result.9999"
                && decoded[0].accessibilityBusy == true)
        #expect(
            decoded[1].accessibilityRole == .listbox
                && decoded[1].accessibilityMultiselectable == true && !decoded[1].acceptsInput)
        #expect(
            decoded[2].accessibilityRole == .option && decoded[2].accessibilityChecked == true
                && decoded[2].accessibilityParentID == "results")
        #expect(
            decoded[2].accessibilityPositionInSet == 10_000
                && decoded[2].accessibilitySetSize == 10_000 && !decoded[2].acceptsInput)
        #expect(
            decoded[2].accessibilityEnabled != false && decoded[3].accessibilityEnabled == false,
            "AX action eligibility differs from pointer/Tab acceptance")
    }
}
