import Cocoa

enum PlayContext:Equatable {
    case outside, steam, obelisk, editor, pie, standalone, captured

    static func steamGame(path:String,parents:[String]) -> Bool {
        let name = path.lowercased()
        if name.contains("/steamapps/common/") {return true}
        if name.contains("/steam.app/") || name.contains("/steam helper") || name.contains("steamwebhelper") {return false}
        return parents.contains {["steam_osx","steam","steamwebhelper"].contains($0.lowercased())}
    }
    static func parentNames(_ pid:pid_t) -> [String] {
        var result = [String](), current = pid
        for _ in 0..<7 {
            var b = proc_bsdinfo()
            guard proc_pidinfo(current,PROC_PIDTBSDINFO,0,&b,Int32(MemoryLayout<proc_bsdinfo>.size)) > 0, b.pbi_ppid > 1 else {break}
            current = pid_t(b.pbi_ppid)
            var name = [CChar](repeating:0,count:1024)
            if proc_name(current,&name,UInt32(name.count)) > 0 {result.append(String(cString:name))}
        }
        return result
    }
    static func rampage(_ data:Data,pid:pid_t) -> PlayContext? {
        guard let json = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
            (json["pid"] as? NSNumber)?.int32Value == pid,
            json["project"] as? String == "KeysGame" else {return nil}
        switch json["active"] as? String {
        case "pie":return .pie
        case "editor":return .editor
        case "game":return .standalone
        default:return nil
        }
    }
}

// The Obelisk input service enumerates devices before the Wine window exists.
// Observe creation of a launch filename, never the contents of any log or session.
// A launch from the background or a keyboard shortcut has no mouse-up in the launcher.
final class ObeliskLaunchMonitor {
    private var source:DispatchSourceFileSystemObject?
    private var seen=Set<String>()
    private let folder:URL
    private let onLaunch:()->Void
    static func isMarker(_ name:String) -> Bool {
        guard name.hasPrefix("launch-"),name.hasSuffix(".json") else {return false}
        let parts=name.dropFirst(7).dropLast(5).split(separator:"-",maxSplits:1,omittingEmptySubsequences:false)
        return parts.count == 2 && UInt64(parts[0]) != nil && UUID(uuidString:String(parts[1])) != nil
    }
    init(folder:URL,onLaunch:@escaping ()->Void) {
        self.folder=folder
        self.onLaunch=onLaunch
    }
    func start() {
        guard source==nil else {return}
        let fd=open(folder.path,O_EVTONLY | O_CLOEXEC | O_DIRECTORY | O_NOFOLLOW)
        guard fd>=0 else {return}
        let events=DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,eventMask:[.write,.rename,.delete],queue:.main)
        source=events
        seen=markers() ?? []
        events.setCancelHandler {close(fd)}
        events.setEventHandler { [weak self] in
            guard let self, let source=self.source else {return}
            if !source.data.intersection([.rename,.delete]).isEmpty {
                source.cancel(); self.source=nil
                return
            }
            guard let current=self.markers() else {return}
            let added = !current.isSubset(of:self.seen)
            self.seen=current
            if added {self.onLaunch()}
        }
        events.resume()
    }
    private func markers()->Set<String>? {
        guard let names=try? FileManager.default.contentsOfDirectory(atPath:folder.path) else {return nil}
        return Set(names.filter(Self.isMarker))
    }
    func stop() {source?.cancel();source=nil}
    deinit {stop()}
}

