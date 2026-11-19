import Foundation
import Testing
import OneShotUI

struct VirtualTreeTests {
    @Test func hostRowLayoutKeepsExpandedRowsAndViewportBoundariesAligned() {
        let viewport = Rect(12, 20, 300, 64)
        let layout = UIVirtualTree.RowLayout(
            count: 10_000, rowHeight: 32, in: viewport, scroll: 41,
            expandedRow: 1, extraHeight: 57)
        #expect(layout.visibleRange == 1..<2)
        #expect(layout.row(1) == Rect(12, 11, 300, 89))
        #expect(layout.offset(2) == 121 && layout.revealing(2) == 89)
        #expect(layout.revealing(1) == 32)

        let boundary = UIVirtualTree.RowLayout(
            count: 10_000, rowHeight: 32, in: viewport, scroll: 121,
            expandedRow: 1, extraHeight: 57)
        #expect(boundary.visibleRange == 2..<4)
        #expect(boundary.row(2).y == viewport.y)

        let bottom = UIVirtualTree.RowLayout(
            count: 10_000, rowHeight: 32, in: viewport, scroll: 1_000_000)
        #expect(bottom.visibleRange == 9998..<10_000)
        #expect(bottom.scroll == bottom.maximumScroll)
    }

    private func model() -> UIVirtualTree {
        UIVirtualTree(
            nodes: [
                .init(
                    "r", "Root",
                    children: [
                        .init("a", "Alpha", children: [.init("f", "File.ts", size: "1.2 KB")]),
                        .init("empty", "Empty", children: []), .init("z", "Last.md", size: "2 KB"),
                    ])
            ], defaultExpanded: ["r"], lines: true, ariaLabel: "Test files")
    }
    @Test func sourceKeyboardNavigationSelectionOpenAndEmptyFolderBehavior() {
        var tree = model()
        let rect = Rect(0, 0, 300, 340)
        tree.prepare(in: rect, viewport: rect, at: 0, reducedMotion: true)
        let right = tree.key(.right, focused: "tree.row.r", at: 0)
        #expect(right && tree.selectedID == "a")
        let open = tree.key(.right, focused: "tree.row.a", at: 0),
            child = tree.key(.right, focused: "tree.row.a", at: 0)
        #expect(open && child && tree.selectedID == "f")
        let entered = tree.key(.enter, focused: "tree.row.f", at: 0), effects = tree.takeEffects()
        #expect(entered && effects.contains(.opened(id: "f", label: "File.ts")))
        let parent = tree.key(.left, focused: "tree.row.f", at: 0),
            close = tree.key(.left, focused: "tree.row.a", at: 0)
        #expect(parent && close && tree.selectedID == "a" && !tree.expanded.contains("a"))
        let down = tree.key(.down, focused: "tree.row.a", at: 0),
            emptyOpen = tree.key(.right, focused: "tree.row.empty", at: 0),
            next = tree.key(.right, focused: "tree.row.empty", at: 0)
        // Right on an empty folder must not select an unrelated sibling.
        #expect(down && emptyOpen && next && tree.selectedID == "empty")
        let home = tree.key(.home, focused: "tree.row.z", at: 0),
            end = tree.key(.end, focused: "tree.row.r", at: 0)
        #expect(home && end && tree.selectedID == "z")
    }
    @Test func rowClickTogglesFoldersButDoesNotOpenFilesAndThreadSelectsOwner() {
        var tree = model()
        let rect = Rect(0, 0, 300, 340)
        tree.prepare(in: rect, viewport: rect, at: 0, reducedMotion: true)
        let folder = tree.activate("tree.row.a", at: 0), file = tree.activate("tree.row.f", at: 0),
            effects = tree.takeEffects()
        #expect(
            folder && file && tree.selectedID == "f"
                && !effects.contains(.opened(id: "f", label: "File.ts")))
        let line = tree.lineID(owner: "a", row: "f"), collapse = tree.activate(line, at: 0)
        #expect(
            collapse && tree.selectedID == "a" && !tree.expanded.contains("a")
                && tree.visibleNodeIDs == ["r", "a", "empty", "z"])
        let stale = tree.activate(line, at: 0)
        #expect(!stale)
    }
    @Test func pagesUseViewportRowsMinusOneAndRevealWithoutReflattening() {
        var tree = UIVirtualTree(nodes: (0..<60).map { .init("\($0)", "Item \($0)") })
        let rect = Rect(0, 0, 300, 340)
        tree.prepare(in: rect, viewport: rect, at: 0, reducedMotion: true)
        let flatten = tree.flattenRevision, prefix = tree.prefixRevision
        let page = tree.key(.pageDown, focused: "tree.row.0", at: 0)
        #expect(page && tree.selectedID == "11" && tree.scrollY == 0)
        let end = tree.key(.end, focused: "tree.row.11", at: 0)
        #expect(
            end && tree.selectedID == "59" && tree.scrollY == 60 * 28 - 340
                && tree.mountedNodeIDs.contains("59"))
        let up = tree.key(.pageUp, focused: "tree.row.59", at: 0)
        #expect(
            up && tree.selectedID == "48" && tree.flattenRevision == flatten
                && tree.prefixRevision == prefix)
        tree.prepare(in: rect, viewport: rect, at: 0, reducedMotion: true, coarse: true)
        let coarsePage = tree.key(.pageUp, focused: "tree.row.48", at: 0)
        #expect(
            coarsePage && tree.selectedID == "40" && tree.rowHeight == 36
                && tree.flattenRevision == flatten && tree.prefixRevision == prefix + 1)
    }
    @Test func mountedAccessibilityIsBoundedKeepsSelectionAndUsesSourceSiblingMetadata() throws {
        var tree = UIVirtualTree(
            nodes: [
                .init(
                    "root", "Root",
                    children: (0..<100).map { .init("\($0)", "Item \($0)", size: "1 KB") })
            ], defaultExpanded: ["root"], lines: true)
        let rect = Rect(0, 0, 300, 140)
        tree.prepare(in: rect, viewport: rect, at: 0, reducedMotion: true)
        let wheel = tree.scrollResult(by: 1400, at: 0)
        #expect(wheel.handled && tree.selectedID == "root" && tree.mountedPositions.count <= 18)
        var list = DrawingList<ControlAction>(width: 300, height: 140)
        tree.draw(into: &list)
        let rows = list.hits.filter { $0.accessibilityRole == .row },
            root = try #require(rows.first { $0.value == "tree.row.root" })
        #expect(
            root.accessibilityOnly == true && root.rect.height == 0
                && root.accessibilityExpanded == true)
        #expect(rows.count == tree.mountedPositions.count && rows.count < 20)
        #expect(
            rows.filter { $0.value != "tree.row.root" }.allSatisfy {
                $0.accessibilityPositionInSet != nil && $0.accessibilitySetSize == 100
                    && $0.accessibilityLevel == 1 && $0.accessibilityParentID == "tree"
            })
        #expect(
            list.hits.filter { $0.value.hasPrefix("tree.line.") }.allSatisfy {
                $0.accessibilityLabel == "Collapse Root"
                    && $0.accessibilityParentID?.hasPrefix("tree.row.") == true
            })
        let candidates = tree.navigationCandidates(hits: list.hits)
        #expect(candidates.map(\.value) == ["tree.row.root"])
        let overflow = tree.scrollResult(by: 100_000, horizontal: 23, at: 0)
        #expect(
            overflow.remainderVertical == 0 && overflow.containedVertical > 0
                && overflow.containedHorizontal == 23 && overflow.remainderHorizontal == 0)
    }
    @Test func prepareAndDrawAreWarmPureAndHiddenStateRejectsInput() throws {
        var tree = model()
        let rect = Rect(0, 0, 300, 140)
        tree.prepare(in: rect, viewport: rect, at: 3, reducedMotion: true)
        let flatten = tree.flattenRevision, prefix = tree.prefixRevision, mount = tree.mountRevision
        for _ in 0..<20 { tree.prepare(in: rect, viewport: rect, at: 3, reducedMotion: true) }
        var a = DrawingList<ControlAction>(width: 300, height: 140), b = a
        tree.draw(into: &a)
        tree.draw(into: &b)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(try encoder.encode(a) == encoder.encode(b))
        #expect(
            tree.lastTime == 3 && tree.flattenRevision == flatten && tree.prefixRevision == prefix
                && tree.mountRevision == mount)
        tree.prepare(in: Rect(.nan, 0, 20, 20), viewport: rect, at: 4, available: false)
        tree.prepare(in: rect, viewport: rect, at: 2, available: false)
        #expect(tree.visible && tree.lastTime == 3)
        tree.prepare(in: rect, viewport: rect, at: 4, available: false)
        let rejected = tree.activate("tree.row.r", at: 4)
        #expect(
            !tree.visible && !rejected && tree.mountedPositions.isEmpty && tree.expanded == ["r"]
                && !tree.isAnimating && tree.nextDeadline == nil)
    }
    @Test func virtualFoldsAnimateOnlyChevronAndReducedMotionSettles() {
        var tree = model()
        let rect = Rect(0, 0, 300, 140)
        tree.prepare(in: rect, viewport: rect, at: 0)
        let toggle = tree.activate("tree.row.a", at: 0)
        #expect(
            toggle && tree.isAnimating && tree.nextDeadline == tree.preferredFrameInterval
                && tree.visibleNodeIDs.contains("f") && tree.totalHeight == 140)
        tree.prepare(in: rect, viewport: rect, at: 0.1)
        #expect(tree.isAnimating)
        tree.prepare(in: rect, viewport: rect, at: 0.1, reducedMotion: true)
        #expect(!tree.isAnimating && tree.visibleNodeIDs.contains("f"))
        tree.remount(defaultExpanded: ["r"], at: 0.1)
        #expect(
            tree.selectedID == "r" && tree.scrollY == 0 && tree.focusedID == nil
                && tree.visibleNodeIDs == ["r", "a", "empty", "z"])
    }
    @Test func selectionRequestsFocusButOnlyNativeAcknowledgementRecordsIt() {
        var tree = model()
        let rect = Rect(0, 0, 300, 140)
        tree.prepare(in: rect, viewport: rect, at: 0, reducedMotion: true)
        let moved = tree.key(.down, focused: "tree.row.r", at: 0), effects = tree.takeEffects()
        #expect(
            moved && tree.selectedID == "a" && tree.focusedID == nil
                && effects == [.focus("tree.row.a")])
        tree.focus("tree.row.a", at: 0)
        #expect(tree.focusedID == "tree.row.a")
        let next = tree.key(.down, focused: "tree.row.a", at: 0)
        #expect(next && tree.selectedID == "empty" && tree.focusedID == "tree.row.a")
    }
    @Test func sourceLineTargetsExpandForFineAndCoarseWhileChevronKeepsRowPrecedence() throws {
        for coarse in [false, true] {
            var tree = model()
            let rect = Rect(0, 0, 300, 340)
            tree.prepare(in: rect, viewport: rect, at: 0, reducedMotion: true, coarse: coarse)
            let opened = tree.activate("tree.row.a", at: 0)
            #expect(opened)
            var list = DrawingList<ControlAction>(width: 300, height: 340)
            tree.draw(into: &list)
            let lineID = tree.lineID(owner: "a", row: "f"),
                line = try #require(list.hits.first { $0.value == lineID })
            #expect(
                line.rect.width == (coarse ? 36 : 24) && line.rect.height == tree.rowHeight
                    && line.accessibilityLabel == "Collapse Alpha")
            let y = tree.rowHeight * 1.5,
                arrow = try #require(list.hits.last { $0.acceptsInput && $0.rect.contains(25, y) }),
                guide = list.hits.last { $0.acceptsInput && $0.rect.contains(15, y) }
            #expect(arrow.value == "tree.row.a" && arrow.accessibilityHidden == true)
            #expect(guide?.value == tree.lineID(owner: "r", row: "a"))
            let candidates = tree.navigationCandidates(hits: list.hits)
            #expect(
                candidates.count == 1 && candidates.first?.value == "tree.row.a"
                    && candidates.first?.accessibilityHidden != true)
            let selected = tree.activate(arrow.value, at: 0)
            #expect(selected && tree.selectedID == "a" && !tree.expanded.contains("a"))
        }
    }
}
