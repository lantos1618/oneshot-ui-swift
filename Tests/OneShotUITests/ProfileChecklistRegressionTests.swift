import Testing
import OneShotUI

struct ProfileChecklistRegressionTests {
    @Test func wrappedProfileStatsUseTheSourceTwentyPointVerticalGap() throws {
        var profile = UIProfileCard(name: "Pat", followers: 100, following: 10, projects: 2)
        let narrowHeight = profile.measure(width: 150)
        var narrow = DrawingList<ControlAction>(width: 150, height: 600)
        profile.draw(id: "p", in: Rect(0, 0, 150, narrowHeight), into: &narrow)
        let positions = narrow.commands.compactMap { command -> Double? in
            if case .text(let rect, let label, _, _, _) = command,
                ["followers", "following", "projects"].contains(label)
            {
                return rect.y
            }
            return nil
        }
        let first = try #require(positions.first)
        #expect(positions.count == 3)
        #expect(positions[1] - first == 41 && positions[2] - positions[1] == 41)
        let wideHeight = profile.measure(width: 800)
        #expect(narrowHeight - wideHeight == 82)
    }
    @Test func checklistBodyNeverOwnsTheViewportConfettiLayer() {
        var checklist = UIOnboardingChecklist(tasks: [.init("a", "Only")])
        let frame = Rect(30, 40, 300, 200), viewport = Rect(0, 0, 900, 900)
        checklist.prepare(in: frame, viewport: viewport, at: 0)
        let complete = checklist.toggle("a", at: 1)
        checklist.prepare(in: frame, viewport: viewport, at: 1.1)
        var body = DrawingList<ControlAction>(width: 900, height: 900),
            overlay = DrawingList<ControlAction>(width: 900, height: 900)
        checklist.draw(id: "c", in: frame, into: &body)
        checklist.drawConfetti(into: &overlay)
        let bodyParticles = body.commands.filter {
            if case .rotatedIcon(_, .confetti, _, _) = $0 { return true }
            return false
        }
        let overlayParticles = overlay.commands.filter {
            if case .rotatedIcon(_, .confetti, _, _) = $0 { return true }
            return false
        }
        #expect(complete && bodyParticles.isEmpty && overlayParticles.count == 100)
        #expect(
            overlay.commands.contains {
                if case .clip(let rect) = $0 { return rect == viewport }
                return false
            })
    }
    @Test func interruptedCompletionExitNeverDisplaysTheUnenteredSuccessLabel() {
        var checklist = UIOnboardingChecklist(tasks: [.init("a", "Only")])
        let frame = Rect(0, 0, 300, 200), viewport = Rect(0, 0, 600, 600)
        checklist.prepare(in: frame, viewport: viewport, at: 0)
        let complete = checklist.toggle("a", at: 1)
        checklist.advance(at: 1.05, visible: true)
        let opacity = checklist.statusOpacity, y = checklist.statusY,
            label = checklist.displayedStatus
        let reverse = checklist.toggle("a", at: 1.05)
        #expect(
            complete && reverse && label == "0 of 1 complete" && checklist.displayedStatus == label)
        #expect(
            abs(checklist.statusOpacity - opacity) < 0.000001
                && abs(checklist.statusY - y) < 0.000001)
        checklist.advance(at: 1.1, visible: true)
        #expect(checklist.displayedStatus == "0 of 1 complete" && checklist.statusOpacity > opacity)
        checklist.advance(at: 10, visible: true)
        #expect(
            checklist.displayedStatus == "0 of 1 complete" && checklist.statusOpacity == 1
                && checklist.statusY == 0)
    }
    @Test func interruptedCompletionEntryExitsFromTheActualPresentedOpacity() {
        var checklist = UIOnboardingChecklist(tasks: [.init("a", "Only")])
        checklist.prepare(in: Rect(0, 0, 300, 200), viewport: Rect(0, 0, 600, 600), at: 0)
        let complete = checklist.toggle("a", at: 1)
        checklist.advance(at: 1.2, visible: true)
        let opacity = checklist.statusOpacity, y = checklist.statusY,
            label = checklist.displayedStatus
        let reverse = checklist.toggle("a", at: 1.2)
        #expect(
            complete && reverse && label == "All done. Nice work! 🎉"
                && checklist.displayedStatus == label)
        #expect(
            abs(checklist.statusOpacity - opacity) < 0.000001
                && abs(checklist.statusY - y) < 0.000001)
        checklist.advance(at: 10, visible: true)
        #expect(
            checklist.displayedStatus == "0 of 1 complete" && checklist.statusOpacity == 1
                && checklist.statusY == 0)
    }
}
