import Foundation

/// Two composable panes from OneShot UI 0.13 `layout.tsx:SplitPane`.
/// The host prepares/draws arbitrary children in `layout.first` and `second`.
/// This type owns only divider interaction, geometry, motion and semantics.
public struct UISplitPane: Sendable {
    public enum Direction: String, Sendable { case horizontal, vertical }
    public enum Magnets: Sendable {
        case disabled, standard
        case custom([UIMagnet.Mark])
    }
    public enum Effect: Equatable, Sendable {
        case capturePointer(Int, Bool)
        case focus(String)
        case announce(String)
        case haptic
    }
    public struct Accessibility: Sendable, Equatable {
        public let label, orientation: String
        public let minimum, maximum, value: Double
        public let valueText, keyShortcuts: String?
    }
    public struct Layout: Sendable, Equatable {
        public let bounds, first, second, divider, hit: Rect
        public let horizontal: Bool
        public let accessibility: Accessibility
    }
    public let direction: Direction, defaultSize, minimum, maximum, stackBelow: Double,
        label: String
    public let magnets: [UIMagnet.Mark]
    public private(set) var size, shownSize: Double
    public private(set) var layout: Layout?
    public private(set) var lastTime = 0.0, revision: UInt64 = 0, metricRevision: UInt64 = 0
    public private(set) var focusedID: String?
    public private(set) var snapLabel: String?
    public var isCapturing: Bool { pointer != nil }
    public var isAnimating: Bool { visible && !reduced && (motion != nil || bubbleMotion != nil) }
    public var nextDeadline: Double? {
        guard !disposed else { return nil }
        return [announcement?.at, isAnimating ? lastTime + 1 / (coarse ? 30 : 60) : nil].compactMap
        { $0 }.min()
    }
    public var stops: [Double] { UIMagnet.stops(magnets, options: .init(range: 0...100)) }
    private struct Motion: Sendable { let from, to, at, duration, bounce: Double }
    private struct Pointer: Sendable { let id: Int, touch: Bool, coarse: Bool }
    private var pointer: Pointer?, magnetState = UIMagnet.State(), lastZoneIndex: Int?,
        motion: Motion?, effects: [Effect] = []
    private var visible = false, available = false, reduced = false, coarse = false,
        disposed = false
    private var bounds = Rect(0, 0, 0, 0), viewport = Rect(0, 0, 0, 0), prefix = "layout.split"
    private var announcement: (text: String, at: Double)?
    private var bubbleText: String?, bubbleMotion: Motion?, bubbleShowing = false,
        bubbleProgress = 0.0
    private var bubbleWidth = 0.0
    var normalCommands: [DrawCommand] = [], activeCommands: [DrawCommand] = [],
        guideCommands: [DrawCommand] = [], bubbleCommands: [DrawCommand] = []

