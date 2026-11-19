import Foundation
import Testing
import OneShotUI

struct FormattedInputTests {
    func phone(_ state: inout UIPhoneInputState, _ text: String) -> UIFormattedEdit {
        state.edit(
            text, selection: NSRange(location: text.utf16.count, length: 0),
            original: state.display,
            originalSelection: NSRange(location: state.display.utf16.count, length: 0))
    }
    func currency(_ state: inout UICurrencyInputState, _ text: String) -> UIFormattedEdit {
        state.edit(
            text, selection: NSRange(location: text.utf16.count, length: 0),
            original: state.display,
            originalSelection: NSRange(location: state.display.utf16.count, length: 0))
    }
    @Test func internationalPrefixesAndUnicodeDigitsProduceCanonicalPhoneValues() {
        var state = UIPhoneInputState()
        _ = phone(&state, "+44 7700 900123")
        #expect(
            state.country.id == "GB" && state.digits == "7700900123"
                && state.display == "7700 900123")
        #expect(state.internationalValue == "+447700900123")
        _ = phone(&state, "0041 ７９ １２３ ４５ ６７")
        #expect(state.country.id == "CH" && state.display == "79 123 45 67")
        _ = phone(&state, "+999")
        #expect(state.display == "+999" && state.internationalValue.isEmpty)
        state.choose(UIPhoneCountry.examples[3])
        #expect(state.digits == "791234567" && state.prefixDraft == nil)
    }
    @Test func phoneSeparatorDeletionAndOverflowKeepEditsPredictable() {
        var state = UIPhoneInputState()
        _ = phone(&state, "791234567")
        let edit = state.edit(
            "79123 45 67", selection: NSRange(location: 2, length: 0), original: "79 123 45 67",
            originalSelection: NSRange(location: 3, length: 0))
        #expect(state.digits == "71234567" && edit.selection.location == 1)
        _ = phone(&state, "123456789012")
        #expect(state.digits == "123456789012" && state.message != nil)
        let old = state.display, result = phone(&state, String(repeating: "9", count: 65))
        #expect(!result.accepted && state.display == old)
    }
    @Test func exactAmountsSurviveCurrencyChangesWithoutFloatingPointRounding() {
        var state = UICurrencyInputState()
        _ = currency(&state, "123456789012345678901234567.50")
        #expect(state.amount == "123456789012345678901234567.50")
        #expect(state.display == "123’456’789’012’345’678’901’234’567.50")
        let exact = state.amount
        state.choose(UICurrency.examples[1])
        #expect(state.amount == exact && state.display == "123.456.789.012.345.678.901.234.567,50")
        _ = currency(&state, "")
        _ = currency(&state, ",")
        #expect(state.amount == "0." && state.display == "0,")
    }
    @Test func currencyPasteAcceptsExplicitConventionsAndRejectsLossyInput() {
        var state = UICurrencyInputState()
        for text in ["1,234.50", "1.234,50", "1’234.50", "１’２３４.５０"] {
            let result = currency(&state, text)
            #expect(result.accepted && state.amount == "1234.50")
        }
        for text in ["-12.50", "1e3", "12.3456", "1..2", "1’23", "1,,234", "1.234.567,890"] {
            let old = state.amount, result = currency(&state, text)
            #expect(!result.accepted && state.amount == old && state.message != nil)
        }
        #expect(currency(&state, "").accepted && state.amount.isEmpty)
    }
    @Test func currencyGroupDeletionRemovesTheAdjacentDigit() {
        var state = UICurrencyInputState(currency: UICurrency.examples[3])
        _ = currency(&state, "1234")
        let edit = state.edit(
            "1234", selection: NSRange(location: 1, length: 0), original: "1,234",
            originalSelection: NSRange(location: 2, length: 0))
        #expect(state.amount == "234" && state.display == "234" && edit.selection.location == 0)
    }
    @Test func currencyCaretCanRemainImmediatelyAfterTheDecimalMark() {
        var state = UICurrencyInputState()
        _ = currency(&state, "1234.50")
        let edit = state.edit(
            "1’234.50", selection: NSRange(location: 6, length: 0), original: state.display,
            originalSelection: NSRange(location: 6, length: 0))
        #expect(edit.selection == NSRange(location: 6, length: 0))
        state.choose(UICurrency.examples[1])
        let euro = state.edit(
            "1.234,50", selection: NSRange(location: 6, length: 1), original: state.display,
            originalSelection: NSRange(location: 6, length: 1))
        #expect(euro.selection == NSRange(location: 6, length: 1))
    }
}
