import Testing
import OneShotUI

struct ScrollNavigationTests {
    let groups: [UIScrollNavigationGroup] = [
        .init(
            "inputs", "Inputs",
            items: [.init("field", "Text field", target: 8), .init("area", "Text area", target: 3)]),
        .init(
            "layout", "Layout",
            items: [.init("panel", "Panel", target: 17), .init("split", "Split", target: 5)]),
    ]

    @Test func activeSelectionUsesDocumentOrderAndFirstCardInSharedRow() {
        let anchors: [UIScrollNavigationAnchor] = [
            .init(target: 8, top: 100), .init(target: 3, top: 100), .init(target: 17, top: 500),
            .init(target: 5, top: 500),
        ]
        #expect(
            UIScrollNavigation.activeSelection(groups, anchors: anchors, scroll: 0)?.itemID
                == "field")
        #expect(
            UIScrollNavigation.activeSelection(groups, anchors: anchors, scroll: 430, topInset: 80)?
                .itemID == "panel")
        #expect(
            UIScrollNavigation.activeSelection(groups, anchors: anchors, scroll: 600, atEnd: true)?
                .itemID == "split")
        #expect(
            UIScrollNavigation.activeSelection(
                groups, anchors: [.init(target: 999, top: 0)], scroll: 100) == nil)
        #expect(UIScrollNavigation.target(for: "nav.group.inputs", in: groups, id: "nav") == 8)
        #expect(UIScrollNavigation.target(for: "nav.item.area", in: groups, id: "nav") == 3)
    }

    @Test func oldAndNewSectionsShareAnimatedLayoutWithoutOverlappingRows() {
        let progress = ["inputs": 0.25, "layout": 0.75],
            rows = UIScrollNavigation.rows(groups, selected: "panel", progress: progress)
        #expect(rows.count == 6)
        #expect(rows.map(\.height) == [34, 7.5, 7.5, 34, 22.5, 22.5])
        #expect(zip(rows, rows.dropFirst()).allSatisfy { $0.y + $0.height <= $1.y })
        #expect(UIScrollNavigation.height(groups, selected: "panel", progress: progress) == 134)
        #expect(UIScrollNavigation.selectionY(groups, selected: "panel", progress: progress) == 89)
        #expect(
            UIScrollNavigation.rows(groups, selected: "field").map(\.itemID) == [
                nil, "field", "area", nil,
            ])
    }

    @Test func revealPreservesVisibleSelectionAndClampsBothEnds() {
        #expect(UIScrollNavigation.reveal("field", in: groups, height: 100, scroll: 0) == 0)
        let end = UIScrollNavigation.reveal("split", in: groups, height: 70, scroll: 0, padding: 0)
        #expect(end == 64)
        #expect(
            UIScrollNavigation.reveal("split", in: groups, height: 70, scroll: end, padding: 0)
                == end)
        #expect(UIScrollNavigation.reveal(nil, in: groups, height: 300, scroll: 200) == 0)
        #expect(UIScrollNavigation.height([], selected: nil) == 0)
    }

    @Test func clippedTargetsStayInsideSidebarAndAnimatingChildrenDoNotReceiveHits() {
        let viewport = Rect(20, 30, 224, 75)
        var list = DrawingList<ControlAction>(width: 280, height: 150)
        UIScrollNavigation.draw(
            groups, id: "nav", in: viewport, selected: "area", scroll: 19, into: &list)
        #expect(list.hits.allSatisfy { viewport.contains($0.rect) })
        #expect(list.hits.first?.accessibilityRole == .tree)
        #expect(
            list.hits.first(where: { $0.value == "nav.item.area" })?.accessibilityParentID == "nav")
        #expect(
            list.hits.filter { $0.accessibilityChecked == true }.map(\.value) == ["nav.item.area"])
        #expect(!list.hits.contains { $0.value == "nav.group.inputs" })
        #expect(
            list.hits.filter { $0.value.hasPrefix("nav.item.") }.allSatisfy {
                $0.rect.height == 30 && $0.accessibilityLevel == 1
            })
        var animated = DrawingList<ControlAction>(width: 280, height: 180)
        UIScrollNavigation.draw(
            groups, id: "nav", in: Rect(0, 0, 224, 180), selected: "panel",
            progress: ["inputs": 0.5, "layout": 0.5], selectionY: 50, into: &animated)
        #expect(!animated.hits.contains { $0.value.hasPrefix("nav.item.") })
        #expect(animated.hits.filter { $0.accessibilityRole == .row }.count == 2)
        #expect(
            animated.hits.filter { $0.accessibilityRole == .row }.allSatisfy {
                $0.accessibilityParentID == "nav" && $0.accessibilityLevel == 0
            })
        #expect(
            animated.commands.contains {
                if case .rounded(let rect, _, _) = $0 { return rect.x == 24 && rect.y == 50 }
                return false
            })
    }
    @Test func trailingSelectionUsesFurthestDocumentRowInsteadOfInputArrayEnd() {
        let anchors: [UIScrollNavigationAnchor] = [
            .init(target: 17, top: 1500), .init(target: 5, top: 1500), .init(target: 8, top: 100),
            .init(target: 3, top: 100),
        ]
        #expect(
            UIScrollNavigation.activeSelection(groups, anchors: anchors, scroll: 900, topInset: 80)?
                .target == 8)
        #expect(
            UIScrollNavigation.activeSelection(groups, anchors: anchors, scroll: 1600, atEnd: true)?
                .target == 5)
        #expect(
            UIScrollNavigation.activeSelection(groups, anchors: anchors, scroll: 1500)?.target == 17
        )
    }
    @Test func longSectionsStayActiveUntilTheNextAnchorReachesHeader() {
        let anchors: [UIScrollNavigationAnchor] = [
            .init(target: 8, top: 100), .init(target: 17, top: 500), .init(target: 5, top: 2500),
        ]
        #expect(
            UIScrollNavigation.activeSelection(
                groups, anchors: anchors, scroll: 1500, topInset: 80)?.target == 17)
        #expect(
            UIScrollNavigation.activeSelection(
                groups, anchors: anchors, scroll: 2419, topInset: 80)?.target == 17)
        #expect(
            UIScrollNavigation.activeSelection(
                groups, anchors: anchors, scroll: 2420, topInset: 80)?.target == 5)
    }

}
