import Foundation
import CoreText

/// A Gregorian month without an instant or a time-zone conversion. Unlike the
/// app's civil-day type, it has no artificial 1600…9999 year restriction.
public struct UIYearMonth: Sendable, Hashable, Comparable {
    public let year, month: Int
    public init?(year: Int, month: Int) {
        guard (1...12).contains(month) else { return nil }
        self.year = year
        self.month = month
    }
    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month) < (rhs.year, rhs.month)
    }
    public static func today(at date: Date = Date(), in zone: TimeZone = .current) -> Self {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.era, .year, .month], from: date)
        let year = parts.era == 0 ? 1 - (parts.year ?? 1) : (parts.year ?? 2026)
        return Self(year: year, month: parts.month ?? 1)!
    }
    /// Mirrors datesPad in the reference, including its signed-year padding.
    public var serialized: String {
        let year = String(year), month = String(month)
        return String(repeating: "0", count: max(0, 4 - year.count)) + year + "-"
            + String(repeating: "0", count: 2 - month.count) + month
    }
}

/// MonthPicker / YearPicker and their shared quick-picker grids from OneShot UI
/// 0.13.0, pickers.tsx:420–490,1268–1310; commit 83a885a0c3893547752ca8f33aea8c3add2ede92.
/// The host owns the anchored popover and receives committed selections.
public struct UIMonthYearPicker: Sendable {
    public enum Kind: Sendable { case month, year }
    public enum View: Sendable { case months, years }
    public enum Selection: Sendable, Equatable {
        case month(UIYearMonth)
        case year(Int)
    }
    public enum Control: Sendable, Equatable, Hashable {
        case previous, title, next
        case tile(Int)
    }
    public enum Key: Sendable {
        case left, right, up, down, home, end, pageUp, pageDown, enter, space, escape, tab, backtab
    }
    public enum Result: Sendable, Equatable {
        case ignored, changed, closed
        case selected(Selection)
    }
    public struct Tile: Sendable {
        public let value: Int
        public let label, accessibilityLabel: String
        public let selected, unavailable: Bool
        fileprivate let width, boldWidth: Double
    }

    public let kind: Kind
    public let locale: Locale
    public let today: UIYearMonth
    public let placeholder: String
    public var disabled = false, readOnly = false, required = false, invalid = false
    public private(set) var value: Selection?
    public private(set) var minimum, maximum: UIYearMonth?
    public private(set) var isOpen = false
    public private(set) var view: View
    public private(set) var shownYear: Int
    public private(set) var yearPageStart: Int
    public private(set) var focus: Control
    public private(set) var tiles: [Tile] = []
    private var activeMonth = 1, activeYear: Int
    private var monthNames: [String], shortMonthNames: [String]
    private var valueText = ""
    private var headerWidth = 0.0

    public init(
        month: UIYearMonth? = nil, minimum: UIYearMonth? = nil, maximum: UIYearMonth? = nil,
        today: UIYearMonth = .today(), locale: Locale = Locale(identifier: "en_GB"),
        placeholder: String = "Pick a month"
    ) {
        self.init(
            kind: .month, value: month.map(Selection.month), minimum: minimum, maximum: maximum,
            today: today, locale: locale, placeholder: placeholder)
    }
    public init(
        year: Int?, minimum: UIYearMonth? = nil, maximum: UIYearMonth? = nil,
        today: UIYearMonth = .today(), locale: Locale = Locale(identifier: "en_GB"),
        placeholder: String = "Pick a year"
    ) {
        self.init(
            kind: .year, value: year.map(Selection.year), minimum: minimum, maximum: maximum,
            today: today, locale: locale, placeholder: placeholder)
    }
    private init(
        kind: Kind, value: Selection?, minimum: UIYearMonth?, maximum: UIYearMonth?,
        today: UIYearMonth, locale: Locale, placeholder: String
    ) {
        self.kind = kind
        self.value = value
        self.minimum = minimum
        self.maximum = maximum
        self.today = today
        self.locale = locale
        self.placeholder = placeholder
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        monthNames = calendar.monthSymbols
        shortMonthNames = calendar.shortMonthSymbols
        let year: Int
        switch value {
        case .month(let month): year = month.year
        case .year(let number): year = number
        case nil: year = today.year
        }
        shownYear = year
        activeYear = year
        yearPageStart = Self.pageStart(containing: year)
        view = kind == .month ? .months : .years
        if case .month(let month) = value { activeMonth = month.month }
        focus = .tile(kind == .month ? activeMonth : year)
        refreshValueText()
        rebuildTiles()
    }

