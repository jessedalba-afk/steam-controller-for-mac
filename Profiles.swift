import SwiftUI
import UniformTypeIdentifiers

// A profile contains only settings that can be changed in the controller UI.
// Never archive the preferences domain, permissions, machine paths or live state.
extension MacDpad: Codable {}
extension IPadDpad: Codable {}
extension PadConfirmation: Codable {}
extension PadFullscreen: Codable {}
extension CrossingEdge: Codable {}
extension CardSwipe: Codable {}
extension Layout: Codable {}
extension KeyTheme: Codable {}

struct ControllerProfile: Codable, Equatable {
    let bindings: Bindings
    let macDpad: MacDpad
    let padDpad: IPadDpad
    let confirmation: PadConfirmation
    let fullscreen: PadFullscreen
    let cardSwipe: CardSwipe
    let edge: CrossingEdge
    let theme: KeyTheme
    let layout: Layout
    let highlightRGB: Int
    let switches: [String:Bool]
    let tuning: [String:Double]

    private typealias Toggle = (path:ReferenceWritableKeyPath<Orbit,Bool>, inverted:Bool, initial:Bool)
    private typealias Slider = (path:ReferenceWritableKeyPath<Orbit,Double>, range:ClosedRange<Double>, initial:Double)
    private static let flags: [String:Toggle] = [
        "disableSteam": (\.steamAuto,true,true), "disableRampage": (\.rampageAuto,true,true),
        "swapMenu": (\.swapMenu,false,false), "dwell": (\.dwell,false,false),
        "reverseScroll": (\.reverseScroll,false,false), "disableCrossing": (\.autoCross,true,true),
        "disablePageGuard": (\.protectPages,true,true), "allowWidgets": (\.guardWidgets,true,true),
        "homeInsteadOfClose": (\.closeWindow,true,true), "manualSwipeV2": (\.swipeInstead,false,false),
        "noTexture": (\.texture,true,true), "compact": (\.compact,false,false),
        "auto": (\.auto,false,true), "dpadOnly": (\.dpadOnly,false,false),
        "fullPads": (\.fullPads,false,false), "twoPadGestures": (\.gestures,false,false),
        "disableShake": (\.shakeEnabled,true,false), "ipadBBack": (\.miniPlayer,true,true)
    ]
    private static let sliders: [String:Slider] = [
        "speed": (\.speed,0.3...2.5,Orbit.defaultStickSpeed),
        "padSpeed": (\.padSpeed,0.3...2.5,Orbit.defaultPadSpeed),
        "scrollSpeed": (\.scrollSpeed,0.3...2.5,1),
        "strength": (\.strength,0...1,0.95), "dead": (\.dead,0.06...0.4,0.17),
        "repeatRate": (\.repeatRate,0.4...1.6,1), "dwellTime": (\.dwellTime,0.35...1.5,0.7),
        "matchedPointerGain": (\.iPadScale,0.2...2.5,Orbit.defaultPadGain),
        "iPadTapDistance": (\.padTapDistance,8...128,96)
    ]

    init(defaults d: UserDefaults) {
        func choice<T:RawRepresentable>(_ key:String, _ fallback:T) -> T where T.RawValue == String {
            d.string(forKey:key).flatMap(T.init(rawValue:)) ?? fallback
        }
        bindings=Bindings.load(d)
        macDpad=choice("macDpad",.items)
        padDpad = .items
        confirmation=choice("padConfirmation",.space)
        fullscreen=PadFullscreen.load(d)
        cardSwipe=CardSwipe.load(d)
        edge=choice("crossingEdge",.right)
        theme=choice("theme",.console)
        layout=choice("layout",.standard)
        highlightRGB=d.object(forKey:FocusHighlight.key) as? Int ?? 0xffffff
        var flags=[String:Bool](), values=[String:Double]()
        for (name,rule) in Self.flags {
            flags[name]=d.object(forKey:name) as? Bool ?? (rule.initial != rule.inverted)
        }
        for (name,rule) in Self.sliders {
            let x=d.object(forKey:name) as? Double ?? rule.initial
            values[name]=rule.range.contains(x) ? x:rule.initial
        }
        switches=flags
        tuning=values
    }

