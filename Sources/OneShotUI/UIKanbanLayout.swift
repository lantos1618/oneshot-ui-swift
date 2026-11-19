import Foundation

extension UIKanban {
    struct CardMetrics: Sendable {
        var height: Double, title: [String], waiting: [String], footerRows: Int,
            accessibilityLabel: String
    }
    public struct CardLayout: Sendable { public let id: String, rect: Rect }
    public struct ColumnLayout: Sendable {
        public let id: String, rect, header, list, add: Rect, cards: [CardLayout], editor: Rect?
    }
    public struct Layout: Sendable {
        public let bounds, summary, board: Rect, columns: [ColumnLayout], contentWidth,
            maximumScroll: Double
        public var leftEdge: Bool {
            maximumScroll > 0 && columns.first.map { $0.rect.x < board.x - 2 } == true
        }
        public var rightEdge: Bool {
            columns.last.map { $0.rect.x + $0.rect.width > board.x + board.width + 2 } == true
        }
    }
    public var contentSize: (width: Double, height: Double) { (preparedWidth, measuredHeight) }
    public var layout: Layout? {
        guard preparedWidth >= 0, bounds.width == preparedWidth else { return nil }
        let dx = bounds.x - horizontalScroll, dy = bounds.y + 24
        func r(_ rect: Rect) -> Rect { Rect(rect.x + dx, rect.y + dy, rect.width, rect.height) }
        let columns = columnLayouts.map { col in
            ColumnLayout(
                id: col.id, rect: r(col.rect), header: r(col.header), list: r(col.list),
                add: r(col.add), cards: col.cards.map { .init(id: $0.id, rect: r($0.rect)) },
                editor: col.editor.map(r))
        }
        let content = columnLayouts.last.map { $0.rect.x + $0.rect.width } ?? preparedWidth
        return Layout(
            bounds: Rect(bounds.x, bounds.y, bounds.width, measuredHeight),
            summary: Rect(bounds.x, bounds.y, bounds.width, 16),
            board: Rect(bounds.x, bounds.y + 24, bounds.width, max(0, measuredHeight - 28)),
            columns: columns, contentWidth: content, maximumScroll: max(0, content - preparedWidth))
    }
    var maximumScroll: Double {
        max(0, (columnLayouts.last.map { $0.rect.x + $0.rect.width } ?? 0) - max(0, preparedWidth))
    }
    @discardableResult public mutating func measure(
        width: Double, viewportWidth: Double, coarse: Bool = false
    ) -> Double {
        guard width.isFinite, viewportWidth.isFinite, width >= 0, viewportWidth >= 0 else {
            return 0
        }
        if preparedWidth == width, preparedViewportWidth == viewportWidth, preparedCoarse == coarse,
            cacheRevision == revision
        {
            return measuredHeight
        }
        preparedWidth = width
        preparedViewportWidth = viewportWidth
        preparedCoarse = coarse
        self.coarse = coarse
        let count = max(1, columns.count), gaps = Double(max(0, columns.count - 1)) * 12,
            columnWidth = max(220, (width - gaps) / Double(count)),
            cardWidth = max(0, columnWidth - 20)
        guard columnWidth.isFinite, (columnWidth * Double(count) + gaps).isFinite else {
            columnLayouts = []
            cardMetrics = [:]
            measuredHeight = 0
            return 0
        }
        var metrics: [String: CardMetrics] = [:], natural: [Double] = []
        for column in columns {
            var cardHeight = 0.0
            for card in column.cards {
                let m = metricsFor(card, width: cardWidth, coarse: coarse)
                metrics[card.id] = m
                cardHeight += m.height
            }
            cardHeight += Double(max(0, column.cards.count - 1)) * 8
            let footer =
                editor?.columnID == column.id ? (coarse ? 70.0 : 62.0) : (coarse ? 40.0 : 28.0)
            natural.append(20 + (coarse ? 36 : 30) + 8 + max(40, cardHeight) + 8 + footer)
        }
        let height = max(320, natural.max() ?? 320), headerHeight = coarse ? 36.0 : 30.0
        var result: [ColumnLayout] = []
        for (ci, column) in columns.enumerated() {
            let x = Double(ci) * (columnWidth + 12), rect = Rect(x, 0, columnWidth, height),
                header = Rect(x + 10, 10, cardWidth, headerHeight),
                footerHeight =
                    editor?.columnID == column.id ? (coarse ? 70.0 : 62.0) : (coarse ? 40.0 : 28.0)
            let footer = Rect(x + 10, height - 10 - footerHeight, cardWidth, footerHeight),
                list = Rect(
                    x + 10, header.y + header.height + 8, cardWidth,
                    max(40, footer.y - 8 - header.y - header.height - 8))
            var y = list.y, cards: [CardLayout] = []
            for card in column.cards {
                let h = metrics[card.id]?.height ?? 80
                cards.append(.init(id: card.id, rect: Rect(list.x, y, cardWidth, h)))
                y += h + 8
            }
            result.append(
                .init(
                    id: column.id, rect: rect, header: header, list: list, add: footer,
                    cards: cards, editor: editor?.columnID == column.id ? footer : nil))
        }
        cardMetrics = metrics
        columnLayouts = result
        measuredHeight = 24 + height + 4
        horizontalScroll = min(maximumScroll, max(0, horizontalScroll))
        cacheRevision = revision
        geometryRevision += 1
        metricRevision += 1
        retargetGeometry(at: lastTime)
        return measuredHeight
    }
    func metricsFor(_ card: Card, width: Double, coarse: Bool) -> CardMetrics {
        let inside = max(1, width - 24),
            title = UIFeedbackText.lines(card.title, width: inside, size: 13),
            waiting =
                card.blocked.flatMap {
                    $0.isEmpty
                        ? nil : UIFeedbackText.lines("Waiting on " + $0, width: inside, size: 12)
                } ?? []
        var height = 20.0
        if card.cover != nil { height += 64 + 8 - 4 }
        height += 24 + 6 + Double(max(1, title.count)) * 18 + 8
        if !waiting.isEmpty { height += Double(waiting.count) * 17 + 4 }
        if card.metric != nil { height += 56 + 8 }
        if let pr = card.pr {
            let textWidth =
                UIFeedbackText.width(pr.number, size: 11) + 28
                + pr.checks.reduce(0) { $0 + UIFeedbackText.width($1.name, size: 11) + 25 }
            height += Double(max(1, Int(ceil(textWidth / inside)))) * 22 + 8
        }
        if let checklist = card.checklist {
            height += (coarse ? 32 : 24) + 2
            let open = checkMotion[card.id]?.value ?? (openChecklists.contains(card.id) ? 1 : 0)
            let checksHeight =
                checklist.reduce(0.0) {
                    $0
                        + max(
                            coarse ? 36 : 25,
                            Double(
                                max(
                                    1,
                                    UIFeedbackText.lines(
                                        $1.text, width: max(1, inside - 25), size: coarse ? 13 : 12
                                    ).count)) * 17 + 8)
                } + 6
            height += checksHeight * max(0, open)
        }
        let people = card.people, avatarSize = coarse ? 26.0 : 22.0,
            avatarWidth =
                people.isEmpty
                ? 0
                : avatarSize + Double(max(0, min(3, people.count) + (people.count > 3 ? 1 : 0) - 1))
                    * (avatarSize - 8)
        var footerWidth = card.priority == nil ? 0.0 : 15.0
        if let due = card.due, !due.isEmpty {
            footerWidth += UIFeedbackText.width(due, size: 11) + 19
        }
        if let comments = card.comments, comments != 0 {
            footerWidth += UIFeedbackText.width(String(comments), size: 11) + 19
        }
        if let attachments = card.attachments, attachments != 0 {
            footerWidth += UIFeedbackText.width(String(attachments), size: 11) + 19
        }
        let rows = avatarWidth > 0 && footerWidth + avatarWidth > inside ? 2 : 1
        let hasFooter =
            card.priority != nil || card.due?.isEmpty == false || (card.comments ?? 0) != 0
            || (card.attachments ?? 0) != 0 || !people.isEmpty
        if hasFooter {
            height += Double(rows) * max(16, people.isEmpty ? 16 : avatarSize) + (rows > 1 ? 4 : 0)
        }
        var labels = [card.title]
        if let tag = card.tag { labels.append(tag.label) }
        if let blocked = card.blocked, !blocked.isEmpty {
            labels.append("Blocked. Waiting on " + blocked)
        }
        if let metric = card.metric {
            let delta =
                UIDeltaBadge(
                    metric.delta, lowerIsBetter: metric.lowerIsBetter,
                    digits: metric.delta.rounded(.towardZero) == metric.delta ? 0 : 1
                ).label(locale: Locale(identifier: "en_US")) ?? ""
            labels.append(metric.label + ", " + metric.value + ", " + delta)
        }
        if let pr = card.pr {
            labels.append(
                "Pull request " + pr.number + ", "
                    + pr.checks.map { $0.name + ": " + $0.status.label }.joined(separator: ", "))
        }
        if let checklist = card.checklist {
            labels.append("Checklist \(checklist.filter(\.done).count)/\(checklist.count) done")
        }
        if let priority = card.priority { labels.append(priority.label) }
        if let due = card.due, !due.isEmpty { labels.append("Due " + due) }
        if let comments = card.comments, comments != 0 {
            labels.append("\(comments) " + (comments == 1 ? "comment" : "comments"))
        }
        if let attachments = card.attachments, attachments != 0 {
            labels.append("\(attachments) " + (attachments == 1 ? "attachment" : "attachments"))
        }
        if !people.isEmpty { labels.append(people.joined(separator: ", ")) }
        return CardMetrics(
            height: height, title: title, waiting: waiting, footerRows: rows,
            accessibilityLabel: labels.joined(separator: ". "))
    }
    mutating func invalidateMetrics(at time: Double) {
        cacheRevision = -1
        if preparedWidth >= 0 {
            _ = measure(width: preparedWidth, viewportWidth: preparedViewportWidth, coarse: coarse)
        }
    }
    mutating func retargetGeometry(at time: Double) {
        guard let layout else { return }
        var keep = Set<String>(), columnsKeep = Set<String>()
        let cardsByID = Dictionary(
            columns.flatMap(\.cards).map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
        for column in layout.columns {
            columnsKeep.insert(column.id)
            if var motion = columnMotion[column.id] {
                motion.retarget(column.rect, at: time, snap: !visible || reducedMotion)
                columnMotion[column.id] = motion
            } else {
                columnMotion[column.id] = .init(column.rect)
            }
            let count = Double(columns.first { $0.id == column.id }?.cards.count ?? 0)
            if countTargets[column.id] != count {
                countTargets[column.id] = count
                countMotion[column.id] = KanbanValue(1.3)
                countMotion[column.id]?.retarget(
                    1, at: time, duration: 0.3, bounce: 0.5, snap: !visible || reducedMotion)
            }
            for card in column.cards {
                keep.insert(card.id)
                if let value = cardsByID[card.id], let checklist = value.checklist {
                    let fraction =
                        checklist.isEmpty
                        ? 0 : Double(checklist.filter(\.done).count) / Double(checklist.count)
                    if progressMotion[card.id] == nil {
                        progressMotion[card.id] = KanbanValue(fraction)
                    } else {
                        progressMotion[card.id]?.retarget(
                            fraction, at: time, duration: 0.4, bounce: 0.2,
                            snap: !visible || reducedMotion)
                    }
                }
                if var motion = cardMotion[card.id] {
                    motion.retarget(card.rect, at: time, snap: !visible || reducedMotion)
                    cardMotion[card.id] = motion
                } else {
                    cardMotion[card.id] = .init(card.rect)
                    if visible && !reducedMotion { birth[card.id] = time }
                }
            }
        }
        cardMotion = cardMotion.filter { keep.contains($0.key) }
        columnMotion = columnMotion.filter { columnsKeep.contains($0.key) }
        birth = birth.filter { keep.contains($0.key) }
    }
    public mutating func prepare(
        in rect: Rect, viewport: Rect, at time: Double, available: Bool = true,
        reducedMotion: Bool = false, coarse: Bool = false
    ) {
        guard accepts(time),
            [
                rect.x, rect.y, rect.width, rect.height, viewport.x, viewport.y, viewport.width,
                viewport.height,
            ].allSatisfy(\.isFinite), rect.width >= 0, rect.height >= 0, viewport.width >= 0,
            viewport.height >= 0
        else { return }
        if controlled { reference = columns }  // React render refreshes the source ref from controlled props.
        let shiftX = rect.x - bounds.x, shiftY = rect.y - bounds.y
        if bounds.width == rect.width { translateMotion(dx: shiftX, dy: shiftY) }
        self.bounds = rect
        self.viewport = viewport
        advance(
            at: time,
            visible: available && rect.clipped(to: viewport).width > 0
                && rect.clipped(to: viewport).height > 0, reducedMotion: reducedMotion)
        _ = measure(width: rect.width, viewportWidth: viewport.width, coarse: coarse)
        retargetGeometry(at: time)
        if (shiftX != 0 || shiftY != 0), session?.started == true { track(at: time) }
    }
    public mutating func advance(at time: Double, visible: Bool, reducedMotion: Bool = false) {
        guard accepts(time) else { return }
        lastTime = time
        self.visible = visible
        self.reducedMotion = reducedMotion
        if !visible { cancelPointer(at: time) }
        for id in cardMotion.keys {
            cardMotion[id]?.advance(at: time, snap: !visible || reducedMotion)
        }
        for id in columnMotion.keys {
            columnMotion[id]?.advance(at: time, snap: !visible || reducedMotion)
        }
        var heightChanged = false
        for id in checkMotion.keys {
            let old = checkMotion[id]!.value
            checkMotion[id]?.advance(at: time, snap: !visible || reducedMotion)
            heightChanged = heightChanged || old != checkMotion[id]!.value
        }
        for id in progressMotion.keys {
            progressMotion[id]?.advance(at: time, snap: !visible || reducedMotion)
        }
        for id in countMotion.keys {
            countMotion[id]?.advance(at: time, snap: !visible || reducedMotion)
        }
        birth = birth.filter { visible && !reducedMotion && time - $0.value < 0.4 }
        if heightChanged { invalidateMetrics(at: time) }
        if let s = session, !s.armed, time >= s.pressedAt + 0.35 {
            beginDrag(at: time, fromHold: true)
        }
        if let landing, time >= landing.at + 0.2 || reducedMotion || !visible { finishLanding() }
        if let deadline = nextEdgeAt, time >= deadline, session?.started == true, visible {
            edgeScroll(at: time)
        }
    }
    @discardableResult public mutating func scroll(
        by vertical: Double, horizontal: Double, at time: Double
    ) -> ScrollResult {
        guard accepts(time), vertical.isFinite, horizontal.isFinite else {
            return .init(
                consumedHorizontal: 0, remainderHorizontal: horizontal.isFinite ? horizontal : 0,
                remainderVertical: vertical.isFinite ? vertical : 0)
        }
        lastTime = time
        let old = horizontalScroll
        horizontalScroll = min(maximumScroll, max(0, old + horizontal))
        if horizontalScroll > 2 { scrollTouched = true }
        if horizontalScroll != old { translateMotion(dx: old - horizontalScroll, dy: 0) }
        // Source overscroll-x-contain contains the horizontal remainder.
        return .init(
            consumedHorizontal: horizontalScroll - old,
            remainderHorizontal: horizontal - (horizontalScroll - old), remainderVertical: vertical)
    }
    /// Browser focus scrolls its overflow ancestors. Native hosts call this
    /// before revealing the returned rect through their outer page scroller.
    @discardableResult public mutating func reveal(_ control: Control, at time: Double) -> Rect? {
        guard accepts(time), let layout else { return nil }
        let rect: Rect?
        switch control {
        case .card, .cardSurface, .column: rect = targetRect(control)
        case .add(let id): rect = layout.columns.first { $0.id == id }?.add
        case .checklist(let id), .item(let id, _): rect = targetRect(.card(id))
        }
        guard let rect else { return nil }
        let shift =
            rect.x < layout.board.x
            ? rect.x - layout.board.x
            : rect.x + rect.width > layout.board.x + layout.board.width
                ? rect.x + rect.width - layout.board.x - layout.board.width : 0
        let result = scroll(by: 0, horizontal: shift, at: time)
        return Rect(rect.x - result.consumedHorizontal, rect.y, rect.width, rect.height)
    }
    mutating func translateMotion(dx: Double, dy: Double) {
        for id in cardMotion.keys { cardMotion[id]?.translate(dx: dx, dy: dy) }
        for id in columnMotion.keys { columnMotion[id]?.translate(dx: dx, dy: dy) }
    }
}

struct KanbanValue: Sendable {
    var value, target, from: Double, began: Double?, duration = 0.4, bounce = 0.18
    init(_ value: Double) {
        self.value = value
        target = value
        from = value
    }
    var animating: Bool { began != nil }
    mutating func retarget(
        _ target: Double, at now: Double, duration: Double = 0.4, bounce: Double = 0.18,
        snap: Bool = false
    ) {
        advance(at: now, snap: snap)
        guard target != self.target else { return }
        from = value
        self.target = target
        began = now
        self.duration = duration
        self.bounce = bounce
        if snap {
            value = target
            began = nil
        }
    }
    mutating func advance(at now: Double, snap: Bool = false) {
        guard let began else { return }
        let t = min(1, max(0, (now - began) / duration))
        if snap || t >= 1 {
            value = target
            self.began = nil
        } else {
            value = from + (target - from) * Self.curve(t, bounce: bounce)
        }
    }
    static let layoutSamples = UISourceSpring.samples(bounce: 0.18),
        progressSamples = UISourceSpring.samples(bounce: 0.2),
        collapseSamples = UISourceSpring.samples(bounce: 0.1),
        countSamples = UISourceSpring.samples(bounce: 0.5)
    static func curve(_ t: Double, bounce: Double) -> Double {
        let
            samples =
                bounce == 0.1
                ? collapseSamples
                : bounce == 0.5 ? countSamples : bounce == 0.2 ? progressSamples : layoutSamples,
            x = min(1, max(0, t)) * 32, i = min(31, Int(x))
        return t >= 1 ? 1 : samples[i] + (samples[i + 1] - samples[i]) * (x - Double(i))
    }
}
struct KanbanRectMotion: Sendable {
    var x, y, width, height: KanbanValue
    init(_ r: Rect) {
        x = .init(r.x)
        y = .init(r.y)
        width = .init(r.width)
        height = .init(r.height)
    }
    var rect: Rect { Rect(x.value, y.value, max(0, width.value), max(0, height.value)) }
    var animating: Bool { x.animating || y.animating || width.animating || height.animating }
    mutating func retarget(_ r: Rect, at time: Double, snap: Bool) {
        x.retarget(r.x, at: time, snap: snap)
        y.retarget(r.y, at: time, snap: snap)
        width.retarget(r.width, at: time, snap: snap)
        height.retarget(r.height, at: time, snap: snap)
    }
    mutating func advance(at time: Double, snap: Bool) {
        x.advance(at: time, snap: snap)
        y.advance(at: time, snap: snap)
        width.advance(at: time, snap: snap)
        height.advance(at: time, snap: snap)
    }
    mutating func translate(dx: Double, dy: Double) {
        x.value += dx
        x.from += dx
        x.target += dx
        y.value += dy
        y.from += dy
        y.target += dy
    }
}
