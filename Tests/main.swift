// Offline regression checks. Never start the receiver, post media events or
// replace the app bundle that owns the user's macOS permissions.
import Cocoa

func sample(_ bits:Int) -> Pad {
    var p = Pad()
    p.bits = bits
    return p
}

func model(_ layer:Layer) -> Orbit {
    let o = Orbit()
    o.isTestRun = true
    // These tests must behave identically after changing settings or profiles.
    o.inputField={nil}
    o.bindings = Bindings()
    o.padConfirmation = .space
    o.miniPlayer=false
    o.macDpad = .items
    o.padFullscreen = .window
    o.swapMenu = false
    o.dpadOnly = false
    o.fullPads = false
    o.dwell = false
    o.layout = .standard
    o.repeatRate = 1
    o.closeWindow = true
    o.alternateHome = false
    o.swipeInstead = false
    o.routeRemote = {false}
    o.iPadFocused = {false}
    o.sendToPad = {_ in preconditionFailure("Unexpected iPad key")}
    o.access = true
    o.hid.ready = true
    o.layer = layer
    return o
}

func tap(_ o:Orbit, _ mask:Int) {
    let p = sample(mask)
    for _ in 0..<12 {o.input(p)}
    o.input(Pad())
    o.input(Pad())
}

// A held button generates many reports. Only its release should toggle playback.
precondition(Mac.canPlay(bundle:"com.apple.Music",editing:false))
precondition(!Mac.canPlay(bundle:"com.hnc.Discord",editing:false))
precondition(!Mac.canPlay(bundle:"com.apple.Safari",editing:true))
for layer:Layer in [.desk,.board,.hub,.steam,.ipad] {
    let o = model(layer)
    var toggles = 0
    o.media = {toggles += 1;return true}
    var enters = 0
    o.enterKey = {enters += 1}
    var remoteCommands = [PadShortcut]()
    o.sendToPad = {remoteCommands.append($0);return true}
    var missions = 0
    o.routeRemote = {false}
    o.mission = {missions += 1}
    for _ in 0..<4 {tap(o,o.menuMask)}
    precondition(toggles == ([Layer.steam,.ipad,.board].contains(layer) ? 0:4))
    precondition(o.layer == layer && enters == (layer == .board ? 4:0))
    tap(o,o.menuMask | o.viewMask)
    precondition(missions == 0)
    precondition(remoteCommands == (layer == .ipad ? [.play,.play,.play,.play]:[]))
    precondition(toggles == ([Layer.steam,.ipad,.board].contains(layer) ? 0:4))
}
let editor = model(.desk)
editor.context = .editor
var commands = [CGKeyCode]()
editor.editorKey = {code,_ in commands.append(code)}
editor.media = {preconditionFailure("Start leaked through to the media player")}
tap(editor,editor.menuMask)
editor.context = .pie
editor.layer = .play
editor.input(sample(editor.menuMask))
editor.stopTick(now()+1.2)
editor.stopTick(now()+2)
precondition(commands == [35,53])
print("PASS   Start, hold, chord, game isolation and RAMPAGE play/stop")

for side:Feedback.Side in [.left,.right] {
    let h = Feedback()
    let touch = side == .left ? 0x2000000:0x200000
    let click = side == .left ? 0x4000000:0x400000
    var p = sample(touch)
    var ticks = [Feedback.Side]()
    func feed(_ i:Int) {
        h.slide(p,at:Double(i)*0.015){ticks.append($0)}
    }
    for i in 0...12 {
        p.leftX = Double(i)*0.02
        p.px = p.leftX
        feed(i)
    }
    precondition(ticks == [side,side,side])
    for i in 13..<24 {feed(i)}
    p.bits |= click
    p.px = -0.7
    p.leftX = p.px
    feed(24)
    p = Pad()
    feed(25)
    p = sample(touch)
    feed(26)
    precondition(ticks.count == 3, "Extra vibration on rest, click, lift or retouch")
    precondition(Feedback.message(side,click:false,strength:0.95) == [0x82,side.rawValue,1,0])
}
print("PASS   Left and right slide feedback, idle, click suppression and lift")

var motion = SurfaceMotion()
var pad = sample(0x200000)
for i in 0...90 {
    pad.px = sin(Double(i))*0.009
    precondition(motion.delta(pad,at:Double(i)*0.015,speed:1.2) == .zero)
}
pad.px = 0.20
precondition(motion.delta(pad,at:1.365,speed:1.2).x > 0)
precondition(motion.delta(Pad(),at:1.38,speed:1.2) == .zero)
pad.px = -0.20
precondition(motion.delta(pad,at:1.395,speed:1.2) == .zero)
var stick = Pad()
stick.rx = 1
stick.ly = 1
func axes(_ p:Pad) -> (pointer:CGPoint,scroll:CGPoint) {
    Orbit.desktopAxes(p,at:2,lastTouch:1,lastScroll:1,dead:0.17,speed:1)
}
let both = axes(stick)
precondition(both.pointer.x>0 && both.pointer.y==0 && both.scroll.y>0 && both.scroll.x==0)
stick.bits |= 32
precondition(axes(stick).pointer.x < both.pointer.x)
stick.bits |= 0x2200000
precondition(axes(stick).pointer == .zero && axes(stick).scroll == .zero)
print("PASS   Resting thumb, swipe, stop, stick axes, precision and touch priority")

let keys = model(.board)
var typed = ""
keys.typeText = {typed += $0}
tap(keys,2048)
precondition(!keys.usingPads)
let expected = keys.grid[keys.row][keys.col]
keys.input(sample(0x2200000))
precondition(!keys.usingPads && typed.isEmpty)
tap(keys,128)
precondition(typed == expected)
tap(keys,256)
precondition(keys.layer == .desk)
let button = model(.desk)
var targets = [String]()
button.routeRemote = {false}
button.mission = {targets.append("Mac")}
button.sendToPad = {_ in targets.append("iPad");return true}
tap(button,65536)
button.lastHome = -1
button.layer = .ipad
button.iPadFocused = {true}
tap(button,65536)
precondition(targets == ["Mac","iPad"])
print("PASS   D-pad selection, R4/R5, Mac and manual iPad routing")

let buttons = model(.desk)
buttons.routeRemote = {false}
buttons.mission = {}
var clicks = [Bool]()
buttons.mouseButton = {down,_ in clicks.append(down)}
var screens = [Bool]()
buttons.fullScreen = {held in screens.append(held);return true}
buttons.keyboardSelection = true
tap(buttons,32768)
tap(buttons,32)
precondition(clicks == [true,false,true,false])
buttons.input(sample(32))
buttons.precisionDown = now()-1
buttons.input(Pad())
precondition(clicks.count == 4)
tap(buttons,buttons.viewMask)
buttons.input(sample(buttons.viewMask))
buttons.viewDown = now()-1
buttons.input(Pad())
tap(buttons,buttons.viewMask | buttons.menuMask)
precondition(screens == [false,true])
for id in ["com.apple.Safari","com.google.Chrome","org.mozilla.firefox"] {
    precondition(Mac.screenAction(bundle:id,held:false,editing:false) == .player)
    precondition(Mac.screenAction(bundle:id,held:false,editing:true) == .focusVideo)
    precondition(Mac.screenAction(bundle:id,held:false,editing:nil) == .focusVideo)
    precondition(Mac.screenAction(bundle:id,held:true,editing:true) == .window)
}
precondition(Mac.screenAction(bundle:"com.apple.QuickTimePlayerX",held:false,editing:false) == .window)
print("PASS   Stick clicks, precision hold, Select, browser editing and window fullscreen")

for touch in [0x200000,0x2000000] {
    let board = model(.board)
    var lettersTyped = ""
    board.typeText = {lettersTyped += $0}
    tap(board,2048)
    var previous = Pad()
    var t = 1.0
    func feed(_ bits:Int,_ samples:Int) {
        for _ in 0..<samples {
            let finger = sample(bits)
            _ = board.keyboardPads(finger,previous,at:t)
            previous = finger
            t += 0.02
        }
    }
    feed(touch,14)
    precondition(!board.usingPads && board.returnProgress>0)
    feed(0,1)
    feed(touch ^ 0x2200000,12)
    precondition(!board.usingPads)
    feed(0,1)
    feed(touch,10)
    feed(touch | 2048,1)
    feed(touch,30)
    precondition(!board.usingPads && board.returnProgress==0)
    feed(0,1)
    feed(touch,10)
    t += 0.3
    feed(touch,30)
    precondition(!board.usingPads)
    feed(0,1)
    feed(touch,19)
    precondition(!board.usingPads)
    feed(touch,6)
    precondition(board.usingPads && board.returnProgress==0 && lettersTyped.isEmpty)
    feed(touch | (touch << 1),3)
    precondition(lettersTyped.count == 1)
}
print("PASS   Both pads, brushes, D-pad interruption, stale input and one intentional click")

