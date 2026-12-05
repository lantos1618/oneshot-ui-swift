import Foundation
import Testing

@testable import OneShotUI

struct AnimatedNumberTests {
    @Test func growingNumbersKeepRightColumnsAndSnapNewColumns() {
        var n = UIAnimatedNumber("€9")
        n.advance(at: 10)
        n.setText("€10", at: 10)
        #expect(n.text == "€10" && n.digits.map(\.position) == [1, 9])
        #expect(n.isAnimating && n.nextDeadline == 10.6)
        n.advance(at: 10.3)
        #expect(n.digits[0].position == 1 && n.digits[1].position > 0 && n.digits[1].position < 1)
        n.advance(at: 10.6)
        #expect(n.digits.map(\.position) == [1, 0] && !n.isAnimating)
    }
    @Test func interruptionRetargetsFromPresentedFractionalPosition() {
        var n = UIAnimatedNumber("0")
        n.advance(at: 0)
        n.setText("9", at: 0)
        n.advance(at: 0.12)
        let presented = n.digits[0].position
        #expect(presented > 0 && presented < 9)
        n.setText("2", at: 0.12)
        #expect(n.digits[0].position == presented && n.nextDeadline == 0.72)
        n.advance(at: 0.72)
        #expect(n.digits[0].position == 2 && !n.isAnimating)
    }
    @Test func changingAnotherColumnDoesNotRestartAnUnchangedTarget() {
        var n = UIAnimatedNumber("19")
        n.advance(at: 0)
        n.setText("18", at: 0)
        n.advance(at: 0.2)
        n.setText("28", at: 0.2)
        #expect(n.nextDeadline == 0.6)
        n.advance(at: 0.6)
        #expect(n.digits.last?.position == 8 && n.isAnimating)
        n.advance(at: 0.8)
        #expect(!n.isAnimating && n.digits.map(\.position) == [2, 8])
    }
    @Test func reversingAnInterruptedTransitionShortensItsDuration() throws {
        var n = UIAnimatedNumber("0")
        n.advance(at: 0)
        n.setText("9", at: 0)
        n.advance(at: 0.12)
        let progress = n.digits[0].position / 9
        n.setText("0", at: 0.12)
        let deadline = try #require(n.nextDeadline)
        #expect(abs(deadline - (0.12 + 0.6 * progress)) < 0.0000001 && deadline < 0.72)
        n.advance(at: 0.2)
        let previousDeadline = try #require(n.nextDeadline)
        n.setText("9", at: 0.2)
        let secondDeadline = try #require(n.nextDeadline)
        #expect(secondDeadline > 0.2 && secondDeadline < 0.8 && previousDeadline != secondDeadline)
        n.advance(at: secondDeadline)
        #expect(!n.isAnimating && n.digits[0].position == 9)
    }
    @Test func runsAndCodepointsMatchSourceIdentityRatherThanGraphemes() {
        let digits = UIAnimatedNumber("€1,234.5% 👩‍💻").digits
        #expect(digits.count == 5 && digits.first?.character == "1")
        #expect(digits.first?.key == "n2.12")
        // Non-ASCII numerals are static in the reference's AN_DIGITS model.
        #expect(UIAnimatedNumber("١٢３").digits.isEmpty)
        var n = UIAnimatedNumber("1,2")
        n.advance(at: 0)
        n.setText("3x4", at: 0)
        #expect(n.digits[0].position == 3 && n.digits[1].position == 2)
        #expect(n.digits.map(\.key) == ["n3.3", "n1.1"])
    }
    @Test func sourceWhitespaceSeparatorsKeepNumericRunButNELDoesNot() {
        for separator in [" ", "\u{FEFF}", "\u{A0}", "\u{202F}", "\t", "\u{2009}"] {
            #expect(UIAnimatedNumber("1" + separator + "2").digits.map(\.key) == ["n1.3", "n1.1"])
        }
        #expect(UIAnimatedNumber("1\u{85}2").digits.map(\.key) == ["n3.3", "n1.1"])
    }
    @Test func hiddenReducedAndInitialStatesSnapWithoutReplay() {
        var n = UIAnimatedNumber("9")
        n.setText("1", at: 50)
        #expect(!n.isAnimating && n.digits[0].position == 1)
        n.advance(at: 51)
        n.setText("8", at: 51)
        n.advance(at: 51.1, visible: false)
        #expect(!n.isAnimating && n.nextDeadline == nil && n.digits[0].position == 8)
        n.advance(at: 52)
        #expect(!n.isAnimating)
        n.setText("2", at: 52)
        n.advance(at: 52, reducedMotion: true)
        #expect(!n.isAnimating && n.digits[0].position == 2)
    }
    @Test func invalidAndStaleClocksCannotChangeTextVisibilityOrMotion() {
        var n = UIAnimatedNumber("1")
        n.advance(at: 5)
        n.setText("8", at: 5)
        n.advance(at: 5.1)
        let digits = n.digits
        let deadline = n.nextDeadline
        n.setText("3", at: 4)
        n.setText("3", at: .nan)
        n.advance(at: 4, visible: false)
        n.advance(at: .infinity, reducedMotion: true)
        #expect(n.text == "8" && n.digits == digits && n.nextDeadline == deadline && n.isAnimating)
    }
    @Test func typographyMetricsAreCachedAndUseFixedWidthDigitCells() {
        var n = UIAnimatedNumber("€11.10")
        n.prepare(fontSize: 28, style: TextStyle(bold: true))
        let revision = n.metricRevision
        let width = n.width
        for _ in 0..<20 { n.prepare(fontSize: 28, style: TextStyle(bold: true)) }
        #expect(n.metricRevision == revision)
        n.setText("€88.80", at: 0)
        #expect(n.width == width && n.metricRevision == revision)
        n.prepare(fontSize: 56, style: TextStyle(bold: true))
        #expect(n.height == 56 && n.width > width * 1.8 && n.metricRevision == revision + 1)
        let valid = n.width
        n.prepare(fontSize: .nan)
        #expect(n.width == valid)
    }
    @Test func drawingIsReadOnlyBalancedAndUsesStyledGlyphs() throws {
        var n = UIAnimatedNumber("€9%")
        n.prepare(fontSize: 28, style: TextStyle(bold: true))
        n.advance(at: 0)
        n.setText("€1%", at: 0)
        n.advance(at: 0.1)
        let digits = n.digits
        let revision = n.metricRevision
        let deadline = n.nextDeadline
        var a = DrawingList<ControlAction>(width: 200, height: 80)
        var b = a
        n.draw(in: Rect(10, 10, 180, 60), alignment: .trailing, into: &a)
        n.draw(in: Rect(10, 10, 180, 60), alignment: .trailing, into: &b)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(try encoder.encode(a) == encoder.encode(b))
        #expect(n.digits == digits && n.metricRevision == revision && n.nextDeadline == deadline && a.hits.isEmpty)
        var depth = 0
        var styles = 0
        for command in a.commands {
            switch command {
            case .clip: depth += 1
            case .unclip:
                depth -= 1
                #expect(depth >= 0)
            case .styledText(let rect, let runs, let size, _):
                styles += 1
                #expect(size == 28 && runs.allSatisfy { $0.style?.bold == true })
                #expect(rect.height >= size * 1.65)
            default: break
            }
        }
        #expect(depth == 0 && styles >= 3)
    }
}
