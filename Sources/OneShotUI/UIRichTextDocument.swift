import Foundation

public struct UIRichTextRange:Equatable,Sendable {
    public var location:Int,length:Int
    public init(_ location:Int=0,_ length:Int=0) {self.location=location;self.length=length}
    public var nsRange:NSRange {NSRange(location:max(0,location),length:max(0,length))}
    public func clamped(in text:String)->Self {
        let count=text.utf16.count;var start=min(count,max(0,location)),end=min(count,start+min(count-start,max(0,length)))
        while start>0,Range(NSRange(location:start,length:0),in:text)==nil {start-=1}
        while end<count,Range(NSRange(location:end,length:0),in:text)==nil {end+=1}
        return Self(start,end-start)
    }
}
public struct UIRichTextMarks:Equatable,Sendable {
    public var bold=false,italic=false,underline=false,strike=false,code=false
    public var href:String?
    public init(bold:Bool=false,italic:Bool=false,underline:Bool=false,strike:Bool=false,code:Bool=false,href:String?=nil) {
        self.bold=bold;self.italic=italic;self.underline=underline;self.strike=strike;self.code=code;self.href=UIRichTextHTML.safeHref(href)
    }
}
public struct UIRichTextRun:Equatable,Sendable {
    public var text:String,marks:UIRichTextMarks
    public init(_ text:String,marks:UIRichTextMarks = .init()) {self.text=text;self.marks=marks}
}
public struct UIRichTextBlock:Equatable,Sendable {
    public enum Kind:String,Sendable {case paragraph,h2,h3,unorderedListItem,orderedListItem,blockquote,pre}
    public var kind:Kind,runs:[UIRichTextRun]
    public init(_ kind:Kind = .paragraph,runs:[UIRichTextRun]=[]) {self.kind=kind;self.runs=runs}
    public var text:String {runs.map(\.text).joined()}
}
/// Portable attributed document. Selection offsets use UTF-16, the same unit
/// AppKit's NSTextStorage uses. Original sanitized HTML survives initialization;
/// mutations emit canonical allowlisted HTML from the typed blocks and marks.
public struct UIRichTextDocument:Equatable,Sendable {
    public private(set) var blocks:[UIRichTextBlock]
    private var originalHTML:String?
    private var explicitBlocks=false
    public init(html:String="") {
        let nodes=UIRichTextHTML.parse(html);originalHTML=UIRichTextHTML.serialize(nodes);blocks=[]
        func hasBlocks(_ nodes:[UIRichTextHTML.Node])->Bool {nodes.contains{node in if case .element(let tag,_,let children)=node {return ["p","h2","h3","ul","ol","li","blockquote","pre"].contains(tag) || hasBlocks(children)};return false}}
        explicitBlocks=hasBlocks(nodes)
        var pending:[UIRichTextRun]=[]
        func append(_ text:String,_ marks:UIRichTextMarks) {guard !text.isEmpty else{return};if pending.last?.marks==marks {pending[pending.count-1].text+=text} else {pending.append(.init(text,marks:marks))}}
        func flush(_ kind:UIRichTextBlock.Kind = .paragraph,force:Bool=false) {
            if kind != .pre {
                while !pending.isEmpty,pending[0].text.first==" " {pending[0].text.removeFirst();if pending[0].text.isEmpty {pending.removeFirst()}}
                while !pending.isEmpty,pending[pending.count-1].text.last==" " {pending[pending.count-1].text.removeLast();if pending[pending.count-1].text.isEmpty {pending.removeLast()}}
            }
            if force || !pending.isEmpty {blocks.append(.init(kind,runs:pending));pending=[]}
        }
        func walk(_ nodes:[UIRichTextHTML.Node],marks:UIRichTextMarks,list:UIRichTextBlock.Kind?=nil,inherited:UIRichTextBlock.Kind?=nil,inBlock:Bool=false) {
            for node in nodes {switch node {case .text(let text):
                if !inBlock,pending.isEmpty,text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {continue}
                var value=inherited == .pre ? text.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n").replacingOccurrences(of:"\n",with:"\u{2028}"):text.replacingOccurrences(of:"[\\t\\n\\r\\f ]+",with:" ",options:.regularExpression)
                if inherited != .pre,pending.last?.text.last==" ",value.first==" " {value.removeFirst()};append(value,marks)
            case .element(let tag,let href,let children):
                var next=marks
                switch tag {case "b","strong":next.bold=true;case "i","em":next.italic=true;case "u":next.underline=true;case "s":next.strike=true;case "code":next.code=true;case "a":next.href=href;default:break}
                if tag=="br" {append("\u{2028}",marks)}
                else if tag=="ul" || tag=="ol" {flush();walk(children,marks:next,list:tag=="ul" ? .unorderedListItem:.orderedListItem,inherited:inherited);flush()}
                else if ["p","h2","h3","li","blockquote","pre"].contains(tag) {
                    flush();let kind:UIRichTextBlock.Kind=tag=="li" ? (list ?? .unorderedListItem):(inherited ?? UIRichTextBlock.Kind(rawValue:tag) ?? .paragraph)
                    let before=blocks.count;walk(children,marks:next,list:list,inherited:kind == .blockquote || kind == .pre ? kind:inherited,inBlock:true);flush(kind,force:blocks.count==before || !pending.isEmpty)
                } else {walk(children,marks:next,list:list,inherited:inherited,inBlock:inBlock)}
            }}
        }
        walk(nodes,marks:.init());flush();if blocks.isEmpty {blocks=[.init()]}
    }
    public init(blocks:[UIRichTextBlock]) {self.blocks=blocks.isEmpty ? [.init()]:blocks;originalHTML=nil;explicitBlocks=true}
    public var plainText:String {blocks.map(\.text).joined(separator:"\n")}
    public var wordCount:Int {plainText.split(whereSeparator:{$0.isWhitespace}).count}
    public var readMinutes:Int {max(1,Int((Double(wordCount)/220).rounded()))}
    public var isEmpty:Bool {plainText.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && !blocks.contains{[.h2,.h3,.unorderedListItem,.orderedListItem,.blockquote,.pre].contains($0.kind)}}
    public var html:String {
        if let originalHTML {return originalHTML}
        func run(_ run:UIRichTextRun,pre:Bool)->String {
            var value=UIRichTextHTML.escape(run.text).replacingOccurrences(of:"\u{2028}",with:pre ? "\n":"<br>")
            for (enabled,tag) in [(run.marks.code,"code"),(run.marks.strike,"s"),(run.marks.underline,"u"),(run.marks.italic,"i"),(run.marks.bold,"b")] where enabled {value="<\(tag)>\(value)</\(tag)>"}
            if let href=UIRichTextHTML.safeHref(run.marks.href) {value="<a href=\"\(UIRichTextHTML.escape(href))\">\(value)</a>"};return value
        }
        var output="",list:String?
        for block in blocks {
            let current=block.kind == .unorderedListItem ? "ul":(block.kind == .orderedListItem ? "ol":nil)
            if current != list {if let list {output+="</\(list)>"};if let current {output+="<\(current)>"};list=current}
            let tag=current == nil ? (block.kind == .paragraph ? "p":block.kind.rawValue):"li"
            output+="<\(tag)>"+block.runs.map{run($0,pre:block.kind == .pre)}.joined()+"</\(tag)>"
        }
        if let list {output+="</\(list)>"};return output
    }
    public func blockRanges()->[UIRichTextRange] {var at=0;return blocks.map{block in defer{at+=block.text.utf16.count+1};return .init(at,block.text.utf16.count)}}
    public func marks(at offset:Int)->UIRichTextMarks {
        let ranges=blockRanges(),offset=min(plainText.utf16.count,max(0,offset))
        for (i,range) in ranges.enumerated() where offset<=range.location+range.length {var at=range.location;for run in blocks[i].runs {let end=at+run.text.utf16.count;if offset<end || offset==end && end==range.location+range.length {return run.marks};at=end};return .init()};return .init()
    }
    public func marks(in proposed:UIRichTextRange)->UIRichTextMarks {
        let range=proposed.clamped(in:plainText);guard range.length>0 else{return marks(at:range.location)}
        var selected:[UIRichTextMarks]=[]
        for (index,block) in blockRanges().enumerated() {let start=max(block.location,range.location),end=min(block.location+block.length,range.location+range.length);if end>start {selected += Self.slice(blocks[index].runs,.init(start-block.location,end-start)).map(\.marks)}}
        guard !selected.isEmpty else{return marks(at:range.location)}
        var result=marks(at:range.location)
        result.bold=selected.allSatisfy(\.bold);result.italic=selected.allSatisfy(\.italic);result.underline=selected.allSatisfy(\.underline);result.strike=selected.allSatisfy(\.strike)
        return result
    }
    static func slice(_ runs:[UIRichTextRun],_ range:UIRichTextRange)->[UIRichTextRun] {
        var output:[UIRichTextRun]=[],at=0
        for run in runs {let end=at+run.text.utf16.count,start=max(at,range.location),stop=min(end,range.location+range.length);if stop>start {let r=UIRichTextRange(start-at,stop-start).clamped(in:run.text);if let value=Range(r.nsRange,in:run.text) {output.append(.init(String(run.text[value]),marks:run.marks))}};at=end};return output
    }
    public mutating func transformMarks(in proposed:UIRichTextRange,_ transform:(inout UIRichTextMarks)->Void) {
        let range=proposed.clamped(in:plainText);guard range.length>0 else{return};let ranges=blockRanges()
        for index in blocks.indices {let block=ranges[index],start=max(block.location,range.location),end=min(block.location+block.length,range.location+range.length);guard end>start else{continue}
            let local=UIRichTextRange(start-block.location,end-start),runs=blocks[index].runs
            var middle=Self.slice(runs,local);for j in middle.indices {transform(&middle[j].marks);middle[j].marks.href=UIRichTextHTML.safeHref(middle[j].marks.href)}
            blocks[index].runs=Self.slice(runs,.init(0,local.location))+middle+Self.slice(runs,.init(local.location+local.length,block.length-local.location-local.length))
        };originalHTML=nil
    }
    public mutating func transformBlocks(in proposed:UIRichTextRange,_ transform:(inout UIRichTextBlock.Kind)->Void) {
        let range=proposed.clamped(in:plainText),ranges=blockRanges()
        for index in blocks.indices {let block=ranges[index];if range.location<=block.location+block.length && (range.length==0 ? range.location>=block.location:range.location+range.length>block.location) {transform(&blocks[index].kind)}};originalHTML=nil
    }
    public mutating func replace(_ proposed:UIRichTextRange,with fragment:UIRichTextDocument,preservingDestinationKind:Bool=false)->UIRichTextRange {
        let range=proposed.clamped(in:plainText),ranges=blockRanges(),end=range.location+range.length
        let first=ranges.lastIndex(where:{$0.location<=range.location}) ?? 0,last=ranges.lastIndex(where:{$0.location<=end}) ?? 0
        let prefix=Self.slice(blocks[first].runs,.init(0,range.location-ranges[first].location))
        let suffix=Self.slice(blocks[last].runs,.init(end-ranges[last].location,ranges[last].location+ranges[last].length-end))
        var inserted=fragment.blocks
        if preservingDestinationKind || !fragment.explicitBlocks {inserted[0].kind=blocks[first].kind}
        inserted[0].runs=prefix+inserted[0].runs;inserted[inserted.count-1].runs+=suffix
        blocks.replaceSubrange(first...last,with:inserted);originalHTML=nil
        return .init(range.location+fragment.plainText.utf16.count,0)
    }
    public static func plain(_ text:String,marks:UIRichTextMarks = .init())->Self {
        var result=Self(blocks:text.components(separatedBy:"\n").map{.init(runs:[.init($0,marks:marks)])});result.explicitBlocks=false;return result
    }
}
