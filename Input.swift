import Cocoa
import IOKit.hid

// Valve Triton report layout, little endian. Offsets include the report ID.
struct Pad {
    var acceleration:SIMD3<Double>?
    var bits = 0
    var lx = 0.0, ly = 0.0, rx = 0.0, ry = 0.0
    var leftX = 0.0, px = 0.0, py = 0.0, scroll = 0.0
    var lt = 0, rt = 0
    init() {}
    init?(_ p: UnsafeBufferPointer<UInt8>, readMotion:Bool = false) {
        guard p.count >= 30, p[0] == 0x45 || p[0] == 0x42 else { return nil }
        func word(_ i:Int) -> Int { Int(p[i]) | (Int(p[i+1]) << 8) }
        func axis(_ i:Int) -> Double { Double(Int16(truncatingIfNeeded: word(i))) / 32768 }
        bits = word(2) | (word(4) << 16)
        if readMotion && p[0] == 0x45 && p.count >= 46 {acceleration=SIMD3(axis(34),axis(36),axis(38))*2}
        lt = word(6); rt = word(8)
        lx = axis(10); ly = axis(12); rx = axis(14); ry = axis(16)
        leftX = axis(18); scroll = axis(20); px = axis(24); py = axis(26)
    }
    func held(_ mask:Int) -> Bool { bits & mask != 0 }
}

final class Receiver {
    private var manager = IOHIDManagerCreate(nil,0)
    var device: IOHIDDevice?
    var receive: (Pad)->Void = {_ in}
    var disconnected: ()->Void = {}
    var battery: Int?
    var last = 0.0
    var opened = false
    var ready = false
    var readMotion = false
    var samples = 0
    private var originalTicks:Int?
    private var appliedTicks:Int?
    var nativeMoves = 0
    var lastNative = -100.0
    var lastOverride = -100.0
    var conflicts = 0
    var lastAttempt = -100.0
    private(set) var exclusive=false
    // Only this manager's two Valve product IDs are eligible. Drop the grab
    // for native Steam Input, iPad handoff, permission loss or a stalled stream.
    func gameAccess(_ requested:Bool) -> Bool {
        if requested == exclusive {return true}
        guard opened else {return false}
        // A closed, scheduled manager can reopen successfully yet deliver
        // no reports. Give each access mode a fresh stream and callbacks.
        func reconnect(seize:Bool) {
            IOHIDManagerUnscheduleFromRunLoop(manager,CFRunLoopGetMain(),CFRunLoopMode.commonModes.rawValue)
            // Retire the old stream on its main run loop before changing owner.
            IOHIDManagerRegisterInputReportCallback(manager,nil,nil)
            IOHIDManagerRegisterDeviceMatchingCallback(manager,nil,nil)
            IOHIDManagerRegisterDeviceRemovalCallback(manager,nil,nil)
            IOHIDManagerClose(manager,0)
            manager = IOHIDManagerCreate(nil,0)
            device=nil;ready=false;opened=false;exclusive=false
            last=0;lastNative = -100
            start(seize:seize)
        }
        reconnect(seize:requested)
        if requested && !opened {reconnect(seize:false)}
        return opened && exclusive == requested
    }
    func retryOpen() {
        guard !opened && ProcessInfo.processInfo.systemUptime-lastAttempt > 1 else {return}
        lastAttempt = ProcessInfo.processInfo.systemUptime
        opened = IOHIDManagerOpen(manager,0) == 0
    }
    func start(seize:Bool=false) {
        IOHIDManagerSetDeviceMatchingMultiple(manager,[0x1303,0x1302].map{["VendorID":0x28de,"ProductID":$0]} as CFArray)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager,{ctx,result,_,device in
            let r = Unmanaged<Receiver>.fromOpaque(ctx!).takeUnretainedValue()
            if result == 0 && r.device == nil { r.device = device }
        },context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager,{ctx,_,_,device in
            let r = Unmanaged<Receiver>.fromOpaque(ctx!).takeUnretainedValue()
            if let old = r.device, CFEqual(old,device) {
                r.originalTicks = nil; r.appliedTicks = nil
                r.device = nil; r.last = 0; r.lastNative = -100; r.ready = false; r.battery = nil; r.disconnected()
            }
        },context)
        IOHIDManagerRegisterInputReportCallback(manager,{ctx,result,_,_,id,p,n in
            guard result == 0 else {return}
            let r = Unmanaged<Receiver>.fromOpaque(ctx!).takeUnretainedValue()
            if id == 0x40 && n >= 4 && (p[2] != 0 || p[3] != 0) {
                r.nativeMoves += 1
                r.lastNative = ProcessInfo.processInfo.systemUptime
                if r.ready && r.lastNative-r.lastOverride > 0.15 {r.conflicts += 1}
            }
            if id == 0x43 && n >= 3 && p[2] <= 100 { r.battery = Int(p[2]) }
            if let pad = Pad(UnsafeBufferPointer(start:p,count:n),readMotion:r.readMotion) {
                r.samples += 1
                r.last = ProcessInfo.processInfo.systemUptime
                r.receive(pad)
            }
        },context)
        IOHIDManagerScheduleWithRunLoop(manager,CFRunLoopGetMain(),CFRunLoopMode.commonModes.rawValue)
        opened = IOHIDManagerOpen(manager,seize ? IOOptionBits(kIOHIDOptionsTypeSeizeDevice):0) == kIOReturnSuccess
        exclusive = opened && seize
        if opened, device == nil, let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> {
            device = devices.first
        }
    }
    // Temporary desktop-emulation override. Firmware restores it when heartbeats stop.
    func heartbeat() {
        restorePointerSpeed()
        guard let d = device else {return}
        var bytes:[UInt8] = [1,0x87,3,9,0,0] + Array(repeating:0,count:58)
        lastOverride = ProcessInfo.processInfo.systemUptime
        ready = IOHIDDeviceSetReport(d,kIOHIDReportTypeFeature,1,&bytes,64) == 0
    }
}

