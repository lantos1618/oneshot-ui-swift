import Testing
import OneShotUI

struct PageFinalRegressionTests {
    @Test func followerLabelReservesTheActualRollingDigitColumns() throws {
        for followers in [12849.0, 100, 999999] {
            var profile = UIProfileCard(
                name: "Pat", followers: followers, following: 312, projects: 48)
            let height = profile.measure(width: 320)
            var list = DrawingList<ControlAction>(width: 320, height: height)
            profile.draw(id: "p", in: Rect(0, 0, 320, height), into: &list)
            let index = try #require(
                list.commands.firstIndex {
                    if case .text(_, "followers", _, _, _) = $0 { return true }
                    return false
                })
            let glyphRight = try #require(
                list.commands[..<index].compactMap { command -> Double? in
                    if case .styledText(let rect, _, 14, _) = command {
                        return rect.x + rect.width - 2
                    }
                    return nil
                }.max())
            guard case .text(let label, _, _, _, _) = list.commands[index] else { return }
            #expect(label.x >= glyphRight + 3.9)
        }
    }
    private func particles(_ commands: [DrawCommand]) -> [Rect] {
        commands.compactMap {
            if case .rotatedIcon(let rect, .confetti, _, _) = $0 { return rect }
            return nil
        }
    }
    private func clips(_ commands: [DrawCommand]) -> [Rect] {
        commands.compactMap {
            if case .clip(let rect) = $0 { return rect }
            return nil
        }
    }
    @Test func checklistBurstKeepsTheAcceptedToggleOriginAndViewportAcrossScrollAndResize() {
        let original = Rect(30, 40, 300, 200), viewport = Rect(0, 0, 900, 900),
            moved = Rect(250, 360, 500, 260), resizedViewport = Rect(0, 100, 600, 400)
        var baseline = UIOnboardingChecklist(tasks: [.init("a", "Only")])
        baseline.prepare(in: original, viewport: viewport, at: 0)
        let completed = baseline.toggle("a", at: 1)
        var scrolling = baseline
        baseline.prepare(in: original, viewport: viewport, at: 1.2)
        scrolling.prepare(in: moved, viewport: resizedViewport, at: 1.2)
        var first = DrawingList<ControlAction>(width: 900, height: 900),
            second = DrawingList<ControlAction>(width: 600, height: 500)
        baseline.drawConfetti(into: &first)
        scrolling.drawConfetti(into: &second)
        let a = particles(first.commands), b = particles(second.commands),
            capturedClips = clips(second.commands)
        #expect(completed && a.count == 100 && a == b && capturedClips == [viewport])
        // A later accepted completion captures the new prepared geometry, even
        // while the previous burst is still alive.
        let undo = scrolling.toggle("a", at: 1.3), replay = scrolling.toggle("a", at: 1.4)
        scrolling.prepare(in: moved, viewport: resizedViewport, at: 1.4)
        var restarted = DrawingList<ControlAction>(width: 600, height: 500)
        scrolling.drawConfetti(into: &restarted)
        let origins = particles(restarted.commands)
        #expect(
            undo && replay && origins.count == 100 && clips(restarted.commands) == [resizedViewport]
        )
        #expect(
            origins.allSatisfy {
                abs($0.x + $0.width / 2 - (moved.x + 28)) < 0.000001
                    && abs($0.y + $0.height / 2 - (moved.y + 28)) < 0.000001
            })
    }
    @Test func completionWithoutPreparedRingGeometryDoesNotInventALaterBurst() {
        var checklist = UIOnboardingChecklist(tasks: [.init("a", "Only")])
        checklist.advance(at: 0, visible: true)
        let completed = checklist.toggle("a", at: 1), effects = checklist.takeEffects()
        checklist.prepare(in: Rect(30, 40, 300, 200), viewport: Rect(0, 0, 900, 900), at: 1.1)
        var list = DrawingList<ControlAction>(width: 900, height: 900)
        checklist.drawConfetti(into: &list)
        #expect(
            completed && effects == [.change(["a"]), .complete] && particles(list.commands).isEmpty)
    }
    @Test func wrappedProfileNameReservesProAndMovesBiographyAndStatsTogether() throws {
        let name = "Alexandria Catherine Montgomery Rivera", bio = "Biography marker"
        var profile = UIProfileCard(
            name: name, bio: bio, pro: true, followers: 100, following: 10, projects: 2)
        let height = profile.measure(width: 260), revision = profile.metricRevision
        var list = DrawingList<ControlAction>(width: 300, height: 1000)
        profile.draw(id: "p", in: Rect(10, 20, 260, height), into: &list)
        let names = list.commands.compactMap { command -> Rect? in
            if case .styledText(let rect, _, let size, _) = command, size == 16 { return rect }
            return nil
        }
        let badge = try #require(
            list.commands.compactMap { command -> Rect? in
                if case .centerText(let rect, let text, _, _, _) = command, text == "Pro" {
                    return rect
                }
                return nil
            }.first)
        let biography = try #require(
            list.commands.compactMap { command -> Rect? in
                if case .text(let rect, let text, _, _, _) = command, text == bio { return rect }
                return nil
            }.first)
        let stats = try #require(list.hits.first { $0.value == "p.stats" })
        #expect(names.count > 1 && names.allSatisfy { $0.x + $0.width + 8 <= badge.x + 0.000001 })
        #expect(
            badge.x + badge.width <= 10 + 260 - 16 && badge.y >= 20 + 158
                && badge.y + badge.height <= 20 + 158 + Double(names.count) * 24)
        #expect(
            biography.y == 20 + 158 + Double(names.count) * 24 + 4
                && stats.rect.y == biography.y + 19.5 + 12)
        let same = profile.measure(width: 260)
        #expect(same == height && profile.metricRevision == revision)
    }
    @Test func followWidthIsIntrinsicWithSourceMinimumInsteadOfAvailableSpace() throws {
        for width in [360.0, 600, 1000] {
            var profile = UIProfileCard(name: "Pat", followers: 1000, following: 10, projects: 2)
            let height = profile.measure(width: width)
            profile.prepare(in: Rect(0, 0, width, height), at: 0, reducedMotion: true)
            var first = DrawingList<ControlAction>(width: width, height: 1000)
            profile.draw(id: "p", in: Rect(0, 0, width, height), into: &first)
            let follow = try #require(first.hits.first { $0.value == "p.follow" })
            #expect(follow.rect.width == 96)
            let changed = profile.toggle(at: 1), followingHeight = profile.measure(width: width),
                revision = profile.metricRevision
            profile.prepare(in: Rect(0, 0, width, followingHeight), at: 1, reducedMotion: true)
            var second = DrawingList<ControlAction>(width: width, height: 1000)
            profile.draw(id: "p", in: Rect(0, 0, width, followingHeight), into: &second)
            let following = try #require(second.hits.first { $0.value == "p.follow" })
            #expect(changed && following.rect.width >= 96 && following.rect.width <= 112)
            let cached = profile.measure(width: width)
            #expect(cached == followingHeight && profile.metricRevision == revision)
        }
    }
}
