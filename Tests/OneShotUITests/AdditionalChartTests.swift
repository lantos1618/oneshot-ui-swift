import Foundation
import OneShotUI
import Testing

struct AdditionalChartTests {
    @Test func scatterFiltersInvalidPointsAndKeepsDrawAndKeyboardOrdersDistinct() {
        let data = [
            UIPlotPoint("a", "A", x: 9, y: 2), UIPlotPoint("b", "B", x: 1, y: 4), UIPlotPoint("c", "C", x: 1, y: 3),
            UIPlotPoint("bad", "Invalid", x: .nan, y: 0),
        ]
        let valid = UIBubbleChart.points(data)
        #expect(valid.map(\.id) == ["a", "b", "c"])
        #expect(UIBubbleChart.order(valid) == [2, 1, 0])
        #expect(UIBubbleChart.points(data, maximum: 2).map(\.id) == ["a", "c"])
        #expect(UIBubbleChart.points(data, maximum: 1).count == 3)
        #expect(UIPlotDomain([0, 87]).ticks == [0, 20, 40, 60, 80, 100])
        let domain = UIPlotDomain([5, 5])
        #expect(domain.lower < 5 && domain.upper > 5 && domain.ticks.count < 12)
    }
    @Test func pointerSelectionChoosesTheNearestBubbleEdge() {
        let data = [UIPlotPoint("a", "A", x: 1, y: 5, radius: 10), UIPlotPoint("b", "B", x: 9, y: 5, radius: 4)]
        let marks = UIBubbleChart.marks(data, in: Rect(0, 0, 300, 142))
        #expect(UIBubbleChart.nearest(x: marks[0].x + 14, y: marks[0].y, marks: marks) == 0)
        #expect(UIBubbleChart.nearest(x: -100, y: -100, marks: marks) == nil)
        #expect(UIBubbleChart.describe(data[0]).contains("size 10"))
    }
    @Test func bubbleHitTargetsSitOnTheDrawnTicks() {
        let rect = Rect(10, 20, 300, 142)
        let data = [UIPlotPoint("a", "A", x: 0, y: 0), UIPlotPoint("b", "B", x: 10, y: 10)]
        var list = DrawingList<ControlAction>(width: 320, height: 170)
        UIBubbleChart.draw(data, id: "bubbles", in: rect, into: &list)
        let rows = list.commands.compactMap {
            if case .line(_, let y, _, _, _, _) = $0 { return y }
            return nil
        }
        let columns = list.commands.compactMap {
            if case .centerText(let box, _, _, _, _) = $0 { return box.x + box.width / 2 }
            return nil
        }
        for (i, mark) in UIBubbleChart.marks(data, in: rect).enumerated() {
            #expect(rows.contains { abs($0 - mark.y) < 1e-9 } && columns.contains { abs($0 - mark.x) < 1e-9 })
            let hit = list.hits.first(where: { $0.value == "bubbles.\(i)" })!.rect
            #expect(rect.contains(mark.x, mark.y) && hit.contains(mark.x, mark.y))
        }
    }
    @Test func calendarScrollLimitLandsTheLastWeekOnTheGridEdge() {
        let calendar = Calendar(identifier: .gregorian)
        let end = calendar.date(from: DateComponents(year: 2026, month: 11, day: 3))!
        let model = UICalendarHeatmap(values: [:], weeks: 52, end: end, calendar: calendar)
        let rect = Rect(10, 20, 300, 160)
        var list = DrawingList<ControlAction>(width: 320, height: 200)
        model.draw(id: "heat", in: rect, into: &list)
        let cell = model.cellSize(width: rect.width)
        let last = model.days.indices.filter { model.days[$0].column == 51 }
        for i in last {
            let hit = list.hits.first(where: { $0.value == "heat.\(i)" })!.rect
            #expect(abs(hit.x + hit.width - (rect.x + rect.width)) < 1e-9 && abs(hit.width - cell) < 1e-9)
        }
        #expect(model.maximumScroll(width: rect.width) > 0)
    }
    @Test func rankedBarsKeepZeroValuesFiniteAndMirrorTheirWipe() {
        #expect(UIBarList.fractions([.init("a", "Zero", 0), .init("b", "Bad", .infinity)]) == [0, 0])
        #expect(UIBarListItem("negative", "Change", -5).value == -5)
        #expect(UIBarList.fractions([.init("negative", "Change", -5), .init("positive", "Gain", 10)]) == [0, 1])
        var left = DrawingList<ControlAction>(width: 300, height: 142)
        var right = left
        let data = [UIBarListItem("a", "Page", 50), .init("b", "Docs", 100)]
        UIBarList.draw(data, id: "bars", in: Rect(0, 0, 300, 142), into: &left)
        UIBarList.draw(data, id: "bars", in: Rect(0, 0, 300, 142), rightToLeft: true, into: &right)
        func firstBar(_ list: DrawingList<ControlAction>) -> Rect? {
            list.commands.compactMap {
                if case .rounded(let box, _, let ink) = $0, ink.role == .accent { return box }
                return nil
            }.first
        }
        #expect(firstBar(left)?.x == 0 && firstBar(right)?.x == 150)
        #expect(left.hits.filter { $0.accessibility.hidden != true }.count == 1)
    }
    @Test func calendarUsesCalendarDaysAcrossDaylightSavingAndLocaleWeekStarts() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.firstWeekday = 2
        let end = calendar.date(from: DateComponents(year: 2026, month: 11, day: 3))!
        let model = UICalendarHeatmap(values: ["2026-11-01": 7], weeks: 2, end: end, calendar: calendar)
        #expect(model.days.count == 14 && Set(model.days.map(\.key)).count == 14)
        #expect(model.days.first?.key == "2026-10-26")
        #expect(model.days.first { $0.key == "2026-11-01" }?.count == 7)
        #expect(
            UICalendarHeatmap.level(4, maximum: 10) == 1 && UICalendarHeatmap.level(7, maximum: 10) == 2
                && UICalendarHeatmap.level(8, maximum: 10) == 3)
    }
    @Test func chartGridKeysStayInTheRowAndBeginAtTheRequestedStart() {
        #expect(UIChartNavigation.index(nil, count: 182, columns: 26, key: .next, start: 25) == 25)
        #expect(UIChartNavigation.index(25, count: 182, columns: 26, key: .next) == 25)
        #expect(UIChartNavigation.index(26, count: 182, columns: 26, key: .previous) == 26)
        #expect(UIChartNavigation.index(3, count: 182, columns: 26, key: .up) == 3)
        #expect(UIChartNavigation.index(25, count: 182, columns: 26, key: .down) == 51)
    }
}
