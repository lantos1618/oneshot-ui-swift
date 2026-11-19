import Foundation
import CoreText
import Testing
import OneShotUI

struct OrgChartTests {
    private func root() -> UIOrgChart.Node {
        .init(
            "root", "Root Person", role: "CEO",
            children: [
                .init(
                    "manager", "Team Lead", role: "Manager",
                    children: [
                        .init("a", "A Person", role: "Engineer"),
                        .init("b", "B Person", role: "Designer"),
                    ]), .init("solo", "Solo Person", role: "Specialist"),
            ])
    }
    private func model(closed: Set<String> = [], height: Double = 420) -> UIOrgChart {
        UIOrgChart(root: root(), defaultCollapsed: closed, height: height)
    }
    private func placement(_ m: UIOrgChart, _ id: String) -> UIOrgChart.Placement? {
        m.placements.first { $0.id == id }
    }
    private func atoms(_ commands: [DrawCommand]) -> [DrawCommand] {
        commands.flatMap { command in
            if case .layer(let layer) = command { return atoms(layer.commands) }
            return [command]
        }
    }
    private func buffer(_ m: UIOrgChart, in bounds: Rect) -> DrawingList<ControlAction> {
        var list = DrawingList<ControlAction>(width: 1600, height: 1000)
        m.draw(in: bounds, into: &list)
        return list
    }
    @Test func tidyLeavesParentsAndHiddenDescendantsMatchSourceConstants() throws {
        var m = model()
        m.prepare(width: 900)
        #expect(m.allNodeIDs == ["root", "manager", "a", "b", "solo"] && m.treeWidth == 554)
        #expect(
            placement(m, "a")?.x == 0 && placement(m, "b")?.x == 192
                && placement(m, "manager")?.x == 96 && placement(m, "solo")?.x == 384
                && placement(m, "root")?.x == 240)
        #expect(
            placement(m, "root")?.y == 20 && placement(m, "manager")?.y == 130
                && placement(m, "a")?.y == 240)
        m.advance(at: 0, visible: true, reducedMotion: true)
        let folded = m.toggle("manager", at: 0)
        #expect(folded && m.treeWidth == 362 && m.visibleNodeIDs == ["root", "manager", "solo"])
        #expect(
            placement(m, "a")?.x == placement(m, "manager")?.x
                && placement(m, "a")?.y == placement(m, "manager")?.y
                && placement(m, "a")?.shown == false)
        #expect(
            m.directReportCount("root") == 2 && m.descendantCount("root") == 4
                && m.descendantCount("manager") == 2)
    }
    @Test func fitFloorActualSizeAndInitialAndFitOnlyRecenteringAreAuthored() throws {
        var m = model()
        m.prepare(width: 294, viewportWidth: 390)
        m.advance(at: 0, visible: true, reducedMotion: true)
        #expect(m.fit && m.targetScale == 0.55 && m.scale == 0.55 && m.showsFitControl)
        #expect(abs(m.scrollX - m.maximumScroll.x / 2) < 1e-9)
        let bounds = Rect(20, 30, 294, m.contentSize.height), actual = m.toggleFit(at: 0)
        #expect(actual && !m.fit && m.scale == 1 && abs(m.scrollX - m.maximumScroll.x / 2) < 1e-9)
        let moved = m.scrollResult(by: 0, horizontal: 40, in: bounds, at: 0), old = m.scrollX
        let collapsed = m.toggle("manager", at: 0)
        #expect(moved.handled && collapsed && m.scrollX == min(old, m.maximumScroll.x))
        let fitted = m.toggleFit(at: 0)
        #expect(fitted && m.fit && abs(m.scrollX - m.maximumScroll.x / 2) < 1e-9)
        var wide = model()
        wide.prepare(width: 1600)
        wide.advance(at: 0, visible: true, reducedMotion: true)
        #expect(wide.scale == 1 && !wide.showsFitControl && wide.scrollX == 0)
        let absent = wide.toggleFit(at: 1)
        #expect(!absent && wide.lastTime == 0)
    }
    @Test func sourceContentBoxAndFixedHeightGeometryDoNotGrowWithHierarchy() throws {
        var m = model()
        m.prepare(width: 900, viewportWidth: 1000)
        let g = try #require(m.layout(in: Rect(10, 20, 900, m.contentSize.height)))
        #expect(g.canvas.height == 420 && g.viewport.width == 898 && g.viewport.height == 418)
        #expect(abs(m.targetScale - min(1, max(0.55, (898 - 26) / 554))) < 1e-12)
        #expect(m.contentSize.height == 458)
        m.prepare(width: 294, viewportWidth: 390, coarse: true)
        #expect(m.contentSize.height == 464)
    }
    @Test func badgesUseDirectReportsWhenOpenAndAllDescendantsWhenClosed() throws {
        var m = model()
        m.prepare(width: 900)
        m.advance(at: 0, visible: true, reducedMotion: true)
        let bounds = Rect(0, 0, 900, m.contentSize.height)
        let open = buffer(m, in: bounds)
        #expect(
            open.hits.first { $0.value == "orgchart.node.root" }?.accessibilityLabel
                == "2 reports, collapse Root Person’s team")
        let folded = m.activate("orgchart.node.root", at: 0)
        #expect(folded && m.closed.contains("root"))
        let closed = buffer(m, in: bounds)
        #expect(
            closed.hits.first { $0.value == "orgchart.node.root" }?.accessibilityLabel
                == "+4 hidden, expand Root Person’s team")
        #expect(
            closed.hits.first { $0.value == "orgchart.node.root" }?.accessibilityExpanded == false)
        #expect(
            atoms(closed.commands).contains {
                if case .styledText(_, let runs, _, _) = $0 {
                    return runs.map(\.text).joined() == "+4"
                }
                return false
            })
        #expect(
            closed.hits.first { $0.value == "orgchart.node.manager" }?.accessibilityHidden == true)
    }
    @Test func sourceKeyboardOnlyActivatesButtonsAndReservedModifiersDoNothing() {
        var m = model(closed: ["manager"])
        m.prepare(width: 294)
        m.advance(at: 0, visible: true, reducedMotion: true)
        let reserved = m.key(.enter, focused: "orgchart.node.manager", at: 1, modifiers: .command)
        #expect(!reserved && m.closed.contains("manager") && m.lastTime == 0)
        let open = m.key(.space, focused: "orgchart.node.manager", at: 0)
        #expect(open && !m.closed.contains("manager"))
        let leaf = m.activate("orgchart.node.a", at: 1), emptyExpand = m.expandAll(at: 1)
        #expect(!leaf && !emptyExpand && m.lastTime == 0)
    }
    @Test func connectorEntranceAndFoldTransitionsFinishWithoutContinuousIdleClock() throws {
        var m = model()
        m.prepare(width: 900)
        m.advance(at: 0, visible: true)
        #expect(m.connectorProgress == 0 && m.isAnimating && m.nextDeadline == nil)
        m.advance(at: 0.099, visible: true)
        #expect(m.connectorProgress == 0)
        m.advance(at: 0.35, visible: true)
        #expect(m.connectorProgress > 0 && m.connectorProgress < 1)
        m.advance(at: 0.6, visible: true)
        #expect(m.connectorProgress == 1 && !m.isAnimating)
        let bounds = Rect(0, 0, 900, m.contentSize.height),
            before = try #require(m.layout(in: bounds)?.nodes["root"])
        let folded = m.toggle("manager", at: 1)
        #expect(folded && m.connectorProgress == 0 && m.isAnimating)
        let start = try #require(m.layout(in: bounds)?.nodes["root"])
        #expect(start == before)
        m.advance(at: 1.2, visible: true)
        let midway = try #require(m.layout(in: bounds)?.nodes["root"])
        #expect(midway != before && m.isAnimating)
        m.advance(at: 1.6, visible: true)
        #expect(!m.isAnimating && m.connectorProgress == 1)
    }
    @Test func connectorsEndAtTheSourceChildTopAndStartBelowTheCountBadge() throws {
        var m = model()
        m.prepare(width: 900)
        m.advance(at: 0, visible: true, reducedMotion: true)
        let bounds = Rect(20, 30, 900, m.contentSize.height),
            g = try #require(m.layout(in: bounds)), list = buffer(m, in: bounds)
        let lines = list.commands.compactMap { command -> (Double, Double, Double, Double)? in
            if case .line(let x, let y, let a, let b, _, _) = command { return (x, y, a, b) }
            return nil
        }
        let manager = try #require(g.nodes["manager"]), root = try #require(g.nodes["root"])
        #expect(
            lines.contains {
                abs($0.2 - manager.x - manager.width / 2) < 1e-9 && abs($0.3 - manager.y) < 1e-9
            })
        #expect(
            lines.contains {
                abs($0.0 - root.x - root.width / 2) < 1e-9
                    && abs($0.1 - root.y - root.height - 12 * g.scale) < 1e-9
            })
        #expect(!lines.isEmpty)
    }
    @Test func hiddenAndReducedMotionSettleFlightsButPreserveUncontrolledFoldAndFit() {
        var m = model(closed: ["manager"])
        m.prepare(width: 294)
        m.advance(at: 0, visible: true)
        let actual = m.toggleFit(at: 0.2), open = m.toggle("manager", at: 0.2)
        m.advance(at: 0.21, visible: false)
        #expect(actual && open && !m.isAnimating && !m.fit && m.closed.isEmpty && m.scale == 1)
        m.advance(at: 500, visible: false)
        m.advance(at: 501, visible: true, reducedMotion: true)
        #expect(!m.isAnimating && m.connectorProgress == 1 && m.nextDeadline == nil)
    }
    @Test func internalWheelScrollContainsHorizontalEdgesAndReturnsActualVerticalRemainder() {
        var m = model(height: 160)
        m.prepare(width: 294)
        m.advance(at: 0, visible: true, reducedMotion: true)
        let bounds = Rect(0, 0, 294, m.contentSize.height), revision = m.geometryRevision
        let result = m.scrollResult(by: 1000, horizontal: 1000, in: bounds, at: 0)
        #expect(
            result.consumedVertical > 0
                && result.remainderVertical == 1000 - result.consumedVertical)
        #expect(
            result.remainderHorizontal == 0
                && result.containedHorizontal == 1000 - result.consumedHorizontal)
        let edge = m.scrollResult(by: 0, horizontal: 5, in: bounds, at: 0)
        #expect(edge.handled && edge.consumedHorizontal == 0 && edge.containedHorizontal == 5)
        #expect(m.geometryRevision == revision)
    }
    @Test func primaryMousePanCapturesButTouchAndBadgeStartsRemainNative() throws {
        var m = model()
        m.prepare(width: 294)
        m.advance(at: 0, visible: true, reducedMotion: true)
        let bounds = Rect(20, 30, 294, m.contentSize.height),
            g = try #require(m.layout(in: bounds)), x = g.viewport.x + g.viewport.width / 2,
            y = g.viewport.y + 3
        let touch = m.beginPan(x: x, y: y, in: bounds, at: 1, touch: true),
            right = m.beginPan(x: x, y: y, in: bounds, at: 1, button: 1)
        #expect(!touch && !right && m.lastTime == 0)
        let badge = try #require(g.badges["root"]),
            bad = m.beginPan(
                x: badge.x + badge.width / 2, y: badge.y + badge.height / 2, in: bounds, at: 0)
        #expect(!bad)
        let began = m.beginPan(x: x, y: y, in: bounds, at: 0), old = m.scrollX,
            moved = m.pan(x: x - 20, y: y - 10, at: 0)
        #expect(began && moved && m.isPanning && m.scrollX == min(old + 20, m.maximumScroll.x))
        m.endPan(at: 0, cancelled: true)
        let effects = m.takeEffects()
        #expect(!m.isPanning && effects == [.capturePointer(true), .capturePointer(false)])
        m.endPan(at: 0)
        let repeated = m.takeEffects()
        #expect(repeated.isEmpty)
    }
    @Test func offscreenCountButtonsRetainRawAxAndKeyboardRevealAnchors() throws {
        var m = model()
        m.prepare(width: 80)
        m.advance(at: 0, visible: true, reducedMotion: true)
        let bounds = Rect(20, 30, 80, m.contentSize.height), list = buffer(m, in: bounds),
            navigation = m.navigationCandidates(list.hits, in: bounds)
        #expect(list.hits.filter { $0.value.hasPrefix("orgchart.group.") }.count == 5)
        #expect(navigation.filter { $0.value.hasPrefix("orgchart.node.") }.count == 2)
        #expect(navigation.first { $0.value == "orgchart.node.manager" }?.acceptsInput == true)
        m.focus("orgchart.node.manager", in: bounds, at: 0)
        let badge = try #require(m.layout(in: bounds)?.badges["manager"]),
            viewport = try #require(m.layout(in: bounds)?.viewport)
        #expect(
            viewport.contains(badge, tolerance: 0.001) && m.focusedID == "orgchart.node.manager")
    }
    @Test func drawAndRepeatedMeasureReuseCachesAndRejectInvalidClockBeforeAnyMutation() throws {
        var m = model()
        m.prepare(width: 900)
        m.advance(at: 5, visible: true, reducedMotion: true)
        let bounds = Rect(20, 30, 900, m.contentSize.height), revision = m.geometryRevision,
            first = buffer(m, in: bounds), second = buffer(m, in: bounds)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(try encoder.encode(first) == encoder.encode(second))
        for _ in 0..<20 { m.prepare(width: 900) }
        let stale = m.toggle("manager", at: 4), nan = m.toggleFit(at: .nan)
        m.focus("orgchart.node.manager", in: Rect(.nan, 0, 900, 100), at: 6)
        m.advance(at: .infinity, visible: false)
        m.prepare(width: .nan)
        #expect(
            !stale && !nan && m.lastTime == 5 && m.closed.isEmpty && m.focusedID == nil
                && m.geometryRevision == revision)
    }
    @Test func measuredLongLabelsFitDrawnBoldAndRegularFacesAndAvatarSplitMatchesSource() throws {
        let long = UIOrgChart.Node(
            "root", "Alex  Lee with a very long name", role: "A very long role that must truncate")
        var m = UIOrgChart(root: long)
        m.prepare(width: 600)
        m.advance(at: 0, visible: true, reducedMotion: true)
        let list = buffer(m, in: Rect(0, 0, 600, m.contentSize.height))
        #expect(
            atoms(list.commands).contains {
                if case .centerText(_, let text, _, _, _) = $0 { return text == "A" }
                return false
            })
        let commands = atoms(list.commands)
        let names = commands.compactMap { command -> (Rect, [StyledTextRun], Double, Bool)? in
            if case .styledText(let rect, let runs, let size, let mono) = command,
                runs.first?.style?.bold == true {
                return (rect, runs, size, mono)
            }
            return nil
        }
        let roles = commands.compactMap { command -> (Rect, String, Double, Bool)? in
            if case .text(let rect, let text, let size, _, let mono) = command,
                text.hasPrefix("A very long role") {
                return (rect, text, size, mono)
            }
            return nil
        }
        let name = try #require(names.first), role = try #require(roles.first)
        let nameText = name.1.map(\.text).joined()
        #expect(nameText.hasPrefix("Alex") && nameText.hasSuffix("…"))
        #expect(role.1.hasSuffix("…"))
        let labels = [name, (role.0, [StyledTextRun(role.1, .muted)], role.2, role.3)]
        for (rect, runs, size, mono) in labels {
            let line = CTLineCreateWithAttributedString(
                TextTypography.attributed(runs, size: size, mono: mono))
            #expect(CTLineGetTypographicBounds(line, nil, nil, nil) <= rect.width + 0.001)
        }
    }
    @Test func rootReplacementPreservesDefaultClosedStateAndInvalidInputIsBounded() {
        var m = model(closed: ["manager", "unknown"])
        m.prepare(width: 900)
        m.advance(at: 0, visible: true, reducedMotion: true)
        m.replaceRoot(root(), at: 1)
        #expect(m.closed == ["manager", "unknown"] && m.canExpandAll)
        let expanded = m.expandAll(at: 1)
        #expect(expanded && m.closed.isEmpty)
        let duplicate = UIOrgChart(
            root: .init(
                "root", "Root", role: "",
                children: [.init("x", "First", role: ""), .init("x", "Second", role: "")]))
        #expect(duplicate.allNodeIDs == ["root", "x"] && duplicate.issues == [.duplicateID("x")])
        let many = UIOrgChart(
            root: .init(
                "root", "Root", role: "",
                children: (0..<5000).map { .init("n\($0)", "Person", role: "") }))
        #expect(
            many.allNodeIDs.count == UIOrgChart.maximumNodes && many.issues.contains(.nodeLimit))
    }
}
