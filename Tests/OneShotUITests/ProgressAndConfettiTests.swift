import Foundation
import OneShotUI
import Testing

struct ProgressAndConfettiTests {
    @Test func legacyTransportOmitsNewProgressMetadata() throws {
        let legacy = Data(#"{"rect":{"x":0,"y":0,"width":56,"height":56},"action":"choose","value":"legacy"}"#.utf8)
        let restored = try JSONDecoder().decode(ControlRegion<ControlAction>.self, from: legacy)
        #expect(
            restored.accessibility.value == nil && restored.accessibility.minimum == nil
                && restored.accessibility.maximum == nil)
        #expect(restored.accessibility.role == nil && restored.acceptsInput)
    }
    @Test func progressMetadataRoundTripsWithoutExposingInput() throws {
        var progress = ControlRegion<ControlAction>(
            Rect(0, 0, 56, 56), .choose, "setup.progress",
            accessibility: .init(label: "Get set up", role: .progressbar, value: 40, minimum: 0, maximum: 100))
        let restored = try JSONDecoder().decode(ControlRegion<ControlAction>.self, from: JSONEncoder().encode(progress))
        #expect(restored.accessibility.role == .progressbar && restored.accessibility.value == 40)
        #expect(restored.accessibility.minimum == 0 && restored.accessibility.maximum == 100)
        #expect(!restored.acceptsInput && restored.accessibility.only == nil)
        progress.accessibility.enabled = true
        progress.accessibility.only = false
        #expect(!progress.acceptsInput)
    }
    @Test func ordinaryRegionsRetainExistingInputPolicyWhenNumericMetadataIsPresent() {
        var region = ControlRegion<ControlAction>(
            Rect(0, 0, 80, 32), .choose, "ordinary",
            accessibility: .init(role: .button, value: 40, minimum: 0, maximum: 100))
        #expect(region.acceptsInput)
        region.accessibility.only = true
        #expect(!region.acceptsInput)
    }
    @Test func confettiCountIsOptionalPreservesDefaultAndClampsNegativeCounts() throws {
        func burst(_ count: Int?) -> DrawingList<ControlAction> {
            var drawing = DrawingList<ControlAction>(width: 500, height: 400)
            if let count {
                UIConfetti.draw(
                    x: 250, y: 200, began: 1, at: 1.5, seed: 9, viewport: Rect(0, 0, 500, 400), count: count,
                    into: &drawing)
            } else {
                UIConfetti.draw(
                    x: 250, y: 200, began: 1, at: 1.5, seed: 9, viewport: Rect(0, 0, 500, 400), into: &drawing)
            }
            return drawing
        }
        let standard = burst(nil)
        let explicit = burst(120)
        let hundred = burst(100)
        let zero = burst(0)
        let negative = burst(-10)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(standard.commands.count == 122 && hundred.commands.count == 102)
        #expect(try encoder.encode(standard) == encoder.encode(explicit))
        #expect(zero.commands.count == 2 && negative.commands.count == 2)
        #expect([standard, explicit, hundred, zero, negative].allSatisfy { $0.hits.isEmpty })
        let standardParticles = Array(standard.commands.dropFirst().prefix(100))
        let hundredParticles = Array(hundred.commands.dropFirst().prefix(100))
        #expect(try encoder.encode(standardParticles) == encoder.encode(hundredParticles))
    }
    @Test func explicitConfettiCountStillObeysVisibilityTimeAndReducedMotionGuards() {
        for (time, reduced) in [
            (0.9, false), (2.81, false), (Double.nan, false), (Double.infinity, false), (1.5, true),
        ] {
            var drawing = DrawingList<ControlAction>(width: 300, height: 300)
            UIConfetti.draw(
                x: 150, y: 100, began: 1, at: time, viewport: Rect(0, 0, 300, 300), reduceMotion: reduced, count: 100,
                into: &drawing)
            #expect(drawing.commands.isEmpty && drawing.hits.isEmpty)
        }
    }
}
