import Foundation
import CoreText
import Testing
import OneShotUI

struct UpgradeCookieTests {
    let categories: [UICookieCategory] = [
        .init(
            "essential", label: "Essential", description: "Required for the site to work",
            required: true),
        .init("analytics", label: "Analytics", description: "Anonymous usage stats"),
        .init("marketing", label: "Marketing", description: "Personalised ads"),
    ]
    func cookie(width: Double = 320, height: Double = 280, reduced: Bool = true) -> UICookieConsent
    {
        var model = UICookieConsent(categories: categories)
        model.advance(at: 0, visible: true, reducedMotion: reduced)
        model.setOpen(true, at: 0)
        model.prepare(in: Rect(0, 0, width, height))
        return model
    }
    @Test func interruptedConsentAndOfferExitPreserveTheDisplayedFrame() {
        var consent = cookie(reduced: false)
        consent.advance(at: 0.07, visible: true, reducedMotion: false)
        let alpha = consent.opacity, y = consent.translationY
        consent.setOpen(false, at: 0.07)
        #expect(abs(consent.opacity - alpha) < 0.000001 && abs(consent.translationY - y) < 0.000001)
        consent.advance(at: 0.1, visible: true, reducedMotion: false)
        let fading = consent.opacity, exitY = consent.translationY
        consent.setOpen(true, at: 0.1)
        #expect(
            abs(consent.opacity - fading) < 0.000001 && abs(consent.translationY - exitY) < 0.000001
        )
        var upgrade = UIUpgradePrompt(used: 10, behavior: .sourcePreview)
        upgrade.advance(at: 0, visible: true, reducedMotion: false)
        _ = upgrade.activate(.newProject, at: 0)
        upgrade.advance(at: 0.07, visible: true, reducedMotion: false)
        let offerAlpha = upgrade.cardOpacity, offerY = upgrade.cardY
        _ = upgrade.activate(.later, at: 0.07)
        #expect(
            abs(upgrade.cardOpacity - offerAlpha) < 0.000001
                && abs(upgrade.cardY - offerY) < 0.000001)
        upgrade.advance(at: 0.1, visible: true, reducedMotion: false)
        let departing = upgrade.cardOpacity, departureY = upgrade.cardY
        _ = upgrade.activate(.newProject, at: 0.1)
        #expect(
            !upgrade.isExiting && abs(upgrade.cardOpacity - departing) < 0.000001
                && abs(upgrade.cardY - departureY) < 0.000001)
    }
    @Test func confettiCapturesOfferCenterOnceAcrossWaitAndSmallerProCard() {
        var model = UIUpgradePrompt(used: 10, behavior: .sourcePreview)
        model.advance(at: 0, visible: true, reducedMotion: false)
        _ = model.activate(.newProject, at: 0)
        model.advance(at: 1, visible: true, reducedMotion: false)
        model.prepare(width: 320)
        let bounds = Rect(100, 200, 320, 1000), anchor = model.burstAnchor(in: bounds)!,
            offerHeight = model.contentHeight
        _ = model.activate(.upgrade, at: 1, confettiOrigin: anchor)
        #expect(model.burstOrigin == anchor && !model.burstOriginIsLocal)
        model.advance(at: 1.15, visible: true, reducedMotion: false)
        model.prepare(width: 320)
        #expect(model.contentHeight < offerHeight && model.burstOrigin == anchor)
    }
    @Test func restoreAdvancesClockAndRejectsEarlierInput() {
        var model = cookie(reduced: false)
        _ = model.activate(.customise, at: 1)
        _ = model.activate(.toggle("analytics"), at: 1)
        model.restore(.init(kind: .reject, allowed: ["essential": true]), at: 100)
        let earlier = model.activate(.toggle("marketing"), at: 2)
        #expect(
            model.lastTime == 100 && earlier == nil && model.allowed["marketing"] == false
                && model.switchScaleX("analytics") == 1)
    }
    @Test func optionalDefaultOnIsADraftAndRejectDoesNotEraseIt() {
        var model = UICookieConsent(
            categories: categories + [
                .init(
                    "preferences", label: "Preferences", description: "Remember display settings",
                    defaultOn: true)
            ])
        model.advance(at: 0, visible: true, reducedMotion: true)
        model.setOpen(true, at: 0)
        #expect(model.allowed["preferences"] == true)
        let choice = model.activate(.reject, at: 1)
        #expect(choice?.allowed["preferences"] == false && model.allowed["preferences"] == true)
    }
    @Test func sourceUpgradeQuotaOnlyOffersAfterTheBlockedEleventhProject() {
        var model = UIUpgradePrompt(behavior: .sourcePreview)
        model.advance(at: 0, visible: true, reducedMotion: true)
        model.prepare(width: 320)
        #expect(model.used == 8 && model.card == .hidden)
        let observed1 = model.activate(.newProject, at: 1)
        #expect(observed1 == .previewProjectAdded(9))
        #expect(model.used == 9 && model.card == .hidden)
        let observed2 = model.activate(.newProject, at: 2)
        #expect(
            observed2
                == .lastFreeProject(
                    title: "That was your last free project", description: "Upgrade for unlimited"))
        #expect(model.used == 10 && model.card == .hidden)
        _ = model.activate(.newProject, at: 3)
        #expect(model.card == .offer && model.used == 10)
        _ = model.activate(.later, at: 4)
        #expect(model.card == .hidden)
        _ = model.activate(.newProject, at: 5)
        #expect(model.card == .offer && model.used == 10)
        let observed3 = model.activate(.upgrade, at: 6)
        #expect(observed3 == .previewProEnabled && model.isPro)
        let observed4 = model.activate(.newProject, at: 7)
        #expect(observed4 == .previewProjectAdded(11) && model.displayedProgress == 1)
    }
    @Test func reusableUpgradeRequiresHostConfirmationAndNeverInventsPurchaseSuccess() {
        var model = UIUpgradePrompt(used: 10)
        model.advance(at: 0, visible: true, reducedMotion: true)
        _ = model.activate(.newProject, at: 0)
        let observed5 = model.activate(.upgrade, at: 1)
        #expect(observed5 == .upgradeRequested && !model.isPro && model.card == .offer)
        model.confirmPro(at: 2)
        #expect(model.isPro)
        let observed6 = model.activate(.newProject, at: 3)
        #expect(observed6 == .createProjectRequested && model.used == 10)
        model.setUsed(11, at: 4)
        #expect(model.used == 11)
    }
    @Test func upgradeHasFinitePulseShakeWaitExitEntranceAndConfetti() {
        var model = UIUpgradePrompt(behavior: .sourcePreview)
        model.advance(at: 0, visible: true, reducedMotion: false)
        _ = model.activate(.newProject, at: 0)
        model.advance(at: 0.175, visible: true, reducedMotion: false)
        #expect(abs(model.barScaleY - 1.8) < 0.001)
        model.advance(at: 1, visible: true, reducedMotion: false)
        #expect(model.barScaleY == 1 && !model.isAnimating)
        _ = model.activate(.newProject, at: 1)
        _ = model.activate(.newProject, at: 2)
        model.advance(at: 3, visible: true, reducedMotion: false)
        _ = model.activate(.newProject, at: 3)
        model.advance(at: 3.1, visible: true, reducedMotion: false)
        #expect(abs(model.shakeX + 4) < 0.001)
        model.advance(at: 4, visible: true, reducedMotion: false)
        _ = model.activate(.upgrade, at: 4)
        #expect(model.displayedCard == .offer && model.isExiting && model.nextDeadline == 4.15)
        model.advance(at: 4.15, visible: true, reducedMotion: false)
        #expect(model.displayedCard == .pro && model.cardOpacity == 0)
        model.advance(at: 7, visible: true, reducedMotion: false)
        #expect(!model.isAnimating && model.nextDeadline == nil && model.confettiBegan == nil)
    }
    @Test func upgradeUnavailableAndReducedMotionSettleEveryClockWithoutReplay() {
        for reduced in [false, true] {
            var model = UIUpgradePrompt(used: 10, behavior: .sourcePreview)
            model.advance(at: 0, visible: true, reducedMotion: reduced)
            _ = model.activate(.newProject, at: 0)
            model.advance(at: 1, visible: true, reducedMotion: reduced)
            model.prepare(width: 320)
            _ = model.activate(.upgrade, at: 1)
            model.prepare(width: 320)
            model.advance(at: 1.01, visible: false, reducedMotion: reduced)
            model.prepare(width: 320)
            #expect(model.geometry(in: Rect(0, 0, 320, 1000))?.title.joined() == "You’re on Pro")
            #expect(!model.isAnimating && model.nextDeadline == nil && model.displayedCard == .pro)
            model.advance(at: 2, visible: true, reducedMotion: reduced)
            #expect(!model.isAnimating)
        }
    }
    @Test func upgradePreparedLayoutCachesAndWrapsItsAuthoredButtons() {
        var model = UIUpgradePrompt(used: 10, behavior: .sourcePreview)
        model.advance(at: 0, visible: true, reducedMotion: true)
        _ = model.activate(.newProject, at: 0)
        model.prepare(width: 180)
        let revision = model.layoutRevision, g = model.geometry(in: Rect(0, 0, 180, 1000))!
        #expect(g.upgrade.y > g.later.y && g.card.contains(g.upgrade))
        for _ in 0..<500 { model.prepare(width: 180) }
        #expect(model.layoutRevision == revision)
        model.prepare(width: 320)
        #expect(model.layoutRevision == revision + 1)
    }
    @Test func cookieRequiredAndDefaultChoicesUseSourceThreeDecisionShapes() {
        for kind in [UICookieChoice.Kind.accept, .reject, .custom] {
            var model = cookie()
            let choice: UICookieChoice?
            if kind == .accept {
                choice = model.activate(.accept, at: 1)
            } else if kind == .reject {
                choice = model.activate(.reject, at: 1)
            } else {
                _ = model.activate(.customise, at: 1)
                _ = model.activate(.toggle("analytics"), at: 1)
                choice = model.activate(.customise, at: 2)
            }
            #expect(choice?.kind == kind && choice?.allowed["essential"] == true && model.open)
            #expect(choice?.allowed["analytics"] == (kind != .reject))
            #expect(choice?.allowed["marketing"] == (kind == .accept))
            #expect(!model.custom)
        }
    }
    @Test func cookieCustomDraftSurvivesAcceptRejectAndControlledReopen() {
        var model = cookie()
        _ = model.activate(.customise, at: 0)
        _ = model.activate(.toggle("analytics"), at: 0)
        _ = model.activate(.toggle("essential"), at: 0)
        #expect(model.allowed["essential"] == true)
        _ = model.activate(.reject, at: 1)
        model.setOpen(false, at: 1)
        model.setOpen(true, at: 2)
        _ = model.activate(.customise, at: 2)
        #expect(model.allowed["analytics"] == true && model.allowed["marketing"] == false)
        #expect(
            !model.focusOrder.contains("category.essential")
                && model.focusOrder.contains("category.analytics"))
    }
    @Test func cookiePersistenceIsAnInjectedCodablePayloadAndUnknownIDsAreIgnored() throws {
        let
            input = UICookieChoice(
                kind: .custom, allowed: ["essential": false, "analytics": true, "unknown": true]),
            data = try JSONEncoder().encode(input),
            decoded = try JSONDecoder().decode(UICookieChoice.self, from: data)
        var model = UICookieConsent(categories: categories)
        model.restore(decoded, at: 0)
        #expect(
            !model.open
                && model.allowed == ["essential": true, "analytics": true, "marketing": false])
        #expect(model.lastDecision?.allowed == model.allowed)
    }
    @Test func cookieContentScrollIsBoundedAndCanRevealFooterAfterExpansion() {
        var model = cookie(width: 260)
        _ = model.activate(.customise, at: 0)
        model.prepare(in: Rect(0, 0, 260, 280))
        let g = model.geometry(in: Rect(0, 0, 260, 280))!
        #expect(g.maximumScroll > 0)
        model.reveal("accept", in: Rect(0, 0, 260, 280))
        let revealed = model.geometry(in: Rect(0, 0, 260, 280))!,
            button = revealed.buttons.first { $0.id == "accept" }!
        #expect(
            button.rect.y + button.rect.height <= revealed.panel.y + revealed.panel.height + 0.01)
        let observed7 = model.scroll(by: 1_000_000)
        #expect(observed7)
        let observed8 = model.scroll(by: 1_000_000)
        #expect(!observed8)
        let observed9 = model.scroll(by: -1_000_000)
        #expect(observed9)
        let observed10 = model.scroll(by: -1)
        #expect(!observed10)
    }
    @Test func consentEntranceCollapseSwitchAndExitAreFiniteAndInertAfterDecisionOwnerCloses() {
        var model = cookie(reduced: false)
        #expect(model.isAnimating && model.opacity == 0 && model.translationY == 40)
        model.advance(at: 1, visible: true, reducedMotion: false)
        _ = model.activate(.customise, at: 1)
        model.prepare(in: Rect(0, 0, 320, 280))
        _ = model.activate(.toggle("analytics"), at: 1)
        model.advance(at: 1.1, visible: true, reducedMotion: false)
        #expect(
            model.categoryProgress > 0 && model.categoryProgress < 1
                && model.switchPosition("analytics") > 0)
        model.advance(at: 2, visible: true, reducedMotion: false)
        #expect(!model.isAnimating)
        _ = model.activate(.accept, at: 2)
        model.setOpen(false, at: 2)
        #expect(model.isExiting && model.nextDeadline == 2.2)
        let observed11 = model.activate(.reject, at: 2.1)
        #expect(observed11 == nil)
        model.advance(at: 2.2, visible: true, reducedMotion: false)
        #expect(!model.mounted && !model.isAnimating && model.nextDeadline == nil)
    }
    @Test func cookieUnavailableAndReducedMotionSettleAndRepeatedPrepareNeverShapesAgain() {
        var model = cookie(reduced: false)
        _ = model.activate(.customise, at: 0)
        model.prepare(in: Rect(0, 0, 320, 280))
        let revision = model.layoutRevision
        model.advance(at: 0.1, visible: false, reducedMotion: false)
        #expect(!model.isAnimating && model.categoryProgress == 1)
        for i in 1...500 {
            model.advance(at: Double(i), visible: false, reducedMotion: false)
            model.prepare(in: Rect(0, 0, 320, 280))
        }
        #expect(model.layoutRevision == revision)
        model.advance(at: 501, visible: true, reducedMotion: true)
        #expect(!model.isAnimating)
    }
    @Test func emittedActionCaptionRectsFitRealCoreTextAtNarrowAndWideWidths() {
        func requireCaptions(_ list: DrawingList<ControlAction>, _ titles: [String]) {
            for title in titles {
                let captions = list.commands.compactMap { command -> (Rect, Double)? in
                    if case .centerText(let rect, let text, let size, _, _) = command, text == title
                    {
                        return (rect, size)
                    }
                    return nil
                }
                #expect(captions.count == 1)
                for (rect, size) in captions {
                    let line = CTLineCreateWithAttributedString(
                        TextTypography.attributed([StyledTextRun(title, .text)], size: size))
                    let measured = CTLineGetTypographicBounds(line, nil, nil, nil)
                    #expect(rect.width + 0.001 >= measured)
                }
            }
        }
        for width in [294.0, 444] {
            for coarse in [false, true] {
                var upgrade = UIUpgradePrompt(used: 10, behavior: .sourcePreview)
                upgrade.advance(at: 0, visible: true, reducedMotion: true)
                _ = upgrade.activate(.newProject, at: 0)
                upgrade.prepare(width: width, coarse: coarse)
                var upgradeList = DrawingList<ControlAction>(
                    width: width, height: upgrade.contentHeight + 20)
                upgrade.draw(
                    id: "upgrade", in: Rect(0, 0, width, upgrade.contentHeight + 20),
                    into: &upgradeList)
                requireCaptions(upgradeList, ["New project", "Maybe later", upgrade.upgradeLabel])
                for custom in [false, true] {
                    var consent = cookie(width: width)
                    if custom { _ = consent.activate(.customise, at: 0) }
                    consent.prepare(in: Rect(0, 0, width, 280), coarse: coarse)
                    var consentList = DrawingList<ControlAction>(width: width, height: 280)
                    consent.draw(id: "cookie", in: Rect(0, 0, width, 280), into: &consentList)
                    requireCaptions(
                        consentList,
                        [custom ? "Save choices" : "Customise", "Reject all", "Accept all"])
                    let buttons = consent.geometry(in: Rect(0, 0, width, 280))!.buttons
                    #expect(
                        buttons.first { $0.id == "reject" }?.rect.width
                            == buttons.first { $0.id == "accept" }?.rect.width)
                }
            }
        }
    }
    @Test func rejectAndAcceptHaveEqualTargetsCustomiseHasExpandedAXAndAllHitsAreClipped() {
        for width in [80.0, 260, 320, 700] {
            var model = cookie(width: width)
            _ = model.activate(.customise, at: 0)
            model.prepare(in: Rect(0, 0, width, 280), coarse: true)
            let bounds = Rect(0, 0, width, 280), g = model.geometry(in: bounds)!,
                reject = g.buttons.first { $0.id == "reject" }!,
                accept = g.buttons.first { $0.id == "accept" }!
            #expect(
                reject.rect.width == accept.rect.width && reject.rect.height == accept.rect.height)
            model.reveal("customise", in: bounds)
            var list = DrawingList<ControlAction>(width: width, height: 280)
            model.draw(id: "cookie", in: bounds, into: &list)
            #expect(list.hits.allSatisfy { bounds.contains($0.rect) })
            #expect(
                list.hits.first { $0.value == "cookie.customise" }?.accessibilityExpanded == true)
            var clips = 0
            for command in list.commands {
                if case .clip = command { clips += 1 }
                if case .clipRounded = command { clips += 1 }
                if case .unclip = command { clips -= 1 }
                #expect(clips >= 0)
            }
            #expect(clips == 0)
        }
    }
}