let frame = CGRect(x:0,y:0,width:1500,height:980)
let point = CGPoint(x:1498,y:200)
let rightStep = CGPoint(x:6,y:0)
precondition(CrossingEdge.right.reaches(point,delta:rightStep,frames:[frame]))
precondition(!CrossingEdge.right.reaches(point,delta:rightStep,frames:[frame,frame.offsetBy(dx:1500,dy:0)]))
precondition(!CrossingEdge.left.reaches(point,delta:rightStep,frames:[frame]))
precondition(CrossingEdge.learned(from:CGPoint(x:1540,y:100),frames:[frame]) == .right)
precondition(CrossingEdge.learned(from:CGPoint(x:-41,y:100),frames:[frame]) == .left)
var bridge = PointerHandoff(started:1)
precondition(!bridge.finished(at:1.1,point:point,frames:[frame],visible:true))
precondition(!bridge.finished(at:1.2,point:point,frames:[frame],visible:false) && bridge.remote)
precondition(!bridge.finished(at:5,point:point,frames:[frame],visible:false))
precondition(bridge.finished(at:5.1,point:CGPoint(x:1400,y:400),frames:[frame],visible:true))
bridge = PointerHandoff(started:1)
precondition(bridge.finished(at:3.1,point:point,frames:[frame],visible:true))
print("PASS   Edge selection, adjacent Mac display, handoff timeout and return")

let capital = model(.board)
capital.row = 2; capital.col = 3
var output = ""
capital.typeText = {output += $0}
tap(capital,32768)
tap(capital,1)
tap(capital,128)
tap(capital,0x80000)
tap(capital,1)
tap(capital,1)
tap(capital,32)
tap(capital,1)
precondition(output == "FFfFf" && !capital.caps)
print("PASS   L3 and R3 caps toggle, one-shot shift and rear selection")

for layer:Layer in [.desk,.ipad] {
    let p = model(layer)
    if layer == .desk {p.handoff = PointerHandoff(started:now(),remote:true)}
    else {p.hid.ready = false}
    var requests = [PadShortcut]()
    p.sendToPad = {requests.append($0);return true}
    p.media = {preconditionFailure("Mac playback leaked during a handoff")}
    p.mission = {preconditionFailure("Mission Control leaked during a handoff")}
    tap(p,p.menuMask)
    tap(p,65536)
    precondition(requests == [.play,.close])
    requests.removeAll()
    p.iPadFocused = {true}
    p.lastHome = -1
    tap(p,p.menuMask)
    tap(p,65536)
    precondition(requests == [.play,.close])
}
precondition(PadBridge.route(ControlRoute(0)) == nil && PadBridge.route(ControlRoute(1)) == nil)
precondition(PadBridge.route(ControlRoute(2)) == 70 && PadBridge.route(ControlRoute(3)) == 75)
let voice = model(.desk)
var voiceActions = [String]()
var pid:pid_t = 12
voice.dictationTarget = {pid}
voice.dictate = {voiceActions.append("start")}
voice.endDictation = {voiceActions.append("stop")}
tap(voice,16)
tap(voice,16)
tap(voice,16)
pid = 13
tap(voice,16)
tap(voice,2)
precondition(voiceActions == ["start","stop","start","start","stop"])
print("PASS   iPad focus guard, Space and Home, center button, app switch and Escape")

for (edgeY,sign):(Double,Double) in [(0,-1),(979,1)] {
    var point = CGPoint(x:100,y:edgeY)
    for _ in 0..<50 {
        let step = PointerBounds.step(point,by:CGPoint(x:2,y:sign*90),frames:[frame])
        precondition(step.point.y == edgeY && step.delta.y == 0 && step.delta.x == 2)
        point = step.point
    }
    let back = PointerBounds.step(point,by:CGPoint(x:0,y:-sign),frames:[frame])
    precondition(back.point == CGPoint(x:200,y:edgeY-sign))
    let outside = CGPoint(x:50,y:edgeY+sign*400)
    precondition(PointerBounds.step(outside,by:CGPoint(x:1,y:-sign),frames:[frame]).point == CGPoint(x:51,y:edgeY-sign))
}
let otherScreen = frame.offsetBy(dx:0,dy:-frame.height)
precondition(PointerBounds.step(CGPoint(x:45,y:2),by:CGPoint(x:3,y:-9),frames:[frame,otherScreen]).point == CGPoint(x:48,y:-7))
precondition(Receiver.nativeTicks(original:50,macSpeed:1.169,scale:1.7,assist:false) == 25)
precondition(Receiver.nativeTicks(original:50,macSpeed:1.169,scale:1.7,assist:true) == 13)
precondition(Receiver.nativeTicks(original:50,macSpeed:1.169,scale:2.9,assist:false) == 15)
let assist = model(.ipad)
assist.swipeInstead = true
tap(assist,65536)
precondition(assist.assistUntil > now()+2.5)
assist.change(.desk)
precondition(assist.assistUntil == 0)
assist.swipeInstead = false
print("PASS   Edge reversal in one point, diagonal travel, display crossing, native speed, swipe assist and Home")

precondition(CrossingEdge.right.atBoundary(CGPoint(x:1499.98,y:350),frames:[frame]))
precondition(!CrossingEdge.right.atBoundary(CGPoint(x:500,y:0),frames:[frame]))
precondition(!CrossingEdge.right.atBoundary(CGPoint(x:500,y:979),frames:[frame]))
precondition(!CrossingEdge.right.atBoundary(CGPoint(x:1499,y:300),frames:[frame,frame.offsetBy(dx:1500,dy:0)]))
print("PASS   Right-edge reacquisition, top and bottom stay local")

// Recorded fast left-pad strokes, sampled at roughly 15 ms intervals.
// Input points in thousandths of a pad radius, followed by native wheel ticks.
func wheelPackets(_ frames:[(Int,Int,Int,Int)], mirror:Int = 1, flags:Int = 0) -> [UInt8] {
    var swipe = PageSwipe()
    var p = sample(0x2000000 | flags)
    var output = [UInt8]()
    for (i,f) in frames.enumerated() {
        p.leftX = Double(f.0*mirror)/1000
        p.scroll = Double(f.1)/1000
        guard PageSwipe.eligible(p) else {continue}
        swipe.sample(p,at:Double(i)*0.015)
        if let wheel = swipe.take() {output.append(wheel)}
    }
    return output
}
let diagonal = [(-713,-67,0,0),(-724,-59,0,0),(-730,-50,0,0),(-729,-42,0,0),(-705,-21,0,0),(-632,45,0,0),(-506,112,1,-1),(-317,188,1,0),(-80,271,3,-1),(197,353,3,-2),(577,472,5,-2),(867,571,6,-2),(999,655,7,-3),(999,694,7,-3)]
let fastSwipe = [(-317,-150,0,0),(-242,-75,0,0),(-111,18,1,0),(57,109,2,-2),(258,193,4,-2),(490,265,4,-2),(805,349,5,-2),(999,391,5,-2),(999,438,5,-3),(999,471,5,-2)]
for side in [-1,1] {
    for stroke in [diagonal,fastSwipe] {
        let packets = wheelPackets(stroke,mirror:side)
        precondition(packets.allSatisfy{$0&16 == 16 && (($0&8 != 0) == (side<0) && $0&7<=4)})
        precondition(packets.reduce(0){$0+Int($1&7)} >= 25)
    }
    let vertical = wheelPackets(diagonal.map{($0.1,$0.0,$0.3,$0.2)},mirror:side)
    precondition(!vertical.isEmpty && vertical.allSatisfy{$0&16 == 0 && $0&7 <= 3})
    precondition(wheelPackets(diagonal,mirror:side,flags:0x200000).isEmpty)
    precondition(wheelPackets(diagonal,mirror:side,flags:0x4000000).isEmpty)
}
var analogSwipe = PageSwipe()
var analog = Pad()
analog.lx = -0.94;analog.ly = 0.26
analogSwipe.sample(analog,at:1)
precondition(analogSwipe.take()! & 24 == 16)
precondition(!PageSwipe.eligible(Pad()))
precondition(Receiver.nativeTicks(original:50,macSpeed:1.169,scale:6,assist:false)==7)
print("PASS   Recorded iPad strokes, zero cross-axis packets, stick and pad priority, 6× speed")

do {
    for layer:Layer in [.desk,.ipad,.board,.steam] {
        let o=model(layer)
        var mac=[CGKeyCode](), ipad=[PadShortcut]()
        o.historyKey={code,flags in precondition(flags == .maskCommand);mac.append(code)}
        o.sendToPad={ipad.append($0);return true}
        tap(o,0x80000);tap(o,512)
        precondition(mac == (layer == .desk ? [33,30]:[]))
        precondition(ipad == (layer == .ipad ? [.previous,.tab]:[]))
        if layer == .desk {
            var remote=true
            o.routeRemote={remote}
            tap(o,0x80000);tap(o,512)
            o.input(sample(0x80000));remote=false;o.input(Pad())
            o.guideFocused={true}
            tap(o,0x80000);tap(o,512)
            precondition(mac == [33,30] && ipad == [.previous,.tab])
        }
    }
}
print("PASS   Browser Back and Forward, held reports, device crossing, guide, keyboard and Steam")

