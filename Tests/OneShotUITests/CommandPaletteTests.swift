import Foundation
import Testing
import OneShotUI

struct CommandPaletteTests {
    typealias Command = UICommandPalette.Command
    @Test func everyWordMatchesAcrossLabelKeywordsAndHintAndGroupsUseBestStableRank() {
        let commands: [Command] = [
            .init(
                id: "tag", label: "Create", group: "Actions",
                keywords: ["alpha", "beta", "betamax"]),
            .init(id: "label", label: "Alpha beta", group: "Navigation"),
            .init(id: "hint", label: "Alpha", group: "Actions", hint: "Beta"),
            .init(id: "missing", label: "Alpha", group: "Other"),
        ]
        let hits = UICommandPalette.filter(commands, query: "alpha beta")
        #expect(hits.map { $0.command.id } == ["label", "tag", "hint"])
        #expect(hits.map(\.labelHit) == [true, false, false])
        #expect(hits[1].tags == ["alpha", "beta"] && hits[2].tags.isEmpty)
        #expect(UICommandPalette.filter(commands, query: " alpha beta missing ").isEmpty)
        #expect(
            UICommandPalette.filter(commands, query: "  ").map { $0.command.id }
                == commands.map(\.id))
    }
    @Test func resultCountUsesSourcesFixedEnGBIntlGroupingAndZeroOverride() {
        let empty = UICommandPalette(commands: []),
            single = UICommandPalette(commands: [.init(id: "a", label: "A")]),
            many = UICommandPalette(
                commands: (0..<1000).map { .init(id: String($0), label: String($0)) })
        #expect(
            empty.resultAnnouncement == "No results" && single.resultAnnouncement == "1 result"
                && many.resultAnnouncement == "1,000 results")
    }
    @Test func ECMAScriptWhitespaceAndStringKeywordBoundarySemanticsArePreserved() {
        #expect(Command.keywordTerms(" outer  |  inner , last ") == [" outer", "inner", "last "])
        #expect(Command.keywordTerms("|,,").isEmpty)
        #expect(Command.keywordTerms(" \u{FEFF}|\u{FEFF}word") == ["word"])
        #expect(Command.keywordTerms("\u{0085}|\u{0085}word") == ["\u{0085}", "\u{0085}word"])
        #expect(UICommandPalette.sourceTrim("\u{FEFF} alpha \u{FEFF}") == "alpha")
        #expect(UICommandPalette.sourceTrim("\u{0085}alpha\u{0085}") == "\u{0085}alpha\u{0085}")
        let commands = [Command(id: "a", label: "Alpha beta")]
        #expect(
            UICommandPalette.filter(commands, query: "\u{FEFF}alpha\u{FEFF}beta\u{FEFF}").count == 1
        )
        #expect(UICommandPalette.filter(commands, query: "alpha\u{0085}beta").isEmpty)
    }
    @Test func defaultOpenStartsAppearanceAndProviderAtTheFirstInjectedClock() {
        var model = UICommandPalette(commands: [], defaultOpen: true, loader: "api")
        #expect(model.open && model.mounted && model.nextDeadline == nil)
        model.advance(at: 37, visible: true, reducedMotion: false)
        #expect(
            model.loading && model.nextLoadDeadline == 37.15 && model.panelOpacity == 0
                && model.isAnimating)
        let effects = model.takeEffects()
        #expect(effects == [.modalChanged(true), .focusSearch])
    }
    @Test func controlledOpenWaitsForOwnerAndRunWaitsForActualFocusRestoreBeforeExit() throws {
        var model = UICommandPalette(
            commands: [.init(id: "a", label: "Action", action: "perform")], open: false)
        model.advance(at: 0, visible: true, reducedMotion: false)
        model.setOpen(true, at: 0)
        let opened = model.takeEffects()
        #expect(!model.open && opened == [.openChanged(true)])
        model.synchronizeOpen(true, at: 0)
        _ = model.takeEffects()
        model.advance(at: 0.35, visible: true, reducedMotion: false)
        let chose = model.choose(0, at: 0.4)
        #expect(chose && model.open)
        let closeRequest = model.takeEffects()
        #expect(closeRequest == [.openChanged(false)])
        model.synchronizeOpen(false, at: 0.4)
        let effects = model.takeEffects(),
            token = try #require(
                effects.compactMap {
                    if case .restoreFocus(let token) = $0 { return token }
                    return nil
                }.first)
        #expect(
            effects.contains(.modalChanged(false)) && !effects.contains(.run("perform"))
                && !effects.contains(.exitComplete))
        model.didRestoreFocus(token: token + 1, at: 0.41)
        let wrongFocus = model.takeEffects()
        #expect(wrongFocus.isEmpty)
        model.didRestoreFocus(token: token, at: 0.41)
        let action = model.takeEffects()
        #expect(action == [.run("perform")])
        model.didRestoreFocus(token: token, at: 0.42)
        let duplicate = model.takeEffects()
        #expect(duplicate.isEmpty)
        model.advance(at: 0.61, visible: true, reducedMotion: false)
        let exited = model.takeEffects()
        #expect(exited == [.exitComplete] && !model.mounted)
    }
    @Test func nestedPagesRestoreTheirOwnExactQueriesAndBreadcrumbsPopToRequestedAncestor() {
        let item = Command(
            id: "labels", label: "Add label…",
            children: [
                .init(
                    id: "type", label: "Type…",
                    children: [.init(id: "bug", label: "Bug", action: "bug")])
            ])
        var model = UICommandPalette(commands: [item])
        model.setOpen(true, at: 0)
        model.input("Add", at: 0)
        _ = model.choose(0, at: 0.1)
        #expect(
            model.pageIDs == ["labels"] && model.query.isEmpty
                && model.searchPlaceholder == "Search add label…")
        model.input("Type", at: 0.2)
        _ = model.choose(0, at: 0.3)
        #expect(model.pageIDs == ["labels", "type"] && model.query.isEmpty)
        let back = model.key(.backspace, at: 0.4)
        #expect(back && model.pageIDs == ["labels"] && model.query == "Type")
        _ = model.choose(0, at: 0.5)
        model.back(to: 0, at: 0.6)
        #expect(model.pages.isEmpty && model.query == "Add")
        model.setOpen(false, at: 0.7)
        model.setOpen(true, at: 0.8)
        #expect(model.query.isEmpty && model.pages.isEmpty)
    }
    @Test func recentsResolveOnlyCurrentStaticCommandsAndPersistenceContainsOnlyIDs() throws {
        var model = UICommandPalette(
            commands: [
                .init(
                    id: "page", label: "Page",
                    children: [.init(id: "child", label: "Old", action: "child")]),
                .init(id: "root", label: "Root", action: "root"),
            ], recents: 2, recentKey: "key", recentIDs: ["gone", "child", "root"])
        #expect(
            model.list.prefix(2).map { $0.command.label } == ["Old", "Root"]
                && model.list.prefix(2).allSatisfy(\.recent))
        model.synchronizeCommands(
            [
                .init(
                    id: "page", label: "Page",
                    children: [.init(id: "child", label: "New", action: "child")]),
                .init(id: "root", label: "Root", action: "root"),
            ], at: 0)
        #expect(model.list.first?.command.label == "New")
        model.setOpen(true, at: 0)
        _ = model.takeEffects()
        _ = model.choose(0, at: 0.1)
        #expect(model.recentIDs == ["child", "gone"])
        let effects = model.takeEffects()
        #expect(effects.contains(.persistRecents(key: "key", ids: ["child", "gone"])))
        #expect(!model.list.contains { $0.command.id == "gone" })
    }
    @Test func asyncQueriesDebounceAbortAndRejectBothStaleSuccessAndFailure() throws {
        var model = UICommandPalette(commands: [], loader: "api")
        model.setOpen(true, at: 0)
        #expect(model.loading && model.nextLoadDeadline == 0.15)
        model.advance(at: 0.15, visible: true, reducedMotion: true)
        let firstEffects = model.takeEffects()
        let first = try #require(
            firstEffects.compactMap {
                if case .load(let r) = $0 { return r }
                return nil
            }.first)
        model.input("next", at: 0.2)
        let cancelled = model.takeEffects()
        #expect(cancelled.contains(.cancel(first)) && model.loading)
        let staleSuccess = model.complete(
            first, result: .success([.init(id: "bad", label: "Bad")]), at: 0.21)
        let staleError = model.complete(first, result: .failure(.init("Stale failure")), at: 0.22)
        #expect(!staleSuccess && !staleError && model.list.isEmpty && model.currentError == nil)
        model.advance(at: 0.36, visible: true, reducedMotion: true)
        let nextEffects = model.takeEffects()
        let next = try #require(
            nextEffects.compactMap {
                if case .load(let r) = $0 { return r }
                return nil
            }.first)
        let accepted = model.complete(
            next, result: .success([.init(id: "new", label: "New")]), at: 0.4)
        #expect(accepted && !model.loading && model.list.map { $0.command.id } == ["new"])
        model.input("different", at: 0.5)
        #expect(model.list.isEmpty && model.loading)
        let cleaned = model.takeEffects()
        #expect(
            cleaned.contains(.cancel(next)),
            "Source aborts even an already completed call when its effect cleans up")
    }
    @Test func asyncPageSwitchCancelsRootAndErrorLivesOnlyOnItsMatchingPage() throws {
        var model = UICommandPalette(
            commands: [.init(id: "people", label: "Assign…", loader: "people")], loader: "issues")
        model.setOpen(true, at: 0)
        model.advance(at: 0.15, visible: true, reducedMotion: true)
        let rootEffects = model.takeEffects()
        let root = try #require(
            rootEffects.compactMap {
                if case .load(let r) = $0 { return r }
                return nil
            }.first)
        _ = model.choose(0, at: 0.2)
        let cancelled = model.takeEffects()
        #expect(model.loader == "people" && cancelled.contains(.cancel(root)))
        model.advance(at: 0.36, visible: true, reducedMotion: true)
        let requestEffects = model.takeEffects()
        let request = try #require(
            requestEffects.compactMap {
                if case .load(let r) = $0 { return r }
                return nil
            }.first)
        #expect(request.page == ["people"])
        let failed = model.complete(request, result: .failure(.init("")), at: 0.4)
        #expect(
            failed && model.currentError == "Couldn’t load results" && model.emptyMessage.isEmpty)
        model.back(at: 0.5)
        #expect(model.currentError == nil && model.loading)
        model.unmount(at: 0.6)
        model.advance(at: 10, visible: false, reducedMotion: true)
        #expect(!model.mounted && model.nextDeadline == nil && model.issuedRequest == nil)
    }
    @Test func sourceRovingLoopsButHomeEndTabRemainNativeAndComposingEnterDoesNotRun() {
        var model = UICommandPalette(commands: [
            .init(id: "a", label: "A"), .init(id: "b", label: "B"),
        ])
        model.setOpen(true, at: 0)
        let up = model.key(.up, at: 0.1)
        #expect(up && model.active == 1)
        let down = model.key(.down, at: 0.2)
        #expect(down && model.active == 0)
        let home = model.key(.home, at: 0.3), end = model.key(.end, at: 0.3),
            tab = model.key(.tab, at: 0.3), ime = model.key(.enter, at: 0.3, isComposing: true)
        #expect(!home && !end && !tab && !ime && model.open)
    }
    @Test func virtualThresholdRowGeometrySixRowOverscanActiveKeepAndUserScrollAreReal() throws {
        var model = UICommandPalette(
            commands: (0..<61).map { .init(id: String($0), label: "Item \($0)", group: "Items") })
        model.advance(at: 0, visible: true, reducedMotion: true)
        model.setOpen(true, at: 0)
        model.prepare(viewport: Rect(0, 0, 1000, 800))
        let g = try #require(model.layout)
        #expect(
            model.virtualized && g.rows[0].height == 29 && g.rows[1].height == 36
                && g.rows[0].y == 6 && g.contentHeight == 6 + 29 + 61 * 36 + 6)
        #expect(g.list.height == 340 && g.renderedRows.count < 30)
        model.hover(60, at: 0.1)
        #expect((model.layout?.scrollOffset ?? 0) > 0)
        let moved = model.scroll(by: -100000)
        #expect(moved && model.layout?.scrollOffset == 0)
        model.prepare(viewport: Rect(0, 0, 1000, 800))
        #expect(model.layout?.scrollOffset == 0)
        #expect(model.layout?.renderedRows.contains(61) == true)
        var drawing = DrawingList<ControlAction>(width: 1000, height: 800)
        model.draw(into: &drawing)
        let offscreen = try #require(drawing.hits.first { $0.value == "command.palette.option.60" })
        #expect(
            offscreen.accessibilityOnly == true && offscreen.accessibilityHidden == false
                && offscreen.rect.height == 0 && offscreen.accessibilityPositionInSet == 61
                && offscreen.accessibilitySetSize == 61)
        var sixty = UICommandPalette(commands: Array(model.commands.prefix(60)))
        sixty.setOpen(true, at: 0)
        sixty.prepare(viewport: Rect(0, 0, 390, 800), coarse: true)
        #expect(
            !sixty.virtualized && sixty.layout?.rowHeight == 40 && sixty.layout?.footer.height == 0
                && sixty.layout?.list.height == 420)
    }
    @Test func closedOwnersDoNoGeometryWorkAndWarmLargeListFramesReuseOnePlan() {
        var model = UICommandPalette(
            commands: (0..<400).map {
                .init(id: String($0), label: "Issue \($0)", group: "Issues", hint: "#\($0)")
            })
        let viewport = Rect(0, 0, 1000, 800)
        model.advance(at: 0, visible: true, reducedMotion: false)
        for _ in 0..<20 { model.prepare(viewport: viewport) }
        #expect(model.layout == nil && model.layoutRevision == 0 && model.measurementRevision == 0)
        model.setOpen(true, at: 0)
        let planned = model.layoutRevision, measured = model.measurementRevision,
            window = model.windowRevision
        #expect(planned == 1 && measured == 400)
        for frame in 0..<30 {
            model.advance(at: Double(frame) / 60, visible: true, reducedMotion: false)
            model.prepare(viewport: viewport)
            var drawing = DrawingList<ControlAction>(width: 1000, height: 800)
            model.draw(nativeInput: true, into: &drawing)
            #expect(!drawing.commands.isEmpty)
        }
        #expect(
            model.layoutRevision == planned && model.measurementRevision == measured
                && model.windowRevision == window)
    }
    @Test func activeKeepAndPixelScrollReuseMeasuredPrefixSumsAndDoNotReplanOnNextFrame() throws {
        var model = UICommandPalette(
            commands: (0..<400).map {
                .init(id: String($0), label: "Issue \($0)", group: "Issues", hint: "#\($0)")
            })
        let viewport = Rect(0, 0, 1000, 800)
        model.prepare(viewport: viewport)
        model.setOpen(true, at: 0)
        let planned = model.layoutRevision, measured = model.measurementRevision,
            window = model.windowRevision
        model.hover(399, at: 0.1)
        #expect((model.layout?.scrollOffset ?? 0) > 0 && model.windowRevision == window + 1)
        let moved = model.scroll(by: -100000), scrolledWindow = model.windowRevision
        #expect(
            moved && model.layout?.scrollOffset == 0
                && model.layout?.renderedRows.contains(400) == true)
        for _ in 0..<10 { model.prepare(viewport: viewport) }
        #expect(
            model.layoutRevision == planned && model.measurementRevision == measured
                && model.windowRevision == scrolledWindow && model.layout?.scrollOffset == 0)
        let down = model.key(.down, at: 0.2)
        #expect(down && model.active == 0 && model.layoutRevision == planned)
        model.prepare(viewport: Rect(0, 0, 390, 700), coarse: true, safeAreaTop: 24)
        #expect(
            model.layoutRevision == planned + 1 && model.layout?.rowHeight == 40
                && model.layout?.panel.y == 24 && model.measurementRevision == measured)
    }
    @Test func queryContentViewportErrorAndPageInvalidationsPlanAtMostOncePerChange() throws {
        var model = UICommandPalette(
            commands: (0..<300).map { .init(id: String($0), label: "Alpha \($0)", hint: "Detail") })
        let viewport = Rect(0, 0, 1000, 800)
        model.prepare(viewport: viewport)
        model.setOpen(true, at: 0)
        let first = model.layoutRevision
        model.input("alpha", at: 0.1)
        let filtered = model.layoutRevision
        #expect(filtered == first + 1)
        model.prepare(viewport: viewport)
        #expect(model.layoutRevision == filtered)
        let sameHits = model.list, oldMeasurements = model.measurementRevision
        model.input("alph", at: 0.2)
        #expect(
            model.list == sameHits && model.layoutRevision == filtered + 1
                && model.measurementRevision == oldMeasurements + 300)
        var changed = model.commands
        changed[0].hint = "Updated detail"
        let beforeContent = model.layoutRevision
        model.synchronizeCommands(changed, at: 0.3)
        model.prepare(viewport: viewport)
        #expect(
            model.layoutRevision == beforeContent + 1
                && model.list.first?.command.hint == "Updated detail")
        let beforeViewport = model.layoutRevision
        model.prepare(viewport: Rect(0, 0, 900, 800))
        model.prepare(viewport: Rect(0, 0, 900, 800))
        #expect(model.layoutRevision == beforeViewport + 1)

        var remote = UICommandPalette(commands: [], loader: "api")
        remote.prepare(viewport: viewport)
        remote.setOpen(true, at: 0)
        remote.advance(at: 0.15, visible: true, reducedMotion: true)
        let requestEffects = remote.takeEffects(),
            request = try #require(
                requestEffects.compactMap {
                    if case .load(let r) = $0 { return r }
                    return nil
                }.first), beforeError = remote.layoutRevision
        let accepted = remote.complete(request, result: .failure(.init("API unavailable")), at: 0.2)
        remote.prepare(viewport: viewport)
        #expect(accepted && remote.layoutRevision == beforeError + 1 && remote.layout?.error != nil)
        let beforeRetry = remote.layoutRevision
        remote.input("retry", at: 0.3)
        remote.prepare(viewport: viewport)
        #expect(
            remote.layoutRevision == beforeRetry + 1 && remote.layout?.error == nil
                && remote.loading)
    }
    @Test func backRemeasuresRestoredQueryEvenWhenTheResultHitsAreIdentical() {
        let leaf = Command(id: "leaf", label: "Alpha", hint: "Detail"),
            page = Command(
                id: "page", label: "Alpha page",
                children: [.init(id: "leaf", label: "Alpha", hint: "Detail")])
        var model = UICommandPalette(commands: [page])
        model.prepare(viewport: Rect(0, 0, 800, 800))
        model.setOpen(true, at: 0)
        model.input("alpha", at: 0.1)
        _ = model.choose(0, at: 0.2)
        model.input("a", at: 0.3)
        model.synchronizeCommands([leaf], at: 0.4)
        let before = model.list, planned = model.layoutRevision,
            measured = model.measurementRevision
        model.back(at: 0.5)
        #expect(
            model.list == before && model.pages.isEmpty && model.query == "alpha"
                && model.layoutRevision == planned + 1 && model.measurementRevision == measured + 1)
        model.prepare(viewport: Rect(0, 0, 800, 800))
        #expect(model.layoutRevision == planned + 1 && model.measurementRevision == measured + 1)
    }
    @Test func sourceFiniteMotionAndReducedFadesSettleAndStaleClockCannotMutate() {
        var model = UICommandPalette(commands: [.init(id: "a", label: "A")])
        model.advance(at: 0, visible: true, reducedMotion: false)
        model.setOpen(true, at: 0)
        #expect(
            model.panelOpacity == 0 && model.panelScale == 0.96 && model.panelY == -8
                && model.isAnimating)
        model.advance(at: 0.35, visible: true, reducedMotion: false)
        #expect(model.panelOpacity == 1 && model.panelScale == 1 && !model.isAnimating)
        model.setOpen(false, at: 0.4)
        model.advance(at: 0.53, visible: true, reducedMotion: false)
        #expect(model.mounted && model.panelOpacity < 0.0001 && model.backdropOpacity > 0)
        model.advance(at: 0.61, visible: true, reducedMotion: false)
        #expect(!model.mounted && !model.isAnimating)
        model.setOpen(true, at: 1)
        model.input("new", at: 1.1)
        model.input("stale", at: 1)
        model.setOpen(false, at: .nan)
        #expect(model.open && model.query == "new" && model.lastTime == 1.1)
        model.advance(at: 1.2, visible: true, reducedMotion: true)
        #expect(model.panelScale == 1 && model.panelY == 0 && !model.isAnimating)
    }
    @Test func popupUsesSharedGlassMaterialMarkerBeforeThemeTintAndClip() throws {
        var model = UICommandPalette(commands: [.init(id: "a", label: "A")])
        model.advance(at: 0, visible: true, reducedMotion: true)
        model.setOpen(true, at: 0)
        model.prepare(viewport: Rect(0, 0, 800, 800))
        model.advance(at: 0.2, visible: true, reducedMotion: true)
        let panel = try #require(model.layout?.panel)
        var drawing = DrawingList<ControlAction>(width: 800, height: 800)
        model.draw(into: &drawing)
        let backdropIndex = try #require(
            drawing.commands.firstIndex {
                if case .backdrop(let box, let radius, let alpha) = $0 {
                    return box == panel && radius == 12 && alpha == 1
                }
                return false
            })
        let tintIndex = try #require(
            drawing.commands.firstIndex {
                if case .rounded(let box, _, let ink) = $0 {
                    return box == panel && ink.role == .panel
                }
                return false
            })
        let clipIndex = try #require(
            drawing.commands.firstIndex {
                if case .clipRounded(let box, _) = $0 { return box == panel }
                return false
            })
        #expect(backdropIndex < tintIndex && tintIndex < clipIndex)
    }
    @Test func nativeInputHidesOnlyFallbackTextAndClosingRemovesAllInteractiveOverlayHits() throws {
        var model = UICommandPalette(commands: [.init(id: "a", label: "A", action: "a")])
        model.advance(at: 0, visible: true, reducedMotion: true)
        model.setOpen(true, at: 0)
        model.prepare(viewport: Rect(0, 0, 390, 800))
        model.advance(at: 0.2, visible: true, reducedMotion: true)
        var list = DrawingList<ControlAction>(width: 390, height: 800)
        model.draw(nativeInput: true, into: &list)
        #expect(
            list.hits.first { $0.value == "command.palette.input" }?.accessibilityHidden == true)
        #expect(
            list.hits.first { $0.value == "command.palette.dialog" }?.accessibilityModal == true)
        #expect(
            list.hits.first { $0.value == "command.palette.dialog" }?.accessibilityRole == .dialog)
        #expect(list.hits.contains { $0.value == "command.palette.shield" })
        model.setOpen(false, at: 0.3)
        var exit = DrawingList<ControlAction>(width: 390, height: 800)
        model.draw(into: &exit)
        #expect(exit.hits.isEmpty && !exit.commands.isEmpty)
    }
}
