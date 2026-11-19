import Testing
import Foundation
import OneShotUI

struct MonthYearPickerTests {
    private let today = UIYearMonth(year: 2026, month: 11)!

    @Test func signedAndPre1600YearsAreNotNarrowedToTheAppsCivilDateDomain() {
        var month = UIMonthYearPicker(month: UIYearMonth(year: 1453, month: 5), today: today)
        #expect(month.serialized == "1453-05" && month.display.contains("1453"))
        _ = month.open()
        _ = month.activate(.title)
        #expect(month.yearPageStart == 1452 && month.pageEnd == 1463)
        let selected = month.activate(.tile(1452))
        #expect(selected == .changed && month.shownYear == 1452 && month.view == .months)
        var year = UIMonthYearPicker(year: -1, today: today)
        _ = year.open()
        #expect(year.yearPageStart == -12 && year.pageEnd == -1 && year.focusedTile == -1)
        let next = year.key(.right)
        #expect(next == .changed && year.focusedTile == 0 && year.yearPageStart == 0)
        let committed = year.key(.enter)
        #expect(committed == .selected(.year(0)) && year.serialized == "0")
        #expect(UIYearMonth(year: -1, month: 3)?.serialized == "00-1-03")
        #expect(UIYearMonth(year: -271821, month: 5)?.serialized == "-271821-05")
        #expect(UIYearMonth(year: 275760, month: 9)?.serialized == "275760-09")
        for value in [UIYearMonth(year: -271821, month: 5)!, UIYearMonth(year: 275760, month: 9)!] {
            var extreme = UIMonthYearPicker(month: value, today: today)
            let opened = extreme.open()
            #expect(opened && extreme.shownYear == value.year && !extreme.display.isEmpty)
        }
    }

    @Test func monthConstructorNormalizationAndPaddingMatchTheExactReference() {
        var picker = UIMonthYearPicker(month: UIYearMonth(year: 25, month: 2), today: today)
        #expect(picker.serialized == "0025-02" && picker.display.contains("1925"))
        _ = picker.open()
        let selected = picker.activate(.tile(3))
        #expect(selected == .selected(.month(UIYearMonth(year: 1925, month: 3)!)))
        #expect(picker.serialized == "1925-03" && !picker.isOpen)
    }

    @Test func signedMonthTitlesReproduceTheReferencesNegativeRemainderAndConstructorNormalization()
    {
        let january = UIMonthYearPicker(month: UIYearMonth(year: -1, month: 1), today: today)
        let february = UIMonthYearPicker(month: UIYearMonth(year: -1, month: 2), today: today)
        let december = UIMonthYearPicker(month: UIYearMonth(year: -1, month: 12), today: today)
        #expect(january.display == "January 2")
        #expect(february.display == "February 3" && december.display == "December 3")
        #expect(february.serialized == "00-1-02")
    }

    @Test func monthConstraintsCompareConstructedCandidateYearsButKeepRawHeaderSelectionAndLabels()
    {
        var picker = UIMonthYearPicker(
            month: UIYearMonth(year: 25, month: 2), maximum: UIYearMonth(year: 30, month: 12),
            today: today)
        _ = picker.open()
        #expect(picker.headerTitle == "25" && picker.tiles[1].selected)
        #expect(picker.tiles[1].accessibilityLabel == "February 25")
        #expect(picker.tiles.allSatisfy { $0.unavailable })
        let blocked = picker.activate(.tile(2))
        #expect(blocked == .ignored && picker.isOpen && picker.serialized == "0025-02")
        picker.constrain(
            minimum: UIYearMonth(year: 1900, month: 1), maximum: UIYearMonth(year: 1930, month: 12))
        #expect(picker.tiles.allSatisfy { !$0.unavailable })
        let selected = picker.activate(.tile(2))
        #expect(selected == .selected(.month(UIYearMonth(year: 1925, month: 2)!)))
    }