do {
    let o=model(.board)
    var deletes=0, target:pid_t=123
    o.deleteKey={deletes+=1}
    o.deleteTarget={target}
    tap(o,4)
    o.repeatDelete(at:now()+4)
    precondition(deletes==1)
    let t=now()
    o.input(sample(4))
    for _ in 0..<50 {o.input(sample(4))}
    o.repeatDelete(at:t+0.25)
    precondition(deletes==2)
    var bySecond=[Int]()
    for second in 0..<5 {
        let start=deletes
        for frame in 0..<90 {o.repeatDelete(at:t+Double(second)+Double(frame)/90)}
        bySecond.append(deletes-start)
    }
    precondition(bySecond[0]<bySecond[1] && bySecond[1]<bySecond[2] && bySecond[2]<=bySecond[3])
    precondition(bySecond[4]<=32)
    let total=deletes
    target=456
    o.repeatDelete(at:t+6)
    target=123
    o.repeatDelete(at:t+7)
    precondition(deletes==total)
    o.input(Pad())
    o.row=4;o.col=3
    o.input(sample(1))
    o.repeatDelete(at:now()+0.2)
    precondition(deletes==total+1)
    o.repeatDelete(at:now()+0.5)
    o.input(Pad())
    o.repeatDelete(at:now()+2)
    precondition(deletes==total+2)
    o.select("⌫")
    o.repeatDelete(at:now()+5)
    precondition(deletes==total+3)
    print("PASS   Backspace one-shot, hold, A, dwell, release, focus guard, 90Hz repeats",bySecond)
}
do {
    let o=model(.board)
    var count=0
    o.deleteKey={count+=1}
    o.deleteTarget={50}
    o.usingPads=true
    var p=sample(0x200000)
    p.px=o.fullPads ? 0.4:0
    p.py = -0.8
    o.input(p)
    precondition(o.grid[o.row][o.col]=="⌫")
    p.bits |= 0x400000
    o.input(p)
    for _ in 0..<10 {o.input(p)}
    precondition(count==1)
    o.repeatDelete(at:now()+0.5)
    precondition(count==2)
    p.py=0.25
    o.input(p)
    o.repeatDelete(at:now()+2)
    precondition(count==2)
    o.input(Pad())
    o.input(sample(4))
    o.release()
    o.repeatDelete(at:now()+3)
    precondition(count==3)
    print("PASS   Trackpad press, slide cancellation and keyboard reset")
}

do {
    var p=SharedPointer()
    let burst=p.reports(delta:CGPoint(x:288,y:-195),buttons:1,gain:1,at:0)
    precondition(burst.count==3 && burst.allSatisfy{abs($0.x)<=127 && abs($0.y)<=127 && $0.buttons==1})
    precondition(burst.reduce(0){$0+$1.x}==288 && burst.reduce(0){$0+$1.y} == -195)
    precondition(p.reports(delta:.zero,buttons:0,gain:1,at:1)==[PointerReport()])
    for mask in [32,32768,1,128] {precondition(SharedPointer.buttons(sample(mask))==1)}
    var stick=Pad()
    stick.rx=0.9
    let axes=Orbit.desktopAxes(stick,at:10,lastTouch:0,lastScroll:0,dead:0.18,speed:1.17)
    precondition(axes.pointer.x>15 && axes.pointer.y==0 && CrossingEdge.right.reaches(CGPoint(x:1491,y:210),delta:axes.pointer,frames:[frame]))
    precondition(p.reports(delta:axes.pointer,buttons:0,gain:1,at:2).first?.x==Int(axes.pointer.x.rounded()))
    print("PASS   Right-stick edge, virtual motion, click release and full precision")
}
do {
    let o=model(.ipad)
    var actions=[PadShortcut]()
    o.sendToPad={actions.append($0);return true}
    for (t,down,press) in [(1.0,true,true),(1.49,true,false),(1.51,true,false),(1.8,false,false),(2.1,true,true),(2.2,false,false)] {
        precondition(o.remoteSteam(t,down:down,pressed:press))
        if t<1.5 {precondition(actions.isEmpty)}
    }
    tap(o,4)
    precondition(actions == [.switcher,.close,.backspace])
    let desk=model(.desk)
    var hits=0
    desk.deleteKey={hits+=1}
    tap(desk,4);precondition(hits==1)
    precondition(Mac.playKey(bundle:"org.mozilla.firefox",title:"Video - YouTube")==40)
    precondition(Mac.playKey(bundle:"com.apple.TV",title:"Title")==49)
    print("PASS   Steam hold without closing, tap close, desktop and iPad X, media keys")
}
do {
    var h=HomePages()
    for _ in 0..<40 {precondition(h.filter(158)==nil)}
    h.lift()
    for _ in 0..<40 {_ = h.filter(150)}
    precondition(h.page==1)
    h.lift()
    for _ in 0..<40 {_ = h.filter(158)}
    precondition(h.page==0)
    h.lift();precondition(h.filter(158)==nil && h.filter(129)==129)
    h.inApp();precondition(h.filter(158)==158)
    print("PASS   Widget boundary, one page per push, reversal and unrestricted in-app scroll")
}
do {
    var d=ShakeDetector()
    var fired=[Double]()
    for i in 0..<400 {
        let t=Double(i)*0.015
        if d.sample(SIMD3(2*sin(t*31),0,1),at:t) {fired.append(t)}
    }
    precondition(fired.count==1 && fired[0]>=2)
    if let file=ProcessInfo.processInfo.environment["SHAKE_TRACE"] {
        var trace=ShakeDetector(), events=[Double]()
        let lines=try! String(contentsOfFile:file,encoding:.utf8).split(separator:"\n").filter{$0.hasPrefix("69 46 [")}
        for (i,line) in lines.enumerated(){
            let v=line.dropFirst(7).dropLast().split(separator:",").map{Double($0.trimmingCharacters(in:.whitespaces))!}
            let t=Double(i)*0.015
            if trace.sample(SIMD3(v[2],v[3],v[4])/16384,at:t){events.append(t)}
        }
        print("Live shake replay",events)
        precondition(events.count==1 && events[0]>28)
    }
    print("PASS   Two-second shake, sustained movement and single prompt")
}

do {
    var cards=CardDismissal()
    precondition(cards.tap(at:1) == .ordinary)
    cards.arm(at:2)
    precondition(cards.tap(at:2.1) == .wait)
    cards.move(PointerReport(x:30),at:2.6)
    precondition(cards.tap(at:3) == .drag && cards.tap(at:4) == .wait)
    cards.arm(at:5)
    cards.move(PointerReport(x:30),at:6)
    cards.move(PointerReport(buttons:1),at:6.2)
    precondition(cards.tap(at:7) == .ordinary)
    cards.arm(at:8);precondition(cards.tap(at:35) == .wait)
    var sent=[PointerReport]()
    func send(_ r:PointerReport)->Bool {sent.append(r);return true}
    precondition(CardDismissal.perform(remote:{true},post:send,delay:{_ in}))
    precondition(sent.first == PointerReport(buttons:1) && sent.last?.isRelease == true)
    precondition(sent.dropLast().dropFirst().allSatisfy{$0.x==0 && $0.y<0 && $0.buttons==1})
    sent=[]
    precondition(!CardDismissal.perform(remote:{sent.count<4},post:send,delay:{_ in}))
    precondition(sent.count==5 && sent.last?.isRelease==true)
    sent=[]
    precondition(!CardDismissal.perform(remote:{false},post:send,delay:{_ in}) && sent.isEmpty)
    print("PASS   Switcher hover, upward drag, disarm, focus loss and button release")
}

do {
    var finger=PageSwipe()
    var p=sample(0x2000000)
    var packets=[UInt8]()
    for (i,x) in [0.0,0.12,0.26,0.43,0.41,0.425,0.407,0.425,0.415,0.415].enumerated(){
        p.leftX=x
        finger.sample(p,at:Double(i)*0.015)
        if let packet=finger.take(){packets.append(packet)}
    }
    precondition(!packets.isEmpty && packets.allSatisfy{$0&24 == 16 && $0&7<=4})
    var stick=PageSwipe()
    var push=Pad();push.lx=1;stick.sample(push,at:1)
    precondition(stick.take()!&24==24)
    print("PASS   Natural finger swipes, bounded wheel output, no bounce and unchanged stick")
}

do {
    let o=model(.ipad)
    o.miniPlayer=true;o.padFullscreen = .docked
    var t=1.0, sent=[PadShortcut]()
    o.shortcutTime={t}
    o.sendToPad={sent.append($0);return true}
    tap(o,Physical.y.bit)
    for key in [Physical.left,.right,.up,.down] {
        o.input(sample(key.bit))
        precondition(!o.pad.held(0x3c00) && o.remoteSelection.active)
        o.input(Pad())
    }
    for i in 0...80 {t=2+Double(i)*0.01;o.input(sample(1024))}
    o.input(Pad());tap(o,1)
    precondition(sent == [.tab,.left,.right,.up,.down,.down,.play])
    print("PASS   D-pad always navigates focus, Y advances a section and video holds scroll without repeated selection")
}

