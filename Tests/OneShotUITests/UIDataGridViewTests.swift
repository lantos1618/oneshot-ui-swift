import Foundation
import Testing

@testable import OneShotUI

struct UIDataGridViewTests {
    private func grid(count: Int = 300, width: Double = 1080) -> UIDataGridView {
        let columns: [UIDataGrid.Column] = [
            .init(key: "id", label: "ID", width: 84, kind: .number, editable: false),
            .init(key: "name", label: "Customer", width: 170),
            .init(
                key: "status", label: "Status", width: 110, options: ["Active", "Trial"], presentation: .statusBadge),
            .init(key: "mrr", label: "MRR", width: 100, kind: .number),
        ]
        var options = UIDataGrid.Options()
        options.maxHeight = 440
        options.pinnedColumns = .init(left: ["id", "name"], right: ["mrr"])
        options.groupable = ["status"]
        let rows = (0..<count).map { i -> UIDataGrid.Row in
            let id = i + 1
            let name = "Customer \(i+1)"
            let values: [String: UIDataGrid.Value] = [
                "id": .number(Double(id)), "name": .text(name), "status": .text(i % 2 == 0 ? "Active" : "Trial"),
                "mrr": .number(Double(i * 25)),
            ]
            return UIDataGrid.Row(key: .number(Int64(id)), values: values, label: name)
        }
        var view = UIDataGridView(model: .init(columns: columns, rows: rows, options: options))
        let h = view.measure(width: width, viewportWidth: width)
        view.prepare(in: Rect(0, 0, width, h), viewport: Rect(0, 0, width, 1800), at: 0, reducedMotion: true)
        return view
    }
    @Test func sourceColumnZonesAndNarrowStickyPolicy() throws {
        let columns: [UIDataGridLayout.Column] = [
            .init(key: "id", width: 84, pin: .left), .init(key: "name", width: 170, pin: .left),
            .init(key: "middle", width: 1400), .init(key: "mrr", width: 100, pin: .right),
        ]
        let rows = UIDataGridLayout.RowIndex(heights: Array(repeating: 38, count: 50000))
        let wide = try #require(
            UIDataGridLayout.make(
                in: Rect(0, 0, 1280, 440), columns: columns, rows: rows, horizontal: 300, vertical: 950000))
        #expect(wide.columns[0].rect.x == 40 && wide.columns[1].rect.x == 124 && wide.columns[3].rect.x == 1180)
        #expect(wide.visibleRows.lowerBound == 25000 && wide.preparedRows.count <= 25)
        let narrow = try #require(
            UIDataGridLayout.make(in: Rect(0, 0, 390, 440), columns: columns, rows: rows, horizontal: 300))
        #expect(narrow.columns[0].pin == .left && narrow.columns[1].pin == nil && narrow.columns[3].pin == nil)
        #expect(narrow.columns[0].rect.width == 84 && narrow.maximumX > 0)
    }
    @Test func groupPrefixAndRetainedOffscreenRowKeepSourceOffsets() throws {
        let prefix = UIDataGridLayout.RowIndex(heights: [38, 36, 38])
        let layout = try #require(
            UIDataGridLayout.make(
                in: Rect(10, 20, 390, 90), columns: [.init(key: "name")], rows: prefix, vertical: 74, keep: 0))
        #expect(layout.rowStarts == [0, 38, 74, 112] && layout.rowRect(1)?.height == 36)
        #expect(layout.preparedRows.contains(0))
        let invalid = UIDataGridLayout.RowIndex(starts: [0, 38, 37])
        #expect(invalid == nil)
        let bad = UIDataGridLayout.make(in: Rect(0, 0, .nan, 300), columns: [], rows: prefix)
        #expect(bad == nil)
    }
    @Test func warmMiddleScrollDoesNotRebuildDataPrefixesOrCellMetrics() throws {
        var view = grid(count: 50000)
        var layout = try #require(view.layout)
        let result = view.scrollResult(by: 950000, x: layout.grid.x + 200, y: layout.grid.y + 80, at: 1)
        #expect(result.consumedVertical > 0 && view.preparedRowCount <= 27)
        let metrics = view.metricRevision
        let cells = view.cellMetricBuildCount
        let queries = view.model.queryBuildCount
        let projections = view.model.projectionBuildCount
        layout = try #require(view.layout)
        view.prepare(in: view.bounds, viewport: view.viewport, at: 2, reducedMotion: true)
        #expect(view.metricRevision == metrics && view.cellMetricBuildCount == cells)
        #expect(
            view.model.queryBuildCount == queries && view.model.projectionBuildCount == projections
                && layout.visibleRows.lowerBound > 20000)
    }
    @Test func scrollConsumesOnlyTheActualDistanceAtTopMiddleAndBottom() throws {
        var view = grid()
        let layout = try #require(view.layout)
        let x = layout.grid.x + 80
        let y = layout.grid.y + 80
        let top = view.scrollResult(by: -1000, x: x, y: y, at: 1)
        #expect(top.consumedVertical == 0 && top.remainderVertical == -1000)
        let middle = view.scrollResult(by: 200, x: x, y: y, at: 2)
        #expect(middle.consumedVertical == 200 && middle.remainderVertical == 0)
        let before = view.verticalScroll
        let maximum = try #require(view.layout).maximumY
        let bottom = view.scrollResult(by: 1_000_000, x: x, y: y, at: 3)
        #expect(
            abs(bottom.consumedVertical - (maximum - before)) < 0.001
                && abs(bottom.remainderVertical - (1_000_000 - bottom.consumedVertical)) < 0.001)
        let after = view.scrollResult(by: 50, x: x, y: y, at: 4)
        #expect(after.consumedVertical == 0 && after.remainderVertical == 50)
    }
    @Test func modeAndGroupControlsHaveDistinctStableIdentity() {
        let view = grid()
        let modes = UIDataGridView.FilterMode.allCases.map { view.id(for: .init(.filterMode, value: $0.rawValue)) }
        #expect(Set(modes).count == 3)
        #expect(view.id(for: .init(.groupToggle, value: "Active")) != view.id(for: .init(.groupToggle, value: "Trial")))
        #expect(
            view.id(for: .init(.cell, row: .number(1), column: "name"))
                != view.id(for: .init(.cell, row: .string("1"), column: "name")))
    }
    @Test func invalidFilterDraftRetainsTreeAndBlocksReflectNestedQuery() throws {
        var view = grid()
        let text = view.activate(view.id(for: .init(.filterMode, value: "text")), at: 1)
        #expect(text && view.filterMode == .text)
        let field = try #require(view.fields.first { $0.kind == .filterQuery })
        let query = "status is Active AND (mrr > 500 OR name contains 2)"
        let accepted = view.updateField(id: field.id, text: query, at: 2, generation: field.generation)
        #expect(accepted && view.model.filter.children.count == 2)
        let before = view.model.filter
        let rejected = view.updateField(id: field.id, text: "mrr >", at: 3, generation: field.generation)
        #expect(rejected && view.model.filter == before && view.fields.first { $0.kind == .filterQuery }?.error != nil)
        let blocks = view.activate(view.id(for: .init(.filterMode, value: "blocks")), at: 4)
        #expect(blocks && view.filterMode == .blocks && view.filterGroupRects.count == 2)
    }
    @Test func nativeEditorRequiresActualFocusAcknowledgmentAndRejectsOldGeneration() throws {
        var view = grid()
        let started = view.beginEdit(row: .number(1), column: "name", at: 1)
        #expect(started && view.focusedID == nil && view.pendingFocusID != nil)
        let first = try #require(view.fields.first { $0.kind == .cell })
        let focused = view.acknowledgeFocus(id: first.id, at: 2)
        #expect(focused && view.focusedID == first.id)
        let cancel = view.cancelField(id: first.id, at: 3, generation: first.generation)
        let again = view.beginEdit(row: .number(1), column: "name", at: 4)
        #expect(cancel && again)
        let second = try #require(view.fields.first { $0.kind == .cell })
        let obsolete = view.updateField(id: first.id, text: "obsolete", at: 5, generation: first.generation)
        #expect(second.generation != first.generation && !obsolete)
        let changed = view.updateField(id: second.id, text: "Reviewed", at: 6, generation: second.generation)
        let commit = view.commitField(id: second.id, at: 7, generation: second.generation)
        #expect(changed && commit && view.model.row(.number(1))?.values["name"] == .text("Reviewed"))
    }
    @Test func invalidNumberKeepsEditorAndEscapePreservesOriginal() throws {
        var view = grid()
        let begin = view.beginEdit(row: .number(1), column: "mrr", at: 1)
        #expect(begin)
        let clip = try #require(view.layout?.cellClip(row: 0, column: "mrr"))
        #expect(clip.width == 100 && clip.height == 38)
        let field = try #require(view.fields.first { $0.kind == .cell })
        let update = view.updateField(id: field.id, text: "nan", at: 2)
        let commit = view.commitField(id: field.id, at: 3)
        #expect(update && !commit && view.editor?.error != nil)
        let cancelled = view.cancelField(id: field.id, at: 4)
        #expect(cancelled && view.editor == nil && view.model.row(.number(1))?.values["mrr"] == .number(0))
    }
    @Test func pointerCompletionConsumesSingleCheckboxActivation() throws {
        var view = grid()
        let key = UIDataGrid.Key.number(1)
        let id = view.id(for: .init(.rowCheckbox, row: key))
        let row = try #require(view.layout?.rowRect(0))
        let x = row.x + 20
        let y = row.y + row.height / 2
        let down = view.pointerDown(id, x: x, y: y, at: 1)
        let up = view.pointerUp(x: x, y: y, at: 2)
        #expect(down && up && view.model.selectedCount == 1 && !view.isCapturing)
    }
    @Test func resizeCallbackIsEmittedAtCompletionAndWidthClampsToSourceMinimum() throws {
        var view = grid()
        let c = try #require(view.layout?.columns.first { $0.key == "name" })
        let id = view.id(for: .init(.resize, column: "name"))
        _ = view.takeEffects()
        let down = view.pointerDown(id, x: c.rect.x + c.width - 1, y: c.rect.y + 10, at: 1)
        let move = view.pointerMove(x: c.rect.x - 100, y: c.rect.y + 10, at: 2)
        let during = view.takeEffects()
        #expect(
            down && move && view.model.widths["name"] == 60
                && !during.contains {
                    if case .model(.columnResized) = $0 { return true }
                    return false
                })
        let up = view.pointerUp(x: c.rect.x - 100, y: c.rect.y + 10, at: 3)
        let after = view.takeEffects()
        #expect(
            up
                && after.filter {
                    if case .model(.columnResized("name", 60)) = $0 { return true }
                    return false
                }.count == 1)
    }
    @Test func keyboardRevealsVirtualLastRowBeforeFocusCanBeAcknowledged() throws {
        var view = grid(count: 50000)
        let first = view.firstCellID!
        let accepted = view.key("End", focused: first, at: 1, modifiers: [.control])
        #expect(accepted && view.cursor?.row == .number(50000) && view.verticalScroll > 0)
        let target = try #require(view.pendingFocusID)
        let ack = view.acknowledgeFocus(id: target, at: 2)
        #expect(ack && view.preparedRows.contains { $0.key == .number(50000) })
        let last = try #require(view.preparedRows.first { $0.key == .number(50000) })
        let cell = try #require(last.cells.first { $0.control.column == "mrr" })
        #expect(cell.clip.width == 100 && cell.clip.height == 38 && view.viewport.contains(cell.clip))
    }
    @Test func hiddenOrReducedMotionSettlesVisualsWithoutFutureClockMutation() throws {
        var view = grid()
        let field = try #require(view.fields.first { $0.kind == .search })
        let typed = view.updateField(id: field.id, text: "Customer", at: 1)
        let cleared = view.cancelField(id: field.id, at: 1.01)
        #expect(typed && cleared && view.lastTime == 1.01 && view.model.searchQuery.isEmpty && view.nextDeadline == nil)
        let bounds = view.bounds
        view.prepare(in: bounds, viewport: view.viewport, at: 2, available: false)
        #expect(!view.isAnimating && view.fields.isEmpty && !view.isCapturing)
        let before = view.lastTime
        view.prepare(in: Rect(.nan, 0, 500, 500), viewport: view.viewport, at: 3)
        #expect(view.lastTime == before)
    }
    @Test func drawingSuppressesActualNativeEditorValueAndProducesFiniteBalancedCommands() throws {
        var view = grid()
        let began = view.beginEdit(row: .number(1), column: "name", at: 1)
        #expect(began)
        let field = try #require(view.fields.first { $0.kind == .cell })
        let changed = view.updateField(id: field.id, text: "native-editor-unique", at: 2)
        #expect(changed)
        var list = DrawingList<ControlAction>(width: 1080, height: 1800)
        view.draw(nativeInputs: [field.id], into: &list)
        #expect(
            !list.commands.contains {
                if case .text(_, let value, _, _, _) = $0 { return value == "native-editor-unique" }
                return false
            })
        let data = try JSONEncoder().encode(list.commands)
        #expect(!data.isEmpty)
        var depth = 0
        for command in list.commands {
            switch command {
            case .clip, .clipRounded: depth += 1
            case .unclip: depth -= 1
            default: break
            }
            #expect(depth >= 0)
        }
        #expect(depth == 0)
    }
    @Test func endInLongColumnsPopupRevealsTheActualItemInsideItsOwnClip() throws {
        let columns = (0..<20).map { UIDataGrid.Column(key: "c\($0)", label: "Column \($0)") }
        var view = UIDataGridView(model: .init(columns: columns, rows: [.init(key: .number(1), values: [:])]))
        let height = view.measure(width: 390, viewportWidth: 390)
        view.prepare(in: Rect(0, 0, 390, height), viewport: Rect(0, 0, 390, 300), at: 0, reducedMotion: true)
        let opened = view.activate(view.id(for: .init(.columns)), at: 1)
        let end = view.key("End", focused: view.id(for: .init(.columnShow, column: "c0")), at: 2)
        #expect(opened && end)
        let popup = try #require(view.popup)
        let last = try #require(popup.items.last)
        #expect(
            popup.offset > 0 && last.rect.y >= popup.rect.y + 36 - 0.01
                && last.rect.y + last.rect.height <= popup.rect.y + popup.rect.height - 4 + 0.01)
        #expect(view.viewport.contains(last.rect) && view.pendingFocusID == view.id(for: last.control))
    }
    @Test func rightPinnedClipFollowsItsNaturalPositionWhenTheTableUnderfillsTheViewport() throws {
        let columns: [UIDataGridLayout.Column] = [
            .init(key: "id", width: 84, pin: .left), .init(key: "name", width: 170, pin: .left),
            .init(key: "status", width: 110), .init(key: "mrr", width: 100, pin: .right),
        ]
        let rows = UIDataGridLayout.RowIndex(heights: [38])
        for width in [520.0, 1080] {
            let layout = try #require(UIDataGridLayout.make(in: Rect(15, 20, width, 76), columns: columns, rows: rows))
            let mrr = try #require(layout.columns.first { $0.key == "mrr" })
            let cell = try #require(layout.cellClip(row: 0, column: "mrr"))
            #expect(layout.contentWidth == 504 && layout.maximumX == 0)
            #expect(mrr.rect.x == 419 && mrr.clip == mrr.rect && cell.width == 100 && cell.height == 38)
            #expect(layout.grid.contains(cell))
        }
        // The source's narrow policy still disables right stickiness.
        let scrolling = try #require(
            UIDataGridLayout.make(in: Rect(15, 20, 500, 76), columns: columns, rows: rows, horizontal: 4))
        #expect(scrolling.narrow && scrolling.columns.last?.pin == nil)
    }
    @Test func compactFlagsAndColumnMenuKeepReadableLabelsAndSemanticActions() throws {
        var view = grid(width: 390)
        var chrome = DrawingList<ControlAction>(width: 390, height: 1800)
        view.draw(into: &chrome)
        for label in ["Aa", "\\b", ".*"] {
            #expect(
                chrome.commands.contains { command in
                    if case .centerText(let rect, let text, _, _, _) = command {
                        return text == label && rect.width >= 24
                    }
                    return false
                })
        }
        let opened = view.activate(view.id(for: .init(.columns)), at: 1)
        #expect(opened)
        var overlay = DrawingList<ControlAction>(width: 390, height: 1800)
        view.drawOverlays(viewport: view.viewport, into: &overlay)
        let customer = try #require(overlay.hits.first { $0.value == view.id(for: .init(.columnShow, column: "name")) })
        #expect(
            customer.accessibility.role == .checkbox && customer.accessibility.checked == true
                && customer.accessibility.label == "Customer")
        for label in ["Pin Customer left", "Pin Customer right", "Move Customer left"] {
            #expect(overlay.hits.contains { $0.accessibility.label == label })
        }
        #expect(
            overlay.commands.contains {
                if case .rotatedIcon(_, let icon, _, _) = $0 { return icon == .pin }
                return false
            })
        #expect(
            !overlay.commands.contains {
                if case .centerText(_, let text, _, _, _) = $0 { return ["←", "→", "↑", "↓"].contains(text) }
                return false
            })
    }

    @Test func measuredChromeTracksReplacedModelWithSameRevision() {
        var options = UIDataGrid.Options()
        options.server = true
        let columns = [UIDataGrid.Column(key: "name", label: "Customer")]
        var ready = UIDataGrid(columns: columns, options: options)
        var failed = ready
        ready.setServerStatus(loading: false, error: nil, total: 0)
        failed.setServerStatus(
            loading: false, error: String(repeating: "Couldn’t load customers. ", count: 6),
            total: 0)
        #expect(ready.revision == failed.revision)

        var existing = UIDataGridView(model: ready)
        let height = existing.measure(width: 360, viewportWidth: 400)
        existing.model = failed
        var fresh = UIDataGridView(model: failed)
        let updated = existing.measure(width: 360, viewportWidth: 400)
        #expect(updated > height)
        #expect(updated == fresh.measure(width: 360, viewportWidth: 400))
    }
}
