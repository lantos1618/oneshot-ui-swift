import Foundation
import Testing
import OneShotUI

struct InlineMathMarkupTests {
    @Test func extractsOrderedFormulasAndKeepsExactCopySource() {
        let parsed = UIInlineMathMarkup.inline(#"Energy $E=mc^2$ then \( \sqrt{x} \)."#)
        #expect(parsed.text == "Energy \u{fffc} then \u{fffc}.")
        #expect(parsed.formulas.map(\.source) == ["E=mc^2", #" \sqrt{x} "#])
        #expect(parsed.formulas.map(\.raw) == ["$E=mc^2$", #"\( \sqrt{x} \)"#])
    }
    @Test func codeSpansProtectMathAcrossDifferentTickCounts() {
        let source = #"`$x$` and `` `$y$` `` then $z$"#
        let parsed = UIInlineMathMarkup.inline(source)
        #expect(parsed.text == "`$x$` and `` `$y$` `` then \u{fffc}")
        #expect(parsed.formulas.map(\.source) == ["z"])
        #expect(UIInlineMathMarkup.inline("`$x$").formulas.isEmpty)
    }
    @Test func escapesCurrencyWhitespaceAndUnclosedDelimitersRemainLiteral() {
        for source in [
            #"Price: $5 and $10."#, #"Price range: $3.50–$5.00."#, #"Escaped \$x\$"#,
            #"Escaped \\(x\)"#, "$ x$", "$x $", "$x$2", "$x", #"\(x"#, "$x\ny$",
        ] {
            let parsed = UIInlineMathMarkup.inline(source)
            #expect(parsed.text == source)
            #expect(parsed.formulas.isEmpty)
        }
    }
    @Test func escapedCloserStaysInsideFormulaAndSlashMathAllowsSpaces() {
        let parsed = UIInlineMathMarkup.inline(#"Cost $\text{\$5}+x$ and \( x \)."#)
        #expect(parsed.text == "Cost \u{fffc} and \u{fffc}.")
        #expect(parsed.formulas.map(\.source) == [#"\text{\$5}+x"#, " x "])
        #expect(parsed.formulas.map(\.raw) == [#"$\text{\$5}+x$"#, #"\( x \)"#])
    }
    @Test func formulaValuesArePublicAndSendable() {
        func transferred<T: Sendable>(_ value: T) -> T { value }
        let formula = transferred(UIInlineMathMarkup.Formula(source: "x", raw: "$x$"))
        #expect(formula.source == "x" && formula.raw == "$x$")
    }
}

struct LinkTargetTests {
    @Test func acceptedSchemesRetainFoundationURLNormalization() {
        for source in [
            "https://example.com/a%20b?q=1#anchor", "http://example.com/path",
            "mailto:hello@example.com", "HTTPS://example.com/café",
        ] {
            #expect(UILinkTarget.safeLink(source) == URL(string: source)?.absoluteString)
            #expect(UILinkTarget.safeLink(source) != nil)
        }
    }
    @Test func rejectsSchemesThatCannotReachTheLinkOpener() {
        for source in [
            "javascript:alert(1)", "data:text/plain,hello", "file:///tmp/example",
            "ftp://example.com",
            "/relative", "//example.com", "example.com", "",
        ] {
            #expect(UILinkTarget.safeLink(source) == nil)
        }
    }
}

#if canImport(CoreText)
    struct InlineMarkdownTests {
        @Test func stylesPreserveCallerInkBoldAndInlinePresentationIntents() throws {
            let runs = UIInlineMarkdown.parse("plain **strong** *emphasis* `code`", ink: .muted)
            #expect(runs.map(\.text).joined() == "plain strong emphasis code")
            let strong = try #require(runs.first { $0.text == "strong" })
            let emphasis = try #require(runs.first { $0.text == "emphasis" })
            let code = try #require(runs.first { $0.text == "code" })
            #expect(strong.style?.bold == true)
            #expect(emphasis.style?.italic == true)
            #expect(code.style?.code == true)
            #expect(runs.allSatisfy { $0.ink == .muted })
            #expect(
                UIInlineMarkdown.parse("plain *emphasis*", bold: true).allSatisfy {
                    $0.style?.bold == true
                })
        }
        @Test func safeLinksGainAccentAndUnsafeLinksKeepTextAndCallerInk() throws {
            let runs = UIInlineMarkdown.parse(
                "[web](https://example.com) [email](mailto:hello@example.com) [unsafe](javascript:alert)",
                ink: .muted)
            #expect(runs.map(\.text).joined() == "web email unsafe")
            for text in ["web", "email"] {
                let run = try #require(runs.first { $0.text == text })
                #expect(run.ink == .accent)
                #expect(
                    run.style?.link
                        == UILinkTarget.safeLink(
                            text == "web" ? "https://example.com" : "mailto:hello@example.com"))
            }
            let unsafe = try #require(runs.first { $0.text == "unsafe" })
            #expect(unsafe.style?.link == nil && unsafe.ink == .muted)
        }
        @Test func whitespaceEscapesAndCodeContentSurviveParsing() throws {
            let runs = UIInlineMarkdown.parse(#"  \*literal\*  `$x$`"# + "\nend  ")
            #expect(runs.map(\.text).joined() == "  *literal*  $x$\nend  ")
            #expect(try #require(runs.first { $0.text == "$x$" }).style?.code == true)
        }
        @Test func utf16SlicesCrossRunsAndPreserveStylesWithoutComposedCharacterExpansion() {
            let first = StyledTextRun("A🐝", .muted, style: TextStyle(bold: true))
            let second = StyledTextRun(
                "e\u{301}Z", .accent, style: TextStyle(italic: true, link: "https://example.com"))
            let runs = [first, second]
            let sliced = UIInlineMarkdown.slice(runs, range: NSRange(location: 1, length: 4))
            #expect(sliced.map(\.text) == ["🐝", "e\u{301}"])
            #expect(sliced.map(\.style) == runs.map(\.style))
            #expect(sliced.map(\.ink) == runs.map(\.ink))
            #expect(
                UIInlineMarkdown.slice(runs, range: NSRange(location: 3, length: 1)).map(\.text)
                    == ["e"])
            #expect(
                UIInlineMarkdown.slice(runs, range: NSRange(location: 5, length: 100)).map(\.text)
                    == ["Z"])
            #expect(UIInlineMarkdown.slice(runs, range: NSRange(location: 10, length: 2)).isEmpty)
            #expect(UIInlineMarkdown.slice(runs, range: NSRange(location: 0, length: 0)).isEmpty)
            #expect(UIInlineMarkdown.slice([], range: NSRange(location: 0, length: 2)).isEmpty)
        }
    }
#endif
