import Foundation
import Testing
import OneShotUI

struct PermissionRequestTests {
    private func fixture() -> UIPermissionRequest {
        UIPermissionRequest(
            title: "Send an email to 12 people", reason: "You asked to let the launch list know.",
            recipients: ["Alex Lee", "Ben Kim", "Cara Mills"], total: 12, list: "Launch list",
            draft: .init(
                subject: "Launch moved to Thursday",
                body: "Hi all, the launch is moving to Thursday."), supportsUndo: true)
    }

    @Test func synchronousApprovalDoesNotClaimDeliveryButAwaitedCompletionDoes() throws {
        for outcome in [UIPermissionRequest.Outcome.immediate(nil), .immediate(true)] {
            var model = fixture()
            let requestValue = model.beginDecision(allowed: true, at: 0)
            let request = try #require(requestValue)
            let accepted = model.resolve(request, outcome: outcome, at: 1)
            #expect(accepted && model.phase == .sent && !model.confirmed)
            #expect(model.resultTitle == "Approved")
            #expect(model.resultSubtitle.contains("handed to the app"))
        }
        for outcome in [UIPermissionRequest.Outcome.settled(nil), .settled(true)] {
            var model = fixture()
            let requestValue = model.beginDecision(allowed: true, at: 0)
            let request = try #require(requestValue)
            let accepted = model.resolve(request, outcome: outcome, at: 1)
            #expect(accepted && model.phase == .sent && model.confirmed)
            #expect(model.resultTitle == "Sent to 12 people")
            #expect(!model.resultSubtitle.contains("handed to the app"))
        }
    }

    @Test func progressAndPromiseMustBothCompleteInEitherOrder() throws {
        var progressFirst = fixture()
        let firstValue = progressFirst.beginDecision(allowed: true, at: 0)
        let first = try #require(firstValue)
        let delivered = progressFirst.updateProgress(.init(sent: 12, total: 12), for: first, at: 1)
        #expect(delivered && progressFirst.phase == .sending && !progressFirst.confirmed)
        let settledFirst = progressFirst.resolve(first, outcome: .settled(nil), at: 2)
        #expect(settledFirst && progressFirst.phase == .sent && progressFirst.confirmed)

        var promiseFirst = fixture()
        let secondValue = promiseFirst.beginDecision(allowed: true, at: 0)
        let second = try #require(secondValue)
        _ = promiseFirst.updateProgress(.init(sent: 0, total: 12), for: second, at: 0)
        let settledSecond = promiseFirst.resolve(second, outcome: .settled(true), at: 1)
        #expect(settledSecond && promiseFirst.phase == .sending && promiseFirst.settled)
        _ = promiseFirst.updateProgress(.init(sent: 11, total: 12), for: second, at: 2)
        #expect(promiseFirst.resultSubtitle == "11 of 12 delivered")
        let completed = promiseFirst.updateProgress(.init(sent: 20, total: 12), for: second, at: 3)
        #expect(completed && promiseFirst.phase == .sent && promiseFirst.confirmed)
        #expect(promiseFirst.progress?.sent == 12)
        let duplicate = promiseFirst.resolve(second, outcome: .settled(true), at: 4)
        #expect(!duplicate)
    }

