import Foundation
import Testing
import OneShotUI

struct ModalAccessibilityTests {
    @Test func modalAndNonmodalDialogRelationshipsSurviveTransportWithoutBecomingInputTargets()
        throws
    {
        var tour = ControlRegion<ControlAction>(
            Rect(0, 0, 250, 120), .choose, "tour.panel", accessibilityLabel: "Product tour",
            accessibilityRole: .dialog)
        tour.accessibilityOnly = true
        tour.accessibilityModal = false
        var alert = ControlRegion<ControlAction>(
            Rect(0, 0, 440, 240), .choose, "alert.panel", accessibilityLabel: "Revoke key?",
            accessibilityRole: .alertDialog)
        alert.accessibilityOnly = true
        alert.accessibilityModal = true
        alert.accessibilityBusy = true
        var cancel = ControlRegion<ControlAction>(
            Rect(200, 180, 80, 32), .choose, "alert.cancel", accessibilityLabel: "Cancel",
            accessibilityRole: .button)
        cancel.accessibilityParentID = alert.value
        cancel.accessibilityEnabled = false
        let encoded = try JSONEncoder().encode([tour, alert, cancel])
        let restored = try JSONDecoder().decode([ControlRegion<ControlAction>].self, from: encoded)
        #expect(restored.map(\.acceptsInput) == [false, false, false])
        #expect(restored[0].accessibilityRole == .dialog && restored[0].accessibilityModal == false)
        #expect(
            restored[1].accessibilityRole == .alertDialog && restored[1].accessibilityModal == true
                && restored[1].accessibilityBusy == true)
        #expect(
            restored[2].accessibilityParentID == alert.value
                && restored[2].accessibilityEnabled == false)
    }
    @Test func legacyRegionWithoutModalMetadataStillDecodes() throws {
        let original = ControlRegion<ControlAction>(Rect(0, 0, 80, 32), .choose, "legacy")
        let encoded = try JSONEncoder().encode(original)
        let object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(object["accessibilityModal"] == nil)
        let restored = try JSONDecoder().decode(ControlRegion<ControlAction>.self, from: encoded)
        #expect(restored.accessibilityModal == nil && restored.acceptsInput)
    }
}