enum PointerBounds {
    // CGEvent coordinates are top-left based. Never accumulate virtual travel
    // beyond an edge. Keep the tangential component of a diagonal stroke.
    static func clamp(_ p:CGPoint,to frames:[CGRect]) -> CGPoint {
        if frames.contains(where:{$0.contains(p)}) {return p}
        var best = p, distance = Double.infinity
        for f in frames where f.width >= 1 && f.height >= 1 {
            let q = CGPoint(x:min(max(p.x,f.minX),f.maxX-1),y:min(max(p.y,f.minY),f.maxY-1))
            let d = hypot(q.x-p.x,q.y-p.y)
            if d < distance {best = q;distance = d}
        }
        return best
    }
    static func step(_ p:CGPoint,by delta:CGPoint,frames:[CGRect]) -> (point:CGPoint,delta:CGPoint) {
        let origin = clamp(p,to:frames)
        let next = clamp(CGPoint(x:origin.x+delta.x,y:origin.y+delta.y),to:frames)
        return (next,CGPoint(x:next.x-origin.x,y:next.y-origin.y))
    }
    static var displays:[CGRect] {
        let screens = NSScreen.screens
        guard let main = screens.first else {return []}
        return screens.map {
            let frame = $0.frame
            return CGRect(x:frame.minX,y:main.frame.maxY-frame.maxY,width:frame.width,height:frame.height)
        }
    }
}

enum Mac {
    static func key(_ code:CGKeyCode,_ flags:CGEventFlags = [],text:String? = nil) {
        for down in [true,false] {
            guard let e = CGEvent(keyboardEventSource:nil,virtualKey:code,keyDown:down) else {continue}
            e.flags = flags
            if let s = text {
                let units = Array(s.utf16)
                e.keyboardSetUnicodeString(stringLength:units.count,unicodeString:units)
            }
            e.post(tap:.cghidEventTap)
        }
    }
    static func mouse(_ type:CGEventType, _ button:CGMouseButton = .left, dx:Double = 0,dy:Double = 0, clicks:Int = 0, desktop:Bool = true) {
        guard let origin = CGEvent(source:nil)?.location else {return}
        let (point,movement) = PointerBounds.step(origin,by:CGPoint(x:dx,y:dy),frames:desktop ? PointerBounds.displays:[])
        if desktop && (dx != 0 || dy != 0) && origin == point {return}
        let e = CGEvent(mouseEventSource:CGEventSource(stateID:.hidSystemState),mouseType:type,mouseCursorPosition:point,mouseButton:button)
        e?.setIntegerValueField(.mouseEventDeltaX,value:Int64(movement.x))
        e?.setIntegerValueField(.mouseEventDeltaY,value:Int64(movement.y))
        e?.setIntegerValueField(.mouseEventClickState,value:Int64(clicks))
        e?.post(tap:.cghidEventTap)
    }
    static func wheel(_ amount:Double,horizontal:Double = 0) {
        guard abs(amount) >= 1 || abs(horizontal) >= 1 else {return}
        CGEvent(scrollWheelEvent2Source:nil,units:.pixel,wheelCount:2,wheel1:Int32(amount),wheel2:Int32(horizontal),wheel3:0)?.post(tap:.cghidEventTap)
    }
    static func focusedEditor() -> Bool? {
        var focused:CFTypeRef?, role:CFTypeRef?
        guard let front=NSWorkspace.shared.frontmostApplication else {return nil}
        let system = AXUIElementCreateApplication(front.processIdentifier)
        AXUIElementSetMessagingTimeout(system,0.15)
        guard AXUIElementCopyAttributeValue(system,kAXFocusedUIElementAttribute as CFString,&focused) == .success, let item = focused else {return nil}
        let element = item as! AXUIElement
        AXUIElementSetMessagingTimeout(element,0.12)
        guard AXUIElementCopyAttributeValue(element,kAXRoleAttribute as CFString,&role) == .success else {return nil}
        if ["AXTextField","AXTextArea","AXComboBox","AXSearchField","AXSecureTextField"].contains(role as? String ?? "") {return true}
        var editable:CFTypeRef?
        AXUIElementCopyAttributeValue(element,"AXEditable" as CFString,&editable)
        return editable as? Bool == true
    }
    static func textFocused() -> Bool {focusedEditor() == true}
    enum ScreenAction {case player, window, focusVideo}
    static let browsers = FocusItem.browsers
    static func screenAction(bundle:String,held:Bool,editing:Bool?) -> ScreenAction {
        if held || !browsers.contains(bundle.lowercased()) {return .window}
        return editing == false ? .player:.focusVideo
    }
    static func fullScreen(_ held:Bool) -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication else {return false}
        let action = screenAction(bundle:app.bundleIdentifier ?? "",held:held,editing:held ? nil:focusedEditor())
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {return false}
        switch action {
        case .player: return sendToWindow(app,playerFullscreen:true)
        case .window: key(3,[.maskControl,.maskCommand])
        case .focusVideo: return false
        }
        return true
    }
}

