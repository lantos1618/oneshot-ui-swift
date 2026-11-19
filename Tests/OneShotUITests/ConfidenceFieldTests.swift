import Testing
import OneShotUI

struct ConfidenceFieldTests {
    @Test func onlyUncertainFieldsAreActionableAndResolutionReturnsTheSelectedValue() {
        var field = UIConfidenceField(
            "Date", value: "7 Nov", confidence: 0.54, prompt: "7 or 1 Nov?",
            options: ["7 Nov", "1 Nov"])
        #expect(field.needsReview)
        #expect(field.resolve(-1) == nil && field.resolve(2) == nil && field.needsReview)
        #expect(field.resolve(1) == "1 Nov" && field.resolvedValue == "1 Nov" && !field.needsReview)
        #expect(field.resolve(0) == nil && field.resolvedValue == "1 Nov")
        field.reset()
        #expect(field.needsReview && field.resolvedValue == "7 Nov")
        var high = UIConfidenceField("Name", value: "Alex", confidence: 0.98)
        #expect(!high.needsReview && high.resolve(0) == nil)
        #expect(!UIConfidenceField("Name", value: "Alex", confidence: 0.8).needsReview)
    }

    @Test func emptyOptionsHaveASafeSingleChoiceAndNonfiniteConfidenceRemainsReviewable() {
        var field = UIConfidenceField("Value", value: "Example", confidence: .nan, options: [])
        #expect(field.needsReview && field.options == ["Example"])
        #expect(field.resolve(0) == "Example")
    }

    @Test func nativeSemanticsChangeFromPopupToConfirmedStaticText() {
        var field = UIConfidenceField(
            "Date", value: "7 Nov", confidence: 0.54, options: ["7 Nov", "1 Nov"])
        var pending = DrawingList<ControlAction>(width: 300, height: 40)
        field.draw(id: "date", in: Rect(0, 0, 300, 40), expanded: true, into: &pending)
        #expect(pending.hits.first?.accessibilityRole == .popup)
        #expect(pending.hits.first?.accessibilityExpanded == true)
        #expect(pending.hits.first?.accessibilityHelp?.contains("54%") == true)
        _ = field.resolve(1)
        var confirmed = DrawingList<ControlAction>(width: 300, height: 40)
        field.draw(id: "date", in: Rect(0, 0, 300, 40), resolutionProgress: 0.5, into: &confirmed)
        #expect(confirmed.hits.first?.accessibilityRole == .staticText)
        #expect(confirmed.hits.first?.accessibilityLabel == "Date, 1 Nov, confirmed")
    }
}
