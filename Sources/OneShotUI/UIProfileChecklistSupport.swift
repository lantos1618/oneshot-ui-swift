import Foundation
#if canImport(CoreText)
import CoreText
#endif

// Source helpers.springEasing sampled once; the Motion springs use the same
// bounce/duration parameters as the blocks. No solver or text metrics per frame.
enum UIProfileChecklistMetrics {
    static func width(_ text:String,size:Double,bold:Bool=false)->Double {
        #if canImport(CoreText)
        let line=CTLineCreateWithAttributedString(TextTypography.attributed([StyledTextRun(text,.text,style:TextStyle(bold:bold))],size:size))
        return ceil(CTLineGetTypographicBounds(line,nil,nil,nil))
        #else
        return Double(text.count)*size*0.6
        #endif
    }
    static func lines(_ text:String,width:Double,size:Double)->[String] { TextTypography.chunks(text,width:max(1,width),size:size,mono:false).map(\.text) }
    static func compact(_ value:Double)->String { value.formatted(.number.locale(Locale(identifier:"en_GB")).notation(.compactName).precision(.fractionLength(0...1)).rounded(rule:.toNearestOrAwayFromZero)) }
    static func number(_ value:Double)->String { value.formatted(.number.locale(Locale(identifier:"en_GB")).precision(.fractionLength(0...3))) }
    static func spring(_ bounce:Double)->[Double] {
        let z=1-bounce
        var lo=0.5,hi=200.0
        for _ in 0..<40 { let w=(lo+hi)/2;if exp(-z*w)/sqrt(1-z*z)>0.001 {lo=w}else{hi=w} }
        let w=hi,wd=w*sqrt(1-z*z)
        return (0...32).map { i in i==32 ? 1:((1-exp(-z*w*Double(i)/32)*(cos(wd*Double(i)/32)+(z*w/wd)*sin(wd*Double(i)/32)))*1000).rounded()/1000 }
    }
    static let follow=spring(0.5),ring=spring(0.1),completion=spring(0.6)
    static let easeOut:[Double]=(0...32).map { i in
        let x=Double(i)/32;var lo=0.0,hi=1.0
        for _ in 0..<24 {let t=(lo+hi)/2;if 1.74*t*t-0.74*t*t*t<x{lo=t}else{hi=t}}
        let t=(lo+hi)/2;return i==0 ? 0:(i==32 ? 1:3*t*t-2*t*t*t)
    }
    static func checkboxPulse(_ phase:Double)->Double {let p=min(1,max(0,phase));return p<0.5 ? 1-0.15*sample(easeOut,p*2):0.85+0.15*sample(easeOut,(p-0.5)*2)}
    static func sample(_ values:[Double],_ p:Double)->Double {
        guard p>0 else{return 0};guard p<1 else{return 1};let x=p*32,i=Int(x);return values[i]+(values[i+1]-values[i])*(x-Double(i))
    }
    static func valid(_ r:Rect)->Bool { [r.x,r.y,r.width,r.height].allSatisfy(\.isFinite) && r.width>=0 && r.height>=0 }
}