    public var selectedMonth: UIYearMonth? {
        if case .month(let month) = value { return month }
        return nil
    }
    public var selectedYear: Int? {
        switch value {
        case .month(let month): return month.year
        case .year(let year): return year
        case nil: return nil
        }
    }
    public var display: String { value == nil ? placeholder : valueText }
    public var serialized: String {
        switch value {
        case .month(let month): return month.serialized
        case .year(let year): return String(year)
        case nil: return ""
        }
    }
    public var accessibleName: String { kind == .month ? "Choose a month" : "Choose a year" }
    public var presentsPanel: Bool { isOpen && !disabled && !readOnly }

    /// Out-of-range controlled values stay visible rather than being clamped.
    public var boundsProblem: String? {
        guard let value else { return nil }
        switch value {
        case .month(let month):
            if let minimum, month < minimum { return "Choose " + monthTitle(minimum) + " or later" }
            if let maximum, month > maximum {
                return "Choose " + monthTitle(maximum) + " or earlier"
            }
        case .year(let year):
            if let minimum, year < minimum.year { return "Choose \(minimum.year) or later" }
            if let maximum, year > maximum.year { return "Choose \(maximum.year) or earlier" }
        }
        return nil
    }
    public var validationMessage: String? {
        boundsProblem ?? (required && value == nil ? "Please fill out this field." : nil)
    }
    public var isInvalid: Bool { invalid || boundsProblem != nil }

    @discardableResult public mutating func synchronize(month: UIYearMonth?) -> Bool {
        guard kind == .month else { return false }
        value = month.map(Selection.month)
        refreshValueText()
        rebuildTiles()
        return true
    }
    @discardableResult public mutating func synchronize(year: Int?) -> Bool {
        guard kind == .year else { return false }
        value = year.map(Selection.year)
        refreshValueText()
        rebuildTiles()
        return true
    }
    public mutating func constrain(minimum: UIYearMonth?, maximum: UIYearMonth?) {
        self.minimum = minimum
        self.maximum = maximum
        rebuildTiles()
    }

    @discardableResult public mutating func open() -> Bool {
        guard !disabled, !readOnly else { return false }
        isOpen = true
        shownYear = selectedYear ?? today.year
        if kind == .month { showMonths() } else { showYears() }
        return true
    }
    public mutating func close() { isOpen = false }

    private static func adding(_ value: Int, _ delta: Int) -> Int {
        let result = value.addingReportingOverflow(delta)
        return result.overflow ? (delta < 0 ? Int.min : Int.max) : result.partialValue
    }
    private static func constructorYear(_ year: Int) -> Int {
        (0...99).contains(year) ? year + 1900 : year
    }
    private static func pageStart(containing year: Int) -> Int {
        let remainder = (year % 12 + 12) % 12, result = year.subtractingReportingOverflow(remainder)
        return result.overflow ? Int.min : result.partialValue
    }
    public var pageEnd: Int { Self.adding(yearPageStart, 11) }
    public var focusedTile: Int {
        view == .months
            ? activeMonth
            : ((yearPageStart...pageEnd).contains(activeYear) ? activeYear : yearPageStart)
    }
    public var headerTitle: String {
        view == .months ? String(shownYear) : "\(yearPageStart)–\(pageEnd)"
    }
    public var canPrevious: Bool {
        let year = view == .months ? shownYear : yearPageStart
        return year > Int.min && (minimum.map { year > $0.year } ?? true)
    }
    public var canNext: Bool {
        let year = view == .months ? shownYear : pageEnd
        return year < Int.max && (maximum.map { year < $0.year } ?? true)
    }
    public var stops: [Control] {
        (canPrevious ? [.previous] : []) + (view == .months ? [.title] : [])
            + (canNext ? [.next] : []) + [.tile(focusedTile)]
    }

