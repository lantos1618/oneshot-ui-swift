import Foundation
import Testing
@testable import OneShotUI

@Suite("MentionsInput native document contract") struct MentionsInputTests {
    @Test func fixtureAndPlaceholderMatchSource() {
        let model = UIMentionsFixtures.make()
        #expect(model.document.isEmpty && model.lastSent == nil)
        #expect(model.people.map(\.id) == ["al", "bk", "cm", "dn", "ep"])
        #expect(model.commands.map(\.cmd) == ["/todo", "/remind", "/poll", "/giphy", "/code"])
        #expect(model.placeholder == "Write a message… try @ or /")
        #expect(UIMentionsInput().placeholder == "Write a message…")
        #expect(UIMentionsInput(people: model.people).placeholder == "Write a message… try @")
        #expect(UIMentionsInput(commands: model.commands).placeholder == "Write a message… try /")
    }
    @Test func detectionUsesAsciiWordAndWhitespaceBoundaryAndSourceFilters() {
        var model = UIMentionsFixtures.make()
        for value in ["mail@al", "abc/t", "@é", "@Alex L"] {
            _ = model.update(
                document: .init(value), selection: NSRange(location: value.utf16.count, length: 0),
                isComposing: false, generation: model.generation)
            #expect(!model.open)
        }
        _ = model.update(
            document: .init("hi @E"), selection: NSRange(location: 5, length: 0),
            isComposing: false, generation: model.generation)
        #expect(model.suggestions.map(\.id) == ["al", "bk", "cm", "ep"])
        _ = model.update(
            document: .init("/R"), selection: NSRange(location: 2, length: 0), isComposing: false,
            generation: model.generation)
        #expect(model.suggestions.map(\.id) == ["/remind"])
        _ = model.update(
            document: .init("/o"), selection: NSRange(location: 2, length: 0), isComposing: false,
            generation: model.generation)
        #expect(!model.open)  // Commands use prefix, never substring matching.
    }
    @Test func popupKeysStopAtEdgesAndImeOwnsEnterAndTab() {
        var model = UIMentionsFixtures.make()
        _ = model.replaceSelection(with: "@")
        _ = model.key(.up)
        #expect(model.activeIndex == 0)
        for _ in 0..<8 { _ = model.key(.down) }
        #expect(model.activeIndex == 4)
        let acceptedMutation1 =
            !model.key(.enter, isComposing: true) && model.document.tokens.isEmpty
        #expect(acceptedMutation1)
        let acceptedMutation2 = !model.key(.tab, isComposing: true)
        #expect(acceptedMutation2)
        let acceptedMutation3 =
            model.key(.tab) && model.document.tokens.first?.id == "ep" && !model.open
        #expect(acceptedMutation3)
        #expect(model.document.text == "\u{fffc}\u{00a0}" && model.selection.location == 2)
        let acceptedMutation4 = !model.key(.enter, shift: true)
        #expect(acceptedMutation4)
    }
    @Test func sendPreservesSegmentsButTrimsOnlyJoinedTextAndRebuildsLabels() {
        var model = UIMentionsFixtures.make()
        _ = model.replaceSelection(with: "  @al")
        _ = model.choose(0)
        _ = model.replaceSelection(with: "and /to")
        _ = model.choose(0)
        _ = model.replaceSelection(with: " \n")
        model.synchronizeOptions(
            people: [.init(id: "al", name: "Alex Renamed")], commands: UIMentionsFixtures.commands)
        _ = model.takeEffects()
        let acceptedMutation5 = model.send()
        #expect(acceptedMutation5)
        let segments: [UIMentionSegment] = [
            .init(type: .text, value: "  "),
            .init(type: .mention, value: "@Alex Renamed", id: "al"),
            .init(type: .text, value: " and "), .init(type: .command, value: "/todo", id: "/todo"),
            .init(type: .text, value: "  \n"),
        ]
        #expect(model.lastSent == segments)
        let acceptedMutation6 = model.takeEffects().contains(
            .sent(segments: segments, text: "@Alex Renamed and /todo"))
        #expect(acceptedMutation6)
        #expect(model.document.isEmpty && model.selection.location == 0 && !model.open)
    }
    @Test func removedOptionsFallBackToTextAndForeignLookalikesStayText() {
        var model = UIMentionsFixtures.make()
        _ = model.replaceSelection(with: "@al")
        _ = model.choose(0)
        model.synchronizeOptions(people: [], commands: [])
        #expect(
            model.document.segments(people: [], commands: []) == [
                .init(type: .text, value: "@Alex Lee ")
            ])
        let foreign = UIMentionsDocument(
            "<span data-kind=mention data-id=al>@Alex Lee</span> \u{fffc}")
        let spoof = foreign.reconciling(
            text: foreign.text,
            tokenLocations: [.init(identity: 1, location: foreign.utf16Count - 1)])
        #expect(
            spoof.tokens.isEmpty
                && spoof.segments(people: UIMentionsFixtures.people, commands: []).allSatisfy {
                    $0.type == .text
                })
    }
    @Test func utf16ReplacementDeletesAtomicTokensAndRejectsSplitSurrogates() {
        var model = UIMentionsFixtures.make()
        _ = model.replaceSelection(with: "😀 @al")
        _ = model.choose(0)
        var document = model.document
        #expect(document.tokens.first?.location == 3)
        let acceptedMutation7 = !document.replace(NSRange(location: 1, length: 0), with: "x")
        #expect(acceptedMutation7)
        let acceptedMutation8 = document.replace(NSRange(location: 3, length: 1), with: "")
        #expect(acceptedMutation8)
        #expect(document.tokens.isEmpty && document.text == "😀 \u{00a0}")
        let acceptedMutation9 = document.replace(
            NSRange(location: 0, length: document.utf16Count), with: "@Alex Lee")
        #expect(acceptedMutation9)
        #expect(document.tokens.isEmpty)
    }
    @Test func nativeUndoMayRestoreAnIssuedAttachmentButCannotDuplicateIt() {
        var model = UIMentionsFixtures.make()
        _ = model.replaceSelection(with: "@al")
        _ = model.choose(0)
        let issued = model.document, token = issued.tokens[0]
        let deleted = issued.reconciling(text: "", tokenLocations: [])
        let restored = deleted.reconciling(
            text: "\u{fffc}\u{fffc}",
            tokenLocations: [
                .init(identity: token.identity, location: 0),
                .init(identity: token.identity, location: 1),
            ], knownTokens: issued.tokens)
        #expect(restored.tokens.count == 1 && restored.tokens[0].id == "al")
    }
    @Test func nativeRevisionKeepsCallbackLeaseUntilProgrammaticMutationAndEmptySendOnlyShakes() {
        var model = UIMentionsFixtures.make()
        let generation = model.generation
        let acceptedMutation10 = model.update(
            document: .init("new"), selection: NSRange(location: 3, length: 0), isComposing: false,
            generation: generation)
        #expect(acceptedMutation10)
        #expect(model.generation == generation && model.documentRevision == 1)
        let acceptedMutation11 = model.update(
            document: .init("newer"), selection: NSRange(location: 5, length: 0),
            isComposing: false, generation: generation)
        #expect(acceptedMutation11)
        #expect(model.documentRevision == 2)
        _ = model.replaceSelection(with: "!")
        #expect(model.generation > generation)
        let acceptedMutation12 = !model.update(
            document: .init("old"), selection: NSRange(location: 3, length: 0), isComposing: false,
            generation: generation)
        #expect(acceptedMutation12)
        var empty = UIMentionsInput()
        _ = empty.replaceSelection(with: "\u{feff} \n")
        _ = empty.takeEffects()
        _ = empty.send()
        let acceptedMutation13 = empty.takeEffects() == [.shake] && empty.lastSent == nil
        #expect(acceptedMutation13)
    }
    @Test func tokenLayoutWrapsAsAnAtomicChipAndCaretUsesUtf16Ranges() {
        var model = UIMentionsFixtures.make()
        _ = model.replaceSelection(with: "😀 @al")
        _ = model.choose(0)
        let layout = UIMentionsLayout(document: model.document, width: 90)
        let chip = layout.fragments.first { $0.kind == .mention }
        #expect(chip?.text == "@Alex Lee" && chip?.range == NSRange(location: 3, length: 1))
        #expect(chip?.frame.x == 0 && (chip?.frame.y ?? 0) > 0)
        #expect(layout.caret(at: 3).x == chip?.frame.x)
        #expect(layout.height >= 45.5)
    }
    @Test func sourceSpringSamplesHaveFiniteEndpointsAndTokenOvershoot() {
        #expect(UIMentionsMotion.spring(elapsed: 0, duration: 0.3, bounce: 0.5) == 0)
        #expect(UIMentionsMotion.spring(elapsed: 0.3, duration: 0.3, bounce: 0.5) == 1)
        #expect(UIMentionsMotion.spring(elapsed: 9, duration: 0.35, bounce: 0.3) == 1)
        #expect(
            (1..<32).contains {
                UIMentionsMotion.spring(elapsed: Double($0) / 32 * 0.3, duration: 0.3, bounce: 0.5)
                    > 1
            })
    }
    @Test func unchangedTextCompositionEndReleasesTheImeKeyGuard() {
        var model = UIMentionsFixtures.make()
        _ = model.replaceSelection(with: "@al")
        let lease = model.generation, revision = model.documentRevision
        _ = model.update(
            document: model.document, selection: model.selection, isComposing: true,
            generation: lease)
        let held = model.key(.tab)
        #expect(!held && model.isComposing)
        let accepted = model.update(
            document: model.document, selection: model.selection, isComposing: false,
            generation: lease)
        #expect(accepted && !model.isComposing && model.documentRevision == revision)
        let inserted = model.key(.tab)
        #expect(inserted && model.document.tokens.first?.id == "al")
    }

}
