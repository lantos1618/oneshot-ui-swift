import Foundation
import Testing
import OneShotUI

@Suite("Settings page source contract") struct SettingsPageTests {
    private func requests(_ model: inout UISettingsPage) -> [UISettingsPage.Save] {
        model.takeEffects().compactMap {
            if case .save(let request) = $0 { return request }
            return nil
        }
    }
    @Test func exactSectionsAndResponsiveNavigation() {
        var model = UISettingsPage(sections: UISettingsPage.demoSections())
        #expect(
            model.sections.map(\.id) == [
                "profile", "notifications", "security", "billing", "appearance",
            ])
        #expect(model.sections.flatMap(\.rows).count == 13)
        let desktop = model.layout(in: Rect(0, 0, 940, 400)),
            mobile = model.layout(in: Rect(0, 0, 330, 400))
        #expect(!desktop.horizontal && desktop.nav.width == 200 && desktop.bounds.height >= 400)
        #expect(
            mobile.horizontal && mobile.nav.height == 54
                && mobile.navContentWidth > mobile.nav.width)
        #expect(
            mobile.rows.filter {
                if case .text = $0.row.kind { return true }
                return false
            }.allSatisfy { $0.control.width == mobile.panel.width - 32 })
        let horizontal = model.navigate("ArrowRight", horizontal: true)
        #expect(horizontal && model.activeIndex == 1)
        let end = model.navigate("End", horizontal: true),
            wrapped = model.navigate("ArrowDown", horizontal: true)
        #expect(end && wrapped && model.activeIndex == 0)
        let ignored = model.navigate("ArrowLeft", horizontal: false)
        #expect(!ignored)
    }
    @Test func textDebouncesPerRowAndBlurFlushesOnce() {
        var model = UISettingsPage(sections: UISettingsPage.demoSections())
        _ = model.change("name", value: .string("Alex"), at: 0)
        _ = model.change("pronouns", value: .string("they/them"), at: 0.2)
        model.advance(at: 0.69)
        let early = requests(&model)
        #expect(early.isEmpty)
        model.advance(at: 0.7)
        let name = requests(&model)
        #expect(name.map(\.rowID) == ["name"])
        model.flush("pronouns")
        model.flush("pronouns")
        let pronouns = requests(&model)
        #expect(pronouns.map(\.rowID) == ["pronouns"])
        #expect(model.nextDeadline == nil)
    }
    @Test func togglesAndSelectsSaveImmediatelyAndRejectInvalidTypes() {
        var model = UISettingsPage(sections: UISettingsPage.demoSections())
        _ = model.change("online", value: .bool(false), at: 0)
        _ = model.change("theme", value: .string("dark"), at: 0)
        let saved = requests(&model)
        #expect(saved.map(\.rowID) == ["online", "theme"] && model.nextDeadline == nil)
        let invalid = model.change("theme", value: .string("neon"), at: 0),
            wrong = model.change("name", value: .bool(true), at: 0)
        #expect(!invalid && !wrong)
    }
    @Test func latestSaveSequenceWinsAndFailureRollsBackToConfirmedValue() {
        var model = UISettingsPage(sections: UISettingsPage.demoSections())
        _ = model.change("name", value: .string("First"), at: 0)
        model.flush("name")
        let first = requests(&model)[0]
        _ = model.change("name", value: .string("Second"), at: 0.1)
        model.flush("name")
        let second = requests(&model)[0]
        let winner = model.complete(second, at: 0.2),
            stale = model.complete(first, error: "old failure", at: 0.3)
        #expect(
            winner && !stale && model.value("name") == .string("Second") && model.failure == nil)
        _ = model.change("name", value: .string(""), at: 0.4)
        model.flush("name")
        let empty = requests(&model)[0]
        _ = model.complete(empty, error: "a display name is required", at: 0.5)
        #expect(model.value("name") == .string("Second"))
        #expect(model.failure?.text == "Couldn’t save Display name: a display name is required")
    }
    @Test func pendingNewerEditSurvivesAnOlderSaveAndPropMoveOverridesKept() {
        var model = UISettingsPage(sections: UISettingsPage.demoSections())
        _ = model.change("name", value: .string("First"), at: 0)
        model.flush("name")
        let first = requests(&model)[0]
        _ = model.change("name", value: .string("Typing again"), at: 0.1)
        _ = model.complete(first, at: 0.2)
        #expect(model.value("name") == .string("Typing again"))
        model.flush("name")
        let second = requests(&model)[0]
        _ = model.complete(second, at: 0.3)
        var sections = UISettingsPage.demoSections()
        model.synchronize(sections: sections)
        #expect(model.value("name") == .string("Typing again"))
        sections[0].rows[0].value = .string("Server value")
        model.synchronize(sections: sections)
        #expect(model.value("name") == .string("Server value"))
        // Kept confirmation is eligible only while the current prop equals
        // the request base, exactly as source valueOf compares k.base === prop.
        sections[0].rows[0].value = .string("Alex Lee")
        model.synchronize(sections: sections)
        #expect(model.value("name") == .string("Typing again"))
    }
    @Test func unmountFlushesAllRowsExactlyOnceAndStopsClock() {
        var model = UISettingsPage(sections: UISettingsPage.demoSections())
        _ = model.change("name", value: .string("New"), at: 0)
        _ = model.change("pronouns", value: .string("they"), at: 0)
        model.unmount()
        model.unmount()
        let flushed = requests(&model)
        #expect(flushed.map(\.rowID) == ["name", "pronouns"] && model.nextDeadline == nil)
        let dead = model.change("name", value: .string("late"), at: 1)
        #expect(!dead)
    }
    @Test func directionalMotionAndSavedFlashTerminate() {
        var model = UISettingsPage(sections: UISettingsPage.demoSections())
        var motion = UISettingsPageMotion()
        let initial = model.layout(in: Rect(0, 0, 940, 400))
        motion.advance(
            layout: initial, section: model.activeSection?.id, direction: 0, flashAt: nil, at: 0)
        motion.retargetIndicator(initial.navItems[0].rect, at: 0, animated: false)
        _ = model.select(1)
        let next = model.layout(in: Rect(0, 0, 940, 400))
        motion.advance(
            layout: next, section: model.activeSection?.id, direction: model.direction,
            flashAt: 0.1, at: 0.1)
        motion.retargetIndicator(next.navItems[1].rect, at: 0.1, animated: true)
        #expect(
            motion.panelY > 0 && motion.panelX == 0 && motion.panelOpacity == 0
                && motion.isAnimating)
        motion.advance(
            layout: next, section: model.activeSection?.id, direction: model.direction,
            flashAt: 0.1, at: 0.5)
        #expect(motion.panelY == 0 && motion.panelOpacity == 1 && motion.savedOpacity == 1)
        motion.advance(
            layout: next, section: model.activeSection?.id, direction: model.direction,
            flashAt: 0.1, at: 2)
        #expect(!motion.isAnimating && motion.nextDeadline == nil && motion.savedOpacity == 0)
    }
}
