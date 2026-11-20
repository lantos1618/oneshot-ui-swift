import Foundation
import OneShotUI
import Testing

struct ControlAccessibilityTests {
    @Test func oldRegionsDecodeAndNewNativeSemanticsSurviveTransport() throws {
        let original = ControlRegion<ControlAction>(Rect(0, 0, 80, 32), .choose, "docs")
        let legacy = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(ControlRegion<ControlAction>.self, from: legacy)
        #expect(decoded.acceptsInput && decoded.accessibility.url == nil && decoded.accessibility.pressed == nil)

        var link = original
        link.accessibility.role = .link
        link.accessibility.url = "https://example.invalid/docs"
        var toggle = original
        toggle.accessibility.role = .toggleButton
        toggle.accessibility.pressed = true
        var disabled = toggle
        disabled.accessibility.enabled = false
        var container = original
        container.accessibility.role = .toolbar
        container.accessibility.only = true
        let result = try JSONDecoder().decode(
            [ControlRegion<ControlAction>].self, from: JSONEncoder().encode([link, toggle, disabled, container]))
        #expect(result.map(\.acceptsInput) == [true, true, false, false])
        #expect(result[0].accessibility.role == .link && result[0].accessibility.url == link.accessibility.url)
        #expect(result[1].accessibility.role == .toggleButton && result[1].accessibility.pressed == true)
        #expect(result[3].accessibility.role == .toolbar && result[3].accessibility.only == true)
    }
}
