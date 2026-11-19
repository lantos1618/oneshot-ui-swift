import Foundation
import Testing
import OneShotUI

struct PricingTableTests {
    let plans: [UIPricingPlan] = [
        .init(
            name: "Starter", blurb: "For individuals getting started", monthly: 0,
            features: ["3 projects"], missing: ["SSO"]),
        .init(
            name: "Pro", blurb: "For growing teams that ship weekly", monthly: 24,
            features: ["Unlimited projects"], missing: ["SSO"], featured: true),
        .init(
            name: "Enterprise", blurb: "Security, scale and support", monthly: 79,
            features: ["Everything in Pro"], cta: "Contact sales"),
    ]
    func model(width: Double = 800, reduced: Bool = true) -> UIPricingTable {
        var value = UIPricingTable(plans: plans)
        value.advance(at: 0, visible: true, reducedMotion: reduced)
        value.prepare(width: width)
        return value
    }
    @Test func sourceAnnualPricesAndSavingsUseRoundedMonthlyPrice() {
        var value = model()
        #expect(value.discountHint == "-20%")
        #expect(value.monthlyPrices.map(\.text) == ["€0", "€24", "€79"])
        #expect(value.yearlyPrices.map(\.value) == [0, 19, 63])
        #expect(
            value.yearlyPrices.map(\.billing) == [
                "Free forever", "€228 billed yearly · save €60", "€756 billed yearly · save €192",
            ])
        let changed = value.setYearly(true, at: 1)
        #expect(changed && value.displayedYearly)
        let selected = value.activatePlan(at: 2, at: 1)
        #expect(selected == UIPricingChoice(plan: plans[2], yearly: true))
        #expect(selected?.plan.monthly == 79 && selected?.plan.cta == "Contact sales")
    }
    @Test func sourceMathRoundHandlesPositiveAndNegativeHalfPrices() {
        #expect(UIPricingTable.sourceRound(2.5) == 3)
        #expect(UIPricingTable.sourceRound(-2.5) == -2)
        #expect(
            UIPricingTable.sourceRound(-0.5) == 0 && UIPricingTable.sourceRound(-0.5).sign == .minus
        )
        #expect(UIPricingTable.sourceRound(0.49999999999999994) == 0)
        let value = UIPricingTable(plans: [
            .init(name: "Fraction", blurb: "", monthly: 100.2, features: [])
        ])
        #expect(value.yearlyPrices[0].billing == "€960 billed yearly · save €242.40")
    }
    @Test func gridAutoFitHasExact220MinimumAnd12Gap() throws {
        for (width, columns) in [(219.0, 1), (451, 1), (452, 2), (683, 2), (684, 3), (1200, 3)] {
            var value = model(width: width)
            value.prepare(width: width)
            let g = try #require(value.geometry(in: Rect(0, 0, width, 5000)))
            #expect(g.columns == columns)
            #expect(g.cards.allSatisfy { $0.bounds.width >= 220 })
            if columns > 1 {
                #expect(
                    abs(g.cards[1].bounds.x - g.cards[0].bounds.x - g.cards[0].bounds.width - 12)
                        < 0.000001)
            }
            if columns < 3 {
                #expect(
                    g.cards[columns].bounds.y >= g.cards[0].bounds.y + g.cards[0].bounds.height + 12
                )
            }
        }
    }
    @Test func waitModeKeepsOldBillingThenEntersNewBillingWithoutInitialAnimation() {
        var value = model(reduced: false)
        #expect(!value.isAnimating && value.billingOpacity == 1)
        _ = value.setYearly(true, at: 1)
        #expect(!value.displayedYearly && value.isBillingExiting && value.nextDeadline == 1.15)
        value.advance(at: 1.075, visible: true, reducedMotion: false)
        #expect(value.billingOpacity > 0 && value.billingOpacity < 1 && value.billingY < 0)
        value.advance(at: 1.15, visible: true, reducedMotion: false)
        #expect(
            value.displayedYearly && !value.isBillingExiting && abs(value.billingOpacity) < 0.000001
                && value.billingY == 3)
        value.advance(at: 2, visible: true, reducedMotion: false)
        #expect(
            !value.isAnimating && value.nextDeadline == nil && value.billingOpacity == 1
                && value.billingY == 0)
    }
    @Test func reversedWaitPreservesFrameAndInvalidClocksAreInert() {
        var value = model(reduced: false)
        _ = value.setYearly(true, at: 1)
        value.advance(at: 1.05, visible: true, reducedMotion: false)
        let opacity = value.billingOpacity, y = value.billingY
        _ = value.setYearly(false, at: 1.05)
        #expect(
            abs(value.billingOpacity - opacity) < 0.000001 && abs(value.billingY - y) < 0.000001)
        let before = value.lastTime, revision = value.formatRevision
        value.advance(at: .nan, visible: false, reducedMotion: true)
        value.hover(plan: 1, at: 0)
        let stale = value.setYearly(true, at: 0), invalid = value.activatePlan(at: 0, at: .infinity)
        #expect(
            !stale && invalid == nil && value.lastTime == before && value.formatRevision == revision
                && !value.yearly)
    }
    @Test func hiddenAndReducedMotionQuiesceEveryFiniteMotionWithoutReplay() {
        for reduced in [false, true] {
            var value = model(reduced: false)
            _ = value.setYearly(true, at: 1)
            value.hover(plan: 1, at: 1)
            value.advance(at: 1.01, visible: reduced, reducedMotion: reduced)
            #expect(
                !value.isAnimating && value.nextDeadline == nil && value.displayedYearly
                    && value.billingOpacity == 1)
            value.advance(at: 3, visible: true, reducedMotion: reduced)
            #expect(!value.isAnimating && value.hoverOffset(for: 1) == -3)
        }
    }
    @Test func exactHoverSpringSettlesAndReturnsToZero() {
        var value = model(reduced: false)
        value.hover(plan: 1, at: 1)
        value.advance(at: 1.15, visible: true, reducedMotion: false)
        #expect(
            value.hoverOffset(for: 1) < 0 && value.hoverOffset(for: 0) == 0 && value.isAnimating)
        value.advance(at: 1.31, visible: true, reducedMotion: false)
        #expect(value.hoverOffset(for: 1) == -3 && !value.isAnimating)
        value.hover(plan: nil, at: 2)
        value.advance(at: 3, visible: true, reducedMotion: false)
        #expect(value.hoverOffset(for: 1) == 0 && !value.isAnimating)
    }
    @Test func preparedDrawAndMeasureDoNotReformatOrReshape() {
        var value = model(width: 452), list = DrawingList<ControlAction>(width: 452, height: 3000)
        let layout = value.layoutRevision, format = value.formatRevision,
            metrics = value.numbers.map(\.metricRevision)
        for i in 1...250 {
            value.prepare(width: 452)
            value.advance(at: Double(i), visible: false, reducedMotion: false)
            value.draw(id: "pricing", in: Rect(0, 0, 452, value.contentHeight), into: &list)
            list.commands = []
            list.hits = []
        }
        #expect(
            value.layoutRevision == layout && value.formatRevision == format
                && value.numbers.map(\.metricRevision) == metrics)
        _ = value.setYearly(true, at: 251)
        value.prepare(width: 452)
        #expect(value.layoutRevision == layout && value.formatRevision == format)
        value.prepare(width: 684)
        #expect(value.layoutRevision == layout + 1 && value.formatRevision == format)
    }
    @Test func drawingCarriesRadioChoiceAndMissingFeatureSemanticsAndClippedHits() throws {
        var value = model(width: 214), list = DrawingList<ControlAction>(width: 214, height: 3000)
        value.draw(
            id: "pricing", in: Rect(0, 0, 214, value.contentHeight), focused: "pricing.yearly",
            into: &list)
        let monthly = try #require(list.hits.first { $0.value == "pricing.monthly" }),
            yearly = try #require(list.hits.first { $0.value == "pricing.yearly" })
        #expect(monthly.accessibilityRole == .radio && monthly.accessibilityChecked == true)
        #expect(yearly.accessibilityRole == .radio && yearly.accessibilityChecked == false)
        #expect(
            list.hits.contains {
                $0.value == "pricing.plan.2" && $0.accessibilityLabel == "Contact sales, Enterprise"
            })
        #expect(
            list.hits.contains {
                $0.accessibilityOnly == true
                    && $0.accessibilityLabel?.contains("Not included: SSO") == true
            })
        #expect(list.hits.allSatisfy { Rect(0, 0, 214, value.contentHeight).contains($0.rect) })
    }
    @Test func dataReplacementInvalidatesBothLayoutsOnceAndReturnsNewOriginalPlan() {
        var value = model()
        let revision = value.formatRevision, layout = value.layoutRevision
        let plan = UIPricingPlan(
            name: "Custom", blurb: "Different", monthly: 9, features: ["A"], missing: ["B"],
            featured: true, cta: "Ask")
        value.setPlans([plan], at: 1)
        value.prepare(width: 800)
        let choice = value.activatePlan(at: 0, at: 1)
        #expect(
            value.formatRevision == revision + 1 && value.layoutRevision == layout + 1
                && choice?.plan == plan)
        value.setPlans([plan], at: 2)
        value.prepare(width: 800)
        #expect(value.formatRevision == revision + 1 && value.layoutRevision == layout + 1)
    }
}
