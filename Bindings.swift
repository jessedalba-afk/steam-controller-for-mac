import SwiftUI

enum MacDpad:String,CaseIterable {case items="Clickable items", arrows="Arrow keys"}
// Accept Pointer only when decoding older profile archives.
enum IPadDpad:String {case items="Clickable items", pointer="Pointer"}
enum PadConfirmation:String,CaseIterable {
    case files="Files (⌘O)", filesDown="Files (⌘↓)"
    case enter="Return", space="Space", enterFocus="Return then Tab", spaceFocus="Space then Tab"
    var key:PadShortcut {
        switch self {
        case .files:return .openItem
        case .filesDown:return .openDown
        case .enter,.enterFocus:return .enter
        case .space,.spaceFocus:return .play
        }
    }
    var focusNext:Bool {self == .enterFocus || self == .spaceFocus}
}
enum PadFullscreen:String,CaseIterable {
    case swipe="Video swipe", docked="Video with Dock", player="Player key", doubleClick="Double-click", window="App window"
    static func load(_ defaults:UserDefaults = .standard) -> Self {
        guard let raw = defaults.string(forKey:"padFullscreen"), let preference=Self(rawValue:raw) else {return .swipe}
        return preference
    }
}
enum Profile:String,CaseIterable,Codable {
    case mac="Mac", ipad="iPad", board="Keyboard", game="WASD"
    var symbol:String {
        switch self {case .mac:return "desktopcomputer";case .ipad:return "ipad";case .board:return "keyboard";case .game:return "gamecontroller"}
    }
}
enum Physical:String,CaseIterable,Codable {
    case a="A", b="B", x="X", y="Y", start="Start", select="Select", steam="Steam", center="•••", lb="LB", rb="RB", lt="LT", rt="RT", l3="L3", r3="R3", leftPad="Left pad",rightPad="Right pad", l4="L4",l5="L5",r4="R4",r5="R5", up="↑",down="↓",left="←",right="→"
    var bit:Int {
        switch self {
        case .a:1;case .b:2;case .x:4;case .y:8;case .center:16;case .r3:32;case .start:64;case .r4:128;case .r5:256;case .rb:512
        case .down:1024;case .right:2048;case .left:4096;case .up:8192;case .select:16384;case .l3:32768;case .steam:65536;case .l4:131072;case .l5:262144;case .lb:524288;case .rightPad:0x400000;case .leftPad:0x4000000;case .lt,.rt:0
        }
    }
    var name:String {
        switch self {
        case .leftPad,.rightPad:return rawValue+" click"
        case .l3,.r3:return rawValue+" · stick click"
        case .center:return "Center button"
        case .up,.down,.right,.left:return "D-pad "+rawValue
        default:return rawValue
        }
    }
    func held(_ p:Pad)->Bool {self == .lt ? p.lt>8000:self == .rt ? p.rt>8000:p.held(bit)}
    func clear(_ p:inout Pad) {
        if self == .lt {p.lt=0} else if self == .rt {p.rt=0} else {p.bits &= ~bit}
    }
    func apply(_ p:inout Pad) {
        if self == .lt {p.lt=32000} else if self == .rt {p.rt=32000} else {p.bits |= bit}
    }
    func title(_ mode:Profile)->String {
        if self == .r4 {return Physical.a.title(mode)}
        if self == .r5 {return mode == .ipad ? "Back":Physical.b.title(mode)}
        switch self {
        case .up:return mode == .game ? "1":"Move up"
        case .right:return mode == .game ? "2":"Move right"
        case .down:return mode == .game ? "3":"Move down"
        case .left:return mode == .game ? "4":"Move left"
        default:break
        }
        let captions:[Physical:String]
        switch mode {
        case .mac:
            captions=[.a:"Click or confirm",.b:"Back or Escape",.x:"Backspace",.y:"Show keyboard",.start:"Play or pause",.select:"Fullscreen",.steam:"Mission Control",.center:"Dictation / quick launch",.lb:"Browser back",.rb:"Browser forward",.rt:"Click and drag",.lt:"Right-click",.l3:"Click",.r3:"Click / hold for precision",.leftPad:"Right-click",.rightPad:"Click and drag",.l4:"Forward",.l5:"Back"]
        case .ipad:
            captions=[.a:"Click or activate",.b:"Lower video / Back",.x:"Backspace",.y:"Next section",.start:"Play or pause",.select:"Fullscreen",.steam:"iPad action / app switcher",.center:"Dictation",.lb:"Previous section",.rb:"Next section",.rt:"Click and drag",.lt:"Right-click",.l3:"Click",.r3:"Click / hold for precision",.leftPad:"Right-click",.rightPad:"Click and drag",.l4:"Forward",.l5:"Back"]
        case .board:
            captions=[.a:"Type selection",.b:"Dismiss keyboard",.x:"Backspace",.y:"Space",.start:"Return",.select:"Tab",.steam:"Mission Control",.center:"Dictation / quick launch",.lb:"Shift",.rb:"Symbols",.rt:"Caret right",.lt:"Caret left",.l3:"Caps Lock",.r3:"Caps Lock",.leftPad:"Type left selection",.rightPad:"Type right selection",.l4:"Copy",.l5:"Paste"]
        case .game:
            captions=[.a:"Space",.b:"Escape",.x:"R",.y:"E",.start:"Escape / stop RAMPAGE",.select:"Tab",.steam:"Release game",.center:"Toggle voice (T)",.lb:"Q",.rb:"F",.rt:"Fire / left click",.lt:"Aim / right click",.l3:"Shift",.r3:"C",.leftPad:"Shift",.rightPad:"C",.l4:"Shift",.l5:"C"]
        }
        return captions[self] ?? rawValue
    }
}
enum BindingAction:Equatable,Codable {
    case button(Physical), off, extra(Extra), gameKey(GameKey)
    func title(_ profile:Profile)->String {
        switch self {case .gameKey(let k):return k.rawValue;case .off:return "Unassigned";case .button(let b):return b.title(profile);case .extra(let a):return a.rawValue}
    }
}
enum Extra:String,Codable,CaseIterable {
    case backspace="Delete backward", copy="Copy", paste="Paste", prevSection="Previous section", nextSection="Next section", undo="Undo", redo="Redo", save="Save", selectAll="Select all", find="Find", pastePlain="Paste as plain text", space="Space", enter="Return", tab="Tab", escape="Escape", next="Next app", search="Spotlight", home="Home Screen", switcher="App Switcher", window="Window fullscreen", player="Player fullscreen", dismiss="Swipe up a card", videoUp="Swipe up on video", videoDown="Swipe down on video"
    static func options(_ profile:Profile)->[Extra] {
        profile == .ipad ? [.prevSection,.nextSection,.home,.switcher,.window,.player,.videoUp,.videoDown,.dismiss,.escape,.enter,.tab,.space,.backspace] : [.copy,.paste,.undo,.redo,.save,.selectAll,.find,.pastePlain,.space,.enter,.tab,.escape,.next,.search]
    }
    var macKey:(CGKeyCode,CGEventFlags)? {
        switch self {
        case .copy:return (8,.maskCommand)
        case .paste:return (9,.maskCommand)
        case .undo:return (6,.maskCommand)
        case .redo:return (6,[.maskShift,.maskCommand])
        case .save:return (1,.maskCommand)
        case .selectAll:return (0,.maskCommand)
        case .find:return (3,.maskCommand)
        case .pastePlain:return (9,[.maskCommand,.maskShift,.maskAlternate])
        case .space:return (49,[])
        case .enter:return (36,[])
        case .tab:return (48,[])
        case .escape:return (53,[])
        case .next:return (48,.maskCommand)
        case .search:return (49,.maskCommand)
        default:return nil
        }
    }
}
struct Bindings:Codable,Equatable {
    private(set) var changes:[Profile:[Physical:BindingAction]]=[:]
    static let key="buttonProfiles.v1"
    static func load(_ defaults:UserDefaults = .standard)->Bindings {
        guard let data=defaults.data(forKey:key),let result=try? JSONDecoder().decode(Self.self,from:data) else {return Self()}
        return result
    }
    func save(_ defaults:UserDefaults = .standard) {if let data=try? JSONEncoder().encode(self){defaults.set(data,forKey:Self.key)}}
    mutating func set(_ action:BindingAction?,for button:Physical,in profile:Profile) {
        changes[profile,default:[:]][button]=action
        if changes[profile]?.isEmpty == true {changes[profile]=nil}
    }
    mutating func reset(_ profile:Profile) {changes[profile]=nil}
    func translate(_ raw:Pad,previous:Pad,mode:Profile,swap:Bool,action:(Extra)->Void)->Pad {
        guard let overrides=changes[mode] else {return raw}
        var result=raw
        // Clear all sources before assigning destinations. Swaps, duplicates and
        // reassignment chains must always read from the original report.
        for key in overrides.keys {key.clear(&result)}
        for (key,target) in overrides where key.held(raw) {
            switch target {
            case .off,.gameKey:break
            case .button(let button):
                if swap && (button == .start || button == .select) { (button == .start ? Physical.select:.start).apply(&result) }
                else {button.apply(&result)}
            case .extra(let extra):if !key.held(previous) {action(extra)}
            }
        }
        return result
    }
}