// Observe foreground changes and the local editor's lightweight ping.
// No editor assets, project settings, or Steam profiles are changed.
final class SessionMonitor:NSObject {
    weak var orbit:Orbit?
    var pid:pid_t = -1
    var port = 30011, lastSeen = -100.0
    var rampage = false
    var waiting:URLSessionDataTask?
    let client = URLSession(configuration:.ephemeral)
    private var host:GameHost?
    private var gate=GameSwitch()
    private var suspended:NSRunningApplication?
    private var initialMenuUntil = -1.0
    private var waitingForObeliskUntil = -1.0
    private var nativeObeliskGame:NSRunningApplication?
    private var nextMonitorCheck = -1.0
    private lazy var obeliskLaunch = ObeliskLaunchMonitor(
        folder:FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Obelisk/Steam")
    ) { [weak self] in
        guard let self, let o=self.orbit, o.prepareObelisk, o.layer == .desk, !o.testing, !o.iPadTarget,
              !o.automaticGames || o.startObeliskController || o.nativeRoute(for:.obelisk) != nil else {return}
        self.waitingForObeliskUntil=now()+90
        o.prepareForGameLaunch()
    }
    private var layoutLoaded=false
    private func loadLayout(_ app:NSRunningApplication) {
        guard let o=orbit,!layoutLoaded else {return}
        layoutLoaded=true
        o.steamLayout=nil
        o.loadingLayout=false
        guard o.readLayouts,host == .steam || host == .obelisk || host == .crossover else {return}
        o.loadingLayout=true
        let path=app.executableURL?.path ?? "",name=app.localizedName ?? ""
        let request=generation
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let id=SteamLayout.appID(path:path,name:name)
            let layout=id.flatMap{SteamLayout.downloaded(appID:$0)} ?? SteamLayout.template()
            DispatchQueue.main.async {
                guard let self,self.generation==request,let o=self.orbit else {return}
                o.steamLayout=layout
                o.loadingLayout=false
            }
        }
    }
    private var pingMode=PlayContext.outside
    private var nextPing=0.0
    private var lastClick = -10.0
    private var nextInspect = 0.0
    private var generation=0
    private var editing=false
    private var java=false
    private var windowTitle=""
    private var clickMonitor:Any?
    private var timer:Timer?
    func start(_ o:Orbit) {
        orbit = o
        o.onGameEscape = { [weak self] in
            guard let self else {return}
            self.gate.escape()
            self.nativeObeliskGame=nil
            self.initialMenuUntil = -1
            self.waitingForObeliskUntil = -1
            self.suspended=NSRunningApplication(processIdentifier:self.pid)
        }
        o.onDesktopClick = { [weak self] in self?.click() }
        clickMonitor=NSEvent.addGlobalMonitorForEvents(matching:.leftMouseUp) { [weak self] _ in self?.click() }
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(activated),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        let poll=Timer(timeInterval:0.04,repeats:true){[weak self] _ in self?.check()}
        timer=poll
        RunLoop.main.add(poll,forMode:.common)
        check()
    }
    deinit {
        timer?.invalidate()
        if let monitor=clickMonitor {NSEvent.removeMonitor(monitor)}
        waiting?.cancel()
        client.invalidateAndCancel()
    }
    private func click() {
        guard let o=orbit, o.layer == .desk, !o.testing,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {return}
        lastClick=now()
        gate.clicked(at:lastClick)
        nextInspect=0
    }
    @objc func activated(_ n:Notification){check()}

    private func classify(_ app:NSRunningApplication) {
        let path=app.executableURL?.path ?? "", id=app.bundleIdentifier ?? ""
        let name=app.localizedName ?? ""
        let parents=PlayContext.parentNames(pid)
        let category=app.bundleURL.flatMap{Bundle(url:$0)?.object(forInfoDictionaryKey:"LSApplicationCategoryType") as? String} ?? ""
        rampage=id == "studio.rampage.editor.preview" || path.contains("/RAMPAGE-Installed/") || name.lowercased().hasPrefix("rampage")
        java=path.hasSuffix("/java") || name.lowercased().contains("java")
        host=GameHost.classify(path:path,id:id,name:name,parents:parents,title:windowTitle,category:category)
        if rampage {host = .unreal}
    }
    private func inspectWindow(_ app:NSRunningApplication) {
        let ax=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(ax,0.025)
        var w:CFTypeRef?, title:CFTypeRef?
        if AXUIElementCopyAttributeValue(ax,kAXFocusedWindowAttribute as CFString,&w) == .success,
           let w, CFGetTypeID(w) == AXUIElementGetTypeID() {
            let window=w as! AXUIElement
            AXUIElementSetMessagingTimeout(window,0.025)
            AXUIElementCopyAttributeValue(window,kAXTitleAttribute as CFString,&title)
        }
        guard let name=title as? String,!name.isEmpty else {return}
        if name != windowTitle {
            // A score change or transient title lookup cannot end pointer lock.
            if host == .browser && gate.wasPlaying && !windowTitle.isEmpty && Target.visible() == true {gate.escape()}
            windowTitle=name
            if java {classify(app)}
        }
    }
    func check() {
        guard let o=orbit else {return}
        guard let app=NSWorkspace.shared.frontmostApplication else {
            if pid != -1 {o.gameFocusChanged();o.foregroundGame=nil}
            pid = -1;return
        }
        let t=now()
        if t>=nextMonitorCheck {
            nextMonitorCheck=t+3
            if o.prepareObelisk {
                obeliskLaunch.start()
            } else {obeliskLaunch.stop()}
        }
        if pid != app.processIdentifier {
            generation += 1
            waiting?.cancel();waiting=nil
            o.gameFocusChanged()
            layoutLoaded=false;o.steamLayout=nil;o.loadingLayout=false
            pid=app.processIdentifier
            gate=GameSwitch();lastClick = -10;lastSeen = -100;nextPing=0;nextInspect=0
            if let suspended, !suspended.isTerminated, suspended.processIdentifier == pid {gate.escape()}
            initialMenuUntil=t+20
            windowTitle="";editing=false;pingMode = .outside
            classify(app)
        }
        let hidden=Target.visible() == false
        o.foregroundGame=host
        o.gameDetection=host.map { $0.rawValue + (hidden ? " captured":" visible") } ?? "none"
        if let game=nativeObeliskGame {
            if !o.manualGame {nativeObeliskGame=nil}
            else if game.isTerminated {
                nativeObeliskGame=nil
                o.endGameFocus()
            }
        }
        // Stay in native mode as long as this game is running, even through
        // slow launch screens and focus changes. Escape or a manual switch
        // pauses automatic entry for this process.
        if o.permissionsOK && o.canStartObelisk(host,paused:gate.paused) {
            nativeObeliskGame=app
            o.useNativeController()
        }
        if o.manualGame {
            o.sharingForLaunch=false
            waitingForObeliskUntil = -1
            if java && t >= nextInspect {nextInspect=t+0.28;inspectWindow(app)}
            o.updateManualHost(host,captured:hidden)
            if o.layer == .play && host != nil {loadLayout(app)}
            return
        }
        let resume=o.resumeManualAfterClick && suspended?.processIdentifier == pid && suspended?.isTerminated==false
        guard o.automaticGames || resume else {
            if o.context != .outside {o.endGameFocus()}
            // A manual switch may come after Obelisk has enumerated devices.
            // Share during launch without activating any game controls.
            o.sharingForLaunch=o.prepareObelisk && !gate.paused &&
                (t < waitingForObeliskUntil || host == .obelisk) &&
                o.layer == .desk && !o.testing && !o.iPadTarget
            return
        }
        if t >= nextInspect && (java || host == .browser || host == .unreal || host == .crossover) {
            nextInspect=t+0.28
            if java || (host == .browser && (gate.wasPlaying || t-lastClick < 1.8)) {inspectWindow(app)}
            editing=hidden && (gate.wasPlaying || t-lastClick < 1.8 || host != .browser) && Mac.textFocused()
        }
        if rampage && o.rampageAuto {
            if t-lastSeen > 1.2 && pingMode != .outside {
                pingMode = .outside
                gate.escape()
            }
            if t >= nextPing && waiting == nil {nextPing=t+0.14;ping()}
        }
        let editorPlaying=pingMode == .pie || pingMode == .standalone
        let enabled=resume || o.gameEnabled(host)
        let canCapture=enabled && !o.testing && (o.layer == .play || o.layer == .steam || !o.iPadTarget) &&
            (o.layer == .desk || o.layer == .play || o.layer == .steam) && pingMode != .editor
        let playing=gate.wantsPlay(at:t,hidden:hidden,host:host,editorPlaying:editorPlaying,
                                   text:editing,enabled:canCapture)
        if resume {
            if playing && t-lastClick<1.6 {
                suspended=nil
                o.toggleControllerMode()
            }
            return
        }
        if host != nil && enabled && (hidden || host == .steam || host == .obelisk) {loadLayout(app)}
        let native=o.nativeRoute(for:host)
        // Obelisk enumerates before Wine's first window. Limit launcher sharing
        // to a short interval after a click. Never share while explicitly paused.
        let launching=(t < waitingForObeliskUntil ||
            (app.bundleIdentifier == "com.zagrios.obelisk" && t-lastClick < 12)) &&
            (o.nativeRoute(for:.obelisk) != nil || (o.prepareObelisk && o.startObeliskController))
        o.sharingForLaunch = !playing && !o.testing && !o.iPadTarget &&
            (launching || (!gate.paused && native != nil && t < initialMenuUntil))
        let target:PlayContext
        if playing {
            initialMenuUntil = -1
            waitingForObeliskUntil = -1
            if suspended?.processIdentifier == pid {suspended=nil}
            target=editorPlaying ? pingMode : (host == .unreal ? .pie:(native ?? .captured))
        } else {target = enabled && pingMode == .editor ? .editor:.outside}
        if playing && o.gameHost != host {o.gameHost=host}
        o.transition(target)
    }
    private func ping() {
        let target=pid, request=generation
        let url=URL(string:"http://127.0.0.1:\(port)/kw/ping")!
        waiting=client.dataTask(with:URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:0.4)){[weak self] data,_,_ in
            DispatchQueue.main.async {
                guard let self,self.generation == request,self.pid == target else {return}
                self.waiting=nil
                guard let o=self.orbit,o.rampageAuto,NSWorkspace.shared.frontmostApplication?.processIdentifier==target else {return}
                if let data,let mode=PlayContext.rampage(data,pid:target) {
                    self.lastSeen=now()
                    if mode != self.pingMode {
                        self.gate=GameSwitch()
                        self.pingMode=mode
                        self.check()
                    }
                } else if now()-self.lastSeen > 1.2 {
                    self.port=self.port==30014 ? 30011:self.port+1
                }
            }
        }
        waiting?.resume()
    }
}