do {
    for layer:Layer in [.desk,.ipad] {
        let o=model(layer)
        o.routeRemote={true}
        var sent=[PadShortcut]()
        o.sendToPad={sent.append($0);return true}
        tap(o,o.viewMask)
        o.input(sample(o.viewMask));o.iPadSelectDown=now()-0.7;o.input(Pad())
        o.input(sample(o.viewMask));o.input(sample(o.viewMask|8192));o.input(sample(o.viewMask));o.input(Pad())
        precondition(sent == [.windowFull,.videoFull])
    }
    print("PASS   iPad player fullscreen, window fullscreen and Select chord suppression")
}

// Never write user profiles while testing persistence. Each run owns a
// separate domain, including when more than one check is running.
do {
    let name="SteamController.Tests."+UUID().uuidString
    let suite=UserDefaults(suiteName:name)!
    defer {suite.removePersistentDomain(forName:name)}
    var bindings=Bindings()
    precondition(Bindings.load(suite)==bindings)
    bindings.set(.button(.b),for:.x,in:.mac)
    bindings.set(.button(.a),for:.x,in:.ipad)
    bindings.set(.off,for:.x,in:.board)
    bindings.set(.extra(.undo),for:.x,in:.game)
    bindings.save(suite)
    var restored=Bindings.load(UserDefaults(suiteName:name)!)
    precondition(restored==bindings)
    for profile in Profile.allCases {
        var extras=[Extra]()
        let input=sample(Physical.x.bit|0x200000)
        let result=restored.translate(input,previous:Pad(),mode:profile,swap:false){extras.append($0)}
        let expected=profile == .mac ? Physical.b.bit : profile == .ipad ? Physical.a.bit : 0
        precondition(result.bits == (expected|0x200000))
        precondition(extras == (profile == .game ? [.undo]:[]))
    }
    restored.reset(.mac)
    restored.set(nil,for:.x,in:.board)
    restored.save(suite)
    precondition(Bindings.load(suite)==restored && restored.changes.count==2)
    precondition(restored.changes[.ipad]==bindings.changes[.ipad] && restored.changes[.game]==bindings.changes[.game])
    suite.set(Data("broken".utf8),forKey:Bindings.key)
    precondition(Bindings.load(suite)==Bindings())
    print("PASS   Four independent remap profiles, disabled input, isolated persistence and recovery")
}

do {
    var bindings=Bindings()
    func map(_ raw:Pad,swap:Bool=false) -> Pad {
        bindings.translate(raw,previous:Pad(),mode:.mac,swap:swap){_ in preconditionFailure("Unexpected shortcut")}
    }
    bindings.set(.button(.rt),for:.x,in:.mac)
    bindings.set(.button(.x),for:.rt,in:.mac)
    bindings.set(.off,for:.lt,in:.mac)
    var raw=Pad()
    raw.lt=32000;raw.rt=8000;raw.rx=0.45;raw.scroll = -0.8
    let partial=map(raw)
    precondition(partial.bits==0 && partial.lt==0 && partial.rt==0)
    precondition(partial.rx==raw.rx && partial.scroll==raw.scroll)
    raw.rt=8001
    let trigger=map(raw)
    precondition(trigger.bits==Physical.x.bit && trigger.rt==0 && trigger.lt==0)
    let button=map(sample(Physical.x.bit))
    precondition(button.bits==0 && button.rt==32000)
    raw.bits=Physical.x.bit
    let both=map(raw)
    precondition(both.bits==Physical.x.bit && both.rt==32000)
    bindings.set(.button(.start),for:.l5,in:.mac)
    precondition(map(sample(Physical.l5.bit)).bits==Physical.start.bit)
    precondition(map(sample(Physical.l5.bit),swap:true).bits==Physical.select.bit)
    bindings.set(.button(.a),for:.l4,in:.mac)
    bindings.set(.button(.b),for:.a,in:.mac)
    bindings.set(.button(.a),for:.r5,in:.mac)
    precondition(map(sample(Physical.l4.bit|Physical.r5.bit)).bits==Physical.a.bit)
    precondition(map(sample(Physical.l4.bit|Physical.a.bit)).bits==(Physical.a.bit|Physical.b.bit))
    print("PASS   Trigger threshold, analog and digital swap, Start swap, duplicates and chains")
}

do {
    let o=model(.desk)
    var mac=[CGKeyCode](), remote=[PadShortcut]()
    o.editorKey={key,flags in precondition(flags == .maskCommand);mac.append(key)}
    o.sendToPad={remote.append($0);return true}
    o.rebind(.l4,to:.extra(.undo),in:.mac)
    o.rebind(.l4,to:.extra(.tab),in:.ipad)
    o.rebind(.x,to:.off,in:.mac)
    o.deleteKey={preconditionFailure("Disabled X must not send Backspace")}
    tap(o,Physical.x.bit)
    tap(o,Physical.l4.bit)
    tap(o,Physical.l4.bit)
    precondition(mac==[6,6] && remote.isEmpty)
    // A route change during a held button must wait for a new press.
    o.input(sample(Physical.l4.bit))
    o.routeRemote={true}
    o.input(sample(Physical.l4.bit));o.input(Pad())
    precondition(mac==[6,6,6] && remote.isEmpty)
    tap(o,Physical.l4.bit)
    precondition(remote==[.tab])
    o.dispatchExtra(.undo,mode:.mac)
    o.access=false
    o.dispatchExtra(.enter,mode:.ipad)
    precondition(mac.count==3 && remote==[.tab])
    o.access=true
    o.routeRemote={false}
    o.rebind(.start,to:.off,in:.mac)
    o.rebind(.select,to:.off,in:.mac)
    var missions=0
    o.mission={missions+=1}
    tap(o,Physical.start.bit|Physical.select.bit)
    precondition(missions==0)
    o.rebind(.x,to:.button(.x),in:.mac)
    precondition(o.assignmentTitle(.x,in:.mac)==nil)
    print("PASS   Shortcut dispatch once per press, disabled controls, handoff and reserved escape chord")
}

do {
    for control:Physical in [.a,.r4] {
        for layer:Layer in [.desk,.ipad] {
            let o=model(layer)
            o.routeRemote={true}
            var sent=[PadShortcut]()
            o.sendToPad={sent.append($0);return true}
            o.mouseButton={_,_ in preconditionFailure("Selection posted a Mac click")}
            tap(o,Physical.up.bit)
            precondition(sent == [.up] && o.remoteSelection.active)
            for _ in 0..<12 {
                o.input(sample(control.bit))
                precondition(SharedPointer.buttons(o.pad)==0)
            }
            o.input(Pad())
            precondition(sent == [.up,.play] && o.remoteSelection.active)
            // The first confirmation opens a group. The second stays on
            // the highlighted child even with tiny, opposing touch jitter.
            for _ in 0..<8 {
                o.remoteSelection.moved(CGPoint(x:1,y:0))
                o.remoteSelection.moved(CGPoint(x:-1,y:0))
            }
            o.input(sample(control.bit));precondition(SharedPointer.buttons(o.pad)==0)
            o.input(Pad());precondition(SharedPointer.buttons(o.pad)==0)
            precondition(sent == [.up,.play,.play])
            tap(o,Physical.b.bit);tap(o,Physical.r5.bit)
            precondition(sent.suffix(2) == [.back,.back])
            sent.removeAll()
            o.rebind(.l5,to:.extra(.nextSection),in:.ipad)
            tap(o,Physical.l5.bit);tap(o,control.bit)
            precondition(sent == [.tab,.play])
            tap(o,Physical.down.bit)
            o.remoteSelection.moved(CGPoint(x:6,y:0))
            o.input(sample(control.bit));precondition(SharedPointer.buttons(o.pad)==1)
            o.input(Pad());precondition(sent.last == .down)
            o.input(sample(Physical.up.bit))
            precondition(!o.pad.held(Physical.up.bit) && o.remoteSelection.active)
            o.input(Pad())
            precondition(sent == [.tab,.play,.down,.up])
        }
    }
    print("PASS   iPad A/R4 activate once without clicking, release, section change and pointer fallback")
}

do {
    var cards=CardDismissal()
    cards.arm(at:1)
    for i in 1...3 {
        let t=Double(i)+1
        precondition(cards.active && cards.tap(at:t-0.4) == .wait)
        cards.move(PointerReport(x:40),at:t-0.3)
        precondition(cards.tap(at:t) == .drag && cards.active)
    }
    cards.cancel()
    precondition(!cards.active && cards.tap(at:5) == .ordinary)
    let o=model(.ipad)
    var sent=[PadShortcut]()
    o.sendToPad={sent.append($0);return true}
    o.cards.arm(at:now())
    tap(o,Physical.up.bit)
    precondition(o.cards.active && sent == [.up])
    tap(o,Physical.b.bit)
    precondition(!o.cards.active && sent == [.up,.home])
    tap(o,Physical.b.bit)
    precondition(sent == [.up,.home,.back])
    print("PASS   Repeated card swipes require fresh hover, D-pad stays local to switcher and B exits")
}