extension Receiver {
    // Valve setting 13 is relative trackpad ticks per pixel. Larger values
    // slow the native pointer. Do not write without a restorable baseline.
    static func nativeTicks(original:Int,macSpeed:Double,scale:Double,assist:Bool) -> Int {
        let gain = max(0.5,min(10.0,macSpeed*scale*(assist ? 2:1)))
        return max(5,min(255,Int((Double(original)/gain).rounded())))
    }
    private func readTicks(_ d:IOHIDDevice) -> Int? {
        queryTicks(d) ?? queryTicks(d)
    }
    private func queryTicks(_ d:IOHIDDevice) -> Int? {
        var request:[UInt8] = [1,0x89,3,13,0,0]+Array(repeating:0,count:58)
        guard IOHIDDeviceSetReport(d,kIOHIDReportTypeFeature,1,&request,64) == kIOReturnSuccess else {return nil}
        // Bluetooth includes the report ID in the returned 65-byte buffer.
        var reply = [UInt8](repeating:0,count:128), size = 128
        reply[0] = 1
        guard IOHIDDeviceGetReport(d,kIOHIDReportTypeFeature,1,&reply,&size) == kIOReturnSuccess,
              size >= 6, reply.prefix(4).elementsEqual([1,0x89,3,13]) else {return nil}
        let ticks = Int(reply[4])+256*Int(reply[5])
        return (5...255).contains(ticks) ? ticks:nil
    }
    private func setTicks(_ ticks:Int,on d:IOHIDDevice) -> Bool {
        var request:[UInt8] = [1,0x87,3,13,UInt8(ticks),0]+Array(repeating:0,count:58)
        return IOHIDDeviceSetReport(d,kIOHIDReportTypeFeature,1,&request,64) == kIOReturnSuccess
    }
    func tunePointer(macSpeed:Double,scale:Double,assist:Bool) -> Bool {
        guard let d = device, let original = originalTicks ?? readTicks(d) else {return false}
        originalTicks = original
        let ticks = Self.nativeTicks(original:original,macSpeed:macSpeed,scale:scale,assist:assist)
        if appliedTicks == ticks {return true}
        guard setTicks(ticks,on:d),readTicks(d) == ticks else {restorePointerSpeed();return false}
        appliedTicks = ticks
        return true
    }
    func restorePointerSpeed() {
        guard let original = originalTicks, let d = device else {return}
        appliedTicks = nil
        if setTicks(original,on:d) {originalTicks = nil}
    }
    @discardableResult func nativeMouse(_ enabled:Bool = true) -> Bool {
        guard let d = device else { return false }
        var bytes:[UInt8] = [1,0x87,3,9,enabled ? 1:0,0] + Array(repeating:0,count:58)
        return IOHIDDeviceSetReport(d,kIOHIDReportTypeFeature,1,&bytes,64) == kIOReturnSuccess
    }
}