extension Orbit {
    func transition(_ new:PlayContext) {
        guard context != new else {return}
        let oldContext = context
        context = new;stopStart = nil
        if new == .captured && gameEnabled(gameHost) {
            change(.play)
        } else if (new == .steam && steamAuto) || (new == .obelisk && gameEnabled(.obelisk)) {
            if testing {setTesting(false)}
            change(.steam)
        } else if (new == .pie || new == .standalone) && rampageAuto {
            if testing {setTesting(false)}
            change(.play)
        } else if ((oldContext == .steam || oldContext == .obelisk) && layer == .steam) || (oldContext == .captured && layer == .play) ||
                    ((oldContext == .pie || oldContext == .standalone) && (layer == .play || returnLayer == .play)) {
            change(.desk)
        }
    }
    var rampPlaying:Bool {context == .pie || context == .standalone}
    var sessionLabel:String {
        if obeliskPads {return "Obelisk · Native + pads" + (gameMic ? " · Mic on":"")}
        if obeliskNative {return "Obelisk · Native" + (gameMic ? " · Mic on":"")}
        if manualGame && layer == .steam {return "Controller · Native" + (gameMic ? " · Mic on":"")}
        if context == .steam && layer == .steam {return "Steam Input" + (gameMic ? " · Mic on":"")}
        if layer == .play {
            if manualGame {
                let output=gameOutput.ready ? "Xbox":"Keyboard + mouse"
                if switchedByUser {return (gameHost?.rawValue ?? "Game") + (gameMenu ? " · Menu controls":" · All controls") + (gameMic ? " · Mic on":"")}
                return "Mapped · " + output + (gameMic ? " · Mic on":"")
            }
            let output=gameOutput.ready ? "Xbox" : gameOutput.active ? "Starting Xbox" : (steamLayout?.name ?? "WASD")
            let fallback=xboxCandidate && gameOutput.unavailable ? " · Xbox unavailable":""
            return (gameHost?.rawValue ?? (rampPlaying ? "RAMPAGE":"Game")) + " · " + output + fallback + (gameMic ? " · Mic on":"")
        }
        if context == .editor && layer == .desk {return "RAMPAGE · Editor"}
        return layer.rawValue
    }
    func stopTick(_ t:Double) {
        guard context == .pie, let start = stopStart, t-start >= 1.1, pad.held(menuMask), chord == 0 else {return}
        stopStart = nil
        release()
        blocked = true
        editorKey(53,[])
        flash("Stop requested")
    }
}

