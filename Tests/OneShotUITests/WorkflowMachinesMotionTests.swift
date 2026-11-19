import Foundation
import Testing
import OneShotUI

struct WorkflowMachinesMotionTests {
    private func log(_ n: Int) -> UIWorkflowMachinesState.Log {
        .init(sequence: n, jobID: n, name: "Caller", text: "Event \(n)")
    }
    @Test func nodeEntranceStaggersOnceAndActiveStateTransitionsSettleAtFiniteDeadlines() {
        var m = UIWorkflowMachinesMotion()
        let idle: [UIWorkflowMachinesMotion.NodeInput] = [
            .init("first", inView: true, count: 0), .init("second", inView: true, count: 0),
            .init("offscreen", inView: false, count: 0),
        ]
        m.update(nodes: idle, queue: [], logs: [], at: 0, visible: true, reducedMotion: false)
        #expect(m.node("first").opacity == 0 && m.node("second").opacity == 0)
        m.update(nodes: idle, queue: [], logs: [], at: 0.03, visible: true, reducedMotion: false)
        #expect(
            m.node("first").opacity > 0 && m.node("second").opacity == 0
                && m.node("offscreen").opacity == 0)
        m.update(nodes: idle, queue: [], logs: [], at: 0.4, visible: true, reducedMotion: false)
        #expect(m.node("first").opacity == 1 && m.node("second").opacity == 1 && !m.isAnimating)
        let active: [UIWorkflowMachinesMotion.NodeInput] = [
            .init("first", inView: true, count: 2), idle[1], idle[2],
        ]
        m.update(nodes: active, queue: [], logs: [], at: 0.5, visible: true, reducedMotion: false)
        #expect(m.node("first").count == 2 && m.node("first").activeLevel == 0)
        m.update(nodes: active, queue: [], logs: [], at: 0.625, visible: true, reducedMotion: false)
        #expect(m.node("first").activeLevel > 0 && m.node("first").activeLevel < 1)
        m.update(nodes: active, queue: [], logs: [], at: 0.75, visible: true, reducedMotion: false)
        #expect(m.node("first").activeLevel == 1 && !m.isAnimating)
        var scrolled = active
        scrolled[2] = .init("offscreen", inView: true, count: 0)
        m.update(nodes: scrolled, queue: [], logs: [], at: 1, visible: true, reducedMotion: false)
        #expect(m.node("offscreen").opacity == 0 && m.node("first").opacity == 1)
        m.update(nodes: scrolled, queue: [], logs: [], at: 1.5, visible: true, reducedMotion: false)
        #expect(m.node("offscreen").opacity == 1 && !m.isAnimating)
    }
    @Test func queueUsesPopSpringAndLogsKeepBoundedEntryLayoutAndExitPoses() {
        var m = UIWorkflowMachinesMotion()
        m.update(nodes: [], queue: [1], logs: [log(1)], at: 0, visible: true, reducedMotion: false)
        #expect(m.queue(1) == .init(opacity: 0, scale: 0.8) && m.rows.first?.pose.opacity == 1)
        m.update(
            nodes: [], queue: [1], logs: [log(1)], at: 0.12, visible: true, reducedMotion: false)
        #expect(m.queue(1).scale > 1 && m.queue(1).opacity == 1)
        m.update(
            nodes: [], queue: [1], logs: [log(2), log(1)], at: 0.15, visible: true,
            reducedMotion: false)
        #expect(m.rows.first?.pose == .init(opacity: 0, offsetY: -6))
        #expect(m.rows.first { $0.item.sequence == 1 }?.pose.offsetY == 0)
        m.update(
            nodes: [], queue: [1], logs: [log(2), log(1)], at: 0.2, visible: true,
            reducedMotion: false)
        #expect(
            (m.rows.first?.pose.opacity ?? 0) > 0
                && (m.rows.first { $0.item.sequence == 1 }?.pose.offsetY ?? 0) > 0)
        m.update(
            nodes: [], queue: [1], logs: [log(2), log(1)], at: 0.5, visible: true,
            reducedMotion: false)
        #expect(m.queue(1) == .init() && m.rows.first?.pose == .init() && !m.isAnimating)
        let five = Array((3...7).reversed()).map(log)
        m.update(nodes: [], queue: [1], logs: five, at: 0.6, visible: true, reducedMotion: false)
        #expect(
            m.rows.filter(\.exiting).count == 2
                && m.rows.filter(\.exiting).allSatisfy { $0.pose.opacity == 1 })
        m.update(nodes: [], queue: [1], logs: five, at: 0.65, visible: true, reducedMotion: false)
        #expect(m.rows.filter(\.exiting).allSatisfy { $0.pose.opacity > 0 && $0.pose.opacity < 1 })
        m.update(nodes: [], queue: [1], logs: five, at: 0.91, visible: true, reducedMotion: false)
        #expect(m.rows.count == 5 && !m.rows.contains(where: \.exiting))
        for n in 8...25 {
            m.update(
                nodes: [], queue: [1], logs: Array((n - 4...n).reversed()).map(log), at: 1,
                visible: true, reducedMotion: false)
        }
        #expect(
            m.rows.filter { !$0.exiting }.count == 5 && m.rows.filter(\.exiting).count <= 5
                && m.rows.count <= 10)
        m.update(
            nodes: [], queue: [1], logs: Array((21...25).reversed()).map(log), at: 1.3,
            visible: true, reducedMotion: false)
        #expect(m.rows.count == 5 && m.rows.allSatisfy { $0.pose.opacity == 1 } && !m.isAnimating)
    }
    @Test func hiddenAndReducedMotionSettleWithoutReplayingAndRejectNonfiniteTime() {
        var m = UIWorkflowMachinesMotion()
        let node: [UIWorkflowMachinesMotion.NodeInput] = [.init("a", inView: true, count: 0)]
        m.update(
            nodes: node, queue: [1], logs: [log(1)], at: 0, visible: true, reducedMotion: false)
        m.update(
            nodes: node, queue: [1], logs: [log(2), log(1)], at: 0.05, visible: true,
            reducedMotion: false)
        m.update(
            nodes: node, queue: [1], logs: [log(2), log(1)], at: 0.06, visible: false,
            reducedMotion: false)
        #expect(
            !m.isAnimating && m.nextDeadline == nil && m.node("a").opacity == 1
                && m.queue(1) == .init())
        m.update(
            nodes: node, queue: [1], logs: [log(2), log(1)], at: 100, visible: true,
            reducedMotion: false)
        #expect(!m.isAnimating && m.rows.allSatisfy { $0.pose.opacity == 1 })
        m.update(
            nodes: node, queue: [1, 2], logs: [log(3), log(2), log(1)], at: 101, visible: true,
            reducedMotion: true)
        #expect(!m.isAnimating && m.queue(2) == .init() && m.rows.first?.pose == .init())
        let pose = m.node("a")
        m.update(nodes: [], queue: [], logs: [], at: .nan, visible: true, reducedMotion: false)
        #expect(m.node("a") == pose)
    }
    @Test func actualDrawCommandsSampleQueuePopNodeFadeAndLogLayoutWithoutGeometryRebuild() throws {
        let graph = try UIWorkflowMachinesGraph([
            .init(
                "caller",
                .init(
                    name: "Caller", event: "caller.event", start: "start",
                    states: [
                        .init(
                            "start",
                            .init(
                                line: "caller", station: "Entry", label: "Entry",
                                next: .state("work"))),
                        .init(
                            "work",
                            .init(
                                line: "caller", station: "Worker", label: "Work", work: 0.2,
                                next: .state("done"), guardLabel: "Complete")),
                    ]))
        ])
        var s = try UIWorkflowMachinesState(
            graph: graph, order: [],
            options: .init(maxJobs: 0, speed: 1, lap: (0, 0), travelTime: { _, _, _ in 0 }))
        let r = Rect(0, 0, 940, s.recommendedHeight(width: 940)), revision = s.layoutRevision
        s.prepare(in: r, viewport: r, at: 0)
        s.updateEngine { $0.enqueue(event: "caller.event", from: "host") }
        func draw(_ s: UIWorkflowMachinesState) -> DrawingList<ControlAction> {
            var list = DrawingList<ControlAction>(width: r.width, height: r.height)
            s.draw(into: &list)
            return list
        }
        func badge(_ list: DrawingList<ControlAction>) -> (Rect, Ink)? {
            list.commands.compactMap {
                if case .centerText(let rect, "caller.event", _, let ink, _) = $0 {
                    return (rect, ink)
                }
                return nil
            }.first
        }
        let start = draw(s), badgeStart = try #require(badge(start))
        s.advance(at: 0.12)
        let pop = draw(s), badgePop = try #require(badge(pop))
        #expect(badgeStart.1.a == 0 && badgePop.1.a == 1 && badgePop.0.width > badgeStart.0.width)
        let nodeAlpha: (DrawingList<ControlAction>) -> Double? = {
            $0.commands.compactMap { command in
                if case .styledText(_, let runs, _, _) = command, runs.first?.text == "Entry" {
                    return runs.first?.ink.a
                }
                return nil
            }.first
        }
        #expect(nodeAlpha(start) == 0 && (nodeAlpha(pop) ?? 0) > 0)
        s.advance(at: 0.3)
        s.updateEngine {
            $0.maxJobs = 1
            $0.tick(0)
        }
        s.advance(at: 0.7)
        s.advance(at: 0.71)
        s.advance(at: 1)
        let before = draw(s),
            oldBefore = try #require(s.motion.rows.first { $0.item.text.contains("started") })
        s.advance(at: 1.05)
        let moving = draw(s),
            oldMoving = try #require(s.motion.rows.first { $0.item.text.contains("started") })
        #expect(
            oldMoving.pose.offsetY > oldBefore.pose.offsetY
                && s.motion.rows.contains { $0.pose.opacity > 0 && $0.pose.opacity < 1 })
        #expect(try canonicalTestJSON(before) != canonicalTestJSON(moving))
        #expect(
            s.layoutRevision == revision && s.motion.rows.count <= 10
                && moving.commands.count < 1500)
        s.advance(at: 2)
        #expect(!s.isAnimating && s.motion.rows.allSatisfy { $0.pose.opacity == 1 })
    }
}
