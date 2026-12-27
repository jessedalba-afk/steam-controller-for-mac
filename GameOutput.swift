import Foundation
import CoreHID

// Input-only Bluetooth gamepad, with Xbox Series axis, switch and button positions.
// The Steam button stays local. Never announce force feedback that we can't relay.
enum XboxReport {
    static let neutral=encode(Pad())
    static let descriptor=Data([
        5,1,9,5,161,1,133,1,
        9,1,161,0,9,48,9,49,21,0,39,255,255,0,0,117,16,149,2,129,2,192,
        9,1,161,0,9,50,9,53,129,2,192,
        5,2,9,197,21,0,38,255,3,117,10,149,1,129,2,117,6,129,3,
        9,196,117,10,129,2,117,6,129,3,
        5,1,9,57,21,1,37,8,53,0,70,59,1,101,20,117,4,129,66,101,0,69,0,129,3,
        5,9,25,1,41,15,21,0,37,1,117,1,149,15,129,2,149,1,129,3,
        5,12,10,178,0,129,2,117,7,129,3,192
    ] as [UInt8])
    static func encode(_ p:Pad,swap:Bool=false) -> Data {
        var bytes:[UInt8]=[1]
        func word(_ n:Int) {
            let v=UInt16(clamping:n)
            bytes.append(UInt8(truncatingIfNeeded:v));bytes.append(UInt8(v>>8))
        }
        for v in [p.lx,-p.ly,p.rx,-p.ry] {word(Int((32768+v*32768).rounded()))}
        for v in [p.lt,p.rt] {word(min(1023,max(0,v>>5)))}
        let dx=(p.held(2048) ? 1:0)-(p.held(4096) ? 1:0)
        let dy=(p.held(1024) ? 1:0)-(p.held(8192) ? 1:0)
        bytes.append([8,1,2,7,0,3,6,5,4][(dy+1)*3+dx+1])
        var bits=0
        let buttons:[(Int,Int)]=[(1|128,0),(2|256,1),(4,3),(8,4),(524288,6),(512,7),
                                (swap ? 64:16384,10),(swap ? 16384:64,11),
                                (32768|131072,13),(32|262144,14)]
        for (mask,index) in buttons where p.held(mask) {bits |= 1<<index}
        word(bits);bytes.append(0)
        return Data(bytes)
    }
}

@available(macOS 15,*)
private actor InputDelegate:HIDVirtualDeviceDelegate {
    private var latest=XboxReport.neutral

    // GET_REPORT and the dispatch loop can run concurrently. Only advertise
    // state after CoreHID accepts the matching input report.
    func dispatch(_ report:Data,to device:HIDVirtualDevice) async throws {
        do {
            try await device.dispatchInputReport(data:report,timestamp:.now)
        } catch {
            // Retry one frame later without consuming another queued button edge.
            try await Task.sleep(for:.milliseconds(8))
            try await device.dispatchInputReport(data:report,timestamp:.now)
        }
        latest=report
    }
    func hidVirtualDevice(_ device:HIDVirtualDevice,receivedSetReportRequestOfType type:HIDReportType,id:HIDReportID?,data:Data) async throws {
        throw CocoaError(.featureUnsupported)
    }
    func hidVirtualDevice(_ device:HIDVirtualDevice,receivedGetReportRequestOfType type:HIDReportType,id:HIDReportID?,maxSize:Int) async throws -> Data {
        guard type == .input, id == nil || id?.rawValue == 1, maxSize >= 0 else {
            throw CocoaError(.featureUnsupported)
        }
        return latest.prefix(maxSize)
    }
}

final class GameOutput {
    private var sink:AsyncStream<Data>.Continuation?
    private var generation=0
    private var last=Data()
    private var creationFailed=false
    private var restartAfter:TimeInterval=0
    var unavailable:Bool {creationFailed || ProcessInfo.processInfo.systemUptime < restartAfter}
    // Routing can queue reports during activation. UI should wait for ready.
    var active:Bool {sink != nil}
    private(set) var ready=false
    func start() {
        guard !active,!unavailable else {return}
        guard #available(macOS 15,*),
              let device=HIDVirtualDevice(properties:.init(descriptor:XboxReport.descriptor,
                  vendorID:0x045e,productID:0x0b13,transport:.bluetoothLowEnergy,
                  product:"Xbox Wireless Controller",manufacturer:"Steam Controller for Mac",uniqueID:"local.dalba.gamepad.002"))
        else {creationFailed=true;return}
        let (stream,writer)=AsyncStream<Data>.makeStream(bufferingPolicy:.bufferingNewest(8))
        sink=writer;generation+=1
        last=XboxReport.neutral
        let ticket=generation
        Task { @MainActor [weak self] in
            guard self?.generation==ticket else {return}
            let delegate=InputDelegate()
            await device.activate(delegate:delegate)
            do {
                // A burst of inputs during activation can evict the oldest
                // buffered sample. Send the initial neutral frame separately.
                try await delegate.dispatch(XboxReport.neutral,to:device)
                guard self?.generation==ticket else {return}
                self?.ready=true
                for await report in stream {
                    guard self?.generation==ticket else {break}
                    try await delegate.dispatch(report,to:device)
                }
            } catch {
                if let self,self.generation==ticket {
                    // Allow one fresh device per play session. Repeated failures
                    // should leave keyboard controls uninterrupted until exit.
                    let retry=self.restartAfter==0
                    self.stop()
                    self.restartAfter=retry ? ProcessInfo.processInfo.systemUptime+0.25 : .infinity
                }
            }
            // Discard any buffered presses after stop, then release all inputs.
            try? await delegate.dispatch(XboxReport.neutral,to:device)
        }
    }
    func send(_ report:Data) {
        guard active,report != last else {return}
        last=report;sink?.yield(report)
    }
    func neutral() {send(XboxReport.neutral)}
    func stop() {
        ready=false;restartAfter=0;generation+=1
        sink?.finish();sink=nil;last=Data()
    }
    deinit {sink?.finish()}
}

