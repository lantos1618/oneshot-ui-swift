import Foundation
import OneShotUI
import Testing

struct AppearanceValuesTests {
    @Test func palettesRetainEverySemanticRoleAndBecomeLiteral() throws {
        let fixtures: [(UIColorTheme, [Int])] = [
            (
                .light,
                [0xfafafa, 0xffffff, 0xf4f4f5, 0xe4e4e7, 0x09090b, 0x52525b, 0x2563eb, 0xeff4ff, 0x236629, 0x813a99]
            ),
            (
                .paper,
                [0xf0eadf, 0xfffaf1, 0xece2d2, 0xc9bda7, 0x302d27, 0x645c4d, 0x8c4d21, 0xead9b9, 0x496532, 0x814565]
            ),
            (
                .glass,
                [0xe8eeed, 0xf8faf8, 0xffffff, 0x8a9ca4, 0x15252d, 0x3e5360, 0x006b9d, 0xbddbe7, 0x27622f, 0x7f3ea1]
            ),
            (
                .gruvbox,
                [0x282828, 0x32302f, 0x3c3836, 0x504945, 0xebdbb2, 0xa89984, 0x8ec07c, 0x3b4b3a, 0xb8bb26, 0xd3869b]
            ),
            (
                .mirage,
                [0x1f2430, 0x242936, 0x2b3242, 0x3d4659, 0xcccac2, 0x8a9199, 0xffcc66, 0x444132, 0xbad17a, 0xdfbfff]
            ),
            (
                .atomDark,
                [0x282c34, 0x21252b, 0x313640, 0x3e4451, 0xabb2bf, 0x7f8898, 0x61afef, 0x2b4258, 0x98c379, 0xd19a66]
            ),
        ]
        let sting: [Ink] = [
            .background, .panel, .raised, .line, .text, .muted, .accent, .selected, .syntaxString, .syntaxNumber,
        ]
        for theme in UIColorTheme.allCases {
            let base = fixtures.first(where: { $0.0 == theme })?.1.map(Ink.hex) ?? sting
            let statuses = (theme.isLight ? [0x166534, 0x92400e, 0xb91c1c] : [0x4ade80, 0xfbbf24, 0xfca5a5]).map(
                Ink.hex)
            let syntax =
                (theme.isLight
                ? [0xa3228f, 0x0f7a3d, 0x2457c5, 0xb45309, 0x0e7490, 0x8a8d99, 0x5b5e6b]
                : [0xff7ad9, 0x8be0a4, 0x7fb0ff, 0xffb86b, 0x67e8f9, 0x6b6f82, 0xabb2bf]).map(Ink.hex)
            let expected = base + statuses + [base[1], base[1]] + syntax
            try #require(theme.colors == expected && expected.count == ColorRole.allCases.count)
            for (index, role) in ColorRole.allCases.enumerated() {
                let resolved = theme.resolve(Ink(0, 0, 0, 0.4, role: role))
                var literal = expected[index]
                literal.role = nil
                literal.a *= 0.4
                #expect(resolved == literal && resolved.role == nil)
                #expect(theme.resolve(resolved) == resolved)
            }
            #expect(theme.attentionInk == .hex(theme.isLight ? 0x0879bf : 0x70bfff))
        }
        #expect(
            UIColorTheme.allCases.map(\.rawValue) == [
                "sting", "gruvbox", "mirage", "atomDark", "light", "paper", "glass",
            ])
        #expect(
            UIColorTheme.allCases.map(\.title) == [
                "Sting", "Gruvbox", "Ayu Mirage", "Atom Dark", "Light", "Paper", "Glass",
            ])
    }

    @Test func syntaxOverridesAreLimitedToOneTokenAndMode() throws {
        let data = Data(##"{"syntaxColors":{"dark":{"keyword":"#123456"}}}"##.utf8)
        var value = try JSONDecoder().decode(UIAppearanceValues.self, from: data)
        value.theme = .atomDark
        #expect(value.resolve(.source(.keyword), reduceTransparency: false) == Ink.hex(0x123456))
        #expect(value.resolve(.source(.string), reduceTransparency: false) == Ink.hex(0x8be0a4))
        value.theme = .paper
        #expect(value.resolve(.source(.keyword), reduceTransparency: false) == Ink.hex(0xa3228f))
    }

    @Test func materialAlphaOnlyAffectsSemanticSurfacesAndHonorsAccessibility() {
        var value = UIAppearanceValues()
        value.theme = .paper
        value.glass = true
        value.setGlassOpacity(0.28)
        for role in ColorRole.allCases {
            let input = Ink(0, 0, 0, 0.5, role: role)
            let alpha: Double =
                switch role {
                case .background, .panel: 0.28
                case .raised: 0.36
                case .selected: 0.85
                default: 1
                }
            #expect(abs(value.resolve(input, reduceTransparency: false).a - alpha * 0.5) < 1e-12)
            #expect(value.resolve(input, reduceTransparency: true).a == 0.5)
        }
        let literal = Ink(0.2, 0.3, 0.4, 0.6)
        #expect(value.resolve(literal, reduceTransparency: false) == literal)
        value.setGlassOpacity(0.95)
        #expect(value.resolve(.raised, reduceTransparency: false).a == 0.98)
        #expect(value.resolve(.selected, reduceTransparency: false).a == 0.95)
        value.setGlassBlurAmount(0.25)
        #expect(value.blurRadius == 10 && value.inlineBackdropBlurRadius(reduceTransparency: false) == 10)
        #expect(value.inlineBackdropBlurRadius(reduceTransparency: true) == 0)
    }

    @Test func finiteGuardsClampsAndLegacyBlurToggleKeepTheirValues() {
        var value = UIAppearanceValues()
        value.setGlassOpacity(.nan)
        #expect(value.glassOpacity == nil)
        value.glassOpacity = .infinity
        #expect(value.surfaceOpacity == 0.28)
        value.setGlassOpacity(-10)
        #expect(value.surfaceOpacity == 0.08)
        value.adjustGlassOpacity(by: 10)
        #expect(value.surfaceOpacity == 0.95)
        value.adjustGlassOpacity(by: .infinity)
        #expect(value.surfaceOpacity == 0.95)
        value.glassBlurAmount = .nan
        #expect(value.blurAmount == 1)
        value.setGlassBlurAmount(.infinity)
        #expect(value.glassBlur == nil)
        value.setGlassBlurAmount(2)
        #expect(value.blurAmount == 1 && value.glassNativeBlur == false)
        value.toggleGlassBlur()
        #expect(value.blurAmount == 0)
        value.toggleGlassBlur()
        #expect(value.blurAmount == 1)
        value.setGlassBlurAmount(0)
        value.toggleGlassBlur()
        #expect(value.blurAmount == 1 && value.glassBlurAmount == nil)
        value.textScale = 1
        value.adjustTextScale(by: 0.126)
        #expect(value.textScale == 1.13)
        value.adjustTextScale(by: -10)
        #expect(value.textScale == 0.75)
        value.adjustTextScale(by: 10)
        #expect(value.textScale == 2)
        value.adjustTextScale(by: .nan)
        #expect(value.textScale == 2)
    }

    @Test func flatSchemaDefaultsLegacyMigrationAndOptionalKeysRoundTrip() throws {
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()
        let defaults = try decoder.decode(UIAppearanceValues.self, from: Data("{}".utf8))
        #expect(defaults == UIAppearanceValues())
        #expect(defaults.displaysFPS && defaults.blurRefreshRate == .smooth && !defaults.usesNativeBlur)
        let bytes = Data(
            #"{"theme":"glass","glass":true,"rounded":false,"roundedPanes":false,"paneGap":12,"outerPadding":16,"sidebarWidth":240,"sidebarPlacement":"right","textScale":1.25,"glassBlur":false,"glassOpacity":0.61,"glassBlurAmount":0.42,"glassRefreshRate":120,"glassNativeBlur":true,"showsWindowFPS":false,"previousTheme":"mirage"}"#
                .utf8)
        var value = try decoder.decode(UIAppearanceValues.self, from: bytes)
        let original = try #require(JSONSerialization.jsonObject(with: bytes) as? NSDictionary)
        #expect(try JSONSerialization.jsonObject(with: encoder.encode(value)) as? NSDictionary == original)
        #expect(value.previousTheme == .mirage && value.usesNativeBlur && !value.displaysFPS)
        #expect(value.blurRefreshRate == .adaptive && value.blurAmount == 0)
        value.migrateLegacyGlass()
        #expect(value.theme == .mirage && value.previousTheme == nil && value.glass)
        let migrated = try decoder.decode(UIAppearanceValues.self, from: encoder.encode(value))
        #expect(migrated == value)
        var fallback = try decoder.decode(UIAppearanceValues.self, from: Data(#"{"theme":"glass"}"#.utf8))
        fallback.migrateLegacyGlass()
        #expect(fallback.theme == .light && !fallback.glass)
        fallback.selectTheme(.glass)
        #expect(fallback.theme == .light && fallback.glass)
        fallback.selectTheme(.atomDark)
        #expect(fallback.theme == .atomDark && fallback.glass)
        let object = try #require(JSONSerialization.jsonObject(with: encoder.encode(defaults)) as? [String: Any])
        #expect(
            Set(object.keys)
                == Set([
                    "theme", "glass", "rounded", "roundedPanes", "paneGap", "outerPadding", "sidebarWidth",
                    "sidebarPlacement", "textScale",
                ]))
        for key in [
            "glassBlur", "glassOpacity", "glassBlurAmount", "glassRefreshRate", "glassNativeBlur", "showsWindowFPS",
            "previousTheme",
        ] {
            let data = Data("{\"\(key)\":null}".utf8)
            #expect(try decoder.decode(UIAppearanceValues.self, from: data) == defaults)
        }
        #expect(UISidebarPlacement.left.opposite == .right && UISidebarPlacement.right.title == "Right")
        #expect(UIGlassRefreshRate.allCases.map(\.rawValue) == [30, 60, 120])
        #expect(UIGlassRefreshRate.adaptive.captureLimit(displayMaximum: 0) == 1)
        #expect(UIGlassRefreshRate.adaptive.captureLimit(displayMaximum: 144) == 120)
        #expect(UIGlassRefreshRate.adaptive.captureLimit(displayMaximum: 75) == 75)
        #expect(UIGlassRefreshRate.smooth.captureLimit(displayMaximum: 30) == 60)
    }
}