    public init(
        defaultSize: Double = 40, min: Double = 15, max: Double = 85,
        direction: Direction = .horizontal, stackBelow: Double = 640,
        label: String = "Resize panes", magnets: Magnets = .disabled
    ) {
        let hi = max.isFinite ? Swift.min(100, Swift.max(0, max)) : 85
        maximum = hi
        minimum = min.isFinite ? Swift.min(hi, Swift.max(0, min)) : Swift.min(15, hi)
        self.defaultSize =
            defaultSize.isFinite ? Swift.min(hi, Swift.max(0, defaultSize)) : Swift.min(40, hi)
        self.size = self.defaultSize
        shownSize = self.defaultSize
        self.direction = direction
        self.stackBelow = stackBelow.isFinite ? Swift.max(0, stackBelow) : 640
        self.label = label
        switch magnets {
        case .disabled: self.magnets = []
        case .custom(let values): self.magnets = values
        case .standard:
            self.magnets = [
                (0.0, "Collapse"), (100.0 / 3, "One third"), (50, "Half"),
                (200.0 / 3, "Two thirds"),
            ].filter { $0.0 <= hi }.map { .point($0.0, label: $0.1) }
        }
    }
    private func accepts(_ time: Double) -> Bool { !disposed && time.isFinite && time >= lastTime }
    private static func valid(_ r: Rect) -> Bool {
        [r.x, r.y, r.width, r.height].allSatisfy(\.isFinite) && r.width >= 0 && r.height >= 0
            && r.width <= 16384 && r.height <= 16384
    }
    private static func percent(_ n: Double) -> String { "\(Int(n.rounded()))%" }
    private mutating func sample(at time: Double) {
        if let m = motion {
            let p = Swift.min(1, Swift.max(0, (time - m.at) / m.duration))
            shownSize = m.from + (m.to - m.from) * Self.easing(p, bounce: m.bounce)
            if p >= 1 || reduced || !visible {
                shownSize = size
                motion = nil
            }
        }
        if let m = bubbleMotion {
            let p = Swift.min(1, Swift.max(0, (time - m.at) / m.duration))
            bubbleProgress = m.from + (m.to - m.from) * Self.easing(p, bounce: 0.25)
            if p >= 1 || reduced || !visible {
                bubbleProgress = m.to
                bubbleMotion = nil
                if !bubbleShowing { bubbleText = nil }
            }
        }
        if let a = announcement, time >= a.at {
            effects.append(.announce(a.text))
            announcement = nil
        }
        lastTime = time
    }
    /// The exact 32-segment, three-decimal springEasing curve in helpers.tsx.
    static func easing(_ p: Double, bounce: Double) -> Double {
        if p <= 0 { return 0 }
        if p >= 1 { return 1 }
        return UISourceSpring.value(UISourceSpring.cachedSamples(bounce: bounce), at: p)
    }
    public mutating func prepare(
        in rect: Rect, viewport: Rect, at time: Double, available: Bool = true,
        reducedMotion: Bool = false, coarse: Bool = false, id: String = "layout.split"
    ) {
        guard accepts(time), Self.valid(rect), Self.valid(viewport) else { return }
        self.reduced = reducedMotion
        self.coarse = coarse
        self.available = available
        self.prefix = id
        bounds = rect
        self.viewport = viewport
        let clipped = rect.clipped(to: viewport)
        visible = available && clipped.width > 0 && clipped.height > 0
        sample(at: time)
        if !visible {
            endPointer(at: time)
            motion = nil
            shownSize = size
            bubbleMotion = nil
            bubbleProgress = 0
            bubbleText = nil
            announcement = nil
        }
        rebuild()
    }
    private mutating func commit(
        _ value: Double, animated: String? = nil, at time: Double, collapse: Bool = true
    ) {
        sample(at: time)
        let clamped = Swift.min(maximum, Swift.max(0, value)),
            next = collapse && pointer == nil && clamped < minimum ? 0 : clamped
        size = next
        if let animated, visible, !reduced, shownSize != next {
            motion = Motion(
                from: shownSize, to: next, at: time, duration: animated == "reset" ? 0.4 : 0.25,
                bounce: animated == "reset" ? 0.1 : 0.25)
        } else {
            motion = nil
            shownSize = next
        }
        revision &+= 1
        rebuild()
    }
    /// Accessibility/direct setting follows the source's keyboard clamp/collapse.
    @discardableResult public mutating func setValue(_ value: Double, at time: Double) -> Bool {
        guard accepts(time), available, value.isFinite else { return false }
        commit(value, at: time)
        return true
    }
    @discardableResult public mutating func reset(at time: Double) -> Bool {
        guard accepts(time), available else { return false }
        commit(defaultSize, animated: "reset", at: time)
        return true
    }
    @discardableResult public mutating func doubleClick(at time: Double) -> Bool { reset(at: time) }
    @discardableResult public mutating func key(
        _ key: String, at time: Double, modifiers: UICompositeModifiers = [],
        isEditing: Bool = false, isComposing: Bool = false
    ) -> Bool {
        guard accepts(time), available, !isEditing, !isComposing, let g = layout else {
            return false
        }
        var jump = 0
        if !magnets.isEmpty {
            if key == "PageUp" {
                jump = 1
            } else if key == "PageDown" {
                jump = -1
            } else if !modifiers.intersection([.control, .command]).isEmpty,
                !modifiers.contains(.option)
            {
                if key == "ArrowRight" || key == "ArrowUp" {
                    jump = 1
                } else if key == "ArrowLeft" || key == "ArrowDown" {
                    jump = -1
                }
            }
        }
        if jump != 0,
            let to = UIMagnet.next(
                size, direction: jump, marks: magnets, options: .init(range: 0...100))
        {
            commit(to, animated: "snap", at: time)
            return true
        }
        let step = modifiers.contains(.shift) ? 10.0 : 2.0
        let d: Double?
        if g.horizontal {
            d = key == "ArrowLeft" ? -step : (key == "ArrowRight" ? step : nil)
        } else {
            d = key == "ArrowUp" ? -step : (key == "ArrowDown" ? step : nil)
        }
        if let d {
            commit(size == 0 && d > 0 ? minimum : size + d, at: time)
            return true
        }
        if key == "Home" || key == "End" {
            commit(key == "Home" ? 0 : maximum, at: time)
            return true
        }
        if key == "Enter" { return reset(at: time) }
        return false
    }
    /// Capture is a requested host lease. Only a host focus acknowledgement calls
    /// `focus`; requesting focus here never claims native responder success.
    @discardableResult public mutating func pointerDown(
        id: Int = 0, x: Double, y: Double, touch: Bool = false, pen: Bool = false, button: Int = 0,
        modifiers: UICompositeModifiers = [], at time: Double
    ) -> Bool {
        guard accepts(time), visible, button == 0, x.isFinite, y.isFinite, let g = layout,
            g.hit.contains(x, y)
        else { return false }
        sample(at: time)
        endPointer(at: time)
        magnetState = UIMagnet.State()
        lastZoneIndex = nil
        snapLabel = nil
        pointer = Pointer(id: id, touch: touch, coarse: touch || pen)
        effects.append(.capturePointer(id, true))
        effects.append(.focus(prefix + ".divider"))
        revision &+= 1
        rebuild()
        return true
    }
    @discardableResult public mutating func pointerMove(
        id: Int = 0, x: Double, y: Double, buttons: Int = 1, modifiers: UICompositeModifiers = [],
        additionalTouches: Int = 0, at time: Double
    ) -> Bool {
        guard accepts(time), let p = pointer, p.id == id, x.isFinite, y.isFinite, let g = layout
        else { return false }
        sample(at: time)
        // usePointerDrag treats a zero-buttons move as release without applying it.
        if buttons == 0 {
            endPointer(at: time)
            rebuild()
            return true
        }
        let length = g.horizontal ? bounds.width : bounds.height
        guard length > 0 else {
            endPointer(at: time)
            rebuild()
            return true
        }
        let raw = Swift.min(
            100, Swift.max(0, 100 * (g.horizontal ? (x - bounds.x) : (y - bounds.y)) / length))
        let r = UIMagnet.resolve(
            raw, marks: magnets, state: magnetState,
            options: .init(
                range: 0...100, pixels: length, radius: p.coarse ? 12 : 8,
                release: p.coarse ? 26 : 18), at: time,
            bypass: modifiers.contains(.option) || additionalTouches > 0)
        magnetState = r.state
        snapLabel = r.snapped?.label
        if r.captured, let hit = r.snapped {
            announcement = ("Snapped to " + (hit.label ?? Self.percent(hit.value)), time + 0.35)
            if p.touch { effects.append(.haptic) }
        }
        if r.zone?.index != lastZoneIndex {
            lastZoneIndex = r.zone?.index
            if let zone = r.zone, zone.pull == .inside, let label = zone.label, r.snapped == nil {
                announcement = ("In " + label, time + 0.35)
            }
        }
        updateBubble(show: r.snapped?.label != nil, at: time)
        // Source keeps the previous transition when the resolved value is equal.
        let value = Swift.min(maximum, Swift.max(0, r.value))
        if value != size {
            commit(
                value, animated: r.captured || r.released ? "snap" : nil, at: time, collapse: false)
        } else {
            revision &+= 1
            rebuild()
        }
        return true
    }
    @discardableResult public mutating func pointerUp(
        id: Int = 0, x: Double, y: Double, cancelled: Bool = false, at time: Double
    ) -> Bool {
        guard accepts(time), pointer?.id == id, x.isFinite, y.isFinite else { return false }
        sample(at: time)
        endPointer(at: time)
        rebuild()
        return true
    }
    /// Pointercancel, lost capture and ordinary release share source onEnd:
    /// preserve the last move, then close if it is strictly below the minimum.
    private mutating func endPointer(at time: Double) {
        guard let p = pointer else { return }
        pointer = nil
        effects.append(.capturePointer(p.id, false))
        magnetState = UIMagnet.State()
        lastZoneIndex = nil
        snapLabel = nil
        updateBubble(show: false, at: time)
        if size > 0 && size < minimum { commit(0, animated: "reset", at: time) }
        revision &+= 1
    }
    public mutating func cancel(at time: Double) {
        guard accepts(time) else { return }
        sample(at: time)
        endPointer(at: time)
        rebuild()
    }
    public mutating func focus(_ id: String?, at time: Double) {
        guard accepts(time) else { return }
        sample(at: time)
        focusedID = id
        rebuild()
    }
    public mutating func unmount(at time: Double) {
        guard accepts(time) else { return }
        sample(at: time)
        endPointer(at: time)
        effects.removeAll {
            if case .capturePointer(_, false) = $0 { return false }
            return true
        }
        announcement = nil
        motion = nil
        bubbleMotion = nil
        bubbleText = nil
        shownSize = size
        visible = false
        available = false
        disposed = true
        layout = nil
        normalCommands = []
        activeCommands = []
        guideCommands = []
        bubbleCommands = []
    }
    public mutating func takeEffects() -> [Effect] {
        defer { effects.removeAll(keepingCapacity: true) }
        return effects
    }
    private mutating func updateBubble(show: Bool, at time: Double) {
        if show, let snapLabel, bubbleText != snapLabel {
            bubbleText = snapLabel
            bubbleWidth = UIToolbarDrawing.width(snapLabel, size: 12) + 16
            metricRevision &+= 1
        }
        guard show != bubbleShowing else { return }
        bubbleShowing = show
        if reduced || !visible {
            bubbleProgress = show ? 1 : 0
            bubbleMotion = nil
            if !show { bubbleText = nil }
        } else {
            bubbleMotion = Motion(
                from: bubbleProgress, to: show ? 1 : 0, at: time, duration: show ? 0.25 : 0.1,
                bounce: 0.25)
        }
    }
}

