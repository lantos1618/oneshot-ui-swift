import Testing
import OneShotUI

private enum TabConsumerAction: String, UIControlAction {
    case choose, toggle, reset, selectTab, closeTab, showTabs
}
private struct TabConsumerDrawing: ControlDrawing {
    typealias Action = TabConsumerAction
    var commands: [DrawCommand] = []
    var hits: [ControlRegion<TabConsumerAction>] = []
}

struct UITabStripTests {
    @Test func defaultClosableTabsExposeDistinctSelectionCloseAndChooserIntents() throws {
        let tabs = (0..<5).map { UITab("t\($0)", "Document \($0)", value: "resource:\($0)") }
        let layout = UITabStripLayout(in: Rect(10, 10, 350, 30), count: tabs.count)
        var drawing = DrawingList<ControlAction>(width: 400, height: 100)
        UITabs.draw(
            tabs, selectedID: "t0", layout: layout, overflowValue: "workspace", into: &drawing)
        let select = try #require(
            drawing.hits.first { $0.action == .choose && $0.value == "resource:0" })
        let close = try #require(
            drawing.hits.first { $0.action == .reset && $0.value == "resource:0" })
        let chooser = try #require(
            drawing.hits.first { $0.action == .toggle && $0.value == "workspace" })
        #expect(
            select.accessibilityRole == .tab
                && close.accessibilityLabel == "Close view of Document 0")
        #expect(chooser.accessibilityRole == .popup && chooser.rect == layout.overflow)
        #expect(
            drawing.hits.last {
                $0.rect.contains(
                    close.rect.x + close.rect.width / 2, close.rect.y + close.rect.height / 2)
            }?.action == .reset)
    }

    @Test func standaloneConsumerDrawsWithItsOwnActionsAndKeepsProductionCloseBounds() throws {
        let tabs = (0..<5).map { UITab("t\($0)", "Document \($0)", value: "resource:\($0)") }
        let layout = UITabStripLayout(in: Rect(10, 10, 350, 30), count: tabs.count)
        var drawing = TabConsumerDrawing()
        UITabs.draw(
            tabs, selectedID: "t1", layout: layout, selectAction: .selectTab,
            closeAction: .closeTab,
            overflowAction: .showTabs, overflowValue: "workspace", into: &drawing)
        let selected = try #require(
            drawing.hits.first { $0.action == .selectTab && $0.value == "resource:1" })
        #expect(selected.accessibilityRole == .tab && selected.accessibilityChecked == true)
        let close = try #require(
            drawing.hits.first { $0.action == .closeTab && $0.value == "resource:0" })
        #expect(close.rect == Rect(142, 13, 24, 24))
        let overflow = try #require(drawing.hits.first { $0.action == .showTabs })
        #expect(
            overflow.value == "workspace" && overflow.rect == layout.overflow
                && overflow.accessibilityRole == .popup)
        for hit in drawing.hits { #expect(layout.frame.contains(hit.rect)) }
    }

    @Test func nonclosableRowsSelectThroughTheirTrailingEdgeWithDefaultSDKActions() throws {
        let tabs = [
            UITab("overview", "Overview", closable: false),
            UITab("activity", "Activity", closable: false),
        ]
        for vertical in [false, true] {
            let frame = vertical ? Rect(20, 30, 180, 200) : Rect(20, 30, 300, 36)
            let layout = UITabStripLayout(
                scrolling: frame, count: tabs.count, vertical: vertical,
                preferredExtent: vertical ? 36 : 120)
            var drawing = DrawingList<ControlAction>(width: 400, height: 300)
            UITabs.draw(tabs, selectedID: "activity", layout: layout, into: &drawing)
            #expect(drawing.hits.count == tabs.count)
            for index in tabs.indices {
                let row = layout.row(index),
                    hit = try #require(drawing.hits.first { $0.value == tabs[index].value })
                #expect(hit.action == .choose && hit.rect == row)
                #expect(
                    drawing.hits.last {
                        $0.rect.contains(row.x + row.width - 0.01, row.y + row.height / 2)
                    }?.value == tabs[index].value)
            }
        }
    }

    @Test func compactChooserReportsTheSelectedTabWithoutExposingClippedCloseTargets() throws {
        let tabs = [UITab("first", "First"), UITab("preview", "Preview document", preview: true)]
        for width in [24.0, 88, 160] {
            let frame = Rect(12, 20, width, 30),
                layout = UITabStripLayout(in: Rect(12, 20, width, 30), count: tabs.count)
            var drawing = TabConsumerDrawing()
            UITabs.draw(
                tabs, selectedID: "preview", layout: layout, selectAction: .selectTab,
                closeAction: .closeTab,
                overflowAction: .showTabs, overflowValue: "owner", into: &drawing)
            #expect(layout.compact && drawing.hits.count == 1)
            let chooser = try #require(drawing.hits.first)
            #expect(
                chooser.action == .showTabs && chooser.rect == frame && chooser.value == "owner")
            #expect(
                chooser.accessibilityRole == .popup
                    && chooser.accessibilityLabel?.contains("Preview document") == true)
            #expect(chooser.accessibilityLabel?.contains("Show all 2 tabs") == true)
        }
    }

    @Test func overflowScrollClipsActionsAndRejectsAnUnusableCloseSliver() throws {
        let tabs = (0..<12).map { UITab("t\($0)", "Document \($0)") }
        for scroll in [0.0, 139, 159, 321] {
            let layout = UITabStripLayout(
                in: Rect(10, 10, 350, 30), count: tabs.count, scroll: scroll)
            var drawing = TabConsumerDrawing()
            UITabs.draw(
                tabs, selectedID: "t2", layout: layout, selectAction: .selectTab,
                closeAction: .closeTab,
                overflowAction: .showTabs, into: &drawing)
            for hit in drawing.hits where hit.action != .showTabs {
                #expect(layout.viewport.contains(hit.rect))
                #expect(hit.rect.clipped(to: layout.overflow).width == 0)
            }
            for hit in drawing.hits where hit.action == .closeTab {
                #expect(hit.rect.width >= 18 && hit.rect.height >= 18)
            }
            if scroll == 139 {
                #expect(!drawing.hits.contains { $0.action == .closeTab && $0.value == "t0" })
            }
        }
        let initial = UITabStripLayout(in: Rect(10, 10, 350, 30), count: tabs.count)
        let revealed = UITabStripLayout(
            in: initial.frame, count: tabs.count, scroll: initial.revealing(11))
        #expect(revealed.viewport.contains(revealed.row(11)))
    }

    @Test func scrollOnlyListsKeepSmallViewportsUsableWithoutAWorkspaceChooser() throws {
        let tabs = (0..<9).map { UITab("t\($0)", "View \($0)", closable: false) }
        for vertical in [false, true] {
            let frame = vertical ? Rect(10, 20, 100, 88) : Rect(10, 20, 88, 36)
            let initial = UITabStripLayout(
                scrolling: frame, count: tabs.count, vertical: vertical,
                preferredExtent: vertical ? 32 : 110)
            let layout = UITabStripLayout(
                scrolling: frame, count: tabs.count, vertical: vertical,
                preferredExtent: vertical ? 32 : 110, scroll: initial.revealing(8))
            var drawing = DrawingList<ControlAction>(width: 200, height: 160)
            UITabs.draw(tabs, selectedID: "t8", layout: layout, into: &drawing)
            #expect(!layout.compact && layout.viewport == frame && layout.overflow.width == 0)
            #expect(layout.maximumScroll > 0 && layout.viewport.contains(layout.row(8)))
            let selected = try #require(drawing.hits.first { $0.value == "t8" })
            #expect(selected.accessibilityRole == .tab && selected.accessibilityChecked == true)
            #expect(!drawing.hits.contains { $0.accessibilityRole == .popup })
            for hit in drawing.hits { #expect(frame.contains(hit.rect)) }
        }
    }
}
