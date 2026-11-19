import Foundation
import Testing
import OneShotUI

struct CheckoutTests {
    func model(promo: Bool = true) -> UICheckout {
        var c = UICheckout(
            items: [
                .init(id: "pro", name: "Pro plan", detail: "Annual · 5 seats", price: 1152, qty: 1),
                .init(
                    id: "storage", name: "Extra storage", detail: "100 GB add-on", price: 48, qty: 1
                ),
            ], defaultDetails: .init(name: "Alex Lee", email: "alex@northwind.example"),
            promoEnabled: promo, currentYear: 2026, currentMonth: 11)
        c.advance(at: 0, visible: true, reducedMotion: true)
        return c
    }
    func edit(_ c: inout UICheckout, _ field: String, _ text: String, at now: Double = 0)
        -> UIFormattedEdit
    {
        c.input(
            field: field, text: text, selection: NSRange(location: text.utf16.count, length: 0),
            at: now)
    }
    func payment(
        _ c: inout UICheckout, card: String = "4242424242424242", expiry: String = "1227",
        cvc: String = "123", at now: Double = 0
    ) {
        c.activate("next", at: now)
        c.activate("next", at: now)
        _ = edit(&c, "card", card, at: now)
        _ = edit(&c, "expiry", expiry, at: now)
        _ = edit(&c, "cvc", cvc, at: now)
    }
    @Test func sourceCartBoundsRemovalEmptyAndRestartRestoreInitialSnapshot() {
        var c = model()
        #expect(
            c.subtotal == 1200 && abs(c.tax - 97.2) < 0.00001 && abs(c.total - 1297.2) < 0.00001)
        c.setQuantity("pro", quantity: 200, at: 1)
        #expect(c.items[0].qty == 20)
        c.setQuantity("pro", quantity: -4, at: 2)
        #expect(c.items[0].qty == 1)
        let end = c.key("End", focused: "qty.pro", at: 2),
            home = c.key("Home", focused: "qty.pro", at: 2)
        #expect(end && home && c.items[0].qty == 1)
        c.removeItem("pro", at: 3)
        c.removeItem("storage", at: 4)
        #expect(c.items.isEmpty && c.total == 0)
        payment(&c, at: 4)
        c.activate("pay", at: 4)
        let effects = c.takeEffects()
        guard case .pay(let id, let order, _) = effects.last else {
            Issue.record("Expected payment request")
            return
        }
        #expect(order.items.isEmpty && order.total == 0)
        c.resolvePayment(id: id, outcome: .success, at: 5)
        c.activate("restart", at: 6)
        #expect(
            c.items.count == 2 && c.items[0].qty == 1 && c.step == .cart && c.promo == nil
                && c.card.isEmpty)
    }
    @Test func onlySourceEmailRuleBlocksDetailsAndRequestsNativeFocus() {
        var c = model()
        c.activate("next", at: 0)
        _ = edit(&c, "name", "")
        _ = edit(&c, "address", "")
        _ = edit(&c, "email", " bad@example.com")
        c.activate("next", at: 0)
        let bad = c.takeEffects()
        #expect(c.step == .details && c.emailError && bad.contains(.focusReveal("email")))
        _ = edit(&c, "email", "a@b.c")
        c.activate("next", at: 0)
        #expect(c.step == .payment && !c.emailError)
    }
    @Test func cardFormattingBrandsAsciiMaskAndSelectionTrackDigits() {
        #expect(UICheckout.formatCard("378282246310005999") == "3782 822463 10005")
        #expect(UICheckout.formatCard("424242424242424242") == "4242 4242 4242 4242")
        #expect(
            UICheckout.formatExpiry("3") == "03" && UICheckout.formatExpiry("1227") == "12 / 27")
        #expect(
            UICheckout.brand("222") == "Mastercard" && UICheckout.brand("27") == "Mastercard"
                && UICheckout.brand("28") == nil)
        #expect(UICheckout.digits("٤٢42💳") == "42")
        var c = model()
        let result = edit(&c, "card", "42424242")
        #expect(result.text == "4242 4242" && result.selection.location == 9 && c.brand == "VISA")
        let partial = c.input(
            field: "card", text: "42421234", selection: NSRange(location: 4, length: 2), at: 0)
        #expect(partial.text == "4242 1234" && partial.selection == NSRange(location: 4, length: 3))
        let marked = c.input(
            field: "card", text: "未", selection: NSRange(location: 1, length: 0), isComposing: true,
            at: 0)
        #expect(marked.text == "未" && c.card == partial.text)
    }
    @Test func expiryDeletionUsesTheSourceSlashEscapeAndCVCHasNoPasswordMask() {
        var c = model()
        _ = edit(&c, "expiry", "123")
        let first = edit(&c, "expiry", "12 / ")
        #expect(first.text == "12")
        _ = edit(&c, "cvc", "12a345")
        c.prepare(width: 760, viewportWidth: 1000)
        #expect(c.cvc == "1234")
    }
    @Test func sourceCardChecksUseInjectedMonthAndDoNotInventLuhnValidation() {
        var c = model()
        payment(&c, card: "1111111111111111", expiry: "1126", cvc: "123")
        c.activate("pay", at: 0)
        let effects = c.takeEffects()
        guard case .pay(_, _, let card) = effects.last else {
            Issue.record("Length-valid non-Luhn card must reach provider")
            return
        }
        #expect(card.number == "1111111111111111" && card.expMonth == 11 && card.expYear == 2026)
        var expired = model()
        payment(&expired, expiry: "1026")
        expired.activate("pay", at: 0)
        let expiredEffects = expired.takeEffects()
        #expect(
            expired.paymentErrors["expiry"] == "This card has expired"
                && expiredEffects.contains(.focusReveal("expiry")))
        var amex = model()
        payment(&amex, card: "378282246310005", cvc: "123")
        amex.activate("pay", at: 0)
        #expect(amex.paymentErrors["cvc"] == "4 digits on the front")
        _ = edit(&amex, "cvc", "1234")
        amex.activate("pay", at: 0)
        let amexEffects = amex.takeEffects()
        #expect(amex.paying && amexEffects.count == 2)
    }
    @Test func promoCapturesTrimmedUppercaseCodeAndClampsRateAndRetainsOldDiscountOnFailure() {
        var c = model()
        _ = edit(&c, "promo", " save10 ")
        c.activate("apply", at: 0)
        let requested = c.takeEffects()
        guard case .validatePromo(let id, let code) = requested.last else {
            Issue.record("Missing promo request")
            return
        }
        #expect(code == "SAVE10" && c.checking)
        _ = edit(&c, "promo", "changed", at: 0.1)
        c.activate("apply", at: 0.1)
        let duplicate = c.takeEffects()
        #expect(duplicate.isEmpty)
        c.resolvePromo(id: id, outcome: .valid(0.1), at: 0.3)
        #expect(c.promo?.code == "SAVE10" && c.discount == 120 && abs(c.total - 1167.48) < 0.00001)
        c.activate("apply", at: 0.4)
        let retry = c.takeEffects()
        guard case .validatePromo(let retryID, _) = retry.last else {
            Issue.record("Missing second request")
            return
        }
        c.resolvePromo(id: retryID, outcome: .failure("Offline"), at: 0.7)
        #expect(c.promoMessage?.text == "Offline" && c.discount == 120)
        c.activate("apply", at: 0.8)
        let third = c.takeEffects()
        guard case .validatePromo(let thirdID, _) = third.last else {
            Issue.record("Missing third request")
            return
        }
        c.resolvePromo(id: thirdID, outcome: .valid(2), at: 1)
        #expect(c.promo?.rate == 1 && c.total == 0)
    }
    @Test func emptyAndInvalidPromoHaveExactMessagesAndNoUnrequestedWork() {
        var c = model()
        c.activate("apply", at: 0)
        let empty = c.takeEffects()
        #expect(empty.isEmpty && c.promoMessage?.text == "Enter a promo code")
        _ = edit(&c, "promo", "x")
        c.activate("apply", at: 0)
        let requests = c.takeEffects()
        guard case .validatePromo(let id, _) = requests.last else {
            Issue.record("Missing request")
            return
        }
        c.resolvePromo(id: id, outcome: .invalid, at: 1)
        #expect(c.promoMessage?.text == "That code isn’t valid")
        _ = edit(&c, "promo", "y", at: 1)
        #expect(c.promoMessage == nil)
        var none = model(promo: false)
        _ = edit(&none, "promo", "SAVE10")
        none.activate("apply", at: 0)
        let disabled = none.takeEffects()
        #expect(disabled.isEmpty)
    }
    @Test func paymentCapturesOrderSupportsFailureRetryAndOnlyCompletesAfterProviderSuccess() {
        var c = model()
        payment(&c)
        c.activate("pay", at: 1)
        c.activate("pay", at: 1)
        let first = c.takeEffects()
        guard case .pay(let id, let order, let card) = first.last else {
            Issue.record("Missing payment request")
            return
        }
        #expect(first.count == 1 && c.paying && c.step == .payment && card.brand == "VISA")
        _ = edit(&c, "name", "Changed", at: 1.1)
        c.resolvePayment(id: id, outcome: .failure("Declined"), at: 2)
        #expect(c.paymentFailure == "Declined" && !c.paying && order.details.name == "Alex Lee")
        _ = edit(&c, "expiry", "1228", at: 2)
        #expect(c.paymentFailure == "Declined")
        _ = edit(&c, "card", "5555555555554444", at: 2)
        #expect(c.paymentFailure == nil)
        c.activate("pay", at: 2)
        let retry = c.takeEffects()
        guard case .pay(let retryID, let retryOrder, _) = retry.last else {
            Issue.record("Missing retry request")
            return
        }
        c.resolvePayment(id: retryID, outcome: .success, at: 3)
        let complete = c.takeEffects()
        #expect(c.step == .done && complete == [.completed(retryOrder)])
        c.resolvePayment(id: id, outcome: .success, at: 4)
        let stale = c.takeEffects()
        #expect(stale.isEmpty && c.lastTime == 3)
    }
    @Test func rejectsNonfiniteAndEarlierTimesBeforeAnyMutationAndIgnoresUnmountedOutcomes() {
        var c = model()
        _ = edit(&c, "promo", "SAVE10", at: 2)
        c.activate("apply", at: 2)
        let effects = c.takeEffects()
        guard case .validatePromo(let id, _) = effects.last else {
            Issue.record("Missing request")
            return
        }
        c.resolvePromo(id: id, outcome: .valid(1), at: .nan)
        c.resolvePromo(id: id, outcome: .valid(1), at: 1)
        c.activate("next", at: .infinity)
        c.setQuantity("pro", quantity: 5, at: 1)
        let rejected = c.input(
            field: "name", text: "Changed", selection: NSRange(location: 7, length: 0), at: .nan)
        #expect(
            !rejected.accepted && c.checking && c.promo == nil && c.step == .cart
                && c.items[0].qty == 1 && c.details.name == "Alex Lee")
        c.unmount(at: 3)
        c.resolvePromo(id: id, outcome: .valid(1), at: 4)
        #expect(!c.mounted && !c.checking && c.promo == nil && c.lastTime == 3)
    }
    @Test func containerBreakpointCachedMetricsAndCountryMenuAreNativeHostReady() {
        var c = model()
        let original = c.layoutRevision
        let h = c.measure(width: 719, viewportWidth: 1200)
        #expect(c.layoutRevision == original && h > 0)
        c.prepare(width: 719, viewportWidth: 1200)
        let narrow = c.geometry(in: Rect(0, 0, 719, 1000))
        #expect(narrow?.wide == false)
        c.prepare(width: 720, viewportWidth: 800)
        let revision = c.layoutRevision
        c.prepare(width: 720, viewportWidth: 800)
        #expect(c.layoutRevision == revision)
        c.activate("next", at: 0)
        c.prepare(width: 720, viewportWidth: 800)
        let editors = c.editors(in: Rect(10, 20, 720, 1000))
        #expect(editors.count == 5 && editors.first?.text == "Alex Lee")
        c.activate("country", at: 0)
        let down = c.key("ArrowDown", at: 0), enter = c.key("Enter", at: 0)
        #expect(down && enter && c.details.country == "United Kingdom" && c.countryMenu == nil)
        c.activate("country", at: 0)
        var list = DrawingList<ControlAction>(width: 900, height: 900)
        c.drawOverlay(in: Rect(10, 20, 720, 1000), viewport: Rect(0, 0, 900, 900), into: &list)
        #expect(list.hits.contains { $0.value == "pages.checkout.country.1" })
        #expect(
            list.commands.contains {
                if case .backdrop = $0 { return true }
                return false
            })
    }
    @Test func visualWaitExitAndSuccessConfettiAreFiniteAndHiddenDoesNotReplay() {
        var c = model()
        c.advance(at: 0, visible: true, reducedMotion: false)
        payment(&c)
        c.advance(at: 1, visible: true, reducedMotion: false)
        c.activate("pay", at: 1)
        let requests = c.takeEffects()
        guard case .pay(let id, _, _) = requests.last else {
            Issue.record("Missing payment request")
            return
        }
        c.resolvePayment(id: id, outcome: .success, at: 2)
        #expect(c.displayedStep == .payment && c.step == .done)
        c.advance(at: 2.14, visible: true, reducedMotion: false)
        #expect(c.displayedStep == .done && c.confettiBegan == nil)
        c.advance(at: 2.261, visible: true, reducedMotion: false)
        #expect(c.confettiBegan != nil)
        c.advance(at: 20, visible: false, reducedMotion: false)
        #expect(!c.isAnimating && c.confettiBegan == nil && c.nextDeadline == nil)
        c.advance(at: 21, visible: true, reducedMotion: false)
        #expect(!c.isAnimating)
    }
}
