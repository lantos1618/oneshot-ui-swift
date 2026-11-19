import Foundation
import Testing
@testable import OneShotUI

private struct MotionOverlayPanel: UIOverlayPartsContent {
    var side: UIFloatingSide = .top
    var sheetSide: UISheetSide = .left
    var composition: UIOverlayParts.Content {
        .init(
            parts: [.title(id: "motion.title", text: "Motion"), .close(id: "motion.close")],
            width: 240, side: side, align: .center, sheetSide: sheetSide, responsive: false)
    }
    mutating func measure(width: Double, coarse: Bool) -> Double { 120 }
    mutating func prepare(_ context: UIOverlayParts.Context) -> DrawingList<ControlAction> {
        var list = DrawingList<ControlAction>(
            width: context.bounds.width, height: context.bounds.height)
        UIControls.button(
            "Close", in: Rect(20, 50, 80, 32), action: .choose, value: "motion.close", into: &list)
        return list
    }
}
@Suite("Overlay source motion profiles") struct OverlayPartsMotionTests {
    private typealias Root = UIOverlayParts.Root<MotionOverlayPanel>
    private let viewport = Rect(0, 0, 700, 600), anchor = Rect(300, 260, 50, 30)
    private func make(
        _ kind: UIOverlayParts.Kind, side: UIFloatingSide = .top, sheetSide: UISheetSide = .left
    ) -> Root {
        .init(
            id: "motion", kind: kind, trigger: .init(id: "motion.trigger", label: "Open"),
            content: MotionOverlayPanel(side: side, sheetSide: sheetSide))
    }
    private func prepare(
        _ root: inout Root, at time: Double = 0, reduced: Bool = false, available: Bool = true
    ) {
        root.prepare(
            anchor: anchor, viewport: viewport, at: time, available: available,
            reducedMotion: reduced)
    }
    private func close(_ root: inout Root, at time: Double) {
        root.synchronizeOpen(false, at: time)
    }
    private func approximately(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.000001 }
    private func sameRect(_ a: Rect, _ b: Rect) -> Bool {
        approximately(a.x, b.x) && approximately(a.y, b.y) && approximately(a.width, b.width)
            && approximately(a.height, b.height)
    }
    @Test func tooltipUses120msDirectionalTranslationWithoutScaling() {
        for side in [UIFloatingSide.top, .bottom, .left, .right] {
            var root = make(.tooltip, side: side)
            prepare(&root)
            _ = root.activate("motion.trigger", at: 0)
            prepare(&root)
            let panel = root.panel, presented = root.presentedPanel
            #expect(
                approximately(presented.width, panel.width)
                    && approximately(presented.height, panel.height))
            let dx = side == .right ? -4.0 : (side == .left ? 4.0 : 0)
            let dy = side == .top ? 3.0 : (side == .bottom ? -3.0 : 0)
            #expect(
                approximately(presented.x, panel.x + dx) && approximately(presented.y, panel.y + dy)
            )
            #expect(root.opacity == 0 && root.nextDeadline == 0.12)
            prepare(&root, at: 0.06)
            // CSS ease-out has already passed the halfway opacity at halfway time.
            #expect(root.opacity > 0.5 && root.opacity < 1)
            prepare(&root, at: 0.12)
            #expect(
                root.opacity == 1 && !root.isAnimating && sameRect(root.presentedPanel, root.panel))
            close(&root, at: 0.12)
            prepare(&root, at: 0.239)
            #expect(root.mounted)
            prepare(&root, at: 0.24)
            #expect(!root.mounted)
        }
    }
    @Test func floatingPanelsUse97PercentScaleAnd300msSpringThen120msExit() {
        for kind in [UIOverlayParts.Kind.popover, .hoverCard] {
            var root = make(kind)
            prepare(&root)
            _ = root.activate("motion.trigger", at: 0)
            prepare(&root)
            let p = root.panel, r = root.presentedPanel
            #expect(
                approximately(r.width, p.width * 0.97) && approximately(r.height, p.height * 0.97))
            #expect(approximately(r.y, p.y + (p.height - r.height) / 2 + 4))
            #expect(root.nextDeadline == 0.3)
            prepare(&root, at: 0.12)
            #expect(root.isAnimating)
            prepare(&root, at: 0.3)
            #expect(!root.isAnimating && sameRect(root.presentedPanel, root.panel))
            close(&root, at: 0.3)
            #expect(approximately(root.nextDeadline ?? 0, 0.42))
            prepare(&root, at: 0.419)
            #expect(root.mounted)
            prepare(&root, at: 0.42)
            #expect(!root.mounted)
        }
    }
    @Test func dialogUsesSourceScaleAndHasIndependent200msScrim() {
        var root = make(.dialog)
        prepare(&root)
        _ = root.activate("motion.trigger", at: 0)
        prepare(&root)
        let p = root.panel, r = root.presentedPanel
        #expect(
            approximately(r.width, p.width * 0.94)
                && approximately(r.y, p.y + (p.height - r.height) / 2 + 8))
        prepare(&root, at: 0.1)
        #expect(approximately(root.backdropOpacity, 0.5))
        prepare(&root, at: 0.2)
        #expect(root.backdropOpacity == 1 && root.isAnimating)
        prepare(&root, at: 0.4)
        #expect(!root.isAnimating && sameRect(root.presentedPanel, root.panel))
        close(&root, at: 0.4)
        prepare(&root, at: 0.55)
        #expect(approximately(root.opacity, 0) && root.backdropOpacity > 0 && root.mounted)
        #expect(approximately(root.presentedPanel.width, root.panel.width * 0.96))
        prepare(&root, at: 0.600001)
        #expect(!root.mounted && !root.isAnimating)
    }
    @Test func sheetSlidesAtFullOpacityWithSoft400msEntryAnd250msExit() {
        for side in [UISheetSide.left, .right, .bottom] {
            var root = make(.sheet, sheetSide: side)
            prepare(&root)
            _ = root.activate("motion.trigger", at: 0)
            prepare(&root)
            let p = root.panel, r = root.presentedPanel
            #expect(
                root.opacity == 1 && approximately(r.width, p.width)
                    && approximately(r.height, p.height))
            if side == .left {
                #expect(approximately(r.x, p.x - p.width))
            } else if side == .right {
                #expect(approximately(r.x, p.x + p.width))
            } else {
                #expect(approximately(r.y, p.y + p.height))
            }
            prepare(&root, at: 0.1)
            #expect(root.opacity == 1 && root.backdropOpacity == 0.5)
            prepare(&root, at: 0.4)
            #expect(!root.isAnimating && sameRect(root.presentedPanel, root.panel))
            close(&root, at: 0.4)
            prepare(&root, at: 0.6)
            #expect(root.opacity == 1 && root.mounted)
            prepare(&root, at: 0.65)
            #expect(!root.mounted)
        }
    }
    @Test func reversalCapturesCurrentPoseAndOpacityForEveryOverlayKind() {
        for kind in [
            UIOverlayParts.Kind.dialog, .alertDialog, .sheet, .popover, .tooltip, .hoverCard,
        ] {
            var root = make(kind)
            prepare(&root)
            _ = root.activate("motion.trigger", at: 0)
            prepare(&root, at: 0.04)
            let entering = root.presentedPanel, alpha = root.opacity, scrim = root.backdropOpacity
            close(&root, at: 0.04)
            #expect(
                sameRect(root.presentedPanel, entering) && approximately(root.opacity, alpha)
                    && approximately(root.backdropOpacity, scrim))
            prepare(&root, at: 0.06)
            let exiting = root.presentedPanel, exitAlpha = root.opacity,
                exitScrim = root.backdropOpacity
            root.synchronizeOpen(true, at: 0.06)
            #expect(
                sameRect(root.presentedPanel, exiting) && approximately(root.opacity, exitAlpha)
                    && approximately(root.backdropOpacity, exitScrim))
            prepare(&root, at: 1)
            #expect(
                root.open && !root.isAnimating && root.opacity == 1
                    && sameRect(root.presentedPanel, root.panel))
        }
    }
    @Test func reducedMotionIsAlphaOnlyWith150msEntryAnd100msExit() {
        for kind in [
            UIOverlayParts.Kind.dialog, .alertDialog, .sheet, .popover, .tooltip, .hoverCard,
        ] {
            var root = make(kind)
            prepare(&root, reduced: true)
            _ = root.activate("motion.trigger", at: 0)
            prepare(&root, reduced: true)
            #expect(sameRect(root.presentedPanel, root.panel) && root.nextDeadline == 0.15)
            prepare(&root, at: 0.075, reduced: true)
            #expect(sameRect(root.presentedPanel, root.panel))
            #expect(approximately(root.opacity, kind == .sheet ? 1 : 0.5))
            prepare(&root, at: 0.15, reduced: true)
            #expect(!root.isAnimating && root.opacity == 1)
            close(&root, at: 0.15)
            prepare(&root, at: 0.2, reduced: true)
            #expect(root.mounted && sameRect(root.presentedPanel, root.panel))
            prepare(&root, at: 0.25, reduced: true)
            #expect(!root.mounted && !root.isAnimating)
        }
    }
    @Test func unavailableOwnerStopsContinuousMotionAndDrawRemainsPure() throws {
        var root = make(.dialog)
        prepare(&root)
        _ = root.activate("motion.trigger", at: 0)
        prepare(&root, at: 0.05)
        var a = DrawingList<ControlAction>(width: 700, height: 600), b = a
        root.draw(into: &a)
        root.draw(into: &b)
        #expect(try canonicalTestJSON(a) == canonicalTestJSON(b))
        prepare(&root, at: 0.06, available: false)
        #expect(!root.isAnimating)
        #expect(root.nextDeadline == nil)
    }
}
