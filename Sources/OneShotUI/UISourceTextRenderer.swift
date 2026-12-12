import Foundation

public enum UISourceTextMetrics {
    public static let fontSize = 12.0
    public static let rowHeight = 20.0
    public static let inset = 12.0
    public static let tabColumns = 4

    public static func gutter(lineCount: Int, numbered: Bool) -> Double {
        numbered ? max(44, Double(String(lineCount).count) * 8 + 24) : 4
    }
}

/// Small lexical highlighter, deliberately independent of parsers or a particular UI host.
public struct UISourceHighlighter: Sendable {
    private var blockComment = false
    public let isEnabled: Bool
    private let hashComments: Bool
    private static let atoms: Set<String> = ["true", "false", "nil", "null", "None", "True", "False", "undefined"]
    private static let types: Set<String> = [
        "int", "void", "char", "bool", "float", "double", "long", "short", "unsigned", "signed", "str", "string",
        "number", "boolean", "usize", "isize", "u8", "i8", "u16", "i16", "u32", "i32", "u64", "i64", "f32", "f64",
    ]
    private static let keywords = Set(
        "FROM AS RUN COPY ADD WORKDIR CMD ENTRYPOINT ENV ARG EXPOSE USER VOLUME LABEL SHELL HEALTHCHECK ONBUILD STOPSIGNAL let var func return if else guard switch case default break continue for while in import public private internal static struct class enum actor protocol extension init throws throw try await async defer do catch true false nil null const function export type interface package main go map chan select range def lambda from as class elif except finally with pass yield None True False async await print echo then fi done esac function include services image ports volumes build command version"
            .split(separator: " ").map(String.init))

    public init(path: String?) {
        let file = path.map { URL(fileURLWithPath: $0).lastPathComponent.lowercased() } ?? ""
        let ext = path.map { URL(fileURLWithPath: $0).pathExtension.lowercased() } ?? ""
        let script = ["py", "rb", "sh", "bash", "zsh", "yaml", "yml", "toml", "dockerfile"]
        isEnabled =
            file == "dockerfile" || file == "makefile" || script.contains(ext)
            || [
                "swift", "go", "js", "jsx", "ts", "tsx", "json", "c", "h", "cpp", "cc", "hpp", "rs",
                "css", "m", "mm", "cxx",
            ].contains(ext)
        hashComments = file == "dockerfile" || file == "makefile" || script.contains(ext)
    }

    private static func stringEnd(in text: [Character], from start: Int) -> Int {
        let quote = text[start]
        var index = start + 1
        while index < text.count {
            let character = text[index]
            index += 1
            if character == quote { break }
            if character == "\\", index < text.count { index += 1 }
        }
        return index
    }

    private static func identifierInk(_ text: [Character], range: Range<Int>) -> Ink {
        let word = String(text[range])
        if atoms.contains(word) || types.contains(word) { return .source(.type) }
        if keywords.contains(word) { return .source(.keyword) }
        if text[range.lowerBound].isUppercase { return .source(.type) }
        let next = text[range.upperBound...].first { !$0.isWhitespace }
        return next == "(" ? .source(.function) : .text
    }

    public mutating func highlight(_ line: String) -> [StyledTextRun] {
        guard isEnabled else { return [StyledTextRun(line, .text)] }
        let text = Array(line)
        var runs: [StyledTextRun] = []
        var i = 0
        func append(_ start: Int, _ end: Int, _ ink: Ink) {
            guard end > start else { return }
            let value = String(text[start..<end])
            if runs.last?.ink == ink {
                runs[runs.count - 1].text += value
            } else {
                runs.append(StyledTextRun(value, ink, style: ink.role == .comment ? TextStyle(italic: true) : nil))
            }
        }
        while i < text.count {
            let start = i
            let opensComment = text[i] == "/" && i + 1 < text.count && text[i + 1] == "*"
            if blockComment || opensComment {
                let body = blockComment ? i : i + 2
                let close = (body..<text.count).first { text[$0] == "*" && $0 + 1 < text.count && text[$0 + 1] == "/" }
                i = close.map { $0 + 2 } ?? text.count
                blockComment = close == nil
                append(start, i, .source(.comment))
                continue
            }
            if (hashComments && text[i] == "#")
                || (text[i] == "/" && i + 1 < text.count && text[i + 1] == "/")
            {
                append(i, text.count, .source(.comment))
                break
            }
            if text[i] == "\"" || text[i] == "'" || text[i] == "`" {
                i = Self.stringEnd(in: text, from: start)
                append(start, i, .source(.string))
                continue
            }
            if text[i].isNumber {
                i = text[(i + 1)...].firstIndex { !$0.isNumber && !"._xXabcdefABCDEF".contains($0) } ?? text.count
                append(start, i, .source(.number))
                continue
            }
            if text[i].isLetter || text[i] == "_" || text[i] == "$" {
                i = text[(i + 1)...].firstIndex { !$0.isLetter && !$0.isNumber && $0 != "_" && $0 != "$" } ?? text.count
                append(start, i, Self.identifierInk(text, range: start..<i))
                continue
            }
            i += 1
            append(start, i, text[start].isPunctuation || text[start].isSymbol ? .source(.punctuation) : .text)
        }
        return runs
    }
}

