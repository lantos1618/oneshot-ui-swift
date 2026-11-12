import Foundation

/// Pinned helpers.tsx's sampled `springEasing(.1)` and CSS timing functions.
/// Tables are shared immutable data; clocks and retargets remain instance-owned.
enum UIComposableAccordionMotion {
    enum Curve:Sendable {case springSoft,easeOut,ease,standardTransition}
    static let springSoft:[Double] = {
        let z=0.9,root=sqrt(1-z*z);var lo=0.5,hi=200.0
        for _ in 0..<40 {let w=(lo+hi)/2;if exp(-z*w)/root>0.001 {lo=w}else{hi=w}}
        return (0...32).map{i in
            if i==32 {return 1}
            let t=Double(i)/32,w=hi,wd=w*root
            return ((1-exp(-z*w*t)*(cos(wd*t)+z*w/wd*sin(wd*t)))*1000).rounded()/1000
        }
    }()
    static func sample(_ progress:Double,curve:Curve)->Double {
        let p=min(1,max(0,progress));if p==0 || p==1 {return p}
        switch curve {
        case .springSoft:let x=p*32,i=Int(x),f=x-Double(i);return springSoft[i]+(springSoft[i+1]-springSoft[i])*f
        case .easeOut:return bezier(p,x1:0.22,y1:1,x2:0.36,y2:1)
        case .ease:return bezier(p,x1:0.25,y1:0.1,x2:0.25,y2:1)
        // Tailwind transition-transform uses its default timing token.
        case .standardTransition:return bezier(p,x1:0.4,y1:0,x2:0.2,y2:1)
        }
    }
    private static func bezier(_ p:Double,x1:Double,y1:Double,x2:Double,y2:Double)->Double {
        var lo=0.0,hi=1.0
        for _ in 0..<30 {let t=(lo+hi)/2,u=1-t,x=3*u*u*t*x1+3*u*t*t*x2+t*t*t;if x<p {lo=t}else{hi=t}}
        let t=(lo+hi)/2,u=1-t;return 3*u*u*t*y1+3*u*t*t*y2+t*t*t
    }
}
