import SwiftUI
import IOKit.hid
import ServiceManagement

enum Layer:String { case ipad = "iPad", desk = "Desktop", board = "Keyboard", hub = "Launchpad", play = "WASD", steam = "Game" }
let letters = ["1234567890","qwertyuiop","asdfghjkl'","zxcvbnm,./"]
let marks = ["!@#$%^&*()","[]{}<>+-=_","\\|~`:;\"?/§", "€£¥•°©…—÷×"]
let shortcuts = [
    ["YouTube","Music","Play / Pause","Full screen"],
    ["ChatGPT","OpenCode","Terminal","Finder"],
    ["Copy","Paste","Undo","Save"],
    ["Search","Next app","iPad","Steam"],
    ["Keyboard","Desktop","WASD","Game"]
]
let icons = ["play.rectangle.fill","music.note","playpause.fill","arrow.up.left.and.arrow.down.right",
             "bubble.left.fill","chevron.left.forwardslash.chevron.right","terminal","folder.fill",
             "doc.on.doc","doc.on.clipboard","arrow.uturn.backward","square.and.arrow.down",
             "magnifyingglass","macwindow.on.rectangle","ipad","gamecontroller",
             "keyboard","desktopcomputer","keyboard.fill","gamecontroller.fill"]
let now = { ProcessInfo.processInfo.systemUptime }

final class ControllerPreview:ObservableObject {
    @Published private(set) var report=Pad()
    private var last=0.0
    func update(_ pad:Pad) {
        let t=now()
        guard pad.bits != report.bits || t-last>0.04 else {return}
        last=t
        if pad.bits==0 && report.bits==0 && max(abs(pad.lx),abs(pad.ly),abs(pad.rx),abs(pad.ry),abs(report.lx),abs(report.ly),abs(report.rx),abs(report.ry))<0.04 {return}
        report=pad
    }
}
final class Orbit: ObservableObject {
    static let defaultPadSpeed=1.17, defaultStickSpeed=1.18, defaultPadGain=0.9
    let preview=ControllerPreview()
    let capture=MacCapture()
    @Published var showSetup=false
    @Published var finding=false
    private var tuneID=0
    func findController() {
        tuneID &+= 1
        if finding {finding=false;return}
        guard !isTestRun,live,hid.device != nil,layer != .steam else {flash("Connect the controller in Desktop mode");return}
        finding=true
        playNote(0,id:tuneID)
    }
    private func playNote(_ index:Int,id:Int) {
        guard finding && tuneID==id else {return}
        guard let device=hid.device,live,layer != .steam,index<Feedback.finderTune.count else {finding=false;return}
        let (hz,beats)=Feedback.finderTune[index]
        if hz>0 {feel.play(hz,beats*125-15,device:device)}
        DispatchQueue.main.asyncAfter(deadline:.now()+Double(beats)*0.125) { [weak self] in self?.playNote(index+1,id:id) }
    }
    private let shortcutOverlay=ShortcutOverlay()
    private var batteryAlert=BatteryAlert()
    private var chords=ControllerChords()
    private var switchChord=ControllerSwitchChord()
    @Published private(set) var switchButtons=0
    private(set) var hardwareSwitches=0
    private var gameSwitchBuffer=GameSwitchBuffer()
    private var grips=GripBuffer()
    private var pendingHome=false
    var testCommand:((ControllerCommand)->Void)?
    var shortcutTime:()->Double=now
    // Pin the output at the first intentional slide. A crossing or a
    // direction change mid-gesture must not toggle the other device.
    private var volumeOnPad:Bool?
    private var seekOnPad:Bool?
    private var blockSeek=false
    // Latch the destination when the chord starts, before releasing buttons
    // or crossing an edge can change the target. Stop always owns its session.
    private var captureOnPad=false
    var testCapture:((Bool,Bool)->Void)?
    private func command(_ action:ControllerCommand) {
        if action == .screenshot || action == .startRecording {
            guard captureOnPad == iPadTarget else {
                if !isTestRun {flash("Screen changed · press Start + Select again")}
                return
            }
            if isTestRun {testCapture?(captureOnPad,action == .startRecording)}
        }
        if isTestRun {testCommand?(action);return}
        switch action {
        case .help(let visible):
            if visible {
                DispatchQueue.main.asyncAfter(deadline:.now()+0.24) { [weak self] in
                    guard let self, self.chords.showingHelp else {return}
                    self.shortcutOverlay.show(self)
                }
            } else {shortcutOverlay.hide()}
        case .mute:flash(MacVolume.adjust(nil));pulse()
        case .volume(let steps):flash(MacVolume.adjust(steps));pulse(.both,click:false)
        case .seek(let forward):
            if Mac.focusedSeek(forward:forward) {pulse(.left,click:false)}
        case .screenshot:capture.screenshot(iPad:captureOnPad)
        case .startRecording:capture.start(iPad:captureOnPad)
        case .stopRecording:capture.stop()
        case .game:toggleControllerMode()
        }
    }
    var transport:String {
        guard let device=hid.device,let raw=IOHIDDeviceGetProperty(device,"Transport" as CFString) as? String else {return isTestRun ? "Bluetooth":"Connected"}
        return raw.hasPrefix("Bluetooth") ? "Bluetooth":raw
    }
    @Published var context = PlayContext.outside
    @Published var automaticGames=UserDefaults.standard.bool(forKey:"automaticGames002") {
        didSet {if !isTestRun {UserDefaults.standard.set(automaticGames,forKey:"automaticGames002")}}
    }
    @Published var launchingObelisk=false
    @Published var obeliskLaunchNote=""
    var foregroundGame:GameHost?
    var resumeManualAfterClick=false
    @Published var browserAuto = !UserDefaults.standard.bool(forKey:"disableBrowserGames") {
        didSet {if !isTestRun {UserDefaults.standard.set(!browserAuto,forKey:"disableBrowserGames")}}
    }
    @Published var disabledGames=Set(UserDefaults.standard.stringArray(forKey:"disabledGameHosts") ?? []) {
        didSet {if !isTestRun {UserDefaults.standard.set(disabledGames.sorted(),forKey:"disabledGameHosts")}}
    }
    func gameEnabled(_ host:GameHost?) -> Bool {
        guard let host else {return false}
        switch host {
        case .unreal:return rampageAuto
        case .steam:return steamAuto
        case .browser:return browserAuto
        default:return !disabledGames.contains(host.rawValue)
        }
    }
    func gameSwitch(_ host:GameHost) -> Binding<Bool> {
        Binding(get:{self.gameEnabled(host)},set:{active in
            if active {self.disabledGames.remove(host.rawValue)} else {self.disabledGames.insert(host.rawValue)}
        })
    }
    @Published var gameHost:GameHost?
    @Published var allowNativeObelisk = !UserDefaults.standard.bool(forKey:"mapObelisk002") {
        didSet {if !isTestRun {UserDefaults.standard.set(!allowNativeObelisk,forKey:"mapObelisk002")}}
    }
    @Published var allowNativeSteam = (UserDefaults.standard.object(forKey:"nativeSteam002") as? Bool) ?? true {
        didSet {if !isTestRun {UserDefaults.standard.set(allowNativeSteam,forKey:"nativeSteam002")}}
    }
    @Published var readLayouts = !UserDefaults.standard.bool(forKey:"skipSteamLayouts") {
        didSet {if !isTestRun {UserDefaults.standard.set(!readLayouts,forKey:"skipSteamLayouts")}}
    }
    @Published var priorityInput = !UserDefaults.standard.bool(forKey:"sharedController002") {
        didSet {if !isTestRun {UserDefaults.standard.set(!priorityInput,forKey:"sharedController002")}}
    }
    let gameOutput=GameOutput()
    @Published var preferXbox = !UserDefaults.standard.bool(forKey:"alwaysMap002") {
        didSet {if !isTestRun {UserDefaults.standard.set(!preferXbox,forKey:"alwaysMap002")}}
    }
    var steamLayout:SteamLayout?
    // Controller-only activity totals. No text, keyboard events or raw inputs.
    private(set) var gamePadTicks=0
    private(set) var gamePadClicks=0
    private(set) var gameButtons=0
    private(set) var gameAxesSeen=0
    private(set) var gameTouchSeen=0
    private(set) var gameHapticDeliveries=0
    private var gameSession=0
    var testPadFeedback:((Feedback.Side,Bool)->Void)?
    private func gamePadPulse(_ side:Feedback.Side,click:Bool) {
        guard strength>0 else {return}
        if click {gamePadClicks += 1} else {gamePadTicks += 1}
        if isTestRun {testPadFeedback?(side,click);return}
        // Sending a short pad pulse doesn't switch on the firmware desktop
        // emulation or take exclusive control away from the game.
        let session=gameSession
        feel.pulse(side,click:click,strength:strength,device:hid.device) { [weak self] in
            guard let self, self.gameSession==session else {return}
            self.gameHapticDeliveries += 1
        }
    }
    private func updateGamePads(_ p:Pad,previous:Pad) {
        if texture && strength>0 {feel.slide(p,at:shortcutTime()){gamePadPulse($0,click:false)}}
        for (key,side) in [(Physical.leftPad,Feedback.Side.left),(.rightPad,.right)] {
            if key.held(p) && !key.held(previous) {gamePadPulse(side,click:true)}
        }
    }
    private func noteGameInput(_ p:Pad) {
        gameButtons |= p.bits & 0x0ccfffff
        if abs(p.lx)>0.2 {gameAxesSeen |= 1}
        if abs(p.ly)>0.2 {gameAxesSeen |= 2}
        if abs(p.rx)>0.2 {gameAxesSeen |= 4}
        if abs(p.ry)>0.2 {gameAxesSeen |= 8}
        if p.lt>6553 {gameAxesSeen |= 16}
        if p.rt>6553 {gameAxesSeen |= 32}
        if p.held(0x2000000) {gameTouchSeen |= 1}
        if p.held(0x200000) {gameTouchSeen |= 2}
    }
    // Release the physical device early enough for a host that enumerates
    // controllers at startup. Visible menus still use desktop mappings.
    var sharingForLaunch=false
    @Published var gamePadMode=GamePadMode(rawValue:UserDefaults.standard.string(forKey:"gamePadMode002") ?? "") ?? .split {
        didSet {
            guard gamePadMode != oldValue else {return}
            if !isTestRun {UserDefaults.standard.set(gamePadMode.rawValue,forKey:"gamePadMode002")}
            if layer == .play || layer == .steam {
                resetLogicalButtons()
                feel.reset()
            }
        }
    }
    @Published var padSupplement = !UserDefaults.standard.bool(forKey:"disableObeliskPads002") {
        didSet {if !isTestRun {UserDefaults.standard.set(!padSupplement,forKey:"disableObeliskPads002")}}
    }
    // A game's raw device slot can be occupied by the other controller.
    // The six-button switch can instead route the entire report through one
    // mapping. Keep the native-only comparison client independent of this.
    @Published var mapAllControls = !UserDefaults.standard.bool(forKey:"nativeOnlySwitch002") {
        didSet {if !isTestRun {UserDefaults.standard.set(!mapAllControls,forKey:"nativeOnlySwitch002")}}
    }
    @Published var startObeliskController = !UserDefaults.standard.bool(forKey:"manualObeliskStart002") {
        didSet {if !isTestRun {UserDefaults.standard.set(!startObeliskController,forKey:"manualObeliskStart002")}}
    }
    private(set) var switchedByUser=false
    private(set) var gameMenu=false
    private var manualPads=false
    private func directGame(_ host:GameHost?,captured:Bool)->Bool {
        guard mapAllControls,let host else {return false}
        switch host {
        case .steam: return !allowNativeSteam
        case .browser,.unreal: return captured
        case .obelisk: return !allowNativeObelisk
        case .crossover,.minecraft,.other: return true
        }
    }
    var obeliskNative:Bool {layer == .steam && (context == .obelisk || (manualGame && gameHost == .obelisk))}
    var obeliskPads:Bool {obeliskNative && (context == .obelisk ? padSupplement:manualPads)}
    var prepareObelisk:Bool {
        priorityInput && gameEnabled(.obelisk) && allowNativeObelisk && (!automaticGames || startObeliskController || preferXbox)
    }
    // Obelisk enumerates the controller before the first game window. Do not
    // take it back for menu navigation or when the pointer becomes visible.
    func canStartObelisk(_ host:GameHost?,paused:Bool)->Bool {
        host == .obelisk && startObeliskController && allowNativeObelisk &&
        gameEnabled(host) && !paused && layer == .desk && !testing && !iPadTarget &&
        !resumeManualAfterClick && bindings.changes[.game] == nil
    }
    func updateManualHost(_ host:GameHost?,captured:Bool) {
        guard manualGame else {return}
        if gameHost != host {gameHost=host}
        if switchedByUser {
            let route:Layer=directGame(host,captured:captured) ? .play:.steam
            if layer != route {change(route)}
        }
        let menu = switchedByUser && layer == .play && !captured && (host == .obelisk || host == .crossover || host == .minecraft)
        if gameMenu != menu {
            gameMenu=menu
            resetLogicalButtons()
            blocked=true
        }
        let pads = layer == .steam && host == .obelisk && captured && padSupplement
        if manualPads != pads {
            // Never keep a movement key down after leaving captured play.
            manualPads=pads
            resetLogicalButtons()
            feel.reset()
        }
    }
    func nativeRoute(for host:GameHost?) -> PlayContext? {
        guard gameEnabled(host), preferXbox, bindings.changes[.game] == nil,
              !(readLayouts && steamLayout?.name.hasPrefix("Steam ") == true) else {return nil}
        if host == .obelisk && allowNativeObelisk {return .obelisk}
        if host == .steam && allowNativeSteam {return .steam}
        return nil
    }
    var xboxCandidate:Bool {
        preferXbox && !manualGame && !rampPlaying && gameHost != .minecraft && gameHost != .unreal &&
        !(readLayouts && steamLayout?.name.hasPrefix("Steam ") == true)
    }
    private func syncGameOutput() {
        guard !isTestRun else {return}
        if layer == .play && !loadingLayout && xboxCandidate && permissionsOK && !testing && hid.device != nil && hid.ready && now()-hid.last<0.5 {
            if !gameOutput.active && !gameOutput.unavailable {
                if !heldKeys.isEmpty || left || right {release()}
                gameOutput.start()
                if !gameOutput.active {flash("Xbox unavailable · keyboard mapping active")}
            }
        } else if gameOutput.active {gameOutput.stop()}
    }
    var loadingLayout=false
    private var mappedKeys=Set<UInt16>()
    func mappedGame(_ source:Pad) -> Pad {
        var game=bindings
        mappedKeys.removeAll(keepingCapacity:true)
        if !gameOutput.active && readLayouts && !rampPlaying && gameHost != .minecraft,let layout=steamLayout,
           !switchedByUser || layout.name.hasPrefix("Steam ") {
            for (button,key) in layout.map where game.changes[.game]?[button]==nil {
                game.set(.gameKey(key),for:button,in:.game)
            }
        }
        for (button,action) in game.changes[.game] ?? [:] where button.held(source) {
            if case .gameKey(let key)=action {mappedKeys.insert(key.code)}
        }
        return game.translate(source,previous:lastPhysical,mode:.game,swap:swapMenu){[weak self] in self?.dispatchExtra($0,mode:.game)}
    }
    @Published var gameMic=false
    var onGameEscape:()->Void = {}
    var onDesktopClick:()->Void = {}
    private var swallowingSteam=false
    let steamDesktop=SteamDesktopGuard()
    private var grabAttempted=false
    private var grabStart=0.0
    private var retryGrabAt=0.0
    private var wheelFilter=DesktopWheel()
    private var gameRemainder=CGPoint.zero
    var manualGame:Bool {(layer == .play || layer == .steam) && context == .outside}
    var controllerModeOn:Bool {layer == .steam || (manualGame && layer == .play)}
    func useNativeController() {
        if testing {setTesting(false)}
        switchedByUser=false
        sharingForLaunch=false
        resumeManualAfterClick=false
        context = .outside
        gameHost=foregroundGame
        change(.steam)
    }
    func toggleControllerMode() {
        if testing {setTesting(false)}
        resumeManualAfterClick=false
        if controllerModeOn {
            leaveGame(sendEscape:false)
        } else {
            sharingForLaunch=false
            context = .outside
            gameHost=foregroundGame
            switchedByUser=true
            let captured = !isTestRun && Target.visible() == false
            change(directGame(foregroundGame,captured:captured) ? .play:.steam)
            updateManualHost(foregroundGame,captured:captured)
        }
    }
    // Switching applications releases all held outputs without losing a
    // manual choice. Don't replay a held trigger into a different window.
    func gameFocusChanged() {
        guard manualGame else {endGameFocus();return}
        resetLogicalButtons()
        motion=SurfaceMotion()
        gameSwitchBuffer=GameSwitchBuffer()
        blocked=true
    }
    func endGameFocus() {
        sharingForLaunch=false
        if layer == .play || layer == .steam {change(.desk)}
        if context != .outside {context = .outside}
        if gameHost != nil {gameHost=nil}
    }
    func leaveGame(sendEscape:Bool) {
        let pie=context == .pie
        resumeManualAfterClick=sendEscape && manualGame && gameHost != nil
        onGameEscape()
        endGameFocus()
        if sendEscape {editorKey(pie ? 122:53,pie ? .maskShift:[])}
    }
    func prepareForGameLaunch() {
        sharingForLaunch=true
        syncGrab(now())
    }
    private func syncGrab(_ time:Double) {
        guard !isTestRun else {return}
        let remote=layer == .ipad || handoff != nil || ControlRoute.live?.pointer == true
        let native=layer == .steam || (layer == .desk && sharingForLaunch)
        let want=priorityInput && permissionsOK && hid.device != nil && !native && !remote
        // Steam Input needs its own outputs. In Obelisk, only the game needs
        // the physical report. Keep Steam's desktop shortcuts out of the game.
        let guardSteam=SteamDesktopGuard.wanted(priority:priorityInput,permitted:permissionsOK,
            receiving:hid.device != nil && (hid.ready || obeliskNative) && time-hid.last<0.6,
            native:layer == .steam && !obeliskNative,remote:remote,exclusive:hid.exclusive)
        steamDesktop.update(wanted:guardSteam && (native || time<retryGrabAt),at:time)
        if !want {
            grabAttempted=false;retryGrabAt=0
            // Keep the six pressed buttons out of the newly opened game.
            if hid.exclusive && ((!swallowingSteam && !switchChord.releasing) || time-hid.last>0.25) {
                _=hid.gameAccess(false); heartbeat = -5
            }
        } else if !hid.exclusive && time >= retryGrabAt && time-hid.last < 0.20 &&
                  !left && !right && heldKeys.isEmpty && chord == 0 &&
                  SteamDesktopGuard.safeToReserve(lastPhysical,swallowingSteam:swallowingSteam) {
            grabAttempted=true;grabStart=time
            wheelFilter=DesktopWheel()
            if !hid.gameAccess(true) {
                retryGrabAt=time+8
                flash("Shared input · Steam may also read buttons")
            } else {
                retryGrabAt=0
                steamDesktop.update(wanted:false,at:time)
            }
            heartbeat = -5
        } else if hid.exclusive && time-grabStart>1.2 && time-hid.last>1.2 {
            _=hid.gameAccess(false);heartbeat = -5
            // Do not interrupt a recovered shared stream every few seconds.
            retryGrabAt=time+30
            flash("No controller reports · shared input restored")
        }
    }
    @Published var steamAuto = !UserDefaults.standard.bool(forKey:"disableSteam") {
        didSet {UserDefaults.standard.set(!steamAuto,forKey:"disableSteam")}
    }
    @Published var rampageAuto = !UserDefaults.standard.bool(forKey:"disableRampage") {
        didSet {UserDefaults.standard.set(!rampageAuto,forKey:"disableRampage")}
    }
    var stopStart:Double?
    @Published var swapMenu = UserDefaults.standard.bool(forKey:"swapMenu") {
        didSet {UserDefaults.standard.set(swapMenu,forKey:"swapMenu")}
    }
    var menuMask:Int {swapMenu ? 0x4000 : 0x40}
    var viewMask:Int {swapMenu ? 0x40 : 0x4000}
    var editorKey:(CGKeyCode,CGEventFlags)->Void = {Mac.key($0,$1)}
    static let pages = [0,1,2,3,8,6,7,4,5]
    let focusNav=FocusNavigation()
    let textClicks=TextFieldClick()
    @Published var highlight=FocusHighlight.load() {
        didSet {focusNav.highlight=highlight;if !isTestRun {FocusHighlight.save(highlight)}}
    }
    var remoteSelection=RemoteSelection()
    private var suppressA=false
    private var lastPhysical=Pad()
    private var lastProfile:Profile?
    private var waitingForLift=false
    // Universal Control cannot report the player's state. Alternate only
    // after a complete drag and release. Keep explicit up/down bindings
    // available for players that also change state through touch.
    private var nextVideoSwipe=PointerGesture.videoUp
    var testGesture:((PointerGesture)->Bool)?
    @Published var macDpad=MacDpad(rawValue:UserDefaults.standard.string(forKey:"macDpad") ?? "") ?? .items {
        didSet {if !isTestRun {UserDefaults.standard.set(macDpad.rawValue,forKey:"macDpad")};clearFocus()}
    }
    // Retained for importing legacy profiles. No controller path uses this distance.
    var padTapDistance=96.0
    @Published var padConfirmation=PadConfirmation(rawValue:UserDefaults.standard.string(forKey:"padConfirmation") ?? "") ?? .space {
        didSet {if !isTestRun {UserDefaults.standard.set(padConfirmation.rawValue,forKey:"padConfirmation")}}
    }
    @Published var padFullscreen=PadFullscreen.load() {
        didSet {if !isTestRun {UserDefaults.standard.set(padFullscreen.rawValue,forKey:"padFullscreen")};nextVideoSwipe = .videoUp}
    }
    @Published var bindings=Bindings.load() {
        didSet {
            if !isTestRun {bindings.save()}
            resetLogicalButtons(); waitingForLift=true
        }
    }
    func clearFocus() {
        if focusNav.engaged {focusNav.cancel()}
        if keyboardSelection && pad.held(1) {suppressA=true}
        keyboardSelection=false
    }
    func remoteScreen(held:Bool) {
        if held && padFullscreen != .docked {requestPad(padFullscreen == .window ? .videoFull:.windowFull);return}
        switch padFullscreen {
        case .window:requestPad(.windowFull)
        case .player:requestPad(.videoFull)
        case .swipe:performGesture(nextVideoSwipe)
        case .docked:performGesture(held ? .videoDown:nextVideoSwipe)
        case .doubleClick:performGesture(.doubleClick)
        }
    }
    @Published var layout = Layout(rawValue:UserDefaults.standard.string(forKey:"layout") ?? "") ?? .standard {
        didSet {UserDefaults.standard.set(layout.rawValue,forKey:"layout")}
    }
    @Published var dwell = UserDefaults.standard.bool(forKey:"dwell") {
        didSet {UserDefaults.standard.set(dwell,forKey:"dwell")}
    }
    @Published var reverseScroll = UserDefaults.standard.bool(forKey:"reverseScroll") {
        didSet {UserDefaults.standard.set(reverseScroll,forKey:"reverseScroll")}
    }
    @Published var scrollSpeed = (UserDefaults.standard.object(forKey:"scrollSpeed") as? Double) ?? 1 {
        didSet {UserDefaults.standard.set(scrollSpeed,forKey:"scrollSpeed")}
    }
    @Published var dead = (UserDefaults.standard.object(forKey:"dead") as? Double) ?? 0.17 {
        didSet {UserDefaults.standard.set(dead,forKey:"dead")}
    }
    @Published var repeatRate = (UserDefaults.standard.object(forKey:"repeatRate") as? Double) ?? 1 {
        didSet {UserDefaults.standard.set(repeatRate,forKey:"repeatRate")}
    }
    @Published var dwellTime = (UserDefaults.standard.object(forKey:"dwellTime") as? Double) ?? 0.7 {
        didSet {UserDefaults.standard.set(dwellTime,forKey:"dwellTime")}
    }
    @Published var testing = false
    @Published var litButtons = 0
    @Published var missionCount = 0
    @Published var lastAction = "Press Steam to check routing"
    @Published var controllerMode = false

