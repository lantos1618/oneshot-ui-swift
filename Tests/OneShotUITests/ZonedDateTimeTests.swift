import Foundation
import Testing
import OneShotUI

struct ZonedDateTimeTests {
    let today = UICalendarDate(year: 2026, month: 11, day: 12)!
    func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    func model(
        value: String? = "2026-11-12T09:30:00+01:00", zone: String = "Europe/Zurich",
        controlled: Bool = false, zoneControlled: Bool = false,
        granularity: UIDateSegments.Granularity = .minute, hourCycle: Int = 24
    ) -> UIZonedDateTime {
        UIZonedDateTime(
            value: value, controlled: controlled, timeZone: zone,
            timeZoneControlled: zoneControlled, granularity: granularity, hourCycle: hourCycle,
            today: today, referenceInstant: date("2026-11-12T08:30:00Z"))
    }
    @Test func kickoffInstantAndAuthoredReadoutsUseOneInstant() throws {
        let at = date("2026-11-12T08:30:00Z"),
            wall = try #require(UIZonedClock.zonedParts(at: at, timeZone: "Europe/Zurich"))
        #expect(wall.date == today && wall.hour == 9 && wall.minute == 30)
        #expect(
            UIZonedClock.toZonedISO(at, timeZone: "Europe/Zurich") == "2026-11-12T09:30:00+01:00")
        #expect(UIZonedClock.elsewhere(at, timeZone: "Europe/London").hasPrefix("Thu 08:30 "))
        #expect(UIZonedClock.elsewhere(at, timeZone: "America/New_York").hasPrefix("Thu 03:30 "))
        #expect(UIZonedClock.elsewhere(at, timeZone: "Asia/Tokyo").hasPrefix("Thu 17:30 "))
    }
    @Test func twoOffsetAlgorithmAdvancesGapsAndChoosesEarliestFolds() {
        let cases: [(String, UIZonedParts, String)] = [
            (
                "Europe/London", .init(year: 2026, month: 3, day: 29, hour: 1, minute: 30)!,
                "2026-03-29T02:30:00+01:00"
            ),
            (
                "Europe/London", .init(year: 2026, month: 10, day: 25, hour: 1, minute: 30)!,
                "2026-10-25T01:30:00+01:00"
            ),
            (
                "Europe/Zurich", .init(year: 2026, month: 3, day: 29, hour: 2, minute: 30)!,
                "2026-03-29T03:30:00+02:00"
            ),
            (
                "Europe/Zurich", .init(year: 2026, month: 10, day: 25, hour: 2, minute: 30)!,
                "2026-10-25T02:30:00+02:00"
            ),
            (
                "America/New_York", .init(year: 2026, month: 3, day: 8, hour: 2, minute: 30)!,
                "2026-03-08T03:30:00-04:00"
            ),
            (
                "America/New_York", .init(year: 2026, month: 11, day: 1, hour: 1, minute: 30)!,
                "2026-11-01T01:30:00-04:00"
            ),
            (
                "Australia/Lord_Howe", .init(year: 2026, month: 10, day: 4, hour: 2, minute: 15)!,
                "2026-10-04T02:45:00+11:00"
            ),
            (
                "Australia/Lord_Howe", .init(year: 2026, month: 4, day: 5, hour: 1, minute: 45)!,
                "2026-04-05T01:45:00+11:00"
            ),
        ]
        for (zone, wall, expected) in cases {
            let instant = UIZonedClock.zonedDate(wall, timeZone: zone)
            #expect(UIZonedClock.toZonedISO(instant, timeZone: zone) == expected)
        }
    }
    @Test func halfHourQuarterHourAndNegativeUnixSecondsRetainExactWallFields() throws {
        let at = date("2026-11-12T08:30:00Z")
        #expect(
            UIZonedClock.toZonedISO(at, timeZone: "Asia/Kathmandu") == "2026-11-12T14:15:00+05:45")
        #expect(
            UIZonedClock.toZonedISO(at, timeZone: "America/St_Johns") == "2026-11-12T05:00:00-03:30"
        )
        let before = try #require(
            UIZonedClock.zonedParts(at: Date(timeIntervalSince1970: -0.25), timeZone: "UTC"))
        #expect(
            before.date.id == "1969-12-31" && before.hour == 23 && before.minute == 59
                && before.second == 59)
    }
    @Test func invalidZonesUseUTCFallbackAndGregorianBoundaryYearsDoNotBecomeNineteenHundreds() {
        for year in [1, 99, 100, 1582, 9999] {
            let wall = UIZonedParts(year: year, month: 1, day: 2, hour: 3, minute: 4, second: 5)!,
                at = UIZonedClock.zonedDate(wall, timeZone: "not/an/IANA-zone")
            #expect(UIZonedClock.zonedParts(at: at, timeZone: "not/an/IANA-zone") == wall)
            #expect(UIZonedClock.zoneOffset("not/an/IANA-zone", at: at) == 0)
        }
        #expect(
            UIZonedClock.zonedParts(at: Date(timeIntervalSince1970: .nan), timeZone: "UTC") == nil)
    }
    @Test func sourceISOGrammarDistinguishesWallAndOffsetInstant() throws {
        let offset = try #require(
            UIZonedClock.parseISO(" 2026-11-12T09:30:45.999+01[Europe/Zurich] "))
        #expect(
            offset.timeWasPresent && offset.wall.second == 45
                && offset.instant == date("2026-11-12T08:30:45Z"))
        let day = try #require(UIZonedClock.parseISO("2026-11-12"))
        #expect(!day.timeWasPresent && day.instant == nil && day.wall.hour == 0)
        #expect(UIZonedClock.parseISO("2026-02-29T09:30Z") == nil)
        #expect(UIZonedClock.parseISO("2026-11-12T24:00Z") == nil)
        #expect(UIZonedClock.parseISO("2026-11-12T09:99Z") == nil)
    }
    @Test func sourceZoneChoicesIncludeUTCAndSortByOffsetThenIdentifier() {
        let at = date("2026-11-12T08:30:00Z"),
            zones = ["Asia/Kathmandu", "Europe/Zurich", "America/New_York"],
            options = UIZonedClock.timeZoneOptions(at: at, zones: zones)
        #expect(
            options.map(\.value) == ["America/New_York", "UTC", "Europe/Zurich", "Asia/Kathmandu"])
        #expect(options.last?.title == "(GMT+05:45) Asia/Kathmandu")
        #expect(options.first?.title == "(GMT-05:00) America/New York")
        #expect(
            UIZonedClock.timeZoneOptions(at: at, zones: zones) == options,
            "Cached preparation must preserve source order/labels")
    }
    @Test func zoneQueryUsesOneSubstringAndBlurNeverChoosesTypedText() {
        let at = date("2026-11-12T08:30:00Z")
        var picker = UITimeZonePicker(
            value: "Europe/Zurich", zones: ["Europe/Zurich", "Asia/Kathmandu", "Asia/Kolkata"],
            at: at)
        picker.advance(at: 0, visible: true, reducedMotion: true)
        picker.focus(at: 0, instant: at)
        picker.input(" GMT+05 ", at: 0, instant: at)
        #expect(picker.model.list.map(\.value) == ["Asia/Kolkata", "Asia/Kathmandu"])
        picker.input("Asia Zurich", at: 0, instant: at)
        #expect(picker.model.list.isEmpty, "Source is neither tokenized nor fuzzy")
        picker.input("", at: 0, instant: at)
        picker.blur(at: 0)
        #expect(picker.value == "Europe/Zurich" && !picker.open && !picker.typing)
        let effects = picker.takeEffects()
        #expect(
            !effects.contains {
                if case .changed = $0 { return true }
                return false
            })
    }
    @Test func zoneSelectionIsControlledAndEscapeTabDiscardQuery() throws {
        let at = date("2026-11-12T08:30:00Z")
        var picker = UITimeZonePicker(
            value: "UTC", controlled: true, zones: ["Europe/Zurich"], at: at)
        picker.advance(at: 0, visible: true, reducedMotion: true)
        picker.focus(at: 0, instant: at)
        let index = try #require(picker.model.list.firstIndex { $0.value == "Europe/Zurich" }),
            picked = picker.pick(index, at: 0)
        #expect(picked && picker.value == "UTC")
        let effects = picker.takeEffects()
        #expect(
            effects.contains {
                if case .changed("Europe/Zurich") = $0 { return true }
                return false
            })
        picker.synchronize("Europe/Zurich", at: 0)
        picker.focus(at: 0, instant: at)
        picker.input("unknown", at: 0, instant: at)
        let escaped = picker.key(.escape, at: 0, instant: at)
        #expect(escaped && !picker.open && !picker.typing && picker.value == "Europe/Zurich")
        picker.focus(at: 0, instant: at)
        let tab = picker.key(.tab, at: 0, instant: at)
        #expect(!tab && !picker.open)
    }
    @Test func controlledZoneChangeEmitsNewWallOffsetWithoutMutatingExternalState() {
        var picker = model(controlled: true, zoneControlled: true)
        picker.changeZone("Asia/Tokyo", at: 0)
        #expect(
            picker.timeZone == "Europe/Zurich" && picker.value == "2026-11-12T09:30:00+01:00"
                && picker.segments.values.hour == 9 && picker.segments.values.minute == 30)
        let effects = picker.takeEffects()
        #expect(
            effects.contains {
                if case .timeZoneChanged("Asia/Tokyo") = $0 { return true }
                return false
            })
        #expect(
            effects.contains {
                if case .changed("2026-11-12T09:30:00+09:00", _, "Europe/Zurich") = $0 {
                    return true
                }
                return false
            })
        picker.synchronize(value: "2026-11-12T09:30:00+09:00", timeZone: "Asia/Tokyo", at: 0)
        #expect(picker.segments.wall?.hour == 9 && picker.instant == date("2026-11-12T00:30:00Z"))
    }
    @Test func changingZonePreservesWallRatherThanInstant() {
        var picker = model()
        let original = picker.instant
        picker.changeZone("Europe/London", at: 0)
        #expect(picker.value == "2026-11-12T09:30:00+00:00" && picker.wall?.hour == 9)
        #expect(picker.instant?.timeIntervalSince(original!) == 3600)
    }
    @Test func offsetPasteDisplaysSameInstantInSelectedZone() {
        var picker = model(zone: "Asia/Tokyo")
        let handled = picker.paste("2026-11-12T09:30:00+01:00", at: 0)
        #expect(handled && picker.value == "2026-11-12T17:30:00+09:00")
        #expect(picker.instant == date("2026-11-12T08:30:00Z"))
        let local = picker.paste("2026-11-12T09:30", at: 0)
        #expect(local && picker.value == "2026-11-12T09:30:00+09:00")
    }
    @Test func DSTGapReadbackUpdatesValueAndNativeHourEditTogether() {
        var picker = model(value: nil)
        let pasted = picker.paste("2026-03-29T02:30", at: 0)
        #expect(
            pasted && picker.value == "2026-03-29T03:30:00+02:00"
                && picker.segments.values.hour == 3)
        let effects = picker.takeEffects()
        #expect(
            effects.contains {
                if case .segment(.edit(.hour, let edit)) = $0 { return edit.text == "03" }
                return false
            })
    }
    @Test func dayPickFillsMissingTimeWithMidnightOnTwelveHourClock() {
        var picker = model(value: nil, zone: "UTC", hourCycle: 12)
        picker.pickDay(today, at: 0)
        #expect(picker.value == "2026-11-12T00:00:00+00:00")
        #expect(picker.segments.values.hour == 12 && picker.segments.values.dayPeriod == 0)
    }
    @Test func timeBeforeDateUsesTodayInSelectedZone() {
        var picker = UIZonedDateTime(
            timeZone: "Asia/Tokyo", today: today, referenceInstant: date("2026-11-12T23:30:00Z"))
        picker.setOpen(true, at: 0)
        let edited = picker.editTime(at: 0) { $0.setValues(.init(hour: 14, minute: 15), at: 0) }
        #expect(edited && picker.value == "2026-11-13T14:15:00+09:00")
    }
    @Test func clearingOneDateSegmentEmitsEmptyWithoutErasingRemainingDraft() {
        var picker = model()
        let edited = picker.editField(at: 0) { $0.key(.delete, in: .day, at: 0) }
        #expect(edited && picker.value == nil && picker.segments.values.day == nil)
        #expect(picker.segments.values.month == 11 && picker.segments.values.hour == 9)
        #expect(picker.validationMessage == "Enter a complete date")
    }
    @Test func granularityAndClockChangesKeepValueButUseSharedShownSegments() {
        var picker = model(value: "2026-11-12T21:30:45+01:00", granularity: .second, hourCycle: 12)
        #expect(
            picker.segments.shown.contains(.second) && picker.segments.values.hour == 9
                && picker.segments.values.dayPeriod == 1)
        picker.setClock(granularity: .day, hourCycle: 24, at: 0)
        #expect(
            picker.segments.shown == [.day, .month, .year]
                && picker.value == "2026-11-12T21:30:45+01:00")
        picker.pickDay(today.addingDays(1)!, at: 0)
        #expect(picker.value == "2026-11-13T00:00:00+01:00")
    }
    @Test func instantBoundsProjectToCalendarDaysButValidatePickedTimeSeparately() {
        var picker = UIZonedDateTime(
            timeZone: "Europe/Zurich", minimum: "2026-11-12T08:00:00Z",
            maximum: "2026-11-12T17:00:00Z", today: today,
            referenceInstant: date("2026-11-12T08:30:00Z"))
        #expect(picker.calendar.minimum == today && picker.calendar.maximum == today)
        picker.pickDay(today, at: 0)
        #expect(
            picker.value == "2026-11-12T00:00:00+01:00"
                && picker.validationMessage == "Choose 12 Nov 2026, 09:00 or later")
        let before = picker.value
        picker.pickDay(today.addingDays(-1)!, at: 0)
        #expect(
            picker.value == before, "Calendar forbids earlier days, not merely marks them invalid")
    }
    @Test func unavailableDateBlocksCalendarButTypedDateRemainsInvalidValue() {
        var picker = UIZonedDateTime(
            timeZone: "UTC", isDateUnavailable: { $0.weekday == 0 || $0.weekday == 6 },
            today: today, referenceInstant: date("2026-11-12T08:30:00Z"))
        let saturday = UICalendarDate(year: 2026, month: 11, day: 14)!
        picker.pickDay(saturday, at: 0)
        #expect(picker.value == nil)
        let pasted = picker.paste("2026-11-14T09:30", at: 0)
        #expect(
            pasted && picker.value == "2026-11-14T09:30:00+00:00"
                && picker.validationMessage == "That date isn’t available")
    }
    @Test func lockedFieldsDoNotMutateAndDisabledSubmissionIsAbsent() {
        var picker = model()
        picker.configure(disabled: true, required: true, at: 0)
        let pasted = picker.paste("2027-01-01T01:00Z", at: 0)
        picker.changeZone("UTC", at: 0)
        picker.setOpen(true, at: 0)
        #expect(
            !pasted && !picker.open && picker.value == "2026-11-12T09:30:00+01:00"
                && picker.serializedValue == nil)
        picker.configure(readOnly: true, at: 0)
        let readOnly = picker.paste("2027-01-01T01:00Z", at: 0)
        #expect(
            readOnly && picker.value == "2026-11-12T09:30:00+01:00" && picker.serializedValue != nil
        )
    }
    @Test func reducedPopupKeepsFiniteFadeAndUnavailableCleanupSettlesEverything() throws {
        var picker = model()
        picker.prepare(
            width: 294, viewportWidth: 390, viewportHeight: 800, at: 0, visible: true,
            reducedMotion: true)
        picker.setOpen(true, at: 0)
        picker.prepare(
            width: 294, viewportWidth: 390, viewportHeight: 800, at: 0.075, visible: true,
            reducedMotion: true)
        let preparedPopup = picker.preparePopup(
            in: Rect(20, 60, 294, picker.contentHeight), viewport: Rect(0, 0, 390, 800))
        let popup = try #require(preparedPopup)
        #expect(
            abs(popup.opacity - 0.5) < 0.001 && popup.scale == 1 && popup.offsetY == 0
                && picker.isAnimating)
        picker.dismiss(.done, at: 0.075)
        picker.advance(at: 0.18, visible: true, reducedMotion: true)
        #expect(!picker.mounted && !picker.isAnimating && picker.nextDeadline == nil)
        picker.setOpen(true, at: 1)
        picker.dismiss(.ownerUnavailable, at: 1)
        #expect(!picker.open && !picker.mounted && !picker.isAnimating)
    }
    @Test func calendarOverlayEscapesCardAndUsesSharedCalendarAndTimeRows() throws {
        var picker = model()
        let bounds = Rect(20, 80, 550, 36), viewport = Rect(0, 0, 640, 900)
        picker.prepare(
            width: 550, viewportWidth: 640, viewportHeight: 900, at: 0, visible: true,
            reducedMotion: true)
        picker.setOpen(true, at: 0)
        picker.prepare(
            width: 550, viewportWidth: 640, viewportHeight: 900, at: 0.2, visible: true,
            reducedMotion: true)
        let preparedPopup = picker.preparePopup(in: bounds, viewport: viewport)
        let popup = try #require(preparedPopup)
        var list = DrawingList<ControlAction>(width: 640, height: 900)
        picker.draw(in: bounds, nativeEditors: false, nativeZoneInput: false, into: &list)
        picker.drawPopup(in: bounds, viewport: viewport, nativeTimeEditors: false, into: &list)
        #expect(popup.calendar.width == picker.calendar.contentSize.width)
        #expect(
            list.hits.contains {
                $0.value == "inputs.zoned.done" && $0.rect.y > bounds.y + bounds.height
            })
        #expect(list.hits.contains { $0.value.hasPrefix("inputs.zoned.calendar.day.") })
        #expect(
            list.hits.contains {
                $0.value == "inputs.zoned.time.hour" && $0.accessibilityHidden != true
            })
        #expect(
            list.commands.contains {
                if case .backdrop = $0 { return true }
                return false
            })
    }
    @Test func shortViewportStaysBelowRequestsRevealAndPopupDoesNotGrowField() throws {
        var picker = model()
        picker.prepare(
            width: 294, viewportWidth: 390, viewportHeight: 200, at: 0, visible: true,
            reducedMotion: true)
        let height = picker.contentHeight
        picker.setOpen(true, at: 0)
        picker.advance(at: 0.2, visible: true, reducedMotion: true)
        let preparedPopup = picker.preparePopup(
            in: Rect(20, 70, 294, height), viewport: Rect(0, 0, 390, 200))
        let popup = try #require(preparedPopup)
        #expect(!popup.above && popup.requiredPageReveal > 0 && picker.contentHeight == height)
    }
    @Test func staleAndInvalidClocksDoNotReopenOrReplaceValue() {
        var picker = model()
        picker.advance(at: 10, visible: true, reducedMotion: true)
        let old = picker.value
        picker.changeZone("UTC", at: 9)
        picker.setOpen(true, at: .nan)
        let pasted = picker.paste("2027-01-01", at: 9)
        #expect(
            !pasted && picker.value == old && picker.timeZone == "Europe/Zurich" && !picker.open
                && picker.lastTime == 10)
    }
    @Test func sourceZoneFieldHasGlobeExactPaddingAndEveryOffscreenAXOption() throws {
        let instant = date("2026-11-12T08:30:00Z")
        var picker = UITimeZonePicker(value: "Europe/Zurich", at: instant)
        picker.prepare(
            width: 250, viewportHeight: 600, at: 0, instant: instant, reducedMotion: true)
        picker.focus(at: 0, instant: instant)
        picker.prepare(
            width: 250, viewportHeight: 600, at: 0.2, instant: instant, reducedMotion: true)
        let bounds = Rect(20, 20, 250, 36),
            editor = try #require(picker.inputPresentation(in: bounds))
        #expect(editor.editor.x == 52 && editor.editor.width == 206 && editor.hit.x == 52)
        var list = DrawingList<ControlAction>(width: 390, height: 600)
        picker.draw(id: "zone", in: bounds, nativeInput: false, into: &list)
        #expect(
            list.commands.contains {
                if case .icon(_, .globe, _) = $0 { return true }
                return false
            })
        #expect(
            !list.commands.contains {
                if case .icon(_, .search, _) = $0 { return true }
                if case .icon(_, .chevronDown, _) = $0 { return true }
                return false
            })
        picker.drawPopup(id: "zone", anchor: bounds, viewport: Rect(0, 0, 390, 600), into: &list)
        let options = list.hits.filter { $0.accessibilityRole == .option }
        #expect(picker.model.list.count > 100 && options.count == picker.model.list.count)
        #expect(
            options.map(\.accessibilityPositionInSet)
                == Array(1...options.count).map { Optional($0) })
        #expect(
            options.allSatisfy {
                $0.accessibilitySetSize == options.count && $0.accessibilityParentID == "zone.list"
            })
        let hidden = try #require(
            options.first { $0.accessibilityOnly == true && $0.rect.width == 0 })
        #expect(
            hidden.accessibilityEnabled == true && hidden.accessibilityHidden == false
                && !hidden.acceptsInput)
    }
    @Test func offsetFormattingAndNonfiniteUtilitiesNeverOverflowOrAskFoundationForInvalidTime() {
        #expect(
            UIZonedClock.offsetText(Int.min).hasPrefix("-")
                && UIZonedClock.offsetText(Int.min).count > 6)
        #expect(UIZonedClock.offsetText(-345) == "-05:45" && UIZonedClock.offsetText(0) == "+00:00")
        for seconds in [Double.nan, Double.infinity, -Double.infinity] {
            let instant = Date(timeIntervalSince1970: seconds)
            #expect(UIZonedClock.zonedParts(at: instant, timeZone: "Europe/Zurich") == nil)
            #expect(UIZonedClock.toZonedISO(instant, timeZone: "Europe/Zurich") == nil)
            #expect(UIZonedClock.zoneOffset("Europe/Zurich", at: instant) == 0)
            #expect(UIZonedClock.timeZoneOptions(at: instant).isEmpty)
        }
    }
    @Test func timeRowCanResignDuringExitAndStillDrawsItsClosingText() throws {
        var picker = model()
        let bounds = Rect(20, 30, 550, 36), viewport = Rect(0, 0, 640, 900)
        picker.prepare(
            width: 550, viewportWidth: 640, viewportHeight: 900, at: 0, visible: true,
            reducedMotion: true)
        picker.setOpen(true, at: 0)
        picker.advance(at: 0.2, visible: true, reducedMotion: true)
        _ = picker.preparePopup(in: bounds, viewport: viewport)
        _ = picker.editTime(at: 0.2) { $0.focus(.hour, at: 0.2) }
        picker.dismiss(.done, at: 0.2)
        let resigned = picker.editTime(at: 0.21) { $0.focus(nil, at: 0.21) }
        picker.advance(at: 0.25, visible: true, reducedMotion: true)
        #expect(resigned && picker.timeSegments.focused == nil && !picker.open && picker.mounted)
        var list = DrawingList<ControlAction>(width: 640, height: 900)
        picker.drawPopup(in: bounds, viewport: viewport, nativeTimeEditors: true, into: &list)
        #expect(
            list.commands.contains {
                if case .centerText(_, let text, _, _, _) = $0 { return text == "09" }
                return false
            })
        #expect(list.hits.isEmpty, "Closing global overlays cannot retain pointer/AX activation")
    }

    @Test func unchangedAnimationPreparationReusesDerivedInstantWallAndZoneLabels() {
        var picker = model()
        let reference = date("2026-11-12T08:30:00Z")
        picker.prepare(
            width: 550, viewportWidth: 640, viewportHeight: 900, at: 0, referenceInstant: reference,
            visible: true)
        let derived = picker.derivationRevision, zoneLabel = picker.zonePicker.labelRevision,
            segmentMetrics = picker.segments.layoutRevision
        picker.setOpen(true, at: 0)
        for frame in 1...20 {
            picker.prepare(
                width: 550, viewportWidth: 640, viewportHeight: 900, at: Double(frame) / 60,
                referenceInstant: reference.addingTimeInterval(Double(frame)), visible: true)
        }
        #expect(
            picker.derivationRevision == derived && picker.zonePicker.labelRevision == zoneLabel
                && picker.segments.layoutRevision == segmentMetrics)
        picker.prepare(
            width: 550, viewportWidth: 640, viewportHeight: 900, at: 1,
            referenceInstant: reference.addingTimeInterval(3600), visible: true)
        #expect(
            picker.derivationRevision == derived + 1 && picker.value == "2026-11-12T09:30:00+01:00")
    }
    @Test func dateTypedBoundsAndZoneSubmissionUseActualInstantsAndSharedSerialization() {
        var picker = UIZonedDateTime(
            value: "2026-11-12T09:30:00+01:00", timeZone: "Europe/Zurich", submitTimeZone: true,
            today: today, referenceInstant: date("2026-11-12T08:30:00Z"))
        picker.setBounds(minimumInstant: date("2026-11-12T09:00:00Z"), maximumInstant: nil, at: 0)
        #expect(picker.validationMessage == "Choose 12 Nov 2026, 10:00 or later")
        #expect(
            picker.serializedValue == "2026-11-12T09:30:00+01:00"
                && picker.serializedTimeZone == "Europe/Zurich")
        picker.synchronize(date: date("2026-11-12T10:00:00Z"), at: 0)
        #expect(picker.value == "2026-11-12T11:00:00+01:00" && picker.validationMessage == nil)
    }

    @Test func unchangedClockConfigurationPreservesPartialDraftAndChangedClockResynchronizes() {
        var picker = model()
        _ = picker.editField(at: 0) { $0.key(.delete, in: .day, at: 0) }
        let draft = picker.segments.values
        picker.setClock(granularity: .minute, hourCycle: 23, at: 0)
        #expect(
            picker.value == nil && picker.segments.values == draft
                && picker.segments.values.month == 11)
        picker.setClock(granularity: .second, hourCycle: 24, at: 0)
        #expect(
            picker.segments.values == UIDateSegments.Values()
                && picker.segments.shown.contains(.second))
    }
    @Test func independentlyControlledZoneAndValueReflectOnlyAcceptedProps() {
        var controlledValue = model(controlled: true, zoneControlled: false)
        controlledValue.changeZone("America/New_York", at: 0)
        #expect(
            controlledValue.value == "2026-11-12T09:30:00+01:00"
                && controlledValue.timeZone == "America/New_York"
                && controlledValue.segments.values.hour == 3)
        var controlledZone = model(controlled: false, zoneControlled: true)
        controlledZone.changeZone("America/New_York", at: 0)
        #expect(
            controlledZone.value == "2026-11-12T09:30:00-05:00"
                && controlledZone.timeZone == "Europe/Zurich"
                && controlledZone.segments.values.hour == 15)
    }

    @Test func compactZoneReopeningSameHourRebuildsFullListAfterBlurEscapeAndTab() {
        let instant = date("2026-11-12T08:30:00Z")
        for key in [UIAsyncOptions.Key.escape, .tab, .other] {
            var picker = UITimeZonePicker(
                value: "Europe/Zurich", zones: ["Europe/Zurich", "Asia/Tokyo", "America/New_York"],
                at: instant)
            picker.focus(at: 0, instant: instant)
            let total = picker.model.list.count
            picker.input("Zurich", at: 0, instant: instant)
            #expect(picker.model.list.count == 1)
            if key == .other {
                picker.blur(at: 0)
            } else {
                _ = picker.key(key, at: 0, instant: instant)
            }
            picker.focus(at: 0, instant: instant)
            #expect(
                !picker.typing && picker.model.list.count == total
                    && picker.value == "Europe/Zurich")
        }
    }
    @Test func emptyStringNormalizesToNullForRequiredControlledValues() {
        var picker = model(value: "", controlled: true)
        picker.configure(required: true, at: 0)
        #expect(picker.value == nil && !picker.valid && picker.serializedValue == "")
        picker.synchronize(value: "2026-11-12T09:30:00+01:00", at: 0)
        picker.synchronize(value: "", at: 0)
        #expect(
            picker.value == nil && picker.segments.values == UIDateSegments.Values()
                && !picker.valid)
    }
    @Test func acceptedControlledNullEchoKeepsIncompleteDraftButExternalValueResetsIt() {
        var picker = model(controlled: true)
        _ = picker.editField(at: 0) { $0.key(.delete, in: .day, at: 0) }
        let draft = picker.segments.values
        picker.synchronize(value: nil, at: 0)
        #expect(
            picker.value == nil && picker.segments.values == draft
                && picker.segments.values.month == 11 && picker.segments.values.hour == 9)
        picker.synchronize(value: "2027-01-03T10:45:00+01:00", at: 0)
        #expect(
            picker.segments.values.year == 2027 && picker.segments.values.day == 3
                && picker.segments.values.minute == 45)
    }

    @Test func effectiveComponentZoneFallsBackToUTCWhileValidAliasesRemain() {
        var picker = model(zone: "invalid/source-zone")
        #expect(
            picker.timeZone == "UTC" && picker.zonePicker.value == "UTC" && picker.wall?.hour == 8)
        picker.synchronize(value: picker.value, timeZone: "", at: 0)
        #expect(picker.timeZone == "UTC" && picker.zonePicker.value == "UTC")
        picker.synchronize(value: picker.value, timeZone: "US/Eastern", at: 0)
        #expect(picker.timeZone == "US/Eastern" && picker.wall?.hour == 3)
        picker.changeZone("another-invalid-zone", at: 0)
        let effects = picker.takeEffects()
        #expect(
            picker.timeZone == "UTC"
                && effects.contains {
                    if case .timeZoneChanged("another-invalid-zone") = $0 { return true }
                    return false
                })
    }

    @Test func coarseCompactZoneStays36And13WhileSegmentsAndOptionsUse40() throws {
        var picker = model()
        picker.prepare(
            width: 550, viewportWidth: 640, viewportHeight: 900, coarse: true, at: 0, visible: true,
            reducedMotion: true)
        let instant = try #require(picker.instant)
        picker.zoneAction(at: 0) { $0.focus(at: 0, instant: instant) }
        picker.prepare(
            width: 550, viewportWidth: 640, viewportHeight: 900, coarse: true, at: 0.2,
            visible: true, reducedMotion: true)
        let wide = try #require(picker.layout(in: Rect(20, 30, 550, picker.contentHeight)))
        let input = try #require(picker.zonePicker.inputPresentation(in: wide.zone))
        #expect(wide.field.height == 40 && picker.segments.fontSize == 16)
        #expect(wide.zone.height == 36 && wide.zone.y == wide.field.y && picker.contentHeight == 40)
        #expect(
            input.fontSize == 13 && input.hit.height == 36 && input.editor.x == wide.zone.x + 32
                && input.editor.width == wide.zone.width - 44)
        #expect(
            picker.zonePicker.layout.fieldHeight == 36
                && picker.zonePicker.layout.inputFontSize == 13)
        #expect(picker.zonePicker.model.listGeometry.rowHeight == 40)
        picker.prepare(
            width: 294, viewportWidth: 390, viewportHeight: 900, coarse: true, at: 1, visible: true,
            reducedMotion: true)
        let stacked = try #require(picker.layout(in: Rect(20, 30, 294, picker.contentHeight)))
        #expect(
            stacked.field.height == 40 && stacked.zone.height == 36
                && stacked.zone.y == stacked.field.y + 40 + 8)
        #expect(
            picker.contentHeight == 84, "Source stacked height is main40 + gap8 + ordinary zone36")
    }

}
