import Foundation
import Testing
import OneShotUI

struct BackdropLayoutTests {
    func layout(
        _ rect: Rect = Rect(300, 200, 180, 104), radius: Double = 20, opacity: Double = 1,
        blur: Double = 8, clip: Rect? = nil
    ) -> UIBackdropLayout? {
        .init(
            rect: rect, cornerRadius: radius, opacity: opacity, blurRadius: blur,
            logicalWidth: 1000, logicalHeight: 700, pixelWidth: 2000, pixelHeight: 1400, clip: clip)
    }
    @Test func cropIsPaddedBucketedAndEntirelyInsideTheScene() throws {
        let p = try #require(layout())
        #expect(p.sigma == 16 && p.scaleX == 2 && p.scaleY == 2)
        #expect(p.cropWidth % 64 == 0 && p.cropHeight % 64 == 0)
        #expect(p.cropX <= 600 - 66 && p.cropY <= 400 - 66)
        #expect(p.cropX + p.cropWidth >= 960 + 66 && p.cropY + p.cropHeight >= 608 + 66)
        #expect(
            p.cropX >= 0 && p.cropY >= 0 && p.cropX + p.cropWidth <= 2000
                && p.cropY + p.cropHeight <= 1400)
    }
    @Test func clippedEffectStillSamplesSceneOutsideItsParentClip() throws {
        let clip = Rect(350, 220, 30, 30), p = try #require(layout(clip: clip))
        #expect(p.cropX < 700 && p.cropY < 440)
        #expect(p.cropX + p.cropWidth > 760 && p.cropY + p.cropHeight > 500)
        #expect(p.rect == Rect(300, 200, 180, 104))
    }
    @Test func edgeBucketsContainNoUninitializedPixels() throws {
        for r in [Rect(-10, -10, 100, 80), Rect(960, 670, 100, 80), Rect(0, 0, 1000, 700)] {
            let p = try #require(layout(r, blur: 40))
            #expect(p.cropX >= 0 && p.cropY >= 0 && p.cropWidth > 0 && p.cropHeight > 0)
            #expect(p.cropX + p.cropWidth <= 2000 && p.cropY + p.cropHeight <= 1400)
        }
    }
    @Test func inertOrInvalidMaterialsNeverRequestASnapshot() {
        #expect(layout(opacity: 0) == nil && layout(blur: 0) == nil)
        #expect(layout(Rect(2000, 2000, 100, 100)) == nil && layout(clip: Rect(0, 0, 1, 1)) == nil)
        #expect(layout(Rect(.nan, 0, 100, 100)) == nil && layout(blur: .infinity) == nil)
        #expect(layout(blur: 1e-300) == nil)
        #expect(layout(Rect(0, 0, 0, 100)) == nil)
    }
    @Test func physicalAxesAndExtremeSettingsRemainFiniteAndBounded() throws {
        let p = try #require(
            UIBackdropLayout(
                rect: Rect(10, 10, 80, 60), cornerRadius: 1000, opacity: 3, blurRadius: 1000,
                logicalWidth: 100, logicalHeight: 100, pixelWidth: 1000, pixelHeight: 500))
        #expect(p.scaleX == 10 && p.scaleY == 5 && p.sigma == 128)
        #expect(p.cornerRadius == 30 && p.opacity == 1)
        #expect(
            UIBackdropLayout(
                rect: Rect(0, 0, 1, 1), cornerRadius: 0, opacity: 1, blurRadius: 1, logicalWidth: 1,
                logicalHeight: 1, pixelWidth: 0, pixelHeight: 1) == nil)
    }
    @Test func nearbyPopupFramesReuseBucketDimensions() throws {
        let a = try #require(layout(Rect(300, 200, 178, 102))),
            b = try #require(layout(Rect(301, 201, 179, 103)))
        #expect(a.cropWidth == b.cropWidth && a.cropHeight == b.cropHeight)
    }
    @Test func materialCommandsSurviveTransportAndGeometricComposition() throws {
        let commands: [DrawCommand] = [.backdrop(Rect(10, 20, 100, 60), 8, 0.5)]
        let copy = try JSONDecoder().decode(
            [DrawCommand].self, from: JSONEncoder().encode(commands))
        var source = DrawingList<ControlAction>(width: 200, height: 200)
        source.commands = copy
        var output = DrawingList<ControlAction>(width: 400, height: 400)
        UIFeedbackDrawing.append(
            source, dx: 5, dy: 7, scale: 2, opacity: 0.5, clip: Rect(0, 0, 400, 400), into: &output)
        #expect(
            output.commands.contains {
                if case .backdrop(let r, let radius, let opacity) = $0 {
                    return r == Rect(25, 47, 200, 120) && radius == 16 && opacity == 0.25
                }
                return false
            })
    }
}