    func validate() throws {
        guard (0...0xffffff).contains(highlightRGB), switches.keys.sorted()==Self.flags.keys.sorted(),
              tuning.count==Self.sliders.count else { throw ProfileError.invalid }
        for (name,value) in tuning {
            guard value.isFinite, Self.sliders[name]?.range.contains(value)==true else {throw ProfileError.invalid}
        }
        for (mode,changes) in bindings.changes {
            for action in changes.values {
                if case .gameKey=action, mode != .game {throw ProfileError.invalid}
                if case .extra(let shortcut)=action, !Extra.options(mode).contains(shortcut) {
                    throw ProfileError.invalid
                }
            }
        }
    }

    @MainActor fileprivate func apply(to o:Orbit) {
        // Reset the held inputs via the normal bindings setter before changing
        // gesture options. It also waits for physical buttons to be released.
        o.bindings=bindings
        o.macDpad=macDpad
        o.padConfirmation=confirmation
        o.padFullscreen=fullscreen
        o.cardSwipe=cardSwipe
        o.crossingEdge=edge
        o.theme=theme
        o.layout=layout
        o.highlight=NSColor(srgbRed:CGFloat(highlightRGB>>16 & 255)/255,
                            green:CGFloat(highlightRGB>>8 & 255)/255,
                            blue:CGFloat(highlightRGB & 255)/255,alpha:1)
        for (name,rule) in Self.flags {
            if let value=switches[name] {o[keyPath:rule.path]=value != rule.inverted}
        }
        for (name,rule) in Self.sliders {
            if let value=tuning[name] {o[keyPath:rule.path]=value}
        }
    }
}

enum ProfileError: LocalizedError {
    case invalid, name, limit, unavailable
    var errorDescription:String? {
        switch self {
        case .invalid:return "This file is invalid or from an unsupported version. Your settings are unchanged."
        case .name:return "Use a name of up to 40 characters without slashes or line breaks."
        case .limit:return "You can save up to 20 profiles. Remove one before adding another."
        case .unavailable:return "This profile is no longer available."
        }
    }
}

struct ProfileArchive: Codable, Equatable {
    var version=1
    var name:String
    let current:ControllerProfile
    // A shared file deliberately omits the library, including profile names.
    var library:[String:ControllerProfile]?
    static let sizeLimit=512*1024
    static func checkName(_ name:String) throws {
        guard !name.isEmpty, name.count<=40, name.utf8.count<=160,
              name==name.trimmingCharacters(in:.whitespacesAndNewlines),
              name.rangeOfCharacter(from:.controlCharacters.union(.newlines).union(CharacterSet(charactersIn:"/:\\")))==nil
        else {throw ProfileError.name}
    }
    func validate() throws {
        guard version==1 else {throw ProfileError.invalid}
        try Self.checkName(name)
        try current.validate()
        if let library {
            guard library.count<=20 else {throw ProfileError.limit}
            for (label,profile) in library {
                try Self.checkName(label)
                try profile.validate()
            }
        }
    }
    func data() throws -> Data {
        try validate()
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.sortedKeys]
        let result=try encoder.encode(self)
        guard result.count<=Self.sizeLimit else {throw ProfileError.invalid}
        return result
    }
    static func decode(_ data:Data) throws -> Self {
        guard data.count<=sizeLimit, let archive=try? JSONDecoder().decode(Self.self,from:data),
              let json=try? JSONSerialization.jsonObject(with:data) as? [String:Any],
              Set(json.keys).isSubset(of:["version","name","current","library"]) else {throw ProfileError.invalid}
        // Codable ignores extra keys. Reject unknown settings instead of
        // silently discarding data on a later share or restore.
        let expected=Set(["bindings","macDpad","padDpad","confirmation","fullscreen","cardSwipe",
                          "edge","theme","layout","highlightRGB","switches","tuning"])
        func check(_ item:Any?) throws {
            guard let row=item as? [String:Any], Set(row.keys)==expected,
                  let map=row["bindings"] as? [String:Any], Set(map.keys)==["changes"] else {throw ProfileError.invalid}
        }
        try check(json["current"])
        if let library=json["library"] as? [String:Any] {
            for item in library.values {try check(item)}
        }
        try archive.validate()
        return archive
    }
    static func read(_ url:URL) throws -> Self {
        guard url.isFileURL, try url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile==true else {throw ProfileError.invalid}
        let file=try FileHandle(forReadingFrom:url)
        defer {try? file.close()}
        let result=try decode(file.read(upToCount:sizeLimit+1) ?? Data())
        guard url.pathExtension.lowercased()==result.fileExtension else {throw ProfileError.invalid}
        return result
    }
    var fileExtension:String { library == nil ? "controllerprofile":"controllerbackup" }
    func write(to url:URL) throws {try data().write(to:url,options:.atomic)}
}

