import Foundation

// Only static keyboard bindings are imported. No console commands, sequences,
// system hotkeys, scripts, links or arbitrary text from Workshop files.
enum GameKey:String,CaseIterable,Codable {
    case A,B,C,D,E,F,G,H,I,J,K,L,M,N,O,P,Q,R,S,T,U,V,W,X,Y,Z
    case one="1",two="2",three="3",four="4",five="5",six="6",seven="7",eight="8",nine="9",zero="0"
    case space="SPACE",tab="TAB",escape="ESCAPE",enter="ENTER",shift="LEFT_SHIFT",control="LEFT_CONTROL"
    case up="UP_ARROW",left="LEFT_ARROW",right="RIGHT_ARROW",down="DOWN_ARROW"
    var code:UInt16 {
        let codes:[UInt16]=[0,11,8,2,14,3,5,4,34,38,40,37,46,45,31,35,12,15,1,17,32,9,13,7,16,6,
                            18,19,20,21,23,22,26,28,25,29,49,48,53,36,56,59,126,123,124,125]
        return codes[Self.allCases.firstIndex(of:self)!]
    }
}

struct SteamLayout {
    let name:String
    let map:[Physical:GameKey]
    private static let allowed:[String:Physical]=[
        "button_a":.a,"button_b":.b,"button_x":.x,"button_y":.y,
        "left_bumper":.lb,"right_bumper":.rb,"button_escape":.start,"button_menu":.select,
        "button_back_left":.l5,"button_back_right":.r5,"button_back_left_upper":.l4,
        "button_back_right_upper":.r4,"dpad_north":.up,"dpad_south":.down,"dpad_east":.right,"dpad_west":.left
    ]
    // VDF permits repeated group names. Retain the group order, then use only
    // active sources in the first preset. Leave unrecognised controls alone.
    static func parse(_ text:String, name:String) -> SteamLayout? {
        guard text.utf8.count <= 524288 else {return nil}
        var tokens=[String]()
        var token="", quoted=false, escaped=false
        for c in text {
            if escaped {token.append(c);escaped=false}
            else if quoted && c=="\\" {escaped=true}
            else if c=="\"" {
                if quoted {tokens.append(token);token=""}
                quoted.toggle()
            } else if quoted {token.append(c)}
            else if c=="{" || c=="}" {tokens.append(String(c))}
        }
        guard !quoted,tokens.first=="controller_mappings" else {return nil}
        var i=0
        func node(_ depth:Int) -> [(String,String)]? {
            guard depth<18, i<tokens.count, tokens[i]=="{" else {return nil}
            i+=1
            var pairs=[(String,String)](), group=0, preset=0
            while i<tokens.count && tokens[i] != "}" {
                var key=tokens[i].lowercased();i+=1
                guard i<tokens.count else {return nil}
                if tokens[i]=="{" {
                    if depth==0 && key=="group" {key+="\(group)";group+=1}
                    if depth==0 && key=="preset" {key+="\(preset)";preset+=1}
                    guard let entries=node(depth+1) else {return nil}
                    for (k,v) in entries {pairs.append((key+"/"+k,v))}
                } else {pairs.append((key,tokens[i]));i+=1}
            }
            guard i<tokens.count else {return nil}
            i+=1
            return pairs
        }
        i=1
        guard let rows=node(0), i==tokens.count else {return nil}
        let table=Dictionary(rows,uniquingKeysWith:{a,_ in a})
        var map=[Physical:GameKey]()
        for (path,value) in rows where path.hasSuffix("/activators/full_press/bindings/binding") {
            let parts=path.components(separatedBy:"/")
            guard parts.count==7, parts[1]=="inputs",let key=allowed[parts[2]],
                  let id=table[parts[0]+"/id"], let source=table["preset0/group_source_bindings/"+id],
                  ["switch active","button_diamond active","dpad active"].contains(source),
                  parts[2].hasPrefix("dpad_") == (source=="dpad active"),
                  value.hasPrefix("key_press "),
                  let raw=value.dropFirst(10).split(separator:",").first,
                  let output=GameKey(rawValue:String(raw).uppercased()), map[key]==nil else {continue}
            map[key]=output
        }
        guard map[.a] != nil, map.count>=3 else {return nil}
        return SteamLayout(name:name,map:map)
    }

    static let steam=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Steam")
    static func read(_ url:URL, name:String) -> SteamLayout? {
        guard let f=try? FileHandle(forReadingFrom:url) else {return nil}
        defer {try? f.close()}
        guard let data=try? f.read(upToCount:524289),let text=String(data:data,encoding:.utf8) else {return nil}
        return parse(text,name:name)
    }
    static func template() -> SteamLayout? {
        for file in ["controller_neptune_wasd","controller_xboxone_wasd","wasd"] {
            let url=steam.appendingPathComponent("Steam.AppBundle/Steam/Contents/MacOS/controller_base/templates/"+file+".vdf")
            if let layout=read(url,name:"Valve WASD") {return layout}
        }
        return nil
    }
    static func downloaded(appID:String) -> SteamLayout? {
        guard UInt64(appID) != nil, !["769","413080"].contains(appID) else {return nil}
        let root=steam.appendingPathComponent("steamapps/common/Steam Controller Configs")
        let users=(try? FileManager.default.contentsOfDirectory(atPath:root.path))?.filter{UInt64($0) != nil} ?? []
        guard users.count==1 else {return nil}
        let folder=root.appendingPathComponent(users[0]+"/config/"+appID)
        let files=(try? FileManager.default.contentsOfDirectory(atPath:folder.path)) ?? []
        for file in files.sorted() where file.hasSuffix(".vdf") && (file.hasPrefix("FX") || file=="controller_triton.vdf") {
            if let l=read(folder.appendingPathComponent(file),name:"Steam "+appID) {return l}
        }
        return nil
    }
    static func appID(path:String,name:String) -> String? {
        let p=path.lowercased()
        if p.contains("hood-warfare-2/") || name.lowercased()=="hood warfare 2" {return "5155360"}
        guard let range=p.range(of:"/steamapps/common/"),
              let folder=p[range.upperBound...].split(separator:"/").first else {return nil}
        let base=URL(fileURLWithPath:String(p[..<range.lowerBound])+"/steamapps")
        let items=(try? FileManager.default.contentsOfDirectory(atPath:base.path)) ?? []
        for file in items where file.hasPrefix("appmanifest_") && file.hasSuffix(".acf") {
            if let data=try? String(contentsOf:base.appendingPathComponent(file),encoding:.utf8),
               data.lowercased().components(separatedBy:"\n").contains(where:{
                let parts=$0.split(separator:"\"")
                return parts.count>=4 && parts[1]=="installdir" && parts[3]==folder
               }) {return String(file.dropFirst(12).dropLast(4))}
        }
        return nil
    }
}
