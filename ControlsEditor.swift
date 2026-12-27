import SwiftUI

struct ControlsEditor:View {
    @ObservedObject var o:Orbit
    @State private var profile:Profile
    init(o:Orbit) {
        self.o=o
        _profile=State(initialValue:o.layer == .ipad || (o.layer == .desk && o.iPadTarget) ? .ipad:.mac)
    }
    @State private var filter=""
    @State private var history:[Bindings]=[]
    @State private var customizedOnly=false

    private let groups:[(title:String,icon:String,buttons:[Physical])] = [
        ("Face buttons","circle.grid.cross",[.a,.b,.x,.y]),
        ("Rear buttons","rectangle.split.2x2",[.l4,.l5,.r4,.r5]),
        ("Center buttons","ellipsis.circle",[.start,.select,.steam,.center]),
        ("Shoulders & triggers","gamecontroller",[.lb,.rb,.lt,.rt]),
        ("Sticks & trackpads","hand.tap",[.l3,.r3,.leftPad,.rightPad]),
        ("D-pad","dpad",[.up,.down,.left,.right])
    ]
    private var changes:[Physical:BindingAction] {o.bindings.changes[profile] ?? [:]}
    private var query:String {filter.trimmingCharacters(in:.whitespacesAndNewlines)}
    private func title(_ b:Physical)->String {o.assignmentTitle(b,in:profile) ?? b.title(profile)}

    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            Picker("Button profile",selection:$profile) {
                ForEach(Profile.allCases,id:\.self) { p in
                    Label(p.rawValue,systemImage:p.symbol).tag(p)
                }
            }.labelsHidden().pickerStyle(.segmented).tint(guideAccent.opacity(0.32)).controlSize(.large)
            .frame(maxWidth:.infinity)
            .onChange(of:profile) {_,_ in
                filter=""
                history=[]
                customizedOnly=false
            }
            if (profile == .mac || profile == .ipad) && query.isEmpty && !customizedOnly {navigation}
            if profile == .game {
                GuideNote("Your bindings override Steam layouts. Steam always releases the game. Choose a keyboard key to hold it while a button is down.")
            }
            tools
            let matches=groups.filter{!buttons(in:$0).isEmpty}
            if matches.isEmpty {
                VStack(spacing:10) {
                    Image(systemName:"magnifyingglass").font(.title2).foregroundStyle(.secondary)
                    Text("No matching buttons in "+profile.rawValue).font(.headline)
                    Button("Show all buttons"){filter="";customizedOnly=false}.buttonStyle(.link)
                }.padding(.vertical,28).frame(maxWidth:.infinity)
            } else {
                ForEach(matches.indices,id:\.self){i in
                    let group=matches[i]
                    GuideGroup(group.title,icon:group.icon) {
                        let list=buttons(in:group)
                        VStack(spacing:0) {
                            ForEach(list,id:\.self){b in
                                if b != list.first {Divider()}
                                row(b).padding(.vertical,8)
                            }
                        }.padding(.vertical,-7)
                    }
                }
            }
            Label("Changes save automatically. Press Steam to leave a game.",systemImage:"checkmark.circle")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private var navigation:some View {
        GuideCard {
            HStack {
                Label("D-pad navigation",systemImage:"dpad.fill").font(.headline)
                Spacer()
                if profile == .mac {
                    Picker("Mac navigation",selection:$o.macDpad) {
                        ForEach(MacDpad.allCases,id:\.self) {Text($0.rawValue).tag($0)}
                    }.labelsHidden().pickerStyle(.segmented).tint(guideAccent.opacity(0.32)).frame(width:264)
                } else {
                    Text("Full Keyboard Access").foregroundStyle(.secondary)
                }
            }
            Text(hint).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
    private var hint:String {
        if profile == .mac {
            return o.macDpad == .items ? "Move between items near the pointer. Hold ← for the sidebar or → to return. A selects.":"Send arrow keys to the active app. Press A for Return."
        }
        return "Tap to move the outline. A selects. Hold ← or → to change sections. Y advances one section."
    }

    private var tools:some View {
        HStack(spacing:12) {
            HStack(spacing:7) {
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField("Find a button or action",text:$filter).textFieldStyle(.plain)
                if !filter.isEmpty {
                    Button {filter=""} label:{Image(systemName:"xmark.circle.fill")}
                        .buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }.padding(.horizontal,10).frame(height:33).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:9))
            if !changes.isEmpty || customizedOnly {
                Button {customizedOnly.toggle()} label:{
                    Label("Changed (\(changes.count))",systemImage:customizedOnly ? "line.3.horizontal.decrease.circle.fill":"line.3.horizontal.decrease.circle")
                        .foregroundStyle(customizedOnly ? guideAccent:Color.primary)
                }.buttonStyle(.plain).help("Show only customized buttons")
            }
            if !history.isEmpty {
                Button {if let previous=history.popLast() {o.bindings=previous}} label:{Label("Undo",systemImage:"arrow.uturn.backward")}
                    .buttonStyle(.plain).foregroundStyle(guideAccent)
            }
            Button("Reset "+profile.rawValue) {
                remember()
                o.bindings.reset(profile)
                customizedOnly=false
            }.disabled(changes.isEmpty).help("Restore every default button in this profile")
        }.font(.system(size:13,weight:.medium))
    }
    private func buttons(in group:(title:String,icon:String,buttons:[Physical]))->[Physical] {
        group.buttons.filter { b in
            if customizedOnly && changes[b]==nil {return false}
            let text=[group.title,b.name,b.rawValue,title(b),b.title(profile)].joined(separator:" ")
            return query.isEmpty || text.localizedCaseInsensitiveContains(query)
        }
    }
    private func remember() {
        if history.count>=30 {history.removeFirst()}
        history.append(o.bindings)
    }
    private func assign(_ b:Physical,_ action:BindingAction?) {
        let before=o.bindings
        remember()
        o.rebind(b,to:action,in:profile)
        if before==o.bindings {_ = history.popLast()}
        if changes.isEmpty {customizedOnly=false}
    }

    private func row(_ b:Physical)->some View {
        let custom=changes[b] != nil
        return HStack(spacing:10) {
            KeyToken(b.name)
            Spacer(minLength:4)
            if custom {
                Button {assign(b,nil)} label:{Image(systemName:"arrow.counterclockwise").frame(width:24,height:24)}
                    .buttonStyle(.plain).foregroundStyle(guideAccent).help("Restore default for "+b.name).accessibilityLabel("Reset "+b.name)
            }
            Menu {
                Button("Use default"){assign(b,nil)}.disabled(!custom)
                Button("Unassigned"){assign(b,.off)}
                if profile == .game {
                    Menu("Keyboard key") {
                        ForEach(GameKey.allCases,id:\.self) {key in
                            Button(key.rawValue){assign(b,.gameKey(key))}
                        }
                    }
                }
                Divider()
                ForEach(destinations.indices,id:\.self) {i in
                    let group=destinations[i]
                    Section(group.0) {
                        ForEach(group.1,id:\.self) {target in
                            Button(target.title(profile)){assign(b,.button(target))}
                        }
                    }
                }
                let extra=Extra.options(profile).filter{e in !Physical.allCases.contains{$0.title(profile)==e.rawValue}}
                if !extra.isEmpty {
                    Section("More actions") {
                        ForEach(extra,id:\.self) {action in
                            Button(action.rawValue){assign(b,.extra(action))}
                        }
                    }
                }
            } label:{
                HStack(spacing:8) {
                    Text(title(b)).lineLimit(1).minimumScaleFactor(0.82)
                    Spacer(minLength:2)
                    Image(systemName:"chevron.up.chevron.down").font(.system(size:10,weight:.semibold)).foregroundStyle(.secondary)
                }.padding(.horizontal,10).frame(width:246,height:30)
                    .foregroundStyle(custom ? guideAccent:Color.white.opacity(0.92))
                    .background(custom ? guideAccent.opacity(0.16):Color.white.opacity(0.065),in:RoundedRectangle(cornerRadius:8))
                    .contentShape(Rectangle())
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .disabled(profile == .game && b == .steam)
                .accessibilityLabel("Assign "+b.name).accessibilityValue(title(b))
        }
    }

    // Group choices by task. Show a shared action only once, even when
    // multiple physical controls offer it by default.
    private var destinations:[(String,[Physical])] {
        let groups:[(String,[Physical])]
        switch profile {
        case .mac,.ipad:
            groups=[
                ("Pointer and selection",[.a,.b,.l3,.r3,.lt,.rt,.leftPad,.rightPad]),
                ("Navigation",[.l4,.l5,.lb,.rb,.up,.down,.left,.right]),
                ("Typing and playback",[.x,.y,.center,.start,.select,.steam])
            ]
        case .board:
            groups=[
                ("Typing",[.a,.x,.y,.start,.select,.lb,.rb,.l3,.r3,.l4,.l5,.center]),
                ("Selection",[.leftPad,.rightPad,.lt,.rt,.up,.down,.left,.right]),
                ("System",[.b,.steam])
            ]
        case .game:
            groups=[
                ("Gameplay",[.a,.b,.x,.y,.lb,.rb,.l3,.r3,.l4,.l5,.up,.right,.down,.left,.select,.start]),
                ("Pointer and system",[.lt,.rt,.leftPad,.rightPad,.center])
            ]
        }
        var seen=Set<String>()
        return groups.map {($0.0,$0.1.filter {seen.insert($0.title(profile)).inserted})}
    }
}
