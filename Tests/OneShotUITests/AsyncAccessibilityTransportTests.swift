import Foundation
import OneShotUI
import Testing

struct AsyncAccessibilityTransportTests {
    @Test func legacyRegionsDecodeWithoutAsyncMetadata() throws {
        let json = Data(#"{"rect":{"x":0,"y":0,"width":100,"height":36},"action":"choose","value":"input"}"#.utf8)
        let hit = try JSONDecoder().decode(ControlRegion<ControlAction>.self, from: json)
        #expect(hit.acceptsInput && hit.accessibility.controlsID == nil && hit.accessibility.activeDescendantID == nil)
        #expect(
            hit.accessibility.busy == nil && hit.accessibility.positionInSet == nil && hit.accessibility.setSize == nil
                && hit.accessibility.multiselectable == nil)
    }
    @Test func nativeEditorRelationshipsAndVirtualOptionMetadataSurviveTransport() throws {
        let input = ControlRegion<ControlAction>(
            Rect(0, 0, 200, 36), .choose, "input",
            accessibility: .init(
                role: .combobox, controlsID: "results", activeDescendantID: "result.9999", busy: true, expanded: true,
                hidden: true))
        let list = ControlRegion<ControlAction>(
            Rect(0, 42, 200, 200), .choose, "results",
            accessibility: .init(role: .listbox, only: true, busy: true, multiselectable: true))
        let option = ControlRegion<ControlAction>(
            Rect(0, 42, 0, 0), .choose, "result.9999",
            accessibility: .init(
                label: "Webcam · SKU 20000", parentID: "results", role: .option, checked: true, enabled: true,
                only: true, positionInSet: 10_000, setSize: 10_000))
        var disabled = option
        disabled.accessibility.enabled = false
        let decoded = try JSONDecoder().decode(
            [ControlRegion<ControlAction>].self, from: JSONEncoder().encode([input, list, option, disabled]))
        #expect(
            decoded[0].accessibility.role == .combobox && decoded[0].accessibility.hidden == true
                && decoded[0].accessibility.expanded == true)
        #expect(
            decoded[0].accessibility.controlsID == "results"
                && decoded[0].accessibility.activeDescendantID == "result.9999" && decoded[0].accessibility.busy == true
        )
        #expect(
            decoded[1].accessibility.role == .listbox && decoded[1].accessibility.multiselectable == true
                && !decoded[1].acceptsInput)
        #expect(
            decoded[2].accessibility.role == .option && decoded[2].accessibility.checked == true
                && decoded[2].accessibility.parentID == "results")
        #expect(
            decoded[2].accessibility.positionInSet == 10_000 && decoded[2].accessibility.setSize == 10_000
                && !decoded[2].acceptsInput)
        #expect(
            decoded[2].accessibility.enabled != false && decoded[3].accessibility.enabled == false,
            "AX action eligibility differs from pointer/Tab acceptance")
    }
    private static let everyField = ControlAccessibility(
        label: "Pane size", parentID: "pane", level: 2, help: "Arrow keys", role: .separator, checked: false, value: 42,
        minimum: 10, maximum: 90, orientation: .vertical, valueDescription: "42 percent", keyShortcuts: "Home End",
        pressed: true, url: "https://example.invalid", enabled: false, only: false, controlsID: "contents",
        activeDescendantID: "contents.option", busy: true, modal: false, positionInSet: 3, setSize: 8,
        multiselectable: true, expanded: false, hidden: false)
    @Test func everyAccessibilityFieldKeepsItsFlatTransportKey() throws {
        let hit = ControlRegion<ControlAction>(
            Rect(0, 0, 80, 24), .choose, "pane", accessibility: Self.everyField, keyboardID: "pane.key")
        let object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(hit)) as? [String: Any])
        let fields = Mirror(reflecting: Self.everyField).children.compactMap(\.label)
        #expect(object["accessibility"] == nil)
        #expect(
            Set(object.keys)
                == Set(
                    ["rect", "action", "value", "keyboardID"]
                        + fields.map {
                            "accessibility" + ($0 == "url" ? "URL" : $0.prefix(1).uppercased() + $0.dropFirst())
                        }), "a field without a flat key would be dropped from transport")
        let decoded = try JSONDecoder().decode(ControlRegion<ControlAction>.self, from: JSONEncoder().encode(hit))
        #expect(decoded.accessibility == Self.everyField && decoded.keyboardID == "pane.key")
    }
    @Test func flatLegacyRecordsDecodeIntoGroupedAccessibility() throws {
        let json = Data(
            #"{"rect":{"x":0,"y":0,"width":80,"height":24},"action":"choose","value":"docs","accessibilityLabel":"Docs","accessibilityRole":"link","accessibilityURL":"https://example.invalid/docs","accessibilityOnly":true,"keyboardID":"docs.link"}"#
                .utf8)
        let hit = try JSONDecoder().decode(ControlRegion<ControlAction>.self, from: json)
        #expect(
            hit.accessibility
                == ControlAccessibility(label: "Docs", role: .link, url: "https://example.invalid/docs", only: true))
        #expect(hit.keyboardID == "docs.link" && !hit.acceptsInput)
    }
}
