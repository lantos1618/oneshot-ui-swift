import CoreText
import Foundation
import Testing

@testable import OneShotUI

struct DateCalendarTests {
    func d(_ day: Int, _ month: Int = 11, _ year: Int = 2026) -> UICalendarDate {
        UICalendarDate(year: year, month: month, day: day)!
    }
    func constrained() -> UIDateCalendar {
        UIDateCalendar(
            selected: d(12), month: d(1), today: d(11), minimum: d(9), maximum: d(26, 2, 2027),
            isDateUnavailable: { $0.weekday == 0 || $0.weekday == 6 })
    }
    func ranges(_ effects: [UIDateCalendar.Effect]) -> [UIDateCalendar.Range] {
        effects.compactMap {
            if case .rangeChanged(let range) = $0 { return range }
            return nil
        }
    }
    @Test func longMonthCaptionReservesTheBoldFontItActuallyDraws() throws {
        for year in [2026, 9999] {
            var calendar = UIDateCalendar(selected: d(12, 9, year), today: d(11))
            calendar.prepare(width: 252)
            var list = DrawingList<ControlAction>(width: 252, height: 264)
            calendar.draw(in: Rect(0, 0, 252, 264), into: &list)
            let title = "September \(year)"
            let captions = list.commands.compactMap { command -> (Rect, Double)? in
                guard case .styledText(let rect, let runs, let size, let mono) = command,
                    runs.map(\.text).joined() == title
                else { return nil }
                let line = CTLineCreateWithAttributedString(TextTypography.attributed(runs, size: size, mono: mono))
                return (rect, CTLineGetTypographicBounds(line, nil, nil, nil))
            }
            let caption = try #require(captions.first)
            #expect(caption.1 <= caption.0.width && caption.0.x >= 0 && caption.0.x + caption.0.width <= 252)
        }
    }
    @Test func mondayGridHasFortyTwoCellsAndUnavailableDaysKeepFullActionableMetadata() {
        var calendar = constrained()
        calendar.prepare(width: 294)
        let rect = Rect(20, 30, calendar.contentSize.width, calendar.contentSize.height)
        let layout = calendar.layout(in: rect)!
        #expect(
            layout.panels.count == 1 && layout.panels[0].cells.count == 42
                && layout.panels[0].cells.first?.date == d(26, 10))
        #expect(layout.panels[0].cells[6].date == d(1) && calendar.contentSize.height == 264)
        var list = DrawingList<ControlAction>(width: 334, height: 340)
        calendar.draw(id: "cal", in: rect, into: &list)
        let weekend = list.hits.first { $0.value == "cal.day.2026-11-14" }!
        #expect(
            weekend.acceptsInput && weekend.accessibility.enabled != false
                && weekend.accessibility.label == "Saturday, 14 November 2026, unavailable")
        #expect(weekend.accessibility.help?.contains("Unavailable") == true && rect.contains(weekend.rect))
        #expect(list.hits.first { $0.value == "cal.day.2026-11-11" }?.accessibility.label?.contains("today") == true)
        #expect(list.hits.first { $0.value == "cal.day.2026-11-12" }?.accessibility.pressed == true)
        let metadata = list.hits.filter { $0.accessibility.role == .group }
        #expect(metadata.allSatisfy { !$0.acceptsInput })
    }
    @Test func keyboardClampsFencesButUnavailableWeekendsAreFocusableNotSelectable() {
        var calendar = constrained()
        calendar.advance(at: 0, visible: true, reducedMotion: true)
        _ = calendar.key(.home, at: 0)
        #expect(calendar.dayFocus == d(9))
        _ = calendar.key(.left, at: 0)
        #expect(calendar.dayFocus == d(9) && !calendar.canPrevious)
        _ = calendar.key(.end, at: 0)
        #expect(calendar.dayFocus == d(15))
        _ = calendar.takeEffects()
        let enter = calendar.key(.enter, at: 0)
        let blocked = calendar.takeEffects()
        #expect(
            enter && calendar.selected == d(12)
                && !blocked.contains {
                    if case .selected = $0 { return true }
                    return false
                })
        _ = calendar.key(.right, at: 0)
        _ = calendar.key(.space, at: 0)
        let allowed = calendar.takeEffects()
        #expect(
            allowed.contains(.selected(d(16))) && calendar.selected == d(12),
            "Calendar selection stays controlled until synchronize")
        calendar.synchronize(selected: d(16), at: 0)
        #expect(calendar.selected == d(16))
        _ = calendar.focus(.day(d(26, 2, 2027)), at: 1)
        _ = calendar.key(.right, at: 1)
        #expect(calendar.dayFocus == d(26, 2, 2027) && !calendar.canNext)
    }
    @Test func blockedOutsideCellStillFocusesAndDoesNotEmitSelection() {
        var calendar = constrained()
        let picked = calendar.activate(.day(d(31, 10)), at: 0)
        let effects = calendar.takeEffects()
        #expect(picked && calendar.dayFocus == d(31, 10) && calendar.month == d(1, 10))
        #expect(
            !effects.contains {
                if case .selected = $0 { return true }
                return false
            })
        _ = calendar.key(.right, at: 0)
        #expect(calendar.dayFocus == d(9) && calendar.month == d(1))
    }
    @Test func staleDayActionOutsideCurrentGridCannotSelectOrStealFocus() {
        var calendar = constrained()
        let before = calendar.dayFocus
        let stale = calendar.activate(.day(d(1, 1, 2027)), at: 0)
        #expect(!stale && calendar.dayFocus == before && calendar.selected == d(12))
        #expect(calendar.control(for: "calendar.day.2027-01-01") == nil)
        #expect(
            calendar.control(for: "calendar.day.2026-10-31") == .day(d(31, 10)),
            "The actual outside-month cells remain interactive")
    }
    @Test func pageKeysClampShortMonthsAndShiftPagesByYearWithoutExtendingRange() {
        var calendar = UIDateCalendar(selected: d(31, 1, 2027), today: d(11))
        _ = calendar.key(.pageDown, at: 0)
        #expect(calendar.dayFocus == d(28, 2, 2027))
        _ = calendar.key(.pageUp, at: 0)
        #expect(calendar.dayFocus == d(28, 1, 2027))
        var leap = UIDateCalendar(range: .init(d(29, 2, 2024)), today: d(11))
        _ = leap.key(.pageDown, shift: true, at: 0)
        let effects = leap.takeEffects()
        #expect(leap.dayFocus == d(28, 2, 2025) && ranges(effects).isEmpty)
    }
    @Test func rangeClicksRestartBeforeStartAndShiftExtendsFromOppositeEndpoint() {
        var calendar = UIDateCalendar(range: .init(), today: d(12))
        _ = calendar.activate(.day(d(12)), at: 0)
        let first = ranges(calendar.takeEffects())
        #expect(first == [.init(d(12))])
        calendar.synchronize(range: first[0], at: 0)
        _ = calendar.activate(.day(d(10)), at: 0)
        let restart = ranges(calendar.takeEffects())
        #expect(restart == [.init(d(10))])
        calendar.synchronize(range: restart[0], at: 0)
        _ = calendar.activate(.day(d(16)), at: 0)
        let completed = ranges(calendar.takeEffects())
        calendar.synchronize(range: completed[0], at: 0)
        _ = calendar.focus(.day(d(10)), at: 0)
        _ = calendar.activate(.day(d(8)), shift: true, at: 0)
        let extended = ranges(calendar.takeEffects())
        #expect(extended == [.init(d(8), d(16))])
    }
    @Test func shiftArrowMovesThroughUnavailableDateWithoutUsingItAsEndpoint() {
        var calendar = UIDateCalendar(
            range: .init(d(12)), today: d(12), isDateUnavailable: { $0.weekday == 0 || $0.weekday == 6 })
        _ = calendar.key(.right, shift: true, at: 0)
        let first = ranges(calendar.takeEffects())
        #expect(first == [.init(d(12), d(13))])
        calendar.synchronize(range: first[0], at: 0)
        _ = calendar.key(.right, shift: true, at: 0)
        let weekend = ranges(calendar.takeEffects())
        #expect(calendar.dayFocus == d(14) && weekend.isEmpty && calendar.range == UIDateCalendar.Range(d(12), d(13)))
    }
    @Test func previewOnlyExtendsForwardAndClearsWhenPointerLeavesKeyboardMode() {
        var calendar = UIDateCalendar(range: .init(d(12)), today: d(12))
        calendar.hover(d(10))
        #expect(calendar.previewEnd == nil)
        calendar.hover(d(16))
        #expect(calendar.previewEnd == d(16))
        calendar.hover(nil)
        _ = calendar.key(.right, at: 0)
        #expect(calendar.previewEnd == d(13))
        calendar.prepare(width: 252)
        let revision = calendar.layoutRevision
        calendar.pointerMove(over: nil, x: 0, y: 0, at: 0)
        calendar.prepare(width: 252)
        #expect(calendar.previewEnd == nil && calendar.layoutRevision > revision)
    }
    @Test func mouseDragBuildsRangeAndSuppressesOnlyItsFinishingClick() {
        var calendar = UIDateCalendar(range: .init(), today: d(12))
        calendar.advance(at: 0, visible: true, reducedMotion: false)
        let down = calendar.pointerDown(on: d(12), x: 10, y: 10, at: 0)
        let capture = calendar.takeEffects()
        #expect(down && capture.contains(.capturePointer(true)))
        calendar.pointerMove(over: d(16), x: 100, y: 10, at: 0.1)
        let range = ranges(calendar.takeEffects())
        #expect(range == [.init(d(12), d(16))])
        calendar.synchronize(range: range[0], at: 0.1)
        calendar.pointerUp(at: 0.2)
        _ = calendar.takeEffects()
        _ = calendar.activate(.day(d(16)), at: 0.2)
        let suppressed = calendar.takeEffects()
        #expect(ranges(suppressed).isEmpty)
        _ = calendar.activate(.day(d(18)), at: 0.3)
        let next = ranges(calendar.takeEffects())
        #expect(next == [.init(d(18))])
    }
    @Test func draggingExistingEndpointAcrossOtherEndKeepsMovingTheCrossedEnd() {
        var calendar = UIDateCalendar(range: .init(d(12), d(16)), today: d(12))
        calendar.advance(at: 0, visible: true, reducedMotion: true)
        _ = calendar.pointerDown(on: d(12), x: 0, y: 0, at: 0)
        calendar.pointerMove(over: d(20), x: 50, y: 0, at: 0.1)
        let crossed = ranges(calendar.takeEffects())
        #expect(crossed == [.init(d(16), d(20))])
        calendar.synchronize(range: crossed[0], at: 0.1)
        calendar.pointerMove(over: d(21), x: 60, y: 0, at: 0.2)
        let continued = ranges(calendar.takeEffects())
        #expect(continued == [.init(d(16), d(21))])
    }
    @Test func touchNewRangeWaits420msAndEightPixelMovementCancelsHold() {
        var calendar = UIDateCalendar(range: .init(), today: d(12))
        calendar.advance(at: 0, visible: true, reducedMotion: false)
        let scroll = calendar.pointerDown(on: d(12), x: 10, y: 10, touch: true, at: 0)
        #expect(!scroll && calendar.nextDeadline == 0.42 && !calendar.isDragging)
        calendar.pointerMove(over: d(12), x: 19, y: 10, at: 0.1)
        #expect(calendar.nextDeadline == nil && !calendar.isDragging)
        _ = calendar.pointerDown(on: d(12), x: 10, y: 10, touch: true, at: 1)
        calendar.advance(at: 1.419, visible: true, reducedMotion: false)
        #expect(!calendar.isDragging)
        calendar.advance(at: 1.421, visible: true, reducedMotion: false)
        let effects = calendar.takeEffects()
        #expect(calendar.isDragging && effects.contains(.capturePointer(true)))
        calendar.pointerUp(at: 1.5)
        #expect(calendar.nextDeadline == nil && !calendar.isDragging)
    }
    @Test func touchRangeEndpointStartsImmediatelyButUnavailableDayNeverCaptures() {
        var calendar = UIDateCalendar(
            range: .init(d(12), d(16)), today: d(12),
            isDateUnavailable: { $0 == UICalendarDate(year: 2026, month: 11, day: 14)! })
        calendar.advance(at: 0, visible: true, reducedMotion: false)
        let endpoint = calendar.pointerDown(on: d(12), x: 0, y: 0, touch: true, at: 0)
        #expect(endpoint && calendar.isDragging)
        calendar.cancelPointer()
        let blocked = calendar.pointerDown(on: d(14), x: 0, y: 0, touch: true, at: 0)
        #expect(!blocked && calendar.nextDeadline == nil && !calendar.isDragging)
    }
    @Test func multipleMonthsBlankOutsideCellsAndStackResponsively() {
        var calendar = UIDateCalendar(selected: d(15, 12), month: d(1), today: d(12), numberOfMonths: 2)
        calendar.prepare(width: 600)
        let size = calendar.contentSize
        let layout = calendar.layout(in: Rect(20, 30, size.width, size.height))!
        #expect(size.width == 524 && size.height == 264 && layout.panels.count == 2)
        #expect(
            layout.panels.flatMap(\.cells).filter { $0.date != nil }.count == 61
                && layout.panels.flatMap(\.cells).filter(\.outside).allSatisfy { $0.date == nil })
        calendar.prepare(width: 294, coarse: true, stacked: true)
        #expect(calendar.contentSize.width == 294 && calendar.contentSize.height == 656)
    }
    @Test func actualRovingDayStaysAfterItsOwnCaptionInMultiPanelNavigation() {
        var calendar = UIDateCalendar(selected: d(15, 12), month: d(1), today: d(12), numberOfMonths: 2)
        calendar.prepare(width: 600)
        var list = DrawingList<ControlAction>(width: 600, height: 300)
        calendar.draw(id: "cal", in: Rect(0, 0, calendar.contentSize.width, calendar.contentSize.height), into: &list)
        let navigation = calendar.navigationCandidates(list.hits, id: "cal")
        let values = navigation.map(\.value)
        #expect(navigation.filter { $0.value.hasPrefix("cal.day.") }.map(\.value) == ["cal.day.2026-12-15"])
        #expect(values.firstIndex(of: "cal.caption.1")! < values.firstIndex(of: "cal.day.2026-12-15")!)
        #expect(list.hits.filter { $0.value.hasPrefix("cal.day.") }.count == 61)
    }
    @Test func clippedDayAndUnavailableQuickTileKeepSeparateKeyboardCopies() {
        var calendar = constrained()
        calendar.prepare(width: 252)
        var list = DrawingList<ControlAction>(width: 252, height: 264)
        calendar.draw(id: "cal", in: Rect(0, 0, 252, 264), into: &list)
        let target = "cal.day.2026-11-12"
        let index = list.hits.firstIndex { $0.value == target }!
        list.hits[index].rect = Rect(0, 900, 0, 0)
        list.hits[index].accessibility.only = true
        list.hits[index].accessibility.hidden = true
        let raw = list.hits
        let keyboard = calendar.navigationCandidates(raw, id: "cal")
        let stop = keyboard.first { $0.value == target }!
        #expect(
            stop.acceptsInput && stop.accessibility.hidden == false && raw[index].accessibility.only == true
                && raw[index].accessibility.hidden == true)
        _ = calendar.activate(.caption(0), at: 0)
        _ = calendar.focus(.quick(.tile(10)), at: 0)
        var quick = DrawingList<ControlAction>(width: 252, height: 264)
        calendar.draw(id: "cal", in: Rect(0, 0, 252, 264), into: &quick)
        let tile = quick.hits.firstIndex { $0.value == "cal.quick.tile.10" }!
        quick.hits[tile].accessibility.enabled = false
        quick.hits[tile].accessibility.only = true
        let copy = calendar.navigationCandidates(quick.hits, id: "cal").first { $0.value == "cal.quick.tile.10" }!
        let blocked = calendar.activate(.quick(.tile(10)), at: 0)
        #expect(copy.acceptsInput && !blocked && quick.hits[tile].accessibility.enabled == false)
    }
    @Test func sharedQuickPickerKeepsUnavailableMonthsFocusableAndEscapeReturnsThroughViews() {
        var calendar = constrained()
        _ = calendar.activate(.caption(0), at: 0)
        #expect(calendar.quickPicker?.view == .months)
        let focus = calendar.focus(.quick(.tile(10)), at: 0)
        let blocked = calendar.activate(.quick(.tile(10)), at: 0)
        #expect(focus && !blocked && calendar.month == d(1))
        _ = calendar.activate(.quick(.title), at: 0)
        #expect(calendar.quickPicker?.view == .years)
        _ = calendar.key(.escape, at: 0)
        #expect(calendar.quickPicker?.view == .months)
        let tab = calendar.key(.tab, at: 0)
        #expect(!tab)
        _ = calendar.key(.escape, at: 0)
        #expect(calendar.quickPicker == nil && calendar.wantsFocus)
    }
    @Test func quickMonthCommitsPreserveAuthoredJavascriptSmallYearConstructorQuirk() {
        var calendar = UIDateCalendar(selected: d(31, 1, 1), today: d(12))
        _ = calendar.activate(.caption(0), at: 0)
        let chosen = calendar.activate(.quick(.tile(2)), at: 0)
        #expect(chosen && calendar.month == d(1, 2, 1901) && calendar.dayFocus == d(28, 2, 1901))
        #expect(calendar.selected == d(31, 1, 1), "Month navigation does not commit the controlled selection")
    }
    @Test func headerKeysDoNotAccidentallyMoveTheDayAndDomainEndsNeverOverflow() {
        var calendar = UIDateCalendar(selected: d(12), today: d(12))
        _ = calendar.focus(.next, at: 0)
        let left = calendar.key(.left, at: 0)
        #expect(!left && calendar.dayFocus == d(12))
        _ = calendar.key(.enter, at: 0)
        #expect(calendar.month == d(1, 12))
        var low = UIDateCalendar(selected: .minimum, today: d(12))
        _ = low.key(.left, at: 0)
        #expect(low.dayFocus == .minimum && !low.canPrevious)
        var high = UIDateCalendar(selected: .maximum, today: d(12))
        _ = high.key(.right, at: 0)
        #expect(high.dayFocus == .maximum && !high.canNext)
    }
    @Test func finiteMonthSwapHasNoOutgoingHitsAndReducedMotionRetainsOnlyFade() {
        var calendar = UIDateCalendar(selected: d(12), today: d(12))
        calendar.prepare(width: 252)
        calendar.advance(at: 0, visible: true, reducedMotion: false)
        calendar.show(month: d(1, 12), at: 0)
        calendar.prepare(width: 252)
        #expect(calendar.isAnimating && calendar.monthOpacity == 0 && calendar.monthOffset == 40)
        var list = DrawingList<ControlAction>(width: 252, height: 264)
        calendar.draw(id: "cal", in: Rect(0, 0, 252, 264), into: &list)
        #expect(
            list.hits.filter { $0.value.hasPrefix("cal.caption.") }.count == 1,
            "Outgoing snapshots must never add controls")
        calendar.advance(at: 1, visible: true, reducedMotion: false)
        #expect(!calendar.isAnimating && calendar.monthOpacity == 1)
        calendar.advance(at: 2, visible: true, reducedMotion: true)
        calendar.show(month: d(1, 1, 2027), at: 2)
        calendar.advance(at: 2.075, visible: true, reducedMotion: true)
        #expect(abs(calendar.monthOpacity - 0.5) < 0.000001 && calendar.monthOffset == 0 && calendar.isAnimating)
        calendar.advance(at: 3, visible: false, reducedMotion: false)
        calendar.advance(at: 4, visible: true, reducedMotion: false)
        #expect(!calendar.isAnimating && calendar.monthOpacity == 1)
    }
    @Test func cachedHiddenPreparationAndUnchangedControlledValueAvoidRebuildingMetrics() {
        var calendar = constrained()
        calendar.prepare(width: 294)
        let revision = calendar.layoutRevision
        for i in 0..<500 {
            calendar.advance(at: Double(i), visible: false, reducedMotion: false)
            calendar.synchronize(selected: d(12), at: Double(i))
            calendar.prepare(width: 294)
        }
        #expect(calendar.layoutRevision == revision && !calendar.isAnimating && calendar.nextDeadline == nil)
        let before = calendar.month
        calendar.show(month: d(1, 1, 2027), at: 10)
        _ = calendar.key(.right, at: .nan)
        #expect(calendar.month == before && calendar.lastTime == 499)
    }
    @Test func dropdownPickWaits180msClearStaysOpenAndTodayRespectsConstraints() {
        var picker = UIDatePicker(
            value: d(16), today: d(8), minimum: d(9), maximum: d(26, 2, 2027),
            isDateUnavailable: { $0.weekday == 0 || $0.weekday == 6 })
        picker.prepare(availableWidth: 318)
        picker.advance(at: 0, visible: true, reducedMotion: false)
        picker.setOpen(true, at: 0)
        _ = picker.takeEffects()
        picker.selectToday(at: 0)
        let today = picker.takeEffects()
        #expect(today.isEmpty && picker.value == d(16))
        picker.clear(at: 0)
        let cleared = picker.takeEffects()
        #expect(cleared.contains(.changed(nil)) && picker.value == nil && picker.isOpen && picker.nextDeadline == nil)
        _ = picker.activate(.day(d(17)), at: 0.1)
        #expect(picker.value == d(17) && picker.isOpen && abs((picker.nextDeadline ?? 0) - 0.28) < 0.000001)
        picker.advance(at: 0.279, visible: true, reducedMotion: false)
        #expect(picker.isOpen)
        picker.advance(at: 0.281, visible: true, reducedMotion: false)
        #expect(!picker.isOpen && picker.isPresented)
        picker.advance(at: 1, visible: true, reducedMotion: false)
        #expect(!picker.isPresented && !picker.isAnimating && picker.nextDeadline == nil)
    }
    @Test func dropdownReducedFadePopupBoundsAndControlledValueAreExplicit() {
        var picker = UIDatePicker(value: d(16), controlled: true, today: d(12))
        picker.prepare(availableWidth: 318)
        picker.advance(at: 0, visible: true, reducedMotion: true)
        picker.setOpen(true, at: 0)
        let popup = picker.preparePopup(anchor: Rect(20, 500, 294, 36), viewport: Rect(0, 0, 334, 600))!
        #expect(popup.bounds.y < 500 && popup.scale == 1 && popup.offsetY == 0 && popup.opacity == 0)
        picker.advance(at: 0.075, visible: true, reducedMotion: true)
        let half = picker.popup(anchor: Rect(20, 500, 294, 36), viewport: Rect(0, 0, 334, 600))!
        #expect(abs(half.opacity - 0.5) < 0.000001)
        _ = picker.activate(.day(d(17)), at: 0.075)
        let effects = picker.takeEffects()
        #expect(picker.value == d(16) && effects.contains(.changed(d(17))))
        picker.synchronize(value: d(17), at: 0.08)
        #expect(picker.value == d(17) && picker.display == "Tue, 17 Nov 2026")
        picker.unmount(at: 0.09)
        #expect(!picker.isPresented && !picker.isAnimating && picker.nextDeadline == nil)
    }
    @Test func changingDisabledOrReadOnlyHidesEffectivePopupAndPreservesSourceOpenIntent() {
        for readOnly in [false, true] {
            var picker = UIDatePicker(value: d(16), today: d(12))
            picker.prepare(availableWidth: 318)
            picker.advance(at: 0, visible: true, reducedMotion: false)
            picker.setOpen(true, at: 0)
            picker.advance(at: 1, visible: true, reducedMotion: false)
            _ = picker.preparePopup(anchor: Rect(20, 400, 294, 36), viewport: Rect(0, 0, 334, 800))
            if readOnly { picker.readOnly = true } else { picker.disabled = true }
            picker.advance(at: 1.01, visible: true, reducedMotion: false)
            var list = DrawingList<ControlAction>(width: 334, height: 800)
            picker.drawPopup(id: "picker", anchor: Rect(20, 400, 294, 36), viewport: Rect(0, 0, 334, 800), into: &list)
            #expect(!picker.isOpen && list.hits.isEmpty && picker.value == d(16))
            picker.advance(at: 1.2, visible: true, reducedMotion: false)
            #expect(!picker.isPresented)
            picker.readOnly = false
            picker.disabled = false
            picker.prepare(availableWidth: 318)
            #expect(picker.isOpen, "Source filters the effective open prop while retaining its requested open state")
            picker.unmount(at: 1.3)
            #expect(!picker.isOpen && !picker.isAnimating)
        }
        var locked = UIDatePicker(value: d(16), today: d(12))
        locked.readOnly = true
        locked.setOpen(true, at: 0)
        locked.readOnly = false
        locked.prepare(availableWidth: 318)
        #expect(!locked.isOpen, "A read-only trigger press cannot create a later reopening request")
    }

    @Test func repeatedBoundsKeepPreparedMonthsAndReplacedPredicatesInvalidateThem() {
        var calendar = UIDateCalendar(selected: d(12), today: d(11))
        func prepare(_ predicate: (@Sendable (UICalendarDate) -> Bool)?) {
            calendar.constrain(minimum: d(9), maximum: d(26), isDateUnavailable: predicate)
            calendar.prepare(width: 294)
        }
        prepare(nil)
        let initial = calendar.layoutRevision
        prepare(nil)
        #expect(calendar.layoutRevision == initial)
        prepare { $0.day == 12 }
        #expect(calendar.layoutRevision > initial)
        let withPredicate = calendar.layoutRevision
        prepare { $0.day == 13 }
        #expect(calendar.layoutRevision > withPredicate)
        let replaced = calendar.layoutRevision
        prepare(nil)
        #expect(calendar.layoutRevision > replaced)
    }
}
