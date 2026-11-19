#if os(macOS)
    import AppKit
    import MetalKit
    import OneShotUI
    import OneShotUIMetal

    @MainActor private final class MenuPanel: NSPanel {
        var cancel: (() -> Void)?
        override var canBecomeKey: Bool { true }
        override func cancelOperation(_ sender: Any?) { cancel?() }
    }
    @MainActor private final class MenuAXItem: NSAccessibilityElement {
        private final class Action: @unchecked Sendable {
            let lock = NSLock()
            var enabled = false
            var press: (@MainActor @Sendable () -> Void)?
        }
        nonisolated private let action = Action()
        func configure(enabled: Bool, press: @escaping @MainActor @Sendable () -> Void) {
            action.lock.withLock {
                action.enabled = enabled
                action.press = press
            }
        }
        nonisolated override func accessibilityPerformPress() -> Bool {
            let callback = action.lock.withLock { action.enabled ? action.press : nil }
            guard let callback else { return false }
            Task { @MainActor in callback() }
            return true
        }
    }
    @MainActor private final class MenuCanvas: MTKView {
        let renderer: MetalRenderer
        var key: ((NSEvent) -> Void)?
        var hover: ((Int) -> Void)?
        var select: ((Int) -> Void)?
        var dismiss: (() -> Void)?
        var layout: UIMenuPanelLayout?
        var items: [UIMenuItem] = []
        var tracking: NSTrackingArea?
        var elements: [Int: MenuAXItem] = [:]
        private var hoveredRow: Int?
        override var isFlipped: Bool { true }
        override var acceptsFirstResponder: Bool { true }
        init(resolveInk: @escaping @MainActor (Ink) -> Ink) throws {
            guard let device = MTLCreateSystemDefaultDevice() else {
                throw MetalRenderer.RenderError.unavailable
            }
            renderer = try MetalRenderer(device: device, resolveInk: resolveInk)
            super.init(frame: .zero, device: device)
            colorPixelFormat = .bgra8Unorm
            clearColor = MTLClearColorMake(0, 0, 0, 0)
            isPaused = true
            enableSetNeedsDisplay = true
            delegate = renderer
            wantsLayer = true
            layer?.isOpaque = false
            layer?.cornerRadius = 10
            layer?.masksToBounds = true
            setAccessibilityElement(true)
            setAccessibilityRole(.menu)
            setAccessibilityLabel("Document actions")
        }
        required init(coder: NSCoder) { fatalError() }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let tracking { removeTrackingArea(tracking) }
            let area = NSTrackingArea(
                rect: .zero,
                options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self, userInfo: nil)
            tracking = area
            addTrackingArea(area)
        }
        private func row(_ event: NSEvent) -> Int? {
            guard let layout else { return nil }
            let point = convert(event.locationInWindow, from: nil)
            return layout.rows.firstIndex { $0.contains(point.x, point.y) }
        }
        override func mouseMoved(with event: NSEvent) {
            if let index = row(event), index != hoveredRow {
                hoveredRow = index
                hover?(index)
            }
        }
        override func mouseExited(with event: NSEvent) { hoveredRow = nil }
        override func mouseDown(with event: NSEvent) {
            if let index = row(event) { select?(index) }
        }
        override func rightMouseDown(with event: NSEvent) { mouseDown(with: event) }
        override func keyDown(with event: NSEvent) { key?(event) }
        override func cancelOperation(_ sender: Any?) { dismiss?() }
        override func scrollWheel(with event: NSEvent) { dismiss?() }
        override func accessibilityChildren() -> [Any]? {
            elements.sorted { $0.key < $1.key }.map(\.value)
        }
        func paint(_ state: UIMenuState, level: Int, size: NSSize) {
            items = state.items(at: level)
            layout = UIMenuPanelLayout(
                items: items, selected: state.selection[level], at: Rect(0, 0, 0, 0),
                viewport: Rect(-8, -8, size.width + 16, size.height + 16), width: size.width)
            guard let layout else { return }
            var list = DrawingList<ControlAction>(width: size.width, height: size.height)
            UIContextMenu.draw(
                items, selected: state.selection[level], layout: layout,
                expandedIndex: level + 1 < state.selection.count ? state.selection[level] : nil,
                into: &list)
            renderer.commands = list.commands
            var next: [Int: MenuAXItem] = [:]
            for (index, item) in items.enumerated() {
                if case .separator = item.kind { continue }
                if case .label = item.kind { continue }
                let box = layout.rows[index].clipped(to: Rect(0, 0, size.width, size.height))
                guard box.height > 0 else { continue }
                let element = elements[index] ?? MenuAXItem()
                element.setAccessibilityRole(.menuItem)
                element.setAccessibilityLabel(item.title)
                element.setAccessibilityEnabled(item.enabled)
                element.setAccessibilityValue(item.checked.map { NSNumber(value: $0) })
                element.setAccessibilitySelected(index == state.selection[level])
                if !item.children.isEmpty {
                    element.setAccessibilityExpanded(
                        level + 1 < state.selection.count && state.selection[level] == index)
                }
                element.setAccessibilityParent(self)
                if let window {
                    element.setAccessibilityFrame(
                        window.convertToScreen(
                            convert(
                                NSRect(x: box.x, y: box.y, width: box.width, height: box.height),
                                to: nil)))
                }
                element.configure(enabled: item.navigable) { [weak self] in self?.select?(index) }
                next[index] = element
            }
            elements = next
            needsDisplay = true
        }
    }

    /// A Metal-drawn native menu. Theme, material, scale and actions are supplied by its host.
    @MainActor public final class NativeContextMenu: NSObject {
        public private(set) var state: UIMenuState
        public var onSelect: ((UIMenuSelection) -> Void)?
        public var onClose: (() -> Void)?
        public var isVisible: Bool { panels.first?.isVisible == true }
        private let label: String
        private let resolveInk: @MainActor (Ink) -> Ink
        private let glass: @MainActor () -> Bool
        private let blur: @MainActor () -> Bool
        private let dark: @MainActor () -> Bool
        private let reducedMotion: @MainActor () -> Bool
        private let textScale: @MainActor () -> Double
        private var panels: [MenuPanel] = []
        private var canvases: [MenuCanvas] = []
        private var effects: [NSVisualEffectView] = []
        private weak var owner: NSWindow?
        private weak var previousResponder: NSResponder?
        private var origin = Rect(0, 0, 0, 0), viewport = Rect(0, 0, 0, 0)
        private var screenRect = NSRect.zero
        private var scale = 1.0
        private var monitor: Any?
        private var observers: [NSObjectProtocol] = []
        private var hoverTask: Task<Void, Never>?
        private var animation: Timer?
        private var springs: [ObjectIdentifier: ControlSpring] = [:]
        private var closed = true
        public init(
            items: [UIMenuItem], label: String = "Actions",
            resolveInk: @escaping @MainActor (Ink) -> Ink,
            glass: @escaping @MainActor () -> Bool = { false },
            blur: @escaping @MainActor () -> Bool = { true },
            dark: @escaping @MainActor () -> Bool = { false },
            reducedMotion: @escaping @MainActor () -> Bool = {
                NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            }, textScale: @escaping @MainActor () -> Double = { 1 }
        ) {
            state = UIMenuState(items)
            self.label = label
            self.resolveInk = resolveInk
            self.glass = glass
            self.blur = blur
            self.dark = dark
            self.reducedMotion = reducedMotion
            self.textScale = textScale
            super.init()
        }
        public func show(at point: NSPoint, in view: NSView) throws {
            close(restoreFocus: false)
            guard let window = view.window else { return }
            owner = window
            previousResponder = window.firstResponder
            closed = false
            screenRect = window.screen?.visibleFrame ?? NSScreen.main!.visibleFrame
            scale = min(2, max(0.75, textScale()))
            let screen = window.convertToScreen(
                NSRect(origin: view.convert(point, to: nil), size: .zero)
            ).origin
            origin = Rect(
                (screen.x - screenRect.minX) / scale, (screenRect.maxY - screen.y) / scale, 0, 0)
            viewport = Rect(0, 0, screenRect.width / scale, screenRect.height / scale)
            do { try refresh() } catch {
                close(restoreFocus: false)
                throw error
            }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [
                .leftMouseDown, .rightMouseDown, .scrollWheel,
            ]) { [weak self] event in
                MainActor.assumeIsolated {
                    if let self,
                        event.type == .scrollWheel
                            || !self.panels.contains(where: { $0 === event.window })
                    {
                        self.close(restoreFocus: false)
                    }
                }
                return event
            }
            for (name, object) in [
                (NSWindow.willCloseNotification, window as AnyObject),
                (NSWindow.didResizeNotification, window as AnyObject),
                (NSWindow.didMoveNotification, window as AnyObject),
                (NSApplication.didResignActiveNotification, NSApp as AnyObject),
            ] {
                observers.append(
                    NotificationCenter.default.addObserver(
                        forName: name, object: object, queue: .main
                    ) { [weak self] _ in Task { @MainActor in self?.close(restoreFocus: false) } })
            }
        }
        public func refreshAppearance() {
            guard !closed else { return }
            try? refresh()
        }
        private func refresh() throws {
            guard !closed, let owner else { return }
            while panels.count > state.selection.count {
                panels.removeLast().close()
                canvases.removeLast()
                effects.removeLast()
            }
            var previous: UIMenuPanelLayout?
            for level in state.selection.indices {
                let items = state.items(at: level)
                let anchor: Rect
                if let previous {
                    let index = state.selection[level - 1]
                    anchor =
                        previous.rows.indices.contains(index) ? previous.rows[index] : previous.rect
                } else {
                    anchor = origin
                }
                let layout = UIMenuPanelLayout(
                    items: items, selected: state.selection[level], at: anchor, viewport: viewport,
                    submenu: level > 0)
                previous = layout
                let panel: MenuPanel, canvas: MenuCanvas
                if level < panels.count {
                    panel = panels[level]
                    canvas = canvases[level]
                } else {
                    canvas = try MenuCanvas(resolveInk: resolveInk)
                    panel = MenuPanel(
                        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
                    panel.isOpaque = false
                    panel.backgroundColor = .clear
                    panel.hasShadow = true
                    panel.level = .popUpMenu
                    panel.isReleasedWhenClosed = false
                    let host = NSView()
                    host.wantsLayer = true
                    host.layer?.cornerRadius = 10
                    host.layer?.masksToBounds = true
                    let effect = NSVisualEffectView()
                    effect.material = .popover
                    effect.blendingMode = .behindWindow
                    effect.state = .active
                    host.addSubview(effect)
                    host.addSubview(canvas)
                    panel.contentView = host
                    effects.append(effect)
                    panels.append(panel)
                    canvases.append(canvas)
                    owner.addChildWindow(panel, ordered: .above)
                    canvas.key = { [weak self] event in self?.key(event) }
                    canvas.hover = { [weak self] index in self?.hover(index, level: level) }
                    canvas.select = { [weak self] index in self?.select(index, level: level) }
                    canvas.dismiss = { [weak self] in self?.close() }
                    panel.cancel = canvas.dismiss
                    panel.alphaValue = reducedMotion() ? 1 : 0
                }
                let title =
                    level == 0
                    ? label : state.items(at: level - 1)[state.selection[level - 1]].title
                panel.title = title
                canvas.setAccessibilityLabel(title)
                panel.appearance = NSAppearance(named: dark() ? .darkAqua : .aqua)
                let size = NSSize(
                    width: layout.rect.width * scale, height: layout.rect.height * scale)
                panel.setFrame(
                    NSRect(
                        x: screenRect.minX + layout.rect.x * scale,
                        y: screenRect.maxY - (layout.rect.y + layout.rect.height) * scale,
                        width: size.width, height: size.height), display: false)
                effects[level].frame = NSRect(origin: .zero, size: size)
                effects[level].isHidden = !glass() || !blur()
                canvas.frame = NSRect(origin: .zero, size: size)
                canvas.bounds = NSRect(
                    x: 0, y: 0, width: layout.rect.width, height: layout.rect.height)
                canvas.paint(state, level: level, size: canvas.bounds.size)
                if !panel.isVisible { panel.orderFront(nil) }
                canvas.draw()
            }
            if let panel = panels.last, let canvas = canvases.last {
                panel.makeKeyAndOrderFront(nil)
                panel.makeFirstResponder(canvas)
            }
            if panels.contains(where: { $0.alphaValue < 1 }) { startAnimation() }
        }
        private func startAnimation() {
            let now = ProcessInfo.processInfo.systemUptime
            for panel in panels where panel.alphaValue < 1 {
                let id = ObjectIdentifier(panel)
                if springs[id] == nil {
                    var value = ControlSpring(
                        0, time: now, style: .init(response: 0.25, damping: 0.75))
                    value.retarget(1, at: now)
                    springs[id] = value
                }
            }
            guard animation == nil else { return }
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
                guard let self else {
                    timer.invalidate()
                    return
                }
                MainActor.assumeIsolated {
                    guard !self.closed else {
                        self.animation?.invalidate()
                        self.animation = nil
                        return
                    }
                    let active = Set(self.panels.map(ObjectIdentifier.init))
                    self.springs = self.springs.filter { active.contains($0.key) }
                    for panel in self.panels {
                        let id = ObjectIdentifier(panel)
                        guard var spring = self.springs[id] else { continue }
                        spring.retarget(
                            1, at: ProcessInfo.processInfo.systemUptime,
                            reducedMotion: self.reducedMotion())
                        panel.alphaValue = min(1, max(0, spring.value))
                        self.springs[id] = spring.isAnimating ? spring : nil
                    }
                    if self.springs.isEmpty {
                        self.animation?.invalidate()
                        self.animation = nil
                    }
                }
            }
            animation = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        private func hover(_ index: Int, level: Int) {
            guard !closed else { return }
            hoverTask?.cancel()
            let items = state.items(at: level)
            guard items.indices.contains(index), items[index].navigable else {
                while state.selection.count > level + 1 { _ = state.closeSubmenu() }
                try? refresh()
                return
            }
            state.highlight(index, level: level)
            try? refresh()
            if !items[index].children.isEmpty, state.selection.count == level + 1 {
                hoverTask = Task { [weak self] in
                    do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                    guard !Task.isCancelled, let self, !self.closed else { return }
                    _ = self.state.openSubmenu()
                    try? self.refresh()
                }
            }
        }
        private func select(_ index: Int, level: Int) {
            guard !closed else { return }
            hoverTask?.cancel()
            state.highlight(index, level: level)
            // A disabled or obsolete row must never activate the previous selection.
            let items = state.items(at: level)
            guard items.indices.contains(index), items[index].navigable else { return }
            while state.selection.count > level + 1 { _ = state.closeSubmenu() }
            commit()
        }
        private func commit() {
            let result = state.activate()
            if let result, result.closesMenu {
                close()
                onSelect?(result)
            } else {
                try? refresh()
                if let result { onSelect?(result) }
            }
        }
        private func key(_ event: NSEvent) {
            guard !closed, event.modifierFlags.intersection([.command, .control, .option]).isEmpty
            else { return }
            hoverTask?.cancel()
            switch event.keyCode {
            case 53:
                if !state.closeSubmenu() {
                    close()
                    return
                }
            case 48:
                close()
                return
            case 125: state.move(1)
            case 126: state.move(-1)
            case 115: state.move(0, last: false)
            case 119: state.move(0, last: true)
            case 124: _ = state.openSubmenu()
            case 123:
                if !state.closeSubmenu() {
                    close()
                    return
                }
            case 36, 49:
                commit()
                return
            default:
                if let text = event.characters, text.count == 1 {
                    state.type(text, at: ProcessInfo.processInfo.systemUptime)
                }
            }
            try? refresh()
        }
        public func close(restoreFocus: Bool = true) {
            guard !closed else { return }
            closed = true
            hoverTask?.cancel()
            hoverTask = nil
            animation?.invalidate()
            animation = nil
            springs = [:]
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            for observer in observers { NotificationCenter.default.removeObserver(observer) }
            observers = []
            let wasKey = panels.contains { $0.isKeyWindow }
            for panel in panels {
                owner?.removeChildWindow(panel)
                panel.close()
            }
            panels = []
            canvases = []
            effects = []
            if restoreFocus, wasKey, let owner, owner.isVisible {
                owner.makeKeyAndOrderFront(nil)
                owner.makeFirstResponder(previousResponder)
            }
            onClose?()
        }
    }
#endif
