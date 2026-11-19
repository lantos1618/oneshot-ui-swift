import Foundation
import Testing
import OneShotUI

struct GitRowGraphsTests {
    func commit(
        _ hash: String, _ parents: [String] = [], _ subject: String = "Work", refs: [UIGitRef] = [],
        date: Double = 0
    ) -> UIGitCommit {
        .init(
            hash: hash, parents: parents, subject: subject,
            author: .init("Ada", email: "ada@example.test"), date: date, refs: refs)
    }
    var commits: [UIGitCommit] {
        [
            commit(
                "ccccccc", ["aaaaaaa", "bbbbbbb"], "Merge branch 'feature/search' into main",
                refs: [.init("main", .head)], date: 30),
            commit(
                "bbbbbbb", ["0000000"], "feat: search index",
                refs: [.init("feature/search", .branch)], date: 20),
            commit("aaaaaaa", ["0000000"], "fix: locale", date: 10),
            commit("0000000", [], "Initial", refs: [.init("v1.0", .tag)], date: 0),
        ]
    }
    @Test func parserKeepsBodyAndClassifiesFullRefsWithoutFollowingSymbolicRemoteHeads() {
        let text =
            "abcdef01\u{1f}deadbeef 11223344\u{1f}Ada\u{1f}ada@example.test\u{1f}1760000000\u{1f}HEAD -> refs/heads/main, refs/remotes/origin/main, refs/remotes/origin/HEAD, tag: refs/tags/v1, refs/stash\u{1f}Subject\u{1f}Body\n\nRefs #42\u{1e}bad\u{1f}record\u{1e}"
        let parsed = UIGitHistory.parseLog(text)
        #expect(
            parsed.count == 1 && parsed[0].parents == ["deadbeef", "11223344"]
                && parsed[0].date == 1760000000000)
        #expect(
            parsed[0].refs == [
                .init("main", .head), .init("origin/main", .remote), .init("v1", .tag),
                .init("stash", .stash),
            ])
        #expect(parsed[0].body == "Body\n\nRefs #42")
    }
    @Test func filtersReachRefsWhileFirstParentDropsExtraEdgesAndHideMergedLeavesStubs() {
        let branch = UIGitHistory.filter(commits, .init(branches: ["feature/search"]))
        #expect(branch.map(\.hash) == ["bbbbbbb", "0000000"])
        let first = UIGitHistory.filter(commits, .init(firstParent: true))
        #expect(first.first?.parents == ["aaaaaaa"])
        let hidden = UIGitHistory.filter(commits, .init(hideMerged: true))
        #expect(hidden.map(\.hash) == ["ccccccc", "aaaaaaa", "0000000"])
        let layout = UIGitHistory.layout(hidden)
        #expect(layout.rows[0].parents.contains(-1))
        #expect(UIGitHistory.filter(commits, .init(branches: ["not-a-ref"])).isEmpty)
    }
    @Test func quotedAndPullRequestNamesSeedNativeLaneGroups() {
        #expect(
            UIGitHistory.mergeNames(
                "Merge branches 'feature/a', 'origin/feature/b' and 'feature/c' into develop") == [
                    "feature/a", "feature/b", "feature/c",
                ])
        #expect(
            UIGitHistory.mergeNames("Merge pull request #41 from acme/feature/a") == ["feature/a"])
        #expect(UIGitHistory.mergeNames("feat: Merge branch 'x'").isEmpty)
    }
    @Test func searchEmptyQueryHasNoMatchesAndHashesNeedThreeHexDigits() {
        var model = UIGitGraph(commits: commits, now: 1000)
        model.setQuery("")
        #expect(model.matches.isEmpty)
        model.setQuery("cc")
        #expect(model.matches.isEmpty)
        model.setQuery("ccc")
        #expect(model.matches == [0])
        model.setQuery(" SEARCH ")
        #expect(model.matches == [0, 1])
        model.setQuery("ADA@")
        #expect(model.matches.count == 4)
        model.prepare(width: 800)
        model.setQuery("search")
        model.jumpMatch(1, focus: false)
        #expect(model.graph.active == 0 && model.matchPosition == 0)
        model.jumpMatch(1, focus: false)
        #expect(model.graph.active == 1 && model.matchPosition == 1)
        model.jumpMatch(1, focus: false)
        #expect(model.graph.active == 0)
        model.searchKey(.escape)
        #expect(model.query.isEmpty)
        model.searchKey(.down)
        let effects = model.takeEffects()
        #expect(effects.contains { if case .focusRow = $0 { true } else { false } })
    }
    @Test func compareUsesTwoDotReachabilityAndSelectionOutsideFiltersCannotCompare() {
        var model = UIGitGraph(commits: commits, selected: "aaaaaaa", now: 1000)
        model.compare(2, 0, at: 1)
        #expect(model.comparison?.older == "aaaaaaa" && model.comparison?.newer == "ccccccc")
        #expect(model.range == Set([0, 1]) && model.graph.selected == Set(["aaaaaaa", "ccccccc"]))
        model.setBranches(["feature/search"], at: 2)
        #expect(model.effectiveComparison == nil && !model.showsDetails)
        #expect(
            model.contextItems(hash: "bbbbbbb").first { $0.action == .compare }?.enabled == false)
    }
    @Test func callbackActionsAreDisabledUntilConfiguredAndCopyNeverWritesItself() {
        var readOnly = UIGitGraph(commits: commits, now: 1000)
        #expect(
            readOnly.contextItems(hash: "ccccccc").filter(\.enabled).map(\.action) == [.copyHash])
        readOnly.context(.checkout, hash: "ccccccc")
        #expect(readOnly.takeEffects().isEmpty)
        readOnly.context(.copyHash, hash: "ccccccc")
        let effects = readOnly.takeEffects()
        #expect(effects.contains { if case .copyHash("ccccccc") = $0 { true } else { false } })
        #expect(readOnly.copiedHash == nil)
        readOnly.reportCopy(hash: "ccccccc", success: false, at: 1)
        #expect(readOnly.copiedHash == nil)
        readOnly.reportCopy(hash: "ccccccc", success: true, at: 2)
        #expect(readOnly.copiedHash == "ccccccc")
        readOnly.advance(at: 3.6, visible: true, reducedMotion: false)
        #expect(readOnly.copiedHash == nil && readOnly.nextDeadline == nil)
    }
    @Test func detailProviderGenerationRejectsStaleResponsesAndRetryRetainsFileChoiceForSameKey()
        throws
    {
        var model = UIGitGraph(commits: commits, loadsCommit: true, loadsDiff: true, now: 1000)
        model.activate(2, at: 1)
        let first = try #require(model.request)
        model.activate(1, at: 2)
        let second = try #require(model.request)
        let stale = model.complete(first, result: .success([]), at: 3)
        #expect(!stale)
        let files = [
            UIGitFileChange(path: "a.ts", status: .added, after: "a"),
            .init(path: "b.ts", status: .modified, before: "b", after: "c"),
        ]
        let accepted = model.complete(second, result: .success(files), at: 3)
        #expect(accepted)
        model.selectFile(1)
        model.retryDetails()
        let retry = try #require(model.request)
        #expect(
            retry.generation != second.generation && retry.key == second.key
                && model.pickedFile == 1)
        let failed = model.complete(retry, result: .failure(.init("Network unavailable")), at: 4)
        #expect(failed)
        if case .failed(let message) = model.loadState {
            #expect(message == "Network unavailable")
        } else {
            Issue.record("Expected provider failure")
        }
        model.closeDetails()
        let closed = model.complete(retry, result: .success(files), at: 5)
        #expect(!closed && model.request == nil)
    }
    @Test func repeatedSameSelectionDoesNotReloadAndHeadJumpUpdatesAnAlreadyOpenPanel() throws {
        var model = UIGitGraph(commits: commits, loadsCommit: true, now: 1000)
        model.activate(1, at: 1)
        let request = try #require(model.request)
        _ = model.complete(request, result: .success([]), at: 1)
        model.activate(1, at: 2)
        #expect(model.request == nil)
        model.jumpToHead()
        #expect(
            model.selectedHash == "ccccccc" && model.detailsOpen && model.request?.key == "ccccccc")
    }
    @Test func sourceRefChipsFoldRemoteIntoLocalAndKeepHeadBeforeTags() {
        let chips = UIGitGraphView.chips([
            .init("origin/main", .remote), .init("v1", .tag), .init("main", .head),
            .init("origin/side", .remote),
        ])
        #expect(
            chips.count == 3 && chips[0].ref.kind == .head && chips[0].alsoRemote == "origin/main")
        #expect(chips[1].ref.kind == .tag && chips[2].ref.name == "origin/side")
    }
    @Test func responsiveRowsStaySourceSizedBesideWidePanelAndDefaultRenderWorksWithoutSting() {
        var view = UIGitGraphView(UIGitGraph(commits: commits, loadsCommit: true, now: 1000))
        view.prepare(in: Rect(20, 100, 350, 700), coarse: true)
        #expect(view.model.graph.rowHeight == 52 && view.layout?.graph.height == 480)
        view.model.activate(0, at: 1)
        view.prepare(in: Rect(20, 100, 1000, 700), coarse: true)
        #expect(
            view.layout?.details.width == 400 && view.model.graph.width == 600
                && view.model.graph.rowHeight == 44)
        var list = DrawingList<ControlAction>(width: 1100, height: 900)
        view.draw(into: &list)
        #expect(
            list.hits.contains { $0.accessibilityRole == .row }
                && list.hits.contains { $0.value == "graphs.git.copy.ccccccc" })
        #expect(list.commands.count < 1000)
    }
    @Test func deterministicSampleContainsSourceClosingSceneAndFiftyThousandViewportStaysBounded() {
        let sample = UIGitSample(), again = UIGitSample()
        #expect(sample.commits == again.commits)
        #expect(sample.commits.contains { $0.refs.contains { $0.kind == .stash } })
        #expect(
            sample.commits.contains {
                $0.subject.hasPrefix("Merge branches") && $0.parents.count == 4
            })
        #expect(sample.commits.contains { $0.refs.contains { $0.kind == .tag } })
        #expect(sample.commits.first?.date == UIGitSample.now - 1500000)
        let large = UIGitSample(count: 50000, seed: 11)
        #expect((49990...50010).contains(large.commits.count))
        var view = UIGitGraphView(
            UIGitGraph(commits: large.commits, pin: ["main", "develop"], now: UIGitSample.now))
        view.prepare(in: Rect(0, 0, 1100, 700))
        _ = view.model.scroll(by: 1000000)
        view.prepare(in: Rect(0, 0, 1100, 700))
        #expect(view.rows.count <= 128 && view.model.graph.renderedIndices().count < 40)
    }
    @Test func sampleProviderFilesAreDeterministicAndCompareDeduplicatesPaths() throws {
        let sample = UIGitSample(),
            commit = try #require(sample.commits.first { !$0.subject.hasPrefix("Merge") })
        let first = sample.files(for: commit.hash), again = sample.files(for: commit.hash)
        #expect(first == again && !first.isEmpty)
        let combined = sample.files(from: commit.hash, to: commit.hash)
        #expect(Set(combined.map(\.path)).count == combined.count)
        let merge = try #require(sample.commits.first { $0.subject.hasPrefix("Merge") })
        #expect(sample.files(for: merge.hash).isEmpty)
    }
    @Test func controlledSelectionRekeysOpenProviderAndRejectsOldLoadingOrLoadedFiles() throws {
        var model = UIGitGraph(
            commits: commits, selected: "aaaaaaa", controlledSelection: true, loadsCommit: true,
            now: 1000)
        model.activate(2, at: 1)
        let old = try #require(model.request)
        model.synchronizeSelection("bbbbbbb")
        let next = try #require(model.request)
        #expect(next.key == "bbbbbbb" && next.generation != old.generation)
        let stale = model.complete(
            old, result: .success([.init(path: "old.ts", status: .added, after: "old")]), at: 2)
        #expect(!stale && model.displayedFile == nil)
        _ = model.complete(
            next, result: .success([.init(path: "new.ts", status: .added, after: "new")]), at: 2)
        #expect(model.displayedFile?.path == "new.ts")
        model.synchronizeSelection("aaaaaaa")
        #expect(model.request?.key == "aaaaaaa" && model.displayedFile == nil)
        model.synchronizeSelection(nil)
        #expect(model.request == nil && !model.showsDetails)
    }
    @Test func scrollClipsDetailBodyHitsWithoutMovingOrClippingHeaderClose() throws {
        let long = UIGitCommit(
            hash: "abcdef0", subject: "Long change",
            body: String(repeating: "Detailed explanation.\n", count: 30), author: .init("Ada"),
            date: 0)
        var view = UIGitGraphView(UIGitGraph(commits: [long], loadsCommit: true, now: 1000))
        view.model.activate(0, at: 1)
        let request = try #require(view.model.request)
        _ = view.model.complete(
            request,
            result: .success(
                (0..<20).map { .init(path: "file\($0).ts", status: .added, after: "ok") }), at: 2)
        let panel = Rect(0, 0, 360, 220)
        view.prepareDetails(width: 336, height: 180)
        _ = view.scrollDetails(by: 350, viewportHeight: 180)
        var list = DrawingList<ControlAction>(width: 360, height: 220)
        view.drawDetails(in: panel, into: &list)
        let close = try #require(list.hits.first { $0.value == "graphs.git.close" })
        #expect(close.rect.y == 4 && close.acceptsInput)
        let body = list.hits.filter { $0.value != "graphs.git.close" && $0.acceptsInput }
        #expect(body.allSatisfy { $0.rect.y >= 40 && $0.rect.y + $0.rect.height <= 220 })
        #expect(
            list.hits.contains {
                $0.value.hasPrefix("graphs.git.copy.") && $0.accessibilityHidden == true
                    && $0.rect.height == 0
            })
    }
    @Test func branchMenuRetainsFullRemoteNamesAndNewestRefOrder() {
        let input = [
            commit(
                "a", [], "Work", refs: [.init("origin/topic", .remote), .init("topic", .head)],
                date: 30),
            commit("b", [], "Old", refs: [.init("main", .branch), .init("v1", .tag)], date: 10),
        ]
        var view = UIGitGraphView(UIGitGraph(commits: input, now: 1000))
        view.prepare(in: Rect(0, 0, 800, 700))
        #expect(view.branchChoices == ["origin/topic", "topic", "main"])
        let marked = UIGitGraphView.marked("Search search", query: "search")
        #expect(marked.filter { $0.ink.role == .warning }.count == 2)
    }
    @Test func invalidSourceDatesAndUnboundedRelativeTimesCannotTrapPreparation() {
        let input = [
            commit("a", date: .nan), commit("b", date: .infinity), commit("c", date: 1e100),
        ]
        var view = UIGitGraphView(UIGitGraph(commits: input, now: 1000))
        view.prepare(in: Rect(0, 0, 800, 700))
        #expect(
            view.rows.values.allSatisfy {
                $0.absolute == "Unknown date" && $0.when == "Unknown date"
            })
        #expect(
            UIGitGraphView.relative(.infinity) == "Unknown date"
                && UIGitGraphView.relative(1e100) == "Unknown date")
    }
    @Test func unchangedHiddenMeasurementAndPageScrollingReuseExactToolbarMetrics() {
        var view = UIGitGraphView(UIGitGraph(commits: commits, now: 1000))
        view.model.advance(at: 1, visible: false, reducedMotion: false)
        let first = view.measure(width: 800), revision = view.toolbarMetricRevision
        #expect(revision > 0)
        for y in [100.0, 80, 20, -100] {
            let height = view.measure(width: 800)
            view.prepare(in: Rect(30, y, 800, 700))
            #expect(height == first && view.toolbarMetricRevision == revision)
        }
        view.model.setQuery("search")
        _ = view.measure(width: 800)
        let changed = view.toolbarMetricRevision
        #expect(changed > revision)
        _ = view.measure(width: 800)
        #expect(view.toolbarMetricRevision == changed)
    }
}
