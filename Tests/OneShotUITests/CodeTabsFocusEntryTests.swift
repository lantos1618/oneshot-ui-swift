import Testing
@testable import OneShotUI

struct CodeTabsFocusEntryTests {
    @Test func manualStripScrollRetainsSelectedTabStopAndFocusEntryRevealsOnce() throws {
        var model = UICodeTabs()
        model.advance(at: 0, visible: true, reducedMotion: true)
        model.prepare(width: 160, viewportWidth: 390, at: 0)
        _ = model.scrollTabs(by: 10000, at: 1)
        let scrolled = model.navigation.scrollOffset
        #expect(scrolled > 0)
        model.prepare(width: 160, viewportWidth: 390, at: 1)
        #expect(model.navigation.scrollOffset == scrolled)
        var list = DrawingList<ControlAction>(width: 160, height: model.preferredHeight)
        model.draw(id: "code", in: Rect(0, 0, 160, model.preferredHeight), into: &list)
        let id = model.tabID("JavaScript", id: "code")
        let raw = try #require(list.hits.first { $0.value == id })
        #expect(raw.accessibilityOnly == true && raw.acceptsInput == false)
        let stops = model.navigationCandidates(list.hits, id: "code")
        #expect(
            stops.contains { $0.value == id && $0.acceptsInput && $0.accessibilityHidden != true })
        #expect(model.navigation.focusedID == nil)
        let accepted = model.focusNavigationTarget(id, id: "code", at: 2)
        #expect(
            accepted && model.navigation.focusedID == "JavaScript"
                && model.navigation.scrollOffset == 0)
        _ = model.scrollTabs(by: 10000, at: 3)
        let again = model.navigation.scrollOffset
        model.prepare(width: 160, viewportWidth: 390, at: 3)
        #expect(model.navigation.scrollOffset == again)
    }
}
