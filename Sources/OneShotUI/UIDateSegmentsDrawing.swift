import Foundation

extension UIDateSegments {
    struct Prepared:Sendable {var width,font,height,contentWidth,totalWidth,trailingWidth:Double;var coarse:Bool,icon:IconName?,suffix:String?;var widths:[Segment:Double],literalWidths:[String:Double];var signature:String}
    public struct Literal:Sendable {public let text:String,frame:Rect}
    public struct Layout:Sendable {public let bounds,content:Rect;public let segments:[Segment:Rect],literals:[Literal];public let icon,suffix:Rect?}
    public struct EditorPresentation:Sendable {
        public let segment:Segment,id:String,frame:Rect,fontSize:Double,text:String,placeholder:String,selection:NSRange,label:String,minimum:Int,maximum:Int,value:Int?,valueText:String,disabled:Bool,readOnly:Bool,required:Bool,invalid:Bool
    }
    private var metricSignature:String {shown.map{$0.rawValue+":"+(displayText($0).isEmpty ? "empty":"filled")}.joined(separator:"|")}
    mutating func refreshMetricsIfNeeded() {guard let p=prepared,p.signature != metricSignature else{return};prepare(width:p.width,coarse:p.coarse,icon:p.icon,suffix:p.suffix,trailingWidth:p.trailingWidth)}
    /// Measurement occurs only when width/configuration/coarse/font/placeholder state changes.
    public mutating func prepare(width:Double,coarse:Bool=false,icon:IconName?=nil,suffix:String?=nil,trailingWidth:Double=0) {
        let width=max(0,width.isFinite ? width:0),font=coarse ? 16.0:13.0,signature=metricSignature
        if let p=prepared,p.width==width,p.coarse==coarse,p.icon==icon,p.suffix==suffix,p.trailingWidth==trailingWidth,p.signature==signature {return}
        var widths:[Segment:Double]=[:],literalWidths:[String:Double]=[:]
        for t in shown {let text=displayText(t).isEmpty ? placeholder(t):(t == .year ? "0000":t == .dayPeriod ? "am":"00");widths[t]=max(24,UIFeedbackText.width(text,size:font)+4)}
        for s in ["/",", ",":"," "] {literalWidths[s]=UIFeedbackText.width(s,size:font)}
        let suffixWidth=suffix.map{UIFeedbackText.width($0,size:12)} ?? 0,available=max(0,width-20-(icon == nil ? 0:23)-(suffix == nil ? 0:suffixWidth+8)-max(0,trailingWidth))
        var total=widths.values.reduce(0,+);if configuration.showDate {total+=2*(literalWidths["/"] ?? 0)};if let g=configuration.granularity,g != .day {if configuration.showDate {total+=literalWidths[", "] ?? 0};if g != .hour {total+=literalWidths[":"] ?? 0};if g == .second {total+=literalWidths[":"] ?? 0};if configuration.hourCycle==12 {total+=literalWidths[" "] ?? 0}}
        prepared = .init(width:width,font:font,height:coarse ? 40:36,contentWidth:available,totalWidth:total,trailingWidth:max(0,trailingWidth),coarse:coarse,icon:icon,suffix:suffix,widths:widths,literalWidths:literalWidths,signature:signature);layoutRevision+=1;scrollOffset=min(max(0,total-available),max(0,scrollOffset));revealFocused()
    }
    public var height:Double {prepared?.height ?? 36}
    public var fontSize:Double {prepared?.font ?? 13}
    private func template()->[(Segment?,String)] {var a:[(Segment?,String)]=[];if configuration.showDate {a=[(.day,""),(nil,"/"),(.month,""),(nil,"/"),(.year,"")]};if let g=configuration.granularity,g != .day {if configuration.showDate {a.append((nil,", "))};a.append((.hour,""));if g != .hour {a += [(nil,":"),(.minute,"")]};if g == .second {a += [(nil,":"),(.second,"")]};if configuration.hourCycle==12 {a += [(nil," "),(.dayPeriod,"")]}};return a}
    mutating func revealFocused() {guard let p=prepared,let focused else{return};var x=0.0;for (t,s) in template() {let w=t.flatMap{p.widths[$0]} ?? p.literalWidths[s] ?? 0;if t==focused {if x<scrollOffset {scrollOffset=x};if x+w>scrollOffset+p.contentWidth {scrollOffset=x+w-p.contentWidth};scrollOffset=min(max(0,p.totalWidth-p.contentWidth),max(0,scrollOffset));return};x+=w}}
    public mutating func scroll(by delta:Double)->Bool {guard delta.isFinite,let p=prepared else{return false};let n=min(max(0,p.totalWidth-p.contentWidth),max(0,scrollOffset+delta));guard n != scrollOffset else{return false};scrollOffset=n;return true}
    public func geometry(in rect:Rect)->Layout? {guard let p=prepared else{return nil};let dx=shakeOffset,x=rect.x+12+dx+(p.icon == nil ? 0:23),content=Rect(x,rect.y+(rect.height-24)/2,p.contentWidth,24);var cursor=x-scrollOffset,segments:[Segment:Rect]=[:],literals:[Literal]=[]
        for (t,s) in template() {let w=t.flatMap{p.widths[$0]} ?? p.literalWidths[s] ?? 0,r=Rect(cursor,content.y,w,24);if let t {segments[t]=r} else {literals.append(.init(text:s,frame:r))};cursor+=w}
        let icon=p.icon.map{_ in Rect(rect.x+12+dx,rect.y+(rect.height-15)/2,15,15)},suffix=p.suffix.map{_ in Rect(x+p.contentWidth+8,rect.y+(rect.height-20)/2,max(0,rect.x+rect.width-8-p.trailingWidth-(x+p.contentWidth+8)),20)}
        return .init(bounds:Rect(rect.x+dx,rect.y,rect.width,rect.height),content:content,segments:segments,literals:literals,icon:icon,suffix:suffix)
    }
    public func nativeEditors(id:String,in rect:Rect)->[EditorPresentation] {guard let g=geometry(in:rect) else{return []};return shown.compactMap{t in guard let frame=g.segments[t] else{return nil};let text=displayText(t),r=range(for:t);return .init(segment:t,id:id+"."+t.rawValue,frame:frame,fontSize:fontSize,text:text,placeholder:placeholder(t),selection:NSRange(location:0,length:text.utf16.count),label:label(for:t),minimum:r.lowerBound,maximum:r.upperBound,value:values[t],valueText:text.isEmpty ? "Empty":text,disabled:disabled,readOnly:readOnly,required:required,invalid:invalid)}}
    public func draw<L:ControlDrawing>(id:String,label:String,in rect:Rect,nativeEditors:Bool=false,into list:inout L) {guard let p=prepared,let g=geometry(in:rect) else{return};let state:UIControls.State=disabled ? .disabled:focused == nil ? .normal:.focused
        if readOnly {list.commands.append(.rounded(g.bounds,6,.raised))};UIControls.field(in:g.bounds,state:state,invalid:invalid,fillsBackground:!readOnly,into:&list)
        var group=ControlRegion<L.Action>(g.bounds,.choose,id+".padding",accessibilityLabel:label,accessibilityRole:.group);group.accessibilityEnabled = !disabled;group.accessibilityHidden=nativeEditors;list.hits.append(group)
        if let r=g.icon,let icon=p.icon {list.commands.append(.icon(r,icon,.muted))};list.commands.append(.clip(g.content))
        for literal in g.literals {list.commands.append(.centerText(literal.frame,literal.text,p.font,shown.allSatisfy{values[$0]==nil} ? .muted:.text,false))}
        for e in self.nativeEditors(id:id,in:rect) {let focused=focused==e.segment,text=e.text.isEmpty ? e.placeholder:e.text,ink:Ink=focused ? .onPrimary:(e.text.isEmpty || disabled ? .muted:.text)
            if focused {list.commands.append(.rounded(e.frame,3,.accent))};if !nativeEditors || e.text.isEmpty {list.commands.append(.centerText(e.frame,text,p.font,ink,false))}
            var hit=ControlRegion<L.Action>(e.frame.clipped(to:g.content),.choose,e.id,accessibilityLabel:label+" "+e.label,accessibilityRole:.spinbutton,accessibilityHidden:nativeEditors);hit.keyboardID=e.id;hit.accessibilityParentID=id+".padding";hit.accessibilityEnabled = !disabled;hit.accessibilityHelp=(readOnly ? "Read-only. ":"")+"\(e.valueText). \(e.minimum) to \(e.maximum).";hit.slider = .init(Double(e.value ?? e.minimum),range:Double(e.minimum)...Double(e.maximum),step:1);list.hits.append(hit)
        };list.commands.append(.unclip);if let suffix=p.suffix,let r=g.suffix {list.text(suffix,r.x,r.y,r.width,size:12,ink:.muted)}
    }
}
