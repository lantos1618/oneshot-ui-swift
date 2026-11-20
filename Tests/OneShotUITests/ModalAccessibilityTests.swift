import Foundation
import OneShotUI
import Testing

struct ModalAccessibilityTests {
    @Test func modalAndNonmodalDialogRelationshipsSurviveTransportWithoutBecomingInputTargets() throws {
        let tour = ControlRegion<ControlAction>(
            Rect(0, 0, 250, 120), .choose, "tour.panel",
            accessibility: .init(label: "Product tour", role: .dialog, only: true, modal: false))
        let alert = ControlRegion<ControlAction>(
            Rect(0, 0, 440, 240), .choose, "alert.panel",
            accessibility: .init(label: "Revoke key?", role: .alertDialog, only: true, busy: true, modal: true))
        let cancel = ControlRegion<ControlAction>(
            Rect(200, 180, 80, 32), .choose, "alert.cancel",
            accessibility: .init(label: "Cancel", parentID: alert.value, role: .button, enabled: false))
        let encoded = try JSONEncoder().encode([tour, alert, cancel])
        let restored = try JSONDecoder().decode([ControlRegion<ControlAction>].self, from: encoded)
        #expect(restored.map(\.acceptsInput) == [false, false, false])
        #expect(restored[0].accessibility.role == .dialog && restored[0].accessibility.modal == false)
        #expect(
            restored[1].accessibility.role == .alertDialog && restored[1].accessibility.modal == true
                && restored[1].accessibility.busy == true)
        #expect(restored[2].accessibility.parentID == alert.value && restored[2].accessibility.enabled == false)
    }
    @Test func legacyRegionWithoutModalMetadataStillDecodes() throws {
        let original = ControlRegion<ControlAction>(Rect(0, 0, 80, 32), .choose, "legacy")
        let encoded = try JSONEncoder().encode(original)
        let object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(object["accessibilityModal"] == nil)
        let restored = try JSONDecoder().decode(ControlRegion<ControlAction>.self, from: encoded)
        #expect(restored.accessibility.modal == nil && restored.acceptsInput)
    }
}