do {
    let o=model(.ipad)
    var sent=[PadShortcut]()
    o.sendToPad={sent.append($0);return true}
    let cases:[(Extra,PadShortcut)]=[
        (.home,.home),(.switcher,.switcher),(.window,.windowFull),(.player,.videoFull),
        (.escape,.escape),(.enter,.enter),(.tab,.tab),(.space,.play)
    ]
    for (extra,key) in cases {
        sent=[]
        precondition(Extra.options(.ipad).contains(extra))
        o.rebind(.r5,to:.extra(extra),in:.ipad)
        tap(o,Physical.r5.bit)
        precondition(sent == [key])
        if extra == .tab {
            precondition(o.remoteSelection.active)
            tap(o,Physical.a.bit)
            precondition(sent == [.tab,.play] && o.remoteSelection.active)
        }
    }
    for profile:Profile in [.mac,.board,.game] {
        precondition(Extra.options(profile).allSatisfy{$0.macKey != nil})
    }
    var reports=[PointerReport]()
    for gesture:PointerGesture in [.videoUp,.videoDown,.doubleClick,.singleClick] {
        reports=[]
        precondition(gesture.perform(remote:{true},post:{reports.append($0);return true},delay:{_ in}))
        if gesture == .singleClick {
            precondition(reports == [PointerReport(buttons:1),PointerReport()])
        } else if gesture == .doubleClick {
            let click=PointerReport(buttons:1)
            precondition(reports == [click,PointerReport(),click,PointerReport()])
        } else {
            let movement=reports.dropFirst().dropLast()
            precondition(!movement.isEmpty && reports.last?.isRelease==true)
            precondition(movement.allSatisfy{$0.buttons==1 && $0.x==0 && (gesture == .videoUp ? $0.y<0:$0.y>0)})
        }
    }
    print("PASS   Remapped iPad shortcuts, Mac key coverage and fullscreen gesture release")
}

do {
    // Drive the iPad selection timer without sleeping or reading a controller.
    var selection=RemoteSelection()
    var commands=[PadShortcut]()
    @discardableResult func feed(_ mask:Int,at t:Double)->Pad {
        selection.sample(sample(mask),items:true,modifier:Physical.select.bit,time:t){commands.append($0)}
    }
    for (button,step,section):(Physical,PadShortcut,PadShortcut) in [
        (.left,.left,.previous),(.right,.right,.tab)
    ] {
        selection.reset()
        commands=[]
        let mask=button.bit
        precondition(feed(mask,at:1).bits==0)
        feed(mask,at:1.479)
        precondition(commands==[step])
        feed(mask,at:1.481)
        feed(mask,at:2)
        feed(mask,at:4)
        precondition(commands==[step,section] && selection.active)
        feed(0,at:4.1)
        precondition(feed(Physical.r4.bit,at:4.2).bits==0)
        feed(0,at:4.3)
        feed(mask,at:5)
        feed(mask,at:5.5)
        feed(0,at:5.6)
        precondition(commands==[step,section,.enter,step,section])
        let chord=mask|Physical.select.bit
        precondition(feed(chord,at:6).bits==chord)
        feed(chord,at:7)
        feed(0,at:7.1)
        precondition(commands.count==5)
    }
    commands=[]
    selection.reset()
    for t in [1.0,1.379,1.381,1.50,1.54] {feed(Physical.down.bit,at:t)}
    precondition(commands == [.down,.down,.down])
    print("PASS   D-pad horizontal holds change section once per press, modifier bypass and vertical repeat")
}

do {
    let domain="SteamController.VideoTests."+UUID().uuidString
    let preferences=UserDefaults(suiteName:domain)!
    defer {preferences.removePersistentDomain(forName:domain)}
    precondition(PadFullscreen.load(preferences) == .swipe)
    preferences.set("unknown",forKey:"padFullscreen")
    precondition(PadFullscreen.load(preferences) == .swipe)
    for action in PadFullscreen.allCases {
        preferences.set(action.rawValue,forKey:"padFullscreen")
        precondition(PadFullscreen.load(preferences)==action)
    }
    for layer:Layer in [.desk,.ipad] {
        let o=model(layer)
        o.padFullscreen = .swipe
        o.routeRemote={true}
        var gestures=[PointerGesture](), keys=[PadShortcut]()
        var succeed=false
        o.sendToPad={keys.append($0);return true}
        o.testGesture={gestures.append($0);return succeed}
        tap(o,o.viewMask)
        succeed=true
        tap(o,o.viewMask)
        precondition(gestures == [.videoUp,.videoUp] && keys.isEmpty)
        o.input(sample(o.viewMask));o.iPadSelectDown=now()-0.7;o.input(Pad())
        precondition(gestures.count==2 && keys == [.windowFull])
        tap(o,o.viewMask)
        precondition(gestures == [.videoUp,.videoUp,.videoDown])
        o.input(sample(o.viewMask));o.input(sample(o.viewMask|2048));o.input(Pad())
        precondition(gestures.count==3 && keys == [.windowFull])
        o.padFullscreen = .player
        tap(o,o.viewMask)
        o.padFullscreen = .doubleClick
        tap(o,o.viewMask)
        precondition(keys == [.windowFull,.videoFull] && gestures.last == .doubleClick)
        o.padFullscreen = .swipe
        tap(o,o.viewMask)
        precondition(gestures.last == .videoUp)
    }
    print("PASS   Default video swipe, interrupted drag retry, hold, exit, chord isolation and saved player choices")
}

do {
    let o=model(.desk)
    var mac=[CGKeyCode](),remote=[PadShortcut]()
    o.historyKey={code,flags in precondition(flags == .maskCommand); mac.append(code)}
    o.sendToPad={remote.append($0);return true}
    tap(o,Physical.l4.bit);tap(o,Physical.l5.bit)
    o.routeRemote={true}
    tap(o,Physical.l4.bit);tap(o,Physical.l5.bit)
    precondition(mac == [30,33] && remote == [.forward,.back])
    precondition(Physical.l4.title(.board)=="Copy" && Physical.l5.title(.board)=="Paste")
    print("PASS   L4 forward and L5 back on both devices with keyboard copy and paste preserved")
}

do {
    let text=AXUIElementCreateApplication(getpid())
    let o=model(.board)
    var enters=0,media=0
    o.inputField={text}
    o.typeText={_ in}
    o.enterKey={enters+=1}
    o.media={media+=1;return false}
    o.select("a");tap(o,2);tap(o,o.menuMask)
    precondition(enters==1 && media==0)
    o.change(.board);o.input(Pad());o.select("b");tap(o,2)
    o.inputField={nil}
    tap(o,o.menuMask)
    precondition(enters==1 && media==1)
    print("PASS   Start after typing requires the same focused field after B")
}

do {
    var flickDistance=0
    for choice in [CardSwipe.flick,.deep] {
        var elapsed=0.0, sent=[PointerReport](), times=[Double]()
        precondition(PointerGesture.card.perform(method:choice,remote:{true},post:{
            sent.append($0);times.append(elapsed);return true
        },delay:{elapsed+=$0},wheel:{_ in preconditionFailure("Flick sent a wheel packet")}))
        precondition(sent.first==PointerReport(buttons:1) && sent.last?.isRelease==true)
        let frames=sent.dropFirst().dropLast()
        precondition(frames.count>=2 && frames.allSatisfy{$0.x==0 && (-127 ... -1).contains($0.y) && $0.buttons==1})
        let travel=frames.map { -$0.y }
        precondition(travel==travel.sorted() && travel.first!<travel.last!)
        precondition(elapsed>0 && elapsed<0.2 && times.last==times.dropLast().last)
        let distance=travel.reduce(0,+)
        if choice == .flick {flickDistance=distance} else {precondition(distance>flickDistance)}
        for stop in [1,sent.count/2,sent.count-2] {
            var cut=[PointerReport]()
            precondition(!PointerGesture.card.perform(method:choice,remote:{cut.count<stop},post:{
                cut.append($0);return true
            },delay:{_ in}))
            precondition(cut==Array(sent.prefix(stop))+[PointerReport()])
        }
    }
    print("PASS   Two accelerating card flicks, immediate lift and release on route loss")
}

do {
    func noPointer(_ frame:PointerReport)->Bool {preconditionFailure("Wheel swipe sent a pointer report")}
    var forward=[UInt8]()
    for choice in [CardSwipe.scroll,.reverse] {
        var packets=[UInt8]()
        precondition(PointerGesture.card.perform(method:choice,remote:{true},post:noPointer,delay:{_ in},wheel:{
            packets.append($0);return true
        }))
        let header:UInt8=choice == .scroll ? 0x88:0x80
        precondition(packets.count>=2 && packets.allSatisfy{($0 & 0xf8)==header && (1...6).contains($0 & 7)})
        let ticks=packets.map{$0 & 7}
        precondition(ticks==ticks.sorted() && ticks.first!<ticks.last!)
        if choice == .scroll {forward=ticks} else {precondition(ticks==forward)}
        var cut=[UInt8]()
        precondition(!PointerGesture.card.perform(method:choice,remote:{cut.count<1},post:noPointer,delay:{_ in},wheel:{
            cut.append($0);return true
        }))
        precondition(cut==[packets[0]])
        cut=[]
        precondition(!PointerGesture.card.perform(method:choice,remote:{true},post:noPointer,delay:{_ in},wheel:{
            cut.append($0);return false
        }))
        precondition(cut==[packets[0]])
    }
    print("PASS   Opposite vertical wheel bursts stop on route loss or failed delivery")
}

