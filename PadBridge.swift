import Cocoa

// Read the two Universal Control routing bits separately. This notification
// is undocumented, so keep the edge heuristic for older systems.
struct ControlRoute: Equatable {
    let pointer:Bool
    let keyboard:Bool
    init(_ bits:UInt64) {
        pointer = bits & 2 != 0
        keyboard = bits & 1 != 0
    }
    private static let token:Int32? = {
        var value:Int32 = 0
        let key = "user.uid.\(getuid()).com.apple.universalcontrol.inputstate"
        return notify_register_check(key,&value) == 0 ? value:nil
    }()
    static var live:ControlRoute? {
        var bits:UInt64 = 0
        guard let token, notify_get_state(token,&bits) == 0 else {return nil}
        return ControlRoute(bits)
    }
}

enum PadShortcut:UInt8 {
    case openItem=79, openDown=74, controlCenter=75
    case left=108, right=114, up=117, down=100, tab=116, previous=115, escape=101, enter=110, dictation=68
    case videoFull = 86, windowFull = 71, backspace = 88, close = 87, switcher = 85, home = 72, alternate = 67, play = 80, back = 66, forward = 70}
enum PadResult:Equatable {
    case ready, sent, noDriver, noService, noFocus, returned
    var label:String {
        switch self {
        case .ready:return "Virtual keyboard ready"
        case .sent:return "Shortcut sent"
        case .noDriver:return "Enable Karabiner in Driver Extensions"
        case .noService:return "iPad helper unavailable"
        case .noFocus:return "Click in the iPad window and try again"
        case .returned:return "Move the pointer to iPad first"
        }
    }
}

