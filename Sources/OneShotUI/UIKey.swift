/// Names of the non-character keys that component `key(_:)` handlers recognise, spelled as hosts deliver them (DOM `KeyboardEvent.key` values).
/// Handlers keep taking `String` because printable keys such as `"a"` or `"+"` arrive the same way; compare against a case instead of re-typing its name:
///
///     switch key { case .home: …; case .enter,.space: …; default: … }
///     if key == .escape { … }
public enum UIKey:String,Sendable,CaseIterable {
    case enter="Enter",escape="Escape",tab="Tab",backspace="Backspace",delete="Delete"
    case home="Home",end="End",pageUp="PageUp",pageDown="PageDown"
    case arrowUp="ArrowUp",arrowDown="ArrowDown",arrowLeft="ArrowLeft",arrowRight="ArrowRight"
    /// The space bar as DOM-style hosts send it.
    case space=" "
    /// The space bar as some hosts spell it.
    case spaceName="Space"

    public static func ~=(pattern:UIKey,key:String)->Bool {pattern.rawValue==key}
    public static func ==(key:String,named:UIKey)->Bool {key==named.rawValue}
    public static func !=(key:String,named:UIKey)->Bool {key != named.rawValue}
}