// Geometry in AppKit points. The controller's vertical delta is positive down.
enum CrossingEdge:String,CaseIterable {
    case left = "Left", right = "Right", top = "Top", bottom = "Bottom"
    func reaches(_ point:CGPoint,delta:CGPoint,frames:[CGRect]) -> Bool {
        guard let f = frames.first(where:{$0.contains(point)}) else {return false}
        var beyond = point
        switch self {
        case .left:
            guard delta.x < 0, point.x+delta.x <= f.minX+1 else {return false}
            beyond.x = f.minX-1
        case .right:
            guard delta.x > 0, point.x+delta.x >= f.maxX-1 else {return false}
            beyond.x = f.maxX+1
        case .bottom:
            guard delta.y > 0, point.y-delta.y <= f.minY+1 else {return false}
            beyond.y = f.minY-1
        case .top:
            guard delta.y < 0, point.y-delta.y >= f.maxY-1 else {return false}
            beyond.y = f.maxY+1
        }
        return !frames.contains(where:{$0.contains(beyond)})
    }
    func atBoundary(_ point:CGPoint,frames:[CGRect]) -> Bool {
        // Universal Control can pin the hidden Mac pointer just inside its edge.
        let outward:CGPoint
        switch self {
        case .left:outward = CGPoint(x:-1,y:0)
        case .right:outward = CGPoint(x:1,y:0)
        case .top:outward = CGPoint(x:0,y:-1)
        case .bottom:outward = CGPoint(x:0,y:1)
        }
        return reaches(point,delta:outward,frames:frames) || Self.learned(from:point,frames:frames) == self
    }
    static func learned(from p:CGPoint,frames:[CGRect]) -> CrossingEdge? {
        // Learn only from an excursion well beyond the Mac screens. A hidden
        // cursor in a corner is insufficient to change a saved edge.
        guard !frames.contains(where:{$0.insetBy(dx:-24,dy:-24).contains(p)}) else {return nil}
        guard let f = frames.min(by:{distance(p,$0) < distance(p,$1)}) else {return nil}
        if p.x >= f.minX && p.x <= f.maxX {return p.y > f.maxY ? .top:.bottom}
        if p.y >= f.minY && p.y <= f.maxY {return p.x > f.maxX ? .right:.left}
        return nil
    }
    private static func distance(_ p:CGPoint,_ f:CGRect)->Double {
        hypot(max(f.minX-p.x,p.x-f.maxX,0),max(f.minY-p.y,p.y-f.maxY,0))
    }
}

struct PointerHandoff {
    let started:Double
    var remote = false
    mutating func finished(at time:Double,point:CGPoint,frames:[CGRect],visible:Bool) -> Bool {
        if Target.remote(point,frames,visible) {remote = true;return false}
        if remote {return visible && frames.contains(where:{$0.contains(point)})}
        // Leave a short window for another swipe if the first got to the edge.
        if time-started > 2 {return true}
        return time-started > 0.08 && frames.contains(where:{$0.insetBy(dx:12,dy:12).contains(point)})
    }
}

// Universal Control does not publish a target-device API. A cursor hidden in
// the middle of a Mac display (e.g. while typing) is still local.
enum Target {
    typealias Visible = @convention(c) () -> UInt32
    private static let visibility = dlsym(UnsafeMutableRawPointer(bitPattern:-2),"CGCursorIsVisible").map {
        unsafeBitCast($0,to:Visible.self)
    }
    static func visible() -> Bool? {visibility.map { $0() != 0 }}
    static func remote(_ point:CGPoint,_ frames:[CGRect],_ shown:Bool) -> Bool {
        guard !frames.isEmpty else { return false }
        return !shown && !frames.contains(where:{$0.insetBy(dx:7,dy:7).contains(point)})
    }
    static var iPad:Bool {
        remote(NSEvent.mouseLocation,NSScreen.screens.map(\.frame),visible() ?? true)
    }
}

