import Foundation

/// Region-local application navigation. The host owns its clock, arbitrary main
/// content and native focus; all outward changes are typed intents.
public struct UICollapsibleSidebar: Sendable {
    public enum Symbol: String, Sendable { case home, inbox, users }
    public struct Item: Sendable, Equatable {
        public var value, label: String, icon: IconName?, count: Int?, badge: String?,
            symbol: Symbol?
        public init(
            _ value: String, _ label: String, icon: IconName? = nil, count: Int? = nil,
            badge: String? = nil, symbol: Symbol? = nil
        ) {
            self.value = value
            self.label = label
            self.icon = icon
            self.count = count
            self.badge = badge
            self.symbol = symbol
        }
    }
    public enum Entry: Sendable, Equatable {
        case item(Item)
        case heading(String)
    }
    public struct User: Sendable, Equatable {
        public var name: String, detail: String?
        public init(_ name: String, detail: String? = nil) {
            self.name = name
            self.detail = detail
        }
    }
    public enum Effect: Sendable, Equatable {
        case selectionChanged(String)
        case collapsedChanged(Bool)
        case focus(String)
    }
    public enum PanelPhase: String, Sendable { case stable, exiting, entering }
    public struct Panel: Sendable, Equatable {
        public let item: Item?, bounds: Rect, opacity, offsetY: Double
    }
    public let title: String, user: User?, hotkey: String?
    public private(set) var entries: [Entry], value: String?, collapsed: Bool
    public let controlledSelection, controlledCollapse: Bool
    public internal(set) var layout: Layout?, panel: Panel?, focusedID: String?, tooltip: Tooltip?
    public private(set) var lastTime = 0.0, revision = 0, visible = false, available = false,
        reducedMotion = false, coarse = false
    public private(set) var panelPhase: PanelPhase = .stable
    public var items: [Item] {
        entries.compactMap {
            if case .item(let item) = $0 { return item }
            return nil
        }
    }
    public var current: Item? { items.first { $0.value == value } ?? items.first }
    public var isAnimating: Bool {
        visible
            && (widthMotion.active || labelMotion.active || indicatorMotion.active
                || shieldMotion.active || tooltipMotion != nil || panelPhase != .stable)
    }
    public var nextDeadline: Double? {
        guard visible, !disposed else { return nil }
        return [
            isAnimating ? lastTime + 1 / (coarse ? 30 : 60) : nil, tooltipDue,
            tooltipMotion.map { $0.at + $0.duration },
        ].compactMap { $0 }.min()
    }
    let hasDefaultCollapsed: Bool
    var disposed = false, measured = false, narrow = false, prefix = "nav.sidebar",
        bounds = Rect(0, 0, 0, 0), viewport = Rect(0, 0, 0, 0)
    var widthMotion = Scalar(220), labelMotion = Scalar(1), indicatorMotion = Scalar(0),
        shieldMotion = Scalar(0)
    var effects: [Effect] = [], hoveredID: String?, tooltipOwner: String?, tooltipDue: Double?
    var tooltipMotion: TooltipMotion?
    var presented: Item?, pending: Item?, panelAt = 0.0, panelOpacity = 1.0, panelOffset = 0.0,
        hasIndicator = false
    public init(
        items: [Entry], title: String = "", user: User? = nil, value: String? = nil,
        defaultValue: String? = nil, collapsed: Bool? = nil, defaultCollapsed: Bool? = nil,
        hotkey: String? = "["
    ) {
        entries = items
        self.title = title
        self.user = user
        self.hotkey = hotkey?.isEmpty == true ? nil : hotkey
        controlledSelection = value != nil
        controlledCollapse = collapsed != nil
        hasDefaultCollapsed = defaultCollapsed != nil
        let navItems: [Item] = items.compactMap {
            if case .item(let item) = $0 { return item }
            return nil
        }
        let selected = value ?? defaultValue ?? navItems.first?.value
        self.value = selected
        self.collapsed = collapsed ?? defaultCollapsed ?? false
        widthMotion = Scalar(self.collapsed ? 60 : 220)
        labelMotion = Scalar(self.collapsed ? 0 : 1)
        presented = navItems.first { $0.value == selected } ?? navItems.first
    }
    func accepts(_ time: Double) -> Bool { !disposed && time.isFinite && time >= lastTime }
    static func valid(_ r: Rect) -> Bool {
        [r.x, r.y, r.width, r.height].allSatisfy(\.isFinite) && r.width >= 0 && r.height >= 0
            && r.width <= 16384 && r.height <= 16384
    }
    public mutating func prepare(
        in rect: Rect, viewport: Rect, at time: Double, available: Bool = true,
        reducedMotion: Bool = false, coarse: Bool = false, id: String = "nav.sidebar"
    ) {
        guard accepts(time), Self.valid(rect), Self.valid(viewport) else { return }
        bounds = rect
        self.viewport = viewport
        prefix = id
        self.available = available
        self.reducedMotion = reducedMotion
        self.coarse = coarse
        let clipped = rect.clipped(to: viewport)
        visible = available && clipped.width > 0 && clipped.height > 0
        narrow = rect.width < 440
        sample(at: time)
        if !measured {
            measured = true
            if narrow && !controlledCollapse && !hasDefaultCollapsed {
                requestCollapse(true, at: time)
            }
        }
        retarget(at: time)
        rebuild()
        updateTooltip(at: time)
        if !visible {
            focusedID = nil
            hoveredID = nil
            tooltipOwner = nil
            tooltipDue = nil
            tooltip = nil
            tooltipMotion = nil
        }
    }
    public mutating func synchronize(value: String, at time: Double) {
        guard accepts(time) else { return }
        sample(at: time)
        acceptSelection(value, at: time)
        retarget(at: time)
        rebuild()
        updateTooltip(at: time)
    }
    public mutating func synchronize(collapsed: Bool, at time: Double) {
        guard accepts(time) else { return }
        sample(at: time)
        self.collapsed = collapsed
        retarget(at: time)
        rebuild()
        updateTooltip(at: time)
    }
    public mutating func synchronize(items: [Entry], at time: Double) {
        guard accepts(time) else { return }
        sample(at: time)
        entries = items
        transitionPanel(to: current, at: time)
        retarget(at: time)
        rebuild()
        updateTooltip(at: time)
    }
    private mutating func requestCollapse(_ next: Bool, at time: Double) {
        if !controlledCollapse { collapsed = next }
        effects.append(.collapsedChanged(next))
        retarget(at: time)
    }
    private mutating func acceptSelection(_ next: String, at time: Double) {
        value = next
        transitionPanel(to: current, at: time)
    }
    private mutating func transitionPanel(to next: Item?, at time: Double) {
        if next?.value == (panelPhase == .exiting ? pending : presented)?.value {
            if panelPhase == .exiting { pending = next } else { presented = next }
            return
        }
        pending = next
        if !visible {
            presented = next
            panelPhase = .stable
            panelOpacity = 1
            panelOffset = 0
            return
        }
        if panelPhase != .exiting {
            panelPhase = .exiting
            panelAt = time
        }
    }
    @discardableResult public mutating func activate(_ value: String, at time: Double) -> Bool {
        guard accepts(time), visible, available, let layout else { return false }
        sample(at: time)
        if value == prefix + ".toggle", layout.toggleHit.width > 0, layout.toggleHit.height > 0 {
            requestCollapse(!collapsed, at: time)
            effects.append(.focus(value))
        } else if value == prefix + ".outside", narrow, !collapsed {
            requestCollapse(true, at: time)
        } else if let row = layout.rows.first(where: {
            $0.id == value && $0.item != nil && $0.hit.width > 0 && $0.hit.height > 0
        }), let item = row.item {
            if !controlledSelection { acceptSelection(item.value, at: time) }
            effects.append(.selectionChanged(item.value))
            effects.append(.focus(value))
            if narrow && !collapsed { requestCollapse(true, at: time) }
        } else {
            return false
        }
        revision += 1
        retarget(at: time)
        rebuild()
        updateTooltip(at: time)
        return true
    }
    /// The document hotkey responds only for a visible frame. Native button key
    /// activation is routed by the host through activate, preserving Tab order.
    @discardableResult public mutating func key(
        _ key: String, at time: Double, modifiers: UICompositeModifiers = [],
        isEditing: Bool = false, isComposing: Bool = false
    ) -> Bool {
        guard accepts(time), visible, available, !isEditing, !isComposing,
            modifiers.intersection([.command, .control, .option]).isEmpty, let hotkey,
            key == hotkey,
            (!modifiers.contains(.shift)
                || (hotkey.count == 1
                    && !hotkey.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) }))
        else { return false }
        sample(at: time)
        requestCollapse(!collapsed, at: time)
        revision += 1
        rebuild()
        updateTooltip(at: time)
        return true
    }
    public mutating func hover(_ id: String?, at time: Double) {
        guard accepts(time) else { return }
        sample(at: time)
        hoveredID = id
        updateTooltip(at: time)
    }
    /// Only call after the native responder has acknowledged focus.
    public mutating func focus(_ id: String?, at time: Double) {
        guard accepts(time) else { return }
        sample(at: time)
        focusedID = visible ? id : nil
        updateTooltip(at: time)
    }
    public mutating func takeEffects() -> [Effect] {
        defer { effects.removeAll(keepingCapacity: true) }
        return effects
    }
    public mutating func unmount(at time: Double) {
        guard accepts(time) else { return }
        lastTime = time
        disposed = true
        visible = false
        available = false
        layout = nil
        panel = nil
        tooltip = nil
        tooltipDue = nil
        tooltipOwner = nil
        tooltipMotion = nil
        focusedID = nil
        hoveredID = nil
        effects = []
        widthMotion.snap()
        labelMotion.snap()
        indicatorMotion.snap()
        shieldMotion.snap()
        panelPhase = .stable
    }
    mutating func retarget(at time: Double) {
        let snap = !visible || reducedMotion
        widthMotion.target(collapsed ? 60 : 220, at: time, duration: 0.4, spring: true, snap: snap)
        labelMotion.target(collapsed ? 0 : 1, at: time, duration: 0.15, snap: snap)
        shieldMotion.target(narrow && !collapsed ? 1 : 0, at: time, duration: 0.2, snap: snap)
        var y = 58.0
        for entry in entries {
            switch entry {
            case .heading: y += 29
            case .item(let item):
                if item.value == value {
                    indicatorMotion.target(
                        y, at: time, duration: 0.45, spring: true, bounce: 0.2,
                        snap: snap || !hasIndicator)
                    hasIndicator = true
                }
                y += (coarse ? 36 : 32) + 2
            }
        }
    }
    mutating func sample(at time: Double) {
        lastTime = time
        let snap = !visible || reducedMotion
        widthMotion.sample(at: time, snap: snap)
        labelMotion.sample(at: time, snap: snap)
        indicatorMotion.sample(at: time, snap: snap)
        shieldMotion.sample(at: time, snap: snap)
        if panelPhase != .stable {
            if !visible {
                presented = pending
                panelPhase = .stable
                panelOpacity = 1
                panelOffset = 0
            } else {
                let exitDuration = reducedMotion ? 0.1 : 0.08,
                    enterDuration = reducedMotion ? 0.15 : 0.22
                if panelPhase == .exiting, time >= panelAt + exitDuration {
                    presented = pending
                    panelPhase = .entering
                    panelAt += exitDuration
                }
                if panelPhase == .exiting {
                    let p = min(1, max(0, (time - panelAt) / exitDuration))
                    panelOpacity = 1 - (reducedMotion ? p : Self.bezier(p, x1: 0.4, x2: 1))
                    panelOffset = 0
                } else {
                    let p = min(1, max(0, (time - panelAt) / enterDuration)),
                        e = reducedMotion ? p : Self.bezier(p, x1: 0, x2: 0.58)
                    panelOpacity = e
                    panelOffset = reducedMotion ? 0 : 6 * (1 - e)
                    if p >= 1 { panelPhase = .stable }
                }
            }
        }
        sampleTooltip(at: time)
        if let due = tooltipDue, time >= due {
            tooltipDue = nil
            showTooltip(at: due)
            sampleTooltip(at: time)
        }
    }
    struct Scalar: Sendable {
        var value: Double, to: Double, from: Double, began: Double?, duration = 0.0, spring = false,
            bounce = 0.1
        init(_ value: Double) {
            self.value = value
            to = value
            from = value
        }
        var active: Bool { began != nil }
        mutating func snap() {
            value = to
            began = nil
        }
        mutating func target(
            _ target: Double, at time: Double, duration: Double, spring: Bool = false,
            bounce: Double = 0.1, snap: Bool = false
        ) {
            sample(at: time, snap: snap)
            guard target != to else { return }
            from = value
            to = target
            began = time
            self.duration = duration
            self.spring = spring
            self.bounce = bounce
            if snap { self.snap() }
        }
        mutating func sample(at time: Double, snap: Bool) {
            guard let began else { return }
            let p = min(1, max(0, (time - began) / duration))
            if snap || p >= 1 {
                self.snap()
                return
            }
            value =
                from + (to - from)
                * (spring
                    ? UICollapsibleSidebar.softSpring(p, bounce: bounce)
                    : (duration == 0.15 ? UICollapsibleSidebar.bezier(p, x1: 0.4, x2: 0.2) : p))
        }
    }
    static func bezier(_ p: Double, x1: Double, x2: Double) -> Double {
        if p <= 0 { return 0 }
        if p >= 1 { return 1 }
        return UICubicBezier.value(p, x1: x1, y1: 0, x2: x2, y2: 1)
    }
    static func softSpring(_ p: Double, bounce: Double = 0.1) -> Double {
        UISourceSpring.value(UISourceSpring.cachedSamples(bounce: bounce), at: p)
    }
}
