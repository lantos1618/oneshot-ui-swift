import Foundation
import Testing
import OneShotUI

struct RowGraphExamplesTests {
    @Test func literalFiveVariantSamplesKeepTheirAuthoredGraphShape() {
        #expect(
            UIRowGraphSamples.chat.count == 13 && UIRowGraphSamples.agent.count == 12
                && UIRowGraphSamples.dependencies.count == 12)
        #expect(UIRowGraphSamples.chat.first?.id == "u1" && UIRowGraphSamples.chat.last?.id == "a5")
        #expect(UIRowGraphSamples.chat.first { $0.id == "u5" }?.parentIDs == ["a3", "a2b"])
        #expect(
            UIRowGraphSamples.agent.first { $0.id == "join" }?.parents == ["repo", "web", "db"])
        #expect(UIRowGraphSamples.agent.first { $0.id == "run1" }?.status == .failed)
        let
            deps = UILaneLayout(
                UIRowGraphSamples.dependencies, options: .init(order: .topological)),
            react = deps.rows[deps.rowOf("react")]
        #expect(react.children.count == 4 && deps.rows[0].node.id == "my-app")
    }
    @Test func chatMergeActiveThreadIncludesBothBranchesAndSiblingsMatchRole() throws {
        let chat = UIChatBranchGraph(messages: UIRowGraphSamples.chat, leaf: "a5")
        #expect(
            chat.active.contains("a3") && chat.active.contains("a2b")
                && !chat.active.contains("a2c"))
        let edited = try #require(chat.nodes.first { $0.id == "u2b" }),
            regenerated = try #require(chat.nodes.first { $0.id == "a2c" })
        #expect(edited.siblings == ["u2", "u2b"] && edited.group == "branch:u2b")
        #expect(regenerated.siblings == ["a2b", "a2c"])
        #expect(chat.leaf(below: "u2b") == "a2c")
    }
    @Test func userEditForkKeepsOriginalParentAndReplyBecomesNewLeaf() throws {
        var chat = UIChatBranches(messages: UIRowGraphSamples.chat)
        let before = chat.messages.count
        chat.fork(
            of: "u2", message: .init(id: "edited", role: "user", text: "Budget"),
            reply: .init(id: "reply", role: "assistant", text: "Walk", parentID: "edited"), at: 1)
        #expect(chat.messages.count == before + 2 && chat.leaf == "reply")
        let edited = try #require(chat.messages.first { $0.id == "edited" })
        #expect(edited.parentIDs == ["a1"] && chat.branches.active.contains("reply"))
        chat.setCollapseOthers(true)
        #expect(chat.collapsed("a5") && !chat.collapsed("edited"))
        chat.continueBranch("u2", at: 2)
        #expect(chat.leaf == "a5")
        chat.switchSibling(of: "u2", direction: 1, at: 3)
        #expect(chat.leaf == "a2c")
    }
    @Test func longChatBuilderKeepsToolPartsAndSourceForkCadenceWithoutDanglingParents() {
        let history = UIRowGraphSamples.chatHistory(), ids = Set(history.map(\.id))
        #expect(history.count >= 2000 && history.count <= 2004)
        #expect(history.contains { $0.id == "q6e" } && history.contains { $0.id == "a4r" })
        #expect(history.allSatisfy { $0.parentIDs.allSatisfy(ids.contains) })
        #expect(
            history.contains { $0.parts.contains { if case .tool = $0 { true } else { false } } })
        let branches = UIChatBranchGraph(messages: history, leaf: history.last?.id)
        #expect(branches.active.contains(history.last!.id))
    }
    @Test func automaticChatRowsDoNotExpandDrawingWorkToTwoThousandMessages() {
        var chat = UIChatBranches(messages: UIRowGraphSamples.chatHistory())
        _ = chat.editGraph(
            { $0.prepare(width: 360, height: 560, rowHeight: nil, estimateRowHeight: 110) }, at: 0)
        #expect(
            chat.graph.scrollOffset == chat.graph.maximumScroll
                && chat.graph.renderedIndices().count < 20)
        let ids = chat.graph.renderedIndices().map { chat.graph.layout.rows[$0].node.id }
        let measurements = Dictionary(uniqueKeysWithValues: ids.map { ($0, 220.0) })
        _ = chat.editGraph({ $0.measureRows(measurements) }, at: 0)
        #expect(chat.graph.scrollOffset == chat.graph.maximumScroll)
        var list = DrawingList<ControlAction>(width: 360, height: 560), drawn: [String] = []
        chat.graph.draw(
            in: Rect(0, 0, 360, 560), nodeY: 18,
            renderRow: { row, _, r, out in
                drawn.append(row.node.id)
                out.text("Message", r.x, r.y, r.width, size: 13)
            }, into: &list)
        let expected = Set(chat.graph.renderedIndices().map { chat.graph.layout.rows[$0].node.id })
        #expect(!drawn.isEmpty && Set(drawn).isSubset(of: expected))
        #expect(drawn.count <= 6 && list.hits.count < 22 && list.commands.count < 1000)
    }
    @Test func astSampleParserPreservesPrecedenceArrowAndExactUTF16Spans() throws {
        let root = try UIRowAst.parse(UIRowGraphSamples.ast), nodes = UIAstLaneNode.nodes(root),
            source = UIRowGraphSamples.ast as NSString
        #expect(root.kind == "Program" && root.children.count == 3 && root.end == source.length)
        let multiply = try #require(
            nodes.map(\.ast).first { $0.kind == "BinaryExpression" && $0.label == "*" })
        #expect(source.substring(with: multiply.range) == "item.price * item.qty")
        let arrow = try #require(nodes.map(\.ast).first { $0.kind == "ArrowFunction" })
        #expect(
            arrow.children.count == 3 && arrow.children[0].label == "sum"
                && arrow.children[1].label == "item")
        let numeric = try #require(nodes.map(\.ast).first { $0.label == "100" })
        #expect(root.node(at: numeric.start, end: numeric.end)?.id == numeric.id)
        #expect(root.node(at: -1) == nil && root.node(at: root.end) == nil)
    }
    @Test func astUnicodeStringRangesUseNativeSelectionUnitsAndOutsideWhitespaceReturnsContainer()
        throws
    {
        let text = "const label = \"🌲 café\"", root = try UIRowAst.parse(text),
            string = try #require(
                UIAstLaneNode.nodes(root).map(\.ast).first { $0.kind == "StringLiteral" })
        #expect(string.end - string.start == 9)
        #expect((text as NSString).substring(with: string.range) == "\"🌲 café\"")
        let deepest = root.node(at: string.start + 1, end: string.start + 3)
        #expect(deepest?.id == string.id)
        #expect(root.node(at: 5)?.kind == "VariableDeclaration")
    }
    @Test func codeHoverRevealsWithoutChangingKeyboardActiveAndClickMakesSolidRestingMark() throws {
        var ast = try UIAstGraph(source: UIRowGraphSamples.ast)
        _ = ast.editGraph { $0.prepare(width: 300, height: 64) }
        let last = try #require(ast.graph.layout.rows.last), active = ast.graph.active
        ast.hoverCode(start: last.node.ast.start, end: last.node.ast.end)
        #expect(ast.graph.active == active && ast.graph.scrollOffset > 0 && ast.mark?.wavy == true)
        ast.clickCode(start: last.node.ast.start, end: last.node.ast.end)
        #expect(ast.selected == last.node.id && ast.graph.active == last.index)
        ast.hoverCode(start: -1, end: 0)
        #expect(ast.mark?.wavy == false && ast.mark?.range == last.node.ast.range)
        _ = ast.editGraph { $0.focus(true) }
        #expect(ast.mark?.wavy == true)
    }
    @Test func malformedAstThrowsBoundedSourceErrorInsteadOfInventingNodes() {
        do {
            _ = try UIRowAst.parse("const value = @")
            Issue.record("Expected syntax error")
        } catch let error as UIRowAst.ParseError { #expect(error.offset == 14) } catch {
            Issue.record("Unexpected error")
        }
        do {
            _ = try UIRowAst.parse("if (a) ")
            Issue.record("Expected missing statement")
        } catch let error as UIRowAst.ParseError { #expect(error.offset == 7) } catch {
            Issue.record("Unexpected error")
        }
    }
}