    @Published var autoCross = !UserDefaults.standard.bool(forKey:"disableCrossing") {
        didSet { UserDefaults.standard.set(!autoCross,forKey:"disableCrossing") }
    }
    @Published var crossingEdge = CrossingEdge(rawValue:UserDefaults.standard.string(forKey:"crossingEdge") ?? "") ?? .right {
        didSet { UserDefaults.standard.set(crossingEdge.rawValue,forKey:"crossingEdge") }
    }
    @Published var iPadScale = (UserDefaults.standard.object(forKey:"matchedPointerGain") as? Double) ?? Orbit.defaultPadGain {
        didSet {UserDefaults.standard.set(iPadScale,forKey:"matchedPointerGain")}
    }
    @Published var protectPages = !UserDefaults.standard.bool(forKey:"disablePageGuard") {
        didSet {
            UserDefaults.standard.set(!protectPages,forKey:"disablePageGuard")
            if !protectPages {resetSwipe()}
        }
    }
    private var pageSwipe = PageSwipe()
    var homePages = HomePages()
    @Published var guardWidgets = !UserDefaults.standard.bool(forKey:"allowWidgets") {
        didSet {
            UserDefaults.standard.set(!guardWidgets,forKey:"allowWidgets")
            if guardWidgets {homePages.home()} else {homePages.inApp()}
        }
    }
    private var wheelPaused = false
    private var wheelRefresh = 0.0
    private var sentWheelTicks = 0
    private var lastWheelSnapshot = 0.0
    private var matchedPointer = SharedPointer()
    private var feedScroll = FeedScroll()
    // Universal Control gives us no coordinates. A focus change or a fresh
    // crossing can leave the cursor on the window resize handle. Require
    // an intentional pointer movement before dragging inside a video.
    private var playerAim=CGPoint.zero
    func notePlayerMotion(_ delta:CGPoint) {
        guard hypot(playerAim.x,playerAim.y)<32 else {return}
        playerAim.x+=delta.x;playerAim.y+=delta.y
    }
    private var lastRemotePad = SurfaceMotion()
    private var stickCross = SharedPointer()
    private var guardingPages:Bool {
        protectPages && bridgeStatus == .ready && !isTestRun && !testing && permissionsOK &&
        (layer == .ipad || handoff?.remote == true) && ControlRoute.live?.pointer == true
    }
    private func resetSwipe() {
        cardStroke=CardStroke();playerStroke=PlayerStroke()
        pageSwipe = PageSwipe(); homePages.lift()
        matchedPointer = SharedPointer();feedScroll=FeedScroll()
        lastRemotePad = SurfaceMotion()
        if wheelPaused {
            PadBridge.pointer(PointerReport())
            if hid.device == nil || hid.nativeMouse() {wheelPaused = false}
        }
    }
    private func deliverPointer(_ step:CGPoint,_ p:Pad,at t:Double,stick:Bool = false) {
        let gain = iPadScale * (assistUntil > t ? 2:1)
        for report in matchedPointer.reports(delta:step,buttons:SharedPointer.buttons(p),gain:gain,at:t) {
            remoteSelection.moved(CGPoint(x:report.x,y:report.y))
            guard !dismissing else {continue}
            if !cards.active {notePlayerMotion(CGPoint(x:report.x,y:report.y))}
            cards.move(report,at:t)
            PadBridge.pointer(report,stick:stick)
        }
    }
    private func scrollInput(_ p:Pad) {
        guard guardingPages else {
            if wheelPaused {resetSwipe()}
            return
        }
        let t = now()
        if !wheelPaused || t >= wheelRefresh {
            // One source for both axes. Never combine the firmware mouse and
            // the virtual one after a Universal Control crossing.
            guard hid.nativeMouse(false) else {resetSwipe();return}
            wheelPaused = true
            wheelRefresh = t+1.5
        }
        if PageSwipe.eligible(p) && !dismissing && allowWheel {
            var wheel=p
            if cards.active && p.held(0x2000000) {wheel.scroll=0}
            pageSwipe.sample(wheel,at:t,verticalSpeed:scrollSpeed,reverse:reverseScroll)
        }
        else {pageSwipe = PageSwipe();homePages.lift()}
        if SharedPointer.buttons(p) != 0 {homePages.inApp()}
        if p.held(viewMask) && p.held(4096|2048) && !pad.held(4096|2048) {
            if p.held(4096) {guardWidgets=true;homePages.home();flash("First Home page")}
            else {homePages.inApp();flash("In-app scrolling")}
            pulse(.left)
        }
        let delta = lastRemotePad.delta(p,at:t,speed:padSpeed)
        deliverPointer(delta,p,at:t)
        if p.held(viewMask) && p.held(8192|1024) && !pad.held(8192|1024) {
            adjustIPad(p.held(8192) ? 0.1:-0.1)
        }
    }
    func adjustIPad(_ amount:Double) {
        iPadScale = min(2.5,max(0.2,((iPadScale+amount)*10).rounded()/10))
        lastAction = String(format:"iPad speed  %.1f×",iPadScale)
        pulse(.right);flash(lastAction);recordStatus()
    }
    private func remoteStick(_ t:Double) {
        let axes = Self.desktopAxes(pad,at:t,lastTouch:lastTouch,lastScroll:lastScroll,dead:dead,speed:speed)
        if wheelPaused {
            if axes.pointer != .zero {deliverPointer(axes.pointer,pad,at:t,stick:true)}
        } else if layer == .desk, handoff?.remote == false,bridgeStatus == .ready,
                  axes.pointer != .zero,SharedPointer.buttons(pad)==0 {
            for frame in stickCross.reports(delta:axes.pointer,buttons:0,gain:1,at:t) {
                PadBridge.pointer(frame,crossing:true)
            }
        }
    }
    @Published var closeWindow = !UserDefaults.standard.bool(forKey:"homeInsteadOfClose") {
        didSet {UserDefaults.standard.set(!closeWindow,forKey:"homeInsteadOfClose")}
    }
    @Published var cardSwipe = CardSwipe.load() {
        didSet {if !isTestRun {UserDefaults.standard.set(cardSwipe.rawValue,forKey:"cardGesture")}}
    }
    var cards=CardDismissal()
    private var cardStroke=CardStroke()
    private var playerStroke=PlayerStroke()
    private var allowWheel=true
    private var cardStart:Double?
    private var cardStartNext:Double?
    private var dismissing=false
    func performGesture(_ gesture:PointerGesture,method:CardSwipe? = nil) {
        guard !dismissing,SharedPointer.buttons(pad)==0 else {return}
        if padFullscreen == .docked && [.miniPlayer,.videoDown,.videoUp].contains(gesture)
            && hypot(playerAim.x,playerAim.y)<32 {
            lastAction="Aim inside the video with the right stick or pad first"
            flash(lastAction);pulse(.left);recordStatus()
            return
        }
        let stroke=method ?? cardSwipe
        if isTestRun {
            if let testGesture, access, iPadTarget {finishGesture(gesture,sent:testGesture(gesture),method:stroke)}
            return
        }
        guard guardingPages else {
            if iPadTarget {flash("Enable Mac motion in iPad settings to use gestures")}
            return
        }
        dismissing=true
        pageSwipe=PageSwipe()
        PadBridge.gesture(gesture,method:stroke,windowed:padFullscreen == .docked) { [weak self] ok in
            self?.finishGesture(gesture,sent:ok,method:stroke)
        }
    }
    private func finishGesture(_ gesture:PointerGesture,sent:Bool,method:CardSwipe = .flick) {
        dismissing=false
        lastRemotePad=SurfaceMotion()
        if sent {
            switch gesture {
            case .card:
                lastAction=method.rawValue+" sent · aim again or press B to leave"
            case .videoUp:nextVideoSwipe = .videoDown; lastAction="Swiped up on video · next swipe goes down"
            case .videoDown:nextVideoSwipe = .videoUp; lastAction="Swiped down on video · next swipe goes up"
            case .miniPlayer:nextVideoSwipe = .videoUp; lastAction="Lower player gesture sent"
            case .doubleClick:lastAction="Double-click sent"
            case .singleClick:lastAction="Clicked on iPad"
            }
        } else {lastAction="Gesture interrupted · check the iPad pointer"}
        pulse(sent ? .both:.left)
        recordStatus()
    }
    // Keep remapped and default card actions behind the same fresh-hover check.
    func dismissCard(at time:Double,method:CardSwipe? = nil) -> Bool {
        guard !dismissing else {return true}
        switch cards.tap(at:time) {
        case .drag:performGesture(.card,method:method)
        case .wait:flash(cards.active ? "Point at a card with the right stick or pad":"App Switcher timed out · hold Steam to reopen")
        case .ordinary:return false
        }
        return true
    }
    var steamDown:Double?
    var steamHeld = false
    func remoteSteam(_ t:Double,down:Bool,pressed:Bool) -> Bool {
        if pressed && (layer == .desk || layer == .ipad) && iPadTarget {
            steamDown=t;steamHeld=false
        }
        guard let start=steamDown else {return false}
        if !iPadTarget || dismissing {steamHeld=true}
        if !steamHeld && t-start >= 0.5 && !dismissing {
            steamHeld=true;homeCount+=1
            requestPad(.switcher)
        }
        if !down {
            steamDown=nil
            if !steamHeld && !dismissing && t-lastHome > 0.30 {
                lastHome=t;homeCount+=1
                if !dismissCard(at:t) {
                    if dockedVideo {requestPad(.home)}
                    else if swipeInstead {assistSwipe()}
                    else {requestPad(closeWindow ? .close:.home)}
                }
            }
        }
        return true
    }
    @Published var alternateHome = UserDefaults.standard.bool(forKey:"alternateHome") {
        didSet {UserDefaults.standard.set(alternateHome,forKey:"alternateHome")}
    }
    @Published var swipeInstead = UserDefaults.standard.bool(forKey:"manualSwipeV2") {
        didSet {UserDefaults.standard.set(swipeInstead,forKey:"manualSwipeV2")}
    }
    @Published var speedUnavailable = false
    var speedRetries = 0
    var speedPending = true
    var assistUntil = 0.0
    var handoff:PointerHandoff?
    func updateNativeSpeed(_ t:Double) {
        guard !isTestRun, layer == .ipad || handoff != nil else {return}
        if assistUntil > 0 && t >= assistUntil {
            assistUntil = 0; speedPending = true
        }
        guard speedPending else {return}
        speedPending = false
        if wheelPaused {speedUnavailable=false;return}
        let ok = hid.tunePointer(macSpeed:padSpeed,scale:2.9,assist:assistUntil>t)
        if ok {speedRetries = 0}
        else if speedRetries < 2 {
            speedRetries += 1
            DispatchQueue.main.asyncAfter(deadline:.now()+0.35) { [weak self] in self?.speedPending = true }
        }
        if speedUnavailable == ok {speedUnavailable = !ok}
    }
    func stopNativeSpeed() {
        resetSwipe()
        speedRetries = 0
        hid.restorePointerSpeed()
        assistUntil = 0
        speedPending = true
    }
    func assistSwipe() {
        assistUntil = now()+3
        speedPending = true
        lastAction = "Swipe down past the bottom twice"
        flash(lastAction)
        pulse(.both)
        recordStatus()
    }
    var nextPointerCheck = 0.0
    func beginHandoff(at t:Double,remote:Bool) {
        guard hid.nativeMouse() else {return}
        clearFocus();typedIn=nil; textClicks.cancel();padGesture=PadGesture()
        handoff = PointerHandoff(started:t,remote:remote)
        speedPending = true
        direction = 0; motion = SurfaceMotion(); feel.reset()
        check = -1
    }
    func endHandoff() {
        guard handoff != nil else {return}
        handoff = nil
        remoteSelection.reset();cards.cancel()
        stopNativeSpeed()
        hid.ready = false; heartbeat = -5; check = -1
        motion = SurfaceMotion();feel.reset()
    }
    func checkHandoff(_ t:Double) {
        guard autoCross, layer == .desk, !testing, !isTestRun else {endHandoff();return}
        guard !left && !right && !blocked && chord == 0 && !pad.held(0x0cc00000) && pad.rt < 4000 && pad.lt < 4000 else {return}
        guard handoff != nil || t >= nextPointerCheck else {return}
        if let state = ControlRoute.live, !state.pointer, handoff?.remote==true {
            endHandoff();return
        }
        if ControlRoute.live?.pointer == true {
            if handoff == nil {beginHandoff(at:t,remote:true)}
            else {handoff?.remote = true}
            return
        }
        nextPointerCheck = t+0.10
        let point = NSEvent.mouseLocation, frames = NSScreen.screens.map(\.frame)
        let visible = Target.visible() ?? true
        // The user-selected edge is authoritative. Hidden coordinates can drift
        // outside a different edge while a video or text editor hides the cursor.
        if bridgeStatus == .ready, ControlRoute.live == nil, !visible, handoff == nil, hid.ready, t-lastTouch > 0.15,
           (iPadFocused() || crossingEdge.atBoundary(point,frames:frames)) {
            beginHandoff(at:t,remote:true)
        }
        if handoff?.finished(at:t,point:point,frames:frames,visible:ControlRoute.live == nil ? visible:true) == true {
            endHandoff()
        }
    }
    var statusChanged:()->Void = {}
    var previousConflict = 0
    // A diagnostic for this Mac's right edge. Run the stick path with a
    // bounded synthetic deflection. A crossing test alone never clicks or types.
    enum iPadCheck {case crossing,stay,fullscreen,lower,close,switcher}
    private var checkAction=iPadCheck.crossing
    private var testIssued=false
    private var testSwipe:PointerGesture?
    @Published var checkingPad=false
    private var stickTest:(start:Double,remote:Double?,origin:CGPoint)?
    // Voice Control and other accessibility clients can try the same
    // D-pad paths as the controller while watching the iPad display.
    var canTryRemote:Bool {
        page == 3 && live && !blocked && !checkingPad && !dismissing &&
        guardingPages && SharedPointer.buttons(pad) == 0 && !pad.held(0x3c00)
    }
    private func sendFeedScroll(_ wheel:UInt8) {
        guard guardingPages,!cards.active,!dismissing,SharedPointer.buttons(pad)==0 else {return}
        PadBridge.scroll(wheel) { _ in }
    }
    func tryScroll(down:Bool) {
        guard canTryRemote else {return}
        let sequence=commandSequence
        for i in 0..<6 {
            DispatchQueue.main.asyncAfter(deadline:.now()+Double(i)*0.028) { [weak self] in
                guard let self,self.canTryRemote,self.commandSequence==sequence else {return}
                self.sendFeedScroll(FeedScroll.wheel(down:down,ticks:4))
            }
        }
    }
    func tryStickRight() {
        guard canTryRemote,!cards.active else {return}
        deliverPointer(CGPoint(x:100,y:0),Pad(),at:now(),stick:true)
    }
    func tryPlayer() {
        guard canTryRemote,!cards.active else {return}
        remoteScreen(held:false)
    }
    func trySection(back:Bool) {
        guard canTryRemote, !cards.active else {return}
        remoteSelection.mark()
        requestPad(back ? .previous:.tab)
    }
    func tryDirection(_ direction:Physical) {
        guard canTryRemote, [.left,.right,.up,.down].contains(direction) else {return}
        var tap=Pad()
        tap.bits=direction.bit
        let t=now()
        var key:PadShortcut?
        _=remoteSelection.sample(tap,items:true,modifier:viewMask,time:t){key=$0}
        _=remoteSelection.sample(Pad(),items:true,modifier:viewMask,time:t){_ in}
        if let key {requestPad(key)}
    }
    func trySelect() {
        guard canTryRemote else {return}
        guard remoteSelection.active else {flash("Select a D-pad item first");return}
        confirmRemoteItem()
    }
    func backOnPad() {
        // Focus remains active across an entire Files browsing session. It
        // does not mean we are in an overlay or on the Home Screen.
        requestPad(cards.active ? .home:.back)
    }
    var dockedVideo:Bool {
        miniPlayer && padFullscreen == .docked && padConfirmation.key == .play
    }
    private var lowerOnTap:Bool {
        miniPlayer && !cards.active && (dockedVideo || !remoteSelection.active)
    }
    func tapRemoteB() {
        if lowerOnTap {
            performGesture(dockedVideo ? .miniPlayer:.videoDown)
        } else {backOnPad()}
    }
    // YouTube ignores browser Back on channels. Let the user stop on its
    // Home tab. Section order changes with ads, sheets and the mini-player,
    // so never send an automatic Space to a guessed tab (possibly Close).
    func browseVideoSections() {
        guard dockedVideo, !cards.active, !dismissing else {return}
        remoteSelection.mark()
        requestPad(.tab)
    }
    // Start owns its release even when the card timer expires or B cancels.
    // A fresh, settled aim is required for each card. Never loop over the
    // pointer location as iPadOS can leave the switcher without notifying us.
    private func switcherStart(_ p:Pad,at t:Double) -> Bool {
        if cardStart == nil, cards.active, p.held(menuMask), !old.held(menuMask) {
            cardStart=t
            cardStartNext=t+0.55
        }
        guard cardStart != nil else {return false}
        if !p.held(menuMask) {
            let tap=cardStartNext != nil && t-cardStart! < 0.55
            cardStart=nil;cardStartNext=nil
            if tap && cards.active && !dismissing {_=dismissCard(at:t)}
            return true
        }
        if !cards.active || p.held(0x10000|2|256|viewMask) || SharedPointer.buttons(p) != 0 {
            cardStartNext=nil
        }
        if let due=cardStartNext,t>=due,!dismissing,cards.settled(at:t) {
            _=dismissCard(at:t)
            cardStartNext=t+0.7
        }
        return false
    }
    private func confirmRemoteItem() {
        playerAim = .zero
        if cards.active {requestPad(.play)}
        else {requestPad(padConfirmation.key,focusAfter:padConfirmation.focusNext)}
    }
    func trySwitcher() {
        if canTryRemote {requestPad(.switcher)}
        else {testStickCrossing(.switcher)}
    }
    func tryCardSwipe() {
        guard canTryRemote, cards.active else {return}
        _=dismissCard(at:now())
    }
    func returnToMac() {
        guard canTryRemote,stickTest==nil,ControlRoute.live?.pointer==true else {return}
        let screen=CGDisplayBounds(CGMainDisplayID())
        checkAction = .crossing
        testIssued=false;testSwipe=nil;checkingPad=true
        stickTest=(now(),now()-0.2,CGPoint(x:screen.midX,y:screen.midY))
    }
    func testStickCrossing(_ action:iPadCheck = .crossing) {
        guard layer == .desk, live, permissionsOK, !blocked, !testing, autoCross, crossingEdge == .right,
              bridgeStatus == .ready, ControlRoute.live?.pointer == false, stickTest == nil,
              let origin=CGEvent(source:nil)?.location, !left,!right else {flash("Start on the Mac desktop with your controller connected");return}
        checkAction=action;testIssued=false;testSwipe=nil;checkingPad=true
        stickTest=(now(),nil,origin)
        lastAction="Testing right stick…"
        recordStatus()
    }
    private func testMotion(_ raw:Pad) -> Pad {
        guard let test=stickTest else {return raw}
        let t=now()
        let active=layer == .desk && !testing && live && permissionsOK && bridgeStatus == .ready &&
            raw.bits & 0x06efffff == 0 && raw.rt<3000 && raw.lt<3000 && max(abs(raw.rx),abs(raw.ry),abs(raw.lx),abs(raw.ly))<0.22
        let remote=ControlRoute.live?.pointer == true
        if remote && test.remote==nil {stickTest?.remote=t}
        let returned=test.remote != nil && !remote
        if !active || returned || t-test.start>4 || (test.remote == nil && t-test.start>2.5) {
            stickTest=nil;checkingPad=false
            if returned && checkAction != .crossing && testIssued {
                CGWarpMouseCursorPosition(test.origin)
                recordStatus();return raw
            }
            lastAction = !active ? "Stick test interrupted":returned ? "Right stick crossed to iPad and back":remote ? "Crossed to iPad · return manually":"No iPad crossing detected"
            if active && !remote {CGWarpMouseCursorPosition(test.origin)}
            flash(lastAction);recordStatus()
            return raw
        }
        var simulated=raw
        let elapsed=t-(test.remote ?? t)
        let extra=checkAction != .crossing
        if extra && remote && elapsed>0.2 && elapsed<0.47 && !testIssued {
            testIssued=true
            if checkAction == .stay {
                stickTest=nil;checkingPad=false
                lastAction="Pointer on iPad"
                return raw
            }
            if checkAction == .switcher {
                // Leave the pointer on iPad. A fresh, deliberate hover is
                // still required before any card gesture can be sent.
                stickTest=nil;checkingPad=false
                requestPad(.switcher)
                return raw
            }
            if checkAction == .lower {
                testSwipe = .videoDown
                performGesture(.videoDown)
            } else if checkAction == .fullscreen {
                if padFullscreen == .swipe {testSwipe=nextVideoSwipe}
                remoteScreen(held:false)
            }
            else {requestPad(.close)}
        }
        simulated.rx=elapsed < 0.18 ? 0.9:(extra && elapsed<1.4 ? 0:-0.9)
        // The iPad can be taller than the Mac. After a video drag, steer
        // the diagnostic pointer away from the top/bottom corner before
        // crossing back. Real controller input still cancels the test.
        if let testSwipe,!dismissing,nextVideoSwipe != testSwipe,
           elapsed>=0.95,elapsed<1.18 {
            simulated.ry = testSwipe == .videoUp ? -0.62 : 0.62
        }
        return simulated
    }
    var lastTouch = -10.0
    let feel = Feedback()
    @Published var strength = (UserDefaults.standard.object(forKey:"strength") as? Double) ?? 0.95 {
        didSet {UserDefaults.standard.set(strength,forKey:"strength")}
    }
    @Published var texture = !UserDefaults.standard.bool(forKey:"noTexture") {
        didSet {UserDefaults.standard.set(!texture,forKey:"noTexture")}
    }
    @Published var vibrationError = false
    func pulse(_ side:Feedback.Side = .both,click:Bool = true) {
        if !isTestRun && (layer != .steam || obeliskPads) {
            feel.pulse(side,click:click,strength:strength,device:hid.device)
        }
    }
    var lastScroll = -10.0
    static func desktopAxes(_ p:Pad,at t:Double,lastTouch:Double,lastScroll:Double,dead:Double,speed:Double) -> (pointer:CGPoint,scroll:CGPoint) {
        func curve(_ x:Double)->Double {
            let n = max(0,(abs(x)-dead)/(1-dead))
            return (x < 0 ? -1 : 1) * n * (0.22+0.78*n)
        }
        let factor = (p.held(32) ? 4.5 : 21) * speed
        let aiming = p.held(0x100000 | 32) || max(abs(p.rx),abs(p.ry)) > 0.35
        let scrolling = p.held(0x1000000) || max(abs(p.lx),abs(p.ly)) > 0.35
        let pointer = aiming && !p.held(0x200000) && t-lastTouch > 0.1 ? CGPoint(x:curve(p.rx)*factor,y:-curve(p.ry)*factor):.zero
        let scroll = scrolling && !p.held(0x2000000) && t-lastScroll > 0.1 ? CGPoint(x:-curve(p.lx),y:curve(p.ly)):.zero
        return (pointer,scroll)
    }
    var padSteps = 0
    var isTestRun = CommandLine.arguments.contains("--test")
    var previousSnapshot = ""
    var gameDetection = "none"
    func recordStatus() {
        guard !isTestRun else {return}
        let snap = "\(ProcessInfo.processInfo.processIdentifier) | \(status) | AX=\(access) HID=\(listen) open=\(hid.opened) active=\(hid.ready) | Game=\(gameDetection) Switches=\(hardwareSwitches) VirtualXbox=\(gameOutput.ready) Exclusive=\(hid.exclusive) SteamShared=\(steamDesktop.shared) | ABXY=\(String(gameButtons & 15,radix:16)) GameInput=\(gameButtons.nonzeroBitCount)b/\(gameAxesSeen.nonzeroBitCount)a/\(gameTouchSeen.nonzeroBitCount)p PadFeedback=\(gamePadTicks)+\(gamePadClicks)/\(gameHapticDeliveries) | Bridge=\(bridgeStatus) Stick=\(PadBridge.stickReports) Pad=\(PadBridge.padReports) Scroll=\(sentWheelTicks) Steam=\(missionCount+homeCount) | \(lastAction)"
        guard snap != previousSnapshot else {return}
        previousSnapshot = snap
        UserDefaults.standard.set(snap,forKey:"runningState")
        statusChanged()
    }
    @Published var sample = Pad()
    var sampleTime = 0.0
    var dwellStart = [Double?](repeating:nil,count:2)
    @Published var progress = [0.0,0.0]
    func clearDwell() {
        dwellStart = [nil,nil]
        if progress != [0,0] {progress = [0,0]}
    }
    func dwellTick(_ t:Double) {
        guard layer == .board && dwell && usingPads else {return}
        for index in 0...1 {
            guard let start = dwellStart[index] else {continue}
            let target = index == 0 ? leftSpot:rightSpot
            let key = grid[target.row][target.col]
            if !pad.held(index == 0 ? 0x2000000:0x200000) || key == "Return" || key == "Done" {
                dwellStart[index] = nil;progress[index] = 0;continue
            }
            let part = floor((t-start)/dwellTime*24)/24
            if part >= 1 {
                dwellStart[index] = nil; progress[index] = 0
                select(key,side:index == 0 ? .left:.right)
            } else if progress[index] != part {progress[index] = part}
        }
    }
    func setTesting(_ enabled:Bool) {
        reset();testing = enabled;sample = Pad();blocked = true
        if enabled {litButtons = 0}
    }
    @Published var page = 0 {
        didSet {if page != 7 && testing {setTesting(false)}}
    }
    @Published var theme = KeyTheme(rawValue:UserDefaults.standard.string(forKey:"theme") ?? "") ?? .console {
        didSet {UserDefaults.standard.set(theme.rawValue,forKey:"theme")}
    }
    @Published var compact = UserDefaults.standard.bool(forKey:"compact") {
        didSet {UserDefaults.standard.set(compact,forKey:"compact")}
    }
    var permissionsOK:Bool {access && listen && hid.opened}
    var guideFocused = {false}
    var closeGuide:()->Void = {}
    @Published var layer = Layer.desk
    @Published var row = 1; @Published var col = 4
    @Published var shift = false; @Published var symbols = false
    @Published var status = "Looking for controller…"
    @Published var access = false; @Published var listen = false
    @Published var live = false
    @Published var speed = UserDefaults.standard.double(forKey:"speed") == 0 ? Orbit.defaultStickSpeed : UserDefaults.standard.double(forKey:"speed") {
        didSet { UserDefaults.standard.set(speed,forKey:"speed") }
    }
    @Published var auto = (UserDefaults.standard.object(forKey:"auto") as? Bool) ?? true {
        didSet { if !isTestRun {UserDefaults.standard.set(auto,forKey:"auto")};textClicks.cancel() }
    }

