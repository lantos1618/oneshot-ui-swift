import Foundation
import Testing
import OneShotUI

struct PolarAreaChartTests {
    @Test func equalAnglesAndLinearRadiiMatchTheFrozenSourceRatherThanAreaScaling() {
        let data = UIPolarAreaChart.example,
            layout = UIPolarAreaChart.layout(data, in: Rect(0, 0, 444, 242))
        #expect(data.map(\.value) == [42, 30, 18, 24, 12])
        #expect(layout.marks.count == 5)
        for mark in layout.marks {
            #expect(abs(mark.end - mark.start - 2 * Double.pi / 5) < 0.000000001)
            #expect(abs(mark.radius / layout.radius - data[mark.index].value / 42) < 0.000000001)
        }
        #expect(UIPolarAreaChart.summary(data).contains("Total 126"))
        #expect(
            UIPolarAreaChart.summary(data, selectedIndex: 0)
                == "Email, 42, 33 percent of total 126.")
    }
    @Test func pointerHitsOnlyPaintedWedgesOrActualLegendRows() {
        let data = UIPolarAreaChart.example, rect = Rect(10, 20, 294, 242),
            layout = UIPolarAreaChart.layout(data, in: rect)
        for mark in layout.marks {
            let angle = (mark.start + mark.end) / 2, r = mark.radius * 0.8
            #expect(
                UIPolarAreaChart.index(
                    atX: layout.center.x + cos(angle) * r, y: layout.center.y + sin(angle) * r,
                    data: data, in: rect) == mark.index)
            let outside = mark.radius + 2
            #expect(
                UIPolarAreaChart.index(
                    atX: layout.center.x + cos(angle) * outside,
                    y: layout.center.y + sin(angle) * outside, data: data, in: rect) == nil)
        }
        for row in layout.legend {
            #expect(
                UIPolarAreaChart.index(
                    atX: row.rect.x + row.rect.width / 2, y: row.rect.y + 15, data: data, in: rect)
                    == row.index)
        }
        #expect(
            UIPolarAreaChart.index(atX: layout.center.x, y: layout.center.y, data: data, in: rect)
                == nil)
        #expect(UIPolarAreaChart.index(atX: -100, y: 20, data: data, in: rect) == nil)
    }
    @Test func selectedSliceGetsSourceFourPointExpansionAndRevealIsRadial() {
        let data = UIPolarAreaChart.example, rect = Rect(0, 0, 444, 242),
            base = UIPolarAreaChart.layout(data, in: rect),
            selected = UIPolarAreaChart.layout(data, in: rect, selectedIndex: 2)
        #expect(abs(selected.marks[2].radius - base.marks[2].radius - 4) < 0.000000001)
        let hidden = UIPolarAreaChart.layout(data, in: rect, reveal: 0),
            half = UIPolarAreaChart.layout(data, in: rect, selectedIndex: 2, reveal: 0.5)
        #expect(hidden.marks.allSatisfy { $0.radius == 0 })
        #expect(abs(half.marks[2].radius - selected.marks[2].radius / 2) < 0.000000001)
        #expect(
            UIPolarAreaChart.index(
                atX: base.center.x + 2, y: base.center.y, data: data, in: rect, reveal: 0) == nil)
    }
    @Test func zeroSignedAndInvalidValuesStayZeroWithoutBreakingIndices() {
        let data: [UIChartSlice] = [
            .init("Zero", 0, color: .accent), .init("Negative", -4, color: .muted),
            .init("Invalid", .nan, color: .line), .init("Value", 4, color: .success),
        ]
        let layout = UIPolarAreaChart.layout(data, in: Rect(0, 0, 294, 242))
        #expect(data.map(\.value) == [0, 0, 0, 4])
        #expect(layout.marks.map(\.index) == [0, 1, 2, 3])
        #expect(layout.marks.prefix(3).allSatisfy { $0.radius == 0 })
        #expect(UIPolarAreaChart.summary(data, selectedIndex: 3).contains("100 percent"))
        #expect(UIPolarAreaChart.layout([], in: Rect(0, 0, 294, 242)).marks.isEmpty)
        #expect(UIPolarAreaChart.summary([]) == "Polar area chart. No data.")
    }
    @Test func drawingHasOneAccessibleGroupHiddenThirtyPointLegendRowsAndBoundedWedges() {
        let data = UIPolarAreaChart.example
        for width in [294.0, 444.0] {
            let rect = Rect(10, 20, width, 242)
            var list = DrawingList<ControlAction>(width: width + 20, height: 282)
            UIPolarAreaChart.draw(
                data, id: "polar", in: rect, selectedIndex: 0, focused: true, into: &list)
            #expect(
                list.hits.count == 6
                    && list.hits.filter { $0.accessibilityHidden != true }.count == 1)
            #expect(list.hits.first?.accessibilityRole == .group)
            #expect(
                list.hits.dropFirst().allSatisfy { $0.rect.height == 30 && rect.contains($0.rect) })
            #expect(
                list.commands.allSatisfy { command in
                    switch command {
                    case .triangle(let x, let y, let a, let b, let u, let v, _):
                        return rect.contains(x, y) && rect.contains(a, b) && rect.contains(u, v)
                    case .rounded(let box, _, _), .roundedStroke(let box, _, _, _),
                        .arc(let box, _, _, _, _), .text(let box, _, _, _, _),
                        .rightText(let box, _, _, _, _), .centerText(let box, _, _, _, _):
                        return rect.contains(box)
                    case .line(let x, let y, let a, let b, _, _):
                        return rect.contains(x, y) && rect.contains(a, b)
                    default: return true
                    }
                })
            #expect(
                list.commands.filter {
                    if case .clip = $0 { return true }
                    return false
                }.count
                    == list.commands.filter {
                        if case .unclip = $0 { return true }
                        return false
                    }.count)
        }
    }
}
