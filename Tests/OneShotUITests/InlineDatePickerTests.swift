import Foundation
import Testing
@testable import OneShotUI

struct InlineDatePickerTests {
    func d(_ day: Int, _ month: Int = 11, _ year: Int = 2026) -> UICalendarDate {
        UICalendarDate(year: year, month: month, day: day)!
    }
    func changes(_ effects: [UIInlineDatePicker.Effect]) -> [UIInlineDatePicker.Range] {
        effects.compactMap {
            if case .changed(let range) = $0 { return range }
            return nil
        }
    }
    @Test func explicitControlledEmptyDiffersFromDefaultAndReversedInputOnlyNormalizesDisplay() {
        let initial = UIInlineDatePicker.Range(d(12), d(8))
        let uncontrolled = UIInlineDatePicker(defaultValue: initial, today: d(8)),
            controlled = UIInlineDatePicker(value: .init(), defaultValue: initial, today: d(8))
        #expect(!uncontrolled.controlled && uncontrolled.value == initial)
        #expect(
            uncontrolled.orderedValue == .init(d(8), d(12)) && uncontrolled.from.value == d(8)
                && uncontrolled.to.value == d(12))
        #expect(
            uncontrolled.dayCount == 5 && uncontrolled.selectionCaption == "8–12 Nov 2026"
                && uncontrolled.countCaption == "5 days")
        #expect(
            controlled.controlled && controlled.value == .init() && controlled.from.value == nil)
        #expect(controlled.selectionCaption == "No date selected")
    }
    @Test func singleDayRangeUsesAnEmptyToFieldAndPendingCalendarEnd() {
        var model = UIInlineDatePicker(
            defaultValue: .init(d(8), d(8)), defaultMode: .range, today: d(8))
        #expect(model.to.value == nil && model.calendar.range == .init(d(8)))
        _ = model.activate(.day(d(12)), at: 1)
        #expect(model.value == .init(d(8), d(12)) && model.to.value == d(12))
        _ = model.activate(.day(d(15)), at: 2)
        #expect(model.value == .init(d(15), d(15)) && model.calendar.range == .init(d(15)))
        let selected = model.takeEffects()
        #expect(changes(selected) == [.init(d(8), d(12)), .init(d(15), d(15))])
    }
    @Test func typedNullDraftKeepsSelectionAndValidPasteRemountsAtTypedMonth() {
        var model = UIInlineDatePicker(defaultValue: .init(d(8), d(8)), today: d(8))
        let native = model.edit(.from, at: 1) { $0.key(.delete, in: .year, at: 1) }
        #expect(
            model.value == .init(d(8), d(8)) && model.from.value == nil
                && model.from.segments.values.month == 11)
        let unchanged = model.takeEffects()
        #expect(changes(unchanged).isEmpty)
        #expect(
            native.contains {
                if case .edit(.year, _) = $0 { return true }
                return false
            })
        _ = model.edit(.from, at: 2) { $0.paste("2027-02-14", at: 2) }
        #expect(model.value == .init(d(14, 2, 2027), d(14, 2, 2027)))
        #expect(model.calendar.month == d(1, 2, 2027) && model.calendar.dayFocus == d(14, 2, 2027))
        let selected = model.takeEffects()
        #expect(changes(selected) == [.init(d(14, 2, 2027), d(14, 2, 2027))])
    }
    @Test func typedRangeEndpointsSortAndFromPastEndRestartsAtOneDay() {
        var model = UIInlineDatePicker(
            defaultValue: .init(d(8), d(12)), defaultMode: .range, today: d(8))
        _ = model.edit(.to, at: 1) { $0.paste("2026-11-03", at: 1) }
        #expect(
            model.value == .init(d(3), d(8)) && model.from.value == d(3) && model.to.value == d(8))
        _ = model.edit(.from, at: 2) { $0.paste("2026-11-20", at: 2) }
        #expect(
            model.value == .init(d(20), d(20)) && model.to.value == nil
                && model.calendar.range == .init(d(20)))
        model.setMode(.date, at: 3)
        #expect(model.mode == .date && !model.calendar.isRange && model.calendar.selected == d(20))
    }
    @Test func controlledCalendarOnlyEmitsUntilOwnerEchoAndModeRemainsLocal() {
        var model = UIInlineDatePicker(value: .init(d(8), d(12)), defaultMode: .range, today: d(8))
        model.setMode(.date, at: 1)
        #expect(model.mode == .date && model.value == .init(d(8), d(12)))
        let collapsed = model.takeEffects()
        #expect(changes(collapsed) == [.init(d(8), d(8))])
        _ = model.activate(.day(d(16)), at: 2)
        #expect(model.value == .init(d(8), d(12)) && model.calendar.selected == d(8))
        let proposed = changes(model.takeEffects())
        #expect(proposed == [.init(d(16), d(16))])
        model.synchronize(value: proposed[0], at: 2)
        #expect(
            model.value == proposed[0] && model.from.value == d(16)
                && model.calendar.selected == d(16))
        let echoed = model.takeEffects()
        #expect(changes(echoed).isEmpty)
        #expect(echoed.contains(.announce("16 Nov 2026, Single day")))
        model.synchronize(value: proposed[0], at: 3)
        let repeated = model.takeEffects()
        #expect(repeated.isEmpty)
    }
    @Test func unavailableCalendarDateStaysFocusableButTypingRetainsConstraintMessage() {
        var model = UIInlineDatePicker(
            defaultValue: .init(d(8), d(8)), today: d(8), minimum: d(9),
            isDateUnavailable: { $0.day == 12 })
        _ = model.activate(.day(d(12)), at: 1)
        #expect(model.value == .init(d(8), d(8)) && model.calendar.dayFocus == d(12))
        let unchanged = model.takeEffects()
        #expect(changes(unchanged).isEmpty)
        _ = model.edit(.from, at: 2) { $0.paste("2026-11-12", at: 2) }
        #expect(
            model.value == .init(d(12), d(12))
                && model.from.constraintMessage == "That date isn’t available")
        model.configure(disabled: true, at: 3)
        model.clear(at: 4)
        let blocked = model.activate(.day(d(16)), at: 4)
        #expect(!blocked)
        let blockedMode = model.modeKey(.right, at: 4)
        #expect(!blockedMode && model.from.segments.disabled)
        #expect(model.value == .init(d(12), d(12)))
    }
    @Test func keyboardModeWrapsAndNativeFieldOrderAndDescriptorsUseSourceContract() {
        var model = UIInlineDatePicker(defaultValue: .init(d(8), d(8)), today: d(8))
        model.prepare(width: 420)
        let wrapped = model.modeKey(.left, at: 1)
        #expect(wrapped)
        model.prepare(width: 420)
        let modeEffects = model.takeEffects()
        #expect(model.mode == .range && modeEffects.contains(.focusMode(.range)))
        let tab = model.modeKey(.tab, at: 2)
        #expect(!tab)
        let fields = model.nativeFields(
            id: "picker", in: Rect(20, 30, 420, model.contentSize.height))
        #expect(
            fields.map(\.id) == ["picker.from", "picker.to"]
                && fields.map(\.label) == ["From date", "To date"])
        let editors = model.model(.from).nativeEditors(id: fields[0].id, in: fields[0].bounds)
        #expect(
            editors.map(\.segment) == [.day, .month, .year]
                && editors.map(\.text) == ["08", "11", "2026"])
        #expect(editors.map(\.id) == ["picker.from.day", "picker.from.month", "picker.from.year"])
        _ = model.edit(.to, at: 2.5) { $0.focus(.day, at: 2.5) }
        #expect(model.to.segments.focused == .day)
        let home = model.modeKey(.home, at: 3)
        #expect(home)
        #expect(model.mode == .date && model.to.segments.focused == nil)
        model.setMode(.range, at: 4)
        #expect(model.to.segments.focused == nil)
    }
    @Test func dragCrossesExistingRangeEndAndFinishingClickIsSuppressedOnce() {
        var model = UIInlineDatePicker(
            defaultValue: .init(d(8), d(12)), defaultMode: .range, today: d(8))
        model.advance(at: 0, visible: true, reducedMotion: true)
        model.editCalendar(at: 1) { _ = ($0.pointerDown(on: d(8), x: 10, y: 10, at: 1)) }
        let captured = model.takeEffects()
        #expect(captured.contains(.calendar(.capturePointer(true))))
        model.editCalendar(at: 1.1) { $0.pointerMove(over: d(16), x: 90, y: 10, at: 1.1) }
        #expect(model.value == .init(d(12), d(16)))
        model.editCalendar(at: 1.2) { $0.pointerMove(over: d(18), x: 120, y: 10, at: 1.2) }
        #expect(model.value == .init(d(12), d(18)))
        model.editCalendar(at: 1.3) {
            $0.pointerUp(at: 1.3)
            _ = ($0.activate(.day(d(18)), at: 1.3))
        }
        #expect(model.value == .init(d(12), d(18)))
        _ = model.activate(.day(d(20)), at: 1.4)
        #expect(model.value == .init(d(20), d(20)))
    }
    @Test func touchHoldUsesExistingDeadlineAndCancelsWhenHidden() {
        var model = UIInlineDatePicker(defaultMode: .range, today: d(8))
        model.advance(at: 0, visible: true, reducedMotion: false)
        model.editCalendar(at: 1) {
            _ = ($0.pointerDown(on: d(12), x: 10, y: 10, touch: true, at: 1))
        }
        #expect(model.nextDeadline == 1.42 && !model.calendar.isDragging)
        model.advance(at: 1.43, visible: true, reducedMotion: false)
        let started = model.takeEffects()
        #expect(model.calendar.isDragging && started.contains(.calendar(.capturePointer(true))))
        model.advance(at: 1.44, visible: false, reducedMotion: false)
        #expect(!model.calendar.isDragging && model.nextDeadline == nil)
        let released = model.takeEffects()
        #expect(released.contains(.calendar(.capturePointer(false))))
    }
    @Test func sourcePresenceTimesAndCoarseWrapSettleWithoutHiddenTicks() throws {
        var model = UIInlineDatePicker(today: d(8))
        model.prepare(width: 294, coarse: true)
        model.advance(at: 0, visible: true, reducedMotion: false)
        model.setMode(.range, at: 1)
        model.prepare(width: 294, coarse: true)
        let g = try #require(model.layout(in: Rect(0, 0, 294, model.contentSize.height)))
        #expect(
            g.from.height == 40 && g.mode.height == 36 && g.to!.y == g.from.y + 48
                && g.calendar.width == 294)
        #expect(model.toPresented && model.toOpacity == 0 && model.toOffsetX == -8)
        model.advance(at: 1.36, visible: true, reducedMotion: false)
        #expect(model.toOpacity == 1 && model.toOffsetX == 0)
        model.setMode(.date, at: 2)
        model.advance(at: 2.11, visible: true, reducedMotion: false)
        #expect(model.toPresented && model.nativeFields(id: "p", in: g.bounds).count == 1)
        model.advance(at: 2.13, visible: true, reducedMotion: false)
        #expect(!model.toPresented)
        model.setMode(.range, at: 3)
        model.advance(at: 3.01, visible: false, reducedMotion: false)
        #expect(!model.isAnimating && model.toOpacity == 1)
    }
    @Test func singleMonthFillWidthIsExplicitAndPartOfGeometryCache() {
        var calendar = UIDateCalendar(today: d(8))
        calendar.prepare(width: 450)
        #expect(calendar.contentSize.width == 252)
        let first = calendar.layoutRevision
        calendar.prepare(width: 450, fillWidth: true)
        #expect(calendar.contentSize.width == 450 && calendar.layoutRevision > first)
        let second = calendar.layoutRevision
        calendar.prepare(width: 450, fillWidth: true)
        #expect(calendar.layoutRevision == second)
        calendar.prepare(width: 450)
        #expect(calendar.contentSize.width == 252)
    }
    @Test func modeSwitchPreservesBrowsedCalendarMonthFocusAndQuickView() {
        var model = UIInlineDatePicker(defaultValue: .init(d(8), d(12)), today: d(8))
        model.editCalendar(at: 1) {
            _ = $0.focus(.day(d(15, 12)), at: 1)
            _ = $0.activate(.caption(0), at: 1)
        }
        let browsed = model.calendar.month, focus = model.calendar.dayFocus
        model.setMode(.range, at: 2)
        #expect(
            model.calendar.month == browsed && model.calendar.dayFocus == focus
                && model.calendar.quickPicker != nil)
        model.setMode(.date, at: 3)
        #expect(
            model.calendar.month == browsed && model.calendar.dayFocus == focus
                && model.calendar.quickPicker != nil)
    }
    @Test func staleEventsDoNotExecuteAndOrdinalDayCountSurvivesDST() {
        var model = UIInlineDatePicker(defaultValue: .init(d(31, 10), d(2, 11)), today: d(8))
        #expect(model.dayCount == 3)
        model.advance(at: 4, visible: true, reducedMotion: true)
        var ran = false
        _ = model.edit(.from, at: 3) { value in
            ran = true
            return value.key(.up, in: .day, at: 3)
        }
        _ = model.edit(.from, at: .nan) { value in
            ran = true
            return value.key(.up, in: .day, at: 5)
        }
        #expect(!ran && model.value == .init(d(31, 10), d(2, 11)))
        let command = model.modeKey(.right, at: 5, modifiers: .command)
        #expect(!command)
    }
}
