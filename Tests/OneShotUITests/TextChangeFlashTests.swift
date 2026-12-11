import Foundation
import Testing

@testable import OneShotUI

struct TextChangeFlashTests {
    private func highlighted(_ flash: UITextChangeFlash, at time: Double) -> [String] {
        flash.highlights(at: time).map { (flash.text as NSString).substring(with: $0.range) }
    }

    @Test func additionsAndRevisionsFlashOnlyChangedWords() {
        var flash = UITextChangeFlash()
        flash.update("Move the meeting to three", at: 0)
        flash.update("Move our meeting to four", at: 1)
        #expect(highlighted(flash, at: 1) == ["our", "four"])
        flash.update("Move our meeting to four tomorrow", at: 2)
        #expect(highlighted(flash, at: 2) == ["tomorrow"])
        flash.update("Move our meeting to four", at: 3)
        #expect(flash.highlights(at: 3).isEmpty)
    }

    @Test func unchangedUpdatesDoNotRestartAndNewWordsKeepIndependentClocks() {
        var flash = UITextChangeFlash()
        flash.update("hello", at: 0)
        flash.update("hello", at: 0.04)
        #expect(abs(flash.highlights(at: 0.05)[0].amount - 0.5) < 1e-8)
        flash.update("hello world", at: 0.05)
        #expect(highlighted(flash, at: 0.1) == ["world"])
        #expect(flash.highlights(at: 0.15).isEmpty)
        flash.update("hello world", at: 1)
        #expect(flash.highlights(at: 1).isEmpty)
    }

    @Test func unicodePunctuationAndRepeatedWordsKeepValidUTF16Ranges() {
        var flash = UITextChangeFlash()
        flash.update("go go café 👩🏽‍💻", at: 0)
        flash.update("go go café! 👩🏽‍💻 tomorrow", at: 1)
        #expect(highlighted(flash, at: 1) == ["café!", "tomorrow"])
        let full = NSRange(location: 0, length: flash.text.utf16.count)
        let runs = flash.runs(in: full, at: 1, base: .text, accent: .accent)
        #expect(runs.map(\.text).joined() == flash.text)
        #expect(
            runs.filter { $0.ink == UIBinaryPalette.mix(.text, .accent, 1) }
                .map(\.text) == ["café!", "tomorrow"])
        let settled = flash.runs(in: full, at: 1.1, base: .text, accent: .accent)
        #expect(settled == [.init(flash.text, .text)])
    }

    @Test func reducedMotionClearsExistingFlashAndSessionResetStartsFresh() {
        var flash = UITextChangeFlash()
        flash.update("hello", at: 0)
        flash.update("hello", at: 0.01, reducedMotion: true)
        #expect(flash.highlights(at: 0.01).isEmpty)
        flash.update("hello world", at: 0.02, reducedMotion: true)
        #expect(flash.highlights(at: 0.02).isEmpty)
        flash.update("", at: 1)
        flash.update("hello", at: 2)
        #expect(highlighted(flash, at: 2) == ["hello"])
    }
}
