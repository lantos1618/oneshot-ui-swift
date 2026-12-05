import Foundation

/// Small UI semantics shared by controls; an app may supply its own action type.
public protocol UIControlAction: Codable, Sendable {
    static var choose: Self { get }
    static var toggle: Self { get }
    static var reset: Self { get }
}
public enum ControlAction: String, UIControlAction { case activate, choose, toggle, reset }

extension ControlAction {
    func translated<HostAction: UIControlAction>(to _: HostAction.Type) -> HostAction {
        switch self {
        case .activate, .choose: .choose
        case .toggle: .toggle
        case .reset: .reset
        }
    }
}

public protocol ControlDrawing {
    associatedtype Action: UIControlAction
    var commands: [DrawCommand] { get set }
    var hits: [ControlRegion<Action>] { get set }
}
extension ControlDrawing {
    public mutating func fill(_ rect: Rect, _ ink: Ink) { commands.append(.fill(rect, ink)) }
    public mutating func text(
        _ text: String, _ x: Double, _ y: Double, _ width: Double, size: Double = 12, ink: Ink = .text,
        mono: Bool = false
    ) {
        guard width > 0 else { return }
        commands.append(.text(Rect(x, y, width, size * 1.6), text, size, ink, mono))
    }
}

/// A standalone component buffer. App-owned buffers can conform without exposing their domain metadata.
public struct DrawingList<Action: UIControlAction>: ControlDrawing, Codable, Sendable {
    public var width, height: Double
    public var commands: [DrawCommand] = []
    public var hits: [ControlRegion<Action>] = []
    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}
