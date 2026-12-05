#if canImport(AppKit)
    import AppKit
    import Testing
    @testable import OneShotUI

    struct IconSymbolTests {
        @Test func everySymbolNameResolvesAndOnlyHandDrawnIconsHaveNone() {
            let drawn = IconName.allCases.filter { $0.systemSymbolName == nil }
            #expect(drawn == [.spinner, .confetti, .rocket])
            let missing = IconName.allCases.compactMap { icon in
                icon.systemSymbolName.flatMap {
                    NSImage(systemSymbolName: $0, accessibilityDescription: nil) == nil ? $0 : nil
                }
            }
            #expect(missing.isEmpty, "Unknown SF Symbols: \(missing)")
        }
    }
#endif