    private mutating func showMonths() {
        view = .months
        activeMonth = selectedMonth.flatMap { $0.year == shownYear ? $0.month : nil } ?? 1
        focus = .tile(activeMonth)
        rebuildTiles()
    }
    private mutating func showYears() {
        view = .years
        activeYear = shownYear
        yearPageStart = Self.pageStart(containing: shownYear)
        focus = .tile(activeYear)
        rebuildTiles()
    }

    @discardableResult public mutating func focus(_ control: Control) -> Bool {
        guard isOpen else { return false }
        switch control {
        case .tile(let value):
            guard tiles.contains(where: { $0.value == value }) else { return false }
            if view == .months { activeMonth = value } else { activeYear = value }
        case .previous: guard canPrevious else { return false }
        case .next: guard canNext else { return false }
        case .title: guard view == .months else { return false }
        }
        focus = control
        return true
    }

    @discardableResult public mutating func activate(_ control: Control) -> Result {
        guard isOpen, !disabled, !readOnly else { return .ignored }
        switch control {
        case .title:
            guard view == .months else { return .ignored }
            showYears()
            return .changed
        case .previous, .next:
            let earlier = control == .previous
            guard earlier ? canPrevious : canNext else { return .ignored }
            if view == .months {
                shownYear = Self.adding(shownYear, earlier ? -1 : 1)
                showMonths()
            } else {
                yearPageStart = Self.adding(yearPageStart, earlier ? -12 : 12)
                focus = control
                rebuildTiles()
            }
            return .changed
        case .tile(let number):
            guard let tile = tiles.first(where: { $0.value == number }) else { return .ignored }
            _ = focus(control)
            guard !tile.unavailable else { return .ignored }
            if view == .years, kind == .month {
                shownYear = number
                showMonths()
                return .changed
            }
            let selection: Selection
            if view == .months {
                // JavaScript's new Date(year, month, 1), used by the reference,
                // maps numeric years 0…99 into 1900…1999 when committing.
                let year = Self.constructorYear(shownYear)
                selection = .month(UIYearMonth(year: year, month: number)!)
            } else {
                selection = .year(number)
            }
            value = selection
            refreshValueText()
            rebuildTiles()
            close()
            return .selected(selection)
        }
    }

    @discardableResult public mutating func key(_ key: Key) -> Result {
        guard isOpen, !disabled, !readOnly else { return .ignored }
        if key == .escape {
            if kind == .month, view == .years {
                showMonths()
                return .changed
            }
            close()
            return .closed
        }
        if key == .tab || key == .backtab {
            let stops = stops, current = stops.firstIndex(of: focus) ?? stops.count - 1
            let next = (current + (key == .backtab ? stops.count - 1 : 1)) % stops.count
            _ = focus(stops[next])
            return .changed
        }
        if key == .enter || key == .space { return activate(focus) }
        if key == .pageUp || key == .pageDown {
            let direction = key == .pageUp ? -1 : 1
            // The reference disables header arrows at constraints but allows
            // keyboard paging into grids of unavailable, still-focusable tiles.
            if view == .months {
                shownYear = Self.adding(shownYear, direction)
                showMonths()
            } else {
                moveYearFocus(to: Self.adding(activeYear, direction * 12))
            }
            return .changed
        }
        guard case .tile = focus else { return .ignored }
        let current = focusedTile
        let target: Int
        switch key {
        case .left: target = Self.adding(current, -1)
        case .right: target = Self.adding(current, 1)
        case .up: target = Self.adding(current, -3)
        case .down: target = Self.adding(current, 3)
        case .home: target = view == .months ? 1 : yearPageStart
        case .end: target = view == .months ? 12 : pageEnd
        default: return .ignored
        }
        if view == .months {
            activeMonth = min(12, max(1, target))
            focus = .tile(activeMonth)
        } else {
            moveYearFocus(to: target)
        }
        return .changed
    }
    private mutating func moveYearFocus(to year: Int) {
        activeYear = year
        if year < yearPageStart || year > pageEnd {
            yearPageStart = Self.pageStart(containing: year)
            rebuildTiles()
        }
        focus = .tile(year)
    }