import Combine

// Read an independent game client's view of the two devices. Never promote
// the app's own translated bytes to proof of gamepad delivery.
struct GameReading:Equatable {
    static let labels=["A","B","X","Y","View","Guide","Menu","L3","R3","LB","RB","↑","↓","←","→"]
    var connected=false
    var name=""
    var slot=0
    var axes=Array(repeating:0.0,count:6)
    var buttons:UInt32=0, supported:UInt32=0, axisSupport:UInt32=0
    var seen:UInt32=0, moved:UInt32=0
    var pads=0
    var touches:UInt32=0, touchHistory:UInt32=0
    static func target(vendor:UInt16,product:UInt16)->Int? {
        if vendor==0x28de && (product==0x1302 || product==0x1303) {return 0}
        // Steam's virtual 360 and our own virtual Series reports cannot
        // stand in for the physical Elite Series 2 during this comparison.
        if vendor==0x045e && (product==0x0b22 || product==0x0b00 || product==0x0b05) {return 1}
        return nil
    }
    mutating func axis(_ index:Int,raw:Int16) {
        let value=Double(raw)/(raw<0 ? 32768:32767)
        axes[index]=index==1 || index==3 ? -value:index>3 ? max(0,value):value
        if abs(axes[index])>0.2 {moved |= 1<<index}
    }
    mutating func finish() {seen |= buttons;touchHistory |= touches}
}

