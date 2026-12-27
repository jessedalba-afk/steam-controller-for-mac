import Foundation

// Separate game focus from input routing. A hidden pointer alone is common
// while typing or watching video. Only a known game can initiate a capture.
enum GameHost: String {
    case steam = "Steam", crossover = "CrossOver", obelisk = "Obelisk"
    case browser = "Browser", unreal = "Unreal", minecraft = "Minecraft", other = "Mac game"

    static func detect(path: String, id: String, name: String, parents: [String],
                       title: String, category: String, steamGame: Bool) -> GameHost? {
        let p = path.lowercased(), b = id.lowercased(), n = name.lowercased()
        let executable = (p as NSString).lastPathComponent
        let t = title.lowercased()
        let relatives = parents.map { $0.lowercased() }
        let launcher = ["steam","steam helper","steam_osx","steamwebhelper","steam.exe","crossover","obelisk",
                        "minecraft launcher","prism launcher","prismlauncher","modrinth","curseforge","lunar client launcher"]
        if launcher.contains(n) || launcher.contains(executable) || b == "com.valvesoftware.steam" ||
            b.contains("steam.helper") || b == "com.zagrios.obelisk" || b == "com.codeweavers.crossover" ||
            b.contains("minecraftlauncher") || p.contains("steamwebhelper") { return nil }
        if n.contains("minecraft") || b == "com.mojang.minecraft" ||
            ((executable == "java" || n.contains("java") || b.contains("java")) &&
             (t.contains("minecraft") || p.contains("/minecraft/") || relatives.contains(where: {
                 $0.contains("minecraft") || $0.contains("prism") || $0.contains("modrinth")
             }))) { return .minecraft }
        if p.contains("/obelisk-apps/") || p.contains("/com.zagrios.obelisk/") ||
            b.hasPrefix("com.zagrios.obelisk.") || relatives.contains(where: { $0.contains("obelisk") }) {
            return .obelisk
        }
        if p.contains("/crossover") || b.hasPrefix("com.codeweavers.") ||
            relatives.contains(where: { $0.contains("crossover") || $0.contains("wineserver") }) {
            return .crossover
        }
        if steamGame { return .steam }
        if category == "public.app-category.games" || category.hasSuffix("-games") { return .other }
        return nil
    }
}

struct CaptureGate {
    private(set) var engaged = false
    private var changed: Double?
    mutating func sample(hidden: Bool, time: Double) -> Bool {
        if hidden == engaged { changed = nil }
        else if let since = changed {
            if time - since >= (hidden ? 0.045 : 0.32) {
                engaged = hidden
                changed = nil
            }
        } else { changed = time }
        return engaged
    }
}

struct TouchStick {
    static func value(_ x: Double, _ y: Double, dead: Double) -> SIMD2<Double> {
        let r = hypot(x,y)
        guard r > dead, dead >= 0, dead < 1 else {return .zero}
        return SIMD2(x,y) * (min(1, (r-dead)/(1-dead))/r)
    }
}

extension GameHost {
    static func classify(path:String,id:String,name:String,parents:[String],title:String,category:String) -> GameHost? {
        if Mac.browsers.contains(id.lowercased()) || ["com.openai.atlas","org.mozilla.firefoxdeveloperedition","com.google.chrome.canary","com.microsoft.edgemac.beta"].contains(id.lowercased()) {
            return .browser
        }
        if path.lowercased().contains("unrealeditor") || name.lowercased().hasPrefix("unreal editor") ||
            id.lowercased().contains("unrealeditor") {return .unreal}
        return detect(path:path,id:id,name:name,parents:parents,title:title,category:category,
                      steamGame:PlayContext.steamGame(path:path,parents:parents))
    }
}

// A physical click can resume play only after the game's pointer locks.
// In PIE the editor supplies its own Play/Stop state.
struct GameSwitch {
    var pointer = CaptureGate()
    var paused = false
    var clickTime = -100.0
    var wasPlaying = false
    mutating func escape() {
        paused = true
        clickTime = -100
        wasPlaying = false
        pointer = CaptureGate()
    }
    mutating func clicked(at time:Double) {clickTime = time}
    mutating func wantsPlay(at t:Double, hidden:Bool, host:GameHost?, editorPlaying:Bool,
                            text:Bool, enabled:Bool) -> Bool {
        let locked = pointer.sample(hidden:hidden,time:t)
        let recentClick = t >= clickTime && t-clickTime < 1.6
        guard enabled, !text, editorPlaying || host != nil else {
            wasPlaying = false
            clickTime = -100
            pointer = CaptureGate()
            return false
        }
        if paused {
            guard recentClick && (editorPlaying || locked) else {return false}
            paused = false
        }
        if !editorPlaying && !locked {wasPlaying=false;return false}
        if host == .browser && !wasPlaying && !recentClick {return false}
        wasPlaying = true
        return true
    }
}

