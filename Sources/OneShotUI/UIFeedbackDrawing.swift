import Foundation

public enum UIFeedbackDrawing {
    public static func append<L: ControlDrawing>(
        _ source: DrawingList<L.Action>, dx: Double = 0, dy: Double = 0, scale: Double = 1,
        anchor: UIChartVertex = .init(0, 0), opacity: Double = 1, interactive: Bool = true,
        clip: Rect, into list: inout L
    ) {
        func p(_ x: Double, _ y: Double) -> UIChartVertex {
            .init(anchor.x + (x - anchor.x) * scale + dx, anchor.y + (y - anchor.y) * scale + dy)
        }
        func r(_ box: Rect) -> Rect {
            let top = p(box.x, box.y)
            return Rect(top.x, top.y, box.width * scale, box.height * scale)
        }
        func ink(_ color: Ink) -> Ink { color.opacity(opacity) }
        for command in source.commands {
            let next: DrawCommand
            switch command {
            case .layer(let layer):
                let alpha = opacity.isFinite ? min(1, max(0, opacity)) : 1
                next = .layer(
                    UIDrawingLayer(
                        id: layer.id, revision: layer.revision, width: layer.width,
                        height: layer.height, in: r(layer.destination), rotation: layer.rotation,
                        opacity: layer.opacity * alpha, commands: layer.commands))
            case .backdrop(let a, let radius, let alpha):
                next = .backdrop(r(a), radius * scale, alpha * opacity)
            case .preparedImage(let a, let key, let alpha):
                next = .preparedImage(r(a), key, alpha * opacity)
            case .fill(let a, let c): next = .fill(r(a), ink(c))
            case .linearGradient(let a, let from, let to, let stops):
                next = .linearGradient(
                    r(a), from, to, stops.map { UIGradientStop($0.location, ink($0.ink)) })
            case .radialGradient(let a, let from, let fromRadius, let to, let toRadius, let stops):
                next = .radialGradient(
                    r(a), from, fromRadius, to, toRadius,
                    stops.map { UIGradientStop($0.location, ink($0.ink)) })
            case .marks(let marks, let shape, let c):
                next = .marks(
                    marks.map {
                        let a = p($0.x, $0.y)
                        return UIBatchMark(a.x, a.y, $0.size * scale, opacity: $0.opacity)
                    }, shape, ink(c))
            case .rounded(let a, let radius, let c): next = .rounded(r(a), radius * scale, ink(c))
            case .roundedStroke(let a, let radius, let w, let c):
                next = .roundedStroke(r(a), radius * scale, w * scale, ink(c))
            case .ellipse(let a, let c): next = .ellipse(r(a), ink(c))
            case .arc(let a, let s, let e, let w, let c): next = .arc(r(a), s, e, w * scale, ink(c))
            case .text(let a, let t, let s, let c, let m):
                next = .text(r(a), t, s * scale, ink(c), m)
            case .centerText(let a, let t, let s, let c, let m):
                next = .centerText(r(a), t, s * scale, ink(c), m)
            case .rightText(let a, let t, let s, let c, let m):
                next = .rightText(r(a), t, s * scale, ink(c), m)
            case .styledText(let a, let runs, let s, let m):
                next = .styledText(
                    r(a),
                    runs.map {
                        var run = $0
                        run.ink = ink(run.ink)
                        return run
                    }, s * scale, m)
            case .icon(let a, let i, let c): next = .icon(r(a), i, ink(c))
            case .rotatedIcon(let a, let i, let c, let angle):
                next = .rotatedIcon(r(a), i, ink(c), angle)
            case .line(let x, let y, let x2, let y2, let w, let c):
                let a = p(x, y), b = p(x2, y2)
                next = .line(a.x, a.y, b.x, b.y, w * scale, ink(c))
            case .clip(let a): next = .clip(r(a))
            case .clipRounded(let a, let radius): next = .clipRounded(r(a), radius * scale)
            case .unclip: next = .unclip
            default: next = command  // Feedback controls emit only the supported atoms above.
            }
            list.commands.append(next)
        }
        if interactive {
            let first = list.hits.count
            for var hit in source.hits {
                hit.rect = r(hit.rect)
                list.hits.append(hit)
            }
            UIFeedbackText.clipHits(from: first, to: clip, into: &list)
        }
    }
    static func offerPanel<L: ControlDrawing>(_ rect: Rect, into list: inout L) {
        list.commands.append(.rounded(rect, 8, .panel))
        list.commands.append(.clipRounded(rect, 8))
        for row in 0..<20 {
            let y = Double(row) / 20, alpha = max(0, 0.15 * (1 - y / 0.6))
            list.commands.append(
                .fill(
                    Rect(rect.x, rect.y + rect.height * y, rect.width, rect.height / 20 + 0.5),
                    .accent.opacity(alpha)))
        }
        list.commands.append(.unclip)
        list.commands.append(.roundedStroke(rect.inset(0.5), 8, 1, .line))
    }
}
public extension UIUpgradePrompt {
    func draw<L: ControlDrawing>(
        id: String, in bounds: Rect, focused: String? = nil, hovered: String? = nil,
        confettiViewport: Rect? = nil, into list: inout L
    ) {
        guard let g = geometry(in: bounds), bounds.width > 0, bounds.height > 0 else { return }
        let first = list.hits.count
        list.commands.append(.clip(bounds))
        list.text("Projects", g.summary.x, g.summary.y, g.summary.width, size: 13, ink: .muted)
        list.commands.append(
            .rightText(g.summary, "\(used) / " + (isPro ? "∞" : "\(limit)"), 12, .muted, false))
        let ph = g.progress.height * barScaleY,
            track = Rect(
                g.progress.x, g.progress.y + (g.progress.height - ph) / 2, g.progress.width, ph)
        list.commands.append(.rounded(track, 3, .raised))
        list.commands.append(.clipRounded(track, 3))
        list.commands.append(
            .rounded(
                Rect(track.x, track.y, track.width * displayedProgress, track.height), 3,
                progressInk))
        list.commands.append(.unclip)
        var progressHit = ControlRegion<L.Action>(
            track, .choose, id + ".progress",
            accessibilityLabel: "Projects used, \(isPro ? limit:used) of \(limit)"
                + (isPro ? ", unlimited projects unlocked" : ""), accessibilityRole: .staticText)
        progressHit.accessibilityHelp = "Read-only usage indicator"
        list.hits.append(progressHit)
        func state(_ value: String) -> UIControls.State {
            focused == value ? .focused : (hovered == value ? .hovered : .normal)
        }
        UIControls.button(
            "New project", in: g.newProject, state: state(id + ".newProject"), icon: .add,
            action: .choose, value: id + ".newProject", into: &list)
        if displayedCard != .hidden {
            var cardList = DrawingList<L.Action>(width: bounds.width, height: bounds.height)
            UIFeedbackDrawing.offerPanel(g.card, into: &cardList)
            let x = g.card.x + 12, w = max(0, g.card.width - 24),
                titleRect = Rect(
                    x + (displayedCard == .pro ? 20 : 0), g.card.y + 12,
                    max(0, w - (displayedCard == .pro ? 20 : 0)), Double(g.title.count) * 20),
                subtitleRect = Rect(
                    x, titleRect.y + titleRect.height + 2, w, Double(g.subtitle.count) * 17)
            if displayedCard == .pro {
                cardList.commands.append(.icon(Rect(x, titleRect.y + 2, 14, 14), .check, .success))
            }
            UIFeedbackText.draw(
                g.title, in: titleRect, size: 14, pitch: 20,
                ink: displayedCard == .pro ? .success : .text, bold: true, into: &cardList)
            UIFeedbackText.draw(
                g.subtitle, in: subtitleRect, size: 12, pitch: 17, ink: .muted, into: &cardList)
            if displayedCard == .offer {
                var y = subtitleRect.y + subtitleRect.height + 8
                for lines in g.features {
                    cardList.commands.append(.icon(Rect(x, y + 2, 12, 12), .check, .success))
                    UIFeedbackText.draw(
                        lines, in: Rect(x + 20, y, max(0, w - 20), Double(lines.count) * 17),
                        size: 12, pitch: 17, ink: .muted, into: &cardList)
                    y += Double(lines.count) * 17 + 4
                }
                UIControls.button(
                    "Maybe later", in: g.later, variant: .ghost, state: state(id + ".later"),
                    action: .choose, value: id + ".later", into: &cardList)
                UIControls.button(
                    upgradeLabel, in: g.upgrade, variant: .primary, state: state(id + ".upgrade"),
                    action: .choose, value: id + ".upgrade", into: &cardList)
            }
            UIFeedbackDrawing.append(
                cardList, dx: shakeX, dy: cardY, scale: cardScale,
                anchor: .init(g.card.x + g.card.width / 2, g.card.y + g.card.height / 2),
                opacity: cardOpacity, interactive: !isExiting, clip: bounds, into: &list)
        }
        list.commands.append(.unclip)
        UIFeedbackText.clipHits(from: first, to: bounds, into: &list)
        if let viewport = confettiViewport, let origin = burstOrigin {
            UIConfetti.draw(
                x: origin.x + (burstOriginIsLocal ? bounds.x : 0),
                y: origin.y + (burstOriginIsLocal ? bounds.y : 0), began: confettiBegan,
                at: lastTime, seed: confettiSeed, viewport: viewport,
                reduceMotion: reducedMotion || !visible, into: &list)
        }
    }
}
public extension UICookieConsent {
    func draw<L: ControlDrawing>(
        id: String, in bounds: Rect, focused: String? = nil, hovered: String? = nil,
        into list: inout L
    ) {
        guard mounted, let g = geometry(in: bounds), g.panel.width > 0, g.panel.height > 0 else {
            return
        }
        let first = list.hits.count
        var panel = DrawingList<L.Action>(width: bounds.width, height: bounds.height)
        panel.commands.append(.backdrop(g.panel, 8, 1))
        panel.commands.append(.rounded(g.panel, 8, .raised))
        panel.commands.append(.roundedStroke(g.panel.inset(0.5), 8, 1, .line))
        panel.commands.append(.clipRounded(g.panel, 8))
        var group = ControlRegion<L.Action>(
            g.panel, .choose, id + ".dialog", accessibilityLabel: "Cookie consent",
            accessibilityRole: .group)
        group.accessibilityHelp =
            "Nonmodal consent dialog. Reject all is as available as Accept all. Essential cookies are required."
        panel.hits.append(group)
        UIFeedbackText.draw(
            g.titleLines, in: g.titleRect, size: 13, pitch: 19, bold: true, into: &panel)
        UIFeedbackText.draw(
            g.descriptionLines, in: g.descriptionRect, size: 12, pitch: 17, ink: .muted,
            into: &panel)
        if categoryProgress > 0 {
            panel.commands.append(.clip(g.collapse))
            for row in g.rows
            where row.bounds.y + row.bounds.height > g.collapse.y
                && row.bounds.y < g.collapse.y + g.collapse.height
            {
                let category = row.category, disabled = category.required,
                    value = id + ".category." + category.id, color: Ink = disabled ? .muted : .text
                UIFeedbackText.draw(
                    row.labelLines, in: row.label, size: 13, pitch: 19, ink: color,
                    opacity: categoryProgress, into: &panel)
                UIFeedbackText.draw(
                    row.detailLines, in: row.detail, size: 12, pitch: 17, ink: .muted,
                    opacity: categoryProgress, into: &panel)
                if disabled {
                    let lock = Rect(
                        row.label.x + max(0, row.label.width - 13), row.label.y + 3, 10, 10)
                    panel.commands.append(
                        .roundedStroke(Rect(lock.x, lock.y + 4, 9, 6), 1, 1, .muted))
                    panel.commands.append(
                        .arc(Rect(lock.x + 2, lock.y, 5, 8), Double.pi, 2 * Double.pi, 1, .muted))
                }
                let pos = switchPosition(category.id), track = row.toggle,
                    diameter = track.height - 6, sx = switchScaleX(category.id),
                    knobWidth = diameter * sx, travel = track.width - diameter - 6
                panel.commands.append(
                    .rounded(
                        track, track.height / 2,
                        .line.opacity((disabled ? 0.5 : 1) * categoryProgress)))
                panel.commands.append(
                    .rounded(
                        track, track.height / 2,
                        .text.opacity(
                            min(1, max(0, switchFillPosition(category.id))) * (disabled ? 0.5 : 1)
                                * categoryProgress)))
                let center = track.x + 3 + travel * pos + diameter / 2
                panel.commands.append(
                    .rounded(
                        Rect(center - knobWidth / 2, track.y + 3, knobWidth, diameter),
                        diameter / 2, .panel.opacity((disabled ? 0.5 : 1) * categoryProgress)))
                panel.commands.append(
                    .line(
                        row.bounds.x, row.bounds.y + row.bounds.height,
                        row.bounds.x + row.bounds.width, row.bounds.y + row.bounds.height, 1, .line)
                )
                if focused == value {
                    panel.commands.append(
                        .roundedStroke(track.inset(-2), track.height / 2, 1.5, .accent))
                }
                let hit = ControlRegion<L.Action>(
                    row.bounds.clipped(to: g.collapse), .choose, value,
                    accessibilityLabel: category.label + ", " + category.description
                        + (disabled ? ", required, locked on" : ""),
                    accessibilityRole: disabled ? .staticText : .checkbox,
                    accessibilityChecked: allowed[category.id] ?? false)
                panel.hits.append(hit)
            }
            panel.commands.append(.unclip)
        }
        for button in g.buttons {
            let value = id + "." + button.id
            let
                buttonState: UIControls.State =
                    focused == value ? .focused : (hovered == value ? .hovered : .normal),
                before = panel.hits.count
            UIControls.button(
                button.title, in: button.rect,
                variant: button.id == "accept"
                    ? .primary : (button.id == "customise" ? .ghost : .secondary),
                state: buttonState, action: .choose, value: value, into: &panel)
            if button.id == "customise", panel.hits.count > before {
                panel.hits[before].accessibilityExpanded = custom
            }
        }
        panel.commands.append(.unclip)
        UIFeedbackDrawing.append(
            panel, opacity: opacity, interactive: open && !isExiting, clip: bounds, into: &list)
        UIFeedbackText.clipHits(from: first, to: g.panel.clipped(to: bounds), into: &list)
    }
}