struct ProfileStore {
    let defaults:UserDefaults
    private static let key="controllerProfiles.library.v1"
    // Store both the library and the previous state with one preference write.
    private struct Shelf:Codable {
        var profiles=[String:ControllerProfile]()
        var undo:ProfileArchive?
    }
    private func shelf() throws -> Shelf {
        guard let data=defaults.data(forKey:Self.key) else {return Shelf()}
        guard let value=try? JSONDecoder().decode(Shelf.self,from:data) else {throw ProfileError.invalid}
        return value
    }
    init(defaults:UserDefaults = .standard) {self.defaults=defaults}
    var canUndo:Bool {(try? shelf().undo) != nil}
    var names:[String] { (try? shelf().profiles.keys.sorted()) ?? [] }
    func backup() throws -> ProfileArchive {
        let full=ProfileArchive(name:"Backup",current:ControllerProfile(defaults:defaults),library:try shelf().profiles)
        try full.validate()
        return full
    }
    static func exportCurrent(to url:URL,defaults:UserDefaults = .standard) throws {
        try ProfileStore(defaults:defaults).backup().write(to:url)
    }
    func shared(_ name:String) throws -> ProfileArchive {
        guard let profile=try shelf().profiles[name] else {throw ProfileError.unavailable}
        return ProfileArchive(name:name,current:profile,library:nil)
    }
    // Validate an entire change before staging it. Saving a share never applies
    // its button assignments until the user chooses to use the profile.
    private func commit(_ next:ProfileArchive, replacing old:ProfileArchive) throws {
        guard let profiles=next.library else {throw ProfileError.invalid}
        _=try next.data()
        _=try old.data()
        let data=try JSONEncoder().encode(Shelf(profiles:profiles,undo:old))
        defaults.set(data,forKey:Self.key)
    }
    func save(name:String,profile:ControllerProfile?=nil) throws {
        try ProfileArchive.checkName(name)
        let old=try backup()
        var next=old
        next.library?[name]=profile ?? old.current
        try commit(next,replacing:old)
    }
    func remove(_ name:String) throws {
        let old=try backup()
        var next=old
        guard next.library?.removeValue(forKey:name) != nil else {throw ProfileError.unavailable}
        try commit(next,replacing:old)
    }
    func undoArchive() throws -> ProfileArchive {
        guard let old=try shelf().undo else {throw ProfileError.unavailable}
        try old.validate()
        return old
    }
    func activate(_ archive:ProfileArchive, applying:(ControllerProfile)->Void) throws {
        try archive.validate()
        let old=try backup()
        var next=archive
        if next.library==nil {next.library=old.library}
        try commit(next,replacing:old)
        applying(next.current)
    }
    @MainActor func use(_ archive:ProfileArchive,on o:Orbit) throws {
        try activate(archive) {$0.apply(to:o)}
    }
}

