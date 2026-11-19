import Foundation

public struct UITab: Sendable {
    public let id, title, value: String
    public let preview, closable: Bool
    public init(
        _ id: String, _ title: String, value: String? = nil, preview: Bool = false,
        closable: Bool = true
    ) {
        self.id = id
        self.title = title
        self.value = value ?? id
        self.preview = preview
        self.closable = closable
    }
}

/// One axis model serves horizontal tabs and vertical lists. A tab can always
/// fit in its viewport, even when a pane is narrower than the preferred width.
public struct UITabStripLayout: Sendable {
    public let frame, viewport, overflow: Rect
    public let vertical: Bool
    public let compact: Bool
    public let count: Int
    public let extent, maximumScroll, scroll: Double
    public init(
        in rect: Rect, count: Int, vertical: Bool = false, preferredExtent: Double = 160,
        scroll: Double = 0
    ) {
        frame = rect
        self.vertical = vertical
        self.count = max(0, count)
        compact = !vertical && count > 0 && rect.width < max(100, min(180, preferredExtent) + 32)
        let available = max(0, vertical ? rect.height : rect.width)
        let preferred = max(1, preferredExtent)
        let overflows =
            count > 1 && Double(count) * preferred > available && available >= 60
            && rect.width >= 40
        let reserved = overflows ? 32.0 : 0
        if compact {
            overflow = rect
            viewport = Rect(rect.x, rect.y, 0, rect.height)
        } else if vertical {
            overflow =
                overflows
                ? Rect(rect.x, rect.y + rect.height - 28, rect.width, 28)
                : Rect(rect.x, rect.y, 0, 0)
            viewport = Rect(rect.x, rect.y, rect.width, max(0, rect.height - reserved))
        } else {
            overflow =
                overflows
                ? Rect(rect.x + rect.width - 28, rect.y, 28, rect.height)
                : Rect(rect.x, rect.y, 0, 0)
            viewport = Rect(rect.x, rect.y, max(0, rect.width - reserved), rect.height)
        }
        let length = max(0, vertical ? viewport.height : viewport.width)
        extent = min(preferred, length)
        maximumScroll = max(0, Double(max(0, count)) * extent - length)
        self.scroll = min(maximumScroll, max(0, scroll.isFinite ? scroll : 0))
    }
    /// A scroll-only list uses the same row geometry without a compact chooser
    /// or space reserved for the production workspace's overflow button.
    public init(
        scrolling rect: Rect, count: Int, vertical: Bool = false, preferredExtent: Double = 110,
        scroll: Double = 0
    ) {
        frame = rect
        viewport = rect
        overflow = Rect(rect.x, rect.y, 0, 0)
        self.vertical = vertical
        compact = false
        self.count = max(0, count)
        let length = max(0, vertical ? rect.height : rect.width),
            preferred = preferredExtent.isFinite ? max(1, preferredExtent) : 110
        extent = min(preferred, length)
        maximumScroll = max(0, Double(max(0, count)) * extent - length)
        self.scroll = min(maximumScroll, max(0, scroll.isFinite ? scroll : 0))
    }
    public var visibleRange: Range<Int> {
        guard extent > 0, viewport.width > 0, viewport.height > 0 else { return 0..<0 }
        let length = vertical ? viewport.height : viewport.width
        let first = min(count, max(0, Int(scroll / extent)))
        return first..<min(count, Int(ceil((scroll + length) / extent)))
    }
    public func row(_ index: Int, position: Double? = nil) -> Rect {
        let offset = (position ?? Double(index) * extent) - scroll
        return vertical
            ? Rect(viewport.x, viewport.y + offset, viewport.width, extent)
            : Rect(viewport.x + offset, viewport.y, extent, viewport.height)
    }
    public func revealing(_ index: Int) -> Double {
        guard count > 0, extent > 0 else { return 0 }
        let index = min(count - 1, max(0, index)),
            length = vertical ? viewport.height : viewport.width
        let start = Double(index) * extent
        return min(maximumScroll, max(0, min(scroll, start), start + extent - length))
    }
}

