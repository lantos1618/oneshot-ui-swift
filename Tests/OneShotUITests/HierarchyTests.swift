import Foundation
import Testing
import OneShotUI

struct HierarchyTests {
    let document = UIHierarchyDocument([
        .init(
            "root", "Root",
            children: [
                .init("folder", "Folder", children: [.init("file", "Résumé.swift")]),
                .init("empty", "Empty", children: []), .init("last", "Last"),
            ])
    ])
    @Test func keyboardPreservesParentsAndEmptyFolders() {
        var s = UIHierarchyState(document)
        s.move(.right)
        s.move(.right)
        #expect(s.selected == "folder")
        s.move(.right)
        s.move(.right)
        #expect(s.selected == "file")
        let opened = s.move(.activate)
        #expect(opened == .open("file"))
        s.move(.left)
        #expect(s.selected == "folder")
        s.move(.left)
        #expect(!s.expanded.contains("folder"))
        s.move(.down)
        #expect(s.selected == "empty")
        s.move(.right)
        s.move(.right)
        #expect(s.selected == "empty")
        s.move(.end)
        #expect(s.selected == "last")
        s.move(.home)
        #expect(s.selected == "root")
        s.move(.pageDown, page: 2)
        #expect(s.selected == "empty")
    }
    @Test func filteringRetainsAncestorsAndRenameRefreshesResults() {
        var s = UIHierarchyState(document)
        s.search("résumé", filter: true)
        #expect(s.visible.map { document.entries[$0].id } == ["root", "folder", "file"])
        #expect(s.selected == "file")
        let blank = s.rename("file", to: "  ")
        #expect(!blank)
        let renamed = s.rename("file", to: " Renamed.swift ")
        #expect(renamed)
        #expect(s.visible.isEmpty)
        s.search("", filter: true)
        s.select("file")
        s.toggle("root")
        #expect(s.selected == "root")
    }
    @Test func jsonPreservesSourceOrderAndScalarSpelling() throws {
        let d = try UIJSONDocument(
            #"{"z":9007199254740993,"a":-2.30e+4,"s":"line\n\u263a","z":12,"$":true,"a.b":{"x y":null}}"#
        )
        let e = d.tree.entries
        #expect(e.map(\.id) == ["", "z", "a", "s", "$", "[\"a.b\"]", "[\"a.b\"][\"x y\"]"])
        #expect(e[1].value == "12" && e[2].value == "-2.30e+4")
        #expect(e[3].value == #""line\n\u263a""#)
        let big = try UIJSONDocument("9007199254740993")
        #expect(big.tree.entries[0].value == "9007199254740993")
        var s = d.state(collapsed: ["[\"a.b\"]"])
        s.search("x y", filter: false)
        #expect(s.selected == "[\"a.b\"][\"x y\"]" && s.expanded.contains("[\"a.b\"]"))
    }
    @Test func invalidJSONFailsAndBudgetsBoundTheTree() throws {
        #expect(throws: (any Error).self) { try UIJSONDocument("{oops}") }
        let d = try UIJSONDocument(
            "[" + Array(repeating: "0", count: 1000).joined(separator: ",") + "]", maximumNodes: 5)
        #expect(d.tree.entries.count <= 6)
        #expect(d.tree.entries.last?.value == "[Node limit]")
        let deep = try UIJSONDocument("[[[1]]]", maximumDepth: 2)
        #expect(deep.tree.entries.last?.value == "[Truncated]")
    }
    @Test func animatedRowsCollapseAndExposeOnlySettledVisibleHits() {
        let s = UIHierarchyState(document, expanded: ["root", "folder"])
        #expect(UIHierarchyView.height(s, progress: ["folder": 0.5]) == 144)
        #expect(UIHierarchyView.height(s, progress: ["folder": 0]) == 128)
        var l = DrawingList<ControlAction>(width: 300, height: 180)
        UIHierarchyView.draw(
            s, id: "tree", in: Rect(0, 0, 300, 180), progress: ["folder": 0.5], into: &l)
        #expect(!l.hits.contains { $0.value == "tree.row.file" })
        #expect(
            l.hits.filter { $0.accessibilityRole == .row }.allSatisfy {
                $0.accessibilityParentID == "tree"
            })
    }
    @Test func largeTreeRendersViewportOnlyAndScrollRevealsLastRow() {
        let d = UIHierarchyDocument([
            .init("root", "Root", children: (0..<10_000).map { .init("f\($0)", "File \($0)") })
        ])
        var s = UIHierarchyState(d, expanded: ["root"])
        s.move(.end)
        let scroll = UIHierarchyView.reveal(s.selected, state: s, height: 242, scroll: 0)
        var l = DrawingList<ControlAction>(width: 300, height: 242)
        UIHierarchyView.draw(s, id: "tree", in: Rect(0, 0, 300, 242), scroll: scroll, into: &l)
        #expect(d.entries.count == 10_001 && s.selected == "f9999")
        #expect(l.hits.count <= 9 && l.commands.count < 200)
        #expect(l.hits.contains { $0.value == "tree.row.f9999" })
    }
    @Test func horizontalJSONViewportMovesTextAndKeepsPointerTargetsClipped() throws {
        let document = try UIJSONDocument(
            "{\"long\":\"" + String(repeating: "x", count: 100) + "\"}")
        let state = document.state(), bounds = Rect(0, 0, 300, 160)
        #expect(UIHierarchyView.contentWidth(state, json: true) > 600)
        var before = DrawingList<ControlAction>(width: 300, height: 160), after = before
        UIHierarchyView.draw(state, id: "json", in: bounds, json: true, into: &before)
        UIHierarchyView.draw(
            state, id: "json", in: bounds, json: true, horizontal: 120, into: &after)
        func x(_ list: DrawingList<ControlAction>) -> Double? {
            list.commands.compactMap {
                if case .text(let r, let t, _, _, _) = $0, t == "\"long\": " { return r.x }
                return nil
            }.first
        }
        #expect(x(before).map { $0 - 120 } == x(after))
        #expect(after.hits.allSatisfy { bounds.contains($0.rect) })
        #expect(UIHierarchyView.rows(state, json: true).filter(\.closing).count == 1)
    }

}
