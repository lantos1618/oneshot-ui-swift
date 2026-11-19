import Foundation
import Testing
import OneShotUI

struct AdvancedTabsTests {
    let projectIDs = [
        "Overview", "Activity", "Deployments", "Logs", "Analytics", "Domains", "Integrations",
        "Storage", "Settings",
    ]
    func frames(_ count: Int, extent: Double = 100, vertical: Bool = false) -> [Rect] {
        (0..<count).map {
            vertical
                ? Rect(0, Double($0) * extent, 120, extent)
                : Rect(Double($0) * extent, 0, extent, 36)
        }
    }
    @Test func initialDeploymentsStartsWithoutPanelEntranceAndRightSelectsLogs() {
        var tabs = UITabNavigation(ids: projectIDs, selectedID: "Deployments")
        tabs.advance(at: 0, visible: true, reducedMotion: false)
        tabs.prepare(frames: frames(9), viewportLength: 220, at: 0)
        #expect(tabs.panelOpacity == 1 && tabs.panelY == 0 && tabs.indicatorRect?.x == 200)
        #expect(tabs.scrollOffset == 0 && tabs.scrollTarget == 104)
        let handled = tabs.key(.right, at: 1)
        #expect(handled && tabs.focusedID == "Logs" && tabs.selectedID == "Logs")
        #expect(tabs.panelOpacity == 0 && tabs.panelY == -4)
    }
    @Test func orientationHomeEndWrapDisabledAndModifiersMatchSourceFocusStep() {
        var tabs = UITabNavigation(
            ids: ["a", "b", "c", "d"], selectedID: "a", disabled: ["b", "c"], orientation: .vertical
        )
        tabs.focus("a")
        let wrong = tabs.key(.right, at: 0)
        #expect(!wrong)
        let down = tabs.key(.down, at: 0)
        #expect(down && tabs.selectedID == "d")
        let wrapped = tabs.key(.down, at: 0)
        #expect(wrapped && tabs.selectedID == "a")
        _ = tabs.key(.end, at: 0)
        #expect(tabs.selectedID == "d")
        _ = tabs.key(.home, at: 0)
        #expect(tabs.selectedID == "a")
        let modified = tabs.key(.down, at: 0, control: true)
        #expect(!modified && tabs.selectedID == "a")
        let disabled = tabs.select("b", at: 0)
        #expect(!disabled && tabs.selectedID == "a")
        tabs.configure(ids: ["a", "b", "c", "d"], disabled: ["a", "b", "c"], at: 0)
        let neighbour = tabs.key(.down, at: 0)
        #expect(neighbour && tabs.selectedID == "d")
    }
    @Test func manualFocusRevealsOverflowWithoutSelectingOrMountingAPanel() {
        var tabs = UITabNavigation(ids: projectIDs, selectedID: "Overview", activation: .manual)
        tabs.advance(at: 0, visible: true, reducedMotion: true)
        tabs.prepare(frames: frames(9), viewportLength: 220, at: 0)
        var panels = UITabPanels<Int>(policy: .lazy)
        var made: [String] = []
        panels.synchronize(ids: projectIDs, selectedID: tabs.selectedID) { id in
            made.append(id)
            return made.count
        }
        let moved = tabs.key(.end, at: 1)
        panels.synchronize(ids: projectIDs, selectedID: tabs.selectedID) { id in
            made.append(id)
            return made.count
        }
        #expect(moved && tabs.focusedID == "Settings" && tabs.selectedID == "Overview")
        #expect(tabs.scrollOffset == 680 && tabs.indicatorRect?.x == 0 && made == ["Overview"])
        let activated = tabs.key(.enter, at: 2)
        panels.synchronize(ids: projectIDs, selectedID: tabs.selectedID) { id in
            made.append(id)
            return made.count
        }
        #expect(activated && tabs.selectedID == "Settings" && made == ["Overview", "Settings"])
    }
    @Test func controlledValueDoesNotFadeBeforeFirstUserSelection() {
        var tabs = UITabNavigation(ids: ["a", "b", "c"], selectedID: "a")
        tabs.advance(at: 0, visible: true, reducedMotion: false)
        tabs.prepare(frames: frames(3), viewportLength: 200, at: 0)
        let external = tabs.setValue("b", at: 1)
        #expect(external && tabs.panelOpacity == 1)
        let user = tabs.select("c", at: 2)
        #expect(user && tabs.panelOpacity == 0)
        tabs.advance(at: 3, visible: true, reducedMotion: false)
        let later = tabs.setValue("b", at: 4)
        #expect(later && tabs.panelOpacity == 0)
    }
    @Test func clickingInitialTabRecordsSwitchHistoryWithoutReplayingThatPanel() {
        var tabs = UITabNavigation(ids: ["a", "b"], selectedID: "a")
        tabs.advance(at: 0, visible: true, reducedMotion: false)
        let same = tabs.select("a", at: 0)
        #expect(!same && tabs.panelOpacity == 1)
        _ = tabs.setValue("b", at: 1)
        #expect(tabs.panelOpacity == 0)
    }
    @Test func lazyPanelsAreRealRetainedValuesAndDoNotEvaluateHiddenFactories() {
        var panels = UITabPanels<Bool>(policy: .lazy)
        var made: [String] = []
        let ids = ["Profile", "Notifications", "Billing", "Security"]
        panels.synchronize(ids: ids, selectedID: "Profile") { id in
            made.append(id)
            return true
        }
        #expect(made == ["Profile"] && panels.mountedIDs == ["Profile"])
        panels.synchronize(ids: ids, selectedID: "Notifications") { id in
            made.append(id)
            return true
        }
        let changed = panels.update("Notifications") { $0 = false }
        #expect(changed)
        let generation = panels.generation(for: "Notifications")
        panels.synchronize(ids: ids, selectedID: "Profile") { id in
            made.append(id)
            return true
        }
        panels.synchronize(ids: ids, selectedID: "Notifications") { id in
            made.append(id)
            return true
        }
        #expect(
            made == ["Profile", "Notifications"] && panels.value(for: "Notifications") == false
                && panels.generation(for: "Notifications") == generation)
    }
    @Test func forceMountAndKeepMountedDoNotInventLazyVisitHistory() {
        var panels = UITabPanels<Int>(policy: .lazy)
        let ids = ["a", "b", "c"]
        panels.synchronize(ids: ids, selectedID: "a", forceMounted: ["b"]) { _ in 1 }
        #expect(panels.contains("b") && panels.visitedIDs == ["a"])
        panels.synchronize(ids: ids, selectedID: "a") { _ in 2 }
        #expect(!panels.contains("b"))
        panels.synchronize(ids: ids, selectedID: "a", policy: .keepMounted) { _ in 3 }
        #expect(panels.mountedIDs == ids)
        panels.synchronize(ids: ids, selectedID: "a", policy: .lazy) { _ in 4 }
        #expect(panels.mountedIDs == ["a"])
    }
    @Test func activeOnlyDestroysOwnershipAndReaddedVisitedPanelsGetNewInstances() {
        var panels = UITabPanels<Int>()
        let ids = ["a", "b"]
        panels.synchronize(ids: ids, selectedID: "a") { _ in 1 }
        let original = panels.generation(for: "a")
        panels.synchronize(ids: ids, selectedID: "b") { _ in 2 }
        #expect(!panels.contains("a"))
        panels.synchronize(ids: ids, selectedID: "a") { _ in 3 }
        #expect(panels.value(for: "a") == 3 && panels.generation(for: "a") != original)
        panels.synchronize(ids: ["b"], selectedID: "b", policy: .lazy) { _ in 4 }
        #expect(!panels.contains("a"))
        panels.synchronize(ids: ids, selectedID: "b") { _ in 5 }
        #expect(panels.contains("a") && panels.value(for: "a") == 5)
    }
    @Test func publicRevealAndGeometryRejectBackwardAndNonfiniteClocks() {
        var tabs = UITabNavigation(ids: ["a", "b", "c"], selectedID: "c")
        tabs.advance(at: 10, visible: false, reducedMotion: false)
        tabs.prepare(frames: frames(3), viewportLength: 150, at: 10)
        let target = tabs.scrollTarget, revision = tabs.layoutRevision
        tabs.revealSelected(at: .nan)
        tabs.revealSelected(at: 5)
        tabs.revealFocused(at: .infinity)
        #expect(
            tabs.lastTime == 10 && tabs.scrollTarget == target && tabs.layoutRevision == revision)
        tabs.revealSelected(at: 11)
        let earlier = tabs.select("b", at: 10.5)
        #expect(!earlier && tabs.lastTime == 11)
    }
    @Test func finiteIndicatorPanelScrollAndFadesSettleAfterRetargetAndUnavailable() {
        var tabs = UITabNavigation(ids: ["a", "b", "c"], selectedID: "a")
        tabs.advance(at: 0, visible: true, reducedMotion: false)
        tabs.prepare(frames: frames(3), viewportLength: 200, at: 0)
        _ = tabs.select("b", at: 1)
        tabs.advance(at: 1.1, visible: true, reducedMotion: false)
        let displayed = tabs.indicatorRect!
        _ = tabs.select("c", at: 1.1)
        #expect(tabs.indicatorRect == displayed)
        tabs.advance(at: 3, visible: true, reducedMotion: false)
        #expect(
            !tabs.isAnimating && tabs.panelOpacity == 1 && tabs.indicatorRect?.x == 200
                && tabs.trailingFade == 0)
        _ = tabs.select("a", at: 4)
        tabs.advance(at: 4.01, visible: false, reducedMotion: false)
        #expect(!tabs.isAnimating)
        tabs.advance(at: 5, visible: true, reducedMotion: false)
        #expect(!tabs.isAnimating && tabs.panelOpacity == 1 && tabs.scrollOffset == 0)
    }
    @Test func reducedMotionKeepsOnlySourceShortFadeAndNoPanelTranslation() {
        var tabs = UITabNavigation(ids: ["a", "b"], selectedID: "a")
        tabs.advance(at: 0, visible: true, reducedMotion: true)
        tabs.prepare(frames: frames(2), viewportLength: 200, at: 0)
        _ = tabs.select("b", at: 1)
        #expect(tabs.panelOpacity == 0 && tabs.panelY == 0 && tabs.indicatorRect?.x == 100)
        tabs.advance(at: 1.075, visible: true, reducedMotion: true)
        #expect(abs(tabs.panelOpacity - 0.5) < 0.00001)
        tabs.advance(at: 2, visible: true, reducedMotion: true)
        #expect(!tabs.isAnimating && tabs.panelOpacity == 1)
    }
    @Test func unchangedHiddenGeometryDoesNotRebuildAndWheelDoesNotReselect() {
        var tabs = UITabNavigation(ids: projectIDs, selectedID: "Deployments")
        tabs.advance(at: 0, visible: false, reducedMotion: false)
        let rects = frames(9)
        tabs.prepare(frames: rects, viewportLength: 220, at: 0)
        let revision = tabs.layoutRevision
        for i in 1...500 { tabs.prepare(frames: rects, viewportLength: 220, at: Double(i)) }
        #expect(tabs.layoutRevision == revision && tabs.lastTime == 500 && !tabs.isAnimating)
        let moved = tabs.scroll(by: 100, at: 501)
        #expect(moved && tabs.selectedID == "Deployments")
        _ = tabs.scroll(by: 100_000, at: 502)
        let boundary = tabs.scroll(by: 1, at: 503)
        #expect(!boundary && tabs.scrollOffset == tabs.maximumScroll)
    }
    @Test func controlledDisabledOrMissingValuesHaveEnabledTabStopFallback() {
        var tabs = UITabNavigation(ids: ["a", "b"], selectedID: "a", disabled: ["b"])
        _ = tabs.setValue("b", at: 0)
        #expect(tabs.selectedID == "b" && tabs.tabStopID == "a")
        let blocked = tabs.select("b", at: 0)
        #expect(!blocked)
        _ = tabs.setValue("absent", at: 0)
        #expect(tabs.tabStopID == "a")
        tabs.configure(ids: ["a", "b"], disabled: ["a", "b"], at: 0)
        let handled = tabs.key(.home, at: 0)
        #expect(tabs.tabStopID == nil && !handled)
    }
}