// The optional SDL copy is bundled at build time and covered by the app
// signature. Load only that copy and only on demand. A missing library must
// not stop desktop control, nor should testing keep a controller open in play.
private final class GameReader {
    typealias Device=UnsafeMutableRawPointer
    typealias CString=UnsafePointer<CChar>
    typealias Setup=@convention(c) (UInt32)->Bool
    typealias End=@convention(c) (UInt32)->Void
    typealias Tick=@convention(c) ()->Void
    typealias Hint=@convention(c) (CString,CString)->Bool
    typealias Events=@convention(c) (Bool)->Void
    typealias List=@convention(c) (UnsafeMutablePointer<Int32>)->UnsafeMutablePointer<UInt32>?
    typealias Free=@convention(c) (Device)->Void
    typealias Identifier=@convention(c) (UInt32)->UInt16
    typealias Open=@convention(c) (UInt32)->Device?
    typealias Name=@convention(c) (Device)->CString?
    typealias Version=@convention(c) ()->Int32
    typealias Test=@convention(c) (Device,Int32)->Bool
    typealias Axis=@convention(c) (Device,Int32)->Int16
    typealias Pads=@convention(c) (Device)->Int32
    typealias Touch=@convention(c) (Device,Int32,Int32,UnsafeMutablePointer<Bool>,UnsafeMutablePointer<Float>?,UnsafeMutablePointer<Float>?,UnsafeMutablePointer<Float>?)->Bool
    typealias Connected=@convention(c) (Device)->Bool
    private let update:Tick, pump:Tick, end:End, list:List, free:Free, vendor:Identifier, product:Identifier
    private let open:Open, close:Free, name:Name, button:Test, axis:Axis, padCount:Pads, touch:Touch
    private let supportsButton:Test, supportsAxis:Test, connected:Connected
    private var devices=[Int:Device]()
    private var ids=[Int:UInt32]()
    private(set) var readings=[GameReading(),GameReading()]
    private var scanAt=0.0
    private var active=false
    let version:String
    private static let library:Device? = {
        guard let url=Bundle.main.privateFrameworksURL?.appendingPathComponent("libSDL3.0.dylib") else {return nil}
        return dlopen(url.path,RTLD_NOW | RTLD_LOCAL)
    }()
    enum Failure:Error {case missing}
    init() throws {
        guard let library=Self.library else {throw Failure.missing}
        func function<T>(_ symbol:String) throws -> T {
            guard let fn=dlsym(library,"SDL_"+symbol) else {throw Failure.missing}
            return unsafeBitCast(fn,to:T.self)
        }
        let setup:Setup=try function("InitSubSystem")
        let hint:Hint=try function("SetHint")
        let events:Events=try function("SetGamepadEventsEnabled")
        let getVersion:Version=try function("GetVersion")
        let v=getVersion()
        version="SDL \(v/1000000).\(v/1000%1000).\(v%1000)"
        update=try function("UpdateGamepads");pump=try function("PumpEvents")
        end=try function("QuitSubSystem");list=try function("GetGamepads");free=try function("free")
        vendor=try function("GetGamepadVendorForID");product=try function("GetGamepadProductForID")
        open=try function("OpenGamepad");close=try function("CloseGamepad")
        name=try function("GetGamepadName");button=try function("GetGamepadButton")
        axis=try function("GetGamepadAxis");padCount=try function("GetNumGamepadTouchpads")
        touch=try function("GetGamepadTouchpadFinger");connected=try function("GamepadConnected")
        supportsButton=try function("GamepadHasButton");supportsAxis=try function("GamepadHasAxis")
        _=hint("SDL_JOYSTICK_HIDAPI_STEAM","1")
        guard setup(0x2000) else {throw Failure.missing}
        events(false)
        active=true
    }
    func sample() {
        pump()
        update()
        let t=ProcessInfo.processInfo.systemUptime
        if t>=scanAt {
            scanAt=t+0.8
            var n:Int32=0
            if let devicesList=list(&n) {
                defer {free(UnsafeMutableRawPointer(devicesList))}
                for i in 0..<Int(n) {
                    let id=devicesList[i],v=vendor(id),p=product(id)
                    guard let index=GameReading.target(vendor:v,product:p) else {continue}
                    if ids[index]==id {readings[index].slot=i+1;continue}
                    guard devices[index]==nil,let handle=open(id) else {continue}
                    devices[index]=handle;ids[index]=id
                    var r=GameReading(connected:true,name:name(handle).map{String(cString:$0)} ?? "Controller",slot:i+1)
                    r.pads=Int(max(0,min(8,padCount(handle))))
                    for a in 0..<6 where supportsAxis(handle,Int32(a)) {r.axisSupport |= 1<<a}
                    for b in GameReading.labels.indices where supportsButton(handle,Int32(b)) {r.supported |= 1<<b}
                    readings[index]=r
                }
            }
        }
        for i in 0..<2 {
            guard let handle=devices[i] else {continue}
            guard connected(handle) else {
                close(handle);devices[i]=nil;ids[i]=nil;readings[i]=GameReading()
                continue
            }
            var r=readings[i]
            for a in 0..<6 {r.axis(a,raw:axis(handle,Int32(a)))}
            r.buttons=0
            for b in GameReading.labels.indices where button(handle,Int32(b)) {r.buttons |= 1<<b}
            r.touches=0
            for p in 0..<r.pads {
                var down=false
                if touch(handle,Int32(p),0,&down,nil,nil,nil) && down {r.touches |= 1<<p}
            }
            r.finish()
            readings[i]=r
        }
    }
    func stop() {
        guard active else {return}
        for handle in devices.values {close(handle)}
        devices.removeAll();ids.removeAll()
        end(0x2000);active=false
    }
    deinit {stop()}
}

final class GameComparison:ObservableObject {
    @Published private(set) var steam=GameReading()
    @Published private(set) var xbox=GameReading()
    @Published private(set) var running=false
    @Published private(set) var status="Compare physical inputs as a game sees them."
    private var reader:GameReader?
    private var timer:Timer?
    func start() {
        guard !running else {return}
        do {
            let engine=try GameReader()
            reader=engine;running=true
            status=engine.version+" · Controller scan order can vary by game."
            steam=GameReading();xbox=GameReading()
            let timer=Timer(timeInterval:1/60,repeats:true) { [weak self] _ in
                guard let self,let reader=self.reader else {return}
                reader.sample()
                if self.steam != reader.readings[0] {self.steam=reader.readings[0]}
                if self.xbox != reader.readings[1] {self.xbox=reader.readings[1]}
            }
            self.timer=timer
            RunLoop.main.add(timer,forMode:.common)
        } catch {status="SDL gamepad test unavailable in this build. The hardware preview is still available."}
    }
    func stop() {
        guard running else {return}
        timer?.invalidate();timer=nil
        reader?.stop();reader=nil
        running=false;status="Test ended. Start again to clear the results."
    }
    deinit {timer?.invalidate();reader?.stop()}
}
