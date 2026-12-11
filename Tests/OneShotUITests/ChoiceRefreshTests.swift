import OneShotUI
import Testing

struct ChoiceRefreshTests {
    @Test func catalogRefreshRetainsSearchHighlightAndVisibleOption() {
        let choices = (0..<20).map { UIChoice(title: "Model \($0)", value: "id-\($0)") }
        var menu = UIChoiceMenu(choices)
        menu.filter("Model")
        menu.highlight(12)
        menu.seek(10)
        menu.replaceChoices([UIChoice(title: "Model new", value: "new")] + choices)
        #expect(menu.query == "Model")
        #expect(menu.highlighted.map { menu.choices[$0].value } == "id-12")
        #expect(menu.choices[menu.matches[menu.firstVisibleRow]].value == "id-10")
        #expect(menu.highlighted == 13)  // Dispatch uses the refreshed original index.
    }

    @Test func catalogRefreshHandlesRemovedAndDisabledOptions() {
        var menu = UIChoiceMenu([UIChoice(title: "Model A"), UIChoice(title: "Model B")])
        menu.filter("Model")
        menu.highlight(1)
        menu.replaceChoices([
            UIChoice(title: "Model B", enabled: false),
            UIChoice(title: "Model C", detail: "New model"),
        ])
        #expect(menu.highlighted == 1)
        #expect(menu.hasDetails)
        menu.replaceChoices([])
        #expect(menu.query == "Model" && menu.matches.isEmpty && menu.highlighted == nil)
        #expect(menu.firstVisibleRow == 0)
    }
}
