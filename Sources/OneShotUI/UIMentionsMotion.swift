import Foundation

/// Pinned helpers.tsx springEasing: spring(bounce, duration), 33 rounded samples.
/// Sampling is finite and deterministic; no scheduler, display link or clock I/O.
public enum UIMentionsMotion {
    private static let panelSamples=samples(0.25),tokenSamples=samples(0.5),bubbleSamples=samples(0.3)
    private static func samples(_ bounce:Double)->[Double] {
        let z=1-bounce
        var lo=0.5,hi=200.0
        for _ in 0..<40 {let mid=(lo+hi)/2;if exp(-z*mid)/sqrt(1-z*z)>0.001 {lo=mid} else {hi=mid}}
        let w=hi,wd=w*sqrt(1-z*z)
        return (0...32).map {index in
            if index==32 {return 1};let t=Double(index)/32,value=1-exp(-z*w*t)*(cos(wd*t)+(z*w/wd)*sin(wd*t));return (value*1000).rounded()/1000
        }
    }
    public static func spring(elapsed:Double,duration:Double,bounce:Double)->Double {
        let progress=min(1,max(0,elapsed/max(0.001,duration)));if progress==0 || progress==1 {return progress}
        let values=bounce>=0.4 ? tokenSamples:bounce>=0.28 ? bubbleSamples:panelSamples,position=progress*32,index=Int(position)
        return values[index]+(values[index+1]-values[index])*(position-Double(index))
    }
    public static func easeIn(_ progress:Double)->Double {
        let x=min(1,max(0,progress));var lo=0.0,hi=1.0
        for _ in 0..<24 {let t=(lo+hi)/2;if 1.2*t+0.6*t*t-0.8*t*t*t<x {lo=t} else {hi=t}}
        let t=(lo+hi)/2;return 3*t*t-2*t*t*t
    }
}
