import Testing
import OneShotUI

struct DataCardTests {
    @Test func trendChangeUsesTheRequestedBaselineAndRejectsInvalidBases() {
        #expect(UIStatCard.change(trend: [10, 15], compareTo: 1) == 50)
        #expect(UIStatCard.change(trend: [-10, -5], compareTo: 1) == 50)
        #expect(UIStatCard.change(trend: [0, 15], compareTo: 1) == nil)
        #expect(UIStatCard.change(trend: [10, .nan], compareTo: 1) == nil)
        #expect(UIStatCard.change(trend: [10], compareTo: Int.max) == nil)
    }
    @Test func formattedDigitRollKeepsSeparatorsAndSigns() {
        var list = DrawingList<ControlAction>(width: 180, height: 32)
        UIRollingNumber.drawFormatted(
            "-1,234.5", from: "-1,230.0", progress: 0.5, fontSize: 22, in: Rect(0, 0, 180, 30),
            into: &list)
        let text = list.commands.compactMap {
            if case .centerText(_, let t, _, _, _) = $0 { return t }
            return nil
        }
        #expect(text.contains("-") && text.contains(",") && text.contains("."))
    }
    @Test func avatarInitialsPaletteAndGroupSemanticsStayStable() {
        #expect(UIAvatarPerson("  Alex   Chen ").initials == "AC")
        #expect(UIAvatarPerson("👩🏽‍💻 Silva").initials == "👩🏽‍💻S")
        #expect(UIAvatar.palette("Alex").foreground == .hex(0x5B21B6))
        var list = DrawingList<ControlAction>(width: 294, height: 80)
        UIAvatarStack.draw(
            [.init("A"), .init("B"), .init("C"), .init("D"), .init("E")], limit: 3, id: "people",
            in: Rect(0, 0, 294, 80), spread: 1, into: &list)
        #expect(list.hits.count == 1 && list.hits[0].accessibilityRole == .group)
        #expect(list.hits[0].accessibilityLabel?.contains("5 people") == true)
        #expect(Rect(0, 0, 294, 80).contains(list.hits[0].rect))
    }
    @Test func timelineKeepsRepeatedDayRunsAndDoesNotJumpWhenFirstEntryLeaves() {
        var state = UITimelineState([
            .init("a", "First", time: "1", day: "Today"),
            .init("b", "Second", time: "2", day: "Today"),
            .init("c", "Earlier", time: "3", day: "Yesterday"),
            .init("d", "Again", time: "4", day: "Today"),
        ])
        let removed = state.remove("a", at: 1), stale = state.remove("a", at: 1)
        #expect(removed && !stale)
        let before = UIActivityTimeline.rows(state, width: 294, at: 2)
        #expect(before.compactMap(\.heading) == ["Today", "Yesterday", "Today"])
        let position = before.first { $0.item.id == "b" }?.y
        state.advance(at: 2)
        let after = UIActivityTimeline.rows(state, width: 294, at: 2)
        #expect(after.first { $0.item.id == "b" }?.y == position)
        let duplicate = state.prepend(.init("b", "Duplicate", time: "5"), at: 2)
        #expect(!duplicate)
    }
    @Test func removedTimelineRowsNeverBecomeAccessibleDuringExit() {
        var state = UITimelineState([
            .init(
                "a", "Title", time: "Now", day: "Today", quote: "Context", attachment: "Design.pdf")
        ])
        let removed = state.remove("a", at: 1)
        #expect(removed)
        var list = DrawingList<ControlAction>(width: 294, height: 300)
        UIActivityTimeline.draw(state, id: "feed", in: Rect(0, 0, 294, 300), at: 1.1, into: &list)
        #expect(list.hits.isEmpty)
        #expect(
            UIActivityTimeline.contentHeight(state, width: 294, at: 1.1, reduceMotion: true) == 0)
    }
}