    private mutating func refreshValueText() {
        switch value {
        case .month(let month): valueText = monthTitle(month)
        case .year(let year): valueText = String(year)
        case nil: valueText = ""
        }
    }
    private func monthTitle(_ month: UIYearMonth) -> String {
        // The reference creates a Date in datesMonthTitle, including its
        // legacy 0…99 constructor normalization. Use Gregorian, not the user's
        // locale calendar (which could otherwise display Buddhist/Islamic years).
        // datesMonthTitle reconstructs datesMonthIndex using JS's signed `%`.
        // For a negative year and non-January month its negative remainder
        // moves Date construction back one additional year. Preserve that
        // source behavior without multiplying the year (which may overflow).
        let shifted = month.year < 0 && month.month > 1 ? Self.adding(month.year, -1) : month.year
        let year = Self.constructorYear(shifted)
        guard (-271821...275760).contains(year) else {
            return monthNames[month.month - 1] + " " + String(year)
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let eraYear =
            year <= 0 ? 1.subtractingReportingOverflow(year) : year.addingReportingOverflow(0)
        if !eraYear.overflow,
            let date = calendar.date(
                from: DateComponents(
                    era: year <= 0 ? 0 : 1, year: eraYear.partialValue, month: month.month, day: 1,
                    hour: 12))
        {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.setLocalizedDateFormatFromTemplate("MMMM y")
            let formatted = formatter.string(from: date)
            if !formatted.isEmpty { return formatted }
        }
        return monthNames[month.month - 1] + " " + String(year)
    }
    private mutating func rebuildTiles() {
        headerWidth = CTLineGetTypographicBounds(
            CTLineCreateWithAttributedString(
                TextTypography.attributed(
                    [StyledTextRun(headerTitle, .text, style: TextStyle(bold: true))], size: 13)),
            nil, nil, nil)
        let values =
            view == .months
            ? Array(1...12)
            : (0..<12).compactMap { offset -> Int? in
                let result = yearPageStart.addingReportingOverflow(offset)
                return result.overflow ? nil : result.partialValue
            }
        tiles = values.map { number in
            let label = view == .months ? shortMonthNames[number - 1] : String(number)
            let unavailable: Bool, selected: Bool, accessibilityLabel: String
            if view == .months {
                let month = UIYearMonth(year: shownYear, month: number)!
                // DatesMonthGrid.off constructs its candidate dates, so years
                // 0…99 compare as 1900…1999 even though the header, selected
                // state and accessible tile labels retain their raw year.
                let candidate = UIYearMonth(year: Self.constructorYear(shownYear), month: number)!
                unavailable =
                    (minimum.map { candidate < $0 } ?? false)
                    || (maximum.map { candidate > $0 } ?? false)
                selected = selectedMonth == month
                accessibilityLabel = monthNames[number - 1] + " \(shownYear)"
            } else {
                unavailable =
                    (minimum.map { number < $0.year } ?? false)
                    || (maximum.map { number > $0.year } ?? false)
                selected = selectedYear == number
                accessibilityLabel = label
            }
            func width(bold: Bool) -> Double {
                CTLineGetTypographicBounds(
                    CTLineCreateWithAttributedString(
                        TextTypography.attributed(
                            [
                                StyledTextRun(
                                    label, .text, style: bold ? TextStyle(bold: true) : nil)
                            ], size: 13)), nil, nil, nil)
            }
            return Tile(
                value: number, label: label, accessibilityLabel: accessibilityLabel,
                selected: selected, unavailable: unavailable,
                width: width(bold: false), boldWidth: width(bold: true))
        }
    }

    public func id(for control: Control, prefix: String = "month.year") -> String {
        switch control {
        case .previous: return prefix + ".previous"
        case .title: return prefix + ".title"
        case .next: return prefix + ".next"
        case .tile(let value): return prefix + ".tile.\(value)"
        }
    }
    public func control(for value: String, prefix: String = "month.year") -> Control? {
        if value == prefix + ".previous" { return .previous }
        if value == prefix + ".title" { return .title }
        if value == prefix + ".next" { return .next }
        let start = prefix + ".tile."
        if value.hasPrefix(start), let number = Int(value.dropFirst(start.count)),
            tiles.contains(where: { $0.value == number })
        {
            return .tile(number)
        }
        return nil
    }

    public struct PanelLayout: Sendable {
        public let bounds, previous, title, next: Rect
        public let tiles: [Rect]
    }
    public func panelLayout(in bounds: Rect) -> PanelLayout {
        let content = bounds.inset(12), width = max(0, (content.width - 8) / 3),
            height = max(0, (content.height - 48) / 4)
        return PanelLayout(
            bounds: bounds, previous: Rect(content.x, content.y, 28, 28),
            title: Rect(content.x + 32, content.y, max(0, content.width - 64), 28),
            next: Rect(content.x + max(0, content.width - 28), content.y, 28, 28),
            tiles: tiles.indices.map {
                Rect(
                    content.x + Double($0 % 3) * (width + 4),
                    content.y + 36 + Double($0 / 3) * (height + 4), width, height)
            })
    }
    public func drawTrigger<L: ControlDrawing>(
        id: String, in rect: Rect, label: String? = nil, focused: Bool = false,
        hovered: Bool = false, into list: inout L
    ) {
        let unavailable = disabled || readOnly
        list.commands.append(.rounded(rect, 7, unavailable ? .raised : .panel))
        list.commands.append(.roundedStroke(rect.inset(0.5), 7, 1, isInvalid ? .danger : .line))
        let calendar = Rect(rect.x + 10, rect.y + (rect.height - 15) / 2, 15, 15)
        list.commands.append(.roundedStroke(calendar.inset(1), 2, 1, .muted))
        list.commands.append(
            .line(calendar.x + 1, calendar.y + 5, calendar.x + 14, calendar.y + 5, 1, .muted))
        for x in [4.0, 10.0] {
            list.commands.append(
                .line(calendar.x + x, calendar.y, calendar.x + x, calendar.y + 3, 1.3, .muted))
        }
        for y in [8.0, 11.0] {
            for x in [4.0, 8.0, 11.0] {
                list.commands.append(
                    .fill(Rect(calendar.x + x - 0.5, calendar.y + y - 0.5, 1, 1), .muted))
            }
        }
        list.commands.append(
            .text(
                Rect(rect.x + 34, rect.y + (rect.height - 20) / 2, max(0, rect.width - 58), 20),
                display, 13, disabled || value == nil ? .muted : .text, false))
        list.commands.append(
            .icon(
                Rect(rect.x + rect.width - 20, rect.y + (rect.height - 12) / 2, 12, 12),
                .chevronDown, .muted))
        UIControls.focus(rect, state: focused && !disabled ? .focused : .normal, into: &list)
        if !disabled {
            var hit = ControlRegion<L.Action>(
                rect, .choose, id, accessibilityLabel: (label ?? accessibleName) + ", " + display)
            hit.accessibilityExpanded = isOpen && !readOnly
            hit.accessibilityHelp = boundsProblem ?? (readOnly ? "Read only" : nil)
            list.hits.append(hit)
        }
    }
    public func drawPanel<L: ControlDrawing>(
        id: String = "month.year", in bounds: Rect, hovered: String? = nil, into list: inout L
    ) {
        let geometry = panelLayout(in: bounds)
        list.commands.append(.rounded(bounds, 10, .panel))
        list.commands.append(.roundedStroke(bounds.inset(0.5), 10, 1, .line))
        for (control, rect, enabled, label) in [
            (
                Control.previous, geometry.previous, canPrevious,
                view == .months ? "Previous year" : "Earlier years"
            ),
            (Control.next, geometry.next, canNext, view == .months ? "Next year" : "Later years"),
        ] {
            let value = self.id(for: control, prefix: id)
            if hovered == value, enabled { list.commands.append(.rounded(rect, 6, .raised)) }
            list.commands.append(
                .rotatedIcon(
                    rect.inset(6.5), .chevronRight, enabled ? .muted : .muted.opacity(0.4),
                    control == .previous ? .pi : 0))
            UIControls.focus(rect, state: focus == control ? .focused : .normal, into: &list)
            if enabled {
                list.hits.append(ControlRegion(rect, .choose, value, accessibilityLabel: label))
            }
        }
        list.commands.append(
            .styledText(
                Rect(
                    geometry.title.x + (geometry.title.width - headerWidth) / 2,
                    geometry.title.y + 4, headerWidth + 1, 20),
                [StyledTextRun(headerTitle, .text, style: TextStyle(bold: true))], 13, false))
        if view == .months {
            let value = self.id(for: .title, prefix: id)
            UIControls.focus(
                geometry.title, state: focus == .title ? .focused : .normal, into: &list)
            list.commands.append(
                .icon(
                    Rect(
                        geometry.title.x + geometry.title.width - 14, geometry.title.y + 8, 12, 12),
                    .chevronDown, .muted))
            list.hits.append(
                ControlRegion(
                    geometry.title, .choose, value, accessibilityLabel: "\(shownYear), choose year")
            )
        }
        for (index, tile) in tiles.enumerated() {
            let rect = geometry.tiles[index], control = Control.tile(tile.value),
                value = self.id(for: control, prefix: id)
            if tile.selected {
                list.commands.append(.rounded(rect, 6, .accent))
            } else if hovered == value, !tile.unavailable {
                list.commands.append(.rounded(rect, 6, .raised))
            }
            let width = tile.selected ? tile.boldWidth : tile.width
            let ink: Ink = tile.unavailable ? .muted : (tile.selected ? .onPrimary : .text)
            list.commands.append(
                .styledText(
                    Rect(
                        rect.x + (rect.width - width) / 2, rect.y + (rect.height - 20) / 2,
                        width + 1, 20),
                    [
                        StyledTextRun(
                            tile.label, ink, style: tile.selected ? TextStyle(bold: true) : nil)
                    ], 13, false))
            if tile.unavailable {
                list.commands.append(
                    .line(
                        rect.x + (rect.width - width) / 2, rect.y + rect.height / 2,
                        rect.x + (rect.width + width) / 2, rect.y + rect.height / 2, 0.8, ink))
            }
            UIControls.focus(rect, state: focus == control ? .focused : .normal, into: &list)
            var hit = ControlRegion<L.Action>(
                rect, .choose, value,
                accessibilityLabel: tile.accessibilityLabel
                    + (tile.unavailable ? ", unavailable" : ""))
            hit.accessibilityChecked = tile.selected
            hit.accessibilityHelp = tile.unavailable ? "Unavailable" : nil
            // Unavailable tiles deliberately stay focusable and actionable so
            // navigation can announce them; activate rejects their selection.
            hit.keyboardID = self.id(for: .tile(focusedTile), prefix: id)
            list.hits.append(hit)
        }
    }
}
