import Foundation
import Testing
@testable import OneShotUI

struct TypedDatesTests {
    let seed = UICalendarDate(year: 2026, month: 11, day: 8)!
    func dateModel(_ values: UIDateSegments.Values = .init()) -> UIDateSegments {
        .init(
            configuration: .init(showDate: true), values: values,
            seed: .init(year: 2026, month: 11, day: 8))
    }
    @Test func prolepticGregorianDoesNotSkipCutoverAndValidatesCenturies() {
        #expect(UICalendarDate(year: 1500, month: 2, day: 29) == nil)
        #expect(UICalendarDate(year: 1600, month: 2, day: 29) != nil)
        #expect(UICalendarDate(year: 1900, month: 2, day: 29) == nil)
        #expect(UICalendarDate(year: 2000, month: 2, day: 29) != nil)
        #expect(UICalendarDate(year: 1582, month: 10, day: 4)!.addingDays(1)?.id == "1582-10-05")
        #expect(UICalendarDate.minimum.weekdayMonday == 0)
        #expect(UICalendarDate(year: 1970, month: 1, day: 1)!.daysSinceUnixEpoch == 0)
    }
    @Test func ordinalRoundTripsAllFourHundredYearCycleAndEdges() {
        for ordinal in 0..<146097 {
            let date = UICalendarDate(ordinal: ordinal)
            #expect(date?.ordinal == ordinal)
        }
        #expect(UICalendarDate(ordinal: 3_652_058) == UICalendarDate.maximum)
        #expect(UICalendarDate.minimum.addingDays(-1) == nil)
        #expect(UICalendarDate.maximum.addingDays(1) == nil)
        #expect(UICalendarDate.maximum.addingDays(Int.max) == nil)
        #expect(UICalendarDate.minimum.addingMonths(Int.min) == nil)
    }
    @Test func monthArithmeticClampsOnlyWhenRequested() {
        let jan = UICalendarDate(year: 2024, month: 1, day: 31)!
        #expect(jan.addingMonths(1)?.id == "2024-02-29")
        #expect(jan.addingMonths(1, clampDay: false) == nil)
        #expect(UICalendarDate(iso8601: "2026-2-01") == nil)
        #expect(UICalendarDate(iso8601: "2026-02-30") == nil)
        #expect(UICalendarDate(iso8601: "0001-01-01") == .minimum)
    }
    @Test func decodingCannotConstructInvalidDates() throws {
        let value = try JSONDecoder().decode(
            UICalendarDate.self, from: Data("{\"year\":2024,\"month\":2,\"day\":29}".utf8))
        #expect(value.id == "2024-02-29")
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(
                UICalendarDate.self, from: Data("{\"year\":2023,\"month\":2,\"day\":29}".utf8))
        }
    }
    @Test func bufferedDigitsAdvanceAtSourceThresholdAndWrapNewSequence() {
        var m = dateModel()
        let first = m.input("0", in: .day, at: 1)
        #expect(first.handled)
        #expect(m.values.day == nil)
        #expect(m.displayText(.day) == "0")
        _ = m.input("8", in: .day, at: 2)
        #expect(m.values.day == 8)
        #expect(m.focused == .month)
        #expect(m.displayText(.day) == "08")
        _ = m.input("4", in: .month, at: 3)
        #expect(m.values.month == 4)
        #expect(m.focused == .year)
        _ = m.input("1239", in: .year, at: 4)
        #expect(m.values.year == 9)
        #expect(m.displayText(.year) == "9")
        _ = m.input("9", in: .year, at: 5)
        #expect(m.values.year == 99)
        #expect(m.wall == nil)
        #expect(m.validationMessage == "Enter a complete date")
    }
    @Test func typedImpossibleDayRetainedButSteppedMonthClamps() {
        var typed = dateModel(.init(year: 2026, month: 1, day: 31))
        _ = typed.input("2", in: .month, at: 1)
        #expect(typed.values.month == 2)
        #expect(typed.values.day == 31)
        #expect(typed.wall == nil)
        #expect(typed.validationMessage == "Enter a valid date")
        var stepped = dateModel(.init(year: 2024, month: 1, day: 31))
        _ = stepped.key(.up, in: .month, at: 1)
        #expect(stepped.values.day == 29)
        #expect(stepped.wall?.date?.id == "2024-02-29")
        _ = stepped.key(.up, in: .year, at: 2)
        #expect(stepped.values.day == 28)
    }
    @Test func yearHomeEndAreConsumedWithoutChangingValue() {
        var m = dateModel(.init(year: 2026))
        let home = m.key(.home, in: .year, at: 1), end = m.key(.end, in: .year, at: 2)
        #expect(home.handled && end.handled)
        #expect(m.values.year == 2026)
        _ = m.key(.pageUp, in: .year, at: 3)
        #expect(m.values.year == 2036)
        _ = m.setValues(.init(year: 9999), at: 4)
        _ = m.key(.up, in: .year, at: 5)
        #expect(m.values.year == 9999)
    }
    @Test func emptySteppingUsesInjectedSeedRegardlessOfDirection() {
        var m = dateModel()
        _ = m.key(.down, in: .month, at: 1)
        #expect(m.values.month == 11)
        _ = m.key(.pageDown, in: .day, at: 2)
        #expect(m.values.day == 8)
        _ = m.key(.up, in: .month, at: 3)
        #expect(m.values.month == 12)
        _ = m.key(.up, in: .month, at: 4)
        #expect(m.values.month == 1)
    }
    @Test func deletionAndBlurFollowSourceBufferRules() {
        var m = dateModel(.init(year: 2026, month: 11, day: 8))
        _ = m.key(.backspace, in: .year, at: 1)
        #expect(m.values.year == 202)
        #expect(m.displayText(.year) == "202")
        _ = m.key(.delete, in: .year, at: 2)
        #expect(m.values.year == nil)
        _ = m.key(.backspace, in: .year, at: 3)
        #expect(m.focused == .month)
        _ = m.input("2", in: .year, at: 4)
        _ = m.focus(nil, at: 5)
        #expect(m.displayText(.year) == "0002")
    }
    @Test func periodShortcutsAndTwelveHourConversions() {
        var m = UIDateSegments(
            configuration: .init(showDate: false, granularity: .minute, hourCycle: 12),
            values: .init(hour: 9, minute: 30, dayPeriod: 0),
            seed: .init(year: 2026, month: 11, day: 8))
        _ = m.input("p", in: .hour, at: 1)
        #expect(m.values.dayPeriod == 1)
        #expect(m.wall?.hour == 21)
        #expect(m.focused == .dayPeriod)
        _ = m.input("A", in: .dayPeriod, at: 2)
        #expect(m.wall?.hour == 9)
        _ = m.key(.up, in: .dayPeriod, at: 3)
        #expect(m.values.dayPeriod == 1)
        #expect(UIDateSegments.parse("00:05", configuration: m.configuration)?.hour == 12)
        #expect(UIDateSegments.parse("2:30 PM", configuration: m.configuration)?.dayPeriod == 1)
    }
    @Test func sourcePasteOrdersTwoDigitYearAndRejectsImpossibleLocalDates() {
        let c = UIDateSegments.Configuration(showDate: true)
        #expect(UIDateSegments.parse("08/11/26", configuration: c)?.year == 2026)
        #expect(UIDateSegments.parse("2026-11-08T21:05:30Z", configuration: c)?.day == 8)
        #expect(UIDateSegments.parse("31/02/2026", configuration: c) == nil)
        #expect(UIDateSegments.parse("2026-02-30", configuration: c) == nil)
        let dt = UIDateSegments.Configuration(showDate: true, granularity: .minute)
        #expect(UIDateSegments.parse("2026-11-08", configuration: dt)?.hour == nil)
    }
    @Test func pasteMergesPartialValuesAndFailureShakeHasBoundedLifecycle() {
        var m = dateModel(.init(year: 2026, month: 11, day: 8))
        _ = m.paste("12", at: 1)
        #expect(m.values.day == 12 && m.values.month == 11 && m.values.year == 2026)
        _ = m.paste("not a date", at: 2)
        #expect(m.isAnimating)
        m.advance(at: 2.1)
        #expect(m.shakeOffset != 0)
        m.advance(at: 2.36)
        #expect(!m.isAnimating && m.shakeOffset == 0)
        _ = m.paste("wrong", at: 3)
        m.advance(at: 3.01, visible: false)
        #expect(!m.isAnimating)
        m.advance(at: 4, visible: true, reducedMotion: true)
        _ = m.paste("wrong", at: 5)
        #expect(!m.isAnimating)
    }
    @Test func compositionLockModifiersAndMonotonicClockDoNotMutate() {
        var m = dateModel(.init(year: 2026))
        let composing = m.input("7", in: .year, isComposing: true, at: 1)
        #expect(!composing.handled)
        #expect(m.values.year == 2026)
        let modified = m.key(.up, in: .year, at: 1, modifiers: .command)
        #expect(!modified.handled)
        m.configure(readOnly: true, at: 2)
        _ = m.key(.up, in: .year, at: 3)
        #expect(m.values.year == 2026)
        let arrow = m.key(.left, in: .year, at: 4)
        #expect(arrow.handled && m.focused == .month)
        m.synchronize(.init(year: 1999), at: 3)
        #expect(m.values.year == 2026)
        m.synchronize(.init(year: 1999), at: .nan)
        #expect(m.values.year == 2026)
    }
    @Test func defaultsAndExplicitControlledEmptyAreDistinctAndResetUsesDefault() {
        let initial = UICalendarDate(year: 2026, month: 11, day: 8)!
        var defaults = UITypedDateField(defaultValue: initial, seed: seed)
        var controlled = UITypedDateField(value: nil, defaultValue: initial, seed: seed)
        #expect(defaults.value == initial)
        #expect(controlled.value == nil)
        controlled.reset(at: 1)
        #expect(controlled.value == initial)
        _ = defaults.edit(at: 1) { $0.key(.delete, in: .year, at: 1) }
        #expect(defaults.value == nil)
        defaults.synchronize(nil, at: 2)
        #expect(defaults.segments.values.month == 11)
        defaults.reset(at: 3)
        #expect(defaults.value == initial)
        let time = UITypedTimeField(defaultValue: "09:30", seed: seed),
            empty = UITypedTimeField(value: "", defaultValue: "09:30", seed: seed)
        #expect(time.value == "09:30")
        #expect(empty.value == "")
    }
    @Test func partialEmptyCallbackDeduplicatesAndBoundsOnlyShowAfterBlur() {
        var m = UITypedDateField(value: seed, seed: seed, minimum: seed.addingDays(1))
        _ = m.edit(at: 1) { $0.focus(.day, at: 1) }
        #expect(!m.segments.invalid)
        _ = m.edit(at: 2) { $0.focus(nil, at: 2) }
        #expect(m.segments.invalid)
        let first = m.edit(at: 3) { $0.key(.delete, in: .year, at: 3) },
            second = m.edit(at: 4) { $0.key(.delete, in: .month, at: 4) }
        #expect(
            first.contains {
                if case .change(nil) = $0 { return true }
                return false
            })
        #expect(
            !second.contains {
                if case .change = $0 { return true }
                return false
            })
    }
    @Test func timeGranularityClockAndBoundsPreserveWallValue() {
        var m = UITypedTimeField(value: "21:05", seed: seed, minimum: "08:00", maximum: "18:30")
        #expect(m.constraintMessage == "Choose 18:30 or earlier")
        m.setClock(hourCycle: 12, at: 1)
        #expect(m.value == "21:05")
        #expect(m.segments.values.hour == 9 && m.segments.values.dayPeriod == 1)
        m.setClock(hourCycle: 24, granularity: .hour, at: 2)
        _ = m.edit(at: 3) { $0.key(.up, in: .hour, at: 3) }
        #expect(m.value == "22:00")
        m.setClock(hourCycle: 24, granularity: .second, at: 4)
        _ = m.edit(at: 5) { $0.key(.up, in: .second, at: 5) }
        #expect(m.value == "22:00:01")
    }
    @Test func externalTimeGrammarDoesNotTreatPasteSyntaxAsControlledValue() {
        let iso = UITypedTimeField(value: "2026-11-08T21:05:00Z", seed: seed)
        let local = UITypedTimeField(value: "9 pm", seed: seed, hourCycle: 12)
        #expect(iso.segments.values.hour == nil && local.segments.values.hour == nil)
        var proper = UITypedTimeField(value: "9:05", seed: seed)
        #expect(proper.segments.values.hour == 9 && proper.segments.values.minute == 5)
        proper.synchronize("2:30 PM", at: 1)
        #expect(proper.segments.values.hour == nil)
        let invalidDelete = proper.edit(at: 1) { $0.key(.delete, in: .hour, at: 1) }
        #expect(proper.value.isEmpty)
        #expect(
            invalidDelete.contains {
                if case .change("") = $0 { return true }
                return false
            })
        _ = proper.edit(at: 2) { $0.paste("2:30 PM", at: 2) }
        #expect(proper.value == "02:30")
        var twelve = UITypedTimeField(value: "", seed: seed, hourCycle: 12)
        _ = twelve.edit(at: 1) { $0.paste("2:30 PM", at: 1) }
        #expect(twelve.value == "14:30")
    }
    @Test func injectedSeedCanAdvanceAcrossMidnightWithoutReplacingDraft() {
        var m = dateModel(.init(year: 2026, month: 11))
        m.setSeed(.init(year: 2026, month: 11, day: 9), at: 1)
        _ = m.key(.down, in: .day, at: 2)
        #expect(m.values.day == 9 && m.values.year == 2026)
        m.setSeed(.init(year: 1999, month: 1, day: 1), at: 0)
        #expect(m.seed.year == 2026)
    }
    @Test func horizontalRevealClippingAndMetricWorkAreBounded() throws {
        var m = UIDateSegments(
            configuration: .init(showDate: true, granularity: .second, hourCycle: 12),
            seed: .init(year: 2026, month: 11, day: 8))
        m.prepare(width: 120, coarse: true)
        let revision = m.layoutRevision
        for _ in 0..<100 { m.prepare(width: 120, coarse: true) }
        #expect(m.layoutRevision == revision)
        _ = m.focus(.dayPeriod, at: 1)
        #expect(m.scrollOffset > 0)
        let g = try #require(m.geometry(in: Rect(10, 20, 120, 40))),
            period = try #require(g.segments[.dayPeriod])
        #expect(
            period.x >= g.content.x
                && period.x + period.width <= g.content.x + g.content.width + 0.001)
        let editors = m.nativeEditors(id: "date", in: Rect(10, 20, 120, 40))
        #expect(editors.count == 7)
        #expect(editors.allSatisfy { $0.frame.width >= 24 && $0.frame.height >= 24 })
        #expect(g.segments[.day]!.x < g.content.x)
    }
    @Test func nativeDrawingRetainsEmptyPlaceholderAndExportsSpinbuttonRanges() {
        var m = dateModel(.init(year: 2026, month: 11))
        m.prepare(width: 300)
        _ = m.focus(.day, at: 1)
        var drawing = DrawingList<ControlAction>(width: 300, height: 36)
        m.draw(
            id: "date", label: "Date", in: Rect(0, 0, 300, 36), nativeEditors: true, into: &drawing)
        #expect(
            drawing.commands.contains {
                if case let .centerText(_, text, _, ink, _) = $0 {
                    return text == "dd" && ink == .onPrimary
                }
                return false
            })
        #expect(
            !drawing.commands.contains {
                if case let .centerText(_, text, _, _, _) = $0 { return text == "2026" }
                return false
            })
        #expect(drawing.hits.first { $0.value == "date.padding" }?.accessibilityHidden == true)
        #expect(drawing.hits.first { $0.value == "date.padding" }?.acceptsInput == true)
        var fallback = DrawingList<ControlAction>(width: 300, height: 36)
        m.draw(
            id: "date", label: "Date", in: Rect(0, 0, 300, 36), nativeEditors: false,
            into: &fallback)
        #expect(fallback.hits.first { $0.value == "date.padding" }?.accessibilityHidden == false)
        let year = drawing.hits.first { $0.value == "date.year" }
        #expect(year?.accessibilityRole == .spinbutton)
        #expect(year?.slider?.minimum == 1 && year?.slider?.maximum == 9999)
        #expect(year?.accessibilityHidden == true)
    }
}