/// Prepared once per content revision, reused while scrolling or animating chrome.
public struct UISourceTextLayout: Sendable {
    public let text: String
    public let lines: [String]
    public let starts: [Int]
    private let padding: Double
    public var height: Double { Double(lines.count) * UISourceTextMetrics.rowHeight + padding }
    public init(_ source: String, compact: Bool = false) {
        padding = compact ? 16 : 32
        text = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var visibleLines = text.components(separatedBy: "\n")
        if compact, visibleLines.count > 1, visibleLines.last == "" { visibleLines.removeLast() }
        lines = visibleLines
        var offset = 0
        var positions: [Int] = []
        positions.reserveCapacity(lines.count)
        for line in lines {
            positions.append(offset)
            offset += line.utf16.count + 1
        }
        starts = positions
    }
}

public struct UISourceTextRenderer {
    public init() {}
    public func draw<D: UISelectableDrawing>(
        text: String, path: String?, in rect: Rect, scroll: Double = 0, lineNumbers: Bool = true, into list: inout D
    ) {
        draw(
            layout: UISourceTextLayout(text), path: path, in: rect, scroll: scroll, lineNumbers: lineNumbers,
            into: &list)
    }
    public func draw<D: UISelectableDrawing>(
        layout: UISourceTextLayout, path: String?, in rect: Rect, scroll: Double = 0, lineNumbers: Bool = true,
        into list: inout D
    ) {
        guard rect.width > 0, rect.height > 0 else { return }
        let lines = layout.lines
        let lineHeight = UISourceTextMetrics.rowHeight
        let fontSize = UISourceTextMetrics.fontSize
        let offset = min(max(0, scroll), max(0, layout.height - rect.height))
        // A clipped notebook viewport can show only the trailing padding.
        let first = min(lines.count, max(0, Int(offset / lineHeight)))
        let end = min(lines.count, first + Int(ceil(rect.height / lineHeight)) + 1)
        let gutter = UISourceTextMetrics.gutter(lineCount: lines.count, numbered: lineNumbers)
        list.commands.append(.clip(rect))
        defer { list.commands.append(.unclip) }
        if lineNumbers {
            list.commands.append(.line(rect.x + gutter, rect.y, rect.x + gutter, rect.y + rect.height, 1, .line))
        }
        var lexer = UISourceHighlighter(path: path)
        var selections: [UISelectableLine] = []
        // Syntax state needs prior lines; plain terminal output doesn't. Never build
        // selection geometry for those hidden lines, or for text outside the width.
        if path != nil, first > 0 { for line in lines.prefix(first) { _ = lexer.highlight(line) } }
        let columns = max(1, Int(max(0, rect.width - gutter - 24) / (fontSize * 0.55)) + 8)
        for index in first..<end {
            let expanded = Self.expandedSelectionLine(String(lines[index].prefix(columns)))
            let line = expanded.text
            let runs = lexer.highlight(line)
            let y = rect.y + 12 + Double(index) * lineHeight - offset
            if lineNumbers {
                list.commands.append(
                    .rightText(Rect(rect.x + 4, y, gutter - 14, lineHeight), String(index + 1), fontSize, .muted, true))
            }
            list.commands.append(
                .styledText(
                    Rect(rect.x + gutter + 12, y, max(0, rect.width - gutter - 24), lineHeight), runs, fontSize, true))
            selections.append(
                UISelectableLine(
                    rect: Rect(rect.x + gutter + 12, y, max(0, rect.width - gutter - 24), lineHeight), text: line,
                    start: layout.starts[index], size: fontSize, mono: true, offsets: expanded.offsets))
        }
        list.textDocuments.append(UISelectableDocument(text: layout.text, viewport: rect, lines: selections))
    }
    public static func expandedSelectionLine(_ text: String) -> (text: String, offsets: [Int]) {
        var result = ""
        var offsets = [0]
        var original = 0
        var column = 0
        for character in text {
            let length = String(character).utf16.count
            if character == "\t" {
                let spaces = UISourceTextMetrics.tabColumns - column % UISourceTextMetrics.tabColumns
                result += String(repeating: " ", count: spaces)
                for index in 1...spaces { offsets.append(index == spaces ? original + length : original) }
                column += spaces
            } else {
                result.append(character)
                for index in 1...length { offsets.append(original + index) }
                column += 1
            }
            original += length
        }
        return (result, offsets)
    }
    public static func expandTabs(_ text: String, width: Int = UISourceTextMetrics.tabColumns) -> String {
        var result = ""
        var column = 0
        for character in text {
            if character == "\t" {
                let spaces = max(1, width) - column % max(1, width)
                result += String(repeating: " ", count: spaces)
                column += spaces
            } else {
                result.append(character)
                column += 1
            }
        }
        return result
    }
}
