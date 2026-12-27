import SwiftUI
import AudioToolbox
import CoreAudio

enum ControllerCommand:Equatable {
    case screenshot, startRecording, stopRecording, game, mute, volume(Int), seek(Bool), help(Bool)
}

// Keep this latch independent of the shortcuts reset when changing modes.
struct ControllerSwitchChord {
    enum Result:Equatable {case pass,toggle,consume}
    static let buttons=ControllerChords.rear | Physical.start.bit | Physical.select.bit
    private(set) var releasing=false
    mutating func sample(_ p:Pad) -> Result {
        let held=p.bits & Self.buttons
        if releasing {
            if held == 0 {releasing=false}
            return .consume
        }
        guard held == Self.buttons else {return .pass}
        releasing=true
        return .toggle
    }
}

// Give the switch chord 120 ms to form before sending Start, Select or a
// grip to a game. Sticks, pads, triggers and other buttons pass through.
struct GameSwitchBuffer {
    private var deadline:Double?
    private var pending=0
    mutating func filter(_ p:Pad,at t:Double) -> (Int,Pad) {
        let held=p.bits & ControllerSwitchChord.buttons
        let taps=pending & ~held
        if held == 0 {
            self=GameSwitchBuffer()
            return (taps,p)
        }
        if let deadline {
            if t >= deadline {pending=0;return (taps,p)}
        } else {deadline=t+0.12}
        pending=held
        var filtered=p
        filtered.bits &= ~ControllerSwitchChord.buttons
        return (taps,filtered)
    }
}

// Physical chords have priority over remaps. A chord owns the participating
// controls through the final release, including when the buttons lift in turn.
struct ControllerChords {
    private var pairSince:Double?
    private var done=false
    private var audio=false, muted=false
    private var baseline:Double?
    private var leftOrigin:CGPoint?
    private var nextSeek=0.0
    private var side=0
    private var help=false
    var showingHelp:Bool {help}
    static let rear=0x60180
    var active:Bool {pairSince != nil || audio || help}
    mutating func sample(_ p:Pad, at t:Double, game:Bool, recording:Bool, desktop:Bool) -> ControllerCommand? {
        let pair=p.bits & 0x4040
        if help || (desktop && pairSince == nil && pair == 0 && p.bits & Self.rear == Self.rear && !p.held(65536)) {
            if !help {help=true;return .help(true)}
            if !p.held(Self.rear) {
                help=false
                if pair != 0 {pairSince=t;done=true}
                return .help(false)
            }
            return nil
        }
        if pairSince != nil || pair == 0x4040 || (pair != 0 && p.bits & Self.rear == Self.rear) {
            // An interrupted switch or a B press cancels capture through lift.
            let mixed=p.held(Self.rear | Physical.b.bit)
            if mixed {done=true}
            if pairSince == nil {
                pairSince=t
                if recording && !done {done=true;return .stopRecording}
            }
            if pair != 0x4040 {
                let take = !done && !game
                done=true
                if pair == 0 && !mixed {self=ControllerChords()}
                return take ? .screenshot:nil
            }
            if !done && !game && t-pairSince! >= 0.8 {done=true;return .startRecording}
            return nil
        }
        let right=p.held(0x200000),left=p.held(0x2000000)
        // A resting thumb must not consume Mission Control or iPad Home.
        guard !game && p.held(65536) else {
            baseline=nil;leftOrigin=nil;side=0
            // A held center button must lift before mute can rearm. Touch
            // alone must never leave ordinary desktop input suppressed.
            if audio && !p.held(Physical.center.bit) {self=ControllerChords()}
            return nil
        }
        if p.held(16) {
            audio=true
            guard !muted else {return nil}
            muted=true
            return .mute
        }
        guard !muted else {return nil}
        // A thumb can rest on the opposite pad. Only intentional travel
        // chooses a command, and the first pad owns it until lift.
        if !left {leftOrigin=nil;if side==1 {side=0}}
        if !right {baseline=nil;if side==2 {side=0}}
        let point=CGPoint(x:p.leftX,y:p.scroll)
        if left && (leftOrigin==nil || side==2) {leftOrigin=point}
        if right && (baseline==nil || side==1) {baseline=p.py}
        if desktop && left && side != 2,let origin=leftOrigin {
            let dx=point.x-origin.x,dy=point.y-origin.y
            if abs(dx)>=0.14 && (side==1 || abs(dx)>1.35*abs(dy)) {
                side=1;audio=true;leftOrigin=point
                guard t>=nextSeek else {return nil}
                nextSeek=t+0.095
                return .seek(dx>0)
            }
            if abs(dy)>0.18 && abs(dx)<0.1 {
                // Consume an off-axis swipe without triggering Home or volume.
                audio=true;leftOrigin=point
            }
        }
        guard right,side != 1,let previous=baseline else {return nil}
        let steps=Int((p.py-previous)/0.105)
        guard steps != 0 else {return nil}
        side=2;audio=true
        baseline=previous+Double(steps)*0.105
        return .volume(max(-3,min(3,steps)))
    }
}

