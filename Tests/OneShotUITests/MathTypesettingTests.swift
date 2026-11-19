#if canImport(CoreText)
    import Foundation
    import Testing
    @testable import OneShotUI

    struct MathTypesettingTests {
        private enum Action: String, UIControlAction { case choose, toggle, reset, appSpecific }
        @Test func publicBaselineMetricsContainFractionsScriptsRootsAndTables() {
            for source in [
                #"\frac{-b\pm\sqrt{b^2-4ac}}{2a}"#, #"\sum_{i=1}^{n}x_i^2"#,
                #"\begin{bmatrix}a&b\\c&d\end{bmatrix}"#, #"\binom{23}{2}"#,
            ] {
                let math = MathTypesetting(source)
                #expect(math.supported && math.width > 0 && math.height > 18)
                #expect(math.ascent.isFinite && math.descent.isFinite)
                #expect(math.height == math.ascent + math.descent + 6)
                #expect(
                    math.box.glyphs.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.size > 0 })
            }
            let fraction = MathTypesetting(#"\frac{a}{b}"#)
            #expect(fraction.box.rules.count == 1)
            #expect(
                fraction.box.glyphs.first { $0.text == "a" }!.y
                    < fraction.box.glyphs.first { $0.text == "b" }!.y)
        }
        @Test func genericDrawingNeedsOnlySharedCommandsAndPreservesAppActionTypes() throws {
            var list = DrawingList<Action>(width: 300, height: 200)
            list.hits.append(.init(Rect(0, 0, 10, 10), .appSpecific, "preserved"))
            let math = MathTypesetting(#"\boxed{\frac{x^2}{y}}"#)
            math.draw(x: 12, y: 20, ink: .accent, into: &list)
            #expect(
                !list.commands.isEmpty && list.hits.count == 1
                    && list.hits[0].action == .appSpecific)
            #expect(UIDrawingLayer.inspect(list.commands) != nil)
            let glyphs = list.commands.compactMap { command -> [StyledTextRun]? in
                if case let .styledText(_, runs, _, _) = command { return runs }
                return nil
            }.flatMap { $0 }
            #expect(glyphs.map(\.text).joined().contains("x"))
            #expect(glyphs.allSatisfy { $0.style?.math == true && $0.ink == .accent })
            #expect(
                list.commands.contains {
                    if case .line = $0 { return true }
                    return false
                })
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            let encoded = try encoder.encode(list)
            let transported = try JSONDecoder().decode(DrawingList<Action>.self, from: encoded)
            #expect(try encoder.encode(transported) == encoded)
        }
        @Test func translatedAndScaledDrawingRetainsTheSameGlyphsAndBaseline() throws {
            let math = MathTypesetting(#"\sqrt{x_1}+\frac{a}{b}"#)
            var first = DrawingList<ControlAction>(width: 400, height: 300), second = first
            math.draw(x: 0, y: 0, into: &first)
            math.draw(x: 10, y: 20, scale: 2, into: &second)
            #expect(first.commands.count == second.commands.count)
            for (a, b) in zip(first.commands, second.commands) {
                if case let .styledText(ar, ag, asize, _) = a,
                    case let .styledText(br, bg, bsize, _) = b
                {
                    #expect(ag == bg && bsize == asize * 2)
                    #expect(abs(br.x - (10 + ar.x * 2)) < 0.0001)
                    // Padding is fixed in output points, matching Markdown's
                    // public ascent/descent baseline calculation at any scale.
                    #expect(abs(br.y - (20 + ar.y * 2 - 1)) < 0.0001)
                }
            }
        }
        @Test func unsupportedOrBoundedInputKeepsItsLiteralSourceVisible() {
            for source in [
                #"\unsupported{x}"#, #"\frac{1}{"#, String(repeating: "{", count: 100) + "x",
                String(repeating: "x", count: 5000),
            ] {
                let math = MathTypesetting(source)
                #expect(!math.supported && math.source == source)
                #expect(math.box.glyphs.map(\.text).joined() == source)
            }
            #expect(
                MathTypesetting(
                    #"\begin{aligned}a&=\begin{pmatrix}1&2\\3&4\end{pmatrix}\\b&=2\end{aligned}"#
                ).supported)
        }
        @Test func boxedAndBinomialGeometryRetainsBordersAndSeparatedRows() throws {
            let box = MathTypesetting(#"\boxed{x}"#)
            #expect(box.box.rules.count == 4 && box.box.rules.filter { $0.height > 0 }.count == 2)
            let binomial = MathTypesetting(#"\binom{23}{2}"#)
            #expect(binomial.supported && binomial.box.rules.isEmpty)
            #expect(Set(binomial.box.glyphs.filter { $0.text == "2" }.map(\.y)).count == 2)
            #expect(
                binomial.box.glyphs.contains { $0.text == "(" }
                    && binomial.box.glyphs.contains { $0.text == ")" })
        }
        @Test func invalidFontSizesFallBackAndInvalidDrawingTransformsAddNoCommands() {
            for size in [0.0, -1, .nan, .infinity] {
                let math = MathTypesetting("x", size: size)
                #expect(math.width == MathTypesetting("x").width && math.height.isFinite)
            }
            let math = MathTypesetting("x")
            var list = DrawingList<ControlAction>(width: 200, height: 100)
            for (x, y, scale) in [
                (Double.nan, 0.0, 1.0), (0, .infinity, 1), (0, 0, .nan), (0, 0, 0), (0, 0, -1),
            ] {
                math.draw(x: x, y: y, scale: scale, into: &list)
            }
            #expect(list.commands.isEmpty && list.hits.isEmpty)
        }
    }
#endif
