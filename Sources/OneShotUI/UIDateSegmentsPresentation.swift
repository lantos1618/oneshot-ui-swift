import Foundation

/// Resolved numeric Gregorian presentation. Formatters are used once at creation,
/// never while drawing or editing. Values and serialized dates remain canonical.
public struct UIDateSegmentsPresentation:Sendable,Equatable,Codable {
    public enum Order:String,Sendable,Codable {case dayMonthYear,monthDayYear,yearMonthDay
        var segments:[UIDateSegments.Segment] {switch self {case .dayMonthYear:[.day,.month,.year];case .monthDayYear:[.month,.day,.year];case .yearMonthDay:[.year,.month,.day]}}
    }
    public enum Part:Sendable,Equatable,Codable {case segment(UIDateSegments.Segment),literal(String)}
    public private(set) var dateParts:[Part],digits:[String]
    public var dateOrder:[UIDateSegments.Segment] {dateParts.compactMap{if case .segment(let segment)=$0{return segment};return nil}}
    public static let source=Self()
    public init(order:Order = .dayMonthYear,separator:String="/",digits:[String]?=nil) {
        let fields=order.segments
        dateParts=[.segment(fields[0]),.literal(separator),.segment(fields[1]),.literal(separator),.segment(fields[2])]
        self.digits=Self.validDigits(digits) ?? (0...9).map(String.init)
    }
    public init(localeIdentifier:String) {
        let locale=Locale(identifier:localeIdentifier)
        let formatter=DateFormatter();formatter.locale=locale;formatter.calendar=Calendar(identifier:.gregorian)
        formatter.setLocalizedDateFormatFromTemplate("yyyyMMdd")
        var parts:[Part]=[],literal="",quoted=false,index=0
        let characters=Array(formatter.dateFormat ?? "dd/MM/yyyy")
        func flush() {if !literal.isEmpty {parts.append(.literal(literal));literal=""}}
        while index<characters.count {
            let c=characters[index]
            if c=="'" {
                if index+1<characters.count,characters[index+1]=="'" {literal.append("'");index+=2;continue}
                quoted.toggle();index+=1;continue
            }
            let segment:UIDateSegments.Segment? = !quoted ? (c=="y" ? .year:(c=="M" || c=="L" ? .month:(c=="d" ? .day:nil))):nil
            if let segment {flush();parts.append(.segment(segment));repeat{index+=1}while index<characters.count && characters[index]==c}
            else {literal.append(c);index+=1}
        }
        flush()
        let order=parts.compactMap{part->UIDateSegments.Segment? in if case .segment(let segment)=part{return segment};return nil}
        dateParts=Set(order)==Set([.day,.month,.year]) && order.count==3 ? parts:Self.source.dateParts
        let numbers=NumberFormatter();numbers.locale=locale;numbers.numberStyle = .decimal;numbers.usesGroupingSeparator=false
        digits=Self.validDigits((0...9).map{numbers.string(from:NSNumber(value:$0)) ?? String($0)}) ?? Self.source.digits
    }
    private static func validDigits(_ digits:[String]?)->[String]? {
        guard let digits,digits.count==10,Set(digits).count==10 else{return nil}
        for (index,text) in digits.enumerated() {guard text.count==1,let c=text.first,UIEditingText.digit(c)==Character(String(index)) else{return nil}}
        return digits
    }
    public func display(_ ascii:String)->String {ascii.map{c in guard let n=c.asciiValue,(48...57).contains(n) else{return String(c)};return digits[Int(n-48)]}.joined()}
    /// Preserve punctuation and direction marks while normalizing Unicode Nd.
    public static func normalized(_ text:String)->String {String(text.map{UIEditingText.digit($0) ?? $0})}
    private enum CodingKeys:String,CodingKey {case dateParts,digits}
    public init(from decoder:Decoder)throws {
        let c=try decoder.container(keyedBy:CodingKeys.self),parts=try c.decode([Part].self,forKey:.dateParts),glyphs=try c.decode([String].self,forKey:.digits)
        let order=parts.compactMap{part->UIDateSegments.Segment? in if case .segment(let segment)=part{return segment};return nil}
        guard order.count==3,Set(order)==Set([.day,.month,.year]),let glyphs=Self.validDigits(glyphs) else{throw DecodingError.dataCorrupted(.init(codingPath:decoder.codingPath,debugDescription:"Invalid numeric Gregorian presentation"))}
        dateParts=parts;digits=glyphs
    }
}
