import Foundation
import Testing
import OneShotUI

struct GeographyTests {
    private func smallWorld() -> UIWorldMap.WorldData {
        .init(
            width: 20, height: 10,
            countries: [
                .init(id: "a", name: "Alpha", path: "M0,0L10,0L10,10L0,10Z"),
                .init(id: "b", name: "Beta", path: "M10,0L20,0L20,10L10,10Z"),
            ])
    }
    private func map(hubs: [UIWorldMap.Hub] = []) -> UIWorldMap {
        UIWorldMap(
            data: ["Alpha": ["a": 100, "b": 1], "Beta": ["a": 10, "b": 20]],
            metrics: [.init("a", "First"), .init("b", "Second")], hubs: hubs, map: smallWorld())
    }
    private func area(_ strip: [UIChartVertex]) -> Double {
        guard strip.count >= 3 else { return 0 }
        return (2..<strip.count).reduce(0) { sum, i in
            let a = strip[i - 2], b = strip[i - 1], c = strip[i]
            return sum + abs((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)) / 2
        }
    }
    private func encoded<A: UIControlAction>(_ list: DrawingList<A>) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(list)
    }
    @Test func dataModulesAreExactBundledDataAndDoNotDependOnResources() {
        let world = UIGeographyData.world, land = UIGeographyData.land
        #expect(world.width == 600 && world.height == 263 && world.countries.count == 175)
        #expect(world.countries.first?.id == "242" && world.countries.first?.name == "Fiji")
        #expect(
            world.countries.contains { $0.id == "840" && $0.name == "United States of America" })
        #expect(land.count == 4474 && Array(land.prefix(4)) == [-71.2, -53.8, -73.1, -51.6])
        #expect(world.countries.filter { !$0.geometry.strip.isEmpty }.count > 165)
    }
    @Test func countryMeshesPreserveConcavityHolesAndDisjointIslands() {
        let concave = UIGeographyPath(svg: "M0,0L10,0L10,10L6,10L6,4L4,4L4,10L0,10Z")
        #expect(abs(area(concave.strip) - 88) < 1e-9)
        #expect(concave.contains(.init(2, 8)) && !concave.contains(.init(5, 8)))
        let hole = UIGeographyPath(
            svg: "M0,0L10,0L10,10L0,10ZM2,2L2,8L8,8L8,2ZM20,0L22,0L22,2L20,2Z")
        #expect(abs(area(hole.strip) - 68) < 1e-9)
        #expect(
            hole.contains(.init(1, 5)) && !hole.contains(.init(5, 5)) && hole.contains(.init(21, 1))
        )
        let invalid = UIGeographyPath(svg: "M0,0Q5,8 10,0Z")
        #expect(invalid.strip.isEmpty && invalid.contours.isEmpty)
    }
    @Test func sourceBandsUseStrictThresholdsAndMetricRankingUpdates() {
        #expect(UIWorldMap.band(nil, maxValue: 100) == 0)
        #expect(
            UIWorldMap.band(9.999, maxValue: 100) == 0.12
                && UIWorldMap.band(10, maxValue: 100) == 0.28)
        #expect(
            UIWorldMap.band(25, maxValue: 100) == 0.46 && UIWorldMap.band(45, maxValue: 100) == 0.66
                && UIWorldMap.band(70, maxValue: 100) == 0.88)
        var m = map()
        m.prepare(width: 900)
        m.advance(at: 0, visible: true, reducedMotion: true)
        #expect(m.ranked.map(\.country) == ["Alpha", "Beta"])
        let changed = m.selectMetric("b", at: 1)
        #expect(
            changed && m.ranked.map(\.country) == ["Beta", "Alpha"] && m.ranked[0].fraction == 1)
        let rejected = m.selectMetric("missing", at: 2)
        #expect(!rejected && m.metric == "b")
    }
    @Test func responsiveLayoutsMetricControlsAndExactCountryHitTests() throws {
        var m = map()
        m.prepare(width: 900, viewportWidth: 1000)
        let wide = try #require(m.layout(in: Rect(20, 30, 900, m.contentSize.height)))
        #expect(!wide.stacked && wide.list.width == 230 && wide.map.width == 650)
        #expect(
            m.countryID(
                at: .init(wide.map.x + wide.scale * 5, wide.map.y + wide.scale * 5), in: wide.bounds
            ) == "a")
        m.prepare(width: 320, viewportWidth: 390, coarse: true)
        let narrow = try #require(m.layout(in: Rect(20, 30, 320, m.contentSize.height)))
        #expect(
            narrow.stacked && narrow.list.y > narrow.map.y + narrow.map.height
                && narrow.rows.allSatisfy { $0.height >= 36 })
        #expect(narrow.metrics.count == 2 && narrow.bounds.contains(narrow.rows.last!))
    }
    @Test func rowSpotlightMirrorsCountryIdentityWhileCountryHoverShowsTooltip() throws {
        var m = map()
        m.prepare(width: 900)
        m.advance(at: 0, visible: true, reducedMotion: true)
        let activated = m.activate("worldmap.row.b", at: 0, touch: true)
        #expect(
            activated && m.spotlightCountry == "Beta" && m.opacity(country: 0) == 0.35
                && m.opacity(country: 1) == 1)
        m.hover(.country("a"), point: .init(50, 70), at: 0)
        #expect(
            m.hoveredCountry == "Alpha" && m.tooltip == .country("a")
                && m.spotlightCountry == "Beta")
        var list = DrawingList<ControlAction>(width: 1000, height: 1000)
        m.draw(in: Rect(0, 0, 900, m.contentSize.height), into: &list)
        #expect(
            list.hits.first { $0.value == "worldmap.row.b" }?.accessibilityControlsID
                == "worldmap.country.b")
        #expect(
            list.hits.filter { $0.value.hasPrefix("worldmap.country.") }.allSatisfy {
                $0.accessibilityOnly == true
            })
        let toggled = m.activate("worldmap.row.b", at: 0, touch: true)
        #expect(toggled && m.spotlightCountry == nil)
        m.outside(at: 0)
        #expect(m.hoveredCountry == nil && m.tooltip == nil)
    }
    @Test func clocksAndDrawingArePureAndStaleInputCannotMutateSelectionOrGeometry() throws {
        var m = map(hubs: [.init("Hub", 5, 5)])
        m.prepare(width: 900)
        m.advance(at: 2, visible: true)
        m.advance(at: 4, visible: true, reducedMotion: true)
        let revision = m.geometryRevision, time = m.lastTime
        var a = DrawingList<ControlAction>(width: 1000, height: 1000), b = a
        m.draw(in: Rect(0, 0, 900, m.contentSize.height), into: &a)
        m.draw(in: Rect(0, 0, 900, m.contentSize.height), into: &b)
        #expect(try encoded(a) == encoded(b))
        #expect(m.geometryRevision == revision && m.lastTime == time)
        let stale = m.selectMetric("b", at: 3),
            nan = m.activate("worldmap.row.b", at: .nan, touch: true)
        m.hover(.country("b"), at: .infinity)
        m.prepare(width: .nan)
        #expect(
            !stale && !nan && m.metric == "a" && m.hoveredCountry == nil
                && m.geometryRevision == revision)
        m.advance(at: 5, visible: false)
        let phase = m.pulseTime
        m.advance(at: 500, visible: false)
        #expect(!m.isAnimating && m.nextDeadline == nil && m.pulseTime == phase)
        m.advance(at: 501, visible: true, reducedMotion: true)
        #expect(!m.isAnimating)
    }
    @Test func keyboardMetricNavigationHasTypedNativeFocusEffect() {
        var m = map()
        m.advance(at: 1, visible: true, reducedMotion: true)
        let moved = m.key(.right, from: "worldmap.metric.a", at: 1), effects = m.takeEffects()
        #expect(moved && m.metric == "b" && effects == [.focus("worldmap.metric.b")])
        let reserved = m.key(.left, from: "worldmap.metric.b", at: 1, modifiers: .command)
        #expect(!reserved && m.metric == "b")
    }
    @Test func projectionAndGreatCirclesPreserveSourceOrientationAndAntipodes() {
        let zero = UIGeographyProjection.vector(lon: 0, lat: 0),
            east = UIGeographyProjection.vector(lon: 90, lat: 0)
        #expect(abs(zero.z - 1) < 1e-12 && abs(east.x - 1) < 1e-12)
        let p = UIGeographyProjection.project(
            east, yaw: 0, pitch: 0, center: .init(100, 100), radius: 80)
        #expect(abs(p.x - 180) < 1e-9 && abs(p.y - 100) < 1e-9 && abs(p.z) < 1e-9)
        let antipode = UIGeographyProjection.Vector(0, 0, -1),
            arc = UIGeographyProjection.arc(from: zero, to: antipode)
        #expect(arc.count == 49 && arc.first == zero && arc.last == antipode)
        #expect(arc.allSatisfy { [$0.x, $0.y, $0.z].allSatisfy(\.isFinite) })
        let middle = arc[24],
            length = sqrt(middle.x * middle.x + middle.y * middle.y + middle.z * middle.z)
        #expect(abs(length - (1 + Double.pi * 0.18)) < 1e-9)
    }
    @Test func globeFiltersMissingHubRoutesAndCachesFortyNinePointArcs() {
        let m = UIGlobe(
            hubs: [.init("A", 0, 0), .init("B", 90, 0)],
            routes: [.init(from: 0, to: 1, ms: 42), .init(from: 0, to: 9)],
            land: [0, 0, 90, 0, .nan, 0, 12])
        #expect(
            m.routes.count == 1 && m.arcs.count == 1 && m.arcs[0].count == 49
                && m.landVectors.count == 2)
        #expect(m.routes[0].ms == 42 && m.heads == [0])
    }
    @Test func globeDragUsesSourceSensitivityVelocityDecayAndTouchIgnoresVerticalDelta() throws {
        var m = UIGlobe(hubs: [], routes: [], land: [])
        m.prepare(width: 500)
        m.advance(at: 0, visible: true, reducedMotion: true)
        let bounds = Rect(0, 0, 500, m.contentSize.height), g = try #require(m.layout(in: bounds)),
            initialYaw = m.yaw, initialPitch = m.pitch
        let began = m.beginDrag(x: g.center.x, y: g.center.y, in: bounds, at: 0, touch: true)
        let moved = m.drag(x: g.center.x + g.radius / 10, y: g.center.y + 100, in: bounds, at: 0.1)
        #expect(began && moved && abs(m.yaw - initialYaw - 0.1) < 1e-9 && m.pitch == initialPitch)
        #expect(abs(m.velocityYaw - 0.6) < 1e-9 && m.velocityPitch == 0)
        m.endDrag(at: 0.1)
        let effects = m.takeEffects()
        #expect(effects.contains(.capturePointer(true)) && effects.contains(.capturePointer(false)))
        m.advance(at: 0.1 + 1.0 / 60, visible: true, reducedMotion: true)
        #expect(abs(m.velocityYaw - 0.57) < 1e-9 && m.isCoasting)
        m.advance(at: 1, visible: false, reducedMotion: true)
        let yaw = m.yaw
        m.advance(at: 1000, visible: false, reducedMotion: true)
        m.advance(at: 1001, visible: true, reducedMotion: true)
        #expect(m.yaw == yaw)
    }
    @Test func globeLandUsesOneSquareBatchAndSourceOpacityBucketsWithExactRadialBackdrop() throws {
        var m = UIGlobe(hubs: [], routes: [])
        m.prepare(width: 700)
        m.advance(at: 0, visible: true, reducedMotion: true)
        var list = DrawingList<ControlAction>(width: 700, height: 1000)
        m.draw(in: Rect(0, 0, 700, m.contentSize.height), into: &list)
        let batches = list.commands.compactMap { command -> ([UIBatchMark], UIBatchMark.Shape)? in
            if case .marks(let a, let shape, _) = command { return (a, shape) }
            return nil
        }
        #expect(
            batches.count == 1 && batches[0].1 == .square && !batches[0].0.isEmpty
                && batches[0].0.count < 2237)
        #expect(
            batches[0].0.allSatisfy {
                $0.size >= 1.1 && $0.size <= 2.0000001 && $0.opacity >= 0.08
                    && $0.opacity <= 0.8125001
            })
        #expect(
            list.commands.contains {
                if case .radialGradient(_, let a, let ar, let b, let br, _) = $0 {
                    return a == UIChartVertex(0.325, 0.325) && ar == 0.05
                        && b == UIChartVertex(0.5, 0.5) && br == 0.5
                }
                return false
            })
    }
    @Test func globeClockClampsHostStallReducedMotionDisablesDecorativeClocksAndStaleDragIsAtomic()
        throws
    {
        var m = UIGlobe(
            hubs: [.init("A", 0, 0), .init("B", 90, 0)], routes: [.init(from: 0, to: 1)], land: [])
        m.prepare(width: 500)
        m.advance(at: 0, visible: true)
        let yaw = m.yaw
        m.advance(at: 100, visible: true)
        #expect(abs(m.yaw - yaw - 0.006) < 1e-9 && abs(m.heads[0] - 0.0125) < 1e-9)
        m.setAutoRotate(false, at: 100)
        m.advance(at: 101, visible: true, reducedMotion: true)
        #expect(!m.isAnimating && m.nextDeadline == nil)
        let previous = m.yaw, heads = m.heads, revision = m.geometryRevision
        let stale = m.beginDrag(x: 50, y: 50, in: Rect(0, 0, 500, m.contentSize.height), at: 99),
            nan = m.activate("globe.auto", at: .nan)
        m.advance(at: .infinity, visible: false)
        m.prepare(width: .nan)
        #expect(
            !stale && !nan && m.yaw == previous && m.heads == heads
                && m.geometryRevision == revision && m.visible)
        var a = DrawingList<ControlAction>(width: 500, height: 1000), b = a
        m.draw(in: Rect(0, 0, 500, m.contentSize.height), into: &a)
        m.draw(in: Rect(0, 0, 500, m.contentSize.height), into: &b)
        #expect(try encoded(a) == encoded(b))
    }
    @Test func mapTooltipEscapesCardFlipsAtViewportEdgeAndHasFiniteExitFeedback() throws {
        var m = map()
        m.prepare(width: 900)
        m.advance(at: 1, visible: true, reducedMotion: true)
        let bounds = Rect(0, 0, 900, m.contentSize.height), viewport = Rect(0, 0, 1000, 800)
        m.hover(.country("a"), point: .init(990, 790), touch: true, at: 1)
        var overlay = DrawingList<ControlAction>(width: 1000, height: 800)
        m.drawTooltip(in: bounds, viewport: viewport, into: &overlay)
        let box = try #require(
            overlay.commands.compactMap { command -> Rect? in
                if case .rounded(let r, _, _) = command { return r }
                return nil
            }.first)
        #expect(viewport.contains(box) && box.x + box.width < 990 && box.y == 714)
        m.hideTooltip(at: 1)
        #expect(m.tooltip == nil && m.isAnimating)
        m.advance(at: 1.2, visible: true, reducedMotion: true)
        var gone = DrawingList<ControlAction>(width: 1000, height: 800)
        m.drawTooltip(in: bounds, viewport: viewport, into: &gone)
        #expect(gone.commands.isEmpty && !m.isAnimating)
    }
    @Test func globeRouteStrokesSplitAtSourceVisibilityThresholdWithoutJoiningHiddenSamples() throws
    {
        var m = UIGlobe(
            hubs: [.init("Front", 0, 0), .init("Back", 180, 0)], routes: [.init(from: 0, to: 1)],
            land: [])
        m.prepare(width: 700)
        m.advance(at: 0, visible: true, reducedMotion: true)
        let bounds = Rect(0, 0, 700, m.contentSize.height), g = try #require(m.layout(in: bounds)),
            points = m.arcs[0].map { m.projection($0, in: g) }
        let pairs = (1..<points.count).filter {
            points[$0 - 1].z >= (-0.05) && points[$0].z >= (-0.05)
        }
        var list = DrawingList<ControlAction>(width: 700, height: 1200)
        m.draw(in: bounds, into: &list)
        let lines = list.commands.compactMap { command -> (Double, Double, Double, Double)? in
            if case .line(let a, let b, let c, let d, _, _) = command { return (a, b, c, d) }
            return nil
        }
        #expect(!pairs.isEmpty && pairs.count < 48 && lines.count == pairs.count * 2)
        #expect(
            lines.allSatisfy { line in
                pairs.contains { i in
                    abs(line.0 - points[i - 1].x) < 1e-9 && abs(line.1 - points[i - 1].y) < 1e-9
                        && abs(line.2 - points[i].x) < 1e-9 && abs(line.3 - points[i].y) < 1e-9
                }
            })
    }

    @Test func bundledEmptyIsoCountriesRetainAllAuthoredPathsAndIndependentInteractions() throws {
        let world = UIGeographyData.world, empty = world.countries.filter { $0.id.isEmpty }
        #expect(
            world.countries.count == 175 && world.countries.filter { !$0.path.isEmpty }.count == 175
        )
        #expect(Set(world.countries.map(\.interactionID)).count == 175)
        #expect(
            empty.map(\.name) == ["N. Cyprus", "Somaliland", "Kosovo"]
                && empty.allSatisfy { $0.interactionID == $0.name })
        #expect(empty.map { $0.path.utf8.count } == [50, 169, 78])
        let values = Dictionary(
            uniqueKeysWithValues: empty.enumerated().map {
                ($0.element.name, ["v": Double($0.offset + 11)])
            })
        var m = UIWorldMap(data: values, metrics: [.init("v", "Value")])
        m.prepare(width: 900)
        m.advance(at: 0, visible: true, reducedMotion: true)
        let bounds = Rect(0, 0, 900, m.contentSize.height)
        var list = DrawingList<ControlAction>(width: 1000, height: 1000)
        m.draw(in: bounds, into: &list)
        let countryHits = list.hits.filter { $0.value.hasPrefix("worldmap.country.") }
        #expect(countryHits.count == 175 && Set(countryHits.map(\.value)).count == 175)
        for (index, country) in empty.enumerated() {
            let value = m.id(for: .country(country.interactionID)),
                row = m.id(for: .row(country.interactionID))
            #expect(m.control(for: value) == .country(country.interactionID))
            #expect(
                countryHits.first { $0.value == value }?.accessibilityLabel == country.name + ": "
                    + String(index + 11))
            #expect(list.hits.first { $0.value == row }?.accessibilityControlsID == value)
            let activated = m.activate(value, at: 0)
            #expect(
                activated && m.hoveredCountry == country.name
                    && m.hoveredCountryIdentity == country.interactionID
                    && m.tooltip == .country(country.interactionID))
            var overlay = DrawingList<ControlAction>(width: 1000, height: 1000)
            m.drawTooltip(in: bounds, viewport: Rect(0, 0, 1000, 1000), into: &overlay)
            #expect(
                overlay.commands.contains {
                    if case .styledText(_, let runs, _, _) = $0 {
                        return runs.map(\.text).joined() == country.name
                    }
                    return false
                })
            #expect(
                overlay.commands.contains {
                    if case .text(_, let text, _, _, _) = $0 { return text == String(index + 11) }
                    return false
                })
        }
    }
    @Test
    func duplicateCustomIsoValuesKeepEveryPathAndUseDistinctStablePointerAndTooltipIdentities()
        throws
    {
        let input: [UIWorldMap.Country] = [
            .init(id: "dup", name: "Left", path: "M0,0L10,0L10,10L0,10Z"),
            .init(id: "dup", name: "Right", path: "M10,0L20,0L20,10L10,10Z"),
            .init(id: "", name: "Blank", path: "M20,0L30,0L30,10L20,10Z"),
            .init(id: "Left", name: "Explicit", path: "M30,0L40,0L40,10L30,10Z"),
        ]
        let world = UIWorldMap.WorldData(width: 40, height: 10, countries: input),
            reversed = UIWorldMap.WorldData(
                width: 40, height: 10, countries: Array(input.reversed()))
        #expect(
            world.countries.count == 4 && world.countries.map(\.id) == ["dup", "dup", "", "Left"])
        #expect(
            world.countries.map(\.path) == input.map(\.path)
                && Set(world.countries.map(\.interactionID)).count == 4)
        #expect(world.countries.map(\.interactionID) == ["Left#1", "Right", "Blank", "Left"])
        #expect(
            Dictionary(uniqueKeysWithValues: world.countries.map { ($0.name, $0.interactionID) })
                == Dictionary(
                    uniqueKeysWithValues: reversed.countries.map { ($0.name, $0.interactionID) }))
        let data = Dictionary(
            uniqueKeysWithValues: input.enumerated().map {
                ($0.element.name, ["v": Double($0.offset + 1)])
            })
        var m = UIWorldMap(data: data, metrics: [.init("v", "Value")], map: world)
        m.prepare(width: 900)
        m.advance(at: 0, visible: true, reducedMotion: true)
        let bounds = Rect(20, 30, 900, m.contentSize.height), g = try #require(m.layout(in: bounds))
        for (i, country) in world.countries.enumerated() {
            let point = UIChartVertex(
                g.map.x + (Double(i) * 10 + 5) * g.scale, g.map.y + 5 * g.scale)
            #expect(m.countryID(at: point, in: bounds) == country.interactionID)
            let activated = m.activate(m.id(for: .country(country.interactionID)), at: 0)
            #expect(activated && m.hoveredCountry == country.name)
        }
        let selected = m.activate(m.id(for: .row("Right")), at: 0, touch: true)
        #expect(selected && m.spotlightCountry == "Right")
        let hovered = m.activate(m.id(for: .country("Right")), at: 0)
        var overlay = DrawingList<ControlAction>(width: 1000, height: 1000)
        m.drawTooltip(in: bounds, viewport: Rect(0, 0, 1000, 1000), into: &overlay)
        #expect(
            hovered
                && overlay.commands.contains {
                    if case .styledText(_, let runs, _, _) = $0 {
                        return runs.map(\.text).joined() == "Right"
                    }
                    return false
                })
        #expect(
            overlay.commands.contains {
                if case .text(_, let text, _, _, _) = $0 { return text == "2" }
                return false
            })
    }
    @Test func compactFormattingUsesSourceEnGbSuffixesRoundingAndMagnitudeCarry() {
        let compact = UIWorldMap.Format.compact(), currency = UIWorldMap.Format.currencyCompact()
        let examples: [(Double, String)] = [
            (999, "999"), (1000, "1k"), (12849, "12.8k"), (999999, "1m"), (1_000_000, "1m"),
            (1_000_000_000, "1bn"), (1_000_000_000_000, "1tn"), (-12849, "-12.8k"),
        ]
        for (value, text) in examples { #expect(compact.string(value) == text) }
        #expect(currency.string(12849) == "€13k" && currency.string(121000) == "€121k")
        #expect(currency.string(999999) == "€1m" && currency.string(1_000_000_000) == "€1bn")
        #expect(currency.string(-12849) == "-€13k")
        #expect(
            UIWorldMap.Format.compact(multiplier: 1300, suffix: " users").string(98)
                == "127.4k users")
        #expect(UIWorldMap.Format.currencyCompact(multiplier: 4200).string(121) == "€508k")
    }

}
