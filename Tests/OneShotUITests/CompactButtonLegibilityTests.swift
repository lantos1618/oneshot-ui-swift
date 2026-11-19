import Foundation
import Testing
@testable import OneShotUI

struct CompactButtonLegibilityTests {
    @Test func actualBinaryToolbarLabelsFitCompactButtonTextBounds() throws {
        let controls: [(String, Double)] = [
            ("Hex", 36), ("Text", 38), ("LE", 34), ("BE", 34), ("↑", 26), ("↓", 26), ("↶", 26),
            ("↷", 26), ("+", 24), ("−", 24),
        ]
        for state in [UIControls.State.normal, .focused, .pressed, .disabled] {
            for (label, width) in controls {
                var list = DrawingList<ControlAction>(width: 100, height: 40)
                UIControls.button(
                    label, in: Rect(0, 0, width, 30), variant: .ghost, state: state,
                    action: .choose, value: label, into: &list)
                let text = try #require(
                    list.commands.compactMap { command -> (Rect, Double)? in
                        if case .centerText(let rect, let title, let font, _, _) = command,
                            title == label
                        {
                            return (rect, font)
                        }
                        return nil
                    }.first)
                #expect(text.0.width >= UIFeedbackText.width(label, size: text.1))
                #expect(text.0.x >= 0 && text.0.x + text.0.width <= width)
                #expect(list.hits.count == (state == .disabled ? 0 : 1))
                if let hit = list.hits.first {
                    #expect(hit.rect == Rect(0, 0, width, 30) && hit.accessibilityLabel == label)
                }
            }
        }
    }
}