// Launch Services scopes these SDL preferences to this launch of Obelisk.
// Never change the global environment, pairings, Steam settings or game files.
enum ObeliskControllerSession {
    static let bundle="com.zagrios.obelisk"
    static let settings=[
        "SDL_GAMECONTROLLER_IGNORE_DEVICES_EXCEPT":"0x28de/0x1302,0x28de/0x1303",
        "SDL_JOYSTICK_HIDAPI_STEAM":"1"
    ]
    static func canStart(_ ids:[String]) -> Bool {
        !ids.contains(where:{$0==bundle || $0.hasPrefix(bundle+".game.")})
    }
}
extension Orbit {
    func openObeliskForController() {
        guard !launchingObelisk, !isTestRun else {return}
        let ws=NSWorkspace.shared
        guard let url=ws.urlForApplication(withBundleIdentifier:ObeliskControllerSession.bundle) else {
            obeliskLaunchNote="Obelisk isn’t installed on this Mac."
            return
        }
        guard ObeliskControllerSession.canStart(ws.runningApplications.compactMap(\.bundleIdentifier)) else {
            obeliskLaunchNote="Quit your game and Obelisk, then use this button to start a new session."
            return
        }
        guard permissionsOK,live else {
            obeliskLaunchNote="Connect your Steam Controller and check Permissions first."
            return
        }
        // Allow the previous HID stream to close before the host opens.
        if layer != .steam || switchedByUser {useNativeController()}
        launchingObelisk=true
        obeliskLaunchNote="Waiting for the controller…"
        launchWhenReleased(url,deadline:now()+3)
    }
    private func launchWhenReleased(_ url:URL,deadline:Double) {
        guard layer == .steam, !switchedByUser, now()<deadline else {
            obeliskLaunchNote="Release all six buttons and try again."
            launchingObelisk=false
            return
        }
        guard !hid.exclusive, hid.opened, hid.device != nil, now()-hid.last<0.25, switchButtons==0 else {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.075) { [weak self] in
                self?.launchWhenReleased(url,deadline:deadline)
            }
            return
        }
        let config=NSWorkspace.OpenConfiguration()
        config.environment=ObeliskControllerSession.settings
        config.activates=true
        NSWorkspace.shared.openApplication(at:url,configuration:config) { [weak self] app,error in
            DispatchQueue.main.async {
                guard let self else {return}
                self.launchingObelisk=false
                self.obeliskLaunchNote=error == nil && app != nil ? "Obelisk opened. Launch your game from its library." : "Couldn’t open Obelisk. Quit it and try again."
            }
        }
    }
}
