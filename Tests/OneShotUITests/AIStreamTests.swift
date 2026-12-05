import Foundation
import OneShotUI
import Testing

@Suite("Pinned AI stream protocol") struct AIStreamTests {
    @Test func typedReducerKeepsOrderIdentifiersCapsAndImmutableInput() {
        let original = [UIAIMessage(id: "u", role: .user, parts: [.text(.init(text: "hello"))], status: .done)]
        var messages = UIAIStream.apply(.start(messageID: "answer"), to: original)
        messages = UIAIStream.apply(.textDelta("One", id: "a"), to: messages)
        messages = UIAIStream.apply(.textDelta(" two", id: "a"), to: messages)
        messages = UIAIStream.apply(.source(.init(url: "https://example.com", title: "One")), to: messages)
        messages = UIAIStream.apply(.textDelta("Three", id: "a"), to: messages)
        messages = UIAIStream.apply(.source(.init(url: "https://example.com", title: "Duplicate")), to: messages)
        #expect(original.count == 1 && original[0].text == "hello")
        #expect(messages.last?.text == "One two\n\nThree" && messages.last?.sources.count == 1)
        #expect(messages.last?.parts.count == 3 && messages.last?.id == "answer")
        messages = UIAIStream.apply(.textDelta(String(repeating: "x", count: UIAIStream.partChars + 50)), to: messages)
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
    @Test func toolJSONApprovalAndDeniedResultsAreFaithful() {
        var messages = UIAIStream.apply(.toolStart(id: "call", name: "calendar.createEvent"), to: [])
        messages = UIAIStream.apply(.toolArgsDelta(id: "call", delta: "{\"minutes\":"), to: messages)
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
        guard case .tool(let denied) = messages.first?.parts.first else {
            Issue.record("Missing tool after denial")
            return
        }
        #expect(denied.state == .denied && denied.result == nil && denied.approval?.summary == "Book review")
    }
    @Test func sdkAliasesCustomDataAndUnknownMetadata() {
        let available = UIAIStream.chunk(
            .object([
                "type": .string("tool-input-available"), "toolCallId": .string("x"), "toolName": .string("lookup"),
                "input": .object(["n": .number(1)]),
            ]))
        #expect(available == .toolArgs(id: "x", args: .object(["n": .number(1)]), name: "lookup"))
        #expect(UIAIStream.chunk(.object(["type": .string("text-start")])) == nil)
        #expect(
            UIAIStream.chunk(.object(["type": .string("data-weather"), "id": .string("w"), "data": .number(20)]))
                == .data(.init(name: "weather", data: .number(20), id: "w")))
        var messages = UIAIStream.apply(.data(.init(name: "weather", data: .number(20), id: "w")), to: [])
        messages = UIAIStream.apply(.data(.init(name: "weather", data: .number(21), id: "w")), to: messages)
        #expect(messages[0].parts == [.data(.init(name: "weather", data: .number(21), id: "w"))])
    }
    @Test func sseAcrossEveryBytePreservesUnicodeCRLFAndTermination() {
        let wire = Data(
            ": keep alive\r\ndata: {\"type\":\"text-delta\",\"delta\":\"Hello 🪼\"}\r\n\r\ndata: [DONE]\r\n\r\n".utf8)
        var parser = UIAIStreamParser()
        var chunks: [UIAIChunk] = []
        for byte in wire { chunks += parser.feed(Data([byte])) }
        let (tail, end) = parser.finish()
        chunks += tail
        #expect(chunks == [.textDelta("Hello 🪼")] && end.terminated && end.malformed == 0)
    }
    @Test func ndjsonMalformedOversizeTruncatedAndUnreadable() {
        var parser = UIAIStreamParser(format: .ndjson, maxChars: 80)
        let chunks = parser.feed(
            Data("bad\n{\"type\":\"text-delta\",\"delta\":\"kept\"}\n\(String(repeating:"z",count:100))\n".utf8))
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
    @Test func chatAndRunFramingKeepTheirLimitsDiagnosticsAndEndMarkers() {
        var chat = UIAIStreamParser(format: .sse, maxChars: 6)
        let sse = "event custom\r\nunknown: x\r\ndata: \"kept\"\r\ndata: \r\n\r\ndata:\n\ndata: [DONE]\n\n"
        #expect(chat.feed(Data(sse.utf8)) == [.textDelta("kept")])
        #expect(chat.terminated && chat.malformedLines == ["unknown: x", ""])

        let limit = UIAgentRun.Limits.lineChars
        let padding = String(repeating: " ", count: limit - 25)
        var run = UIAgentRunStreamParser()
        for byte in "\u{FEFF}".utf8 { #expect(run.append(bytes: [byte]).isEmpty) }
        let input = "data: [1,                    \ndata: \(padding)2]\n\ndata: 9\n\n"
        #expect(run.append(input) == [.number(9)] && run.mode == .sse && !run.ended)

        run = UIAgentRunStreamParser()
        #expect(run.append("1\n[DONE]\n2\n") == [.number(1), .number(2)] && !run.ended)
        chat = UIAIStreamParser(format: .ndjson, maxChars: .max)
        let ndjson = "\"kept\"\n[DONE]\n\"ignored\"\n"
        #expect(chat.feed(Data(ndjson.utf8)) == [.textDelta("kept")])
        #expect(chat.terminated && chat.malformed == 0)
    }
    @Test func boundedPartsMessagesAndErrors() {
        var messages: [UIAIMessage] = []
        for i in 0..<(UIAIStream.partsLimit + 10) {
            messages = UIAIStream.apply(.data(.init(name: "item", data: .number(Double(i)))), to: messages)
        }
        #expect(messages[0].parts.count == UIAIStream.partsLimit)
        messages = UIAIStream.apply(.error(String(repeating: "e", count: 3000)), to: [])
        guard case .error(let text) = messages.first?.parts.last else {
            Issue.record("Missing stream error part")
            return
        }
        #expect(text.count == 2000 && messages[0].status == .error)
        let full = (0..<2001).map { UIAIMessage(id: "m\($0)", role: .user, parts: []) }
        let capped = UIAIStream.apply(.start(messageID: "last"), to: full)
        #expect(capped.count == 2000 && capped.first?.id == "m2")
    }
}