extension Mac {
    static func mission() {
        let source = CGEventSource(stateID:.hidSystemState)
        let events:[(CGKeyCode,Bool)] = [(59,true),(126,true),(126,false),(59,false)]
        for (i,step) in events.enumerated() {
            let (code,down) = step
            DispatchQueue.main.asyncAfter(deadline:.now()+0.026*Double(i)) {
                guard let e = CGEvent(keyboardEventSource:source,virtualKey:code,keyDown:down) else {return}
                if code == 59 {e.type = .flagsChanged;e.flags = down ? .maskControl : []}
                else {e.flags = [.maskControl,.maskNumericPad,.maskSecondaryFn]}
                e.post(tap:.cghidEventTap)
            }
        }
    }
    static func dictation() {
        // Prefer the active app's Edit menu. This respects customized shortcuts.
        if let app = NSWorkspace.shared.frontmostApplication {
            let root = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root,0.2)
            func attr(_ item:AXUIElement,_ name:String)->CFTypeRef? {
                var value:CFTypeRef?
                guard AXUIElementCopyAttributeValue(item,name as CFString,&value) == .success else {return nil}
                return value
            }
            func children(_ e:AXUIElement)->[AXUIElement] {attr(e,kAXChildrenAttribute) as? [AXUIElement] ?? []}
            if let bar = attr(root,kAXMenuBarAttribute),
               let edit = children(bar as! AXUIElement).first(where:{attr($0,kAXTitleAttribute) as? String == "Edit"}),
               let menu = children(edit).first {
                for item in children(menu) {
                    let title = attr(item,kAXTitleAttribute) as? String ?? ""
                    if (title.hasPrefix("Start Dictation") || title.hasPrefix("Stop Dictation")) &&
                        AXUIElementPerformAction(item,kAXPressAction as CFString) == .success {return}
                }
            }
        }
        for (i,down) in [true,false,true,false].enumerated() {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.065*Double(i)) {
                let e = CGEvent(keyboardEventSource:nil,virtualKey:63,keyDown:down)
                e?.type = .flagsChanged
                e?.flags = down ? .maskSecondaryFn : []
                e?.post(tap:.cghidEventTap)
            }
        }
    }
}

// No inertial tail or delayed averaging. Each sample is consumed at most once.
struct SurfaceMotion {
    // Some reports clear the coordinates before clearing the touch bit.
    // Never turn that reset or a large gap in a stroke into a flick.
    static func discontinuity(_ point:CGPoint,distance:Double) -> Bool {
        distance > 0.40 || (point == .zero && distance > 0.05)
    }
    private var anchor:CGPoint?
    private var lastTime = 0.0
    private var remainder = CGPoint.zero
    private var lastMotion = -100.0
    private var pressed = false
    private var dragOrigin:CGPoint?
    private var lastSample:CGPoint?
    mutating func delta(_ p:Pad,at t:Double,speed:Double) -> CGPoint {
        guard p.held(0x200000) else {self = SurfaceMotion();return .zero}
        let point = CGPoint(x:p.px,y:-p.py)
        let click = p.held(0x400000)
        let dt = t-lastTime
        defer {lastTime = t;lastSample = point;pressed = click}
        guard let start = anchor, let sample = lastSample, dt >= 0, dt < 0.055, click == pressed else {
            anchor = point;remainder = .zero;lastMotion = -100
            dragOrigin = click ? point:nil
            return .zero
        }
        let raw = hypot(point.x-sample.x,point.y-sample.y)
        if Self.discontinuity(point,distance:raw) {
            anchor = point == .zero ? nil:point
            dragOrigin = click ? point:nil
            remainder = .zero;lastMotion = -100
            return .zero
        }
        if let origin = dragOrigin {
            anchor = point
            if hypot(point.x-origin.x,point.y-origin.y) > 0.055 {dragOrigin = nil}
            return .zero
        }
        let x = point.x-start.x, y = point.y-start.y
        let distance = hypot(x,y)
        guard raw > 0.00001, distance > (t-lastMotion < 0.036 ? 0.008:0.013) else {return .zero}
        anchor = point
        lastMotion = t
        // Slow input uses a low gain, then continuously ramps up for broad swipes.
        // Distance is measured in normalized pad units at 15 ms per sample.
        let velocity = raw*0.015/min(0.019,max(0.012,dt))
        let fraction = min(1,max(0,(velocity-0.010)/0.084))
        let gain = (95+625*fraction*fraction*(3-2*fraction))*speed*(p.held(32) ? 0.35:1)
        // Keep the original acceleration curve for normal movement. Limit
        // unusually large single reports without queuing motion after lift.
        let scale = min(1,0.16/distance)
        let dx = x*gain*scale + remainder.x, dy = y*gain*scale + remainder.y
        let step = CGPoint(x:dx.rounded(),y:dy.rounded())
        remainder = CGPoint(x:dx-step.x,y:dy-step.y)
        return step
    }
}

