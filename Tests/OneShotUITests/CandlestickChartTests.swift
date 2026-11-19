import Foundation
import Testing
import OneShotUI

struct CandlestickChartTests {
    let locale = Locale(identifier: "en_US")
    @Test func exampleMatchesFrozenSeedAndUTCDays() throws {
        let data = UICandlestickChart.example, first = try #require(data.first),
            last = try #require(data.last)
        #expect(data.count == 22 && data.allSatisfy(\.isValid))
        #expect(first.open == 100)
        #expect(abs(first.close - 99.16652949245542) < 0.000000001)
        #expect(abs(first.high - 100.65145318930041) < 0.000000001)
        #expect(abs(first.low - 96.3664523319616) < 0.000000001)
        #expect(abs(last.close - 112.18305469821675) < 0.000000001)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        #expect(
            utc.component(.month, from: first.date) == 10
                && utc.component(.day, from: first.date) == 1)
        #expect(
            utc.component(.day, from: last.date) == 22
                && last.date.timeIntervalSince(first.date) == 21 * 86_400)
        #expect(zip(data, data.dropFirst()).allSatisfy { $0.close == $1.open })
    }
    @Test func domainIncludesWicksExcludesForcedZeroAndKeepsPriceAxisOnRight() {
        let data = UICandlestickChart.example
        for width in [294.0, 444.0] {
            let bounds = Rect(10, 20, width, 242),
                layout = UICandlestickChart.layout(data, in: bounds, locale: locale)
            #expect(layout.domain.lower == 95 && layout.domain.upper == 115)
            #expect(
                layout.plot.x == 18 && layout.plot.x + layout.plot.width < bounds.x + bounds.width)
            #expect(
                layout.marks.allSatisfy {
                    bounds.contains($0.hitRect) && bounds.contains($0.body) && $0.highY <= $0.openY
                        && $0.lowY >= $0.closeY
                })
            #expect(layout.marks.allSatisfy { $0.wickHighY == $0.highY && $0.wickLowY == $0.lowY })
            #expect(layout.marks[1].centerX > layout.marks[0].centerX)
            let arabic = UICandlestickChart.layout(
                data, in: bounds, locale: Locale(identifier: "ar"))
            #expect(arabic.marks[1].centerX > arabic.marks[0].centerX)
        }
    }
    @Test func fallingRisingAndDojiGeometryUsesOpenCloseWhileWicksKeepExtremes() throws {
        let date = Date(timeIntervalSince1970: 0),
            data = [
                UICandle(date: date, open: 100, close: 104, high: 108, low: 98),
                .init(date: date, open: 104, close: 100, high: 106, low: 96),
                .init(date: date, open: 102, close: 102, high: 105, low: 99),
            ]
        let layout = UICandlestickChart.layout(data, in: Rect(0, 0, 294, 242), locale: locale),
            up = layout.marks[0], down = layout.marks[1], doji = layout.marks[2]
        #expect(up.body.y == up.closeY && down.body.y == down.openY)
        #expect(
            up.color.role == .success && down.color.role == .danger && doji.color.role == .success)
        #expect(doji.body.height == 1 && doji.highY < doji.body.y && doji.lowY > doji.body.y)
        #expect(abs(up.body.height - abs(up.openY - up.closeY)) < 0.000001)
        let hidden = UICandlestickChart.layout(
            data, in: Rect(0, 0, 294, 242), reveal: 0, locale: locale)
        #expect(
            hidden.marks.allSatisfy {
                $0.body.height == 0 && $0.wickLowY == $0.closeY && $0.wickHighY == $0.closeY
            })
    }
    @Test func invalidRowsNeverBecomeZeroPricesAndKeepOriginalSelectionIndices() {
        let date = Date(timeIntervalSince1970: 0),
            data = [
                UICandle(date: date, open: 100, close: 102, high: 104, low: 99),
                .init(date: date, open: .nan, close: 0, high: 0, low: 0),
                .init(date: date, open: 101, close: 103, high: 102, low: 99),
                .init(date: date, open: 104, close: 102, high: 105, low: 100),
            ]
        let layout = UICandlestickChart.layout(data, in: Rect(0, 0, 294, 242), locale: locale)
        #expect(layout.count == 4 && layout.marks.map(\.index) == [0, 3])
        #expect(layout.domain.lower > 0)
        #expect(UICandlestickChart.navigate(0, in: data, key: .next) == 3)
        #expect(UICandlestickChart.navigate(3, in: data, key: .previous) == 0)
        let slot = layout.plot.width / 4, y = layout.plot.y + 20
        #expect(
            UICandlestickChart.index(atX: layout.plot.x + 1.5 * slot, y: y, layout: layout) == nil)
        #expect(
            UICandlestickChart.index(atX: layout.plot.x + 3.5 * slot, y: y, layout: layout) == 3)
        #expect(UICandlestickChart.summary(data, locale: locale).contains("2 invalid rows omitted"))
    }
    @Test func flatAndNegativePriceDomainsStayFiniteWithoutAddingAZeroBaseline() {
        let date = Date(timeIntervalSince1970: 0), bounds = Rect(0, 0, 294, 242)
        let flat = UICandlestickChart.layout(
            [.init(date: date, open: 100, close: 100, high: 100, low: 100)], in: bounds,
            locale: locale)
        #expect(flat.domain.lower < 100 && flat.domain.upper > 100 && flat.domain.lower > 0)
        #expect(flat.marks[0].body.height == 1 && bounds.contains(flat.marks[0].body))
        let negative = UICandlestickChart.layout(
            [.init(date: date, open: -100, close: -98, high: -95, low: -104)], in: bounds,
            locale: locale)
        #expect(negative.domain.upper < 0 && negative.domain.lower <= -104)
        #expect(negative.marks[0].highY.isFinite && negative.marks[0].lowY.isFinite)
    }
    @Test func oneAccessibleGroupAnnouncesOHLCAndPointerBandsStayInsideCard() {
        let data = UICandlestickChart.example, bounds = Rect(20, 30, 294, 242)
        var list = DrawingList<ControlAction>(width: 340, height: 300)
        UICandlestickChart.draw(
            data, id: "candles", in: bounds, selectedIndex: 0, focused: true, locale: locale,
            into: &list)
        #expect(list.hits.filter { $0.accessibilityHidden != true }.count == 1)
        #expect(list.hits.first?.accessibilityRole == .group)
        #expect(
            list.hits.first?.accessibilityLabel?.contains("O 100.0, C 99.2, H 100.7, L 96.4")
                == true)
        #expect(list.hits.filter { $0.accessibilityHidden == true }.count == 22)
        #expect(list.hits.allSatisfy { bounds.contains($0.rect) })
        #expect(UICandlestickChart.summary(data, index: 999, locale: locale).contains("22 candles"))
        #expect(UICandlestickChart.summary([], locale: locale).contains("No valid"))
        let english = UICandlestickChart.summary(data, index: 0, locale: locale),
            german = UICandlestickChart.summary(data, index: 0, locale: Locale(identifier: "de_DE"))
        #expect(english.contains("100.0") && german.contains("100,0"))
    }
}
