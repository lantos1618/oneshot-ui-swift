import Foundation

/// PromptInput's reusable draft/attachment model. Hosts own file picking, URLs,
/// previews and upload effects; this model applies source acceptance limits.
public struct UIPromptInput:Sendable {
    public struct Model:Sendable,Equatable {public var value,label:String;public init(_ value:String,_ label:String){self.value=value;self.label=label}}
    public struct Draft:Sendable,Equatable {public let text:String,files:[UIAIFilePart]}
    public enum Rejection:String,Sendable {case type,size,count}
    public struct Rejected:Sendable,Equatable {public let file:UIAIFilePart,reason:Rejection}
    public struct Layout:Sendable {public let bounds:Rect,input:Rect,add:Rect,model:Rect,send:Rect,files:[Rect],note:Rect}
    public var text:String,files:[UIAIFilePart],models:[Model],model:String?,selection:NSRange,disabled=false,attachments=true,maxFiles:Int,maxFileSize:Int,accept:String,placeholder="Ask anything…",maxHeight=168.0
    public private(set) var note="",noteDeadline:Double?,dragDepth=0
    public private(set) var previewKeys:[String:String]=[:]
    public var isDropping:Bool{dragDepth>0 && attachments && !disabled}
    public init(text:String="",files:[UIAIFilePart]=[],models:[Model]=[],model:String?=nil,maxFiles:Int=10,maxFileSize:Int=20*1024*1024,accept:String=""){self.text=text;self.files=files;self.models=models;self.model=model ?? models.first?.value;self.maxFiles=max(0,maxFiles);self.maxFileSize=max(0,maxFileSize);self.accept=accept;selection=NSRange(location:text.utf16.count,length:0)}
    public func canSend(busy:Bool)->Bool{!disabled && !busy && (!text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || !files.isEmpty)}
    public mutating func update(_ text:String,selection:NSRange?=nil){self.text=text;let s=selection ?? NSRange(location:text.utf16.count,length:0),start=min(text.utf16.count,max(0,s.location));self.selection=NSRange(location:start,length:min(max(0,s.length),text.utf16.count-start))}
    public mutating func setModel(_ value:String)->Bool{guard !disabled,models.contains(where:{$0.value==value}) else{return false};model=value;return true}
    private func accepted(_ file:UIAIFilePart)->Bool{let types=accept.split(separator:",").map{$0.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()}.filter{!$0.isEmpty};if types.isEmpty{return true};return types.contains{kind in kind.hasPrefix(".") ? file.name.lowercased().hasSuffix(kind):(kind.hasSuffix("/*") ? file.mediaType.lowercased().hasPrefix(String(kind.dropLast())):file.mediaType.lowercased()==kind)}}
    @discardableResult public mutating func addFiles(_ incoming:[UIAIFilePart],at time:Double)->[Rejected]{guard !disabled,attachments else{return []};var rejects:[Rejected]=[];for file in incoming{let reason:Rejection?=file.size.map{$0>maxFileSize} == true ? .size:(!accepted(file) ? .type:(files.count>=maxFiles ? .count:nil));if let reason{rejects.append(.init(file:file,reason:reason))}else{files.append(file)}};if let rejected=rejects.first{switch rejected.reason{case .type:note="This file type is not accepted";case .size:note="File is too large (maximum \(maxFileSize / 1024 / 1024) MB)";case .count:note="Attach up to \(maxFiles) files"};noteDeadline=time+4};return rejects}
    public mutating func removeFile(_ id:String){files.removeAll{$0.id==id};previewKeys[id]=nil}
    public mutating func setAttachmentPreview(id:String,key:String?){guard files.contains(where:{$0.id==id && $0.mediaType.hasPrefix("image/")}) else{return};previewKeys[id]=key}
    public mutating func takeDraft(busy:Bool)->Draft?{guard canSend(busy:busy) else{return nil};let draft=Draft(text:text.trimmingCharacters(in:.whitespacesAndNewlines),files:files);text="";files=[];previewKeys=[:];selection=NSRange(location:0,length:0);return draft}
    public mutating func advance(at time:Double){if let deadline=noteDeadline,time>=deadline{note="";noteDeadline=nil}}
    public mutating func drag(enter:Bool){guard attachments,!disabled else{return};dragDepth=max(0,dragDepth+(enter ? 1:-1))}
    public mutating func endDrag(){dragDepth=0}
    public func layout(in rect:Rect,coarse:Bool=false)->Layout{let row=coarse ? 40.0:30.0,chipWidth=max(80,min(200,(rect.width-26)/2)),columns=max(1,Int((rect.width-20)/(chipWidth+6))),rows=Int(ceil(Double(files.count)/Double(columns))),filesHeight=rows==0 ? 0:Double(rows)*36+6
        let inputHeight=min(maxHeight,max(28,Double(max(1,TextTypography.chunks(text.isEmpty ? placeholder:text,width:max(1,rect.width-28),size:14,mono:false).count))*22)),height=12+filesHeight+inputHeight+6+row+8,bounds=Rect(rect.x,rect.y,rect.width,height),input=Rect(rect.x+14,rect.y+12+filesHeight,max(1,rect.width-28),inputHeight),barY=input.y+input.height+6
        return .init(bounds:bounds,input:input,add:Rect(rect.x+8,barY,row,row),model:Rect(rect.x+12+row,barY,min(180,max(40,rect.width-110-row)),row),send:Rect(rect.x+rect.width-row-8,barY,row,row),files:files.indices.map{i in Rect(rect.x+12+Double(i%columns)*(chipWidth+6),rect.y+10+Double(i/columns)*36,chipWidth,30)},note:Rect(rect.x+20+row+(models.isEmpty ? 0:180),barY,max(0,rect.width-100-row-(models.isEmpty ? 0:180)),row))}
}
public enum UIPromptInputDrawing {
    public static func draw<List:ControlDrawing>(_ model:UIPromptInput,layout:UIPromptInput.Layout,id:String="prompt",busy:Bool=false,nativeInputs:Set<String>=[],focused:String?=nil,available:Bool=true,into list:inout List){let r=layout.bounds;list.commands.append(.rounded(r,12,.panel));list.commands.append(.roundedStroke(r,12,1,model.isDropping ? .accent:.line));if focused==id+".message"{UIControls.focus(r,state:.focused,into:&list)}
        for(i,file)in model.files.enumerated(){let chip=layout.files[i];list.commands.append(.roundedStroke(chip,6,1,.line));let hasPreview=model.previewKeys[file.id] != nil;if let key=model.previewKeys[file.id]{list.commands.append(.preparedImage(Rect(chip.x+6,chip.y+5,20,20),key,1))};list.text(file.name,chip.x+(hasPreview ? 32:8),chip.y+7,max(0,chip.width-(hasPreview ? 62:38)),size:11);UIControls.button("×",in:Rect(chip.x+chip.width-30,chip.y,30,30),variant:.ghost,state:model.disabled ? .disabled:.normal,action:available ? .choose:nil,value:id+".remove."+file.id,accessibilityLabel:"Remove "+file.name,into:&list)}
        if !nativeInputs.contains(id+".message"){UIChatMessageDrawing.drawLines(model.text.isEmpty ? model.placeholder:model.text,in:layout.input,ink:model.text.isEmpty ? .muted:.text,into:&list)}
        if available{var hit=ControlRegion<List.Action>(layout.input,.choose,id+".message",accessibilityLabel:"Message",accessibilityRole:.group);hit.accessibilityHidden=nativeInputs.contains(id+".message");list.hits.append(hit)}
        if model.attachments{UIControls.button("+",in:layout.add,variant:.ghost,state:model.disabled ? .disabled:.normal,action:available ? .choose:nil,value:id+".add",accessibilityLabel:"Add files",into:&list)}
        if !model.models.isEmpty{UIControls.button((model.models.first{$0.value==model.model}?.label ?? "Model")+" ⌄",in:layout.model,variant:.ghost,state:model.disabled ? .disabled:.normal,action:available ? .choose:nil,value:id+".model",accessibilityLabel:"Model",into:&list)}
        list.text(model.note,layout.note.x,layout.note.y+7,layout.note.width,size:11,ink:.muted)
        UIControls.button(busy ? "■":"↑",in:layout.send,variant:.primary,state:model.disabled || (!busy && !model.canSend(busy:busy)) ? .disabled:.normal,action:available ? .choose:nil,value:id+(busy ? ".stop":".send"),accessibilityLabel:busy ? "Stop":"Send message",into:&list)
        if model.isDropping{list.commands.append(.rounded(r.inset(4),9,.accent.opacity(0.12)));list.commands.append(.centerText(r,"Drop files to attach",13,.accent,false))}
    }
}
