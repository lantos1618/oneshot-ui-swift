import Foundation
import Testing
import OneShotUI

struct CalendarSchedulerTests {
    private let today = UICalendarDate(year: 2026, month: 11, day: 12)!
    private func ready(
        _ view: UICalendarScheduler.View = .day, width: Double = 900,
        events: [UICalendarScheduler.Event] = []
    ) -> UICalendarScheduler {
        var model = UICalendarScheduler(defaultEvents: events, defaultView: view, today: today)
        model.go(view, at: 0)
        let height = model.measure(width: width, viewportHeight: 800)
        model.prepare(
            in: Rect(0, 0, width, height), viewport: Rect(0, 0, width, 1200), at: 0,
            reducedMotion: true)
        _ = model.takeEffects()
        return model
    }
    @Test func narrowDefaultAndExplicitChoiceFollowSourceRules() {
        var model = UICalendarScheduler(today: today)
        let narrow = model.measure(width: 350, viewportHeight: 800)
        #expect(
            narrow > 0 && model.view == .threeDay
                && model.gridDays == [today, today.addingDays(1)!, today.addingDays(2)!])
        _ = model.measure(width: 980, viewportHeight: 800)
        #expect(model.view == .threeDay && !model.availableViews.contains(.threeDay))
        model.go(.week, at: 1)
        _ = model.measure(width: 350, viewportHeight: 800)
        #expect(
            model.view == .week && model.gridDays.first?.weekdayMonday == 0
                && model.gridDays.count == 7)
    }
    @Test func allNavigationUsesCivilDaysAndMonthPagingResetsToFirst() {
        var model = ready(.day)
        for (view, amount) in [(UICalendarScheduler.View.day, 1), (.threeDay, 3), (.week, 7)] {
            model.go(view, date: today, at: 1)
            model.shift(1, at: 1)
            #expect(model.current == today.addingDays(amount))
            model.shift(-1, at: 1)
            #expect(model.current == today)
        }
        model.go(.month, date: UICalendarDate(year: 2024, month: 1, day: 31)!, at: 1)
        model.shift(1, at: 1)
        #expect(model.current == UICalendarDate(year: 2024, month: 2, day: 1))
        model.go(.year, date: today, at: 1)
        model.shift(1, at: 1)
        #expect(model.current == UICalendarDate(year: 2027, month: 1, day: 1))
        let returned = model.activate(.today, at: 1)
        #expect(returned && model.current == today && model.view == .year)
    }
    @Test func viewSegmentHomeEndAndMonthChipKeyboardZoomMatchSource() {
        let event = UICalendarScheduler.Event(
            id: "chip", date: today, start: 9, duration: 1, title: "Event")
        var model = ready(.month, events: [event])
        let end = model.key(.end, focused: .view(.month), at: 1)
        #expect(end && model.view == .year)
        let home = model.key(.home, focused: .view(.year), at: 1)
        #expect(home && model.view == .day)
        model.go(.month, at: 1)
        let chip = model.key(.enter, focused: .event("chip"), at: 1)
        #expect(chip && model.view == .day && model.current == today && model.picked == nil)
    }
    @Test func customCreationMetadataCannotOverrideCivilDayOrDraggedTimes() throws {
        var model = ready()
        model.newEvent = { draft in
            .init(
                id: "custom", date: draft.date.addingDays(10)!, start: 0, duration: 20,
                title: "Custom title", color: .success, attendees: ["Bea Kim"])
        }
        let column = try #require(model.layout?.columns.first), x = column.x + 20,
            y = column.y + (10.1 - model.startHour) * model.hourHeight
        let down = model.pointerDown(.grid(today), x: x, y: y, at: 1)
        let moved = model.pointerMove(x: x, y: y + 22, at: 1.1)
        model.pointerUp(x: x, y: y + 22, at: 1.2)
        #expect(down && moved && model.events[0].id == "custom" && model.events[0].date == today)
        #expect(
            model.events[0].start == 10 && model.events[0].duration == 0.5
                && model.events[0].title == "Custom title"
                && model.events[0].attendees == ["Bea Kim"])
    }
    @Test func localDayAdapterAndWallClockMovementDoNotShiftAcrossDST() throws {
        let zone = try #require(TimeZone(identifier: "America/New_York"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let
            before = try #require(
                calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 12))),
            after = try #require(
                calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12)))
        #expect(after.timeIntervalSince(before) == 23 * 3600)
        let civil = try #require(UICalendarScheduler.localDay(of: before, timeZone: zone))
        let event = UICalendarScheduler.Event(
            id: "dst", date: civil, start: 9.5, duration: 1, title: "Wall time")
        var model = UICalendarScheduler(defaultEvents: [event], defaultView: .day, today: civil)
        let handled = model.key(.right, focused: .event("dst"), at: 1)
        #expect(
            handled && model.events[0].date == civil.addingDays(1) && model.events[0].start == 9.5
                && model.events[0].duration == 1)
        #expect(UICalendarScheduler.localDay(of: after, timeZone: zone) == model.events[0].date)
        #expect(UICalendarScheduler.clock(9.5) == "09:30")
    }
    @Test func keyboardSnapsMovesResizesAndRefocusesWithoutPagingTwice() {
        let event = UICalendarScheduler.Event(
            id: "e", date: today, start: 9, duration: 1, title: "Work")
        var model = ready(.day, events: [event])
        let moved = model.key(.down, focused: .event("e"), at: 1)
        let resized = model.key(.up, focused: .event("e"), shift: true, at: 1)
        #expect(
            moved && resized && model.events[0].start == 9.25 && model.events[0].duration == 0.75)
        let across = model.key(.right, focused: .event("e"), at: 1)
        #expect(
            across && model.current == today.addingDays(1) && model.events[0].date == model.current)
        let effects = model.takeEffects()
        #expect(effects.contains(.focus(.event("e"))))
        #expect(
            effects.contains {
                if case .announcement(let text) = $0 { return text.contains("09:15") }
                return false
            })
        let composing = model.key(.left, focused: .event("e"), isComposing: true, at: 1)
        let command = model.key(.left, focused: .event("e"), modifiers: [.command], at: 1)
        #expect(!composing && !command)
    }
    @Test func overlapLayoutPreservesFullColumnLayersInsteadOfInventedPacking() throws {
        let a = UICalendarScheduler.Event(id: "a", date: today, start: 9, duration: 2, title: "A"),
            b = UICalendarScheduler.Event(id: "b", date: today, start: 9.5, duration: 1, title: "B")
        let model = ready(.day, events: [a, b]), layout = try #require(model.layout)
        let first = try #require(layout.eventFrames.first { $0.event.id == "a" }),
            second = try #require(layout.eventFrames.first { $0.event.id == "b" })
        #expect(first.rect.x == second.rect.x && first.rect.width == second.rect.width)
        #expect(
            first.layer == 0 && second.layer == 1 && first.overlaps == 2 && second.overlaps == 2)
    }
    @Test func selectedOverlapPaintPriorityKeepsChronologicalAccessibilityOrder() throws {
        let a = UICalendarScheduler.Event(id: "a", date: today, start: 9, duration: 2, title: "A"),
            b = UICalendarScheduler.Event(id: "b", date: today, start: 9.5, duration: 1, title: "B")
        var model = ready(.day, events: [a, b])
        let selected = model.activate(.event("a"), at: 1),
            height = model.measure(width: 900, viewportHeight: 1200)
        model.prepare(
            in: Rect(0, 0, 900, height), viewport: Rect(0, 0, 900, 1200), at: 1, reducedMotion: true
        )
        var list = DrawingList<ControlAction>(width: 900, height: 1200)
        model.draw(into: &list)
        let chronological = list.hits.filter {
            $0.value.hasPrefix("scheduler.event.") && $0.accessibilityHidden != true
        }
        let pointer = list.hits.filter {
            $0.value.hasPrefix("scheduler.event.") && $0.accessibilityHidden == true
        }
        #expect(
            selected && chronological.map(\.value) == ["scheduler.event.a", "scheduler.event.b"])
        #expect(pointer.map(\.value) == ["scheduler.event.b", "scheduler.event.a"])
        #expect(
            chronological[0].accessibilityPressed == true
                && chronological[0].accessibilityChecked == nil)
    }
    @Test func mouseCreationAndSourceTitleEditorCommitAndEscapeAreRealMutations() throws {
        var model = ready(), layout = try #require(model.layout), column = layout.columns[0]
        let x = column.x + 20, y = column.y + (9.1 - model.startHour) * model.hourHeight
        let began = model.pointerDown(.grid(today), x: x, y: y, at: 1)
        let moved = model.pointerMove(
            x: x, y: column.y + (10.02 - model.startHour) * model.hourHeight, at: 1.1)
        model.pointerUp(x: x, y: column.y + (10.02 - model.startHour) * model.hourHeight, at: 1.2)
        #expect(
            began && moved && model.events.count == 1 && model.events[0].start == 9
                && model.events[0].duration == 1)
        let editor = try #require(model.editor)
        #expect(editor.text.isEmpty && editor.id == model.events[0].id)
        let input = model.editTitle("  Research review  ", at: 1.2)
        let resumed = model.begin(eventID: editor.id, at: 1.2)
        #expect(resumed && model.editor?.text == "  Research review  ")
        model.commit(at: 1.2)
        #expect(input && model.events[0].title == "Research review" && model.editor == nil)
        let existing = model.begin(eventID: model.events[0].id, at: 1.2)
        #expect(!existing)
        model.prepare(
            in: layout.bounds, viewport: Rect(0, 0, 900, 1200), at: 2, reducedMotion: true)
        layout = try #require(model.layout)
        let blankY = layout.columns[0].y + (12 - model.startHour) * model.hourHeight
        let second = model.pointerDown(.grid(today), x: x, y: blankY, at: 2)
        model.pointerUp(x: x, y: blankY, at: 2)
        #expect(second && model.events.count == 2)
        model.cancel(at: 2)
        #expect(model.events.count == 1 && model.events[0].id == editor.id)
    }
    @Test func touchHoldSlopCaptureAndOwnerCancellationFollowSourceThresholds() throws {
        var model = ready(), layout = try #require(model.layout)
        let x = layout.columns[0].x + 20, y = layout.columns[0].y + 60
        let pending = model.pointerDown(.grid(today), x: x, y: y, pointer: .touch, at: 1)
        #expect(pending && model.hasPendingHold && !model.isDragging && model.nextDeadline == 1.38)
        let scroll = model.pointerMove(x: x + 9, y: y, at: 1.1)
        #expect(!scroll && !model.hasPendingHold && !model.isDragging && model.events.isEmpty)
        let held = model.pointerDown(.grid(today), x: x, y: y, pointer: .touch, at: 2)
        model.advance(at: 2.38, visible: true, reducedMotion: true)
        #expect(held && model.isDragging)
        let effects = model.takeEffects()
        #expect(effects.contains(.capturePointer(true)) && effects.contains(.haptic))
        model.advance(at: 3, visible: false, reducedMotion: true)
        let suspended = model.takeEffects()
        #expect(
            !model.isDragging && model.events.isEmpty && suspended.contains(.capturePointer(false)))
        #expect(model.nextDeadline == nil && !model.isAnimating)
    }
    @Test func touchTapSelectsAndSelectedEventDragsImmediately() throws {
        let event = UICalendarScheduler.Event(
            id: "e", date: today, start: 9, duration: 1, title: "Work")
        var model = ready(.day, width: 350, events: [event])
        let box = try #require(model.layout?.eventFrames.first?.rect), x = box.x + 10,
            y = box.y + 10
        let tap = model.pointerDown(.event("e"), x: x, y: y, pointer: .touch, at: 1)
        model.pointerUp(x: x, y: y, at: 1.1)
        #expect(tap && model.picked == "e")
        let grabbed = model.pointerDown(.event("e"), x: x, y: y, pointer: .touch, at: 2)
        #expect(grabbed && model.isDragging && !model.hasPendingHold)
        let move = model.pointerMove(x: x, y: y + 11, at: 2.1)
        model.pointerUp(x: x, y: y + 11, at: 2.2)
        #expect(move && model.events[0].start == 9.25)
    }
    @Test func resizeAndMonthChipDragPreserveOtherEventFields() throws {
        let event = UICalendarScheduler.Event(
            id: "e", date: today, start: 9, duration: 1, title: "Work", color: .success,
            attendees: ["Alex Lee"])
        var model = ready(.day, events: [event])
        let rect = try #require(model.layout?.eventFrames.first?.rect), x = rect.x + 10,
            y = rect.y + rect.height - 3
        let resize = model.pointerDown(.resize("e"), x: x, y: y, at: 1)
        let resized = model.pointerMove(x: x, y: y + 22, at: 1.1)
        model.pointerUp(x: x, y: y + 22, at: 1.2)
        #expect(
            resize && resized && model.events[0].duration == 1.5
                && model.events[0].attendees == event.attendees)
        model.go(.month, at: 2)
        let height = model.measure(width: 900, viewportHeight: 800)
        model.prepare(
            in: Rect(0, 0, 900, height), viewport: Rect(0, 0, 900, 1200), at: 2, reducedMotion: true
        )
        let chip = try #require(model.layout?.eventFrames.first { $0.event.id == "e" }),
            destination = try #require(model.layout?.cells.first { $0.date == today.addingDays(1) })
        let start = model.pointerDown(.chip("e"), x: chip.rect.x + 8, y: chip.rect.y + 8, at: 3)
        let moved = model.pointerMove(
            x: destination.rect.x + 20, y: destination.rect.y + 20, at: 3.1)
        model.pointerUp(x: destination.rect.x + 20, y: destination.rect.y + 20, at: 3.2)
        #expect(
            start && moved && model.events[0].date == today.addingDays(1)
                && model.events[0].duration == 1.5 && model.events[0].color == event.color)
        let effects = model.takeEffects()
        #expect(
            effects.contains {
                if case .toast(let title, _) = $0 { return title == "Event moved" }
                return false
            })
    }
    @Test func controlledValuesEmitChangesAndWaitForAuthoritativeSynchronization() {
        let event = UICalendarScheduler.Event(
            id: "e", date: today, start: 9, duration: 1, title: "Controlled")
        var model = UICalendarScheduler(events: [event], today: today)
        let changed = model.key(.down, focused: .event("e"), at: 1)
        #expect(changed && model.events == [event] && model.controlled)
        let effects = model.takeEffects(),
            proposal = effects.compactMap { effect -> [UICalendarScheduler.Event]? in
                if case .change(let value) = effect { return value }
                return nil
            }.last
        #expect(proposal?.first?.start == 9.25)
        if let proposal { model.synchronize(events: proposal, at: 1) }
        #expect(model.events[0].start == 9.25)
    }
    @Test func monthAndYearZoomAndLeapDayLayoutRemainCivil() throws {
        var model = ready(.month, width: 350)
        let month = try #require(model.layout)
        #expect(month.cells.count == 42 && month.eventFrames.isEmpty)
        let opened = model.activate(.day(today.addingDays(1)!), at: 1)
        #expect(opened && model.view == .day && model.current == today.addingDays(1))
        model.go(.year, date: UICalendarDate(year: 2024, month: 2, day: 1)!, at: 2)
        let height = model.measure(width: 900, viewportWidth: 1280, viewportHeight: 800)
        model.prepare(
            in: Rect(0, 0, 900, height), viewport: Rect(0, 0, 1280, 1400), at: 2,
            reducedMotion: true)
        let year = try #require(model.layout)
        #expect(
            year.cells.count == 366
                && year.cells.contains { $0.date == UICalendarDate(year: 2024, month: 2, day: 29) })
        #expect(
            year.controls.keys.filter {
                if case .month = $0 { return true }
                return false
            }.count == 12)
        let zoom = model.activate(.month(UICalendarDate(year: 2024, month: 5, day: 1)!), at: 2)
        #expect(zoom && model.view == .month && model.current.month == 5)
    }
    @Test func weekSwipeAndVerticalScrollingReturnExactRemaindersAtEdges() throws {
        var model = ready(.week, width: 350)
        let layout = try #require(model.layout)
        #expect(layout.contentWidth >= 44 + 7 * 92 && layout.maximumHorizontal > 0)
        let end = model.scrollResult(by: 10000, horizontal: 10000, at: 1)
        #expect(
            end.consumedVertical + end.remainderVertical == 10000
                && end.consumedHorizontal + end.remainderHorizontal == 10000)
        #expect(end.remainderVertical > 0 && end.remainderHorizontal > 0)
        let bottom = model.scrollResult(by: 12, horizontal: 12, at: 1)
        #expect(
            bottom.consumedVertical == 0 && bottom.remainderVertical == 12
                && bottom.remainderHorizontal == 12)
        let top = model.scrollResult(by: -10000, horizontal: -10000, at: 1)
        #expect(
            top.consumedVertical + top.remainderVertical == -10000 && model.vertical == 0
                && model.horizontal == 0)
        let moved = model.scrollResult(by: 0, horizontal: 50, at: 1)
        model.finishHorizontalSwipe(at: 1)
        #expect(moved.handled && model.horizontal == 92)
    }
    @Test func injectedMinuteClockRequestsFreshValueAndSuspendsWhileHidden() throws {
        let utc = try #require(TimeZone(secondsFromGMT: 0)),
            date = Date(timeIntervalSince1970: 1794481200)
        var model = ready()
        model.setNow(date, timeZone: utc, at: 1)
        #expect(model.nextDeadline == 61)
        model.advance(at: 61, visible: true, reducedMotion: true)
        let clock = model.takeEffects()
        #expect(clock.contains(.requestClock) && model.nextDeadline == nil)
        model.setNow(date, timeZone: utc, at: 61)
        model.advance(at: 62, visible: false, reducedMotion: true)
        #expect(model.nextDeadline == nil)
        model.advance(at: 100, visible: true, reducedMotion: true)
        let returned = model.takeEffects()
        #expect(returned.contains(.requestClock))
    }
    @Test func invalidInputIsRejectedBeforeStateAndNativeEditorPaintCanBeSuppressed() throws {
        var model = ready(), layout = try #require(model.layout)
        let x = layout.columns[0].x + 10, y = layout.columns[0].y + 60
        let began = model.pointerDown(.grid(today), x: x, y: y, at: 1)
        model.pointerUp(x: x, y: y, at: 1)
        model.prepare(
            in: layout.bounds, viewport: Rect(0, 0, 900, 1200), at: 1, reducedMotion: true)
        #expect(began && model.editorFieldRect != nil)
        let time = model.lastTime, events = model.events
        let invalid = model.pointerDown(.grid(today), x: .nan, y: y, at: 2)
        model.cancel(at: 0)
        model.shift(1, at: .nan)
        #expect(!invalid && model.lastTime == time && model.events == events)
        var native = DrawingList<ControlAction>(width: 900, height: 1200),
            fallback = DrawingList<ControlAction>(width: 900, height: 1200)
        model.draw(nativeEditor: true, into: &native)
        model.draw(into: &fallback)
        #expect(
            !native.commands.contains {
                if case .text(_, let text, _, _, _) = $0 { return text == "Event title" }
                return false
            })
        #expect(
            fallback.commands.contains {
                if case .text(_, let text, _, _, _) = $0 { return text == "Event title" }
                return false
            })
        #expect(try canonicalTestJSON(native.hits) == canonicalTestJSON(fallback.hits))
        _ = try canonicalTestJSON(fallback)
        layout = try #require(model.layout)
        #expect(layout.bounds.contains(model.editorFieldRect!))
    }
}
