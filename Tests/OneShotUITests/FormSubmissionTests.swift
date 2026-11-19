import Foundation
import Testing
import OneShotUI

struct FormSubmissionTests {
    @Test func entriesKeepRegistrationOrderRepeatedNamesAndEmptyStrings() {
        var f = UIForm()
        f.register(.init(id: "first", name: "skills", values: ["react", "sql"]))
        f.register(.init(id: "empty", name: "name", values: [""]))
        f.register(.init(id: "last", name: "skills", values: ["figma"]))
        f.register(.init(id: "unchecked", name: "terms", values: [], kind: .checkbox))
        f.register(
            .init(
                id: "disabled", name: "secret", values: ["omitted"], required: true, disabled: true)
        )
        f.register(
            .init(
                id: "readonly", name: "frozen", values: ["kept"], required: true, readOnly: true,
                validityMessage: "ignored"))
        let expected: [UIForm.Entry] = [
            .init("skills", "react"), .init("skills", "sql"), .init("name", ""),
            .init("skills", "figma"), .init("frozen", "kept"),
        ]
        let result = f.submit(at: 0)
        #expect(result == .values(expected) && f.entries == expected)
        #expect(f.takeEffects() == [.values(expected)])
    }
    @Test func ariaFailureCollectsFirstMessageForEachNameAndOnlyRequestsFocus() {
        var f = UIForm()
        f.register(.init(id: "one", name: "same", values: [""], required: true))
        f.register(
            .init(id: "two", name: "same", values: ["bad"], validityMessage: "Second message"))
        f.register(.init(id: "terms", name: "terms", values: [], required: true, kind: .checkbox))
        let result = f.submit(at: 0)
        #expect(result == .invalid("one") && f.failedOnce)
        #expect(
            f.nativeErrors == [
                "same": "Please fill out this field.",
                "terms": "Please check this box if you want to proceed.",
            ])
        #expect(f.pendingFocusID == "one" && f.focusedID == nil)
        #expect(f.takeEffects() == [.focus("one")])
        f.acknowledgeFocus("one", succeeded: false)
        #expect(f.pendingFocusID == "one" && f.focusedID == nil)
        f.acknowledgeFocus("one", succeeded: true)
        #expect(f.pendingFocusID == nil && f.focusedID == "one")
    }
    @Test func validationRechecksAfterTheControlCommitsAndCoalescesEdits() {
        var f = UIForm()
        f.register(.init(id: "name", name: "name", values: [""], required: true))
        _ = f.submit(at: 0)
        _ = f.takeEffects()
        f.update("name", entries: [.init("name", "A")], at: 1)
        f.update("name", entries: [.init("name", "Alex")], at: 1)
        #expect(f.recheckQueued && f.message(for: "name") != nil && f.nextDeadline == 1)
        f.advance(at: 1)
        #expect(
            !f.recheckQueued && f.nativeErrors.isEmpty && f.failedOnce
                && f.entries == [.init("name", "Alex")])
        let result = f.submit(at: 2)
        #expect(result == .values([.init("name", "Alex")]) && !f.failedOnce)
        f.update("name", entries: [.init("name", "")], at: 3)
        #expect(!f.recheckQueued && f.nativeErrors.isEmpty)
    }
    @Test func explicitAndExternalErrorsOverrideNativeMessagesWithoutAddingConstraints() {
        var f = UIForm()
        f.register(.init(id: "a", name: "a", values: [""], required: true, error: "Explicit"))
        f.externalErrors = ["a": "Server"]
        _ = f.submit(at: 0)
        #expect(f.message(for: "a") == "Explicit")
        f.register(.init(id: "a", name: "a", values: [""], required: true))
        #expect(f.message(for: "a") == "Server")
        f.externalErrors = [:]
        #expect(f.message(for: "a") == "Please fill out this field.")
        f.update("a", entries: [.init("a", "valid")], at: 1)
        f.externalErrors = ["a": "Server"]
        let result = f.submit(at: 1)
        #expect(result == .values([.init("a", "valid")]) && f.message(for: "a") == "Server")
    }
    @Test func nativeBehaviorRequestsHostValidationWithoutAriaFocusOrFailedOnce() {
        var f = UIForm(validationBehavior: .native)
        f.register(.init(id: "a", name: "a", values: [""], required: true))
        let result = f.submit(at: 0), effects = f.takeEffects()
        #expect(result == .invalid("a") && !f.failedOnce && f.pendingFocusID == nil)
        #expect(
            effects == [.nativeValidation(fieldID: "a", message: "Please fill out this field.")])
        f.update("a", entries: [.init("a", "fixed")], at: 1)
        #expect(!f.recheckQueued)
    }
    @Test func resetRestoresUncontrolledDefaultsPreservesControlledValuesAndExternalErrors() {
        var f = UIForm()
        f.register(.init(id: "free", name: "free", values: ["default"]))
        f.register(.init(id: "owned", name: "owned", values: ["initial"], controlled: true))
        f.update("free", entries: [.init("free", "edited")], at: 1)
        f.update("owned", entries: [.init("owned", "controlled edit")], at: 1)
        f.externalErrors = ["free": "Server"]
        f.reset(at: 2)
        #expect(f.entries == [.init("free", "default"), .init("owned", "controlled edit")])
        #expect(f.externalErrors == ["free": "Server"] && f.nativeErrors.isEmpty && !f.failedOnce)
        #expect(f.takeEffects() == [.reset(["free", "owned"])])
    }
    @Test func registerReplacementPreservesPositionAndUsesLatestDefault() {
        var f = UIForm()
        f.register(.init(id: "a", name: "a", values: ["A"]))
        f.register(.init(id: "b", name: "b", values: ["B"]))
        f.register(.init(id: "a", name: "a", values: ["new"]))
        #expect(f.fields.map(\.id) == ["a", "b"] && f.entries.first?.value == "new")
        f.reset(at: 0)
        #expect(f.entries.first?.value == "new")
    }
    @Test func disposedOwnersRejectWorkAndCancelQueuedEffects() {
        var f = UIForm()
        f.register(.init(id: "a", name: "a", values: [""], required: true))
        _ = f.submit(at: 0)
        f.update("a", entries: [.init("a", "edit")], at: 1)
        f.dispose()
        f.advance(at: 2)
        let result = f.submit(at: 2)
        #expect(
            result == nil && f.takeEffects().isEmpty && f.nextDeadline == nil
                && f.pendingFocusID == nil)
    }
}
