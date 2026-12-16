import Cocoa

func rejected(_ check:() throws -> Void) {
    do {
        try check()
        preconditionFailure("Invalid profile was accepted")
    } catch {}
}

let suite="SteamController.Profiles."+UUID().uuidString
let d=UserDefaults(suiteName:suite)!
let store=ProfileStore(defaults:d)
let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
defer {
    d.removePersistentDomain(forName:suite)
    try? FileManager.default.removeItem(at:root)
}
let profileURL=root.appendingPathComponent("Couch.controllerprofile")
let backupURL=root.appendingPathComponent("All.controllerbackup")
d.set("never share this",forKey:"privateFixture")
d.set(0x302040,forKey:FocusHighlight.key)
d.set(KeyTheme.oledGlass.rawValue,forKey:"theme")
d.set(true,forKey:"dwell")
d.set(1.32,forKey:"padSpeed")
var b=Bindings()
for mode in Profile.allCases {b.set(.button(.b),for:.r4,in:mode)}
b.set(.extra(.prevSection),for:.lb,in:.ipad)
b.set(.off,for:.rb,in:.board)
b.save(d)
try store.save(name:"Couch")
d.set(1.95,forKey:"padSpeed")
try store.save(name:"Private setup")
let couch=try store.shared("Couch")
try couch.write(to:profileURL)
let shared=try ProfileArchive.read(profileURL)
let text=try String(contentsOf:profileURL,encoding:.utf8)
precondition(!text.contains("privateFixture") && !text.contains("never share this") && !text.contains("Private setup"))
precondition(shared==couch && shared.library==nil)
precondition(shared.current.bindings==b && shared.current.switches["dwell"]==true)
precondition(shared.current.theme == .oledGlass && shared.current.highlightRGB==0x302040)
precondition(shared.current.tuning["padSpeed"]==1.32)
print("PASS   One profile shares all four mappings, accessibility, appearance and tuning with no unrelated settings")
try ProfileStore.exportCurrent(to:backupURL,defaults:d)
let backup=try ProfileArchive.read(backupURL)
let original=try store.backup()
precondition(backup==original && backup.library?.count==2 && backup.current.tuning["padSpeed"]==1.95)
try store.save(name:"Couch")
let undo=try store.undoArchive()
precondition(undo==backup && store.canUndo)
try store.remove("Private setup")
let previous=try store.undoArchive()
precondition(previous.library?.count==2 && store.names==["Couch"])
print("PASS   Private backup round-trip and undo checkpoints before overwrite or removal")
let savedState=try store.backup()
func corrupted(_ key:String, _ value:Any) throws -> Data {
    var file=try JSONSerialization.jsonObject(with:couch.data()) as! [String:Any]
    var current=file["current"] as! [String:Any]
    current[key]=value
    file["current"]=current
    return try JSONSerialization.data(withJSONObject:file)
}
for name in ["","\u{202e}attack","a/b","line\nbreak",String(repeating:"x",count:41)] {
    rejected {try store.save(name:name)}
}
var tuning=couch.current.tuning
tuning["speed"] = -1
rejected {_=try ProfileArchive.decode(corrupted("tuning",tuning))}
var flags=couch.current.switches
flags["launchAgent"]=true
rejected {_=try ProfileArchive.decode(corrupted("switches",flags))}
rejected {_=try ProfileArchive.decode(corrupted("theme","invalid"))}
var unsupported=couch
unsupported.version=2
rejected {_=try unsupported.data()}
rejected {_=try ProfileArchive.decode(Data(repeating:0,count:ProfileArchive.sizeLimit+1))}
rejected {_=try ProfileArchive.decode(Data("{}".utf8))}
try couch.write(to:backupURL)
rejected {_=try ProfileArchive.read(backupURL)}
b.set(.extra(.copy),for:.l4,in:.ipad)
b.save(d)
rejected {try store.save(name:"Invalid")}
savedState.current.bindings.save(d)
let stillSaved=try store.backup()
precondition(savedState==stillSaved)
print("PASS   Invalid formats, names, settings and unsupported actions leave the library intact")
rejected {_=try ProfileArchive.decode(corrupted("unrecognizedCommand","ignored"))}
var applied=[ControllerProfile]()
try store.activate(backup) {applied.append($0)}
precondition(applied==[backup.current] && store.names.count==2)
let beforeRestore=try store.undoArchive()
precondition(beforeRestore==savedState)
try store.activate(beforeRestore) {applied.append($0)}
precondition(applied.last==savedState.current && store.names==["Couch"])
try store.activate(couch) {applied.append($0)}
precondition(applied.last==couch.current && store.names==["Couch"])
rejected {try store.activate(unsupported) {_ in preconditionFailure("Applied invalid backup")}}
print("PASS   Restore applies only validated settings and replaces the saved library only for full backups")
