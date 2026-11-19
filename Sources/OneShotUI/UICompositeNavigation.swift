import Foundation

/// Collapse raw composite children into one host navigation stop BEFORE radio
/// selection filtering. Accessibility keeps the original, fully semantic hits.
public enum UICompositeNavigation {
    public static func collapsing<Action: UIControlAction>(
        _ hits: [ControlRegion<Action>], stops: [String: String]
    ) -> [ControlRegion<Action>] {
        var output: [ControlRegion<Action>] = [], emitted = Set<String>()
        for hit in hits {
            guard hit.acceptsInput else { continue }
            guard let composite = hit.keyboardID, let target = stops[composite] else {
                output.append(hit)
                continue
            }
            guard emitted.insert(composite).inserted else { continue }
            guard
                var stop = hits.first(where: {
                    $0.value == target && $0.acceptsInput && $0.accessibilityHidden != true
                })
                    ?? hits.first(where: {
                        $0.keyboardID == composite && $0.acceptsInput
                            && $0.accessibilityHidden != true
                    })
            else { continue }
            // Navigation copies are activation anchors; AX retains actual radio,
            // toggle and link roles from the untouched original hit collection.
            stop.accessibilityRole = .button
            stop.keyboardID = composite
            output.append(stop)
        }
        return output
    }
}
