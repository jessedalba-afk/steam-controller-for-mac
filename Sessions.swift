import Cocoa

enum PlayContext:Equatable {
    case outside, steam, editor, pie, standalone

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

// Observe foreground changes and read only the local editor's lightweight ping.
// No editor assets, project settings, or Steam profiles are changed.
final class SessionMonitor:NSObject {
    weak var orbit:Orbit?
    var pid:pid_t = -1
    var port = 30011, lastSeen = -100.0
    var rampage = false
    var waiting:URLSessionDataTask?
    let client = URLSession(configuration:.ephemeral)
    func start(_ o:Orbit) {
        orbit = o
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(activated),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        Timer.scheduledTimer(withTimeInterval:0.22,repeats:true){[weak self] _ in self?.check()}
        check()
    }
    @objc func activated(_ n:Notification){check()}
    func check() {
        guard let o = orbit, let app = NSWorkspace.shared.frontmostApplication else {return}
        if pid != app.processIdentifier {
            let previousSteam = o.context == .steam
            pid = app.processIdentifier
            waiting?.cancel();waiting = nil
            lastSeen = -100
            let id = app.bundleIdentifier ?? ""
            let path = app.executableURL?.path ?? ""
            rampage = id == "studio.rampage.editor.preview" || path.contains("/RAMPAGE-Installed/")
            let steamUI = id == "com.valvesoftware.steam" || id.lowercased().contains("steam.helper") || path.lowercased().contains("steamwebhelper")
            let game = !rampage && !steamUI && app.activationPolicy == .regular && PlayContext.steamGame(path:path,parents:PlayContext.parentNames(pid))
            o.transition(game || (steamUI && previousSteam) ? .steam:.outside)
        }
        guard rampage && o.rampageAuto && waiting == nil else {return}
        if now()-lastSeen > 2.5 {o.transition(.outside)}
        let target = pid
        let url = URL(string:"http://127.0.0.1:\(port)/kw/ping")!
        waiting = client.dataTask(with:URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:0.65)){[weak self] data,_,_ in
            DispatchQueue.main.async {
                guard let self,self.pid == target else {return}
                self.waiting = nil
                guard let o = self.orbit, o.rampageAuto, NSWorkspace.shared.frontmostApplication?.processIdentifier == target else {return}
                if let data,let mode = PlayContext.rampage(data,pid:target) {
                    self.lastSeen = now()
                    o.transition(mode)
                } else if now()-self.lastSeen > 2.5 {
                    self.port = self.port == 30014 ? 30011:self.port+1
                    o.transition(.outside)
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
        if new == .steam && steamAuto {
            if testing {setTesting(false)}
            change(.steam)
        } else if (new == .pie || new == .standalone) && rampageAuto {
            if testing {setTesting(false)}
            change(.play)
        } else if (oldContext == .steam && steamAuto && layer == .steam) ||
                    ((oldContext == .pie || oldContext == .standalone) && (layer == .play || returnLayer == .play)) {
            change(.desk)
        }
    }
    var rampPlaying:Bool {context == .pie || context == .standalone}
    var sessionLabel:String {
        if context == .steam && layer == .steam {return "Steam Input"}
        if rampPlaying && layer == .play {return "RAMPAGE · Play"}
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