private extension UISplitPane {
    mutating func rebuild() {
        guard !disposed else { return }
        let horizontal =
            direction == .horizontal && !(bounds.width > 0 && bounds.width < stackBelow)
        let extent = horizontal ? bounds.width : bounds.height
        let firstExtent = Swift.min(extent, Swift.max(0, extent * shownSize / 100)),
            start = (horizontal ? bounds.x : bounds.y) + firstExtent
        let net = coarse ? 0.0 : -1.0, hitWidth = coarse ? 32.0 : 7.0, margin = coarse ? 16.0 : 4.0
        let first =
            horizontal
            ? Rect(bounds.x, bounds.y, firstExtent, bounds.height)
            : Rect(bounds.x, bounds.y, bounds.width, firstExtent)
        let second =
            horizontal
            ? Rect(
                start + net, bounds.y, Swift.max(0, bounds.width - firstExtent - net), bounds.height
            )
            : Rect(
                bounds.x, start + net, bounds.width, Swift.max(0, bounds.height - firstExtent - net)
            )
        let divider =
            horizontal
            ? Rect(start - margin, bounds.y, hitWidth, bounds.height)
            : Rect(bounds.x, start - margin, bounds.width, hitWidth)
        let hit = divider.clipped(to: bounds).clipped(to: viewport)
        let labelAt = UIMagnet.at(size, marks: magnets, options: .init(range: 0...100)).label
        let valueText =
            magnets.isEmpty ? nil : Self.percent(size) + (labelAt.map { ", " + $0 } ?? "")
        let accessibility = Accessibility(
            label: label, orientation: horizontal ? "vertical" : "horizontal", minimum: 0,
            maximum: maximum, value: size.rounded(), valueText: valueText,
            keyShortcuts: magnets.isEmpty ? nil : "PageUp PageDown")
        layout = Layout(
            bounds: bounds, first: first, second: second, divider: divider, hit: hit,
            horizontal: horizontal, accessibility: accessibility)
        let normalStart = start - (coarse ? 0.5 : 1), activeStart = start - (coarse ? 0.5 : 2)
        let normal =
            horizontal
            ? Rect(normalStart, bounds.y, 1, bounds.height)
            : Rect(bounds.x, normalStart, bounds.width, 1)
        let thick =
            horizontal
            ? Rect(activeStart, bounds.y, 3, bounds.height)
            : Rect(bounds.x, activeStart, bounds.width, 3)
        normalCommands = [.clip(bounds), .fill(normal, .line)]
        activeCommands = [.clip(bounds), .fill(thick, .accent)]
        if coarse {
            let grip =
                horizontal
                ? Rect(start - 6, bounds.y + (bounds.height - 36) / 2, 12, 36)
                : Rect(bounds.x + (bounds.width - 36) / 2, start - 6, 36, 12)
            normalCommands += [.rounded(grip, 6, .panel), .roundedStroke(grip, 6, 1, .line)]
            activeCommands += [.rounded(grip, 6, .panel), .roundedStroke(grip, 6, 1, .accent)]
        }
        normalCommands.append(.unclip)
        activeCommands.append(.unclip)
        guideCommands = []
        if pointer != nil, !magnets.isEmpty {
            guideCommands.append(.clip(bounds))
            for v in stops where v > 0 && v <= maximum {
                let r =
                    horizontal
                    ? Rect(bounds.x + bounds.width * v / 100 - 1, bounds.y, 1, bounds.height)
                    : Rect(bounds.x, bounds.y + bounds.height * v / 100 - 1, bounds.width, 1)
                guideCommands.append(.fill(r, .accent.opacity(abs(v - size) < 1e-6 ? 1 : 0.35)))
            }
            guideCommands.append(.unclip)
        }
        bubbleCommands = []
        if let text = bubbleText, bubbleProgress > 0 {
            let p = Swift.min(1, Swift.max(0, bubbleProgress)),
                scale = bubbleShowing ? 0.9 + 0.1 * p : 0.95 + 0.05 * p
            let centerX = horizontal ? start - 0.5 : bounds.x + bounds.width / 2,
                top = horizontal ? bounds.y + 12 : start - 0.5 - 14
            let bubble = Rect(
                centerX - bubbleWidth * scale / 2,
                top + (bubbleShowing ? 4 * (1 - p) : 2 * (1 - p)), bubbleWidth * scale, 28 * scale)
            bubbleCommands = [
                .clip(bounds), .rounded(bubble, 6, .text.opacity(p)),
                .centerText(bubble, text, 12 * scale, .onPrimary.opacity(p), false), .unclip,
            ]
        }
    }
}