    @Test func constraintsRejectSelectionButKeepTilesFocusableAndKeyboardPagingAvailable() {
        var picker = UIMonthYearPicker(
            month: UIYearMonth(year: 2026, month: 11), minimum: UIYearMonth(year: 2026, month: 11),
            maximum: UIYearMonth(year: 2027, month: 2), today: today)
        _ = picker.open()
        #expect(!picker.canPrevious && picker.canNext)
        #expect(picker.tiles.prefix(10).allSatisfy(\.unavailable) && !picker.tiles[10].unavailable)
        let focused = picker.focus(.tile(10))
        let rejected = picker.key(.enter)
        #expect(focused && rejected == .ignored && picker.focusedTile == 10 && picker.isOpen)
        _ = picker.key(.pageUp)
        #expect(picker.shownYear == 2025 && picker.tiles.allSatisfy(\.unavailable))
        _ = picker.synchronize(month: UIYearMonth(year: 2025, month: 7))
        #expect(picker.serialized == "2025-07" && picker.isInvalid)
        #expect(picker.boundsProblem == "Choose November 2026 or later")
        var year = UIMonthYearPicker(
            year: 2031, maximum: UIYearMonth(year: 2030, month: 1), today: today)
        _ = year.open()
        #expect(
            year.isInvalid && year.tiles.first(where: { $0.value == 2031 })?.unavailable == true)
        #expect(year.boundsProblem == "Choose 2030 or earlier")
    }

    @Test func monthArrowsClampWhileYearArrowsPageAcrossTwelveYearBoundaries() {
        var month = UIMonthYearPicker(month: UIYearMonth(year: 2026, month: 11), today: today)
        _ = month.open()
        _ = month.key(.end)
        _ = month.key(.right)
        #expect(month.focusedTile == 12 && month.shownYear == 2026)
        _ = month.key(.home)
        _ = month.key(.left)
        _ = month.key(.down)
        #expect(month.focusedTile == 4)
        _ = month.key(.pageDown)
        #expect(month.shownYear == 2027 && month.focusedTile == 1)
        var year = UIMonthYearPicker(year: 2027, today: today)
        _ = year.open()
        _ = year.key(.right)
        #expect(year.yearPageStart == 2028 && year.focusedTile == 2028)
        _ = year.key(.up)
        #expect(year.yearPageStart == 2016 && year.focusedTile == 2025)
        _ = year.key(.pageUp)
        #expect(year.focusedTile == 2013 && year.yearPageStart == 2004)
        _ = year.key(.home)
        #expect(year.focusedTile == 2004)
        _ = year.key(.end)
        #expect(year.focusedTile == 2015)
    }

    @Test func monthYearDrilldownAndEscapePreserveTheUncommittedValue() {
        var picker = UIMonthYearPicker(month: UIYearMonth(year: 2026, month: 11), today: today)
        _ = picker.open()
        _ = picker.activate(.title)
        #expect(picker.view == .years && picker.focus == .tile(2026))
        _ = picker.activate(.tile(2027))
        #expect(picker.view == .months && picker.shownYear == 2027 && picker.focus == .tile(1))
        #expect(picker.serialized == "2026-11")
        _ = picker.activate(.title)
        let back = picker.key(.escape)
        #expect(back == .changed && picker.view == .months && picker.isOpen)
        let closed = picker.key(.escape)
        #expect(closed == .closed && picker.serialized == "2026-11")
        _ = picker.open()
        #expect(picker.shownYear == 2026 && picker.focusedTile == 11)
    }

    @Test func controlledUpdatesDoNotResetAnOpenGridAndFlagsDoNotInventASelection() {
        var picker = UIMonthYearPicker(month: UIYearMonth(year: 2026, month: 11), today: today)
        _ = picker.open()
        _ = picker.synchronize(month: UIYearMonth(year: 1515, month: 2))
        #expect(
            picker.shownYear == 2026 && picker.focusedTile == 11
                && picker.tiles.allSatisfy { !$0.selected })
        picker.close()
        _ = picker.open()
        #expect(picker.shownYear == 1515 && picker.focusedTile == 2)
        picker.close()
        picker.readOnly = true
        let readOnlyOpen = picker.open()
        #expect(!readOnlyOpen && !picker.presentsPanel)
        picker.readOnly = false
        picker.disabled = true
        let disabledOpen = picker.open()
        #expect(!disabledOpen)
        var empty = UIMonthYearPicker(year: nil, today: today)
        empty.required = true
        #expect(
            empty.serialized.isEmpty && empty.display == "Pick a year"
                && empty.validationMessage != nil && !empty.isInvalid)
        _ = empty.open()
        #expect(empty.focusedTile == 2026 && empty.value == nil)
    }

    @Test func localeUsesGregorianYearAndNamesInsteadOfTheLocalesDefaultCalendar() {
        let french = UIMonthYearPicker(
            month: UIYearMonth(year: 2026, month: 11), today: today,
            locale: Locale(identifier: "fr_FR"))
        #expect(french.display.lowercased().contains("novembre") && french.display.contains("2026"))
        let thai = UIMonthYearPicker(
            month: UIYearMonth(year: 2026, month: 11), today: today,
            locale: Locale(identifier: "th_TH"))
        #expect(!thai.display.contains("2569"))
        #expect(thai.tiles[10].accessibilityLabel.contains("2026"))
    }

    @Test func drawingRetainsUnavailableTilesAndOneRovingTileIdentityWithCompleteLabels() {
        var picker = UIMonthYearPicker(
            month: UIYearMonth(year: 2026, month: 11), minimum: UIYearMonth(year: 2026, month: 11),
            today: today)
        _ = picker.open()
        let layout = picker.panelLayout(in: Rect(0, 0, 276, 256))
        #expect(layout.tiles.count == 12 && layout.tiles.allSatisfy { layout.bounds.contains($0) })
        var list = DrawingList<ControlAction>(width: 276, height: 256)
        picker.drawPanel(id: "billing", in: layout.bounds, into: &list)
        let tiles = list.hits.filter { $0.value.hasPrefix("billing.tile.") }
        #expect(tiles.count == 12 && tiles[0].accessibilityLabel == "January 2026, unavailable")
        #expect(
            tiles[0].accessibilityHelp == "Unavailable" && tiles[10].accessibilityChecked == true)
        #expect(Set(tiles.compactMap(\.keyboardID)) == ["billing.tile.11"])
        #expect(!list.hits.contains { $0.value == "billing.previous" })
        #expect(picker.control(for: "billing.tile.11", prefix: "billing") == .tile(11))
        #expect(picker.control(for: "billing.tile.13", prefix: "billing") == nil)
        let tabbed = picker.key(.tab)
        #expect(tabbed == .changed && picker.focus == .title)
        _ = picker.key(.backtab)
        #expect(picker.focus == .tile(11))
    }
}