do {
    for layer:Layer in [.ipad,.desk,.board] {
        let o=model(layer)
        o.routeRemote={true}
        var commands=[PadShortcut]()
        o.sendToPad={commands.append($0);return true}
        o.dictate={preconditionFailure("Mac dictation fired on iPad")}
        tap(o,Physical.center.bit)
        tap(o,Physical.center.bit)
        precondition(commands == [.dictation,.dictation] && o.voiceStart==nil)
    }
    let o=model(.desk)
    var mac=0
    o.dictate={mac+=1}
    o.input(sample(Physical.center.bit));o.routeRemote={true};o.input(Pad())
    precondition(mac==0)
    print("PASS   iPad center button routes Globe-D once per press, including with keyboard open")
}

do {
    let o=model(.desk)
    o.gestures=true
    var zoom=[CGKeyCode](), missions=0
    o.editorKey={code,flags in precondition(flags == .maskCommand);zoom.append(code)}
    o.mission={missions+=1}
    for sign in [1.0,-1.0,0.0] {
        var p=sample(0x2200000)
        o.input(p)
        Thread.sleep(forTimeInterval:0.052)
        p.leftX = -sign*0.5;p.px=sign*0.5
        if sign==0 {p.scroll=0.5;p.py=0.5}
        o.input(p);o.input(p);o.input(Pad())
    }
    precondition(zoom == [24,27] && missions==1)
    print("PASS   Optional two-pad zoom and Mission Control reach the Mac action once")
}

do {
    let o=model(.ipad)
    var swipes=0
    o.testGesture={kind in precondition(kind == .card);swipes+=1;return true}
    o.rebind(.r5,to:.extra(.dismiss),in:.ipad)
    tap(o,Physical.r5.bit)
    o.cards.arm(at:now()-1)
    tap(o,Physical.r5.bit)
    precondition(swipes==0)
    o.cards.move(PointerReport(x:20),at:now())
    tap(o,Physical.r5.bit);tap(o,Physical.r5.bit)
    precondition(swipes==1 && o.cards.active)
    o.cards.arm(at:now()-27)
    o.cards.move(PointerReport(x:12),at:now())
    tap(o,Physical.r5.bit)
    precondition(!o.cards.active && swipes==1)
    print("PASS   A remapped iPad swipe respects hover, timeout and fresh-aim requirements")
}

do {
    let suite="SteamController.CardSettings."+UUID().uuidString
    let defaults=UserDefaults(suiteName:suite)!
    defer {defaults.removePersistentDomain(forName:suite)}
    defaults.set("Extra long",forKey:"cardSwipe")
    precondition(CardSwipe.load(defaults) == .flick)
    for choice in CardSwipe.allCases {
        defaults.set(choice.rawValue,forKey:"cardGesture")
        precondition(CardSwipe.load(defaults) == choice)
        let o=model(.ipad)
        o.cardSwipe=choice
        var cards=0,commands=[PadShortcut]()
        o.testGesture={g in precondition(g == .card);cards+=1;return true}
        o.sendToPad={commands.append($0);return true}
        func aim(){
            o.cards.arm(at:now()-1)
            o.cards.move(PointerReport(x:26),at:now())
        }
        aim()
        tap(o,Physical.steam.bit)
        precondition(cards==1 && o.lastAction.hasPrefix(choice.rawValue))
        tap(o,Physical.x.bit)
        precondition(cards==1 && commands.isEmpty)
        aim()
        tap(o,Physical.x.bit)
        let alt:CardSwipe = choice == .scroll || choice == .reverse ? .flick:.scroll
        precondition(cards==2 && o.lastAction.hasPrefix(alt.rawValue) && commands.isEmpty)
        tap(o,Physical.b.bit)
        tap(o,Physical.x.bit)
        precondition(commands==[.home,.backspace])
    }
    print("PASS   Switcher Steam and X choose separate gestures, re-aim and return to Backspace")
}

do {
    // Crossing back to the Mac must not let a stale test button send a
    // gesture. It must also leave the physical controller's aim intact.
    let o=model(.desk)
    o.page=3
    o.live=true
    o.testGesture={_ in preconditionFailure("A test button acted without a remote pointer")}
    o.cards.arm(at:now()-1)
    o.cards.move(PointerReport(x:15),at:now())
    precondition(!o.canTryRemote)
    o.tryDirection(.right)
    o.trySelect()
    o.tryCardSwipe()
    precondition(o.cards.tap(at:now()) == .drag)
    print("PASS   iPad test controls ignore a stale view after returning to Mac")
}

do {
    for mode in PadConfirmation.allCases {
        let o=model(.ipad)
        o.padConfirmation=mode
        var commands=[PadShortcut]()
        o.sendToPad={commands.append($0);return true}
        tap(o,Physical.left.bit)
        tap(o,Physical.a.bit)
        tap(o,Physical.r4.bit)
        tap(o,Physical.r5.bit)
        precondition(commands==[.left,mode.key,mode.key,.back])
        precondition(mode.focusNext == (mode == .enterFocus || mode == .spaceFocus))
        o.remoteSelection.moved(CGPoint(x:16,y:0))
        tap(o,Physical.b.bit)
        precondition(commands.last == .back)
    }
    print("PASS   A and R4 preserve iPad focus, B and R5 move back, pointer restores browser back")
}

do {
    let mouse=TextFieldClick.Source.otherMouse, controller=TextFieldClick.Source.controller
    for layer:Layer in [.desk,.ipad,.steam,.play,.hub,.board] {
        for enabled in [true,false] {
            precondition(mouse.allows(layer,auto:enabled) == (layer == .board))
            precondition(controller.allows(layer,auto:enabled) == (layer == .board || (layer == .desk && enabled)))
        }
    }
    print("PASS   Only a controller can open the keyboard from the desktop, and only with Auto keyboard on")
}

do {
    let o=model(.desk)
    o.routeRemote={true}
    var sent=[PadShortcut]()
    o.sendToPad={sent.append($0);return true}
    o.rebind(.lb,to:.extra(.prevSection),in:.ipad)
    o.rebind(.rb,to:.extra(.nextSection),in:.ipad)
    for key:Physical in [.lb,.down,.rb,.right,.a,.l4,.l5] {tap(o,key.bit)}
    precondition(sent == [.previous,.down,.tab,.right,.play,.forward,.back])
    precondition(o.bindings.changes[.mac] == nil)
    print("PASS   iPad Files bumper profile changes panes without duplicate arrows or browser shortcuts")
}

do {
    var warnings=BatteryAlert()
    let levels:[Int?]=[nil,16,15,14,16,9,5,4,8,19,20,14,nil,4]
    precondition(levels.compactMap {warnings.warning($0)} == [15,5,14,4])
    precondition(Feedback.tone(370,350)==[0x83,2,250,114,1,94,1,0,0,0])
    precondition(Feedback.finderTune.reduce(0){$0+$1.1} < 80)
    print("PASS   Low battery thresholds and hysteresis, bounded haptic finder tones")
}
do {
    let o=model(.desk)
    var t=1.0
    var commands=[ControllerCommand]()
    o.shortcutTime={t}
    o.testCommand={commands.append($0)}
    o.media={preconditionFailure("Accidental media")}
    o.fullScreen={_ in preconditionFailure("Accidental fullscreen")}
    o.mission={preconditionFailure("Unexpected Mission Control")}
    o.dictate={preconditionFailure("Unexpected dictation")}
    o.mouseButton={_,_ in preconditionFailure("Unexpected mouse")}
    o.historyKey={_,_ in preconditionFailure("Unexpected history")}
    let pair=0x4040
    for mask in [64,pair,pair,16384,0,16384,pair,64,0] {o.input(sample(mask))}
    o.input(sample(pair));t+=0.81;o.input(sample(pair));o.input(sample(pair));o.input(Pad())
    o.input(sample(pair|2));t+=1.01;o.input(sample(pair|2));o.input(sample(2));o.input(Pad())
    precondition(commands == [.screenshot,.screenshot,.startRecording,.game])
    commands=[]
    for mask in [65536,65552,65552,16,0] {o.input(sample(mask))}
    for touch in [0x200000,0x2000000] {
        var p=sample(65536|touch)
        o.input(sample(65536));o.input(p)
        p.scroll=0.22;p.py=0.22;o.input(p);o.input(p)
        p.scroll=0.09;p.py=0.09;o.input(p)
        o.input(sample(65536));o.input(Pad())
    }
    precondition(commands == [.mute,.volume(2),.volume(-1)])
    commands=[]
    for mask in [128,384,0x20180,0x60180,0x60180,0x20180,128,0] {
        t+=0.021;o.input(sample(mask))
    }
    precondition(commands==[.help(true),.help(false)])
    var history=[CGKeyCode]()
    o.historyKey={history.append($0);_=$1}
    tap(o,Physical.l4.bit);tap(o,Physical.l5.bit)
    precondition(history == [30,33])
    var chord=ControllerChords()
    precondition(chord.sample(sample(pair),at:1,game:false,recording:true,desktop:true) == .stopRecording)
    precondition(chord.sample(sample(pair),at:3,game:false,recording:false,desktop:true) == nil)
    precondition(chord.sample(Pad(),at:4,game:false,recording:false,desktop:true) == nil)
    print("PASS   Chord suppression, staggered capture, recording, game, audio and four-grip help")
}
do {
    let o=model(.ipad)
    o.testCommand={_ in preconditionFailure()}
    var actions=[PadShortcut]()
    o.sendToPad={actions.append($0);return true}
    for key:Physical in [.lb,.down,.rb,.right,.a,.down,.r4,.b,.r5] {tap(o,key.bit)}
    precondition(actions == [.previous,.down,.tab,.right,.play,.down,.play,.back,.back])
    print("PASS   Default Files section, folder activation and back stay in the app without Return or Home")
}
do {
    let text="LB + RB? Files & Finder #1 · ⌘"
    let report=ControllerFeedback(topic:"Suggestion",text:text)
    let parts=URLComponents(url:report.issueURL!,resolvingAgainstBaseURL:false)!
    precondition(parts.host=="github.com" && parts.path=="/jessedalba-afk/steam-controller-for-mac/issues/new")
    precondition(parts.queryItems?.last?.value==report.report && parts.percentEncodedQuery!.contains("%2B"))
    precondition(ControllerFeedback(topic:"Test",text:"   ").issueURL==nil)
    precondition(ControllerFeedback(topic:"Test",text:String(repeating:"x",count:3000)).issueURL==nil)
    print("PASS   Feedback drafts preserve symbols and avoid oversized links")
}
do {
    let o=model(.ipad)
    o.miniPlayer=true
    var t=1.0, strokes=[PointerGesture](), keys=[PadShortcut]()
    o.shortcutTime={t}
    o.testGesture={strokes.append($0);return true}
    o.sendToPad={keys.append($0);return true}
    tap(o,Physical.b.bit)
    precondition(strokes == [.videoDown] && keys.isEmpty)
    o.input(sample(2));t+=0.6;o.input(Pad())
    precondition(strokes == [.videoDown] && keys == [.back])
    o.cards.arm(at:now()-1);o.cards.move(PointerReport(x:24),at:now())
    tap(o,4)
    precondition(strokes == [.videoDown,.card])
    o.cards.cancel()
    tap(o,4);tap(o,256);tap(o,8192);tap(o,2)
    precondition(keys == [.back,.backspace,.back,.up,.back])
    precondition(strokes == [.videoDown,.card])
    let mac=model(.desk)
    var missions=0
    mac.mission={missions+=1}
    tap(mac,65536|0x200000)
    precondition(missions==1)
    print("PASS   iPad B downward drag, held Back, X Backspace, switcher priority, Files and resting Steam thumb")
}