// Buffer only rear buttons during the onset of a four-grip squeeze. Other
// input continues normally. A short solo press is delivered once on lift.
struct GripBuffer {
    private var start:Double?
    private var pending=0
    private var passed=false
    mutating func filter(_ p:Pad,at t:Double) -> (Int,Pad) {
        let held=p.bits & ControllerChords.rear
        if held==0 {
            let tap=pending
            self=GripBuffer()
            return (tap,p)
        }
        if start==nil {start=t}
        if passed || held==ControllerChords.rear || t-start! >= 0.14 {
            passed=true;pending=0
            return (0,p)
        }
        var q=p
        let taps=pending & ~held
        pending=held
        q.bits &= ~ControllerChords.rear
        return (taps,q)
    }
}

struct BatteryAlert {
    private var level=0
    mutating func warning(_ percent:Int?) -> Int? {
        guard let percent, percent<20 else {level=0;return nil}
        let band=percent<=5 ? 2:percent<=15 ? 1:0
        guard band>level else {return nil}
        level=band
        return percent
    }
}

enum MacVolume {
    static func adjust(_ steps:Int?) -> String {
        let failure="Use the volume controls on your audio device"
        var output=AudioDeviceID(0)
        var address=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
        var size=UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&address,0,nil,&size,&output)==noErr, output != 0 else {return failure}
        address.mScope=kAudioDevicePropertyScopeOutput
        func settable(_ selector:AudioObjectPropertySelector)->Bool {
            address.mSelector=selector
            var can=DarwinBoolean(false)
            return AudioObjectIsPropertySettable(output,&address,&can)==noErr && can.boolValue
        }
        if let steps {
            guard settable(kAudioHardwareServiceDeviceProperty_VirtualMainVolume) || settable(kAudioDevicePropertyVolumeScalar) else {return failure}
            var value:Float32=0
            size=4
            guard AudioObjectGetPropertyData(output,&address,0,nil,&size,&value)==noErr,value.isFinite else {return failure}
            value=min(1,max(0,value+Float(steps)/16))
            guard AudioObjectSetPropertyData(output,&address,0,nil,4,&value)==noErr else {return failure}
            return "Volume  ·  \(Int((value*100).rounded()))%"
        }
        var mute:UInt32=0
        guard settable(kAudioDevicePropertyMute),AudioObjectGetPropertyData(output,&address,0,nil,&size,&mute)==noErr else {return failure}
        mute=mute==0 ? 1:0
        guard AudioObjectSetPropertyData(output,&address,0,nil,4,&mute)==noErr else {return failure}
        return mute==1 ? "Muted":"Sound on"
    }
}

private struct ControllerHelp:View {
    let rows:[(String,String)]
    let name:String
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            Label(name+" controls",systemImage:"gamecontroller").font(.title2.bold())
            HStack(alignment:.top,spacing:36) {
                column(Array(rows.prefix(8)))
                column(Array(rows.dropFirst(8)))
            }
            Divider()
            Text("Steam + •••   Mute     ·     Steam + right pad   Volume     ·     Steam + left pad   Seek     ·     Start + Select   Capture")
                .font(.system(size:14,weight:.medium))
            Text("All four grips + Start + Select · Controller / Desktop").font(.system(size:14,weight:.medium))
            Text("Release the four grips to return").foregroundStyle(.secondary)
        }
        .padding(28).frame(width:720,alignment:.leading)
        .background(Color(white:0.095),in:RoundedRectangle(cornerRadius:22))
        .overlay(RoundedRectangle(cornerRadius:22).stroke(.white.opacity(0.16)))
        .environment(\.colorScheme,.dark)
    }
    func column(_ entries:[(String,String)]) -> some View {
        VStack(alignment:.leading,spacing:10) {
            ForEach(entries.indices,id:\.self) { i in
                HStack {
                    Text(entries[i].0).bold().frame(width:68,alignment:.leading)
                    Text(entries[i].1).foregroundStyle(.secondary)
                }.font(.system(size:15))
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
final class ShortcutOverlay {
    private var panel:NSPanel?
    func hide() {panel?.orderOut(nil);panel=nil}
    func show(_ o:Orbit) {
        guard let screen=NSScreen.screens.first(where:{$0.frame.contains(NSEvent.mouseLocation)}) ?? NSScreen.main else {return}
        let profile:Profile=o.iPadTarget ? .ipad:.mac
        let controls:[Physical]=[.a,.b,.x,.y,.start,.select,.center,.steam,.lb,.rb,.l3,.r3,.l4,.l5,.r4,.r5]
        let rows=controls.map{($0.rawValue,o.assignmentTitle($0,in:profile) ?? ($0 == .b && profile == .ipad && !o.miniPlayer ? "Back":$0.title(profile)))}
        let view=NSHostingView(rootView:ControllerHelp(rows:rows,name:profile.rawValue))
        let size=view.fittingSize, area=screen.visibleFrame
        let frame=NSRect(x:area.midX-size.width/2,y:area.midY-size.height/2,width:size.width,height:size.height)
        let p=NSPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.level = .popUpMenu;p.ignoresMouseEvents=true;p.hidesOnDeactivate=false
        p.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        p.backgroundColor = .clear;p.isOpaque=false;p.hasShadow=true
        p.contentView=view;panel=p;p.orderFrontRegardless()
    }
}
