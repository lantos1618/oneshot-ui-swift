import Foundation
import Testing
@testable import OneShotUI

struct DayPeriodLocaleTests {
    private let seed = UICalendarDate(year: 2026, month: 11, day: 8)!
    private func model(_ p: UIDateSegmentsPresentation) -> UIDateSegments {
        .init(
            configuration: .init(
                showDate: false, granularity: .minute, hourCycle: 12, presentation: p),
            values: .init(hour: 9, minute: 30, dayPeriod: 0),
            seed: .init(year: 2026, month: 11, day: 8))
    }
    @Test(arguments: ["en_US", "ja_JP", "ar_EG", "es_MX"])
    func localeSymbolsDriveDisplayInputPasteAndCanonicalValue(identifier: String) throws {
        let p = UIDateSegmentsPresentation(localeIdentifier: identifier)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: identifier)
        formatter.calendar = Calendar(identifier: .gregorian)
        #expect(p.dayPeriods == [formatter.amSymbol, formatter.pmSymbol])
        var m = model(p)
        #expect(m.displayText(.dayPeriod) == p.dayPeriods[0])
        _ = m.input(p.dayPeriods[1], in: .dayPeriod, at: 1)
        #expect(
            m.values.dayPeriod == 1 && m.wall?.hour == 21
                && m.displayText(.dayPeriod) == p.dayPeriods[1])
        _ = m.reconcile(p.dayPeriods[0], in: .dayPeriod, at: 2)
        #expect(m.wall?.hour == 9 && m.focused == .dayPeriod)
        _ = m.paste(p.display("9:30 ") + p.dayPeriods[1], at: 3)
        #expect(m.wall?.hour == 21 && m.wall?.minute == 30)
        _ = m.paste("9:30 p. m.", at: 4)
        #expect(m.wall?.hour == 21)
        _ = m.paste("2026-11-08T09:30:00Z", at: 5)
        #expect(m.wall?.hour == 9)
        #expect(UIDateSegments.parse("9:30 AM PM", configuration: m.configuration) == nil)
        var time = UITypedTimeField(value: "09:30", seed: seed, hourCycle: 12, presentation: p)
        _ = time.edit(at: 1) { $0.paste(p.display("9:30 ") + p.dayPeriods[1], at: 1) }
        #expect(time.serializedValue == "21:30")
    }
    @Test func sharedPrefixWaitsForDistinguishingGlyphAndCompositionDoesNothing() {
        let p = UIDateSegmentsPresentation(dayPeriods: ["午前", "午後"])
        var m = model(p)
        let prefix = m.input("午", in: .dayPeriod, at: 1)
        #expect(m.values.dayPeriod == 0 && m.wall?.hour == 9 && m.displayText(.dayPeriod) == "午")
        #expect(
            !prefix.effects.contains {
                if case .change = $0 { return true }
                return false
            })
        let composing = m.input("後", in: .dayPeriod, isComposing: true, at: 2)
        #expect(!composing.handled && m.displayText(.dayPeriod) == "午")
        _ = m.input("後", in: .dayPeriod, at: 2)
        #expect(m.values.dayPeriod == 1 && m.displayText(.dayPeriod) == "午後")
        _ = m.input("午", in: .dayPeriod, at: 3)
        _ = m.input("bad", in: .dayPeriod, at: 4)
        #expect(m.values.dayPeriod == 1 && m.displayText(.dayPeriod) == "午後")
        _ = m.reconcile("午", in: .dayPeriod, at: 5)
        #expect(m.values.dayPeriod == 1 && m.displayText(.dayPeriod) == "午")
        _ = m.key(.backspace, in: .dayPeriod, at: 6)
        #expect(m.values.dayPeriod == nil && m.displayText(.dayPeriod).isEmpty)
        _ = m.reconcile("午後", in: .dayPeriod, at: 7)
        #expect(m.values.dayPeriod == 1 && m.focused == .dayPeriod)
        _ = m.reconcile("", in: .dayPeriod, at: 8)
        #expect(m.values.dayPeriod == nil)
    }
    @Test func longestCanonicalPasteMarkerWinsOverContainedMarkersAndEnglishAliases() {
        for periods in [
            ["morning", "late morning"], ["a", "a much longer afternoon"], ["other", "pm"],
        ] {
            let p = UIDateSegmentsPresentation(dayPeriods: periods), m = model(p)
            #expect(
                UIDateSegments.parse("9:30 " + periods[1], configuration: m.configuration)?
                    .dayPeriod == 1)
        }
        let reversed = UIDateSegmentsPresentation(dayPeriods: ["pm", "other"]), m = model(reversed)
        #expect(UIDateSegments.parse("9:30 pm", configuration: m.configuration)?.dayPeriod == 0)
        #expect(UIDateSegments.parse("9:30 pm other", configuration: m.configuration) == nil)
        let prefixes = UIDateSegmentsPresentation(dayPeriods: ["é matin", "après-midi"])
        #expect(prefixes.dayPeriodMatches("a", allowPrefix: true) == [1])
    }
    @Test func canonicalUnicodeAndLongCommittedSymbolsPreserveNativeSelection() throws {
        let p = UIDateSegmentsPresentation(dayPeriods: ["é matin", "après-midi"])
        var m = model(p)
        _ = m.reconcile("e\u{301} matin", in: .dayPeriod, at: 1)
        #expect(m.values.dayPeriod == 0 && m.displayText(.dayPeriod) == "é matin")
        _ = m.reconcile("après-midi", in: .dayPeriod, at: 2)
        m.prepare(width: 300)
        let editor = try #require(
            m.nativeEditors(id: "time", in: Rect(0, 0, 300, 36)).first { $0.segment == .dayPeriod })
        #expect(
            editor.text == p.dayPeriods[1] && editor.selection.length == editor.text.utf16.count)
        _ = m.reconcile("bad", in: .dayPeriod, at: 3)
        #expect(m.values.dayPeriod == 1)
    }
    @Test func periodMetricsCoverBothSymbolsWithoutRemeasuringOnToggleOrClear() throws {
        let p = UIDateSegmentsPresentation(dayPeriods: ["a", "a much longer afternoon"])
        var m = model(p)
        m.prepare(width: 160)
        _ = m.focus(.dayPeriod, at: 0)
        let revision = m.layoutRevision, rect = Rect(0, 0, 160, 36),
            initial = try #require(m.geometry(in: rect)?.segments[.dayPeriod]),
            scroll = m.scrollOffset
        for i in 1...4 {
            _ = m.key(.up, in: .dayPeriod, at: Double(i))
            m.prepare(width: 160)
            #expect(
                m.layoutRevision == revision
                    && m.geometry(in: rect)?.segments[.dayPeriod] == initial
                    && m.scrollOffset == scroll)
            #expect(
                UIFeedbackText.width(m.displayText(.dayPeriod), size: m.fontSize) + 4 <= initial
                    .width + 0.01)
        }
        _ = m.reconcile("", in: .dayPeriod, at: 5)
        m.prepare(width: 160)
        #expect(
            m.layoutRevision == revision && m.geometry(in: rect)?.segments[.dayPeriod] == initial)
    }
    @Test func legacyCodableDefaultsAndInvalidSymbolsAreHandled() throws {
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        var payload = try #require(
            JSONSerialization.jsonObject(with: encoder.encode(UIDateSegmentsPresentation.source))
                as? [String: Any])
        payload.removeValue(forKey: "dayPeriods")
        let legacy = try decoder.decode(
            UIDateSegmentsPresentation.self, from: JSONSerialization.data(withJSONObject: payload))
        #expect(legacy == .source && legacy.dayPeriods == ["am", "pm"])
        let localized = UIDateSegmentsPresentation(localeIdentifier: "ja_JP")
        #expect(
            try decoder.decode(UIDateSegmentsPresentation.self, from: encoder.encode(localized))
                == localized)
        for bad in [["", "pm"], ["AM", "am"], ["am1", "pm"], ["only"]] {
            #expect(UIDateSegmentsPresentation(dayPeriods: bad).dayPeriods == ["am", "pm"])
            payload["dayPeriods"] = bad
            #expect(throws: (any Error).self) {
                try decoder.decode(
                    UIDateSegmentsPresentation.self,
                    from: JSONSerialization.data(withJSONObject: payload))
            }
        }
    }
    @Test func wrappersPreservePresentationAndLocalizedBoundsThroughClockChanges() {
        let p = UIDateSegmentsPresentation(localeIdentifier: "ar_EG")
        var time = UITypedTimeField(
            value: "08:00", seed: seed, hourCycle: 12, minimum: "09:30", presentation: p)
        #expect(time.constraintMessage?.contains(p.display("9:30") + p.dayPeriods[0]) == true)
        time.setClock(hourCycle: 24, at: 1)
        time.setClock(hourCycle: 12, at: 2)
        #expect(time.segments.configuration.presentation == p)
        var zoned = UIZonedDateTime(
            value: "2026-11-08T08:00:00Z", hourCycle: 12, minimum: "2026-11-08T09:30:00Z",
            today: seed, referenceInstant: Date(timeIntervalSince1970: 0), presentation: p)
        #expect(zoned.validationMessage?.contains(p.dayPeriods[0]) == true)
        zoned.setClock(granularity: .second, hourCycle: 24, at: 1)
        zoned.setClock(granularity: .minute, hourCycle: 12, at: 2)
        #expect(
            zoned.segments.configuration.presentation == p
                && zoned.timeSegments.configuration.presentation == p)
        #expect(zoned.value == "2026-11-08T08:00:00Z")
    }
}