    @Published var homeCount = 0
    @Published var feedback = ""
    var flash: (String)->Void = {_ in}
    var lastHome = -1.0
    var voiceStart:Double?
    lazy var routeRemote:()->Bool = { [weak self] in
        guard let self, Target.visible() == false else {return false}
        return self.crossingEdge.atBoundary(NSEvent.mouseLocation,frames:NSScreen.screens.map(\.frame))
    }
    var mission = Mac.mission
    var media = Mac.focusedPlay
    var enterKey:()->Void = {Mac.key(36)}
    var inputField:()->AXUIElement? = TextFieldProbe.focusedEditor
    static let sites=[("YouTube","youtube.com"),("Facebook","facebook.com"),
                      ("Instagram","instagram.com"),("GitHub","github.com")]
    @Published var addressBrowser:pid_t? {didSet {siteIndex=nil}}
    @Published var siteIndex:Int?
    func openSite(_ index:Int) {
        guard layer == .board,Self.sites.indices.contains(index),let pid=addressBrowser,
              let browser=NSWorkspace.shared.frontmostApplication,browser.processIdentifier==pid,
              Mac.browsers.contains(browser.bundleIdentifier?.lowercased() ?? ""),
              let app=browser.bundleURL,let url=URL(string:"https://"+Self.sites[index].1),
              !isTestRun,!iPadTarget else {return}
        typedIn=nil
        change(returnLayer)
        NSWorkspace.shared.open([url],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration(),completionHandler:nil)
    }
    private func submitKeyboard() {
        typedIn=nil
        if let pid=addressBrowser {
            guard isTestRun || NSWorkspace.shared.frontmostApplication?.processIdentifier==pid else {
                change(returnLayer);return
            }
            enterKey()
            change(returnLayer)
        } else {enterKey()}
    }
    private var typedIn:AXUIElement?
    func editorClicked() {typedIn=nil}
    private func didType() {
        if typedIn==nil {typedIn=inputField()}
    }
    private func submitTypedField() -> Bool {
        guard let old=typedIn else {return false}
        typedIn=nil
        guard let current=inputField(),CFEqual(old,current) else {return false}
        enterKey()
        return true
    }
    @Published var caps = false
    var fullScreen = Mac.fullScreen
    var viewDown:Double?
    var iPadSelectDown:Double?
    private var ipadBDown:Double?
    private var nextBSection:Double?
    @Published var miniPlayer = !UserDefaults.standard.bool(forKey:"ipadBBack") {
        didSet {ipadBDown=nil;if !isTestRun {UserDefaults.standard.set(!miniPlayer,forKey:"ipadBBack")}}
    }
    var precisionDown:Double?
    var mouseButton:(Bool,Int)->Void = {down,clicks in
        Mac.mouse(down ? .leftMouseDown:.leftMouseUp,clicks:clicks)
    }
    var dictate = Mac.dictation
    var endDictation:()->Void = {Mac.key(53)}
    var dictationTarget:()->pid_t? = {NSWorkspace.shared.frontmostApplication?.processIdentifier}
    private var dictationSession:(pid:pid_t,started:Double)?
    @discardableResult func stopDictation() -> Bool {
        guard let session = dictationSession else {return false}
        dictationSession = nil
        guard dictationTarget() == session.pid, now()-session.started < 30 else {return false}
        endDictation()
        flash("Stop dictation")
        pulse(.both)
        return true
    }
    var iPadFocused = { ControlRoute.live?.keyboard == true }
    var sendToPad:((PadShortcut)->Bool)?
    var historyKey:(CGKeyCode,CGEventFlags)->Void = {Mac.key($0,$1)}
    private var backTarget:Bool?
    @Published var remoteFocus = false
    @Published var bridgeStatus:PadResult = .noService
    private var nextBridgeCheck = 0.0
    var iPadTarget:Bool {
        if !isTestRun, let route = ControlRoute.live {return route.pointer}
        return layer == .ipad || handoff?.remote == true || routeRemote()
    }
    private var commandSequence:UInt64=0
    func requestPad(_ action:PadShortcut,focusAfter:Bool = false) {
        commandSequence &+= 1
        let sequence=commandSequence
        if cards.active && [.up,.down,.left,.right,.previous,.tab].contains(action) {
            cards.clearAim()
        } else {cards.cancel()}
        if isTestRun {
            if access {_ = sendToPad?(action)}
            return
        }
        guard access else {return}
        lastAction = "Checking iPad focus…"
        recordStatus()
        PadBridge.run(action) { [weak self] result in
            guard let self else {return}
            if result == .sent {
                self.bridgeStatus = .ready
                if focusAfter {
                    // Optional for apps which open a group without focusing
                    // a child. Never click or press Return a second time.
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.42) { [weak self] in
                        guard let self, self.commandSequence==sequence, self.padConfirmation.focusNext,
                              self.remoteSelection.active, self.guardingPages,
                              self.live, !self.blocked, !self.dismissing, !self.cards.active,
                              ControlRoute.live?.keyboard==true else {return}
                        self.requestPad(.tab)
                    }
                }
                switch action {
                case .home,.alternate,.close:
                    self.homePages.home();self.nextVideoSwipe = .videoUp;self.playerAim = .zero
                case .left,.right,.up,.down,.tab,.previous:break
                default: self.homePages.inApp()
                }
                switch action {
                case .left,.right,.up,.down:self.lastAction = "iPad · Move selection"
                case .tab,.previous:self.lastAction = "iPad · Change section"
                case .escape:self.lastAction = "iPad · Escape"
                case .openItem,.openDown:self.lastAction = "iPad · Open selection"
                case .enter:self.lastAction = "iPad · Return"
                case .controlCenter:self.lastAction = "iPad · Control Center · adjust the volume slider"
                case .dictation:self.lastAction = "Dictation shortcut sent · select a text field on iPad"
                case .videoFull: self.lastAction = "iPad  ·  Player fullscreen key sent"
                case .windowFull: self.lastAction = "iPad  ·  Window fullscreen key sent"
                case .backspace: self.lastAction = "iPad  ·  Backspace sent"
                case .close: self.lastAction = "iPad  ·  Close window sent"
                case .switcher:
                    guard self.iPadTarget,self.commandSequence==sequence else {return}
                    self.remoteSelection.reset()
                    self.playerAim = .zero;self.cards.arm(at:now())
                    self.lastAction = self.protectPages ? "Aim at a card · Steam or Start to dismiss · B to leave":"Enable matched iPad movement to dismiss cards"
                    self.flash(self.lastAction)
                case .home: self.lastAction = "iPad  ·  Globe-H sent"
                case .alternate: self.lastAction = "iPad  ·  ⌘H sent"
                case .play: self.lastAction = "iPad  ·  Space sent"
                case .back: self.lastAction = "iPad  ·  Back sent"
                case .forward: self.lastAction = "iPad  ·  Forward sent"
                }
                self.pulse(.right)
            } else {
                if result == .noDriver || result == .noService {self.bridgeStatus = result}
                self.lastAction = result.label
                self.pulse(.left,click:false)
                self.flash(result.label)
            }
            self.recordStatus()
        }
    }
    func homeButton() {
        guard now()-lastHome > 0.48 else {return}
        lastHome = now()
        let remote = iPadTarget
        if layer == .board || layer == .hub {change(returnLayer)}
        if remote {
            homeCount += 1
            if swipeInstead {assistSwipe()}
            else {requestPad(alternateHome ? .alternate:.home)}
        } else {
            pulse()
            missionCount += 1
            lastAction = "Mac  ·  Mission Control"
            mission()
            recordStatus()
        }
    }
    func voiceButton() {
        if iPadTarget {return}
        if stopDictation() {return}
        if layer == .board || layer == .hub { change(.desk) }
        if let pid = dictationTarget() {dictationSession = (pid,now())}
        dictate()
        pulse(.both)
    }
    var show: ()->Void = {}
    let hid = Receiver()
    var pad = Pad(), old = Pad()
    var left = false, right = false, count = 0
    var lastClick = 0.0, lastPoint = CGPoint.zero
    var heartbeat = -5.0, check = -1.0, chord = 0.0, next = 0.0
    var keyboardSelection = false
    var direction = 0, blocked = false
    var sendArrow: (CGKeyCode)->Void = { Mac.key($0) }
    func arrow(_ d:Int) {
        if let key = [1024:125,2048:124,4096:123,8192:126][d] {sendArrow(CGKeyCode(key))}
    }
    func axisDirection(_ x:Double,_ y:Double,previous:Int) -> Int {
        let a = abs(x), b = abs(y)
        guard max(a,b) > (previous == 0 ? 0.54:0.37) else {return 0}
        let horizontal = (previous == 2048 || previous == 4096)
        if a > b || (horizontal && a > b*0.84) {
            if !horizontal && previous != 0 && b > a*0.84 {return y>0 ? 8192:1024}
            return x>0 ? 2048:4096
        }
        return y>0 ? 8192:1024
    }
    var heldKeys = Set<CGKeyCode>()
    var returnLayer = Layer.desk
    struct KeySpot:Equatable {
        var row:Int, col:Int
    }
    @Published var leftSpot = KeySpot(row:2,col:3)
    @Published var rightSpot = KeySpot(row:2,col:6)
    @Published var usingPads = !UserDefaults.standard.bool(forKey:"dpadOnly")
    @Published var dpadOnly = UserDefaults.standard.bool(forKey:"dpadOnly") {
        didSet {UserDefaults.standard.set(dpadOnly,forKey:"dpadOnly");usingPads = !dpadOnly;clearDwell();cancelPadReturn()}
    }
    static let returnDelay = 0.4
    @Published private(set) var returnProgress = 0.0
    private var returnStarts = [Double?](repeating:nil,count:2)
    private var lastReturnSample = -1.0
    func cancelPadReturn() {
        returnStarts[0] = nil
        returnStarts[1] = nil
        if returnProgress != 0 {returnProgress = 0}
    }
    @Published var padSpeed = UserDefaults.standard.double(forKey:"padSpeed") == 0 ? Orbit.defaultPadSpeed : UserDefaults.standard.double(forKey:"padSpeed") {
        didSet {UserDefaults.standard.set(padSpeed,forKey:"padSpeed");speedPending = true}
    }
    @Published var fullPads = UserDefaults.standard.bool(forKey:"fullPads") {
        didSet {UserDefaults.standard.set(fullPads,forKey:"fullPads")}
    }
    @Published var gestures=UserDefaults.standard.bool(forKey:"twoPadGestures") {
        didSet {
            padGesture=PadGesture()
            if !isTestRun {UserDefaults.standard.set(gestures,forKey:"twoPadGestures")}
        }
    }
    private var padGesture=PadGesture()
    var motion = SurfaceMotion()
    var typeText: (String)->Void = {Mac.key(0,text:$0)}
    func spot(_ x:Double,_ y:Double,left:Bool,previous:KeySpot,continuing:Bool) -> KeySpot {
        // Each thumb covers six columns, including a two-column overlap.
        let fraction = max(0,min(1,(x+1)/2))
        let u = fullPads ? fraction : (left ? 0 : 0.4) + min(0.99999,max(0.00001,fraction))*0.6
        let v = max(0,min(5,(1-y)*2.5))
        if continuing {
            let w = widths(previous.row)
            let from = w.prefix(previous.col).reduce(0,+)
            if v >= Double(previous.row)-0.065 && v < Double(previous.row+1)+0.065 &&
                u*10 >= from-0.065 && u*10 < from+w[previous.col]+0.065 {return previous}
        }
        let i = min(4,Int(v))
        return KeySpot(row:i,col:column(i,u))
    }
    func keyboardPads(_ p:Pad,_ before:Pad,at t:Double = now()) -> Bool {
        let l = 0x2000000, r = 0x200000
        let lc = p.held(0x4000000) && !before.held(0x4000000)
        let rc = p.held(0x400000) && !before.held(0x400000)
        guard !dpadOnly else {return false}
        if !usingPads {
            // Only a new, continuous touch can bring the pointers back. A thumb
            // parked on one pad must not count toward a hold on the other.
            guard direction == 0, !p.held(0x000fffff), p.lt < 5000, p.rt < 5000 else {
                cancelPadReturn()
                return false
            }
            if t-lastReturnSample > 0.09 {cancelPadReturn()}
            lastReturnSample = t
            for i in 0...1 {
                let mask = i == 0 ? l:r
                if !p.held(mask) {returnStarts[i] = nil}
                else if !before.held(mask) {returnStarts[i] = t}
            }
            guard let first = returnStarts.compactMap({$0}).min() else {
                cancelPadReturn()
                return false
            }
            let fraction = (t-first)/Self.returnDelay
            if fraction < 1 {
                let step = floor(fraction*20)/20
                if step != returnProgress {returnProgress = step}
                return false
            }
            let isLeft = returnStarts[0] == first
            cancelPadReturn()
            clearDwell()
            usingPads = true
            if p.held(l) {leftSpot = spot(p.leftX,p.scroll,left:true,previous:leftSpot,continuing:false)}
            if p.held(r) {rightSpot = spot(p.px,p.py,left:false,previous:rightSpot,continuing:false)}
            let chosen = isLeft ? leftSpot:rightSpot
            row = chosen.row; col = chosen.col
            if texture {pulse(isLeft ? .left:.right,click:false)}
            return true
        }
        for isLeft in [true,false] {
            let mask = isLeft ? l:r
            let click = isLeft ? lc:rc
            let index = isLeft ? 0:1
            if !p.held(mask) || click {
                dwellStart[index] = nil
                if progress[index] != 0 {progress[index] = 0}
            }
            var target = isLeft ? leftSpot:rightSpot
            if p.held(mask) && !(click && before.held(mask)) {
                let new = spot(isLeft ? p.leftX:p.px,isLeft ? p.scroll:p.py,left:isLeft,previous:target,continuing:before.held(mask))
                if new != target || !before.held(mask) {
                    if dwell && !click && !p.held(isLeft ? 0x4000000:0x400000) {
                        dwellStart[index] = now();progress[index] = 0
                    }
                    if texture && !click {pulse(isLeft ? .left:.right,click:false)}
                    if deleting?.mask == (isLeft ? 0x4000000:0x400000) {deleting=nil}
                    target = new
                    if isLeft {leftSpot = target} else {rightSpot = target}
                    row = target.row; col = target.col
                    if !usingPads {usingPads = true}
                }
            }
            if click && (p.held(mask) || before.held(mask)) {
                usingPads = true;row = target.row;col = target.col
                select(grid[target.row][target.col],side:isLeft ? .left:.right,heldBy:isLeft ? 0x4000000:0x400000)
                if layer != .board {return true}
            }
        }
        return lc || rc
    }
    var grid:[[String]] {
        if layer == .hub { return shortcuts }
        return keyboardGrid
    }
    var keyboardGrid:[[String]] {
        var rows = symbols ? marks : letters
        if layout == .code {rows[0] = symbols ? letters[0] : "()[]{}=;:+"
            if symbols {rows[3] = "!@#$%^&*()"}
        }
        return rows.map { ($0).map{(shift != caps) ? String($0).uppercased() : String($0)} } +
          [[symbols ? "ABC" : "#+=",shift ? "⇧ ON" : "⇧","Space","⌫","Return","Done"]]
    }
    func widths(_ i:Int) -> [Double] {
        layer == .hub ? [1,1,1,1] : Self.keyboardWidths(i)
    }
    static func keyboardWidths(_ i:Int) -> [Double] {
        i == 4 ? [1.3,1.2,4,1,1.2,1.3] : Array(repeating:1,count:10)
    }
    func start() {
        steamDesktop.onConflict = { [weak self] in self?.flash("Steam desktop input is still shared") }
        focusNav.onInvalidate = { [weak self] in self?.clearFocus() }
        focusNav.onNativeConfirm = { [weak self] in self?.enterKey() }
        focusNav.onEditorActivated = { [weak self] in self?.textClicks.clicked(at:$0,source:.controller) }
        if isTestRun {inputField={nil};bindings=Bindings();macDpad = .items;padFullscreen = .swipe}
        feel.report = { [weak self] result in
            if let self, self.vibrationError != (result != 0) {self.vibrationError = result != 0}
        }
        if !isTestRun {hid.receive = { [weak self] p in self?.input(p) }}
        hid.disconnected = { [weak self] in
            self?.switchChord=ControllerSwitchChord()
            self?.switchButtons=0
            self?.reset()
        }
        hid.readMotion = shakeEnabled
        hid.start()
        tick()
        let timer = Timer(timeInterval:1/90,repeats:true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer,forMode:.common)
    }
    func reset() {
        swallowingSteam=false
        gameSwitchBuffer=GameSwitchBuffer()
        shortcutOverlay.hide();chords=ControllerChords();grips=GripBuffer()
        if finding {finding=false}
        typedIn=nil
        stickTest=nil;checkingPad=false
        if layer == .ipad {stopNativeSpeed()}
        endHandoff()
        cancelPadReturn()
        feel.reset();stopStart = nil;clearDwell();release(); voiceStart = nil; motion = SurfaceMotion()
        pad = Pad(); old = Pad(); direction = 0; chord = 0; blocked = false
    }
    // A physical press owns the repeat. Dwell selection always deletes once.
    var deleteKey:()->Void = {Mac.key(51)}
    var deleteTarget:()->pid_t? = {NSWorkspace.shared.frontmostApplication?.processIdentifier}
    private var deleting:(mask:Int,start:Double,due:Double,pid:pid_t)?
    static func deleteInterval(held:Double,rate:Double)->Double {
        let ramp = min(1,max(0,(held-0.55)/2.6))
        return 1/min(32,(1+2.35*ramp)*min(1.6,max(0.4,rate))/0.105)
    }
    func startDelete(_ mask:Int,at t:Double = now()) {
        deleting = nil
        if mask != 0, layer == .board || layer == .desk, let pid = deleteTarget() {
            deleting = (mask,t,t+0.37,pid)
        }
        deleteKey()
    }
    func repeatDelete(at t:Double) {
        guard let hold = deleting else {return}
        guard layer == .board || layer == .desk, !blocked, !iPadTarget, pad.held(hold.mask) else {deleting=nil;return}
        guard t >= hold.due else {return}
        guard deleteTarget() == hold.pid else {deleting=nil;return}
        // Never burst through queued deletes after a slow frame.
        deleting?.due = t + Self.deleteInterval(held:t-hold.start,rate:repeatRate)
        deleteKey()
    }
    private func resetLogicalButtons() {
        release()
        pad=Pad();old=Pad();direction=0
        stopStart=nil;voiceStart=nil;suppressA=false
    }
    func release() {
        wheelFilter=DesktopWheel()
        gameOutput.neutral()
        mappedKeys.removeAll()
        if gameMic {gameMic=false}
        gameRemainder = .zero
        padGesture=PadGesture()
        textClicks.cancel()
        cancelShake();cards.cancel();clearFocus();remoteSelection.reset();feedScroll=FeedScroll()
        steamDown=nil;steamHeld=false;pendingHome=false
        deleting = nil
        ipadBDown=nil;iPadSelectDown=nil;viewDown = nil; precisionDown = nil; backTarget = nil
        nextBSection=nil;cardStart=nil;cardStartNext=nil
        if left { mouseButton(false,count) }
        if right && !isTestRun { Mac.mouse(.rightMouseUp,.right,clicks:1) }
        left = false; right = false
        keys([])
    }
    func keys(_ wanted:Set<CGKeyCode>) {
        if isTestRun {heldKeys = wanted;return}
        for code in heldKeys.symmetricDifference(wanted) {
            let e = CGEvent(keyboardEventSource:nil,virtualKey:code,keyDown:wanted.contains(code))
            if code == 56 || code == 59 {e?.type = .flagsChanged}
            var flags:CGEventFlags = []
            if wanted.contains(56) {flags.insert(.maskShift)}
            if wanted.contains(59) {flags.insert(.maskControl)}
            e?.flags = flags; e?.post(tap:.cghidEventTap)
        }
        heldKeys = wanted
    }
    func change(_ to:Layer) {
        if (to == .play || to == .steam) && layer != .play && layer != .steam {
            gameSession += 1
            gameButtons=0;gameAxesSeen=0;gameTouchSeen=0
            gamePadTicks=0;gamePadClicks=0;gameHapticDeliveries=0
        }
        if to == .play || to == .steam || layer == .play || layer == .steam {
            gameSwitchBuffer=GameSwitchBuffer()
            waitingForLift=false;lastProfile=nil
            pad=Pad();old=Pad()
            chords=ControllerChords();chord=0;grips=GripBuffer();pendingHome=false
            shortcutOverlay.hide()
        }
        addressBrowser=nil
        stickTest=nil;checkingPad=false
        if layer == .ipad {stopNativeSpeed()}
        endHandoff()
        cancelPadReturn()
        if to != .desk || layer != .board {typedIn=nil}
        if to == .desk || to == .play {returnLayer = to}
        else if layer == .desk || layer == .play {returnLayer = layer}
        feel.reset();stopStart = nil;clearDwell();voiceStart = nil; release(); keyboardSelection = false; direction = 0; blocked = true
        motion = SurfaceMotion()
        usingPads = !dpadOnly
        leftSpot = KeySpot(row:2,col:3);rightSpot = KeySpot(row:2,col:6)
        caps = false; shift = false; symbols = false
        row = to == .board ? 2 : 0; col = to == .board ? 3 : 0
        manualPads=false
        gameMenu=false
        if to != .play && to != .steam {switchedByUser=false}
        layer = to
        if to != .play {gameOutput.stop()}
        if to == .steam || to == .ipad {
            // A HID callback must finish before we close its stream.
            if !switchChord.releasing {syncGrab(now())}
            hid.ready = false; heartbeat = -5
        }
        if to == .ipad {hid.nativeMouse();speedPending = true}
        check = -1
        show()
        if to != .board && to != .hub && live && permissionsOK { flash(to == .ipad ? "iPad  •  Native pointer" : sessionLabel) }
    }
    func holdCenter(_ t:Double)->Bool {
        if let start = voiceStart, t-start >= 0.48 && pad.held(0x10) {
            change(layer == .hub ? returnLayer : .hub)
            return true
        }
        return false
    }
    func tick() {
        let t = now()
        syncGrab(t)
        syncGameOutput()
        if !isTestRun && ControlRoute.live?.pointer != true {cards.cancel();remoteSelection.reset();playerAim = .zero}
        if wheelPaused {
            if !guardingPages || t-hid.last > 0.075 {resetSwipe()}
            else if !dismissing,let raw = pageSwipe.take(), let packet = guardWidgets ? homePages.filter(raw):raw {
                PadBridge.scroll(packet,finger:pageSwipe.finger) { [weak self] sent in
                    guard let self else {return}
                    if sent {
                        self.sentWheelTicks += 1
                        if now()-self.lastWheelSnapshot > 0.5 {self.lastWheelSnapshot=now();self.recordStatus()}
                    }
                }
            }
        }
        if t-hid.last > 0.12 {ipadBDown=nil;cardStartNext=nil;steamDown=nil;pendingHome=false;grips=GripBuffer()}
        if t-check > 0.6 {
            check = t
            if !isTestRun && t >= nextBridgeCheck {
                nextBridgeCheck = t+(bridgeStatus == .ready ? 8:2)
                PadBridge.run(nil) { [weak self] result in
                    guard let self else {return}
                    if self.bridgeStatus != result {self.bridgeStatus = result; self.recordStatus()}
                }
            }
            let focused = iPadFocused()
            if focused != remoteFocus {remoteFocus = focused}
            let a = AXIsProcessTrusted(), l = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent).rawValue == 0
            if l {hid.retryOpen()}
            if access != a {
                access = a
                if !a {reset();hid.ready = false;heartbeat = -5}
            }
            if listen != l { listen = l }
            let fresh = t-hid.last < 0.6
            if live != fresh { live = fresh }
            if let percent=batteryAlert.warning(hid.battery), !isTestRun {
                flash("Controller battery  ·  \(percent)% remaining")
                pulse(.left)
                DispatchQueue.main.asyncAfter(deadline:.now()+0.17) { [weak self] in self?.pulse(.right) }
            }
            let bat = hid.battery.map{"  ·  \($0)%"} ?? ""
            let s:String
            if !listen && !access {s = "Setup needed  ·  Both permissions are off"}
            else if !listen {s = "Setup needed  ·  Allow Input Monitoring"}
            else if !hid.opened {s = "Input unavailable  ·  Reopen the app"}
            else if !access {s = "Setup needed  ·  Allow Accessibility"}
            else if hid.device == nil {s = "Waiting for Steam Controller"}
            else if !fresh {s = "Connected  ·  Waiting for live input"}
            else if testing {s = "Input test · Desktop paused"}
            else if layer == .ipad {s = wheelPaused ? "iPad  ·  Matched motion":"iPad  ·  Native pointer"}
            else if layer == .steam {s = hid.exclusive ? "Release the six buttons":sessionLabel}
            else if sharingForLaunch && layer == .desk {s = "Desktop · Waiting for game capture"}
            else if steamDesktop.shared || (grabAttempted && !hid.exclusive) {s = sessionLabel+" · Shared input"}
            else if let handoff {s = handoff.remote ? "iPad  ·  Universal Control":"Universal Control  ·  Swipe across"}
            else if !hid.ready {s = "Controller setup in progress"}
            else if t-hid.lastNative < 0.4 {s = "Native mouse active  ·  Retrying"}
            else {s = "Steam Controller  ·  " + sessionLabel + bat}
            if status != s {status = s}
            let active = permissionsOK && fresh && hid.ready && (handoff != nil || t-hid.lastNative >= 0.4)
            if controllerMode != active {controllerMode = active}
            recordStatus()
        }
        guard permissionsOK, hid.device != nil else {
            if handoff != nil || left || right || !heldKeys.isEmpty {reset()}
            if layer == .ipad {stopNativeSpeed()}
            return
        }
        if clearTarget != nil {
            if t>=clearDeadline || t-hid.last>0.2 || iPadTarget {cancelShake();blocked=true}
            return
        }
        checkHandoff(t)
        updateNativeSpeed(t)
        let conflict = hid.conflicts != previousConflict && t-heartbeat > 0.4
        if handoff == nil && layer != .steam && layer != .ipad && (t-heartbeat > 2 || conflict || (!hid.ready && t-heartbeat > 0.6)) {
            previousConflict = hid.conflicts
            hid.heartbeat(); heartbeat = t
        }
        if t-hid.last > 0.055 {
            if t-hid.last > 0.09 {deleting=nil}
            if t-hid.last > 0.09 && returnProgress != 0 {cancelPadReturn()}
            if dwellStart[0] != nil || dwellStart[1] != nil {clearDwell()}
            motion = SurfaceMotion()
            if t-hid.last <= 0.2 {return}
        }
        if t-hid.last > 0.2 || (!hid.ready && layer != .steam && layer != .ipad) {
            if gameOutput.active || stopStart != nil || voiceStart != nil || left || right || !heldKeys.isEmpty || chord != 0 || direction != 0 {reset()}
            return
        }
        if testing {
            if !guideFocused() {setTesting(false)}
            return
        }
        if holdCenter(t) {return}
        if !blocked && chord == 0 && (wheelPaused || handoff != nil) {remoteStick(t)}
        guard !blocked, chord == 0, handoff == nil else {return}
        if layer == .steam {
            if obeliskPads {aimTick()}
            return
        }
        stopTick(t)
        if blocked {return}
        dwellTick(t)
        repeatDelete(at:t)
        if direction != 0 && t >= next {
            let section=layer == .desk && macDpad == .items && (direction==4096 || direction==2048)
            navigate(direction,section:section)
            next = t + (section ? 0.25:layer == .desk && macDpad == .items ? max(0.125,0.17/repeatRate):0.105/repeatRate)
        }
        if layer == .board {
            if !iPadTarget {scrollStick(at:t)}
            return
        }
        guard layer == .desk || layer == .play else {return}
        if layer == .play {
            if !gameOutput.active {aimTick()}
        } else {
            let axes = Self.desktopAxes(pad,at:t,lastTouch:lastTouch,lastScroll:lastScroll,dead:dead,speed:speed)
            let crosses = axes.pointer != .zero && autoCross && !isTestRun && !left && !right &&
                bridgeStatus == .ready && crossingEdge.reaches(NSEvent.mouseLocation,delta:axes.pointer,frames:NSScreen.screens.map(\.frame))
            move(axes.pointer.x,axes.pointer.y)
            if crosses {beginHandoff(at:t,remote:false);return}
            scrollStick(at:t,axes:axes.scroll)
        }
    }
    private func aimTick() {
        guard pad.rx != 0 || pad.ry != 0 else {gameRemainder = .zero;return}
        func curve(_ x:Double)->Double {x * (0.22+0.78*abs(x))}
        // Accumulate subpixel movement while aiming, discard it on release.
        let dx=curve(pad.rx)*speed*21 + gameRemainder.x
        let dy = -curve(pad.ry)*speed*21 + gameRemainder.y
        gameRemainder=CGPoint(x:dx-dx.rounded(),y:dy-dy.rounded())
        if dx.rounded() != 0 || dy.rounded() != 0 {move(dx.rounded(),dy.rounded())}
    }
    var sendScroll:(Double,Double)->Void = {Mac.wheel($0,horizontal:$1)}
    func scrollStick(at t:Double,axes:CGPoint?=nil) {
        // Keyboard history is a D-pad action. Never synthesize a key from a scroll axis.
        let v=axes ?? Self.desktopAxes(pad,at:t,lastTouch:lastTouch,lastScroll:lastScroll,dead:dead,speed:speed).scroll
        guard v != .zero else {return}
        let amount=18*scrollSpeed*(reverseScroll ? -1:1)
        let horizontal=abs(v.x)<abs(v.y)*0.35 ? 0:v.x
        sendScroll(v.y*amount,horizontal*amount)
    }
    func move(_ x:Double,_ y:Double) {
        if x != 0 || y != 0 {precisionDown = nil}
        if x != 0 || y != 0 { clearFocus(); Mac.mouse(left ? .leftMouseDragged : right ? .rightMouseDragged : .mouseMoved,right && !left ? .right : .left,dx:x,dy:y,desktop:layer == .desk) }
    }
    @Published var shakeEnabled = (UserDefaults.standard.object(forKey:"disableShake") as? Bool) == false {
        didSet {hid.readMotion = shakeEnabled;UserDefaults.standard.set(!shakeEnabled,forKey:"disableShake");cancelShake()}
    }
    var shake=ShakeDetector()
    var clearTarget:ClearTarget?
    var clearDeadline=0.0
    func cancelShake() {
        shake=ShakeDetector()
        if clearTarget != nil {clearTarget=nil;flash("Cancelled")}
    }
    func handleShake(_ raw:Pad) -> Bool {
        guard !isTestRun, shakeEnabled, !testing, permissionsOK, !blocked,
              layer == .desk || layer == .board, handoff == nil, !left, !right,
              !pad.held(0x10000), chord == 0 else {cancelShake();return false}
        let t=now()
        if let target=clearTarget {
            let confirm=raw.held(1) && !pad.held(1)
            let cancel=raw.held(2 | 256 | 0x10000) || t>=clearDeadline || iPadTarget
            if confirm || cancel {
                clearTarget=nil;blocked=true;shake=ShakeDetector()
                flash(cancel ? "Cancelled" : target.erase() ? "Text cleared" : "Text field changed or unavailable")
            }
            pad=raw
            return true
        }
        guard shake.sample(raw.acceleration,at:t), !iPadTarget else {return false}
        guard let target=ClearTarget.focused() else {flash("Focus an editable Mac text field first");return false}
        release();clearDwell();direction=0
        clearTarget=target;clearDeadline=t+6
        pulse(.both);flash("Clear all text?     A   Clear     B   Cancel")
        pad=raw
        return true
    }
    func input(_ physical:Pad) {
        if page==7 && !testing && !isTestRun && now()-sampleTime >= 0.05 {
            sample=physical;sampleTime=now()
        }
        // Read the six physical switches before remapping, capture, help
        // or a pending layer change can consume a part of the combination.
        if access && !testing {
            let switches=physical.bits & ControllerSwitchChord.buttons
            if switchButtons != switches {switchButtons=switches}
            switch switchChord.sample(physical) {
            case .toggle:
                hardwareSwitches += 1
                swallowingSteam=false
                toggleControllerMode()
                lastPhysical=physical
                return
            case .consume:
                lastPhysical=physical
                blocked=physical.held(0x0ccfffff) || physical.lt>=4000 || physical.rt>=4000
                return
            case .pass:break
            }
        }
        if swallowingSteam {
            if !physical.held(Physical.steam.bit) {swallowingSteam=false;lastPhysical=physical;pad=Pad();old=Pad()}
            return
        }
        if !testing && access && (layer == .play || layer == .steam) &&
            physical.held(Physical.steam.bit) && !lastPhysical.held(Physical.steam.bit) {
            swallowingSteam=true
            leaveGame(sendEscape:true)
            return
        }
        let desktop=layer == .desk || layer == .ipad
        if testing || !access || clearTarget != nil {
            if chords.active {shortcutOverlay.hide();chords=ControllerChords();chord=0}
            grips=GripBuffer()
            processInput(physical)
            return
        }
        let t=shortcutTime()
        if !physical.held(65536) {volumeOnPad=nil;seekOnPad=nil;blockSeek=false}
        else if cards.active || steamHeld && steamDown != nil {blockSeek=true}
        let active=chords.active
        if !active && physical.bits & 0x4040 == 0x4040 {captureOnPad=iPadTarget}
        let event=chords.sample(physical,at:t,game:layer == .steam || layer == .play,
            recording:capture.isRecording || capture.recordingPending,desktop:desktop)
        if active || chords.active || event != nil {
            if !active {
                gameSwitchBuffer=GameSwitchBuffer()
                grips=GripBuffer();cancelPadReturn();clearDwell();resetLogicalButtons()
                motion=SurfaceMotion()
            }
            chord=chords.active ? 1:0
            if let event {
                if case .seek(let forward)=event {
                    if seekOnPad==nil {seekOnPad=iPadTarget}
                    guard !blockSeek,seekOnPad==iPadTarget,desktop else {return}
                    if seekOnPad==true {requestPad(forward ? .right:.left)}
                    else {command(event)}
                } else if case .volume=event {
                    if volumeOnPad==nil {
                        volumeOnPad=desktop && iPadTarget && physical.held(0x200000)
                        if volumeOnPad==true {
                            remoteSelection.reset()
                            requestPad(.controlCenter)
                        }
                    }
                    if volumeOnPad != true {command(event)}
                } else {command(event)}
            }
            if !chords.active {lastPhysical=physical;blocked=physical.held(0x0ccfffff)}
            return
        }
        if (desktop || layer == .play) && !blocked && (!isTestRun || testCommand != nil) {
            let (tap,p) = desktop ? grips.filter(physical,at:t) : gameSwitchBuffer.filter(physical,at:t)
            if tap != 0 {
                var down=p
                down.bits |= tap
                processInput(down)
            }
            processInput(p)
        } else {grips=GripBuffer();processInput(physical)}
    }
    private func processInput(_ physical:Pad) {
        if page==0 && guideFocused() && !testing {preview.update(physical)}
        let source = testMotion(physical)
        if handleShake(source) {return}
        var raw=source
        defer {lastPhysical=source}
        if testing {
            if raw.held(2 | 256) {setTesting(false);return}
            if (litButtons | raw.bits) != litButtons {litButtons |= raw.bits}
            if now()-sampleTime > 0.033 || sample.bits != raw.bits {sample = raw;sampleTime = now()}
            return
        }
        let remote=(layer == .desk || layer == .ipad) && iPadTarget
        let profile:Profile? = layer == .desk ? (remote ? .ipad:.mac):layer == .ipad ? .ipad:layer == .board ? .board:layer == .play ? .game:nil
        let neutral = !source.held(0x0ccfffff) && source.lt<4000 && source.rt<4000
        if profile != lastProfile {
            if lastProfile != nil && (lastPhysical.held(0x0ccfffff) || lastPhysical.lt>4000 || lastPhysical.rt>4000) && !blocked {
                waitingForLift = !neutral
                resetLogicalButtons()
            }
            lastProfile=profile; remoteSelection.reset()
        }
        if waitingForLift {
            if neutral {waitingForLift=false}
            else if !blocked && (lastPhysical.held(0x0ccfffff) || lastPhysical.lt>4000 || lastPhysical.rt>4000) {return}
            else {waitingForLift=false}
        }
        if let profile, !blocked, clearTarget == nil {
            if profile == .game {
                if gameMenu {mappedKeys.removeAll(keepingCapacity:true)}
                else {raw=mappedGame(source)}
            } else {
                raw=bindings.translate(source,previous:lastPhysical,mode:profile,swap:swapMenu) { [weak self] in
                    self?.dispatchExtra($0,mode:profile)
                }
            }
        }
        if remote && !blocked && !dismissing {
            var navigation:PadShortcut?
            let t=shortcutTime()
            // The first press always moves keyboard focus. In a video feed
            // continue a vertical hold as scrolling instead of key repeat.
            let feed=dockedVideo && !cards.active
            var scrolling=false
            if feed {
                switch feedScroll.sample(raw,at:t) {
                case .scroll(let wheel):scrolling=true;sendFeedScroll(wheel)
                case .wait:scrolling=feedScroll.isScrolling
                case .pass:break
                }
            } else {feedScroll=FeedScroll()}
            if scrolling {raw.bits &= ~(8192|1024)}
            raw=remoteSelection.sample(raw,items:true,modifier:viewMask,time:t) {navigation=$0}
            if SharedPointer.buttons(raw) != 0 {cards.cancel()}
            if navigation == .enter {confirmRemoteItem()}
            else if let navigation {requestPad(navigation)}
        }
        if raw.held(65536) {raw.bits &= ~0x2200000}
        allowWheel=true
        if remote && cards.active && !blocked && !dismissing {
            playerStroke=PlayerStroke()
            let stroke=cardStroke.sample(raw,at:shortcutTime())
            allowWheel = stroke == .carousel
            if stroke == .dismiss {_=dismissCard(at:shortcutTime())}
        } else {
            cardStroke=CardStroke()
            if remote && dockedVideo && !blocked && !cards.active && !dismissing {
                let stroke=playerStroke.sample(raw,at:shortcutTime(),newTouch:!pad.held(0x2000000))
                allowWheel = stroke == .pass
                if stroke == .lower {tapRemoteB()}
            } else {playerStroke=PlayerStroke()}
        }
        if wheelPaused || layer == .ipad || handoff?.remote == true {scrollInput(raw)}
        var p = raw
        if p.held(128) {p.bits |= 1}
        if p.held(256) {p.bits |= 2}
        old = pad; pad = p
        if let hold = deleting, !p.held(hold.mask) {deleting=nil}
        if p.held(0x200000) {lastTouch = now()}
        if p.held(0x2000000) {lastScroll = now()}
        if !p.held(0x200000) && old.held(0x200000) {motion = SurfaceMotion()}
        func press(_ m:Int)->Bool { p.held(m) && !old.held(m) }
        if layer != .steam && layer != .play && (press(0x10000) || steamDown != nil || pendingHome) {
            if remoteSteam(now(),down:p.held(0x10000),pressed:press(0x10000)) {return}
            if press(0x10000) {pendingHome=true}
            if !p.held(0x10000) && pendingHome {
                pendingHome=false
                if !iPadTarget || layer == .board || layer == .hub {homeButton()}
            }
            return
        }
        guard access else {return}
        if blocked {
            if p.bits & 0x0ccfffff == 0 && p.rt < 5000 && p.lt < 5000 && abs(p.lx)<0.5 && abs(p.ly)<0.5 && abs(p.rx)<0.5 && abs(p.ry)<0.5 {blocked = false}
            return
        }
        if layer == .play || layer == .steam {
            guard hid.ready || layer == .steam else {return}
            if press(Physical.center.bit) {
                if gameHost == .minecraft {flash("Minecraft · T opens chat")}
                else {
                    gameMic.toggle()
                    flash(gameMic ? "Voice · T held":"Voice off")
                    pulse(gameMic ? .right:.left,click:false)
                }
            }
            noteGameInput(physical)
            updateGamePads(physical,previous:lastPhysical)
            if obeliskPads {
                pad=p.gamePadsOnly(dead:dead,mode:gamePadMode)
                keys(pad.gameKeys(ramp:false,minecraft:false,menu:menuMask,view:viewMask,mic:gameMic))
                return
            }
            if layer == .steam {
                // Keep both axes available in the preview. Native games still
                // read their physical buttons and triggers directly.
                pad=p.gameAxes(dead:dead,mode:gamePadMode)
                keys(gameMic ? [17]:[]);return
            }
            if context == .pie {
                if press(menuMask) {stopStart=now()}
                if !p.held(menuMask) {stopStart=nil}
            }
            pad=p.gameAxes(dead:dead,mode:gamePadMode)
            if gameOutput.active {
                gameOutput.send(XboxReport.encode(pad,swap:swapMenu))
                keys(gameMic ? mappedKeys.union([17]):mappedKeys)
                return
            }
            let wanted = gameMenu ? pad.gameMenuKeys(menu:menuMask,view:viewMask,mic:gameMic) :
                pad.gameKeys(ramp:rampPlaying,minecraft:gameHost == .minecraft,menu:menuMask,view:viewMask,mic:gameMic).union(mappedKeys)
            keys(wanted)
            setLeft(p.rt > (left ? 4000:8500) || (gameMenu && p.held(Physical.rightPad.bit)))
            let aim=p.lt > (right ? 4000:8500)
            if aim != right {
                right=aim
                if !isTestRun {Mac.mouse(aim ? .rightMouseDown:.rightMouseUp,.right,clicks:1)}
            }
            return
        }
        guard hid.ready || layer == .ipad else {return}
        if layer == .desk || layer == .ipad {
            if press(viewMask), iPadTarget {iPadSelectDown=now();viewDown=nil}
            if remote && p.held(viewMask) && press(16) && !cards.active {
                iPadSelectDown=nil;voiceStart=nil
                remoteSelection.reset()
                requestPad(.controlCenter)
                return
            }
            if remote && p.held(viewMask) && press(8) && !cards.active {
                iPadSelectDown=nil
                padConfirmation = (padConfirmation == .files || padConfirmation == .filesDown) ? .space:.files
                flash("A · "+padConfirmation.rawValue);pulse(.right);return
            }
            if p.held(0x3c00|menuMask|0x10000) || !iPadTarget {iPadSelectDown=nil}
            if !p.held(viewMask),let start=iPadSelectDown {
                iPadSelectDown=nil
                if now()-start < 4 {remoteScreen(held:now()-start >= 0.60)}
                return
            }
            if iPadTarget && p.held(viewMask) {return}
        }
        // A center press belongs to the device under the pointer. Do not
        // start Mac dictation when a drag or a keyboard overlay is active on iPad.
        if (remote || (layer == .board && iPadTarget)) && press(16) && !p.held(0x80000) {
            voiceStart=nil
            if !dismissing {requestPad(.dictation)}
            return
        }
        if remote && switcherStart(p,at:shortcutTime()) {return}
        // A Full Keyboard Access selection survives opening a video. Files
        // still needs browser Back. A switcher B always exits without a drag.
        if !remote || dismissing || !lowerOnTap ||
           p.held(0x3c00|0x4040|65536|256) || SharedPointer.buttons(p) != 0 {ipadBDown=nil}
        if remote && !dismissing {
            if let down=ipadBDown {
                let t=shortcutTime()
                if !p.held(2) {
                    ipadBDown=nil
                    if nextBSection == nil {
                        if t-down < 0.5 {tapRemoteB()}
                        else if dockedVideo {browseVideoSections()}
                        else {backOnPad()}
                    }
                    nextBSection=nil
                    return
                }
                if dockedVideo && t >= (nextBSection ?? down+0.5) {
                    browseVideoSections()
                    nextBSection=t+0.8
                    return
                }
            }
            if press(8) {
                remoteSelection.mark();requestPad(.tab);return
            }
            if press(2) {
                if !lowerOnTap || p.held(256) {backOnPad()}
                else if SharedPointer.buttons(p)==0 {ipadBDown=shortcutTime();nextBSection=nil}
                return
            }
            if press(131072|262144) {
                remoteSelection.reset()
                requestPad(press(131072) ? .forward:.back);return
            }
        }
        if press(0x10) {
            cancelPadReturn()
            if p.held(0x80000) {change(layer == .ipad ? .desk : .ipad); return}
            voiceStart = now()
        }
        if !p.held(0x10) && voiceStart != nil {
            voiceStart = nil; voiceButton(); return
        }
        // Reserve LB + ••• for switching modes. Never leak LB to the other
        // device when the pointer crosses a display during a press.
        if layer == .desk || layer == .ipad {
            let lb = 0x80000, rb = 512
            if press(lb) || press(rb) || (old.held(lb) && !p.held(lb)) {
                let remote = iPadTarget
                let allowed = remote || (handoff == nil && !guideFocused())
                if press(lb) {backTarget = allowed ? remote : nil}
                if old.held(lb) && !p.held(lb) {
                    if allowed && backTarget == remote {
                        if remote {remoteSelection.mark();requestPad(.previous)}
                        else {historyKey(33,.maskCommand)}
                    }
                    backTarget = nil
                }
                if press(rb) && allowed {
                    if remote {remoteSelection.mark();requestPad(.tab)}
                    else {historyKey(30,.maskCommand)}
                }
                if remote || handoff != nil {return}
            }
        }
        let startReleased = old.held(menuMask) && !p.held(menuMask)
        if startReleased && (layer == .ipad || layer == .desk) && iPadTarget {
            if !cards.active && !dismissing {requestPad(.play)}
            return
        }
        if (layer == .desk || layer == .ipad || layer == .board) && press(4) && iPadTarget {
            // In Exposé, X is a deliberate alternative to dragging. Never
            // send Backspace or automatically retry on the next card.
            if cards.active {
                let alternate:CardSwipe = cardSwipe == .scroll || cardSwipe == .reverse ? .flick:.scroll
                _=dismissCard(at:now(),method:alternate)
                return
            }
            clearDwell()
            requestPad(.backspace)
            return
        }
        if layer == .ipad {
            if wheelPaused && texture && strength>0 {feel.slide(p,at:now()){pulse($0,click:false)}}
            return
        }
        if layer != .play && startReleased {
            if layer == .desk && context == .editor {editorKey(35,.maskAlternate);flash("Play requested")}
            else if layer == .board {
                clearDwell()
                submitKeyboard()
                pulse(.right)
            } else if layer == .desk && submitTypedField() {pulse(.right)}
            else if media() {pulse(.right)}
            else {flash("Focus a video or music player")}

        }
        if layer == .desk || layer == .play {
            if layer == .desk && texture && strength > 0 {feel.slide(p,at:now()){pulse($0,click:false)}}
            if press(0x400000) || press(0x4000000) {
                pulse(press(0x400000) ? .right:.left)
            } else if press(1) && layer == .desk {pulse(.right)}
        }
        if layer == .desk && !remote && press(8) {
            if p.held(viewMask),!isTestRun,let front=NSWorkspace.shared.frontmostApplication,
               Mac.browsers.contains(front.bundleIdentifier?.lowercased() ?? "") {
                viewDown=nil
                Mac.key(37,.maskCommand)
                change(.board)
                let pid=front.processIdentifier
                addressBrowser=pid
                DispatchQueue.main.asyncAfter(deadline:.now()+0.09) { [weak self] in
                    guard let self,self.layer == .board,self.addressBrowser==pid,!self.iPadTarget else {return}
                    TextFieldProbe.clearAddress(pid:pid)
                }
            } else {change(.board)}
            return
        }
        if layer == .desk && press(2) {typedIn=nil;textClicks.cancel();if stopDictation() {return}}
        // Firmware supplies movement and mouse buttons during a crossing.
        if handoff != nil || remote {return}
        do {
            var d = p.bits & 0x3c00
            if layer == .desk && guideFocused() {
                if press(2) {closeGuide();return}
                if press(0x80000) || press(512) {
                    let pages = Self.pages
                    let index = pages.firstIndex(of:page) ?? 0
                    page = pages[(index + (press(512) ? 1 : pages.count-1)) % pages.count];return
                }
            }
            if layer == .board || layer == .hub {
                if press(2) {change(returnLayer);return}
                if d != 0 {
                    // Prefer the newly pressed direction when rolling between D-pad buttons.
                    let added = d & ~old.bits
                    d = (added == 0 ? d : added)
                    d = d & -d
                }
                if layer == .hub && d == 0 {d = axisDirection(p.rx,p.ry,previous:direction)}
            }
            if layer == .board && p.held(4) {
                d = 0
                if press(4) {clearDwell();pulse(.right,click:false);startDelete(4)}
            }
            if layer == .desk && d != 0 {
                // Reject a noisy second direction while the first is held.
                if d & direction != 0 {d=direction} else {d=d & -d}
            }
            if d != direction {
                direction=d
                next=now()+(layer == .desk && macDpad == .items ? 0.48:0.37)
                if d != 0 {navigate(d)}
            }
            if layer == .board || layer == .hub {
                if layer == .board {
                    if keyboardPads(p,old) {siteIndex=nil;return}
                    if usingPads {siteIndex=nil}
                    if let siteIndex,press(1) {openSite(siteIndex);return}
                    if press(32768 | 32) {
                        caps.toggle()
                        shift = false
                        clearDwell()
                        pulse(press(32768) ? .left:.right)
                    }
                    if press(131072) {Mac.key(8,.maskCommand)}
                    if press(262144) {Mac.key(9,.maskCommand)}
                }
                if layer == .hub && p.held(0x200000) && (!old.held(0x200000) || abs(p.px-old.px)+abs(p.py-old.py)>0.004) {
                    row = max(0,min(4,Int((1-p.py)*2.5)))
                    col = column(row,(p.px+1)*0.5)
                }
                if press(1) || (layer == .hub && (press(0x400000) || press(32) || press(32768))) {clearDwell();select(grid[row][col],heldBy:1);return}
                if layer == .board {
                    if press(8) {pulse(.right);Mac.key(49)}
                    if press(0x80000) {shift.toggle()}
                    if press(512) {clearDwell();symbols.toggle()}
                    if press(viewMask) {Mac.key(48)}
                    if p.rt>9000 && old.rt<=9000 {Mac.key(124)}
                    if p.lt>9000 && old.lt<=9000 {Mac.key(123)}
                }
                return
            }
            if press(2) {
                let menu=focusNav.menuSelected
                clearFocus()
                if menu {Mac.key(53);return}
                let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
                if ["com.apple.Safari","com.google.Chrome","org.mozilla.firefox","com.apple.finder","com.microsoft.edgemac"].contains(app) {
                    Mac.key(33,.maskCommand)
                } else { Mac.key(53) }
            }
            if !p.held(1) {suppressA=false}
            if keyboardSelection && press(1) {
                suppressA=true
                if isTestRun || macDpad == .arrows || !focusNav.activate() {enterKey()}
            }
            if press(4) {startDelete(4)}
            if press(32) {precisionDown = now()}
            if press(viewMask) {viewDown = now()}
            if press(131072) {clearFocus();historyKey(30,.maskCommand)}
            if press(262144) {clearFocus();historyKey(33,.maskCommand)}
            if !p.held(viewMask), let start = viewDown {
                viewDown = nil
                if fullScreen(now()-start >= 0.6) {pulse(.left)}
                else {flash("Focus the video or hold Select for window fullscreen")}
            }
        }
        if gestures && layer == .desk {
            let action=padGesture.sample(p,at:now())
            if padGesture.capturesMotion && !left && !right {
                motion=SurfaceMotion()
                if let action {
                    clearFocus()
                    switch action {
                    case .zoomIn:editorKey(24,.maskCommand)
                    case .zoomOut:editorKey(27,.maskCommand)
                    case .missionControl:mission()
                    }
                    pulse(.both)
                }
                return
            }
        }
        let step = motion.delta(p,at:now(),speed:padSpeed)
        if !press(0x400000) && step != .zero {
            padSteps += 1
            let cross = layer == .desk && autoCross && bridgeStatus == .ready && !isTestRun && !left && !right &&
                !p.held(0x0cc00000 | 32 | 32768 | 1) && p.rt < 4000 && p.lt < 4000 &&
                crossingEdge.reaches(NSEvent.mouseLocation,delta:step,frames:NSScreen.screens.map(\.frame))
            move(step.x,step.y)
            if cross {beginHandoff(at:now(),remote:false)}
        }
        if layer == .desk {
            let delta=wheelFilter.sample(p,at:now(),speed:scrollSpeed)
            if delta != 0 {sendScroll(reverseScroll ? -delta:delta,0)}
        }
        let l = p.held(layer == .desk && !keyboardSelection && !suppressA ? 0x400001 : 0x400000) || p.rt > (left ? 4000 : 8500) || (layer == .desk && p.held(32768))
        let r = p.held(0x4000000) || p.lt > (right ? 4000 : 8500)
        if l || r || left || right {precisionDown = nil}
        if !p.held(32), let start = precisionDown {
            precisionDown = nil
            if now()-start < 0.3 && layer == .desk {
                clearFocus()
                setLeft(true)
                pulse(.right)
            }
        }
        if layer == .desk && (l || r || press(32768)) {clearFocus();if press(32768){pulse(.left)}}
        setLeft(l)
        if right != r {right = r; Mac.mouse(r ? .rightMouseDown : .rightMouseUp,.right,clicks:1)}
    }
    func setLeft(_ l:Bool) {
        if left != l {
            left = l
            if l {
                let point = NSEvent.mouseLocation
                count = now()-lastClick < NSEvent.doubleClickInterval && hypot(point.x-lastPoint.x,point.y-lastPoint.y)<6 ? count+1 : 1
                lastClick = now(); lastPoint = point
            }
            mouseButton(l,count)
            if !l && layer == .desk && !isTestRun {onDesktopClick()}
            if !l && layer == .desk && !isTestRun,
               let point=CGEvent(source:nil)?.location,
               hypot(lastPoint.x-NSEvent.mouseLocation.x,lastPoint.y-NSEvent.mouseLocation.y)<7 {
                if macDpad == .items {focusNav.pointerClicked(at:point,clicks:count)}
                if auto {textClicks.clicked(at:point,source:.controller)}
            }
        }
    }
    func column(_ i:Int,_ fraction:Double)->Int {
        let w = widths(i)
        var left = fraction*w.reduce(0,+)
        for j in w.indices {left -= w[j];if left <= 0 {return j}}
        return w.count-1
    }
    func navigate(_ d:Int,section:Bool=false) {
        deleting = nil
        if layer == .desk {
            keyboardSelection = true
            if !isTestRun && macDpad == .items {
                focusNav.move(d,section:section,whileActive:{[weak self] in
                    guard let self else {return false}
                    return self.layer == .desk && self.handoff == nil && self.keyboardSelection && !self.iPadTarget && self.permissionsOK
                },fallback:{[weak self] in
                    // An inaccessible target must never recall a draft in a chat editor.
                    guard let self,self.layer == .desk,!Mac.textFocused() else {return}
                    self.arrow(d)
                })
            } else {arrow(d)}
            return
        }
        if texture {pulse(.left,click:false)}
        if layer == .board && usingPads {usingPads = false;clearDwell()}
        if layer == .board,addressBrowser != nil {
            if let index=siteIndex {
                let count=Self.sites.count
                if d==2048 || d==4096 {siteIndex=(index+count+(d==2048 ? 1:-1))%count}
                else if d==1024 {siteIndex=nil;row=0;col=(index*10+5)/count}
                return
            }
            if row==0 && d==8192 {siteIndex=min(Self.sites.count-1,col*Self.sites.count/10);return}
        }
        let g = grid, n = g[row].count
        if d==2048 || d==4096 {col = (col+n+(d==2048 ? 1 : -1))%n}
        else if d==1024 || d==8192 {
            let i = (row+g.count+(d==1024 ? 1 : -1))%g.count
            let w = widths(row)
            col = column(i,(w.prefix(col).reduce(0,+)+w[col]*0.5)/w.reduce(0,+)); row = i
        }
    }
    func select(_ s:String,side:Feedback.Side = .both,heldBy:Int = 0) {
        deleting = nil
        pulse(side)
        if layer == .hub {launch(s);return}
        feedback = s
        DispatchQueue.main.asyncAfter(deadline:.now()+0.11) { [weak self] in if self?.feedback == s { self?.feedback = "" } }
        switch s {
        case "ABC","#+=": clearDwell();symbols.toggle()
        case "⇧","⇧ ON": shift.toggle()
        case "Space": Mac.key(49)
        case "⌫": startDelete(heldBy)
        case "Return": submitKeyboard()
        case "Done": change(returnLayer)
        default: didType();typeText(s); shift = false
        }
    }
    func launch(_ s:String) {
        switch s {
        case "Keyboard": change(.board);return
        case "WASD": change(.play);return
        case "iPad": change(.ipad);return
        case "Game": change(.steam);return
        default: change(.desk)
        }
        let ws = NSWorkspace.shared
        switch s {
        case "YouTube": ws.open(URL(string:"https://www.youtube.com")!)
        case "Music": ws.open(URL(fileURLWithPath:"/System/Applications/Music.app"))
        case "Steam","ChatGPT","OpenCode": ws.open(URL(fileURLWithPath:"/Applications/"+s+".app"))
        case "Terminal": ws.open(URL(fileURLWithPath:"/System/Applications/Utilities/Terminal.app"))
        case "Finder": ws.open(FileManager.default.homeDirectoryForCurrentUser)
        case "Play / Pause": if !media() {flash("Focus a video or music player")}
        case "Full screen": Mac.key(3,[.maskControl,.maskCommand])
        case "Search": Mac.key(49,.maskCommand); DispatchQueue.main.asyncAfter(deadline:.now()+0.35){if self.layer == .desk { self.change(.board) }}
        default:
            if let code = ["Copy":8,"Paste":9,"Undo":6,"Save":1,"Next app":48,"New tab":17,"Close tab":13][s] {Mac.key(CGKeyCode(code),.maskCommand)}
        }
    }
}
