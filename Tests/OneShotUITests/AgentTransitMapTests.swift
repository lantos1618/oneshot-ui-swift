import Foundation
import Testing
import OneShotUI

struct AgentTransitMapTests {
    @Test func fixedSourceRoutesAndStationArcPositionsMatchCanonicalMap() throws {
        #expect(UIAgentTransitMap.width == 1000 && UIAgentTransitMap.canvasHeight == 720)
        #expect(
            UIAgentTransitMap.lineIDs == [
                "research", "payments", "approvals", "evals", "memory", "index",
            ])
        #expect(UIAgentTransitMap.length("research") == 770)
        #expect(UIAgentTransitMap.length("approvals") == 630)
        #expect(UIAgentTransitMap.length("memory") == 250)
        #expect(
            abs(
                UIAgentTransitMap.length("payments")!
                    - (180 * sqrt(2) + 60 + 200 * sqrt(2) + 190 + 200)) < 0.000001)
        #expect(UIAgentTransitMap.stationPosition(line: "research", station: "Research") == 180)
        #expect(UIAgentTransitMap.stationPosition(line: "research", station: "Analyst") == 375)
        #expect(UIAgentTransitMap.stationPosition(line: "approvals", station: "Product") == 240)
        #expect(UIAgentTransitMap.stationPosition(line: "approvals", station: "Finance") == 500)
        #expect(UIAgentTransitMap.stationPosition(line: "memory", station: "Index") == 90)
        #expect(UIAgentTransitMap.stationPosition(line: "memory", station: "Recall") == 160)
        #expect(UIAgentTransitMap.stationPosition(line: "evals", station: "Finance") == nil)
        #expect(UIAgentTransitMap.route("research")?.color == .hex(0x7B78D8))
        let point = try #require(UIAgentTransitMap.point(on: "payments", distance: 180 * sqrt(2)))
        #expect(abs(point.x - 250) < 0.000001 && abs(point.y - 300) < 0.000001)
        #expect(abs(point.angle - Double.pi / 4) < 0.000001)
    }
    @Test func projectionAndSubpathKeepAllSourceBendsAndClampEndpoints() throws {
        #expect(UIAgentTransitMap.nearest(on: "research", to: .init(445, 315)) == 375)
        let path = UIAgentTransitMap.subpath(
            line: "payments", from: 0, to: UIAgentTransitMap.length("payments")!)
        #expect(path == UIAgentTransitMap.route("payments")?.points)
        #expect(
            UIAgentTransitMap.subpath(line: "payments", from: 500, to: 100)
                == UIAgentTransitMap.subpath(line: "payments", from: 100, to: 500))
        let before = try #require(UIAgentTransitMap.point(on: "research", distance: -100)),
            after = try #require(UIAgentTransitMap.point(on: "research", distance: 10000))
        #expect(before.x == 70 && before.y == 300 && after.x == 840 && after.y == 300)
        #expect(UIAgentTransitMap.segments.count == 17)
        #expect(
            UIAgentTransitMap.segments.allSatisfy {
                $0.from < $0.to && UIAgentTransitMap.length($0.line)! + 0.1 >= $0.to
            })
    }
    @Test func loopQuarterTurnsAndStationPositionsAreExactAndWrapBothDirections() throws {
        let length = try #require(UIAgentTransitMap.length("index"))
        let expected = [UIStatePoint(250, 140), .init(342, 48), .init(434, 140), .init(342, 232)]
        for i in 0..<4 {
            let position = try #require(
                UIAgentTransitMap.point(on: "index", distance: Double(i) * length / 4))
            #expect(hypot(position.x - expected[i].x, position.y - expected[i].y) < 0.000001)
        }
        #expect(
            abs(UIAgentTransitMap.stationPosition(line: "index", station: "Embed")! - length / 4)
                < 0.000001)
        #expect(
            abs(UIAgentTransitMap.stationPosition(line: "index", station: "Cache")! - length / 2)
                < 0.000001)
        #expect(
            abs(
                UIAgentTransitMap.stationPosition(line: "index", station: "Refresh")! - length
                    * 0.75) < 0.000001)
        let negative = try #require(UIAgentTransitMap.point(on: "index", distance: -length / 4))
        #expect(abs(negative.x - 342) < 0.000001 && abs(negative.y - 232) < 0.000001)
    }
    @Test func trainHasSourceDimensionsPhaseSpeedAndContinuousLaps() {
        let length = UIAgentTransitMap.length("index")!, lap = length / 70
        let initial = UIAgentTransitMap.train(at: 0), oneLap = UIAgentTransitMap.train(at: lap)
        #expect(initial.length == 24 && initial.thickness == 8)
        #expect(
            abs(initial.position.x - oneLap.position.x) < 0.000001
                && abs(initial.position.y - oneLap.position.y) < 0.000001)
        #expect(abs(hypot(initial.position.x - 342, initial.position.y - 140) - 92) < 0.000001)
        #expect(abs(initial.position.angle - (2.1 * Double.pi + Double.pi / 2)) < 0.000001)
        let crossing = lap * 0.45, atIndex = UIAgentTransitMap.train(at: crossing)
        #expect(
            abs(atIndex.position.x - 250) < 0.000001 && abs(atIndex.position.y - 140) < 0.000001)
        let before = UIAgentTransitMap.train(at: crossing - 0.000001),
            after = UIAgentTransitMap.train(at: crossing + 0.000001)
        #expect(
            hypot(before.position.x - after.position.x, before.position.y - after.position.y)
                < 0.001)
        #expect(
            UIAgentTransitMap.train(at: 10, reducedMotion: true).position.x
                == UIAgentTransitMap.train(at: 10).position.x)
    }
    @Test func narrowViewportKeepsSourceMinimumAndClampsHorizontalOffset() {
        for width in [294.0, 390, 820, 1000] {
            let height = UIAgentTransitMap.height(width: width), rect = Rect(10, 20, width, height)
            let layout = UIAgentTransitMap.layout(in: rect, horizontalOffset: 100000)
            #expect(layout.mapFrame.width == (width < 640 ? 820 : width))
            #expect(abs(layout.mapFrame.height - layout.mapFrame.width * 0.72) < 0.000001)
            #expect(layout.horizontalOffset == layout.maximumHorizontalScroll)
            #expect(rect.contains(layout.viewport))
            #expect(layout.legend.allSatisfy { rect.contains($0.rect) })
            #expect(layout.legend.count == 7 && layout.legendHeight > 0)
            #expect(abs(layout.recommendedHeight - height) < 0.000001)
        }
        #expect(
            UIAgentTransitMap.layout(in: Rect(0, 0, 390, 700), horizontalOffset: -20)
                .horizontalOffset == 0)
        #expect(UIAgentTransitMap.layout(in: Rect(0, 0, 1000, 800)).maxHorizontalOffset == 0)
    }
    @Test func sourceZonesAndLayersDrawNativeCommandsWithOneAccessibleGroup() {
        let overlay = UIAgentTransitMap.Overlay(
            tokens: [.init(id: "job1", number: 1, line: "research", distance: 375, queued: true)],
            marks: [
                .init(
                    line: "approvals", station: "Human", visits: 3, waitingCount: 2,
                    approvalFraction: 0.6),
                .init(line: "research", station: "Analyst", visits: 7, queuedCount: 4),
            ], heat: [.init(segmentID: "research:1", level: 2)])
        let rect = Rect(0, 0, 1000, UIAgentTransitMap.height(width: 1000))
        var list = DrawingList<ControlAction>(width: rect.width, height: rect.height)
        UIAgentTransitMap.draw(
            overlay, id: "agent.transit", in: rect, clock: 1, selectedStation: "Human",
            focused: true, into: &list)
        #expect(list.hits.first?.accessibilityRole == .group)
        #expect(list.hits.first?.accessibilityLabel?.contains("2 waiting for approval") == true)
        #expect(
            list.hits.dropFirst().allSatisfy {
                $0.accessibilityHidden == true && rect.contains($0.rect)
            })
        #expect(list.hits.contains { $0.value == "agent.transit.station.Research" })
        #expect(list.hits.contains { $0.value == "agent.transit.line.index" })
        #expect(
            list.commands.contains {
                if case .fill(let r, _) = $0 { return r == Rect(40, 30, 520, 210) }
                return false
            })
        #expect(
            list.commands.contains {
                if case .text(_, let text, _, _, _) = $0 { return text == "+4" }
                if case .centerText(_, let text, _, _, _) = $0 { return text == "+4" }
                return false
            })
        #expect(
            list.commands.contains {
                if case .arc(let r, _, _, let width, _) = $0 {
                    return r == Rect(623, 43, 34, 34) && width == 4
                }
                return false
            })
        for number in ["7", "1"] {
            #expect(
                list.commands.contains {
                    guard case .centerText(let bounds, let value, _, _, _) = $0, value == number
                    else { return false }
                    return abs(bounds.x + bounds.width / 2 - 445) < 0.001
                        && abs(bounds.y + bounds.height / 2 - 300) < 0.001
                })
        }
    }
    @Test func clippedNarrowMapAndReducedMotionRemainFinite() {
        let overlay = UIAgentTransitMap.Overlay(
            tokens: [
                .init(id: "bad", number: 2, line: "unknown", distance: .infinity),
                .init(id: "ok", number: 3, line: "index", distance: .nan, small: true),
            ], marks: [.init(line: "memory", station: "Recall", waiting: true)])
        for offset in [0.0, 430] {
            let rect = Rect(10, 20, 390, UIAgentTransitMap.height(width: 390))
            var list = DrawingList<ControlAction>(width: 390, height: rect.height)
            UIAgentTransitMap.draw(
                overlay, id: "map", in: rect, clock: .nan, reducedMotion: true,
                horizontalOffset: offset, into: &list)
            #expect(list.hits.allSatisfy { rect.contains($0.rect) })
            #expect(
                list.commands.allSatisfy { command in
                    switch command {
                    case .line(let a, let b, let c, let d, let width, _):
                        return [a, b, c, d, width].allSatisfy(\.isFinite)
                    case .arc(let r, let a, let b, let width, _):
                        return [r.x, r.y, r.width, r.height, a, b, width].allSatisfy(\.isFinite)
                    case .text(let r, _, let size, _, _), .rightText(let r, _, let size, _, _),
                        .centerText(let r, _, let size, _, _):
                        return [r.x, r.y, r.width, r.height, size].allSatisfy(\.isFinite)
                    default: return true
                    }
                })
        }
        #expect(UIAgentTransitMap.point(on: "unknown", distance: 0) == nil)
        #expect(UIAgentTransitMap.nearest(on: "research", to: .init(.nan, 0)) == nil)
        #expect(UIAgentTransitMap.height(width: .nan) == 0)
    }
}
