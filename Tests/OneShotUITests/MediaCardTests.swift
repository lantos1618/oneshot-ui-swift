import Foundation
import Testing

@testable import OneShotUI

struct MediaCardTests {
    private let content = UIMediaCard.Content(
        imageKey: "prepared", title: "Field notes from the Engadin",
        description: "A week of early starts and very cold coffee above St. Moritz.", tag: "Nature", duration: "12:40",
        date: "3 Nov · 4 min read", author: "Alex Lee")
    private func commands(_ model: UIMediaCard, in rect: Rect) -> DrawingList<ControlAction> {
        var list = DrawingList<ControlAction>(width: rect.width, height: rect.height)
        model.draw(id: "card", in: rect, into: &list)
        return list
    }
    private func json(_ commands: [DrawCommand]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(commands)
    }
    @Test func onlyBookmarkIsActionableAndTitleIsNotAnInventedLink() {
        var model = UIMediaCard(content: content)
        let height = model.measure(width: 294)
        let rect = Rect(0, 0, 294, height)
        model.prepare(in: rect, at: 0, reducedMotion: true)
        let list = commands(model, in: rect)
        let actions = list.hits.filter(\.acceptsInput)
        #expect(actions.count == 1 && actions.first?.value == "card.bookmark")
        #expect(
            actions.first?.accessibility.label == "Bookmark Field notes from the Engadin"
                && actions.first?.accessibility.pressed == false)
        let article = model.activate("card.article", id: "card", at: 0)
        #expect(!article && list.hits.contains { $0.value == "card.article" && $0.accessibility.only == true })
    }
    @Test func controlledBookmarkProposesWithoutOverwritingPropAndRetainsOwnState() {
        var model = UIMediaCard(content: content, bookmarked: false)
        let first = model.toggleBookmark(at: 0)
        #expect(first && !model.bookmarked)
        let proposal = model.takeEffects()
        #expect(proposal == [.bookmarkChange(true)])
        model.synchronize(bookmarked: true, at: 1)
        #expect(model.bookmarked)
        let second = model.toggleBookmark(at: 2)
        #expect(second && model.bookmarked)
        let next = model.takeEffects()
        #expect(next == [.bookmarkChange(false)])
        model.synchronize(bookmarked: nil, at: 3)
        #expect(!model.bookmarked)
    }
    @Test func loadingReservesGeometryAndNeverExposesBookmark() {
        var model = UIMediaCard(content: content, loading: true)
        let height = model.measure(width: 294)
        let rect = Rect(0, 0, 294, height)
        model.prepare(in: rect, at: 0)
        let list = commands(model, in: rect)
        #expect(list.hits.filter(\.acceptsInput).isEmpty)
        #expect(list.hits.first?.accessibility.busy == true && list.hits.first?.accessibility.label == "Loading")
        let toggled = model.toggleBookmark(at: 0.1)
        #expect(!toggled && !model.bookmarked)
        #expect(model.isAnimating)
        model.advance(at: 0.2, visible: false)
        #expect(!model.isAnimating && model.nextDeadline == nil)
        model.advance(at: 0.3, visible: true, reducedMotion: true)
        #expect(!model.isAnimating)
    }
    @Test func preparedWrappingAndHitRoomRemainValidAtNarrowAndWideWidths() throws {
        for width in [230.0, 294, 310, 460] {
            for coarse in [false, true] {
                var model = UIMediaCard(content: content)
                let height = model.measure(width: width, coarse: coarse)
                let rect = Rect(20, 76, width, height)
                model.prepare(in: rect, at: 0, reducedMotion: true, coarse: coarse)
                let layout = try #require(model.layout(in: rect))
                #expect(!layout.titleLines.isEmpty && !layout.descriptionLines.isEmpty)
                #expect(
                    layout.bookmark.width == (coarse ? 36 : 24) && layout.bookmark.y >= rect.y
                        && layout.bookmark.y + layout.bookmark.height <= rect.y + rect.height)
                #expect(layout.image.width == width && layout.image.height == width * 0.75)
            }
        }
    }
    @Test func cachedCardGlyphsRemainStableDuringHoverEntranceAndBookmarkPop() throws {
        var model = UIMediaCard(content: content, index: 2)
        let height = model.measure(width: 294)
        let rect = Rect(0, 0, 294, height)
        model.prepare(in: rect, at: 0)
        let initial = try #require(
            commands(model, in: rect).commands.compactMap {
                if case .layer(let a) = $0, a.id == "card.body" { return a }
                return nil
            }.first)
        model.hover(true, at: 0.05)
        model.advance(at: 0.15, visible: true)
        let moving = try #require(
            commands(model, in: rect).commands.compactMap {
                if case .layer(let a) = $0, a.id == "card.body" { return a }
                return nil
            }.first)
        #expect(initial.revision == moving.revision && initial.width == moving.width && initial.height == moving.height)
        #expect(try json(initial.commands) == json(moving.commands))
        #expect(initial.destination != moving.destination && initial.opacity != moving.opacity)
        let toggle = model.toggleBookmark(at: 0.2)
        #expect(toggle && model.bookmarkScale == 0.7)
        model.advance(at: 1, visible: true)
        #expect(model.bookmarkScale == 1 && !model.isAnimating && model.nextDeadline == nil)
    }
    @Test func staleAndNonfiniteActionsLeaveStateAndDrawingUnchanged() throws {
        var model = UIMediaCard(content: content)
        let height = model.measure(width: 294)
        let rect = Rect(0, 0, 294, height)
        model.prepare(in: rect, at: 2, reducedMotion: true)
        let before = try json(commands(model, in: rect).commands)
        let revision = model.metricRevision
        let stale = model.toggleBookmark(at: 1)
        let invalid = model.toggleBookmark(at: .nan)
        model.hover(true, at: .infinity)
        model.setLoading(true, at: 1)
        model.replaceContent(.init(title: "bad"), at: .nan)
        model.prepare(in: Rect(.nan, 0, 294, height), at: 3)
        #expect(
            !stale && !invalid && model.lastTime == 2 && model.metricRevision == revision && !model.bookmarked
                && !model.loading)
        #expect(try json(commands(model, in: rect).commands) == before)
    }
}
