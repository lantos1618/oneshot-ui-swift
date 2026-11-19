import Foundation
import Testing
@testable import OneShotUI

struct MediaArtworkTests {
    @Test func sourcePalettesAndRecipeIdentityRetainEveryInput() {
        #expect(
            UIMediaArtwork.palettes.count == 8
                && UIMediaArtwork.palettes.allSatisfy { $0.count == 6 })
        #expect(
            UIMediaArtwork.palettes[0] == [
                0x0F172A, 0xF97316, 0xFDBA74, 0x7C2D12, 0x1E293B, 0xFEF3C7,
            ])
        let a = UIMediaArtwork.Recipe(kind: .city, width: 400, height: 400, seed: 44, palette: 2)
        let b = UIMediaArtwork.Recipe(
            kind: .city, width: 400, height: 400, seed: 44, palette: 2, quality: 0.8)
        #expect(a.key != b.key && a.key.contains("400x400.s44.p2"))
        #expect(
            a == UIMediaArtwork.Recipe(kind: .city, width: 400, height: 400, seed: 44, palette: 2))
    }
    @Test func sourceMulberryPrefixAndMountainGeometryAreGoldenValues() throws {
        var random = UIMediaArtwork.Random(state: 207)
        let first = random.next(), second = random.next(), third = random.next()
        #expect(
            first == 0.11709302384406328 && second == 0.9002171577885747
                && third == 0.8337381505407393)
        let commands = try #require(
            UIMediaArtwork.commands(
                for: .init(kind: .mountains, width: 480, height: 360, seed: 2, palette: 0)))
        #expect(commands.count == 7)
        guard
            case .radialGradient(_, let center, let startRadius, _, let endRadius, let stops) =
                commands[1], case .triangleStrip(let points, _) = commands[2]
        else {
            Issue.record("Missing exact source sun/ridge")
            return
        }
        #expect(
            abs(center.x - 0.7401302946731448) < 1e-12 && abs(center.y - 0.2734186047688127) < 1e-12
        )
        #expect(
            startRadius == 0 && endRadius == 2.0 / 3 && stops.map(\.location) == [0, 0.12, 0.13, 1])
        #expect(abs(points[0].y - 187.34223931189626) < 1e-10)
        #expect(points.count == 163 && points[1].x == 0 && points[1].y == 360)
    }
    @Test func landscapesUseMonotoneStripsIncludingRemainderSlopeNotFans() throws {
        for kind in [UIMediaArtwork.Kind.mountains, .dunes] {
            let commands = try #require(
                UIMediaArtwork.commands(
                    for: .init(kind: kind, width: 481, height: 317, seed: 2, palette: 0)))
            let strips = commands.compactMap {
                if case .triangleStrip(let p, _) = $0 { return p }
                return nil
            }
            #expect(strips.count == 5)
            for strip in strips {
                #expect(strip.last == UIChartVertex(481, 317))
                for i in stride(from: 0, to: strip.count - 2, by: 2) {
                    #expect(strip[i].x == strip[i + 1].x && strip[i + 1].y == 317)
                    if i >= 2 { #expect(strip[i].x > strip[i - 2].x) }
                }
            }
        }
    }
    @Test func fiveKindsAreDeterministicAndPerResolutionGenerationIsDistinct() throws {
        for kind in UIMediaArtwork.Kind.allCases {
            let recipe = UIMediaArtwork.Recipe(
                kind: kind, width: 127, height: 93, seed: 17, palette: 7)
            let a = try #require(UIMediaArtwork.commands(for: recipe)),
                b = try #require(UIMediaArtwork.commands(for: recipe))
            #expect(try canonicalTestJSON(a) == canonicalTestJSON(b))
        }
        let a = try #require(
            UIMediaArtwork.commands(
                for: .init(kind: .mountains, width: 360, height: 450, seed: 1, palette: 0)))
        let b = try #require(
            UIMediaArtwork.commands(
                for: .init(kind: .mountains, width: 1100, height: 1375, seed: 1, palette: 0)))
        guard case .triangleStrip(let first, _) = a[3], case .triangleStrip(let second, _) = b[3]
        else {
            Issue.record("No second source ridge")
            return
        }
        #expect(first.count != second.count)
        #expect(abs(first[0].y / 450 - second[0].y / 1375) > 1e-5)
    }
    @Test func seaAndAbstractPreserveSourceCountsAndLiteralAlpha() throws {
        let sea = try #require(
            UIMediaArtwork.commands(
                for: .init(kind: .sea, width: 480, height: 360, seed: 5, palette: 1)))
        #expect(sea.count == 29)
        let waves = sea.compactMap {
            if case .fill(let r, let ink) = $0 { return (r, ink) }
            return nil
        }
        #expect(waves.count == 26 && waves.first?.0.y == 216 && waves.first?.1.a == 102.0 / 255)
        let abstract = try #require(
            UIMediaArtwork.commands(
                for: .init(kind: .abstract, width: 480, height: 360, seed: 7, palette: 7)))
        #expect(abstract.count == 7)
        for command in abstract.dropFirst() {
            guard case .radialGradient(_, _, let a, _, _, let stops) = command else {
                Issue.record("No abstract radial")
                return
            }
            #expect(
                a == 0 && stops.first?.ink.a == 221.0 / 255 && stops.last?.ink.a == 0
                    && stops.allSatisfy { $0.ink.role == nil })
        }
    }
    @Test func invalidRecipesDeclineBeforeIntegerConversionOrWork() {
        let invalid = [
            UIMediaArtwork.Recipe(kind: .city, width: 0, height: 360, seed: 0, palette: 0),
            .init(kind: .city, width: 4097, height: 1, seed: 0, palette: 0),
            .init(kind: .city, width: Int.max, height: Int.max, seed: 0, palette: 0),
            .init(kind: .city, width: 20, height: 20, seed: 0, palette: -1),
            .init(kind: .city, width: 20, height: 20, seed: 0, palette: 0, quality: .nan),
        ]
        #expect(invalid.allSatisfy { !$0.isValid && UIMediaArtwork.commands(for: $0) == nil })
    }
}
