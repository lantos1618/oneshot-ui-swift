import Foundation
import Testing
import OneShotUI

@Suite("Scriptless canvas preview documents") struct AICanvasPreviewTests {
    @Test func activeSubtreesHandlersAndEncodedJavascriptURLsAreRemoved() {
        let input =
            "<script>alert(1)</script><noscript>hidden</noscript><iframe src='https://bad'>bad</iframe><object>bad</object><meta http-equiv='refresh' content='0;url=https://bad'><link href='https://bad'><div onclick=\"x>y\" onpointerdown=x>Good<a href='java&#x73;cript&colon;alert(1)'>Link</a><img src='javascript:evil'></div>"
        let result = UIAICanvasPreview.sanitize(input)
        #expect(!result.html.contains("<script"))
        #expect(!result.html.contains("<iframe"))
        #expect(!result.html.contains("<meta"))
        #expect(!result.html.contains("<link"))
        #expect(!result.html.contains("onclick"))
        #expect(!result.html.contains("onpointerdown"))
        #expect(!result.html.contains("javascript"))
        #expect(!result.html.contains("java&#x73;"))
        #expect(result.html.contains("Good<a>Link</a><img>"))
        #expect(result.diagnostics.count == 2)
    }
    @Test func CSSRadioInputsLabelsAndRawStylesRemainInteractiveMarkup() {
        let source = UIAICanvasFixtures.scripts[1].code, result = UIAICanvasPreview.sanitize(source)
        #expect(result.html.contains("<input type=\"radio\" name=\"b\" id=\"mo\" checked>"))
        #expect(result.html.contains("<label for=\"yr\" class=\"y\">Yearly −20%</label>"))
        #expect(result.html.contains("#yr:checked ~ .p-mo"))
        #expect(result.diagnostics.isEmpty)
        let styles =
            "<style>.x:after{content:'<script>';color:red}</style><textarea><script>text</script></textarea>"
        #expect(UIAICanvasPreview.sanitize(styles).html == styles)
    }
    @Test func CSPStartsBeforeUserHTMLAndDefaultDisablesEveryRemoteSource() {
        let document = UIAICanvasPreview.Document(
            generation: 7, title: "Preview",
            html: "<style>@import url(https://bad);</style><img src='https://bad'>",
            in: Rect(10, 20, 300, 400))
        #expect(
            document.html.hasPrefix(
                "<!doctype html><html><head><meta http-equiv=\"Content-Security-Policy\""))
        #expect(document.csp.contains("default-src 'none'"))
        #expect(document.csp.contains("script-src 'none'"))
        #expect(document.csp.contains("img-src data: blob:;"))
        #expect(document.csp.contains("form-action 'none'"))
        #expect(document.csp.contains("base-uri 'none'"))
        #expect(document.csp.contains("connect-src 'none'"))
        #expect(!document.csp.contains(" https:"))
        #expect(document.frame == Rect(10, 20, 300, 400))
    }
    @Test func RemoteImagesAndExactGoogleFontsAreExplicitOptIns() throws {
        let urls = [
            "https://fonts.googleapis.com/css2?family=Geist",
            "https://fonts.googleapis.com.evil/css", "http://fonts.googleapis.com/css",
            "https://user@fonts.googleapis.com/css", "https://fonts.googleapis.com:123/css",
        ].compactMap(URL.init(string:))
        let document = UIAICanvasPreview.Document(
            generation: 1, title: "Preview", html: "<p>Hello</p>", in: Rect(0, 0, 300, 400),
            allowRemote: true, googleFonts: urls)
        #expect(document.csp.contains("img-src data: blob: https:"))
        #expect(document.csp.contains("style-src 'unsafe-inline' https://fonts.googleapis.com"))
        #expect(document.csp.contains("font-src https://fonts.gstatic.com"))
        #expect(!document.html.contains("googleapis.com.evil"))
        #expect(!document.html.contains("user@"))
        #expect(!document.html.contains(":123"))
    }
    @Test func previewAcknowledgmentsAndThemeChangesHaveIndependentGenerations() throws {
        var model = UIAICanvasFixtures.model()
        model.prepare(in: Rect(0, 0, 1024, 480), viewport: Rect(0, 0, 1024, 480), at: 0)
        model.setView(.preview, at: 0)
        model.prepare(in: Rect(0, 0, 1024, 480), viewport: Rect(0, 0, 1024, 480), at: 0)
        let first = try #require(model.previewDescriptor)
        model.acknowledgePreview(generation: first.generation + 1, at: 0.1)
        #expect(!model.previewReady)
        model.acknowledgePreview(generation: first.generation, at: 0.2)
        #expect(model.previewReady)
        model.setPreviewTheme(.init(dark: false), at: 0.3)
        model.prepare(in: Rect(0, 0, 1024, 480), viewport: Rect(0, 0, 1024, 480), at: 0.3)
        let second = try #require(model.previewDescriptor)
        #expect(second.generation > first.generation)
        #expect(!model.previewReady)
        #expect(second.html.contains("color-scheme:light"))
    }
    @Test func semicolonlessNumericURLReferencesMatchParsedHTMLAttributes() {
        let attrs = ["href", "src", "action", "formaction", "xlink:href"],
            values = [
                "java&#115cript:alert(1)", "jav&#x61script:alert(1)", "java&#9script:alert(1)",
                "java&#x09script:alert(1)", "java&#10script:alert(1)", "java&#13script:alert(1)",
            ]
        for attr in attrs {
            for value in values {
                let sanitized = UIAICanvasPreview.sanitize("<a \(attr)='\(value)'>Link</a>")
                #expect(sanitized.html == "<a>Link</a>")
                #expect(sanitized.diagnostics == ["Removed 1 active HTML attributes"])
            }
        }
        let safe = UIAICanvasPreview.sanitize(
            "<a href='https://example.test/java&#115cript'>Link</a>")
        #expect(safe.html.contains("href="))
        #expect(safe.diagnostics.isEmpty)
        let radios = UIAICanvasPreview.sanitize(UIAICanvasFixtures.scripts[1].code)
        #expect(radios.html.contains("#yr:checked ~ .p-mo"))
        #expect(radios.html.contains("<label for=\"yr\" class=\"y\">Yearly −20%</label>"))
        #expect(radios.diagnostics.isEmpty)
    }
}
