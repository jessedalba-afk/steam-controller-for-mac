import SwiftUI

private struct VolumeIndicator:View {
    let percent:Int
    static func level(_ message:String)->Int? {
        let prefix="Volume  ·  "
        guard message.hasPrefix(prefix),message.hasSuffix("%"),
              let value=Int(message.dropFirst(prefix.count).dropLast()),
              (0...100).contains(value),message=="\(prefix)\(value)%" else {return nil}
        return value
    }
    var body:some View {
        HStack(spacing:12) {
            Image(systemName:percent == 0 ? "speaker.slash.fill":"speaker.wave.\((percent+33)/34).fill")
                .frame(width:24)
            Capsule().fill(.white.opacity(0.25))
                .frame(width:160,height:7)
                .overlay(alignment:.leading) {
                    Capsule().fill(.white).frame(width:CGFloat(percent)*1.6)
                }
            Text("\(percent)%").monospacedDigit().frame(width:46,alignment:.trailing)
        }
        .font(.system(size:15,weight:.semibold)).foregroundStyle(.white)
        .padding(.horizontal,17).frame(height:44)
        .background(Color.black.opacity(0.86),in:Capsule())
        .accessibilityElement(children:.ignore)
        .accessibilityLabel("Volume").accessibilityValue("\(percent)%")
    }
}

