import Foundation
import Testing
@testable import OneShotUI

struct CheckoutRegressionTests {
    @Test func paymentButtonReservesLabelGapAndRollingPriceWidth() throws {
        var value = checkout(price: 1297.2)
        value.activate("next", at: 0)
        value.activate("next", at: 0)
        value.prepare(width: 760, viewportWidth: 1000)
        var list = DrawingList<ControlAction>(width: 1000, height: 1000)
        value.draw(in: Rect(0, 0, 760, value.contentHeight), into: &list)
        let pay = try #require(list.hits.first { $0.value == "pages.checkout.pay" })
        let label = try #require(
            list.commands.compactMap { command -> Rect? in
                if case .text(let rect, "Pay", _, _, _) = command { return rect }
                return nil
            }.first)
        let digits = list.commands.compactMap { command -> Rect? in
            if case .styledText(let rect, let runs, 12, _) = command,
                runs.first?.ink.role == .onPrimary
            {
                return rect
            }
            return nil
        }
        let first = try #require(digits.map(\.x).min()),
            last = try #require(digits.map { $0.x + $0.width - 2 }.max())
        #expect(
            first >= label.x + label.width + 7.9 && label.x >= pay.rect.x + 11.9
                && last <= pay.rect.x + pay.rect.width - 11.9)
    }
    func checkout(price: Double = 2.5) -> UICheckout {
        var value = UICheckout(
            items: [
                .init(
                    id: "fraction", name: "Fractional price", detail: "", price: price, qty: 1,
                    swatch: [.accent, .success])
            ], vatRate: 0, defaultDetails: .init(email: "alex@example.test"), promoEnabled: true,
            currentYear: 2026, currentMonth: 11)
        value.advance(at: 0, visible: true, reducedMotion: true)
        value.prepare(width: 760, viewportWidth: 1000)
        return value
    }
    @Test func sourceHalfExpandFormatsWholeRowsAndPromoPercentWithoutRoundingBusinessValues() {
        var value = checkout()
        #expect(value.rowNumbers["fraction"]?.text == "€3")
        #expect(value.subtotal == 2.5 && value.total == 2.5 && value.subtotalText == "€2.50")
        _ = value.input(
            field: "promo", text: "HALF", selection: NSRange(location: 4, length: 0), at: 1)
        value.activate("apply", at: 1)
        let effects = value.takeEffects()
        guard case .validatePromo(let request, _) = effects.last else {
            Issue.record("Expected promo provider request")
            return
        }
        value.resolvePromo(id: request, outcome: .valid(0.025), at: 1.3)
        #expect(value.promoMessage?.text == "3% off applied")
        #expect(value.promo?.rate == 0.025 && value.discount == 0.0625 && value.total == 2.4375)
        let fractional = checkout(price: 2.125)
        #expect(fractional.subtotal == 2.125 && fractional.subtotalText == "€2.13")
        #expect(
            value.moneyFormatter.roundingMode == .halfUp
                && value.wholeFormatter.roundingMode == .halfUp
                && value.percentFormatter.roundingMode == .halfUp
                && value.promoPercentFormatter.roundingMode == .halfUp)
    }
    @Test func midCartSlidePreservesNormalizedGradientEndpointsThroughCodableTransport() throws {
        var value = checkout(), before = DrawingList<ControlAction>(width: 1000, height: 1000)
        let bounds = Rect(10, 20, 760, value.contentHeight)
        value.draw(in: bounds, into: &before)
        let baseline = try #require(
            before.commands.compactMap {
                command -> (Rect, UIChartVertex, UIChartVertex, [UIGradientStop])? in
                if case .linearGradient(let r, let a, let b, let stops) = command {
                    return (r, a, b, stops)
                }
                return nil
            }.first)
        value.advance(at: 1, visible: true, reducedMotion: false)
        value.activate("next", at: 1)
        value.advance(at: 1.07, visible: true, reducedMotion: false)
        value.prepare(width: 760, viewportWidth: 1000)
        #expect(
            value.displayedStep == .cart && value.step == .details && value.paneOffset < 0
                && value.paneOpacity > 0 && value.paneOpacity < 1)
        var drawing = DrawingList<ControlAction>(width: 1000, height: 1000)
        value.draw(in: bounds, into: &drawing)
        let transported = try JSONDecoder().decode(
            DrawingList<ControlAction>.self, from: JSONEncoder().encode(drawing))
        let gradient = try #require(
            transported.commands.compactMap {
                command -> (Rect, UIChartVertex, UIChartVertex, [UIGradientStop])? in
                if case .linearGradient(let r, let a, let b, let stops) = command {
                    return (r, a, b, stops)
                }
                return nil
            }.first)
        #expect(
            abs(gradient.0.x - baseline.0.x - value.paneOffset) < 0.000001
                && gradient.0.y == baseline.0.y)
        #expect(gradient.1 == baseline.1 && gradient.2 == baseline.2)
        #expect(gradient.3.map(\.location) == baseline.3.map(\.location))
        #expect(gradient.3.allSatisfy { abs($0.ink.a - value.paneOpacity) < 0.000001 })
        #expect(gradient.3.map(\.ink.role) == baseline.3.map(\.ink.role))
    }
    @Test func countryPopupStaysReachableWhenAnOpenAnchorMovesOutsideTheViewport() throws {
        var value = checkout()
        value.activate("next", at: 0)
        value.prepare(width: 300, viewportWidth: 390)
        value.activate("country", at: 0)
        let viewport = Rect(20, 40, 390, 300)
        for y in [-1500.0, -200, 100, 500, 1500] {
            let bounds = Rect(-100, y, 300, value.contentHeight),
                popup = try #require(value.countryPopup(in: bounds, viewport: viewport))
            #expect(viewport.inset(8).contains(popup, tolerance: 0.000001))
            var list = DrawingList<ControlAction>(width: 450, height: 400)
            value.drawOverlay(in: bounds, viewport: viewport, into: &list)
            #expect(
                !list.hits.isEmpty
                    && list.hits.allSatisfy {
                        viewport.contains($0.rect) && popup.contains($0.rect)
                    })
            #expect(list.hits.contains { $0.value == "pages.checkout.country.0" })
        }
        let short = Rect(0, 0, 100, 80),
            popup = try #require(
                value.countryPopup(in: Rect(0, 500, 300, value.contentHeight), viewport: short))
        #expect(short.inset(8).contains(popup, tolerance: 0.000001) && popup.height <= 64)
        #expect(
            value.countryPopup(
                in: Rect(0, 0, 300, value.contentHeight), viewport: Rect(0, 0, 16, 16)) == nil)
    }
}