enum PadBridge {
    static let queue = DispatchQueue(label:"SteamController.iPad",qos:.userInitiated)
    static private(set) var stickReports = 0
    static private(set) var padReports = 0
    static func pointer(_ frame:PointerReport,crossing:Bool = false,stick:Bool = false) {
        let created = now()
        queue.async {
            guard frame.isRelease || now()-created < 0.060 else {return}
            guard frame.isRelease || ControlRoute.live?.pointer == true || (crossing && frame.buttons == 0) else {return}
            if transact(nil,created:created,pointer:frame) == .sent, !crossing, frame.x != 0 || frame.y != 0 {
                DispatchQueue.main.async {
                    if stick {stickReports += 1} else {padReports += 1}
                }
            }
        }
    }
    static func scroll(_ packet:UInt8,finger:Bool=false,complete:@escaping(Bool)->Void) {
        let created = now()
        queue.async {
            guard now()-created < (finger ? 0.019:0.045), ControlRoute.live?.pointer == true else {return}
            let result = transact(nil,created:created,wheel:packet)
            DispatchQueue.main.async {complete(result == .sent)}
        }
    }
    static func run(_ action:PadShortcut?,complete:@escaping(PadResult)->Void) {
        let created = now()
        queue.async {
            let result = transact(action,created:created)
            DispatchQueue.main.async {complete(result)}
        }
    }
    static func route(_ route:ControlRoute?) -> UInt8? {
        guard let route,route.pointer else {return nil}
        return route.keyboard ? 75:70 // K = keyboard ready, F = request focus
    }
    private static func transact(_ action:PadShortcut?,created:Double,wheel:UInt8? = nil,pointer:PointerReport? = nil) -> PadResult {
        let fd = socket(AF_UNIX,SOCK_STREAM,0)
        guard fd >= 0 else {return .noService}
        defer { Darwin.close(fd) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of:&address.sun_path) {
            $0.copyBytes(from:"/var/run/steamcontroller-home.sock".utf8CString.map{UInt8(bitPattern:$0)})
        }
        var one:Int32 = 1, timeout = timeval(tv_sec:0,tv_usec:850000)
        setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&one,socklen_t(MemoryLayout.size(ofValue:one)))
        setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&timeout,socklen_t(MemoryLayout.size(ofValue:timeout)))
        setsockopt(fd,SOL_SOCKET,SO_SNDTIMEO,&timeout,socklen_t(MemoryLayout.size(ofValue:timeout)))
        let connected = withUnsafePointer(to:&address) {
            $0.withMemoryRebound(to:sockaddr.self,capacity:1) {
                connect(fd,$0,socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else {return .noService}
        func ask(_ request:UInt8)->UInt8 {
            var byte = request
            guard write(fd,&byte,1) == 1,read(fd,&byte,1) == 1 else {return 0}
            return byte
        }
        if let pointer {
            let data:[UInt8] = [77,UInt8(truncatingIfNeeded:pointer.x),UInt8(truncatingIfNeeded:pointer.y),pointer.buttons]
            var result:UInt8 = 0
            guard write(fd,data,4)==4,read(fd,&result,1)==1,result==83 else {return .noService}
            return .sent
        }
        if let wheel {
            guard now()-created < 0.045,ControlRoute.live?.pointer == true else {return .returned}
            return ask(wheel) == 83 ? .sent:.noService
        }
        let response = ask(action?.rawValue ?? 63)
        guard response == 82 else {return response == 68 ? .noDriver:.noService}
        guard action != nil else {return .ready}
        guard now()-created < 0.45,let mode = route(ControlRoute.live) else {return .returned}
        guard ask(mode) == 75 else {return .noService}
        let until = now()+0.5
        repeat {
            guard let state=ControlRoute.live,state.pointer else {return .returned}
            if state.keyboard {
                return ask(89) == 83 ? .sent:.noService
            }
            Thread.sleep(forTimeInterval:0.012)
        } while now()<until
        return .noFocus
    }
}

// Reserve a fast pull from the top rim in video mode. All other touches
// stay with normal scrolling, including strokes that change direction.
struct PlayerStroke {
    enum Result {case pass, consume, lower}
    private var start:CGPoint?
    private var began=0.0
    private var last=0.0
    private var passthrough=false
    private var used=false
    mutating func sample(_ p:Pad,at t:Double,newTouch:Bool) -> Result {
        guard p.held(0x2000000) else {self=PlayerStroke();return .pass}
        if used {return .consume}
        guard !passthrough,PageSwipe.eligible(p) else {passthrough=true;return .pass}
        if newTouch && p.scroll>=0.65 {
            start=CGPoint(x:p.leftX,y:p.scroll)
            began=t;last=t
        }
        guard let start,t-began<=0.32,t-last<0.09,
              abs(p.leftX-start.x)<0.23,p.scroll-start.y<0.1 else {
            passthrough=true;return .pass
        }
        last=t
        guard start.y-p.scroll>=1.0 else {return .consume}
        used=true
        return .lower
    }
}

// Only start measuring a new stroke after arming and lifting the thumb.
// Horizontal travel belongs to the carousel. Downward or diagonal motion
// cannot turn into a dismissal until the next touch.
struct CardStroke {
    enum Result {case consume, carousel, dismiss}
    private var origin:CGPoint?
    private var horizontal=false
    private var locked=true
    private var last=0.0
    mutating func sample(_ p:Pad,at t:Double) -> Result {
        guard p.held(0x2000000) else {
            origin=nil;horizontal=false;locked=false
            return .carousel
        }
        guard !locked,PageSwipe.eligible(p) else {locked=true;return .consume}
        if horizontal {return .carousel}
        let pos=CGPoint(x:p.leftX,y:p.scroll)
        guard let origin else {self.origin=pos;last=t;return .consume}
        guard t-last<0.09 else {locked=true;return .consume}
        last=t
        let dx=abs(pos.x-origin.x),dy=pos.y-origin.y
        if dx>=0.08 && dx>abs(dy) {horizontal=true;return .carousel}
        if dy < -0.12 || dx>0.22 {locked=true;return .consume}
        guard dy>=0.38,dy>2*dx else {return .consume}
        locked=true
        return .dismiss
    }
}

// Universal Control reports the destination, not the iPad's foreground UI.
// Only arm after a successful App Switcher command. Never fall through to
// Command-W or click a random location when a gesture cannot be sent.
struct CardDismissal {
    private var opened:Double?
    var active:Bool {opened != nil}
    private var distance=0.0
    private var lastMove:Double?
    enum Tap {case ordinary,wait,drag}
    mutating func arm(at time:Double) {opened=time;distance=0;lastMove=nil}
    mutating func cancel() {opened=nil;distance=0;lastMove=nil}
    mutating func clearAim() {distance=0;lastMove=nil}
    func settled(at time:Double) -> Bool {
        guard let lastMove else {return false}
        return distance>=8 && time-lastMove>=0.32
    }
    mutating func move(_ frame:PointerReport,at time:Double) {
        guard let start=opened else {return}
        if frame.buttons != 0 {cancel();return}
        if time-start>0.16 && (frame.x != 0 || frame.y != 0) {
            distance+=hypot(Double(frame.x),Double(frame.y))
            lastMove=time
        }
    }
    mutating func tap(at time:Double) -> Tap {
        guard let start=opened else {return .ordinary}
        guard time-start<25 else {cancel();return .wait}
        guard time-start >= 0.36 && distance>=8 else {return .wait}
        arm(at:time)
        return .drag
    }
    static func perform(remote:()->Bool,post:(PointerReport)->Bool,delay:(Double)->Void) -> Bool {
        PointerGesture.card.perform(remote:remote,post:post,delay:delay)
    }
}

enum CardSwipe:String,CaseIterable {
    case flick="Quick flick", deep="Deep flick", scroll="Scroll", reverse="Reverse scroll"

    static func load(_ defaults:UserDefaults = .standard) -> Self {
        // Previous versions persisted a drag distance, including a long
        // plateau at the top of the screen. Never reuse it as a gesture.
        Self(rawValue:defaults.string(forKey:"cardGesture") ?? "") ?? .flick
    }
    var hint:String {
        switch self {
        case .flick:return "A fast lift for the top row. Aim at the lower half of the card."
        case .deep:return "A longer flick for cards near the bottom of the screen."
        case .scroll:return "Scroll up over the card without dragging the pointer to the edge."
        case .reverse:return "Use if Scroll pulls the card down on your iPad."
        }
    }
}
enum PointerGesture {
    case card,videoUp,videoDown,miniPlayer,doubleClick,singleClick
    func perform(method:CardSwipe = .flick,windowed:Bool=false,remote:()->Bool,post:(PointerReport)->Bool,delay:(Double)->Void,
                 wheel:(UInt8)->Bool = {_ in false}) -> Bool {
        guard remote() else {return false}
        if self == .card && (method == .scroll || method == .reverse) {
            // One vertical stroke over the hovered card. Same polarity as a
            // left-pad upstroke. No button-down or follow-up click.
            let base:UInt8=method == .scroll ? 0x88:0x80
            for ticks:UInt8 in [1,2,3,4,5,6] {
                if ticks>1 {delay(0.012)}
                guard remote(),wheel(base | ticks) else {return false}
            }
            return remote()
        }
        var released=false
        defer {if !released {_ = post(PointerReport())}}
        guard post(PointerReport(buttons:1)) else {return false}
        switch self {
        case .card:
            // The screen edge clamps relative motion. Release during the
            // fast part of the stroke, before the pointer dwells at the edge.
            let path=method == .deep ? [3,5,8,12,17,24,33,45,60,79,101,125]
                                     : [2,4,7,10,15,22,32,47,69,99]
            for (index,amount) in path.enumerated() {
                delay(index==0 ? 0.045:0.009)
                guard remote(),post(PointerReport(y: -amount,buttons:1)) else {return false}
            }
        case .singleClick:
            delay(0.045)
        case .doubleClick:
            delay(0.036)
            guard post(PointerReport()) else {return false}
            delay(0.056)
            guard remote(),post(PointerReport(buttons:1)) else {return false}
            delay(0.036)
        case .videoUp,.videoDown,.miniPlayer:
            let sign = self == .videoUp ? -1 : 1
            delay(0.055)
            // A short flick leaves room above the player. Release before
            // returning so the next gesture starts away from the title bar.
            // The player needs more travel to collapse than to leave
            // fullscreen. Keep both gestures inside the window when aimed
            // at the upper half of the video.
            let path = self == .miniPlayer ? [2,4,7,11,15,20,25,30,36,42] :
                windowed ? [2,4,7,11,15,20,25,30]:[2,4,7,11,15,20,25,30,36,42,49,55]
            for amount in path {
                guard remote(),post(PointerReport(y:amount*sign,buttons:1)) else {return false}
                delay(0.011)
            }
            if windowed {
                released=post(PointerReport())
                guard released else {return false}
                delay(0.06)
                for amount in path {
                    guard remote(),post(PointerReport(y: -sign*amount)) else {return false}
                    delay(0.011)
                }
                return remote()
            }
        }
        released=post(PointerReport())
        return released && remote()
    }
}
extension PadBridge {
    static func gesture(_ kind:PointerGesture,method:CardSwipe = .flick,windowed:Bool=false,complete:@escaping (Bool)->Void) {
        let begin=now()
        queue.async {
            guard now()-begin < 0.18 else {
                DispatchQueue.main.async {complete(false)}
                return
            }
            let sent=kind.perform(method:method,windowed:windowed,remote:{
                ControlRoute.live?.pointer == true && now()-begin < 0.7
            },post:{transact(nil,created:begin,pointer:$0) == .sent},
            delay:{Thread.sleep(forTimeInterval:$0)},
            wheel:{transact(nil,created:now(),wheel:$0) == .sent})
            DispatchQueue.main.async {complete(sent)}
        }
    }
}