struct ProfileTools:View {
    @ObservedObject var o:Orbit
    @State private var name=""
    @State private var notice=""
    @State private var saved:[String]=ProfileStore().names
    @State private var canUndo=ProfileStore().canUndo
    private let store=ProfileStore()
    private var title:String {name.trimmingCharacters(in:.whitespacesAndNewlines)}

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Keep setups for different games or devices. Each saves all four button maps, typing, pointer, iPad and feedback settings.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                TextField("Profile name",text:$name)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("New profile name")
                Button("Save current") {saveCurrent()}.disabled(title.isEmpty)
            }
            ForEach(saved,id:\.self) { label in
                HStack {
                    Text(label).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Use") {
                        perform {
                            try store.use(store.shared(label),on:o)
                            notice="Using “"+label+"”."
                        }
                    }.accessibilityLabel("Use "+label)
                    Button("Export…") {perform {try write(store.shared(label))}}
                        .accessibilityLabel("Export "+label)
                    Menu {
                        Button("Replace with current settings") {saveCurrent(as:label)}
                        Button("Remove",role:.destructive) {
                            perform {
                                try store.remove(label)
                                notice="Removed “"+label+"”."
                            }
                        }
                    } label:{Image(systemName:"ellipsis.circle")}
                        .menuStyle(.borderlessButton).menuIndicator(.hidden)
                        .fixedSize().accessibilityLabel("Manage "+label)
                }
            }
            Divider()
            HStack {
                Button("Import or restore…") {perform {try open()}}
                Button("Back up all…") {perform {try write(store.backup())}}
                Spacer()
                Button("Undo") {
                    perform {
                        let previous=try store.undoArchive()
                        guard confirm("Restore the previous setup?","This restores your settings and saved profiles from before the last profile change.","Restore") else {return}
                        try store.use(previous,on:o)
                        notice="Previous setup restored."
                    }
                }.disabled(!canUndo)
                    .help("Restore settings and profiles from before the last profile change")
            }
            Text("Export shares one saved profile. A private backup includes your current settings and every saved profile.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if !notice.isEmpty {
                Text(notice).font(.callout.weight(.medium)).fixedSize(horizontal:false,vertical:true)
            }
        }.buttonStyle(.bordered).tint(Color(white:0.43)).controlSize(.regular)
    }

    private func perform(_ work:() throws -> Void) {
        notice=""
        do {try work()} catch {notice=error.localizedDescription}
        saved=store.names
        canUndo=store.canUndo
    }
    private func confirm(_ title:String,_ body:String,_ action:String) -> Bool {
        let alert=NSAlert()
        alert.messageText=title
        alert.informativeText=body
        alert.addButton(withTitle:action)
        alert.addButton(withTitle:"Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }
    private func saveCurrent(as existing:String?=nil) {
        let label=existing ?? title
        perform {
            if saved.contains(label) && !confirm("Replace “"+label+"”?","The saved profile will be replaced with your current settings.","Replace") {return}
            try store.save(name:label)
            if existing==nil {name=""}
            notice="Saved “"+label+"”."
        }
    }
    private func write(_ archive:ProfileArchive) throws {
        let panel=NSSavePanel()
        let shared=archive.library==nil
        panel.title=shared ? "Export one profile":"Back up settings and profiles"
        panel.nameFieldStringValue=(shared ? archive.name:"Steam Controller Backup")+"."+archive.fileExtension
        if let type=UTType(filenameExtension:archive.fileExtension) {panel.allowedContentTypes=[type]}
        guard panel.runModal() == .OK,let url=panel.url else {return}
        guard url.pathExtension.lowercased()==archive.fileExtension else {throw ProfileError.invalid}
        try archive.write(to:url)
        notice="Saved "+url.lastPathComponent+"."
    }
    private func open() throws {
        let panel=NSOpenPanel()
        panel.title="Import a profile or restore a backup"
        panel.allowsMultipleSelection=false
        panel.canChooseDirectories=false
        panel.allowedContentTypes=["controllerprofile","controllerbackup"].compactMap{UTType(filenameExtension:$0)}
        guard panel.runModal() == .OK,let url=panel.url else {return}
        let archive=try ProfileArchive.read(url)
        if let library=archive.library {
            guard confirm("Restore this backup?","This replaces your settings and library with the backup and its \(library.count) saved profiles. You can undo this change.","Restore") else {return}
            try store.use(archive,on:o)
            notice="Backup restored."
        } else {
            let label=archive.name
            if saved.contains(label) && !confirm("Replace “"+label+"”?","This replaces the saved profile only. Your current settings stay active.","Replace") {return}
            try store.save(name:label,profile:archive.current)
            notice="Imported “"+label+"”. Choose Use to activate it."
        }
    }
}