struct RemoteSelection {
    private(set) var active=false
    private var mask=0
    private var due=0.0
    private var sectionSent=false
    private var consumed=false
    private var motion=CGPoint.zero
    mutating func reset() {self=RemoteSelection()}
    mutating func moved(_ delta:CGPoint) {
        guard active else {return}
        motion.x+=delta.x
        motion.y+=delta.y
        if hypot(motion.x,motion.y)>4 {active=false}
    }
    // The activation shortcut and the mouse click must be mutually exclusive.
    mutating func sample(_ input:Pad,items:Bool,modifier:Int,time:Double,send:(PadShortcut)->Void) -> Pad {
        var p=input
        let select=p.held(1|128)
        if !select {consumed=false}
        let d=p.held(modifier) ? 0:p.bits & 0x3c00
        if !items {active=false;mask=0}
        if items && !p.held(modifier) {
            if p.rt>7000 || p.lt>7000 || p.held(32|32768|0x400000|0x4000000|0x10000) {active=false}
            let changed=d & ~mask, primary=(changed==0 ? d:changed)
            if d != mask {sectionSent=false}
            if d != 0 && (d != mask || time>=due) && !select && !sectionSent {
                let horizontal=d==4096 || d==2048
                if horizontal && d==mask {
                    // Move one item immediately. A sustained horizontal hold
                    // then crosses exactly one Full Keyboard Access group.
                    send(d==4096 ? .previous:.tab)
                    sectionSent=true
                    mark()
                } else if let key=[8192:PadShortcut.up,1024:.down,4096:.left,2048:.right][primary & -primary] {
                    send(key)
                    mark()
                    due=time+(horizontal ? 0.48:d != mask ? 0.38:0.155)
                }
            }
            mask=d
            p.bits &= ~0x3c00
        } else {mask=0}
        // Keep focus through a folder transition. Each press confirms one
        // item. Only actual pointer travel or an explicit mode change should
        // turn A back into a mouse click.
        if active && select && !consumed {consumed=true;send(.enter)}
        if consumed {p.bits &= ~(1|128)}
        return p
    }
    mutating func mark() {active=true;motion = .zero}
}

