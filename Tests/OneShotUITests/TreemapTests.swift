import Foundation
import Testing
import OneShotUI

struct TreemapTests {
    let items: [UIChartSlice] = [
        .init("Engineering", 42, color: .accent), .init("Sales", 24, color: .syntaxNumber),
        .init("Design", 14, color: .syntaxString), .init("Ops", 11, color: .muted),
        .init("Other", 9, color: .line),
    ]
    @Test func squarifiedAreasMatchValuesCoverCanvasAndDoNotOverlap() {
        for width in [294.0, 444.0] {
            let rect = Rect(20, 30, width, 242),
                snapshot = UITreemap.snapshot(items: items, in: rect),
                layout = UITreemap.layout(snapshot, in: rect)
            #expect(snapshot.total == 100 && snapshot.order == [0, 1, 2, 3, 4])
            #expect(
                abs(snapshot.tiles.reduce(0.0) { $0 + $1.rect.width * $1.rect.height } - 1)
                    < 0.000001)
            for tile in snapshot.tiles {
                #expect(abs(tile.rect.width * tile.rect.height - tile.share) < 0.000001)
            }
            #expect(layout.marks.allSatisfy { rect.contains($0.rect) && rect.contains($0.body) })
            for i in layout.marks.indices {
                for j in layout.marks.indices where j > i {
                    let overlap = layout.marks[i].rect.clipped(to: layout.marks[j].rect)
                    #expect(overlap.width * overlap.height < 0.000001)
                }
            }
            #expect(
                layout.marks.filter {
                    $0.rect.width < rect.width - 1 && $0.rect.height < rect.height - 1
                }.count >= 3)
        }
    }
    @Test func sortingIsStableAndKeyboardReturnsOriginalInputIndices() {
        let
            data: [UIChartSlice] = [
                .init("Small", 5, color: .line), .init("First tie", 20, color: .accent),
                .init("Large", 50, color: .syntaxNumber), .init("Second tie", 20, color: .muted),
            ],
            snapshot = UITreemap.snapshot(items: data, in: Rect(0, 0, 294, 242))
        #expect(snapshot.order == [2, 1, 3, 0] && snapshot.tiles.map(\.index) == snapshot.order)
        #expect(UITreemap.navigate(nil, in: snapshot, key: .next) == 2)
        #expect(UITreemap.navigate(2, in: snapshot, key: .next) == 1)
        #expect(UITreemap.navigate(1, in: snapshot, key: .next) == 3)
        #expect(UITreemap.navigate(1, in: snapshot, key: .end) == 0)
        #expect(
            UITreemap.summary(snapshot, selectedIndex: 2, locale: Locale(identifier: "en_US"))
                .contains("Large: 50"))
    }
    @Test func zeroAndSanitizedInvalidValuesLeaveNoAreaOrHits() {
        let
            data: [UIChartSlice] = [
                .init("Zero", 0, color: .line), .init("NaN", .nan, color: .line),
                .init("Only", 5, color: .accent), .init("Negative", -2, color: .danger),
            ],
            snapshot = UITreemap.snapshot(items: data, in: Rect(0, 0, 294, 242))
        #expect(snapshot.order == [2] && snapshot.omittedCount == 3)
        #expect(snapshot.tiles[0].rect == Rect(0, 0, 1, 1) && snapshot.shares == [0, 0, 1, 0])
        let empty = UITreemap.snapshot(
            items: [.init("None", 0, color: .line)], in: Rect(0, 0, 294, 242))
        #expect(empty.tiles.isEmpty && UITreemap.navigate(nil, in: empty, key: .home) == nil)
        #expect(UITreemap.summary(empty).contains("No positive"))
        let huge = UITreemap.snapshot(
            items: [
                .init("A", Double.greatestFiniteMagnitude, color: .accent),
                .init("B", Double.greatestFiniteMagnitude, color: .muted),
            ], in: Rect(0, 0, 294, 242))
        #expect(huge.total == nil && huge.shares == [0.5, 0.5])
        #expect(huge.tiles.allSatisfy { $0.rect.width.isFinite && $0.rect.height.isFinite })
    }
    @Test func reflowMatchesCategoriesAcrossShuffledInputsAndKeepsTargetSemantics() throws {
        let bounds = Rect(0, 0, 294, 242), from = UITreemap.snapshot(items: items, in: bounds),
            shuffled = [items[3], items[0], items[4], items[1], items[2]],
            to = UITreemap.snapshot(items: shuffled, in: bounds),
            start = UITreemap.interpolate(from: from, to: to, progress: 0),
            middle = UITreemap.interpolate(from: from, to: to, progress: 0.5)
        let old = try #require(from.tiles.first(where: { $0.label == "Engineering" })),
            new = try #require(start.tiles.first(where: { $0.label == "Engineering" }))
        #expect(new.index == 1 && new.rect == old.rect)
        #expect(
            UITreemap.summary(middle, selectedIndex: 1) == UITreemap.summary(to, selectedIndex: 1))
        let
            changed = UITreemap.snapshot(
                items: [
                    .init("Engineering", 10, color: .accent),
                    .init("Sales", 90, color: .syntaxNumber),
                ], in: bounds),
            morph = UITreemap.interpolate(from: from, to: changed, progress: 0.5)
        let tile = try #require(morph.tiles.first(where: { $0.label == "Engineering" })),
            target = try #require(changed.tiles.first(where: { $0.label == "Engineering" }))
        #expect(
            tile.rect == Rect.mix(old.rect, target.rect, 0.5) && abs(tile.share - 0.1) < 0.000001)
        #expect(
            morph.tiles.allSatisfy {
                [$0.rect.x, $0.rect.y, $0.rect.width, $0.rect.height].allSatisfy { $0.isFinite }
            })
    }
    @Test func revealGrowsFromCentersAndReducedMotionSettlesImmediately() {
        let bounds = Rect(0, 0, 294, 242), snapshot = UITreemap.snapshot(items: items, in: bounds),
            hidden = UITreemap.layout(snapshot, in: bounds, reveal: 0),
            full = UITreemap.layout(snapshot, in: bounds),
            half = UITreemap.layout(snapshot, in: bounds, reveal: 0.5),
            reduced = UITreemap.layout(snapshot, in: bounds, reveal: 0, reducedMotion: true),
            collapsed = UITreemap.layout(snapshot.collapsed, in: bounds)
        #expect(hidden.marks.allSatisfy { $0.rect.width == 0 && $0.rect.height == 0 })
        #expect(collapsed.marks.allSatisfy { $0.rect.width == 0 && $0.rect.height == 0 })
        #expect(abs(half.marks[0].rect.width - full.marks[0].rect.width / 2) < 0.000001)
        #expect(
            abs(
                half.marks[0].rect.x + half.marks[0].rect.width / 2 - full.marks[0].rect.x
                    - full.marks[0].rect.width / 2) < 0.000001)
        #expect(reduced.marks[0].rect == full.marks[0].rect)
        #expect(
            UITreemap.index(atX: hidden.marks[0].rect.x, y: hidden.marks[0].rect.y, layout: hidden)
                == nil)
    }
    @Test func tinyLabelsAreSuppressedAndSelectedTilesRemainInspectable() throws {
        let bounds = Rect(20, 30, 294, 242),
            data: [UIChartSlice] = [
                .init("Large", 999, color: .accent),
                .init("Tiny label cannot fit", 1, color: .syntaxNumber),
            ],
            snapshot = UITreemap.snapshot(items: data, in: bounds),
            layout = UITreemap.layout(snapshot, in: bounds),
            tiny = try #require(layout.marks.first(where: { $0.index == 1 }))
        #expect(!tiny.showsLabel)
        #expect(
            UITreemap.index(
                atX: tiny.rect.x + tiny.rect.width / 2, y: tiny.rect.y + tiny.rect.height / 2,
                layout: layout) == 1)
        var list = DrawingList<ControlAction>(width: 340, height: 300)
        UITreemap.draw(
            snapshot, id: "tree", in: bounds, selectedIndex: 1, focused: true, show: .percent,
            locale: Locale(identifier: "en_US"), into: &list)
        #expect(list.hits.filter { $0.accessibilityHidden != true }.count == 1)
        #expect(
            list.hits.first?.accessibilityRole == .group
                && list.hits.first?.accessibilityLabel?.contains("Tiny label") == true)
        #expect(list.hits.filter { $0.accessibilityHidden == true }.count == 2)
        #expect(list.hits.allSatisfy { bounds.contains($0.rect) })
        #expect(
            list.commands.contains {
                if case .text(_, let text, _, _, _) = $0 { return text.contains("1 · 0%") }
                return false
            })
    }
    @Test func unitSnapshotsFollowPageTranslationWithoutRecomputation() {
        let a = Rect(20, 30, 444, 242), b = Rect(70, 130, 444, 242),
            snapshot = UITreemap.snapshot(items: items, in: a),
            first = UITreemap.layout(snapshot, in: a).marks[0],
            moved = UITreemap.layout(snapshot, in: b).marks[0]
        #expect(
            abs(moved.rect.x - first.rect.x - 50) < 0.000001
                && abs(moved.rect.y - first.rect.y - 100) < 0.000001)
        #expect(
            abs(moved.rect.width - first.rect.width) < 0.000001
                && abs(moved.rect.height - first.rect.height) < 0.000001)
    }
}
