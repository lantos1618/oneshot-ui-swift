import Foundation
import Testing
@testable import OneShotUI

struct DateSegmentsPresentationTests {
    private let seed = UIDateSegments.Wall(year: 2026, month: 11, day: 8)
    private func model(_ presentation: UIDateSegmentsPresentation = .source) -> UIDateSegments {
        .init(configuration: .init(showDate: true, presentation: presentation), seed: seed)
    }
    @Test func defaultAndLegacyConfigurationRetainSourceOrdering() throws {
        let old = Data("{\"showDate\":true,\"hourCycle\":24}".utf8)
        let c = try JSONDecoder().decode(UIDateSegments.Configuration.self, from: old)
        #expect(c.presentation == .source)
        var m = model()
        _ = m.paste("08/11/26", at: 1)
        #expect(m.shown == [.day, .month, .year] && m.wall?.date?.id == "2026-11-08")
        #expect(m.displayText(.day) == "08" && m.displayText(.year) == "2026")
        #expect(
            try JSONDecoder().decode(
                UIDateSegments.Configuration.self, from: JSONEncoder().encode(c)) == c)
    }
    @Test(arguments: ["en_US", "ja_JP", "de_DE"]) func localeOrderDrivesGeometryNavigationAndPaste(
        identifier: String
    ) throws {
        let p = UIDateSegmentsPresentation(localeIdentifier: identifier)
        let order: [UIDateSegments.Segment] =
            identifier == "en_US"
            ? [.month, .day, .year]
            : identifier == "ja_JP" ? [.year, .month, .day] : [.day, .month, .year]
        #expect(p.dateOrder == order)
        var m = model(p)
        m.prepare(width: 320)
        let g = try #require(m.geometry(in: Rect(0, 0, 320, 36)))
        let editors = m.nativeEditors(id: "date", in: Rect(0, 0, 320, 36))
        #expect(editors.map(\.segment) == order)
        #expect(zip(editors, editors.dropFirst()).allSatisfy { $0.frame.x < $1.frame.x })
        #expect(
            g.literals.map(\.text)
                == p.dateParts.compactMap {
                    if case .literal(let text) = $0 { return text }
                    return nil
                })
        _ = m.focus(order[0], at: 0)
        _ = m.key(.right, in: order[0], at: 0.1)
        #expect(m.focused == order[1])
        let text =
            identifier == "en_US"
            ? "11/08/2026" : identifier == "ja_JP" ? "2026/11/08" : "08.11.2026"
        _ = m.paste(text, at: 1)
        #expect(m.wall?.date?.id == "2026-11-08")
        _ = m.paste("12", at: 2)
        #expect(m.values[order[0]] == (order[0] == .year ? 2012 : 12))
        _ = m.paste("2024-02-29", at: 3)
        #expect(m.wall?.date?.id == "2024-02-29")
    }
    @Test(arguments: ["٠٨/١١/٢٠٢٦", "０８/１１/２０２６", "08/11/2026"])
    func decimalPasteNormalizesWithoutChangingCanonicalValues(text: String) {
        var m = model()
        _ = m.paste(text, at: 1)
        #expect(m.wall?.date?.id == "2026-11-08")
        #expect(UIDateSegments.parse("1/2½/2026", configuration: m.configuration) == nil)
        #expect(UIDateSegments.parse("Ⅻ/11/2026", configuration: m.configuration) == nil)
    }
    @Test func localizedBufferBackspaceNativeReconciliationAndComposition() {
        let p = UIDateSegmentsPresentation(localeIdentifier: "ar_EG")
        var m = model(p)
        _ = m.input("٠", in: .day, at: 1)
        #expect(m.values.day == nil && m.displayText(.day) == p.display("0"))
        _ = m.input("٨", in: .day, at: 2)
        #expect(m.values.day == 8 && m.focused == .month && m.displayText(.day) == p.display("08"))
        _ = m.reconcile("２０２６", in: .year, at: 3)
        #expect(m.values.year == 2026 && m.focused == .year)
        _ = m.key(.backspace, in: .year, at: 4)
        #expect(m.values.year == 202 && m.displayText(.year) == p.display("202"))
        let composing = m.reconcile("٢٠٢٥", in: .year, isComposing: true, at: 5)
        #expect(!composing.handled && m.values.year == 202)
        _ = m.reconcile("½", in: .year, at: 5)
        #expect(m.values.year == 202)
        _ = m.reconcile("٠", in: .month, at: 6)
        #expect(
            m.values.month == nil && m.displayText(.month) == p.display("0") && m.focused == .month)
        _ = m.reconcile("", in: .month, at: 7)
        #expect(m.displayText(.month).isEmpty)
    }
    @Test func numericDisplayFitsMeasuredEditorsAndDoesNotReprepareEveryFrame() throws {
        let p = UIDateSegmentsPresentation(
            order: .yearMonthDay, digits: Array("𝟎𝟏𝟐𝟑𝟒𝟓𝟔𝟕𝟖𝟗").map(String.init))
        var m = model(p)
        _ = m.paste("2026-11-08", at: 0)
        m.prepare(width: 85)
        let revision = m.layoutRevision
        m.prepare(width: 85)
        #expect(m.layoutRevision == revision)
        _ = m.focus(.day, at: 1)
        let g = try #require(m.geometry(in: Rect(0, 0, 85, 36)))
        let day = try #require(
            m.nativeEditors(id: "date", in: Rect(0, 0, 85, 36)).first { $0.segment == .day })
        #expect(day.text == "𝟎𝟖" && day.selection.length == 4)
        #expect(
            day.frame.x >= g.content.x - 0.001
                && day.frame.x + day.frame.width <= g.content.x + g.content.width + 0.001)
        for editor in m.nativeEditors(id: "date", in: Rect(0, 0, 85, 36)) {
            #expect(
                UIFeedbackText.width(editor.text, size: editor.fontSize) + 4 <= editor.frame.width
                    + 0.01)
        }
    }
    @Test func fieldWrappersKeepISOSerializationAndClockPresentation() {
        let p = UIDateSegmentsPresentation(localeIdentifier: "ar_EG"),
            date = UICalendarDate(year: 2026, month: 11, day: 8)!
        var field = UITypedDateField(seed: date, presentation: p)
        _ = field.edit(at: 1) { $0.paste("٠٨/١١/٢٠٢٦", at: 1) }
        #expect(field.serializedValue == "2026-11-08")
        var time = UITypedTimeField(value: "21:05", seed: date, presentation: p)
        time.setClock(hourCycle: 12, at: 1)
        #expect(time.segments.configuration.presentation == p && time.serializedValue == "21:05")
        _ = time.edit(at: 2) { $0.paste("٢:٣٠ PM", at: 2) }
        #expect(time.serializedValue == "14:30")
    }
    @Test func customLiteralNavigationUsesTheSamePresentationAsDrawing() throws {
        var m = model(.init(separator: "|"))
        _ = m.input("1", in: .day, at: 1)
        _ = m.input("|", in: .day, at: 2)
        #expect(m.focused == .month && m.values.day == 1)
        m.prepare(width: 300)
        let g = try #require(m.geometry(in: Rect(0, 0, 300, 36)))
        #expect(g.literals.map(\.text) == ["|", "|"])
    }
}
