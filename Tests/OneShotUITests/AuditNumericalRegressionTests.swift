import Foundation
import Testing

@testable import OneShotUI

struct AuditNumericalRegressionTests {
    @Test func finiteExtremeDomainsKeepFiniteTicksAndEndpointFractions() {
        for values in [
            [1e308, 1.7e308], [-1.7e308, 1.7e308],
            [-Double.greatestFiniteMagnitude, -1e308],
            [Double.greatestFiniteMagnitude, Double.greatestFiniteMagnitude],
        ] {
            let domain = UIPlotDomain(values)
            #expect(domain.lower.isFinite && domain.upper.isFinite && domain.step.isFinite)
            #expect(domain.lower <= values.min()! && domain.upper >= values.max()!)
            #expect(domain.ticks.count <= 11 && domain.ticks.allSatisfy(\.isFinite))
            #expect(abs(domain.fraction(domain.lower)) < 1e-12)
            #expect(abs(domain.fraction(domain.upper) - 1) < 1e-12)
        }
    }

    @Test func stringLexerRejectsUnfinishedEscapesAndPreservesEscapedQuotes() throws {
        for source in ["const x = \"unterminated", "const x = 'unterminated", "const x = \"tail\\"] {
            do {
                _ = try UIRowAst.parse(source)
                Issue.record("Unterminated literal was accepted")
            } catch let error as UIRowAst.ParseError {
                #expect(error.offset == 10)
                #expect(error.message == "Unterminated string literal")
            }
        }
        let source = #"const x = "🌲 \"quoted\" \\ tail""#
        let root = try UIRowAst.parse(source)
        let literal = try #require(UIAstLaneNode.nodes(root).map(\.ast).first { $0.kind == "StringLiteral" })
        #expect((source as NSString).substring(with: literal.range) == #""🌲 \"quoted\" \\ tail""#)
        #expect(literal.end == source.utf16.count)
    }

    @Test func feedbackImageMovesWithItsClipAndFades() throws {
        let box = Rect(10, 20, 40, 60)
        var source = DrawingList<ControlAction>(width: 100, height: 100)
        source.commands = [
            .clipRounded(box, 4), .preparedImage(box, "pixels", 0.8),
            .roundedStroke(box, 4, 2, .accent), .unclip,
        ]
        var target = DrawingList<ControlAction>(width: 100, height: 100)
        UIFeedbackDrawing.append(
            source, dx: 3, dy: 5, scale: 0.5, anchor: .init(10, 20),
            opacity: 0.25, clip: Rect(0, 0, 100, 100), into: &target)
        guard case .clipRounded(let clip, let radius) = target.commands[0],
            case .preparedImage(let image, let key, let alpha) = target.commands[1],
            case .roundedStroke(let stroke, _, _, _) = target.commands[2]
        else {
            Issue.record("Missing transformed image/clip/outline")
            return
        }
        #expect(image == Rect(13, 25, 20, 30) && image == clip && image == stroke)
        #expect(radius == 2 && key == "pixels" && abs(alpha - 0.2) < 1e-12)
    }

    @Test func studentTCriticalValuesMatchIndependentQuantiles() throws {
        for (df, expected) in [
            (1, 12.7062047361747), (2, 4.30265272969614),
            (3, 3.18244630528426), (10, 2.22813885196494),
            (30, 2.04227245630124), (200, 1.97189622363161),
        ] {
            let points = (0..<(df + 2)).map { UIChartVertex(Double($0), Double($0 % 2)) }
            let fit = try #require(UIRegressionChart.snapshot(points: points).fit)
            #expect(abs(fit.tCritical - expected) < 1e-9)
        }
        let large = try #require(
            UIRegressionChart.snapshot(points: (0..<1002).map { UIChartVertex(Double($0), Double($0 % 2)) }).fit)
        #expect(abs(large.tCritical - 1.96233908082661) < 1e-9)
    }

    @Test func coarseSettingsGeometryInvalidatesCachedPanel() throws {
        let model = UISettingsPage(sections: UISettingsPage.demoSections())
        let fine = model.layout(in: Rect(0, 0, 940, 800))
        let coarse = model.layout(in: Rect(0, 0, 940, 800), coarse: true)
        #expect(fine.panel == coarse.panel)
        #expect(fine.rows.first?.control.height == 36 && coarse.rows.first?.control.height == 40)
        func panel(_ layout: UISettingsPage.Layout) throws -> UIDrawingLayer {
            var list = DrawingList<ControlAction>(width: 940, height: 800)
            UISettingsPageDrawing.draw(model, layout: layout, motion: .init(), into: &list)
            let layers = list.commands.compactMap { command -> UIDrawingLayer? in
                if case .layer(let value) = command { return value }
                return nil
            }
            return try #require(layers.first)
        }
        let original = try panel(fine)
        let repeated = try panel(fine)
        let changed = try panel(coarse)
        #expect(original.revision == repeated.revision)
        #expect(original.revision != changed.revision)
    }

    @Test func explicitDatePickerCloseCancelsOldSelectionDeadline() {
        let today = UICalendarDate(year: 2026, month: 11, day: 13)!
        var picker = UIDatePicker(today: today)
        picker.prepare(availableWidth: 318)
        picker.advance(at: 0, visible: true, reducedMotion: false)
        picker.setOpen(true, at: 0)
        picker.selectToday(at: 1)
        picker.setOpen(false, at: 1.05)
        picker.setOpen(true, at: 1.10)
        _ = picker.takeEffects()
        picker.advance(at: 1.19, visible: true, reducedMotion: false)
        #expect(picker.isOpen)
        let effects = picker.takeEffects()
        #expect(!effects.contains(.openChanged(false)))
    }
}