public enum UITabs {
    private static func rowChrome<List: ControlDrawing>(
        in rect: Rect, selected: Bool = false, hovered: Bool = false, focused: Bool = false,
        into list: inout List
    ) {
        guard rect.width > 0, rect.height > 0 else { return }
        if selected {
            list.commands.append(.rounded(rect, 6, .text.opacity(0.07)))
        } else if hovered {
            list.commands.append(.rounded(rect, 6, .text.opacity(0.035)))
        }
        if focused { list.commands.append(.roundedStroke(rect.inset(1), 5, 1.5, .accent)) }
    }
    /// Default intents use choose to select a tab, reset to close a tab, and
    /// toggle to open the tab chooser. Tab intents carry the tab's value;
    /// chooser intents carry overflowValue. Hosts may supply their own actions.
    public static func draw<List: ControlDrawing>(
        _ tabs: [UITab], selectedID: String?, layout: UITabStripLayout,
        selectionPosition: Double? = nil, hoveredID: String? = nil, focusedID: String? = nil,
        selectAction: List.Action = .choose, closeAction: List.Action = .reset,
        overflowAction: List.Action = .toggle, overflowValue: String = "", into list: inout List
    ) {
        guard layout.frame.width > 0, layout.frame.height > 0 else { return }
        if layout.compact, let tab = tabs.first(where: { $0.id == selectedID }) ?? tabs.first {
            let frame = layout.frame
            rowChrome(
                in: frame.inset(1), hovered: tab.id == hoveredID, focused: tab.id == focusedID,
                into: &list)
            list.text(
                tab.title, frame.x + 4, frame.y + (frame.height - 18) / 2, max(0, frame.width - 26),
                size: 11)
            if frame.width >= 28 {
                list.commands.append(
                    .icon(
                        Rect(frame.x + frame.width - 18, frame.y + (frame.height - 12) / 2, 12, 12),
                        .chevronDown, .muted))
            }
            list.hits.append(
                ControlRegion<List.Action>(
                    frame, overflowAction, overflowValue,
                    accessibilityLabel: "Current tab: \(tab.title). Show all \(tabs.count) tabs"
                        + (tab.preview ? ". Preview" : ""), accessibilityRole: .popup))
            return
        }
        guard layout.viewport.width > 0, layout.viewport.height > 0 else { return }
        list.commands.append(.clip(layout.viewport))
        for i in layout.visibleRange where tabs.indices.contains(i) {
            let tab = tabs[i], row = layout.row(i), selected = tab.id == selectedID
            rowChrome(
                in: row.inset(2), selected: layout.vertical && selected,
                hovered: tab.id == hoveredID, focused: tab.id == focusedID, into: &list)
            let trailing = tab.closable && row.width >= 72 ? 30.0 : 8.0
            list.text(
                tab.title + (tab.preview ? " · Preview" : ""), row.x + 10,
                row.y + (row.height - 18) / 2, max(0, row.width - trailing - 20), size: 11,
                ink: selected ? .text : .muted)
            // Text keeps its inset, while a row without a visible close control
            // remains selectable through its trailing edge.
            let selectionTrailing = tab.closable && row.width >= 72 ? 30.0 : 0.0
            let select = Rect(row.x, row.y, max(0, row.width - selectionTrailing), row.height)
                .clipped(to: layout.viewport)
            if select.width > 0, select.height > 0 {
                list.hits.append(
                    ControlRegion<List.Action>(
                        select, selectAction, tab.value,
                        accessibilityLabel: "Open \(tab.title), tab \(i+1) of \(tabs.count)"
                            + (tab.preview ? ", preview" : "") + (selected ? ", selected" : ""),
                        accessibilityRole: .tab, accessibilityChecked: selected))
            }
            if tab.closable, row.width >= 72 {
                let close = Rect(
                    row.x + row.width - 28, row.y + max(0, (row.height - 24) / 2), 24,
                    min(24, row.height))
                list.commands.append(.icon(close.inset(6), .close, .muted))
                let target = close.clipped(to: layout.viewport)
                // A sliver of a scrolled close button is not an actionable target.
                if target.width >= 18, target.height >= 18 {
                    list.hits.append(
                        ControlRegion<List.Action>(
                            target, closeAction, tab.value,
                            accessibilityLabel: "Close view of " + tab.title))
                }
            }
        }
        if let selected = tabs.firstIndex(where: { $0.id == selectedID }) {
            let frame = layout.row(selected, position: selectionPosition)
            if layout.vertical {
                list.commands.append(
                    .rounded(Rect(frame.x + 2, frame.y + 6, 2, max(0, frame.height - 12)), 1, .text)
                )
            } else {
                list.commands.append(
                    .rounded(
                        Rect(frame.x + 8, frame.y + frame.height - 2, max(0, frame.width - 16), 2),
                        1, .text))
            }
        }
        list.commands.append(.unclip)
        if layout.overflow.width > 0, layout.overflow.height > 0 {
            let first = list.hits.count
            UIControls.button(
                "", in: layout.overflow, variant: .ghost, icon: .chevronDown,
                action: overflowAction, value: overflowValue,
                accessibilityLabel: "Show all \(tabs.count) tabs", into: &list)
            for i in first..<list.hits.count { list.hits[i].accessibilityRole = .popup }
        }
    }
}
