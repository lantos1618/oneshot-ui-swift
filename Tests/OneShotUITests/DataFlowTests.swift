import Foundation
import Testing
import OneShotUI

struct DataFlowTests {
    func flow(rate: Double = 480, share: Double = 1, simulate: Bool = false, seed: UInt64 = 7)
        -> UIDataFlow
    {
        UIDataFlow(
            sources: [.init("Source", icon: .database, rate: rate)],
            targets: [.init("Destination", icon: .warehouse, share: share)], simulate: simulate,
            seed: seed)
    }
    func advance(
        _ model: inout UIDataFlow, from: Double = 0, seconds: Double, step: Double = 1.0 / 60,
        reduced: Bool = false
    ) {
        let count = Int((seconds / step).rounded())
        for i in 1...max(1, count) {
            model.advance(at: from + Double(i) * step, visible: true, reducedMotion: reduced)
        }
    }
    @Test func initialControlledNumbersAndOneSecondPublishedStatsAreDistinctFromLiveParticles() {
        var model = flow()
        model.prepare(width: 960)
        model.advance(at: 0, visible: true)
        #expect(model.metricStrings == ["0", "0", "0"] && model.nextDeadline == 1)
        advance(&model, seconds: 0.5)
        #expect(
            !model.particles.isEmpty && model.snapshot.inFlight == 0 && model.shownThroughput == 0)
        advance(&model, from: 0.5, seconds: 0.5)
        #expect(model.snapshot.inFlight == model.particles.count && model.shownThroughput == 480)
        #expect(
            model.snapshot.processed == 0 && model.snapshot.p95 == nil
                && model.metricStrings.count == 3)
        model.synchronize(stats: .init(throughput: 1234.5, p95: 82.5), at: 1)
        #expect(model.metricStrings == ["1,235", "0", String(model.snapshot.inFlight), "83"])
        #expect(model.shownThroughput == 1234.5 && model.shownP95 == 82.5)
    }
    @Test func seedsPersistAndEquivalentFineAndCoarseFrameCadencesProduceTheSameTraffic() {
        var a = flow(seed: 29), b = a
        a.advance(at: 0, visible: true)
        b.advance(at: 0, visible: true)
        advance(&a, seconds: 0.9, step: 1.0 / 60)
        advance(&b, seconds: 0.9, step: 1.0 / 30)
        #expect(
            a.particles == b.particles && a.randomDrawCount == b.randomDrawCount
                && a.simulationSteps == b.simulationSteps)
        var other = flow(seed: 30)
        other.advance(at: 0, visible: true)
        advance(&other, seconds: 0.9)
        #expect(a.particles != other.particles)
        a.prepare(width: 960)
        let draws = a.randomDrawCount, parts = a.particles, steps = a.simulationSteps
        for _ in 0..<10 {
            var list = DrawingList<ControlAction>(width: 1000, height: 800)
            a.draw(in: Rect(20, 40, 960, a.contentSize.height), into: &list)
        }
        #expect(a.randomDrawCount == draws && a.particles == parts && a.simulationSteps == steps)
    }
    @Test func sourceFortyEventCountersAndWeightedTargetsPreserveParticleLifecycle() {
        var model = UIDataFlow(
            sources: [.init("In", icon: .cloud, rate: 480)],
            targets: [
                .init("Zero share", icon: .bell, share: 0),
                .init("All", icon: .warehouse, share: 1),
            ], seed: 99)
        model.advance(at: 0, visible: true)
        advance(&model, seconds: 10)
        #expect(
            model.processedParticles > 0 && model.deliveredParticles[0] == 0
                && model.deliveredParticles[1] > 0)
        #expect(
            model.snapshot.processed % 40 == 0
                && model.snapshot.delivered.allSatisfy { $0 % 40 == 0 })
        #expect(
            model.particles.count <= 120
                && model.particles.allSatisfy {
                    $0.progress >= 0 && $0.progress < 1 && $0.speed >= 0.35 && $0.speed < 0.6
                })
    }
    @Test func finiteMaximumRatesNeverPoisonCapacityDebtOrConvertInfinityToInt() {
        var model = flow(rate: Double.greatestFiniteMagnitude)
        model.advance(at: 0, visible: true)
        let speedChanged = model.setSpeed(3, at: 0)
        advance(&model, seconds: 6)
        #expect(speedChanged && model.particles.count <= 120 && model.snapshot.throughput.isFinite)
        #expect(
            model.particles.allSatisfy { $0.progress.isFinite && $0.speed.isFinite }
                && model.processedParticles > 0)
        model.prepare(width: 960)
        var list = DrawingList<ControlAction>(width: 960, height: 800)
        model.draw(in: Rect(0, 0, 960, model.contentSize.height), into: &list)
        #expect(!list.commands.isEmpty)
    }
    @Test func pauseKeepsFlightsAndStatsButStagesContinueAndThroughputShowsZero() {
        var model = flow()
        model.advance(at: 0, visible: true)
        advance(&model, seconds: 1)
        model.setPaused(true, at: 1)
        let particles = model.particles, stats = model.snapshot, steps = model.simulationSteps
        model.advance(at: 1.81, visible: true)
        #expect(
            model.paused && model.stage == 1 && model.shownThroughput == 0
                && model.particles == particles && model.snapshot == stats
                && model.simulationSteps == steps)
        model.advance(at: 20, visible: true)
        #expect(model.stage == 2 && model.particles == particles && model.nextDeadline == 21.8)
        model.setPaused(false, at: 20)
        model.advance(at: 20.01, visible: true)
        #expect(model.particles == particles && model.nextDeadline == 21)
    }
    @Test func offscreenHasNoDeadlinesOrSimulationCatchupAndReducedClearsOnlyFlights() {
        var model = flow(simulate: true)
        model.advance(at: 0, visible: true)
        advance(&model, seconds: 1)
        model.advance(at: 1, visible: false)
        let parts = model.particles, draws = model.randomDrawCount, stage = model.stage
        model.advance(at: 100, visible: false)
        #expect(
            model.nextDeadline == nil && !model.isAnimating && model.particles == parts
                && model.randomDrawCount == draws && model.stage == stage)
        model.advance(at: 100, visible: true)
        #expect(model.particles == parts && model.nextDeadline == 101)
        model.advance(at: 100.01, visible: true, reducedMotion: true)
        #expect(model.particles.isEmpty && !model.running && model.processedParticles >= 0)
        model.advance(at: 101.01, visible: true, reducedMotion: true)
        #expect(
            model.snapshot.p95 != nil && model.shownThroughput > 0 && model.snapshot.inFlight == 0)
        model.advance(at: 101.81, visible: true, reducedMotion: true)
        #expect(model.stage == (stage + 1) % 4 && model.nextDeadline != nil)
    }
    @Test func hostStallUsesSourceFiftyMillisecondClampAndNoHiddenDebt() {
        var model = flow(rate: 2400)
        model.advance(at: 0, visible: true)
        model.advance(at: 100, visible: true)
        #expect(model.simulationSteps == 3 && model.particles.count == 3)
        model.advance(at: 100, visible: true)
        #expect(model.simulationSteps == 3)
        model.advance(at: 101, visible: false)
        model.advance(at: 200, visible: true)
        #expect(model.simulationSteps == 3)
    }
    @Test func speedRestartsStatsIntervalWithoutResettingStageAndUsesNativeSteppedBounds() {
        var model = flow()
        model.advance(at: 0, visible: true)
        let changed = model.setSpeed(2.96, at: 0.5)
        #expect(changed && model.speed == 3 && model.nextDeadline == 1.5)
        model.advance(at: 1, visible: true)
        #expect(model.snapshot.throughput == 0)
        model.advance(at: 1.5, visible: true)
        #expect(model.snapshot.throughput == 1440)
        let down = model.key(.pageDown, from: "dataflow.speed", at: 1.5),
            home = model.key(.home, from: "dataflow.speed", at: 1.5)
        #expect(down && home && model.speed == 0.3)
        let reserved = model.key(.right, from: "dataflow.speed", at: 1.5, modifiers: .command)
        #expect(!reserved && model.speed == 0.3)
    }
    @Test func fullAndTallRoutesMatchAuthoredCubicEndpointsAndArcLengthSampling() {
        var model = UIDataFlow(
            sources: (0..<5).map { .init("S\($0)", icon: .database, rate: 40) },
            targets: (0..<4).map { .init("T\($0)", icon: .warehouse, share: 1) })
        model.prepare(width: 960)
        let wide = model.layout(in: Rect(20, 30, 960, 600))!
        #expect(
            !wide.tall && wide.diagram.height == 380 && wide.sources.first == Rect(40, 106, 150, 44)
        )
        let input = model.incomingRoutes[0], output = model.outgoingRoutes[0]
        #expect(
            input.points.count == 64 && input.points.first == UIChartVertex(170, 56)
                && input.points.last == UIChartVertex(412, 162))
        #expect(
            output.points.first == UIChartVertex(548, 166)
                && output.points.last == UIChartVertex(790, 92))
        let distances = zip(input.points, input.points.dropFirst()).map {
            hypot($0.x - $1.x, $0.y - $1.y)
        }
        #expect(distances.max()! - distances.min()! < 0.2)
        model.prepare(width: 320)
        let tall = model.layout(in: Rect(20, 30, 320, 900))!
        #expect(
            tall.tall && tall.sources[4].x == 106 && tall.sources[4].y == 188
                && tall.engine.width == 92)
        #expect(
            model.incomingRoutes[0].points.first == UIChartVertex(82, 52)
                && model.incomingRoutes[0].points.last == UIChartVertex(136, 204))
    }
    @Test func unchangedHiddenPreparationAndScrollingReuseGeometryAndMeasurements() {
        var model = flow()
        model.prepare(width: 600, viewportWidth: 900, coarse: true)
        model.advance(at: 0, visible: false)
        let geometry = model.geometryRevision, metric = model.metricRevision,
            curves = model.incomingRoutes[0].points
        for i in 1...100 {
            model.advance(at: Double(i), visible: false)
            model.prepare(width: 600, viewportWidth: 900, coarse: true)
            var list = DrawingList<ControlAction>(width: 1000, height: 1000)
            model.draw(in: Rect(20, Double(-i), 600, model.contentSize.height), into: &list)
        }
        #expect(
            model.geometryRevision == geometry && model.metricRevision == metric
                && model.incomingRoutes[0].points == curves && model.randomDrawCount == 0)
        let moved = model.scroll(by: 100)
        model.prepare(width: 600, viewportWidth: 900, coarse: true)
        #expect(moved && model.scrollOffset == 100 && model.geometryRevision == geometry)
    }
    @Test func desktopHoverNativeActivationAndTouchToggleTraceSourceLegNotInventedLineage() {
        var model = flow()
        model.advance(at: 0, visible: true)
        model.advance(at: 2, visible: true)
        model.hover(.source(0), at: 2)
        #expect(
            model.highlight == .source(0) && model.routeIsTraced(.source(0))
                && model.routeIsTraced(.target(0)))
        let desktop = model.activate("dataflow.source.0", at: 2),
            touch = model.activate("dataflow.source.0", at: 2, touch: true)
        #expect(desktop && touch && model.highlight == nil)
        model.focus(.target(0), at: 2)
        model.advance(at: 2.3, visible: true)
        #expect(
            model.highlight == .target(0)
                && model.nodeOpacity(.source(0)) < model.nodeOpacity(.target(0)))
        let escaped = model.key(.escape, from: "dataflow.target.0", at: 2.3),
            tab = model.key(.tab, from: "dataflow.target.0", at: 2.3)
        #expect(escaped && !tab && model.highlight == nil)
        let stale = model.activate("dataflow.target.10", at: 2.3)
        #expect(!stale)
    }
    @Test func horizontalClippedNodesRetainAxMetadataAndAllSourceTabStopsRevealOnFocus() {
        var model = flow()
        model.prepare(width: 600, coarse: true)
        model.advance(at: 0, visible: true, reducedMotion: true)
        var list = DrawingList<ControlAction>(width: 600, height: 700)
        model.draw(id: "f", in: Rect(0, 0, 600, model.contentSize.height), into: &list)
        let target = list.hits.first { $0.value == "f.target.0" }!,
            copies = model.navigationCandidates(list.hits, id: "f")
        #expect(
            target.accessibilityOnly == true && target.accessibilityHidden == false
                && target.accessibilityEnabled == true && !target.acceptsInput)
        #expect(
            copies.first { $0.value == target.value }?.acceptsInput == true
                && list.hits.first { $0.value == "f.diagram" }?.acceptsInput == false)
        model.focus(.target(0), at: 0)
        let rect = model.rect(for: .target(0), in: Rect(0, 0, 600, model.contentSize.height))!,
            g = model.layout(in: Rect(0, 0, 600, model.contentSize.height))!
        #expect(g.diagram.contains(rect) && model.scrollOffset > 0)
        #expect(
            list.hits.filter { $0.accessibilityRole == .staticText }.allSatisfy { !$0.acceptsInput }
        )
    }
    @Test func introIsOnceOnlyEngineUsesSixHundredMillisecondsAndReducedSkipsMotionKitFlights() {
        var model = flow()
        model.advance(at: 0, visible: true, inView: false)
        #expect(!model.hasRevealed && model.nodeOpacity(.source(0)) == 0)
        model.advance(at: 0.1, visible: true, inView: true)
        model.advance(at: 0.4, visible: true)
        #expect(
            model.engineEntrance.scale != 1 && model.routeProgress(.source(0)) > 0
                && model.entranceOpacity(.target(0)) == 0)
        model.advance(at: 0.7, visible: true)
        #expect(abs(model.engineEntrance.scale - 1) < 0.0001)
        model.setPaused(true, at: 0.7)
        model.advance(at: 2, visible: false)
        model.advance(at: 3, visible: true, reducedMotion: true)
        #expect(
            model.nodeOpacity(.source(0)) == 1 && model.routeProgress(.source(0)) == 1
                && model.engineEntrance.scale == 1)
        model.advance(at: 4.8, visible: true, reducedMotion: true)
        #expect(
            model.stagePresentation.oldOpacity == 0 && model.stagePresentation.newOpacity == 1
                && !model.isAnimating)
        model.advance(at: 5.2, visible: true, reducedMotion: true)
        #expect(!model.isAnimating && model.nextDeadline != nil)
    }
    @Test func normalStageWaitsForExitAndReducedCssHighlightStillFadesForTwoHundredMilliseconds() {
        var model = flow()
        model.advance(at: 0, visible: true)
        model.advance(at: 1.8, visible: true)
        #expect(
            model.stage == 1 && model.stagePresentation.oldOpacity == 1
                && model.stagePresentation.newOpacity == 0)
        model.advance(at: 1.98, visible: true)
        #expect(
            model.stagePresentation.oldOpacity < 0.0001
                && model.stagePresentation.newOpacity < 0.0001)
        model.advance(at: 2.17, visible: true)
        #expect(model.stagePresentation.oldOpacity == 0 && model.stagePresentation.newOpacity == 1)
        model.advance(at: 3, visible: true, reducedMotion: true)
        model.hover(.source(0), at: 3)
        #expect(model.nodeOpacity(.target(0)) == 1 && model.isAnimating)
        model.advance(at: 3.1, visible: true, reducedMotion: true)
        #expect(model.nodeOpacity(.target(0)) > 0.3 && model.nodeOpacity(.target(0)) < 1)
        model.advance(at: 3.21, visible: true, reducedMotion: true)
        #expect(abs(model.nodeOpacity(.target(0)) - 0.3) < 0.0001 && !model.isAnimating)
    }
    @Test func staleAndNonfiniteClocksCannotChangeTrafficOrSelection() {
        var model = flow()
        model.advance(at: 10, visible: true)
        let before = model.randomDrawCount
        model.advance(at: 9, visible: true)
        model.advance(at: .nan, visible: false)
        model.advance(at: .infinity, visible: false)
        let speed = model.setSpeed(3, at: 9), pause = model.activate("dataflow.pause", at: 9)
        #expect(
            !speed && !pause && model.lastTime == 10 && model.visible
                && model.randomDrawCount == before && !model.paused)
        model.advance(at: Double.greatestFiniteMagnitude, visible: true)
        #expect(model.nextDeadline == nil)
    }
    @Test func sourceArrayChangesJoinPersistentCountersAndDoNotLeaveInvalidSelections() {
        var model = flow()
        model.advance(at: 0, visible: true)
        advance(&model, seconds: 4)
        let processed = model.processedParticles
        model.focus(.target(0), at: 4)
        model.configure(sources: [], targets: [], stages: [], at: 4)
        model.prepare(width: 320)
        #expect(
            model.highlight == nil && model.focused == nil && model.stageLabel.isEmpty
                && model.processedParticles == processed)
        model.advance(at: 5, visible: true)
        #expect(model.particles.allSatisfy { $0.progress.isFinite })
        model.configure(
            sources: [.init("New", icon: .cloud, rate: 60)],
            targets: [.init("Back", icon: .warehouse, share: 1)], at: 5)
        model.prepare(width: 320)
        #expect(
            model.incomingRoutes.count == 1 && model.outgoingRoutes.count == 1
                && model.processedParticles >= processed)
    }
    @Test func propUpdatesKeepPublishedDeliveredCountersAndOnlyStageLengthRestartsItsInterval() {
        var model = flow()
        model.advance(at: 0, visible: true)
        advance(&model, seconds: 4)
        let published = model.snapshot.delivered, deadline = model.nextDeadline
        model.configure(
            sources: model.sources,
            targets: [
                .init("Renamed", icon: .warehouse, share: 1), .init("New", icon: .bell, share: 1),
            ], stages: ["A", "B", "C", "D"], at: 4)
        #expect(
            model.snapshot.delivered == published && model.nextDeadline == deadline
                && model.stageLabel == "C")
        model.configure(sources: model.sources, targets: model.targets, stages: ["Only"], at: 4)
        #expect(model.stage == 2 && model.stageLabel.isEmpty)
        model.advance(at: 5.8, visible: true)
        #expect(
            model.stage == 0 && model.stageLabel == "Only" && model.snapshot.delivered.count == 2)
    }
    @Test func fullLabelsAndSourceRateFormattingArePreparedAndDrawnWithoutInventedTooltipStops() {
        var model = UIDataFlow(
            sources: [.init("A very long native source caption", icon: .cloud, rate: 1000)],
            targets: [.init("Target", icon: .code, share: 1)])
        model.prepare(width: 320)
        model.advance(at: 0, visible: true, reducedMotion: true)
        var list = DrawingList<ControlAction>(width: 320, height: 900)
        model.draw(in: Rect(0, 0, 320, model.contentSize.height), into: &list)
        #expect(
            list.hits.first { $0.value == "dataflow.source.0" }?.accessibilityLabel
                == "A very long native source caption 1000 ev/s")
        #expect(
            list.hits.filter { $0.acceptsInput }.map(\.value) == [
                "dataflow.speed", "dataflow.pause", "dataflow.source.0", "dataflow.target.0",
            ])
        #expect(
            !list.commands.contains {
                if case .backdrop = $0 { return true }
                return false
            })
    }
}