final class Floating:NSPanel {
    override var canBecomeKey:Bool {false}
    override var canBecomeMain:Bool {false}
}
final class App:NSObject, NSApplicationDelegate, NSWindowDelegate {
    let orbit = Orbit()
    let sessions = SessionMonitor()
    let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    let panel = Floating(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    private let keyboardPlacement = KeyboardPlacement()
    private var deckSize = CGSize.zero
    let toast = Floating(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    var notice = 0
    func flash(_ title:String) {
        if CommandLine.arguments.contains("--test") {return}
        guard let screen = (NSScreen.screens.first{$0.frame.contains(NSEvent.mouseLocation)} ?? NSScreen.main)?.visibleFrame else {return}
        toast.level = .popUpMenu; toast.ignoresMouseEvents = true; toast.isOpaque = false
        toast.backgroundColor = .clear; toast.hidesOnDeactivate = false
        toast.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        let view:NSView
        if let level=VolumeIndicator.level(title) {
            let indicator=VolumeIndicator(percent:level)
            if let host=toast.contentView as? NSHostingView<VolumeIndicator> {
                host.rootView=indicator
                view=host
            } else {view=NSHostingView(rootView:indicator)}
        } else {
            view=NSHostingView(rootView:Text(title).font(.headline).foregroundStyle(.white).padding(.vertical,11).padding(.horizontal,21).background(Color.black.opacity(0.86),in:Capsule()))
        }
        if toast.contentView !== view {toast.contentView = view}
        let size = view.fittingSize
        toast.setFrame(NSRect(x:screen.midX-size.width/2,y:screen.maxY-65,width:size.width,height:size.height),display:true)
        toast.orderFrontRegardless()
        notice += 1
        let current = notice
        let delay = orbit.clearTarget == nil ? min(5,max(1.15,Double(title.count)/19)):6
        DispatchQueue.main.asyncAfter(deadline:.now()+delay){if current == self.notice {self.toast.orderOut(nil)}}
    }
    let guide = NSWindow(contentRect:.zero,styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
    func applicationDidFinishLaunching(_ notification:Notification) {
        setupMenu()
        guide.delegate=self
        orbit.showSetup = !orbit.isTestRun && !UserDefaults.standard.bool(forKey:"setupFinished") && !UserDefaults.standard.bool(forKey:"seen")
        guide.title = "Steam Controller for Mac";guide.isReleasedWhenClosed = false
        guide.appearance = NSAppearance(named:.darkAqua)
        guide.contentViewController = NSHostingController(rootView:Guide(o:orbit))
        guide.contentMinSize=NSSize(width:860,height:550)
        guide.setContentSize(NSSize(width:930,height:664))
        guide.setFrameAutosaveName("ControllerGuide3")
        if !guide.setFrameUsingName("ControllerGuide3") {guide.center()}
        panel.level = .popUpMenu; panel.isOpaque = false; panel.backgroundColor = .clear
        panel.hasShadow = true;panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        keyboardPlacement.place = { [weak self] frame in
            guard let self, self.orbit.layer == .board else {return}
            self.positionDeck(frame)
        }
        orbit.textClicks.onEditorClick = { [weak self] point in
            self?.orbit.editorClicked()
            self?.keyboardPlacement.clickedPoint = point
        }
        orbit.guideFocused = { [weak self] in self?.guide.isKeyWindow == true }
        orbit.closeGuide = { [weak self] in self?.guide.orderOut(nil) }
        orbit.show = { [weak self] in self?.render() }
        orbit.flash = { [weak self] text in self?.flash(text) }
        orbit.statusChanged = { [weak self] in self?.refreshStatus() }
        orbit.capture.statusChanged = { [weak self] in self?.refreshStatus() }
        orbit.capture.flash = { [weak self] text in self?.flash(text) }
        orbit.start()
        if !CommandLine.arguments.contains("--test") {
            UpdateService.shared.start()
            sessions.start(orbit)
            orbit.textClicks.start(orbit) { [weak self] window in
                window == nil || window === self?.panel || window === self?.toast
            }
        }
        if CommandLine.arguments.contains("--check-stick") {
            DispatchQueue.main.asyncAfter(deadline:.now()+2) { self.orbit.testStickCrossing() }
        }
        if !orbit.permissionsOK { orbit.page = 5 }
        if !orbit.permissionsOK || orbit.showSetup || CommandLine.arguments.contains("--guide") {
            openGuide()
        }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {openGuide();return true}
    @objc func openGuide() {
        if orbit.layer == .board || orbit.layer == .hub { orbit.change(.desk) }
        guide.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
    }
    private func positionDeck(_ frame:CGRect) {
        // Keep SwiftUI's live key selections intact when only the origin moves.
        if frame.size != deckSize {
            let deck = Deck(o:orbit).frame(width:980,height:465)
                .scaleEffect(frame.width/980).frame(width:frame.width,height:frame.height)
            let host = NSHostingView(rootView:deck)
            host.sizingOptions = []
            panel.contentView = host
            deckSize = frame.size
        }
        if panel.frame != frame {panel.setFrame(frame,display:true)}
    }
    func render() {
        refreshStatus()
        if orbit.layer != .board {keyboardPlacement.stop()}
        guard orbit.layer == .board || orbit.layer == .hub else { panel.orderOut(nil);return }
        guard let primary = NSScreen.screens.first else {return}
        let point = keyboardPlacement.clickedPoint.map {CGPoint(x:$0.x,y:primary.frame.maxY-$0.y)} ?? NSEvent.mouseLocation
        let f = (NSScreen.screens.first{$0.frame.contains(point)} ?? NSScreen.main ?? primary).visibleFrame
        if orbit.layer == .hub {
            let ratio = min(1,(f.width-30)/980,(f.height*0.62)/465)
            let w = 980*ratio, h = 465*ratio
            positionDeck(CGRect(x:f.midX-w/2,y:f.midY-h/2,width:w,height:h))
        } else {
            // Respect the actual click before exposing even the first frame.
            // The asynchronous probe then refines this to the field or caret.
            let target = KeyboardGeometry.protected(in:f,field:nil,caret:nil,fallback:point)
            positionDeck(KeyboardGeometry.frame(in:f,avoiding:target,compact:orbit.compact))
        }
        panel.orderFrontRegardless()
        if orbit.layer == .board && !orbit.isTestRun {
            keyboardPlacement.start(panel:panel,compact:orbit.compact)
        }
    }
    func windowWillClose(_ notification:Notification) {
        if orbit.testing {orbit.setTesting(false)}
    }
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        guard orbit.capture.isBusy || orbit.capture.isRecording else {return .terminateNow}
        orbit.capture.finishBeforeQuit {sender.reply(toApplicationShouldTerminate:true)}
        return .terminateLater
    }
    func applicationWillTerminate(_ notification:Notification) {
        keyboardPlacement.stop()
        orbit.textClicks.stop();orbit.stopNativeSpeed();orbit.release()
    }
}
// Exercise the real menu and controller state machine without launching the
// application delegate, opening a receiver, or accessing a connected device.
@MainActor private func runSyntheticTests() {
    for level in 0...100 {precondition(VolumeIndicator.level("Volume  ·  \(level)%")==level)}
    for text in ["Muted","Volume  ·  -1%","Volume  ·  101%","Volume  ·  05%","Volume  ·  5% extra"] {
        precondition(VolumeIndicator.level(text)==nil)
    }
    precondition(PadArtwork.recording.size == PadArtwork.controller.size && PadArtwork.recording.isTemplate)
    let menu=NSMenu()
    App.fillMenu(menu,target:nil,detail:"Disconnected",battery:nil,recording:nil)
    let resting=menu.items[0].view!.frame.size
    precondition(resting.width > 0 && resting.height > 0)
    precondition(menu.item(withTag:11)?.isEnabled == false)
    App.fillMenu(menu,target:nil,detail:"iPad  ·  Bluetooth",battery:100,recording:"Recording · press Start + Select to stop",canFind:true)
    let active=menu.items[0].view!.frame.size
    precondition(active.height > resting.height && active.width == resting.width)
    precondition(menu.item(withTag:9)?.title == "Settings…" && menu.item(withTag:9)?.action != nil)
    precondition(menu.items.filter { $0.action != nil }.map(\.tag) == [11,9,10])
    precondition(menu.item(withTag:11)?.title == "Find controller" && menu.item(withTag:11)?.isEnabled == true)
    App.fillMenu(menu,target:nil,detail:"Mac",battery:50,recording:nil,canFind:true,finding:true)
    precondition(menu.item(withTag:11)?.title == "Stop tune" && menu.item(withTag:11)?.isEnabled == true)
    print("PASS   Status card, recording state, Find controller, Stop tune, Settings and Quit")

    // Process-local overrides keep personal layouts and bindings out of the test.
    let defaults=UserDefaults.standard
    var options=defaults.volatileDomain(forName:UserDefaults.argumentDomain)
    for key in ["dpadOnly","dwell","fullPads","manualSwipeV2","disableSteam","disableRampage","swapMenu"] {
        options[key]=false
    }
    options["layout"]=Layout.standard.rawValue
    defaults.setVolatileDomain(options,forName:UserDefaults.argumentDomain)
    let o=Orbit()
    precondition(o.isTestRun && !o.hid.opened && o.hid.device == nil)
    o.inputField={nil}
    o.dictationTarget={nil}
    o.bindings=Bindings()
    o.macDpad = .items
    o.padFullscreen = .swipe
    o.access=true
    o.hid.ready=true
    o.live=true
    o.historyKey={_,_ in preconditionFailure("Unexpected history shortcut")}
    func tap(_ bits:Int) {
        var p = Pad(); p.bits = bits
        o.input(Pad());o.input(p);o.input(Pad())
    }
    var actions:[String] = []
    var toggles = 0
    var enters = 0
    o.media = {toggles += 1;return true}
    o.enterKey = {enters += 1}
    o.routeRemote = {false};o.iPadFocused = {false}
    tap(o.menuMask);precondition(toggles == 1)
    o.mission = {actions.append("mac")}
    o.sendToPad = {_ in actions.append("ipad");return true}
    o.dictate = {actions.append("voice")}
    o.routeRemote = {false}
    o.guideFocused = {true}
    o.page = 0
    tap(512);precondition(o.page == 1)
    tap(0x80000);precondition(o.page == 0)
    o.guideFocused = {false}
    tap(16);tap(65536)
    o.lastHome = -1
    o.routeRemote = {true};o.iPadFocused = {true}
    tap(65536)
    precondition(actions == ["voice","mac","ipad"])
    let screens = [CGRect(x:0,y:0,width:1024,height:720)]
    precondition(Target.remote(CGPoint(x:1023,y:400),screens,false))
    precondition(!Target.remote(CGPoint(x:1023,y:400),screens,true))
    precondition(!Target.remote(CGPoint(x:400,y:400),screens,false))
    o.iPadFocused = {false}
    o.routeRemote = {false}
    func hold() {
        var p = Pad();p.bits = 16
        o.input(Pad());o.input(p);precondition(o.holdCenter(now()+1));o.input(Pad())
    }
    tap(8);precondition(o.layer == .board)
    tap(o.menuMask);precondition(toggles == 1 && enters == 1 && o.layer == .board)
    tap(2048);precondition(o.col == 4 && !o.usingPads)
    var sent:[CGKeyCode] = []
    o.sendArrow = {sent.append($0)}
    var stick = Pad()
    stick.lx = -0.9;stick.ry = 0.9
    o.input(stick);o.input(stick)
    precondition(o.col == 3 && sent == [126])
    stick.lx = 0;stick.ry = 0;stick.rx = 0.9
    o.input(stick);o.input(Pad())
    precondition(sent == [126,124] && o.caret == 0)
    var bytes = [UInt8](repeating:0,count:46)
    bytes[0] = 0x45;bytes[5] = 0x02;bytes[4] = 0x20
    bytes[19] = 0xc0;bytes[21] = 0x20
    bytes[25] = 0x40;bytes[27] = 0x20
    var thumbs = bytes.withUnsafeBufferPointer {Pad($0)!}
    precondition(thumbs.leftX == -0.5 && thumbs.scroll == 0.25 && thumbs.px == 0.5)
    var typed = ""
    o.typeText = {typed += $0}
    let single = o.col
    o.input(thumbs)
    precondition(!o.usingPads && o.col == single && typed.isEmpty)
    tap(1);precondition(typed == o.grid[o.row][o.col]);typed = ""
    o.input(thumbs)
    thumbs.bits |= 0x400000
    o.input(thumbs)
    precondition(!o.usingPads && typed.isEmpty)
    o.input(Pad())
    let begin = now()
    for i in 0...21 {
        _ = o.keyboardPads(thumbs,i == 0 ? Pad():thumbs,at:begin+Double(i)*0.02)
    }
    precondition(o.usingPads && typed.isEmpty)
    thumbs.bits &= ~0x400000
    o.input(thumbs)
    let expected = o.fullPads ? "ei" : "wo"
    thumbs.bits |= 0x4400000
    o.input(thumbs);o.input(thumbs)
    precondition(typed == expected)
    thumbs.bits &= ~0x4400000
    o.input(thumbs)
    thumbs.bits |= 0x400000
    o.input(thumbs);o.input(Pad())
    precondition(typed == expected + String(expected.last!))
    var axesPad = Pad()
    axesPad.rx = 1; axesPad.ly = 1
    let axes = Orbit.desktopAxes(axesPad,at:1,lastTouch:0,lastScroll:0,dead:0.17,speed:1)
    precondition(axes.pointer.x > 0 && axes.pointer.y == 0 && axes.scroll.x == 0 && axes.scroll.y > 0)
    var clicks = [UInt8]()
    let texture = Feedback()
    var swipe = Pad();swipe.bits = 0x200000
    for j in 0...12 {
        swipe.px = 0.02*Double(j)
        texture.slide(swipe,at:Double(j)*0.015){clicks.append($0.rawValue)}
    }
    precondition(clicks == [1,1,1])
    var fine = SurfaceMotion()
    swipe.px = 0
    for j in 0...120 {
        swipe.px = sin(Double(j))*0.009
        precondition(fine.delta(swipe,at:Double(j)*0.015,speed:1) == .zero)
    }
    swipe.px = 0.015
    precondition(fine.delta(swipe,at:1.815,speed:1).x <= 2)
    print("Left scrolling, right pointer, slide ticks and precision checks passed")
    var motion = SurfaceMotion()
    var finger = Pad();finger.bits = 0x200000
    precondition(motion.delta(finger,at:0,speed:1) == .zero)
    finger.px = 0.1
    precondition(motion.delta(finger,at:0.01,speed:1).x == 72)
    finger.px += 0.001
    precondition(motion.delta(finger,at:0.02,speed:1) == .zero)
    precondition(motion.delta(Pad(),at:0.03,speed:1) == .zero)
    finger.px = -0.8
    precondition(motion.delta(finger,at:0.04,speed:1) == .zero)
    finger.px = -0.5
    precondition(motion.delta(finger,at:0.16,speed:1) == .zero)
    print("Dual typing, click debouncing, lift, jitter and stale sample checks passed",typed)
    tap(256);precondition(o.layer == .desk)
    hold();precondition(o.layer == .hub)
    o.input(stick);o.input(Pad())
    precondition(o.col == 1)
    o.row = 4;o.col = 0;precondition(o.grid[4][0]=="Keyboard");tap(32);precondition(o.layer == .board)
    tap(2);precondition(o.layer == .desk)
    tap(8);precondition(o.layer == .board)
    tap(512);precondition(o.symbols && o.grid.prefix(4).allSatisfy{$0.count == 10})
    tap(256);hold();o.row = 3;o.col = 2;precondition(o.grid[3][2]=="iPad");tap(1)
    precondition(o.layer == .ipad)
    tap(0x80010);precondition(o.layer == .desk);o.hid.ready=true
    let json = Data(#"{"pid":19,"project":"KeysGame","active":"pie"}"#.utf8)
    precondition(PlayContext.rampage(json,pid:19) == .pie && PlayContext.rampage(json,pid:99) == nil)
    precondition(PlayContext.steamGame(path:"/Volumes/External/steamapps/common/Game/bin",parents:[]))
    precondition(PlayContext.steamGame(path:"/Example",parents:["steam_osx"]))
    precondition(!PlayContext.steamGame(path:"/Applications/Finder.app",parents:["launchd"]))
    var requests:[CGKeyCode] = []
    o.editorKey = {code,_ in requests.append(code)}
    if o.rampageAuto {
        o.transition(.editor);tap(o.menuMask);precondition(requests == [35])
        o.transition(.pie);precondition(o.layer == .play)
        tap(o.menuMask);o.stopTick(now()+2);precondition(requests == [35])
        var start = Pad();start.bits = o.menuMask
        o.input(start);o.stopTick(now()+1.15);o.stopTick(now()+2)
        precondition(requests == [35,53])
        o.input(Pad());o.transition(.editor);precondition(o.layer == .desk)
    }
    if o.steamAuto {
        o.transition(.steam);precondition(o.layer == .steam && !o.hid.ready)
        tap(1);tap(16);precondition(o.layer == .steam)
        o.transition(.outside);precondition(o.layer == .desk)
        o.hid.ready=true
    }
    precondition(toggles == 1 && enters == 1)
    print("Focused playback, Enter, sticks, menu navigation, RAMPAGE Start/Stop and Steam switching passed")
    precondition(!o.hid.opened && o.hid.device == nil && !o.capture.isBusy && !o.capture.isRecording)
    print("PASS   Synthetic navigation, rear buttons, symbols and iPad mode")
}

if CommandLine.arguments.contains("--test") {
    NSApplication.shared.setActivationPolicy(.prohibited)
    MainActor.assumeIsolated {runSyntheticTests()}
    exit(EXIT_SUCCESS)
}
let app = NSApplication.shared
if Bundle.main.bundleIdentifier == "local.dalba.SteamControllerMac" && !UserDefaults.standard.bool(forKey:"imported") {
    let prefs = UserDefaults.standard
    let previous = prefs.persistentDomain(forName:"local.dalba.OrbitPad") ?? [:]
    for name in ["speed","padSpeed","auto","layout","theme","compact","fullPads","swapMenu","dwell","dwellTime","repeatRate","reverseScroll","scrollSpeed","dead","disableSteam","disableRampage"] {
        if let value = previous[name] {prefs.set(value,forKey:name)}
    }
    prefs.set(true,forKey:"imported")
}
app.setActivationPolicy(.accessory)
let delegate = App()
app.delegate = delegate
app.run()