enum GamePadMode:String {
    case split, bothRight
}

extension Pad {
    // Map absolute pad displacement just like a centred thumbstick. Lifting a
    // thumb immediately hands control to the corresponding physical stick.
    func gameAxes(dead:Double,mode:GamePadMode = .split) -> Pad {
        var out = self
        // One radial dead zone for each stick, regardless of the input source.
        // Direction comes from position, never finger speed. A stationary
        // thumb must keep its deflection. A centered touch still owns a stick.
        let useLeft=held(0x2000000),useRight=held(0x200000)
        let left = useLeft && mode == .split ? TouchStick.value(leftX,scroll,dead:dead) : TouchStick.value(lx,ly,dead:dead)
        let right:SIMD2<Double>
        if useRight {right=TouchStick.value(px,py,dead:dead)}
        else if useLeft && mode == .bothRight {right=TouchStick.value(leftX,scroll,dead:dead)}
        else {right=TouchStick.value(rx,ry,dead:dead)}
        out.lx=left.x;out.ly=left.y
        out.rx=right.x;out.ry=right.y
        if held(Physical.leftPad.bit) {out.bits |= mode == .split ? Physical.l3.bit:Physical.r3.bit}
        if held(Physical.rightPad.bit) {out.bits |= Physical.r3.bit}
        return out
    }

    // Obelisk passes sticks, face buttons and triggers through Wine. The
    // two touch surfaces arrive separately, so supplement only those.
    func gamePadsOnly(dead:Double,mode:GamePadMode = .split) -> Pad {
        var touch = Pad()
        touch.bits = bits & (0x2200000 | Physical.leftPad.bit | Physical.rightPad.bit | Physical.center.bit)
        touch.leftX=leftX;touch.scroll=scroll;touch.px=px;touch.py=py
        return touch.gameAxes(dead:dead,mode:mode)
    }

    func gameMenuKeys(menu:Int,view:Int,mic:Bool) -> Set<UInt16> {
        var keys=Set<UInt16>()
        if lx < -0.45 || held(Physical.left.bit) {keys.insert(123)}
        if lx > 0.45 || held(Physical.right.bit) {keys.insert(124)}
        if ly < -0.45 || held(Physical.down.bit) {keys.insert(125)}
        if ly > 0.45 || held(Physical.up.bit) {keys.insert(126)}
        if held(Physical.a.bit | Physical.r4.bit) {keys.insert(36)}
        if held(Physical.b.bit | Physical.r5.bit | menu) {keys.insert(53)}
        if held(Physical.x.bit) {keys.insert(15)}
        if held(Physical.y.bit) {keys.insert(14)}
        if held(Physical.lb.bit) {keys.insert(12)}
        if held(Physical.rb.bit) {keys.insert(3)}
        if held(view) {keys.insert(48)}
        if mic {keys.insert(17)}
        return keys
    }

    func gameKeys(ramp:Bool,minecraft:Bool,menu:Int,view:Int,mic:Bool) -> Set<UInt16> {
        var keys=Set<UInt16>()
        if lx < -0.35 {keys.insert(0)}
        if lx > 0.35 {keys.insert(2)}
        if ly > 0.35 {keys.insert(13)}
        if ly < -0.35 {keys.insert(1)}
        let mapping:[(Int,UInt16)] = [
            (1,49),(2,ramp ? 59:minecraft ? 56:53),(4,minecraft ? 14:15),(8,minecraft ? 12:14),
            (0x80000,minecraft ? 23:12),(512,minecraft ? 22:3),(view,ramp ? 9:48),
            (ramp ? 0:menu,53),(32,minecraft ? 56:8),(32768,minecraft ? 59:56),
            (131072,minecraft ? 59:56),(262144,minecraft ? 56:8),
            (1024,21),(2048,20),(4096,19),(8192,18)]
        for (mask,key) in mapping where held(mask) {keys.insert(key)}
        if mic && !minecraft {keys.insert(17)}
        return keys
    }
}