public extension UISplitPane {
    /// Appends cached divider chrome only. Prepare and draw child controls first;
    /// the divider paints last and retains pointer precedence over child hits.
    func draw<L: ControlDrawing>(
        id: String = "layout.split", focused: String? = nil, hovered: String? = nil,
        into list: inout L
    ) {
        guard visible, !disposed, let g = layout else { return }
        list.commands.append(contentsOf: guideCommands)
        list.commands.append(
            contentsOf: pointer != nil || (focused ?? focusedID) == id + ".divider"
                || hovered == id + ".divider" ? activeCommands : normalCommands)
        list.commands.append(contentsOf: bubbleCommands)
        guard g.hit.width > 0, g.hit.height > 0 else { return }
        var region = ControlRegion<L.Action>(
            g.hit, .choose, id + ".divider", accessibilityLabel: g.accessibility.label,
            accessibilityRole: .separator)
        region.keyboardID = id + ".divider"
        region.accessibilityOrientation = g.horizontal ? .vertical : .horizontal
        region.accessibilityMinimum = 0
        region.accessibilityMaximum = maximum
        region.accessibilityValue = g.accessibility.value
        region.accessibilityValueDescription = g.accessibility.valueText
        region.accessibilityKeyShortcuts = g.accessibility.keyShortcuts
        region.accessibilityHelp =
            "Arrow keys resize; Shift makes big steps. Home closes, End maximizes; Enter or double-click resets."
        region.accessibilityEnabled = available
        region.slider = UISliderValue(size, range: 0...maximum, step: 1, snapsToStep: false)
        list.hits.append(region)
    }
}