do {
    // A steady hold after a single swipe cannot accumulate one-way movement.
    for horizontal in [true,false] {
        var s=PageSwipe(), p=sample(0x2000000)
        s.sample(p,at:0)
        var packets=[Int]()
        for i in 1...180 {
            let v=i.isMultiple(of:2) ? 0.25:0.27
            if horizontal {p.leftX=v;p.scroll=0.035}
            else {p.scroll=v;p.leftX=0.025}
            s.sample(p,at:Double(i)/90)
            if let wheel=s.take() {
                precondition((wheel&16 != 0)==horizontal && i<=3)
                packets.append(Int(wheel&7))
            }
        }
        precondition(packets.first==1 && packets.reduce(0,+)==(horizontal ? 6:2))
    }
    var s=PageSwipe(),p=sample(0x2000000)
    s.sample(p,at:0)
    p.leftX=0.5;s.sample(p,at:0.011)
    precondition(s.take()!&7==1)
    p.leftX=0.42;s.sample(p,at:0.022)
    precondition(s.take()!&8==8)
    s.sample(p,at:0.055)
    precondition(s.take()==nil)
    var slow=PageSwipe(),ticks=0
    for i in 0...260 {
        p.leftX=Double(i)*0.004
        p.scroll=sin(Double(i))*0.008
        slow.sample(p,at:Double(i)*0.008)
        if let wheel=slow.take() {
            precondition(wheel&16 != 0 && wheel&7==1)
            ticks+=1
        }
    }
    precondition((25...26).contains(ticks))
    print("PASS   iPad finger scrolling starts at one tick, preserves slow travel, resists tremor and stops on reversal")
}
do {
    let o=model(.ipad)
    var actions=[PadShortcut]()
    o.sendToPad={actions.append($0);return true}
    tap(o,0x80000);tap(o,512)
    precondition(actions == [.previous,.tab])
    print("PASS   Bumpers always move through iPad sections")
}

do {
    // Explicit expected commands. A Files shortcut must never become Return
    // (rename), Space (preview) or a second pointer click after the press.
    for (mode,expected) in [(PadConfirmation.files,PadShortcut.openItem),(.filesDown,.openDown)] {
        let o=model(.ipad)
        o.padConfirmation=mode
        var commands=[PadShortcut]()
        o.sendToPad={commands.append($0);return true}
        tap(o,Physical.right.bit)
        tap(o,Physical.a.bit)
        tap(o,Physical.b.bit)
        precondition(commands == [.right,expected,.back])
    }
    precondition(PadShortcut.openItem.rawValue==79 && PadShortcut.openDown.rawValue==74)
    print("PASS   Files selection opens once and B goes back without sending Return or Space")
}

do {
    let o=model(.board)
    o.addressBrowser=getpid()
    o.row=0;o.col=0
    o.navigate(8192)
    precondition(o.siteIndex==0 && !o.usingPads)
    for position in [1,2,3,0] {
        o.navigate(2048)
        precondition(o.siteIndex==position)
    }
    o.navigate(4096)
    precondition(o.siteIndex==3)
    o.navigate(1024)
    precondition(o.siteIndex==nil && o.row==0 && o.col==8)
    var sent=[CGKeyCode]()
    o.sendArrow={sent.append($0)}
    var stick=Pad();stick.ry = -0.9;o.input(stick);o.input(Pad())
    precondition(sent==[125])
    var enters=0
    o.enterKey={enters+=1}
    tap(o,o.menuMask)
    precondition(enters==1 && o.layer == .desk && o.addressBrowser==nil)
    print("PASS   Address keyboard site choices, browser suggestions, Start and dismissal")
}

do {
    var feed=FeedScroll()
    precondition(feed.sample(sample(1024),at:0) == .wait)
    precondition(feed.sample(Pad(),at:0.07) == .pass)
    precondition(feed.sample(Pad(),at:0.08) == .pass)
    for direction in [8192,1024] {
        var packets=[UInt8]()
        for frame in 0..<90 {
            let action=feed.sample(sample(direction),at:Double(frame)/100)
            if case .scroll(let byte)=action {packets.append(byte)}
            else {precondition(action == .wait)}
        }
        precondition(packets.count>=13 && packets.count<=18)
        precondition(packets.allSatisfy{$0 == (direction==1024 ? 0x82:0x8A)})
        precondition(feed.sample(Pad(),at:0.91) == .pass)
    }
    precondition(feed.sample(sample(8192),at:1.0) == .wait)
    precondition(feed.sample(sample(8192|16384),at:1.04) == .pass)
    precondition(feed.sample(Pad(),at:1.07) == .pass)
    precondition(feed.sample(sample(1024),at:1.1) == .wait)
    precondition(feed.sample(Pad(),at:1.4) == .pass)
    print("PASS   Vertical taps send no wheel packets, holds scroll and modifiers cancel pending movement")
}

do {
    for gesture:PointerGesture in [.videoUp,.videoDown] {
        var reports=[PointerReport]()
        precondition(gesture.perform(windowed:true,remote:{true},post:{reports.append($0);return true},delay:{_ in}))
        let lift=reports.firstIndex(where:{$0.isRelease})!
        precondition(reports[..<lift].allSatisfy{$0.buttons==1})
        precondition(reports[lift...].allSatisfy{$0.buttons==0})
        precondition(reports.reduce(0){$0+$1.y}==0)
        precondition(reports[..<lift].reduce(0){$0+$1.y} == (gesture == .videoUp ? -114:114))
        reports=[]
        precondition(!gesture.perform(windowed:true,remote:{reports.count<4},post:{reports.append($0);return true},delay:{_ in}))
        precondition(reports.last?.isRelease == true)
    }
    let o=model(.ipad)
    o.padFullscreen = .docked
    var gestures=[PointerGesture]()
    o.testGesture={gestures.append($0);return true}
    tap(o,o.viewMask|8)
    precondition(o.padConfirmation == .files)
    tap(o,o.viewMask|8)
    precondition(o.padConfirmation == .space && gestures.isEmpty)
    o.notePlayerMotion(CGPoint(x:80,y:0))
    tap(o,o.viewMask);tap(o,o.viewMask)
    o.input(sample(o.viewMask));o.iPadSelectDown=now()-0.8;o.input(Pad())
    precondition(gestures==[.videoUp,.videoDown,.videoDown])
    print("PASS   Dock-friendly player releases before recentering, cancels safely and never toggles the window")
}

