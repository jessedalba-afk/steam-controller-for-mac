// Synthetic reports only. No controller or desktop actions.
let both=0x02200000
func stroke(_ dx:Double,_ dy:Double,_ rx:Double,_ ry:Double,
            mutate:(Int,inout Pad,inout Double)->Void={_,_,_ in}) -> [PadGesture.Action] {
    var g=PadGesture(), actions=[PadGesture.Action]()
    for i in 0...24 {
        var p=Pad(), t=Double(i)*0.015
        let f=Double(i)/24
        p.bits=both | 0x30000000
        p.leftX=f*dx; p.scroll=f*dy; p.px=f*rx; p.py=f*ry
        mutate(i,&p,&t)
        if let action=g.sample(p,at:t) {precondition(g.capturesMotion);actions.append(action)}
    }
    _=g.sample(Pad(),at:1)
    precondition(!g.capturesMotion)
    return actions
}
precondition(stroke(-0.85,0.08,0.72,-0.04)==[.zoomIn])
precondition(stroke(0.90,0.06,-0.78,0.08)==[.zoomOut])
precondition(stroke(0.04,0.90,-0.02,0.75){i,p,_ in if i<4 {p.bits=0x200000}} == [.missionControl])
print("PASS   Spread, pinch and paired upward swipe fire once, then release")
for change in [0.02,0.15,0.28] {precondition(stroke(-change,0,change,0).isEmpty)}
precondition(stroke(0,0.8,0,0).isEmpty && stroke(0,-0.8,0,-0.8).isEmpty)
precondition(stroke(0.8,0,0.8,0).isEmpty && stroke(0.8,0.8,-0.8,0.8).isEmpty)
for bit in [1,32,4096,65536,0x400000,0x4000000] {
    precondition(stroke(-0.9,0,0.9,0){i,p,_ in if i==4 {p.bits|=bit}}.isEmpty)
}
precondition(stroke(-0.9,0,0.9,0){i,p,_ in if i==2 {p.rt=8000}}.isEmpty)
precondition(stroke(-0.9,0,0.9,0){i,p,_ in if i<12 || i==15 {p.bits=0x200000}}.isEmpty)
precondition(stroke(-0.9,0,0.9,0){i,p,_ in if i==3 {p.bits=0x200000}}.isEmpty)
precondition(stroke(-0.9,0,0.9,0){i,_,t in if i>4 {t+=0.1}}.isEmpty)
print("PASS   Jitter, one thumb, wrong axis, clicks, late touch and interrupted input")
