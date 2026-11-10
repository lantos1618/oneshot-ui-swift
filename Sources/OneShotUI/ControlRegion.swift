import Foundation

public struct ControlRegion<Action:UIControlAction>: Codable, Sendable {
    public enum AccessibilityRole:String,Codable,Sendable { case button,checkbox,radio,tab,menuItem,popup,staticText,group,tree,row }
    public var rect: Rect
    public var action: Action
    public var value: String
    /// Human-facing name, independent of the ID or index needed to dispatch an action.
    public var accessibilityLabel: String?
    public var accessibilityParentID:String?
    public var accessibilityLevel:Int?
    public var accessibilityHelp:String?
    public var accessibilityRole:AccessibilityRole?
    public var accessibilityChecked:Bool?
    public var accessibilityExpanded:Bool?
    /// Pointer-only chrome can forward to an existing native accessibility control.
    public var accessibilityHidden:Bool?
    /// Stable focus identity when several controls share the same payload.
    public var keyboardID:String?
    public var slider:UISliderValue?
    public init(_ rect: Rect, _ action: Action, _ value: String = "", accessibilityLabel: String? = nil,
                accessibilityRole:AccessibilityRole?=nil,accessibilityChecked:Bool?=nil,accessibilityHidden:Bool?=nil) {
        self.rect=rect; self.action=action; self.value=value; self.accessibilityLabel=accessibilityLabel
        self.accessibilityRole=accessibilityRole; self.accessibilityChecked=accessibilityChecked
        self.accessibilityHidden=accessibilityHidden
    }
}