extension Mac {
    static func canPlay(bundle:String,editing:Bool?) -> Bool {
        let id = bundle.lowercased()
        let players = ["com.apple.music","com.apple.tv","com.apple.quicktimeplayerx",
                       "com.spotify.client","org.videolan.vlc","com.colliderli.iina",
                       "com.apple.podcasts","io.mpv"]
        if editing == true {return false}
        return players.contains(id) || browsers.contains(id)
    }
    static func playKey(bundle:String,title:String) -> CGKeyCode {
        browsers.contains(bundle.lowercased()) && title.localizedCaseInsensitiveContains("YouTube") ? 40:49
    }
    static func focusedPlay() -> Bool {
        guard let app=NSWorkspace.shared.frontmostApplication,let bundle=app.bundleIdentifier,
              canPlay(bundle:bundle,editing:focusedEditor()) else {return false}
        return sendToWindow(app,playerFullscreen:false)
    }
    static func focusedSeek(forward:Bool) -> Bool {
        guard let app=NSWorkspace.shared.frontmostApplication,let bundle=app.bundleIdentifier,
              canPlay(bundle:bundle,editing:focusedEditor()) else {return false}
        return sendToWindow(app,playerFullscreen:false,seek:forward)
    }
    static func seekKey(bundle:String,title:String,forward:Bool) -> CGKeyCode {
        // J and L work on YouTube even when the timeline lacks focus.
        if browsers.contains(bundle.lowercased()) && title.localizedCaseInsensitiveContains("YouTube") {
            return forward ? 37:38
        }
        return forward ? 124:123
    }
    private static func sendToWindow(_ app:NSRunningApplication,playerFullscreen:Bool,seek:Bool?=nil) -> Bool {
        let bundle=app.bundleIdentifier ?? ""
        let pid=app.processIdentifier
        let client=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(client,0.12)
        var ref:CFTypeRef?,title:CFTypeRef?
        guard AXUIElementCopyAttributeValue(client,kAXFocusedWindowAttribute as CFString,&ref) == .success,
              let ref else {return false}
        AXUIElementCopyAttributeValue(ref as! AXUIElement,kAXTitleAttribute as CFString,&title)
        let code = seek.map {seekKey(bundle:bundle,title:title as? String ?? "",forward:$0)}
            ?? (playerFullscreen ? CGKeyCode(3):playKey(bundle:bundle,title:title as? String ?? ""))
        var current:CFTypeRef?
        guard AXUIElementCopyAttributeValue(client,kAXFocusedWindowAttribute as CFString,&current) == .success,
              let current,CFEqual(ref,current), NSWorkspace.shared.frontmostApplication?.processIdentifier==pid else {return false}
        for down in [true,false] {
            guard let e=CGEvent(keyboardEventSource:nil,virtualKey:code,keyDown:down) else {return false}
            e.flags=[]
            e.postToPid(pid)
        }
        return true
    }
}

// Decide on an axis from thumb travel before sending a virtual wheel report.
// A stroke cannot rotate into a different gesture until the thumb lifts.
struct PageSwipe {
    private enum Axis {case pages, vertical}
    private var origin:CGPoint?
    private var previous:CGPoint?
    private var axis:Axis?
    private var pending = 0.0
    private var stick = false
    private var lastDirection = 0.0
    private var movingAt = -1.0
    private var lastPacket = 0
    var finger:Bool {!stick && origin != nil}
    private var last = -1.0

    static func eligible(_ p:Pad) -> Bool {
        guard !p.held(0x4600000 | 0x000fffff),p.rt < 3500,p.lt < 3500,
              max(abs(p.rx),abs(p.ry)) < 0.2 else {return false}
        return p.held(0x2000000) || max(abs(p.lx),abs(p.ly)) > 0.21
    }

    mutating func sample(_ p:Pad,at time:Double,verticalSpeed:Double=1,reverse:Bool=false) {
        let verticalGain = (reverse ? -1.0:1.0)*max(0.3,min(2.5,verticalSpeed))
        let analog = !p.held(0x2000000)
        if time-last > 0.075 || analog != stick {self = PageSwipe()}
        last = time
        stick = analog
        if stick {
            guard let choice = axis ?? (abs(p.lx) >= 0.27 && abs(p.lx) >= abs(p.ly)*0.82 ? .pages :
                (abs(p.ly) >= 0.38 ? .vertical:nil)) else {return}
            axis = choice
            let value = choice == .pages ? p.lx:p.ly
            let n = max(0,(abs(value)-0.21)/0.79)
            add((value < 0 ? -1:1)*n*n*(choice == .pages ? 2.4:1.25*verticalGain))
            return
        }
        let point = CGPoint(x:p.leftX,y:p.scroll)
        guard let origin else {self.origin = point;previous = point;return}
        if axis == nil {
            let x = abs(point.x-origin.x), y = abs(point.y-origin.y)
            if (x >= 0.065 && x >= 1.7*y) || (x >= 0.20 && x >= 0.85*y) {axis = .pages}
            else if y >= 0.15 && y > 1.55*x {axis = .vertical}
            else {return}
        }
        guard let prior = previous else {return}
        let delta = axis == .pages ? point.x-prior.x:point.y-prior.y
        // Keep the high-water mark on the locked axis. Repeated thumb
        // tremor must not count as travel just because a return stroke is
        // too short to reverse the scroll direction.
        guard abs(delta) >= 0.009 else {return}
        if delta*lastDirection < 0 {
            guard abs(delta) >= 0.052 else {return}
            pending=0
            lastPacket=0
        }
        if time-movingAt>0.035 {lastPacket=0}
        movingAt=time
        previous=point
        lastDirection=delta
        // Keep fractional travel, including very slow thumb movements.
        // Bound catch-up to a couple of frames on a fast stroke.
        let cap:Double = axis == .pages ? 8:3
        pending=max(-cap,min(cap,pending+delta*(axis == .pages ? 25:10*verticalGain)))
    }
    private mutating func add(_ value:Double) {
        if abs(value)>0.45 && pending*value < 0 {pending=0}
        pending = max(-14,min(14,pending+value))
    }
    mutating func take() -> UInt8? {
        guard let axis,abs(pending) >= 1 else {return nil}
        let amount:Int
        if stick {
            amount=min(axis == .pages ? 6:3,Int(abs(pending)))
        } else {
            // Ease into a swipe instead of dumping the whole direction
            // threshold in one frame. Never coast when a thumb stops.
            if last-movingAt>0.024 {pending=0;lastPacket=0;return nil}
            let ticks=Int(abs(pending))
            let ceiling=axis == .pages ? 4:2
            amount=min(ceiling,ticks,lastPacket==0 ? 1:(ticks>=7 ? ceiling:lastPacket+2))
            lastPacket=amount
        }
        let negative = pending < 0
        pending += Double(negative ? amount:-amount)
        // The pad follows the finger. Keep the existing stick response.
        let sign = (axis == .pages && !stick ? negative:!negative) ? 8:0
        return UInt8(128 + (axis == .pages ? 16:0) + sign + amount)
    }
}

