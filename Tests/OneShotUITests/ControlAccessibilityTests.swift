import Foundation
import Testing
import OneShotUI

struct ControlAccessibilityTests {
    @Test func oldRegionsDecodeAndNewNativeSemanticsSurviveTransport() throws {
        let original = ControlRegion<ControlAction>(Rect(0, 0, 80, 32), .choose, "docs")
        let legacy = Data(
            #"{"rect":{"x":0,"y":0,"width":80,"height":32},"action":"choose","value":"docs"}"#.utf8)
        let decoded = try JSONDecoder().decode(ControlRegion<ControlAction>.self, from: legacy)
        #expect(
            decoded.acceptsInput && decoded.accessibilityURL == nil
                && decoded.accessibilityPressed == nil)

        var link = original
        link.accessibilityRole = .link
        link.accessibilityURL = "https://example.invalid/docs"
        var toggle = original
        toggle.accessibilityRole = .toggleButton
        toggle.accessibilityPressed = true
        var disabled = toggle
        disabled.accessibilityEnabled = false
        var container = original
        container.accessibilityRole = .toolbar
        container.accessibilityOnly = true
        let result = try JSONDecoder().decode(
            [ControlRegion<ControlAction>].self,
            from: JSONEncoder().encode([link, toggle, disabled, container]))
        #expect(result.map(\.acceptsInput) == [true, true, false, false])
        #expect(
            result[0].accessibilityRole == .link
                && result[0].accessibilityURL == link.accessibilityURL)
        #expect(
            result[1].accessibilityRole == .toggleButton && result[1].accessibilityPressed == true)
        #expect(result[3].accessibilityRole == .toolbar && result[3].accessibilityOnly == true)
    }
}
