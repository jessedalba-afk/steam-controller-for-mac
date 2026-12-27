import Cocoa
import IOKit.hid

// Valve Triton BLE commands. A short click terminates in firmware; no stop
// packet or repeating motor timer. Never post ticks from a stale swipe.
final class Feedback {
    enum Side: UInt8 {case left, right, both}
    private let queue = DispatchQueue(label:"SteamController.haptics",qos:.userInteractive)
    private var last = [-10.0,-10.0]
    private var quietUntil = [-1.0,-1.0]
    private var start = [CGPoint?](repeating:nil,count:2)
    private var sample = [CGPoint?](repeating:nil,count:2)
    private var travel = [0.0,0.0]
    private var previous = -1.0
    var report: (IOReturn)->Void = {_ in}
    static func message(_ side:Side,click:Bool,strength:Double) -> [UInt8] {
        let db = Int8(max(-23,min(6,(-18+22*strength+(click ? 4:-3)).rounded())))
        return [0x82,side.rawValue,click ? 2:1,UInt8(bitPattern:db)]
    }
    func pulse(_ side:Side,click:Bool,strength:Double,device:IOHIDDevice?,accepted:(()->Void)?=nil) {
        guard strength > 0,let device else {return}
        let t = now()
        let index = min(1,Int(side.rawValue))
        if !click && t-last[index] < 0.052 {return}
        if side != .right {last[0] = t}
        if side != .left {last[1] = t}
        let bytes = Self.message(side,click:click,strength:strength)
        queue.async { [weak self] in
            guard now()-t < (click ? 0.14:0.05) else {return}
            let result = bytes.withUnsafeBufferPointer { IOHIDDeviceSetReport(device,kIOHIDReportTypeOutput,0x82,$0.baseAddress!,bytes.count) }
            DispatchQueue.main.async {self?.report(result);if result==0 {accepted?()}}
        }
    }
    func reset() {
        start = [nil,nil];sample = [nil,nil];travel = [0,0];quietUntil = [-1,-1];previous = -1
    }
    func slide(_ p:Pad,at t:Double,onTick:(Side)->Void) {
        if t < previous || t-previous > 0.055 {reset()}
        previous = t
        for i in 0...1 {
            let mask = i == 0 ? 0x2000000:0x200000
            let click = i == 0 ? 0x4000000:0x400000
            if p.held(click) {quietUntil[i] = t + 0.10}
            guard p.held(mask), t >= quietUntil[i] else {
                start[i] = nil;sample[i] = nil;travel[i] = 0;continue
            }
            let point = i == 0 ? CGPoint(x:p.leftX,y:p.scroll) : CGPoint(x:p.px,y:p.py)
            guard let old = sample[i],let origin = start[i] else {
                start[i] = point;sample[i] = point;continue
            }
            // Count travel around a curve like 0.0.1. Require some net
            // displacement too, so resting jitter cannot generate ticks.
            let distance = hypot(point.x-old.x,point.y-old.y)
            guard distance >= 0.016 else {continue}
            sample[i] = point
            if SurfaceMotion.discontinuity(point,distance:distance) {
                start[i] = point == .zero ? nil:point
                travel[i] = 0;continue
            }
            travel[i] = min(0.077,travel[i]+distance)
            guard travel[i] >= 0.077, hypot(point.x-origin.x,point.y-origin.y) >= 0.052 else {continue}
            start[i] = point;travel[i] = 0
            onTick(i == 0 ? .left:.right)
        }
    }
}

extension Feedback {
    // Short, self-terminating Triton LFO tones. No audio stream or loop.
    static let finderTune:[(Int,Int)]=[
        (277,1),(311,1),(370,1),(311,1),(466,3),(466,2),(415,4),(0,1),
        (277,1),(311,1),(370,1),(311,1),(415,3),(415,2),(370,3),(349,1),(311,2),
        (277,1),(311,1),(370,1),(311,1),(370,4),(415,2),(349,3),(311,2),(277,3)
    ]
    static func tone(_ frequency:Int,_ ms:Int)->[UInt8] {
        let hz=max(60,min(600,frequency)), time=max(20,min(500,ms))
        return [0x83,Side.both.rawValue,UInt8(bitPattern:-6),UInt8(hz & 255),UInt8(hz>>8),
                UInt8(time & 255),UInt8(time>>8),0,0,0]
    }
    func play(_ frequency:Int,_ ms:Int,device:IOHIDDevice) {
        let bytes=Self.tone(frequency,ms)
        let timestamp=now()
        queue.async { [weak self] in
            guard now()-timestamp<0.09 else {return}
            func post(_ packet:[UInt8])->IOReturn {
                packet.withUnsafeBufferPointer {IOHIDDeviceSetReport(device,kIOHIDReportTypeOutput,CFIndex(packet[0]),$0.baseAddress!,packet.count)}
            }
            let result=post(bytes)==0 ? 0:post(Self.message(.both,click:true,strength:0.9))
            DispatchQueue.main.async {self?.report(result)}
        }
    }
}