do {
    for swapped in [false,true] {
        let o=model(.ipad)
        o.padFullscreen = .docked
        o.swapMenu=swapped
        var keys=[PadShortcut]()
        o.sendToPad={keys.append($0);return true}
        o.testGesture={_ in preconditionFailure("Control Center fired a swipe")}
        o.input(sample(o.viewMask))
        for _ in 0..<10 {o.input(sample(o.viewMask|16))}
        o.input(sample(o.viewMask))
        o.input(Pad())
        precondition(keys == [.controlCenter] && o.voiceStart==nil && o.iPadSelectDown==nil)
    }
    print("PASS   Select and center open iPad Control Center once without triggering dictation or fullscreen")
}

do {
    let o=model(.ipad)
    var keys=[PadShortcut](), actions=[ControllerCommand]()
    o.sendToPad={keys.append($0);return true}
    o.testCommand={actions.append($0)}
    for direction in [1.0,-1.0] {
        var right=sample(65536|0x200000)
        o.input(sample(65536));o.input(right)
        for y in [0.21,0.4,0.62,0.31,0.02] {right.py=y*direction;o.input(right)}
        o.input(sample(65536));o.input(Pad())
    }
    precondition(keys==[.controlCenter,.controlCenter] && actions.isEmpty)
    var left=sample(65536|0x2000000)
    o.input(left);left.scroll=0.22;o.input(left);o.input(Pad())
    precondition(actions.isEmpty)
    print("PASS   iPad right-pad volume toggles exactly once per Steam hold, vertical left-pad travel never changes volume")
}
do {
    func wheel(_ speed:Double,_ reverse:Bool,_ horizontal:Bool=false)->Int {
        var swipe=PageSwipe(),p=Pad(),total=0
        if horizontal {p.lx=0.7} else {p.ly=0.7}
        for i in 1...30 {
            swipe.sample(p,at:Double(i)*0.012,verticalSpeed:speed,reverse:reverse)
            if let packet=swipe.take() {total += (packet&8==0 ? 1:-1)*Int(packet&7)}
        }
        return total
    }
    precondition(wheel(1,false) == -wheel(1,true))
    precondition(abs(wheel(0.5,false))<abs(wheel(1,false)))
    precondition(wheel(0.5,false,true) == wheel(2,true,true))
    print("PASS   Shared vertical speed and reverse settings preserve horizontal iPad page swipes")
}

do {
    let o=model(.ipad)
    var t=10.0, gestures=[PointerGesture](),keys=[PadShortcut]()
    o.miniPlayer=true;o.padFullscreen = .docked
    o.testGesture={gestures.append($0);return true}
    o.sendToPad={keys.append($0);return true}
    o.shortcutTime={t}
    o.notePlayerMotion(CGPoint(x:120,y:0))
    tap(o,8192);tap(o,1);tap(o,2)
    o.notePlayerMotion(CGPoint(x:2,y:1))
    tap(o,o.viewMask)
    precondition(gestures.isEmpty && o.lastAction.hasPrefix("Aim inside"))
    o.notePlayerMotion(CGPoint(x:70,y:0))
    tap(o,2)
    precondition(gestures == [.miniPlayer] && keys == [.up,.play])
    o.input(sample(2));t+=0.52;o.input(sample(2));t+=0.9;o.input(sample(2));o.input(Pad())
    precondition(keys == [.up,.play,.tab,.tab] && gestures == [.miniPlayer])
    tap(o,1);tap(o,256);tap(o,65536)
    precondition(Array(keys.suffix(3)) == [.play,.back,.home])
    o.padConfirmation = .files
    tap(o,8192);tap(o,2)
    precondition(keys.last == .back && gestures == [.miniPlayer])
    o.padConfirmation = .space
    o.cards.arm(at:t);tap(o,2)
    precondition(keys.last == .home && !o.cards.active)
    precondition(!keys.contains(.close) && !keys.contains(.windowFull))
    print("PASS   Docked B after D-pad and A, channel section scan, Home, Files and switcher isolation")
}

do {
    let o=model(.ipad)
    var t=10.0,gestures=[PointerGesture]()
    o.shortcutTime={t};o.testGesture={gestures.append($0);return true}
    o.miniPlayer=true;o.padFullscreen = .docked
    o.notePlayerMotion(CGPoint(x:80,y:0))
    func swipe(_ points:[Double],dx:Double=0,step:Double=0.04) {
        o.input(Pad())
        var p=sample(0x2000000)
        for (index,y) in points.enumerated() {
            p.leftX=dx*Double(index);p.scroll=y;t+=step;o.input(p)
        }
        o.input(Pad())
    }
    swipe([0.1,-0.2,-0.9]);swipe([0.8,0.4,-0.6],dx:0.26)
    swipe([0.9,0.5,-0.6],step:0.18)
    precondition(gestures.isEmpty)
    swipe([0.8,0.3,-0.4,-0.8,0.9,-0.9])
    precondition(gestures == [.miniPlayer])
    o.padConfirmation = .files;swipe([0.9,0.4,-0.4])
    precondition(gestures == [.miniPlayer])
    o.padConfirmation = .space
    o.cards.arm(at:t-1)
    o.cards.move(PointerReport(x:20),at:t)
    swipe([0.8,0.2,-0.7]);swipe([-0.6,-0.55,0.7],dx:0.19)
    precondition(gestures == [.miniPlayer])
    swipe([-0.6,-0.4,0.3,0.7]);swipe([-0.9,0.1,0.9])
    precondition(gestures == [.miniPlayer,.card])
    var reports=[PointerReport]()
    precondition(PointerGesture.miniPlayer.perform(windowed:true,remote:{true},post:{reports.append($0);return true},delay:{_ in}))
    let lift=reports.firstIndex(where:{$0.isRelease})!
    precondition(reports[..<lift].reduce(0){$0+$1.y} == 192)
    precondition(reports[lift...].allSatisfy{$0.buttons==0} && reports.reduce(0){$0+$1.y}==0)
    print("PASS   Left pad distinguishes app dismissal, video pull, horizontal motion and normal scrolling")
}

do {
    for swap in [false,true] {
        let o=model(.ipad)
        o.swapMenu=swap
        var t=10.0,gestures=[PointerGesture](),keys=[PadShortcut]()
        o.shortcutTime={t};o.testGesture={gestures.append($0);return true}
        o.sendToPad={keys.append($0);return true}
        o.cards.arm(at:t-1)
        tap(o,o.menuMask)
        precondition(gestures.isEmpty && keys.isEmpty)
        o.cards.move(PointerReport(x:22),at:t)
        let held=sample(o.menuMask)
        o.input(held);t+=0.6;o.input(held);t+=0.9;o.input(held)
        precondition(gestures == [.card])
        o.cards.move(PointerReport(x:24),at:t);t+=0.14;o.input(held)
        precondition(gestures == [.card])
        t+=0.3;o.input(held);o.input(Pad())
        precondition(gestures == [.card,.card] && keys.isEmpty)
        o.cards.arm(at:t-30);tap(o,o.menuMask)
        precondition(!o.cards.active && gestures.count==2 && keys.isEmpty)
        tap(o,o.menuMask)
        precondition(keys==[.play])
    }
    print("PASS   Start clears only freshly aimed cards, stops on release or timeout and never plays on dismissal")
}

do {
    let o=model(.desk)
    var remote=true,t=10.0,results=[String]()
    o.routeRemote={remote};o.shortcutTime={t}
    o.testCapture={device,record in results.append((device ? "pad":"mac")+(record ? " movie":" photo"))}
    let pair=sample(0x4040)
    o.input(pair);o.input(Pad())
    o.input(pair);t+=0.9;o.input(pair);o.input(Pad())
    o.input(pair);remote=false;o.input(Pad())
    o.input(pair);o.input(Pad())
    precondition(results == ["pad photo","pad movie","mac photo"])
    print("PASS   Start + Select targets iPad screenshots and movies and cancels on a display crossing")
}

do {
    precondition(Mac.seekKey(bundle:"com.google.Chrome",title:"Video - YouTube",forward:true)==37)
    precondition(Mac.seekKey(bundle:"com.apple.Safari",title:"Video - YouTube",forward:false)==38)
    precondition(Mac.seekKey(bundle:"com.apple.QuickTimePlayerX",title:"clip",forward:false)==123)
    for remote in [false,true] {
        let o=model(remote ? .ipad:.desk)
        var t=1.0,commands=[ControllerCommand](),keys=[PadShortcut]()
        o.shortcutTime={t}
        o.testCommand={commands.append($0)}
        o.sendToPad={keys.append($0);return true}
        o.mission={preconditionFailure("Unexpected Mission Control")}
        var p=sample(65536|0x2000000|0x200000)
        o.input(p)
        for (x,y) in [(0.01,0.01),(0.23,0.05),(0.5,0.35),(0.23,0.4)] {
            t+=0.11;p.leftX=x;p.scroll=y;o.input(p)
        }
        o.input(sample(65536));o.input(Pad())
        if remote {precondition(keys == [.right,.right,.left] && commands.isEmpty)}
        else {precondition(commands == [.seek(true),.seek(true),.seek(false)] && keys.isEmpty)}
    }
    print("PASS   Steam + horizontal left pad seeks both ways without volume, Home or Mission Control")
}
