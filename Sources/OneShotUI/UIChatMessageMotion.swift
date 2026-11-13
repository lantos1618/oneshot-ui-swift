import Foundation

/// Message's finite opacity/y entrance, keyed by logical message identity.
/// Supply all conversation IDs, not only currently virtualized drawing rows.
/// Repeated stream chunks, removals and later remounts never replay an entrance.
public struct UIChatMessageMotion:Sendable {
    public static let duration=0.4
    public private(set) var lastTime=0.0,visible=false,reducedMotion=false
    private var seen=Set<String>(),starts:[String:Double]=[:]
    public init(){}
    public var isAnimating:Bool {visible && !reducedMotion && !starts.isEmpty}
    public var nextDeadline:Double? {guard isAnimating,let end=starts.values.map({$0+Self.duration}).min() else{return nil};return min(lastTime+1.0/60,end)}
    public mutating func synchronize(ids:[String],at time:Double,visible:Bool,reducedMotion:Bool) {
        guard time.isFinite,time>=lastTime else{return};lastTime=time;self.visible=visible;self.reducedMotion=reducedMotion
        let present=Set(ids)
        starts=starts.filter{present.contains($0.key) && time<$0.value+Self.duration}
        for id in present where seen.insert(id).inserted {if visible && !reducedMotion {starts[id]=time}}
        if !visible || reducedMotion {starts=[:]}
    }
    public func pose(id:String,at time:Double)->(opacity:Double,offsetY:Double) {
        guard visible,!reducedMotion,let start=starts[id] else{return (1,0)}
        let now=time.isFinite ? max(lastTime,time):lastTime
        guard now<start+Self.duration else{return (1,0)}
        let p=min(1,max(0,(now-start)/Self.duration))
        let x=p*32,index=min(31,Int(x)),fraction=x-Double(index),value=Self.spring[index]+(Self.spring[index+1]-Self.spring[index])*fraction
        return (min(1,max(0,value)),10*(1-value))
    }
    /// New conversation ownership may explicitly release the remembered IDs.
    /// Ordinary virtual row removal must not call reset.
    public mutating func reset() {seen=[];starts=[:]}
    // Pinned helpers.tsx springEasing(.25), sampled into the same 32-point
    // CSS linear() table. The 0.4s deadline settles exactly, without a tail timer.
    private static let spring:[Double] = {
        let damping=0.75,root=sqrt(1-damping*damping);var low=0.5,high=200.0
        for _ in 0..<40 {let frequency=(low+high)/2;if exp(-damping*frequency)/root>0.001 {low=frequency}else{high=frequency}}
        return (0...32).map{index in
            if index==32 {return 1}
            let t=Double(index)/32,frequency=high,oscillation=frequency*root
            return ((1-exp(-damping*frequency*t)*(cos(oscillation*t)+damping*frequency/oscillation*sin(oscillation*t)))*1000).rounded()/1000
        }
    }()
}
