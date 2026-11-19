import Foundation

public enum UIAddressAutocompleteDrawing {
    /// Source MatchText uses lowercased UTF16 substring positions, rather than
    /// fuzzy matching, diacritic folding or canonically equivalent ranges.
    public static func titleRuns(_ text: String, query: String) -> [StyledTextRun] {
        let query = UICommandPalette.sourceTrim(query).lowercased(),
            range = (text.lowercased() as NSString).range(of: query, options: .literal)
        let units = Array(text.utf16)
        guard !query.isEmpty, range.location != NSNotFound, range.location < units.count else {
            return [.init(text, .text)]
        }
        let start = range.location, end = min(units.count, start + range.length)
        return [
            .init(String(decoding: units[..<start], as: UTF16.self), .text),
            .init(
                String(decoding: units[start..<end], as: UTF16.self), .text,
                style: .init(bold: true)),
            .init(String(decoding: units[end...], as: UTF16.self), .text),
        ]
    }
    public static func draw<L: ControlDrawing>(
        _ model: UIAddressAutocomplete, layout: UIAddressAutocompleteLayout, focused: String? = nil,
        hovered: String? = nil, nativeInputs: Set<String> = [], into list: inout L
    ) {
        guard !model.disposed else { return }
        for field in layout.fields {
            let label = layout.labelFrame(field.field),
                focused = focused == field.id || model.focused == field.field
            list.commands.append(
                .styledText(
                    label, [StyledTextRun(field.label, .text, style: TextStyle(bold: true))], 13,
                    false))
            UIControls.field(
                in: field.frame, state: !field.enabled ? .disabled : focused ? .focused : .normal,
                into: &list)
            let flash = model.flashOpacity(field.field)
            if flash > 0 {
                list.commands.append(.rounded(field.frame.inset(1), 5, .selected.opacity(flash)))
            }
            if !nativeInputs.contains(field.id) {
                list.text(
                    field.value.isEmpty ? field.placeholder : field.value, field.contentFrame.x,
                    field.contentFrame.y, field.contentFrame.width, size: field.fontSize,
                    ink: field.value.isEmpty ? .muted : .text)
            }
            var hit = ControlRegion<L.Action>(
                field.frame, .choose, field.id, accessibilityLabel: field.label,
                accessibilityRole: field.field == .street ? .combobox : nil,
                accessibilityHidden: nativeInputs.contains(field.id))
            hit.keyboardID = field.id
            hit.accessibilityEnabled = field.enabled
            if field.field == .street {
                hit.accessibilityExpanded = field.expanded
                hit.accessibilityControlsID = field.controlsID
                hit.accessibilityActiveDescendantID = field.activeDescendantID
                hit.accessibilityHelp =
                    "Editable address search. Up and Down move through suggestions. Enter chooses. Escape closes. Home and End move the text caret."
            }
            list.hits.append(hit)
        }
    }
    public static func drawPopup<L: ControlDrawing>(
        _ model: UIAddressAutocomplete, layout: UIAddressAutocompleteLayout, viewport: Rect,
        into list: inout L
    ) {
        guard !model.disposed, model.mounted, let g = layout.popup, g.panel.width > 0,
            g.panel.height > 0
        else { return }
        var popup = DrawingList<L.Action>(width: viewport.width, height: viewport.height)
        popup.commands.append(.backdrop(g.panel, 8, 1))
        popup.commands.append(.rounded(g.panel, 8, .panel))
        popup.commands.append(.roundedStroke(g.panel.inset(0.5), 8, 1, .line))
        popup.commands.append(.clipRounded(g.panel, 8))
        var group = ControlRegion<L.Action>(
            g.content, .choose, model.id + ".list", accessibilityLabel: "Suggestions",
            accessibilityRole: .listbox)
        group.accessibilityOnly = true
        popup.hits.append(group)
        if model.presentedMatches.isEmpty {
            popup.commands.append(
                .centerText(
                    Rect(g.panel.x + 16, g.panel.y + 12, max(0, g.panel.width - 32), 20.8),
                    "No matching addresses", 13, .muted, false))
        }
        popup.commands.append(.clip(g.content))
        for (index, record) in model.presentedMatches.enumerated() {
            let row = g.row(index, scroll: model.scrollOffset), visible = row.clipped(to: g.content)
            if visible.width > 0, visible.height > 0 {
                var rendered = DrawingList<L.Action>(width: viewport.width, height: viewport.height)
                if index == model.presentedActive {
                    rendered.commands.append(.rounded(row, 6, .raised))
                }
                // The label and city/country hint share one truncated line, as
                // in OptionList; a second hint row would change source geometry.
                rendered.commands.append(
                    .icon(Rect(row.x + 8, row.y + (row.height - 15) / 2, 15, 15), .mapPin, .muted))
                let x = row.x + 31, y = row.y + (row.height - 20.8) / 2,
                    width = max(0, row.width - 39)
                let title = titleRuns(record.street, query: model.presentedTerm)
                let titleWidth = min(
                    width,
                    layout.inlineTitleWidths.indices.contains(index)
                        ? layout.inlineTitleWidths[index] : width)
                rendered.commands.append(
                    .styledText(Rect(x, y, titleWidth, 20.8), title, 13, false))
                let hintX = x + titleWidth + 8
                rendered.text(
                    record.city + ", " + record.country, hintX, y + 0.8, max(0, x + width - hintX),
                    size: 12, ink: .muted)
                let motion = model.rowPresentation(index)
                UIFeedbackDrawing.append(
                    rendered, dy: motion.y, opacity: motion.opacity, clip: g.content, into: &popup)
            }
            var hit = ControlRegion<L.Action>(
                visible.width > 0 && visible.height > 0
                    ? visible : Rect(g.content.x, g.content.y, 0, 0), .choose,
                model.id + ".option.\(index)",
                accessibilityLabel: record.street + ", " + record.city + ", " + record.country,
                accessibilityRole: .option, accessibilityChecked: false)
            hit.accessibilityParentID = model.id + ".list"
            hit.accessibilityPositionInSet = index + 1
            hit.accessibilitySetSize = model.presentedMatches.count
            hit.accessibilityOnly = visible.width <= 0 || visible.height <= 0
            popup.hits.append(hit)
        }
        popup.commands.append(.unclip)
        popup.commands.append(.unclip)
        let start = list.hits.count
        UIFeedbackDrawing.append(
            popup, dy: model.panelY, scale: model.panelScale,
            anchor: .init(g.panel.x + g.panel.width / 2, g.panel.y), opacity: model.panelOpacity,
            interactive: model.shown, clip: viewport, into: &list)
        if model.shown {
            for i in start..<list.hits.count where list.hits[i].accessibilityOnly == true {
                list.hits[i].accessibilityHidden = false
            }
        }
    }
}