    @Test func failuresAndDeclinesReportOnlyWhatTheHostConfirmed() throws {
        for outcome in [UIPermissionRequest.Outcome.immediate(false), .settled(false), .failed] {
            var model = fixture()
            let requestValue = model.beginDecision(allowed: true, at: 0)
            let request = try #require(requestValue)
            _ = model.resolve(request, outcome: outcome, at: 1)
            #expect(model.phase == .failed && !model.confirmed)
            #expect(
                model.resultSubtitle == "The app reported a problem. Nothing was confirmed as done."
            )
            #expect(model.nextDeadline == nil)
        }
        for outcome in [UIPermissionRequest.Outcome.immediate(nil), .settled(false), .failed] {
            var model = fixture()
            let requestValue = model.beginDecision(allowed: false, at: 0)
            let request = try #require(requestValue)
            _ = model.resolve(request, outcome: outcome, at: 1)
            #expect(model.phase == .denied && !model.confirmed)
            #expect(model.resultSubtitle == "You declined this request.")
        }
        var denied = fixture()
        let requestValue = denied.beginDecision(allowed: false, at: 0)
        let request = try #require(requestValue)
        _ = denied.resolve(request, outcome: .settled(true), at: 1)
        #expect(denied.confirmed && denied.resultSubtitle == "The app confirmed nothing was run.")
    }

    @Test func editingPreservesTheActualPayloadAndResetPreservesUserChoices() throws {
        var model = fixture()
        _ = model.setAlways(true)
        _ = model.togglePreview()
        let editing = model.beginEditing(at: 0)
        #expect(editing)
        _ = model.updateDraft(.init(subject: " \n ", body: "Kept"))
        let blankRequest = model.beginDecision(allowed: true, at: 1)
        #expect(!model.canSend && blankRequest == nil)
        let payload = UIPermissionRequest.Draft(
            subject: "  Launch café 👩🏽‍💻  ", body: "  Keep all spaces.\nAnd this final line.\n")
        _ = model.updateDraft(payload)
        let back = model.back(at: 2)
        #expect(back && model.preview && model.draft == payload)
        _ = model.beginEditing(at: 3)
        let requestValue = model.beginDecision(allowed: true, at: 4)
        let request = try #require(requestValue)
        #expect(request.draft == payload && request.always)
        model.reset(at: 5)
        #expect(model.phase == .ask && model.draft == payload && model.always && !model.preview)
    }

    @Test func resetInvalidatesEveryPendingOutcomeAndNewRequestStartsWithoutOldProgress() throws {
        var model = fixture()
        let firstValue = model.beginDecision(allowed: true, at: 0)
        let first = try #require(firstValue)
        _ = model.updateProgress(.init(sent: 6, total: 12), for: first, at: 1)
        model.reset(at: 2)
        let staleOutcome = model.resolve(first, outcome: .settled(true), at: 3)
        let staleProgress = model.updateProgress(.init(sent: 12, total: 12), for: first, at: 4)
        #expect(!staleOutcome && !staleProgress && model.phase == .ask)
        let secondValue = model.beginDecision(allowed: true, at: 5)
        let second = try #require(secondValue)
        #expect(second.id != first.id && model.progress == nil)
        let oldRequest = model.resolve(first, outcome: .failed, at: 6)
        let newRequest = model.resolve(second, outcome: .settled(true), at: 7)
        #expect(!oldRequest && newRequest && model.phase == .sent && model.confirmed)
    }

    @Test func undoNeedsExplicitSuccessAndItsWindowUsesHostTime() throws {
        for outcome in [UIPermissionRequest.Outcome.settled(false), .settled(nil), .failed] {
            var model = fixture()
            let sendValue = model.beginDecision(allowed: true, at: 0)
            let send = try #require(sendValue)
            _ = model.resolve(send, outcome: .settled(true), at: 1)
            let undoValue = model.beginUndo(at: 2)
            let undo = try #require(undoValue)
            _ = model.resolve(undo, outcome: outcome, at: 3)
            #expect(model.phase == .undoFailed)
            #expect(model.resultSubtitle.contains("may already have gone through"))
        }
        var model = fixture()
        let sendValue = model.beginDecision(allowed: true, at: 0)
        let send = try #require(sendValue)
        _ = model.resolve(send, outcome: .settled(true), at: 1)
        let undoValue = model.beginUndo(at: 10.9)
        let undo = try #require(undoValue)
        _ = model.resolve(undo, outcome: .settled(true), at: 11.4)
        #expect(
            model.phase == .undone
                && model.resultSubtitle.contains("Nothing reached the 12 recipients"))
        model.reset(at: 12)
        let againValue = model.beginDecision(allowed: true, at: 13)
        let again = try #require(againValue)
        _ = model.resolve(again, outcome: .settled(true), at: 14)
        let expired = model.beginUndo(at: 24)
        #expect(expired == nil && model.remainingUndoSeconds(at: 24) == 0)
        let futureLayout = model.layout(in: Rect(0, 0, 700, 400), at: 25, reducedMotion: true)
        #expect(futureLayout.buttons.first?.action == .reset)
    }

    @Test func countdownAnnouncementsAndReducedMotionUseLogicalDeadlines() throws {
        var model = fixture()
        let requestValue = model.beginDecision(allowed: true, at: 10)
        let request = try #require(requestValue)
        #expect(!model.isAnimating(at: 10, reducedMotion: true))
        #expect(model.nextDeadline == nil && model.phase == .sending)
        _ = model.resolve(request, outcome: .settled(nil), at: 11)
        let announcement = model.announcement
        #expect(model.nextDeadline == 12 && model.undoFraction(at: 11) == 1)
        let tick = model.advance(at: 12)
        #expect(tick && model.nextDeadline == 13 && model.remainingUndoSeconds(at: 12) == 9)
        #expect(model.announcement == announcement)
        let late = model.advance(at: 40)
        #expect(late && model.nextDeadline == nil && model.undoFraction(at: 40) == 0)
        let backwards = model.advance(at: 39)
        let invalid = model.advance(at: .nan)
        #expect(!backwards && !invalid && model.phase == .sent)
        #expect(!model.isAnimating(at: 40, reducedMotion: false))
    }

    @Test func narrowLayoutKeepsActionsInsideAndNativeEditorsHaveHiddenNavigationProxies() {
        var model = fixture()
        for width in [224.0, 294, 960] {
            let geometry = model.layout(in: Rect(20, 30, width, 1000), at: 0, reducedMotion: true)
            #expect(geometry.buttons.map(\.action) == [.deny, .edit, .allow])
            #expect(
                geometry.buttons.allSatisfy {
                    $0.rect.x >= 20 && $0.rect.x + $0.rect.width <= 20 + width
                        && $0.rect.y + $0.rect.height <= geometry.bounds.y + geometry.bounds.height
                })
            if width < 640 {
                #expect(geometry.buttons.last!.rect.y < geometry.buttons.first!.rect.y)
            }
        }
        _ = model.beginEditing(at: 0)
        let geometry = model.layout(in: Rect(20, 30, 294, 1000), at: 1, reducedMotion: true)
        #expect(geometry.subjectText.width == geometry.subjectEditor.width - 16)
        #expect(geometry.messageText.height == 72)
        var drawing = DrawingList<ControlAction>(width: 334, height: 1000)
        model.draw(
            id: "permission", in: Rect(20, 30, 294, 1000), at: 1, nativeEditors: true,
            reducedMotion: true, into: &drawing)
        let inputs = drawing.hits.filter {
            $0.value == "permission.subject" || $0.value == "permission.message"
        }
        #expect(
            inputs.count == 2
                && inputs.allSatisfy { $0.accessibilityHidden == true && $0.keyboardID == $0.value }
        )
        #expect(inputs.map(\.accessibilityLabel) == ["Subject", "Message"])
        var clipped = DrawingList<ControlAction>(width: 334, height: 1000)
        model.draw(
            id: "permission", in: Rect(20, 30, 294, 1000), at: 1, nativeEditors: true,
            shownHeight: 30, reducedMotion: true, into: &clipped)
        #expect(
            !clipped.hits.contains {
                $0.value == "permission.send" || $0.value == "permission.subject"
            })
    }

    @Test func fullPreviewAndStaticStatusRemainAccessibleWithoutRotatingInReducedMotion() throws {
        var model = fixture()
        _ = model.setAlways(true)
        _ = model.beginEditing(at: 0)
        let body = String(repeating: "Complete text with café 👩🏽‍💻. ", count: 20) + "FINAL WORDS"
        _ = model.updateDraft(.init(subject: "An edited subject", body: body))
        _ = model.back(at: 1)
        _ = model.togglePreview()
        let geometry = model.layout(in: Rect(0, 0, 294, 2000), at: 2, reducedMotion: true)
        #expect(geometry.bodyLines.last?.contains("WORDS") == true)
        #expect(model.maximumHeight(width: 294) >= geometry.bounds.height)
        var drawing = DrawingList<ControlAction>(width: 294, height: 2000)
        model.draw(
            id: "permission", in: Rect(0, 0, 294, 2000), at: 2, reducedMotion: true, into: &drawing)
        #expect(
            drawing.hits.first { $0.value == "permission.always" }?.accessibilityChecked == true)
        #expect(
            drawing.hits.first { $0.value == "permission.preview" }?.accessibilityExpanded == true)
        #expect(
            drawing.hits.first { $0.value == "permission.draft" }?.accessibilityLabel?.contains(
                body) == true)
        let requestValue = model.beginDecision(allowed: true, at: 3)
        let request = try #require(requestValue)
        _ = model.updateProgress(.init(sent: 2, total: 12), for: request, at: 3)
        drawing = DrawingList<ControlAction>(width: 294, height: 2000)
        model.draw(
            id: "permission", in: Rect(0, 0, 294, 2000), at: 3, reducedMotion: true, into: &drawing)
        #expect(
            drawing.hits.first { $0.value == "permission.status" }?.accessibilityLabel
                == "Sending…. 2 of 12 delivered")
        #expect(
            !drawing.commands.contains {
                if case .rotatedIcon = $0 { return true }
                return false
            })
    }
}
