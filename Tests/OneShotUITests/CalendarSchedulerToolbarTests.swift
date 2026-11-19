import Foundation
import CoreText
import Testing
import OneShotUI

struct CalendarSchedulerToolbarTests {
    @Test func todayLabelFitsItsActualDrawingRectWithoutCoveringNavigation() throws {
        let today = try #require(UICalendarDate(year: 2026, month: 11, day: 12))
        // Include native catalog body widths and the named root screenshot
        // widths. Both pointer densities use the same source-intrinsic label.
        for width in [326.0, 390, 1216, 1280] {
            for coarse in [false, true] {
                for view in UICalendarScheduler.View.allCases {
                    var model = UICalendarScheduler(defaultView: view, today: today)
                    model.go(view, at: 0)
                    let height = model.measure(
                        width: width, viewportWidth: width, viewportHeight: 1800, coarse: coarse)
                    model.prepare(
                        in: Rect(20, 30, width, height), viewport: Rect(0, 0, width + 40, 2000),
                        at: 0, reducedMotion: true, coarse: coarse)
                    let layout = try #require(model.layout),
                        button = try #require(layout.controls[.today]),
                        previous = try #require(layout.controls[.previous]),
                        next = try #require(layout.controls[.next])
                    var list = DrawingList<ControlAction>(width: width + 40, height: 2000)
                    model.draw(into: &list)
                    let labels = list.commands.compactMap { command -> (Rect, Double, Bool)? in
                        if case .centerText(let rect, "Today", let size, _, let mono) = command {
                            return (rect, size, mono)
                        }
                        return nil
                    }
                    #expect(labels.count == 1)
                    let label = try #require(labels.first)
                    let line = CTLineCreateWithAttributedString(
                        TextTypography.attributed(
                            [StyledTextRun("Today", .text)], size: label.1, mono: label.2))
                    let required = ceil(CTLineGetTypographicBounds(line, nil, nil, nil))
                    #expect(label.0.width >= required)
                    #expect(button.contains(label.0, tolerance: 0.000001))
                    #expect(previous.x >= button.x + button.width + 8)
                    #expect(next.x >= previous.x + previous.width)
                    #expect(layout.toolbar.contains(button, tolerance: 0.000001))
                    let hit = try #require(list.hits.first { $0.value == model.id(for: .today) })
                    #expect(hit.rect == button && hit.accessibilityLabel == "Today")
                }
            }
        }
    }
}