extension Orbit {
    func assignmentTitle(_ source:Physical,in profile:Profile)->String? {
        if let b=bindings.changes[profile]?[source] {return b.title(profile)}
        if swapMenu && (source == .start || source == .select) {return (source == .start ? Physical.select:.start).title(profile)}
        return nil
    }
    func rebind(_ source:Physical,to action:BindingAction?,in mode:Profile) {
        let original:Physical = swapMenu && (source == .start || source == .select) ? (source == .start ? .select:.start):source
        bindings.set(action == .button(original) ? nil:action,for:source,in:mode)
    }
    func dispatchExtra(_ extra:Extra,mode:Profile) {
        guard access,!blocked,!testing,layer != .steam else {return}
        if mode == .ipad {
            guard iPadTarget else {return}
            switch extra {
            case .backspace:requestPad(.backspace)
            case .home:requestPad(.home)
            case .switcher:requestPad(.switcher)
            case .window:requestPad(.windowFull)
            case .player:requestPad(.videoFull)
            case .videoUp:performGesture(.videoUp)
            case .videoDown:performGesture(.videoDown)
            case .dismiss:if !dismissCard(at:now()) {flash("Open the app switcher first")}
            case .prevSection:remoteSelection.mark();requestPad(.previous)
            case .tab,.nextSection:remoteSelection.mark();requestPad(.tab)
            case .escape:requestPad(.escape)
            case .enter:requestPad(.enter)
            case .space:requestPad(.play)
            default:break
            }
        } else if !iPadTarget, let (code,flags)=extra.macKey {editorKey(code,flags)}
    }
}
