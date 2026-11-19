import Foundation
import Testing
import OneShotUI
#if canImport(CoreGraphics) && canImport(ImageIO) && canImport(UniformTypeIdentifiers)
    import CoreGraphics
    import ImageIO
#endif

struct SignaturePadTests {
    private let pad = Rect(10, 20, 300, 170)
    @Test func velocityAndPenPressureFollowTheSourceWidthFilter() {
        var model = UISignaturePad()
        let began = model.beginPointer(x: 30, y: 50, in: pad, at: 1)
        #expect(began && model.strokes[0].points[0].width == 2.2)
        _ = model.movePointer(x: 40, y: 50, in: pad, at: 1.01)
        #expect(abs(model.strokes[0].points[1].width - 2.08) < 0.000001)
        _ = model.movePointer(x: 40, y: 50, in: pad, at: 1.02)
        #expect(abs(model.strokes[0].points[2].width - 2.752) < 0.000001)
        _ = model.movePointer(x: 40, y: 50, in: pad, at: 1.03, kind: .pen, pressure: 0.25)
        #expect(abs(model.strokes[0].points[3].width - 1.7008) < 0.000001)
        _ = model.movePointer(x: 300, y: 180, in: pad, at: 1.0301, kind: .pen, pressure: 0)
        #expect(model.strokes[0].points[4].width == 0.9)
        _ = model.movePointer(x: 300, y: 180, in: pad, at: 1.04, kind: .pen, pressure: 1)
        #expect(abs(model.strokes[0].points[5].width - 2.76) < 0.000001)
        #expect(model.strokes[0].points.allSatisfy { $0.width >= 0.9 && $0.width <= 3.2 })
    }
    @Test func sourceCurvesEndAtTheMidpointAndATapRemainsARealStroke() {
        var model = UISignaturePad()
        _ = model.beginPointer(x: 30, y: 50, in: pad, at: 1)
        let tap = model.meshes[0]
        #expect(abs((tap.map(\.x).max() ?? 0) - 21.1) < 0.00001)
        _ = model.movePointer(x: 40, y: 50, in: pad, at: 1.01)
        // Source starts at a=(20,30) and ends at(a+b)/2=(25,30).
        let mesh = model.meshes[0]
        #expect(abs((mesh.map(\.x).max() ?? 0) - 26.04) < 0.00001)
        #expect(mesh.allSatisfy { $0.x.isFinite && $0.y.isFinite })
        model.endPointer()
        #expect(model.strokeCount == 1 && !model.isDrawing)
        var tapOnly = UISignaturePad()
        _ = tapOnly.beginPointer(x: 50, y: 60, in: pad, at: 1)
        tapOnly.endPointer()
        let result = tapOnly.confirm(at: 2)
        #expect(result == .confirmed(1))
    }
    @Test func longQuadraticMovesKeepTheNativeMeshCloseToTheExportCurve() {
        var model = UISignaturePad()
        let large = Rect(0, 0, 4000, 2000)
        _ = model.beginPointer(x: 100, y: 100, in: large, at: 1)
        let diskCount = model.meshes[0].count
        _ = model.movePointer(x: 3900, y: 100, in: large, at: 1.1)
        let firstCount = model.meshes[0].count
        _ = model.movePointer(x: 3900, y: 1900, in: large, at: 1.2)
        // Skip the degenerate strip connector and the two round caps.
        let start = firstCount + 2, stop = model.meshes[0].count - 2 * (diskCount + 2)
        let edges = Array(stride(from: start, to: stop, by: 2)).map { i in
            let a = model.meshes[0][i], b = model.meshes[0][i + 1]
            return UIChartVertex((a.x + b.x) / 2, (a.y + b.y) / 2)
        }
        #expect(
            edges.count > 25, "Long corners need more resolution than the old fixed 24 subdivisions"
        )
        var maximumError = 0.0
        for index in 0..<(edges.count - 1) {
            let t = (Double(index) + 0.5) / Double(edges.count - 1), u = 1 - t
            let exact = UIChartVertex(
                u * u * 2000 + 2 * u * t * 3900 + t * t * 3900,
                u * u * 100 + 2 * u * t * 100 + t * t * 1000)
            let chord = UIChartVertex(
                (edges[index].x + edges[index + 1].x) / 2, (edges[index].y + edges[index + 1].y) / 2
            )
            maximumError = max(maximumError, hypot(exact.x - chord.x, exact.y - chord.y))
        }
        #expect(
            maximumError <= 0.126,
            "Native mesh must agree with the source quadratic within a quarter device pixel at 2x")
    }
    @Test func overflowingPointerCoordinatesDoNotPoisonStrokeHistory() {
        var model = UISignaturePad()
        let tiny = Rect(0, 0, 0.001, 100)
        _ = model.beginPointer(x: 0, y: 50, in: tiny, at: 1)
        let before = model.snapshot, mesh = model.meshes
        let rejected = model.movePointer(x: Double.greatestFiniteMagnitude, y: 50, in: tiny, at: 2)
        #expect(!rejected)
        #expect(model.snapshot == before && model.meshes == mesh && model.isDrawing)
        let accepted = model.movePointer(x: 0.0005, y: 50, in: tiny, at: 2)
        #expect(accepted)
        #expect(model.meshes.flatMap { $0 }.allSatisfy { $0.x.isFinite && $0.y.isFinite })
    }
    @Test func undoClearAndPointerCancellationKeepWholeStrokeHistory() {
        var model = UISignaturePad()
        _ = model.beginPointer(x: 30, y: 50, in: pad, at: 1)
        _ = model.movePointer(x: 40, y: 60, in: pad, at: 1.02)
        model.cancelPointer()
        let first = model.snapshot
        #expect(first.strokeCount == 1 && first.strokes[0].points.count == 2)
        _ = model.beginPointer(x: 90, y: 60, in: pad, at: 2)
        let undone = model.undo(at: 2.1)
        #expect(undone && !model.isDrawing && model.snapshot == first && model.meshes.count == 1)
        let cleared = model.clear(at: 3)
        #expect(cleared && model.strokeCount == 0 && model.meshes.isEmpty && !model.confirmed)
        let emptyUndo = model.undo(at: 4), emptyClear = model.clear(at: 4)
        #expect(!emptyUndo && !emptyClear)
    }
    @Test func normalizedHistoryResizesWithoutChangingPressureWidthsOrRegeneratingOnScroll() {
        var model = UISignaturePad()
        _ = model.beginPointer(x: 160, y: 105, in: pad, at: 1)
        model.endPointer()
        let original = model.snapshot
        #expect(original.strokes[0].points[0].x == 0.5 && original.strokes[0].points[0].y == 0.5)
        model.prepare(width: 600, height: 170)
        #expect(model.snapshot == original && model.meshes[0][0] == UIChartVertex(300, 85))
        #expect(abs((model.meshes[0].map(\.x).max() ?? 0) - 301.1) < 0.000001)
        let cached = model.meshes
        var first = DrawingList<ControlAction>(width: 640, height: 400)
        model.draw(id: "signature", in: Rect(10, 20, 600, 384), at: 2, into: &first)
        var second = DrawingList<ControlAction>(width: 640, height: 400)
        model.draw(id: "signature", in: Rect(10, -20, 600, 384), at: 2, into: &second)
        #expect(model.meshes == cached && model.snapshot == original)
        let y1 = first.commands.compactMap { command -> Double? in
            if case .triangleStrip(let vertices, _) = command { return vertices.first?.y }
            return nil
        }.first!
        let y2 = second.commands.compactMap { command -> Double? in
            if case .triangleStrip(let vertices, _) = command { return vertices.first?.y }
            return nil
        }.first!
        #expect(y1 - y2 == 40)
    }
    @Test func confirmationValidatesContentAndProducesFiniteReduceMotionAwareFeedback() {
        var model = UISignaturePad(), exports = 0
        let empty = model.confirm(
            at: 1,
            using: { _ in
                exports += 1
                return true
            })
        #expect(empty == .empty && exports == 0 && !model.confirmed)
        #expect(abs(model.pose(at: 1.07).offset + 5) < 0.00001 && model.isAnimating(at: 1.1))
        #expect(model.pose(at: 2).offset == 0 && !model.isAnimating(at: 2))
        #expect(model.pose(at: 1.07, reducedMotion: true).offset == 0)
        _ = model.beginPointer(x: 30, y: 50, in: pad, at: 3)
        model.endPointer()
        let expected = model.snapshot
        var captured: UISignaturePad.Snapshot?
        let failed = model.confirm(
            at: 4,
            using: {
                captured = $0
                return false
            })
        #expect(failed == .exportFailed && !model.confirmed && captured == expected)
        #expect(model.announcement.contains("could not be exported"))
        let confirmed = model.confirm(
            at: 5,
            using: {
                captured = $0
                return true
            })
        #expect(confirmed == .confirmed(1) && model.confirmed && captured == expected)
        #expect(model.announcement == "Signature captured. 1 stroke.")
        #expect(abs(model.pose(at: 5.2).scale - 1.015) < 0.000001 && model.isAnimating(at: 5.2))
        #expect(model.pose(at: 6).scale == 1 && !model.isAnimating(at: 6))
        #expect(
            model.pose(at: 5.2, reducedMotion: true).scale == 1
                && !model.isAnimating(at: 5.2, reducedMotion: true))
        _ = model.beginPointer(x: 60, y: 50, in: pad, at: 7)
        #expect(!model.confirmed && model.announcement.isEmpty)
    }
    @Test func sourceTouchNoneCapturesAllDirectionsAndRetainsClippedOutsidePoints() {
        var model = UISignaturePad()
        let outside = model.beginPointer(x: 0, y: 0, in: pad, at: 1)
        #expect(!outside)
        _ = model.beginPointer(x: 30, y: 50, in: pad, at: 2)
        let vertical = model.movePointer(x: 30, y: 150, in: pad, at: 2.1, kind: .touch)
        #expect(vertical && model.isDrawing)
        let capturedOutside = model.movePointer(x: -20, y: 200, in: pad, at: 2.2)
        #expect(capturedOutside && (model.strokes[0].points.last?.x ?? 0) < 0)
        let previous = model.snapshot
        let invalid = model.movePointer(x: .nan, y: 200, in: pad, at: 3)
        let backwards = model.movePointer(x: 90, y: 70, in: pad, at: 1)
        #expect(!invalid && !backwards && model.snapshot == previous)
        model.cancelPointer()
        let afterCancel = model.movePointer(x: 50, y: 70, in: pad, at: 4)
        #expect(!afterCancel && model.strokeCount == 1)
    }
    @Test func vectorDrawingIsBoundedByStrokeCountAndExposesTruthfulControls() {
        var model = UISignaturePad()
        let bounds = Rect(10, 20, 300, 214)
        var empty = DrawingList<ControlAction>(width: 320, height: 260)
        model.draw(id: "signature.pad", in: bounds, at: 1, into: &empty)
        #expect(
            empty.hits.first { $0.value == "signature.pad.canvas" }?.accessibilityLabel
                == "Signature area, draw with mouse, pen or finger")
        #expect(
            !empty.hits.contains {
                $0.value == "signature.pad.undo" || $0.value == "signature.pad.clear"
            })
        #expect(empty.hits.contains { $0.value == "signature.pad.confirm" })
        _ = model.beginPointer(x: 30, y: 50, in: pad, at: 2)
        for index in 1...200 {
            _ = model.movePointer(
                x: 30 + Double(index), y: 60 + sin(Double(index) / 10) * 20, in: pad,
                at: 2 + Double(index) * 0.01)
        }
        model.endPointer()
        var list = DrawingList<ControlAction>(width: 320, height: 260)
        model.draw(id: "signature.pad", in: bounds, at: 5, into: &list)
        #expect(
            list.commands.filter {
                if case .triangleStrip = $0 { return true }
                return false
            }.count == 1)
        #expect(list.commands.count < 30)
        #expect(
            list.hits.first { $0.value == "signature.pad.canvas" }?.accessibilityLabel
                == "Signature, 1 stroke")
        #expect(
            list.hits.contains { $0.value == "signature.pad.undo" }
                && list.hits.contains { $0.value == "signature.pad.clear" })
        #expect(list.hits.allSatisfy { bounds.contains($0.rect) })
    }
    @Test func guideFadesWithStrokeCountAndNarrowToolbarWrapsInsideItsBounds() {
        var model = UISignaturePad()
        #expect(model.guideOpacity(at: 0) == 1)
        _ = model.beginPointer(x: 30, y: 50, in: pad, at: 1)
        #expect(model.guideOpacity(at: 1.1) > 0 && model.guideOpacity(at: 1.1) < 1)
        #expect(
            model.guideOpacity(at: 2) == 0 && model.guideOpacity(at: 1, reducedMotion: true) == 0)
        _ = model.clear(at: 3)
        #expect(model.guideOpacity(at: 3.1) > 0 && model.guideOpacity(at: 3.1) < 1)
        #expect(model.guideOpacity(at: 4) == 1 && !model.isAnimating(at: 4))
        let bounds = Rect(0, 0, 180, model.height(width: 180)), layout = model.layout(in: bounds)
        #expect(layout.confirm.y > layout.undo.y && bounds.contains(layout.confirm))
        #expect(bounds.contains(layout.undo) && bounds.contains(layout.clear))
    }

    #if canImport(CoreGraphics) && canImport(ImageIO) && canImport(UniformTypeIdentifiers)
        @Test func PNGExportHasTransparentBackgroundSourceScaleAndNoCanvasChrome() throws {
            var model = UISignaturePad()
            _ = model.beginPointer(x: 60, y: 50, in: Rect(0, 0, 120, 100), at: 1)
            model.endPointer()
            let data = try UISignaturePNG.data(
                model.snapshot, width: 120, height: 100, scale: 3, ink: Ink(0.8, 0.2, 0.1))
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(image.width == 240 && image.height == 200)
            let context = try #require(
                CGContext(
                    data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                    bytesPerRow: image.width * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
                        | CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            let pixels = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
            #expect(pixels[3] == 0 && pixels[(image.width * image.height - 1) * 4 + 3] == 0)
            let center = (100 * image.width + 120) * 4
            #expect(pixels[center + 3] > 200 && pixels[center] > 150 && pixels[center + 1] < 80)
            let alphaCount = (0..<(image.width * image.height)).filter { pixels[$0 * 4 + 3] > 0 }
                .count
            #expect(
                alphaCount > 4 && alphaCount < 100,
                "Only a small signature dot should be exported, without a guide or border")
            let url = try UISignaturePNG.dataURL(
                model.snapshot, width: 120, height: 100, scale: 2, ink: Ink(0.8, 0.2, 0.1))
            #expect(url == "data:image/png;base64," + data.base64EncodedString())
        }
        @Test func PNGExportRejectsCoordinateOverflowBeforeCallingCoreGraphics() throws {
            var model = UISignaturePad()
            let canvas = Rect(0, 0, 100, 100)
            _ = model.beginPointer(x: 50, y: 50, in: canvas, at: 1)
            // A captured sample can be outside the canvas. This coordinate remains
            // finite at input size but overflows when exported at a larger size.
            _ = model.movePointer(x: Double.greatestFiniteMagnitude / 2, y: 50, in: canvas, at: 2)
            #expect(throws: UISignaturePNG.ExportError.self) {
                try UISignaturePNG.data(model.snapshot, width: 4096, height: 100, scale: 1)
            }
        }
        @Test func PNGExportRejectsUnboundedSizesAndNormalizesPositionsAtExportSize() throws {
            var model = UISignaturePad()
            _ = model.beginPointer(x: 25, y: 25, in: Rect(0, 0, 100, 100), at: 1)
            model.endPointer()
            #expect(throws: UISignaturePNG.ExportError.self) {
                try UISignaturePNG.data(model.snapshot, width: .nan, height: 100)
            }
            #expect(throws: UISignaturePNG.ExportError.self) {
                try UISignaturePNG.data(model.snapshot, width: 10_000, height: 100)
            }
            let data = try UISignaturePNG.data(model.snapshot, width: 200, height: 100, scale: 1)
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(image.width == 200 && image.height == 100)
            let context = try #require(
                CGContext(
                    data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 800,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
                        | CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 200, height: 100))
            let pixels = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
            let inkColumns = (0..<200).filter { x in
                (0..<100).contains { y in pixels[(y * 200 + x) * 4 + 3] > 0 }
            }
            #expect(
                !inkColumns.isEmpty && inkColumns.allSatisfy { $0 > 45 && $0 < 55 },
                "The normalized quarter-width point must export near x50 at width200")
        }
    #endif
}
