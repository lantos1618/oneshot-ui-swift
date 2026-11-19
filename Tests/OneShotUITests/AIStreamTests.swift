import Foundation
import Testing
import OneShotUI

@Suite("Pinned AI stream protocol") struct AIStreamTests {
    @Test func typedReducerKeepsOrderIdentifiersCapsAndImmutableInput() {
        let original = [
            UIAIMessage(id: "u", role: .user, parts: [.text(.init(text: "hello"))], status: .done)
        ]
        var messages = UIAIStream.apply(.start(messageID: "answer"), to: original)
        messages = UIAIStream.apply(.textDelta("One", id: "a"), to: messages)
        messages = UIAIStream.apply(.textDelta(" two", id: "a"), to: messages)
        messages = UIAIStream.apply(
            .source(.init(url: "https://example.com", title: "One")), to: messages)
        messages = UIAIStream.apply(.textDelta("Three", id: "a"), to: messages)
        messages = UIAIStream.apply(
            .source(.init(url: "https://example.com", title: "Duplicate")), to: messages)
        #expect(original.count == 1 && original[0].text == "hello")
        #expect(messages.last?.text == "One two\n\nThree" && messages.last?.sources.count == 1)
        #expect(messages.last?.parts.count == 3 && messages.last?.id == "answer")
        messages = UIAIStream.apply(
            .textDelta(String(repeating: "x", count: UIAIStream.partChars + 50)), to: messages)
        guard case .text(let last) = messages.last?.parts.last else {
            Issue.record("Missing text")
            return
        }
        #expect(last.text.utf16.count == UIAIStream.partChars)
        messages = UIAIStream.apply(.finish, to: messages)
        #expect(messages.last?.status == .done)
        let settled =
            messages.last?.parts.allSatisfy {
                if case .text(let p) = $0 { return p.state == .done }
                return true
            } ?? false
        #expect(settled)
    }
    @Test func toolJSONApprovalAndDeniedResultsAreFaithful() throws {
        var messages = UIAIStream.apply(
            .toolStart(id: "call", name: "calendar.createEvent"), to: [])
        messages = UIAIStream.apply(
            .toolArgsDelta(id: "call", delta: "{\"minutes\":"), to: messages)
        messages = UIAIStream.apply(.toolArgsDelta(id: "call", delta: "30}"), to: messages)
        messages = UIAIStream.apply(.toolApproval(id: "call", summary: "Book review"), to: messages)
        guard case .tool(var tool) = messages.first?.parts.first else {
            Issue.record("Missing tool")
            return
        }
        #expect(tool.args == .object(["minutes": .number(30)]) && tool.state == .awaitingApproval)
        tool.approval?.approved = false
        tool.state = .denied
        messages[0].parts[0] = .tool(tool)
        messages = UIAIStream.apply(.toolResult(id: "call", result: .bool(true)), to: messages)
        messages = UIAIStream.apply(.toolApproval(id: "call", summary: "Ask again"), to: messages)
        let deniedPart = try #require(messages.first?.parts.first)
        let denied = try #require({ () -> UIAIToolPart? in
            if case .tool(let tool) = deniedPart { return tool }
            return nil
        }())
        #expect(
            denied.state == .denied && denied.result == nil
                && denied.approval?.summary == "Book review")
    }
    @Test func sdkAliasesCustomDataAndUnknownMetadata() {
        let available = UIAIStream.chunk(
            .object([
                "type": .string("tool-input-available"), "toolCallId": .string("x"),
                "toolName": .string("lookup"), "input": .object(["n": .number(1)]),
            ]))
        #expect(available == .toolArgs(id: "x", args: .object(["n": .number(1)]), name: "lookup"))
        #expect(UIAIStream.chunk(.object(["type": .string("text-start")])) == nil)
        #expect(
            UIAIStream.chunk(
                .object(["type": .string("data-weather"), "id": .string("w"), "data": .number(20)]))
                == .data(.init(name: "weather", data: .number(20), id: "w")))
        var messages = UIAIStream.apply(
            .data(.init(name: "weather", data: .number(20), id: "w")), to: [])
        messages = UIAIStream.apply(
            .data(.init(name: "weather", data: .number(21), id: "w")), to: messages)
        #expect(messages[0].parts == [.data(.init(name: "weather", data: .number(21), id: "w"))])
    }
    @Test func SSEAcrossEveryBytePreservesUnicodeCRLFAndTermination() {
        let wire = Data(
            ": keep alive\r\ndata: {\"type\":\"text-delta\",\"delta\":\"Hello 🪼\"}\r\n\r\ndata: [DONE]\r\n\r\n"
                .utf8)
        var parser = UIAIStreamParser(), chunks: [UIAIChunk] = []
        for byte in wire { chunks += parser.feed(Data([byte])) }
        let (tail, end) = parser.finish()
        chunks += tail
        #expect(chunks == [.textDelta("Hello 🪼")] && end.terminated && end.malformed == 0)
    }
    @Test func NDJSONMalformedOversizeTruncatedAndUnreadable() {
        var parser = UIAIStreamParser(format: .ndjson, maxChars: 80)
        let chunks = parser.feed(
            Data(
                "bad\n{\"type\":\"text-delta\",\"delta\":\"kept\"}\n\(String(repeating:"z",count:100))\n"
                    .utf8))
        let (_, end) = parser.finish()
        #expect(chunks == [.textDelta("kept")] && end.truncated && end.malformed == 2)
        var empty = UIAIStreamParser()
        let (_, emptyEnd) = empty.finish()
        #expect(emptyEnd.unreadable)
        var sse = UIAIStreamParser(format: .sse)
        let first = sse.feed(Data("data: {\"type\":\"text-delta\",\n".utf8))
        let last = sse.feed(Data("data: \"delta\":\"multi\"}\n\n".utf8))
        #expect(first.isEmpty && last == [.textDelta("multi")])
    }
    @Test func boundedPartsAndErrors() throws {
        var messages: [UIAIMessage] = []
        for i in 0..<(UIAIStream.partsLimit + 10) {
            messages = UIAIStream.apply(
                .data(.init(name: "item", data: .number(Double(i)))), to: messages)
        }
        #expect(messages[0].parts.count == UIAIStream.partsLimit)
        messages = UIAIStream.apply(.error(String(repeating: "e", count: 3000)), to: [])
        let errorPart = try #require(messages.first?.parts.last)
        let text = try #require({ () -> String? in
            if case .error(let text) = errorPart { return text }
            return nil
        }())
        #expect(text.count == 2000 && messages[0].status == .error)
    }
    @Test func messagesAreCappedAndOldestMessagesAreDropped() {
        let full = (0..<2001).map { UIAIMessage(id: "m\($0)", role: .user, parts: []) }
        let capped = UIAIStream.apply(.start(messageID: "last"), to: full)
        #expect(capped.count == 2000 && capped.first?.id == "m2")
    }
}