// Universal Control has no Home page index. Track only gestures we send
// between a Home/close action and the next click into an app.
struct HomePages {
    private(set) var page:Int? = 0
    private var direction:Int?
    private var ticks = 0
    mutating func home() {page=0;lift()}
    mutating func inApp() {page=nil;lift()}
    mutating func lift() {direction=nil;ticks=0}
    mutating func filter(_ packet:UInt8) -> UInt8? {
        guard let index = page,packet&16 != 0 else {return packet}
        let step = packet&8 == 0 ? 1 : -1
        if direction == nil {direction=step}
        // One continuous push cannot run through several pages. Reject
        // the entire outward stroke, including any bounce on release.
        guard direction==step,ticks<32,!(step<0 && index==0 && ticks<16) else {return nil}
        let count = min(Int(packet&7),32-ticks)
        if ticks < 16 && ticks+count >= 16 {page=max(0,index+step)}
        ticks += count
        return (packet & 0xf8) | UInt8(count)
    }
}

struct PointerReport:Equatable {
    var x = 0, y = 0
    var buttons:UInt8 = 0
    var isRelease:Bool {x == 0 && y == 0 && buttons == 0}
}

// HID mouse deltas are signed bytes. Split long swipes without clipping
// travel, and preserve subpixel motion when using a reduced sensitivity.
struct SharedPointer {
    private var remainder = CGPoint.zero
    private var previous:UInt8 = 0
    private var sent = -1.0
    mutating func reports(delta:CGPoint,buttons:UInt8,gain:Double,at time:Double) -> [PointerReport] {
        let dx = delta.x*gain+remainder.x, dy = delta.y*gain+remainder.y
        let x = Int(dx.rounded()), y = Int(dy.rounded())
        remainder = CGPoint(x:dx-Double(x),y:dy-Double(y))
        guard x != 0 || y != 0 || buttons != previous || (buttons != 0 && time-sent > 0.08) else {return []}
        sent = time;previous = buttons
        let count = max(1,(max(abs(x),abs(y))+126)/127)
        return (1...count).map {i in
            PointerReport(x:x*i/count-x*(i-1)/count,y:y*i/count-y*(i-1)/count,buttons:buttons)
        }
    }
    static func buttons(_ p:Pad)->UInt8 {
        let primary = p.held(1 | 128 | 32 | 32768 | 0x400000) || p.rt > 7000
        return primary ? 1:(p.held(0x4000000) || p.lt>7000 ? 2:0)
    }
}

