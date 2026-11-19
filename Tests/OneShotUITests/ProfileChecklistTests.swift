import Testing
import OneShotUI

struct ProfileChecklistTests {
    @Test func profileFollowerOffsetTracksTheLatestDefaultPropAndOnlyToggleNotifies() {
        var profile = UIProfileCard(
            name: "Pat", followers: 100, following: 8, projects: 3, defaultFollowing: true)
        #expect(profile.on && profile.count == 100)
        let off = profile.toggle(at: 1), first = profile.takeEffects()
        #expect(off && !profile.on && profile.count == 99)
        #expect(first == [.followChange(false)])
        profile.synchronize(followers: 250, defaultFollowing: false, at: 2)
        let sync = profile.takeEffects()
        #expect(profile.count == 250 && sync.isEmpty)
        let on = profile.toggle(at: 3), second = profile.takeEffects()
        #expect(on && profile.count == 251 && second == [.followChange(true)])
    }
    @Test func profileUnfollowCanDisplayMinusOneAndMessageOnlyRequestsAnEffect() {
        var profile = UIProfileCard(
            name: "Pat", followers: 0, following: 0, projects: 0, defaultFollowing: true)
        let off = profile.toggle(at: 1), sent = profile.message(at: 1),
            effects = profile.takeEffects()
        #expect(off && sent && profile.count == -1)
        #expect(effects == [.followChange(false), .message])
    }
    @Test func profileUsesCompactEnglishNumbersAndCachesUnchangedMetrics() {
        var profile = UIProfileCard(name: "Pat", followers: 12849, following: 1234, projects: 99)
        let height = profile.measure(width: 600), revision = profile.metricRevision
        #expect(profile.countText == "12.8k")
        let same = profile.measure(width: 600)
        #expect(profile.metricRevision == revision)
        let toggled = profile.toggle(at: 1), after = profile.measure(width: 600)
        #expect(profile.countText == "12.9k")
        #expect(height == same && after == height && toggled)
        #expect(profile.metricRevision == revision + 1)
    }
    @Test func profileTypedPanelsUnmountAndRecreateWithArrowHomeEndNavigation() {
        var profile = UIProfileCard(
            name: "Pat", bio: [.text("A custom bio"), .badges(["Builder"])], followers: 2,
            following: 4, projects: 1,
            tabs: [
                .init("one", "One", parts: [.text("A")]),
                .init("two", "Two", parts: [.badges(["B"])]),
            ])
        profile.prepare(in: Rect(0, 0, 500, 500), at: 0)
        #expect(profile.mountedPanelIDs == ["one"])
        let arrow = profile.key("ArrowRight", focused: "tab.one", at: 1)
        #expect(
            arrow && profile.navigation.selectedID == "two" && profile.mountedPanelIDs == ["two"])
        let home = profile.key("Home", focused: "tab.two", at: 2)
        #expect(home && profile.mountedPanelIDs == ["one"] && profile.panels.creationCount == 3)
        let end = profile.key("End", focused: "tab.one", at: 3)
        #expect(end && profile.navigation.selectedID == "two")
    }
    @Test func profileDrawExposesFollowPressedMessageAndSourceCover() throws {
        var profile = UIProfileCard(
            name: "Pat", pro: true, followers: 12849, following: 1234, projects: 12)
        let h = profile.measure(width: 500)
        profile.prepare(in: Rect(10, 20, 500, h), at: 0)
        var list = DrawingList<ControlAction>(width: 600, height: 600)
        profile.draw(id: "p", in: Rect(10, 20, 500, h), into: &list)
        let follow = try #require(list.hits.first { $0.value == "p.follow" }),
            message = try #require(list.hits.first { $0.value == "p.message" })
        #expect(follow.accessibilityRole == .toggleButton && follow.accessibilityPressed == false)
        #expect(message.accessibilityLabel == "Message Pat")
        let gradients = list.commands.compactMap { command -> [UIGradientStop]? in
            if case .linearGradient(_, _, _, let stops) = command { return stops }
            return nil
        }
        #expect(gradients.count == 1 && gradients.first?.count == 3)
        #expect(
            list.hits.first { $0.value == "p.stats" }?.accessibilityLabel?.contains(
                "1,234 following") == true)
    }
    @Test func profileStaleAndNonfiniteClocksRejectBeforeChangingState() {
        var profile = UIProfileCard(name: "Pat", followers: 10, following: 0, projects: 0)
        profile.prepare(in: Rect(0, 0, 300, 500), at: 3)
        let stale = profile.toggle(at: 2), nan = profile.toggle(at: .nan),
            infinity = profile.message(at: .infinity), effects = profile.takeEffects()
        #expect(
            !stale && !nan && !infinity && !profile.on && effects.isEmpty && profile.lastTime == 3)
    }
    @Test func checklistPreservesUnknownAndDuplicateIDsAndCountsDuplicateTasks() {
        var checklist = UIOnboardingChecklist(
            tasks: [.init("a", "First"), .init("a", "Again"), .init("b", "Last")],
            defaultValue: ["unknown", "a", "a"])
        #expect(
            checklist.done == ["unknown", "a", "a"] && checklist.completedCount == 2
                && checklist.percentage == 67)
        let removed = checklist.toggle("a", at: 1), effects = checklist.takeEffects()
        #expect(removed && checklist.done == ["unknown"] && checklist.completedCount == 0)
        #expect(effects == [.change(["unknown"])])
        let added = checklist.toggle("a", at: 2)
        #expect(added && checklist.done == ["unknown", "a"] && checklist.completedCount == 2)
    }
    @Test func controlledChecklistEmitsProposalAndCompletionEvenWhenParentRejectsIt() {
        var checklist = UIOnboardingChecklist(tasks: [.init("a", "Only")], value: [])
        let first = checklist.toggle("a", at: 1), effects = checklist.takeEffects()
        #expect(first && checklist.done.isEmpty && checklist.percentage == 0)
        #expect(effects == [.change(["a"]), .complete])
        let repeated = checklist.toggle("a", at: 2), again = checklist.takeEffects()
        #expect(repeated && again == [.change(["a"]), .complete])
        checklist.synchronize(value: ["a"], at: 3)
        let sync = checklist.takeEffects()
        #expect(checklist.all && checklist.percentage == 100 && sync.isEmpty)
    }
    @Test func checklistExternalCompletionAndInitialCompletionHaveNoEffects() {
        var checklist = UIOnboardingChecklist(tasks: [.init("a", "Only")], defaultValue: ["a"])
        let initial = checklist.takeEffects()
        #expect(checklist.all && initial.isEmpty)
        checklist.synchronize(value: [], at: 1)
        checklist.synchronize(value: ["a"], at: 2)
        let synchronized = checklist.takeEffects()
        #expect(checklist.all && synchronized.isEmpty)
    }
    @Test func checklistEmptyTasksShowZeroAndNeverAll() {
        var checklist = UIOnboardingChecklist(tasks: [], defaultValue: ["extra"])
        let height = checklist.measure(width: 300), unknown = checklist.toggle("extra", at: 1),
            effects = checklist.takeEffects()
        #expect(
            checklist.percentage == 0 && checklist.completedCount == 0 && !checklist.all
                && checklist.countText == "0 of 0 complete")
        #expect(height == 56 && !unknown && effects.isEmpty)
    }
    @Test func checklistWaitSwapPreservesTheOutgoingLabelThenEntersCompletion() {
        var checklist = UIOnboardingChecklist(tasks: [.init("a", "Only")])
        checklist.prepare(in: Rect(0, 0, 400, 200), viewport: Rect(0, 0, 400, 300), at: 0)
        let toggled = checklist.toggle("a", at: 1)
        #expect(
            toggled && checklist.displayedStatus == "0 of 1 complete"
                && checklist.statusOpacity == 1)
        checklist.advance(at: 1.1, visible: true)
        #expect(checklist.displayedStatus == "0 of 1 complete" && checklist.statusOpacity < 0.34)
        checklist.advance(at: 1.2, visible: true)
        #expect(
            checklist.displayedStatus == "All done. Nice work! 🎉" && checklist.statusOpacity > 0.3)
        checklist.advance(at: 1.6, visible: true)
        #expect(
            checklist.statusOpacity == 1 && checklist.ringProgress == 1 && checklist.ringScale == 1)
    }
    @Test func checklistKeyboardAndAccessibilityExposeWholeRowsAndNumericProgress() throws {
        var checklist = UIOnboardingChecklist(tasks: [
            .init("a", "Connect data", estimate: "~3 min"), .init("b", "Invite"),
        ])
        let h = checklist.measure(width: 300)
        checklist.prepare(in: Rect(0, 0, 300, h), viewport: Rect(0, 0, 300, 300), at: 0)
        let ignored = checklist.key("ArrowDown", id: "a", at: 1),
            space = checklist.key(" ", id: "a", at: 1)
        #expect(!ignored && space && checklist.completedCount == 1)
        checklist.prepare(in: Rect(0, 0, 300, h), viewport: Rect(0, 0, 300, 300), at: 1)
        var list = DrawingList<ControlAction>(width: 300, height: 300)
        checklist.draw(id: "c", in: Rect(0, 0, 300, h), into: &list)
        let row = try #require(list.hits.first { $0.value == "c.task.0" }),
            progress = try #require(list.hits.first { $0.value == "c.progress" })
        #expect(
            row.accessibilityRole == .checkbox && row.accessibilityChecked == true
                && row.rect.width == 300)
        #expect(
            progress.accessibilityRole == .progressbar && progress.accessibilityValue == 50
                && progress.accessibilityMinimum == 0 && progress.accessibilityMaximum == 100)
    }
    @Test func checklistConfettiHasExactlyOneHundredParticlesAndReducedMotionStopsIt() {
        var checklist = UIOnboardingChecklist(tasks: [.init("a", "Only")])
        let frame = Rect(0, 0, 300, 200), viewport = Rect(0, 0, 300, 300)
        checklist.prepare(in: frame, viewport: viewport, at: 0)
        let completed = checklist.toggle("a", at: 1)
        checklist.prepare(in: frame, viewport: viewport, at: 1)
        var list = DrawingList<ControlAction>(width: 300, height: 300)
        checklist.draw(id: "c", in: frame, into: &list)
        checklist.drawConfetti(into: &list)
        let count = list.commands.filter {
            if case .rotatedIcon(_, .confetti, _, _) = $0 { return true }
            return false
        }.count
        #expect(completed && count == 100)
        checklist.prepare(in: frame, viewport: viewport, at: 1.1, reducedMotion: true)
        var reduced = DrawingList<ControlAction>(width: 300, height: 300)
        checklist.draw(id: "c", in: frame, into: &reduced)
        checklist.drawConfetti(into: &reduced)
        #expect(
            !reduced.commands.contains {
                if case .rotatedIcon(_, .confetti, _, _) = $0 { return true }
                return false
            })
        checklist.advance(at: 2, visible: false, reducedMotion: true)
        #expect(!checklist.isAnimating)
    }
    @Test func checklistMetricsCacheAndNonfiniteClocksAreStable() {
        var checklist = UIOnboardingChecklist(tasks: [
            .init("a", "A long task that wraps on small layouts", estimate: "~1 min")
        ])
        let h = checklist.measure(width: 160), revision = checklist.metricRevision,
            same = checklist.measure(width: 160)
        #expect(h == same && checklist.metricRevision == revision)
        checklist.advance(at: 3, visible: true)
        let stale = checklist.toggle("a", at: 2), nan = checklist.toggle("a", at: .nan),
            infinity = checklist.toggle("a", at: .infinity)
        checklist.synchronize(value: ["a"], at: 2)
        #expect(!stale && !nan && !infinity && checklist.done.isEmpty && checklist.lastTime == 3)
    }
}
