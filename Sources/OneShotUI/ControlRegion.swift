import Foundation

public struct ControlRegion<Action: UIControlAction>: Codable, Sendable {
    public enum AccessibilityRole: String, Codable, Sendable {
        case button, toggleButton, checkbox, radio, radioGroup, tab, menuItem, popup, link, toolbar,
            staticText, group, tree, row, combobox, listbox, option, spinbutton, dialog,
            alertDialog, progressbar, separator
    }
    public enum AccessibilityOrientation: String, Codable, Sendable { case horizontal, vertical }
    public var rect: Rect
    public var action: Action
    public var value: String
    /// Human-facing name, independent of the ID or index needed to dispatch an action.
    public var accessibilityLabel: String?
    public var accessibilityParentID: String?
    public var accessibilityLevel: Int?
    public var accessibilityHelp: String?
    public var accessibilityRole: AccessibilityRole?
    public var accessibilityChecked: Bool?
    /// Read-only numeric progress. Optional fields preserve legacy transport.
    public var accessibilityValue: Double?
    public var accessibilityMinimum: Double?
    public var accessibilityMaximum: Double?
    /// Adjustable separators carry their axis and human-readable position while
    /// retaining numeric slider values for native increment/decrement actions.
    public var accessibilityOrientation: AccessibilityOrientation?
    public var accessibilityValueDescription: String?
    public var accessibilityKeyShortcuts: String?
    /// A pressed toggle button differs from a checked checkbox or radio item.
    public var accessibilityPressed: Bool?
    /// The actual link destination, independent of its action dispatch payload.
    public var accessibilityURL: String?
    public var accessibilityEnabled: Bool?
    /// Expose native accessibility metadata without making a pointer target or
    /// keyboard stop. Offscreen controls may still accept accessibility actions;
    /// accessibilityEnabled determines whether those actions are enabled.
    public var accessibilityOnly: Bool?
    public var acceptsInput: Bool {
        accessibilityRole != .progressbar && accessibilityOnly != true
            && accessibilityEnabled != false
    }
    /// Logical relationships survive display-list transport. Native adapters
    /// resolve these IDs without moving editor or accessibility focus.
    public var accessibilityControlsID: String?
    public var accessibilityActiveDescendantID: String?
    public var accessibilityBusy: Bool?
    /// Dialog containment metadata. The host owns focus trapping and input
    /// blocking; a nonmodal tour must not acquire either merely from its role.
    public var accessibilityModal: Bool?
    /// Source positions are one-based, including virtual options not in view.
    public var accessibilityPositionInSet: Int?
    public var accessibilitySetSize: Int?
    public var accessibilityMultiselectable: Bool?
    public var accessibilityExpanded: Bool?
    /// Pointer-only chrome can forward to an existing native accessibility control.
    public var accessibilityHidden: Bool?
    /// Stable focus identity when several controls share the same payload.
    public var keyboardID: String?
    public var slider: UISliderValue?
    public init(
        _ rect: Rect, _ action: Action, _ value: String = "", accessibilityLabel: String? = nil,
        accessibilityRole: AccessibilityRole? = nil, accessibilityChecked: Bool? = nil,
        accessibilityHidden: Bool? = nil
    ) {
        self.rect = rect
        self.action = action
        self.value = value
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityRole = accessibilityRole
        self.accessibilityChecked = accessibilityChecked
        self.accessibilityHidden = accessibilityHidden
    }
}

extension ControlRegion where Action == ControlAction {
    /// Changes the dispatch action type without dropping accessibility metadata.
    func remapped<A: UIControlAction>(to: A.Type) -> ControlRegion<A> {
        let action: A = switch self.action {
        case .activate, .choose: .choose
        case .toggle: .toggle
        case .reset: .reset
        }
        var hit = ControlRegion<A>(
            self.rect, action, self.value, accessibilityLabel: self.accessibilityLabel,
            accessibilityRole: self.accessibilityRole.flatMap {
                ControlRegion<A>.AccessibilityRole(rawValue: $0.rawValue)
            }, accessibilityChecked: self.accessibilityChecked,
            accessibilityHidden: self.accessibilityHidden)
        hit.accessibilityParentID = self.accessibilityParentID
        hit.accessibilityLevel = self.accessibilityLevel
        hit.accessibilityHelp = self.accessibilityHelp
        hit.accessibilityOrientation = self.accessibilityOrientation.flatMap {
            ControlRegion<A>.AccessibilityOrientation(rawValue: $0.rawValue)
        }
        hit.accessibilityValueDescription = self.accessibilityValueDescription
        hit.accessibilityKeyShortcuts = self.accessibilityKeyShortcuts
        hit.accessibilityValue = self.accessibilityValue
        hit.accessibilityMinimum = self.accessibilityMinimum
        hit.accessibilityMaximum = self.accessibilityMaximum
        hit.accessibilityPressed = self.accessibilityPressed
        hit.accessibilityURL = self.accessibilityURL
        hit.accessibilityEnabled = self.accessibilityEnabled
        hit.accessibilityOnly = self.accessibilityOnly
        hit.accessibilityControlsID = self.accessibilityControlsID
        hit.accessibilityActiveDescendantID = self.accessibilityActiveDescendantID
        hit.accessibilityBusy = self.accessibilityBusy
        hit.accessibilityModal = self.accessibilityModal
        hit.accessibilityPositionInSet = self.accessibilityPositionInSet
        hit.accessibilitySetSize = self.accessibilitySetSize
        hit.accessibilityMultiselectable = self.accessibilityMultiselectable
        hit.accessibilityExpanded = self.accessibilityExpanded
        hit.keyboardID = self.keyboardID
        hit.slider = self.slider
        return hit
    }
}