// Vertical holds scroll in the docked video profile. The focus handler
// sends the initial arrow, so lifting never posts a second action.
struct FeedScroll {
    enum Change:Equatable {case scroll(UInt8),wait,pass}
    private var direction=0
    private var began=0.0, due=0.0, last=0.0
    private var scrolling=false
    var isScrolling:Bool {scrolling}
    static func wheel(down:Bool,ticks:UInt8=2)->UInt8 {
        // Match the iPad's natural scrolling direction. Down reveals later items.
        (down ? 0x80:0x88) | min(6,max(1,ticks))
    }
    mutating func sample(_ pad:Pad,at time:Double)->Change {
        let vertical=pad.bits & (8192|1024)
        guard pad.bits & 0x0eefffff == vertical,
              max(abs(pad.rx),abs(pad.ry),abs(pad.lx),abs(pad.ly))<0.2,
              pad.rt<3500,pad.lt<3500,vertical != 9216 else {
            self=FeedScroll()
            return .pass
        }
        if time-last>0.11 {self=FeedScroll()}
        last=time
        guard vertical != 0 else {
            defer {self=FeedScroll()}
            return .pass
        }
        if vertical != direction {
            direction=vertical;began=time;due=time+0.34;scrolling=false
        }
        guard time>=due else {return .wait}
        scrolling=true
        due=time+(time-began>1.0 ? 0.022:0.032)
        return .scroll(Self.wheel(down:direction==1024))
    }
}

// A single stream of vertical pixel deltas for the desktop. Re-anchor on
// gaps and click recoil so a fresh touch cannot replay the previous swipe.
struct DesktopWheel {
    private var anchor:Double?
    private var last=0.0
    private var direction=0.0
    private var carry=0.0
    private var settleUntil=0.0
    mutating func sample(_ input:Pad,at t:Double,speed:Double) -> Double {
        defer {last=t}
        if input.held(0x4000000) {settleUntil=t+0.075}
        guard input.held(0x2000000), t>=settleUntil else {
            anchor=nil;direction=0;carry=0;return 0
        }
        guard let start=anchor,t-last<0.075 else {
            anchor=input.scroll;direction=0;carry=0;return 0
        }
        let d=input.scroll-start
        if abs(d)>0.6 {anchor=input.scroll;direction=0;carry=0;return 0}
        let reversing=direction*d<0
        guard abs(d) >= (reversing ? 0.027:direction==0 ? 0.016:0.006) else {return 0}
        if reversing {carry=0}
        anchor=input.scroll
        direction=d.sign == .minus ? -1:1
        let raw=d*460*speed+carry
        let step=raw.rounded(.towardZero)
        carry=raw-step
        return max(-70,min(70,step))
    }
}

// Steam can keep publishing a virtual mouse and keyboard after the physical
// controller changes owner. Match only Valve's virtual desktop outputs.
// There is no input callback on this manager. Never read typed keys.
final class SteamDesktopGuard {
    static let match:[[String:Any]] = [
        ["VendorID":0x28de,"ProductID":0x1146,"Transport":"Virtual","PrimaryUsagePage":1,"PrimaryUsage":2],
        ["VendorID":0x28de,"ProductID":0x1147,"Transport":"Virtual","PrimaryUsagePage":1,"PrimaryUsage":6]
    ]
    private var managers=[Int:IOHIDManager]()
    private var nextAttempt=0.0
    private(set) var shared=false
    var onConflict:()->Void = {}
    static func safeToReserve(_ physical:Pad, swallowingSteam:Bool) -> Bool {
        // Use the same button and trigger release thresholds as profile changes.
        // Resting a thumb on a stick or pad must not delay desktop ownership.
        !swallowingSteam && !physical.held(0x0ccfffff) && physical.lt < 4000 && physical.rt < 4000
    }
    static func wanted(priority:Bool,permitted:Bool,receiving:Bool,native:Bool,remote:Bool,exclusive:Bool)->Bool {
        // Steam's virtual devices can also carry events from other controllers.
        priority && permitted && receiving && !native && !remote && !exclusive
    }
    func update(wanted:Bool,at time:Double) {
        guard wanted else {
            if !managers.isEmpty {close()}
            shared=false;nextAttempt=0
            return
        }
        guard managers.count<Self.match.count,time>=nextAttempt else {return}
        nextAttempt=time+8
        // One rejected device must not release the other. In particular,
        // a protected keyboard should never enable a second scroll stream.
        for (index,match) in Self.match.enumerated() where managers[index] == nil {
            let m=IOHIDManagerCreate(nil,0)
            IOHIDManagerSetDeviceMatching(m,match as CFDictionary)
            IOHIDManagerScheduleWithRunLoop(m,CFRunLoopGetMain(),CFRunLoopMode.commonModes.rawValue)
            if IOHIDManagerOpen(m,IOOptionBits(kIOHIDOptionsTypeSeizeDevice)) == kIOReturnSuccess {
                managers[index]=m
            } else {
                stop(m)
            }
        }
        if managers.count<Self.match.count && !shared {onConflict()}
        shared=managers.count<Self.match.count
    }
    private func stop(_ m:IOHIDManager) {
        IOHIDManagerUnscheduleFromRunLoop(m,CFRunLoopGetMain(),CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerClose(m,0)
    }
    private func close() {
        for m in managers.values {stop(m)}
        managers.removeAll()
    }
    deinit {close()}
}
