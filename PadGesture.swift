// Coordinates run from -1 to +1. A gesture owns a single pair of touches.
struct PadGesture {
    enum Action {case zoomIn,zoomOut,missionControl}
    private var first:Double?
    private var start=0.0, last=0.0
    private var origin:SIMD4<Double>?
    private var cancelled=false, fired=false
    var capturesMotion:Bool {origin != nil && !cancelled}

    mutating func sample(_ p:Pad,at t:Double) -> Action? {
        let both=0x02200000
        let contact=p.bits & both
        if contact==0 {self=PadGesture();return nil}
        // Grip sensors can be active just from holding the controller.
        guard !cancelled, p.bits & ~(both | 0x30000000)==0, p.lt<2500, p.rt<2500,
              max(abs(p.lx),abs(p.ly),abs(p.rx),abs(p.ry))<0.22 else {
            cancelled=true;return nil
        }
        if fired {return nil}
        if first==nil {first=t}
        guard contact==both else {
            if origin != nil {cancelled=true}
            return nil
        }
        let point=SIMD4(p.leftX,p.scroll,p.px,p.py)
        defer {last=t}
        guard let origin else {
            guard let first,t-first<=0.14 else {cancelled=true;return nil}
            self.origin=point;start=t;return nil
        }
        let d=point-origin
        let a=max(abs(d.x),abs(d.y)), b=max(abs(d.z),abs(d.w))
        // Reject interrupted reports, resting thumbs and lopsided strokes.
        guard t>=last,t-last<=0.080,t-start<=0.65,
              max(a,b)<0.26 || min(a,b)>max(a,b)*0.4 else {cancelled=true;return nil}
        guard t-start>=0.045,min(a,b)>=0.32 else {return nil}
        fired=true
        if min(d.y,d.w)>=0.32 && max(abs(d.x),abs(d.z))<0.52*min(d.y,d.w) {return .missionControl}
        if d.x*d.z<0 && max(abs(d.y),abs(d.w))<0.52*min(abs(d.x),abs(d.z)) {
            return d.x<0 ? .zoomIn:.zoomOut
        }
        fired=false;cancelled=true
        return nil
    }
}
