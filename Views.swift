import IOKit.hid
import SwiftUI
import GameController
import ServiceManagement

let guideAccent = Color(red:0.41,green:0.82,blue:1.0)
// Distinguish simultaneous touches by color as well as L/R labels.
private let leftColor = Color(red:0.55,green:0.75,blue:1)
private let rightColor = Color(red:1,green:0.76,blue:0.42)
struct Thumb:View {
    let left:Bool
    var body:some View {
        Text(left ? "L":"R").font(.system(size:14,weight:.heavy,design:.rounded))
            .foregroundStyle(.black).frame(width:21,height:21)
            .background(left ? leftColor:rightColor,in:Circle())
    }
}

struct Prompt:View {
    let key:String, label:String
    var body:some View {
        HStack(spacing:7) {
            let face=key.count==1
            Text(key).font(.system(size:14,weight:.semibold))
                .frame(width:face ? 24:35,height:24)
                .overlay(RoundedRectangle(cornerRadius:face ? 12:5).strokeBorder(.primary.opacity(0.55),lineWidth:1.3))
            Text(label).font(.system(size:16,weight:.medium)).lineLimit(1).minimumScaleFactor(0.76)
        }
    }
}

struct Deck:View {
    @ObservedObject var o:Orbit
    var preview = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    // NSPanel is clear and nonactivating. Sample the desktop behind it even
    // when the app receiving keyboard input is the active application.
    private struct Backdrop:NSViewRepresentable {
        let light:Bool
        final class Glass:NSVisualEffectView {
            override func hitTest(_ point:NSPoint) -> NSView? {nil}
        }
        func makeNSView(context:Context) -> Glass {
            let view=Glass()
            view.state = .active
            view.blendingMode = .behindWindow
            view.setAccessibilityElement(false)
            // Use a stretchable native mask so the blur also respects the
            // rounded corners in compact mode. Never mask the buttons.
            let mask=NSImage(size:NSSize(width:44,height:44),flipped:false) {bounds in
                NSColor.black.setFill()
                NSBezierPath(roundedRect:bounds,xRadius:20,yRadius:20).fill()
                return true
            }
            mask.capInsets=NSEdgeInsets(top:21,left:21,bottom:21,right:21)
            mask.resizingMode = .stretch
            view.maskImage=mask
            return view
        }
        func updateNSView(_ view:Glass,context:Context) {
            let material:NSVisualEffectView.Material=light ? .underWindowBackground:.hudWindow
            guard view.material != material else {return}
            view.appearance=NSAppearance(named:light ? .aqua:.darkAqua)
            view.material=material
            view.alphaValue=light ? 0.58:0.66
        }
    }
    @ViewBuilder private func backing(_ style:KeyTheme) -> some View {
        let outline=RoundedRectangle(cornerRadius:20,style:.circular)
        if style.isGlass && !reduceTransparency && contrast != .increased {
            ZStack {
                if preview {
                    // The in-app preview has an opaque window behind it.
                    outline.fill(LinearGradient(colors:[Color(white:0.58),Color(white:0.12),Color(white:0.42)],startPoint:.topLeading,endPoint:.bottomTrailing))
                    outline.fill(style.panel.opacity(0.32))
                } else {
                    Backdrop(light:style.light)
                }
                // Keep the legends readable over a busy image, with more
                // transparency in the spaces between the keycaps.
                let tint=style.panel
                let edge=tint.opacity(style.light ? 0.84:0.81)
                let center=tint.opacity(style.light ? 0.46:0.43)
                outline.fill(LinearGradient(stops:[
                    .init(color:edge,location:0.10),.init(color:center,location:0.19),
                    .init(color:center,location:0.81),.init(color:edge,location:0.90)
                ],startPoint:.top,endPoint:.bottom))
                outline.strokeBorder(LinearGradient(colors:[.white.opacity(0.65),.white.opacity(0.12),style.highlight.opacity(0.32)],
                    startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1)
            }
        } else {
            RoundedRectangle(cornerRadius:style.isGlass ? 20:14).fill(style.gradient)
                .overlay(RoundedRectangle(cornerRadius:style.isGlass ? 20:14).stroke(.white.opacity(0.14)))
        }
    }
    private func hint(_ button:Physical,_ fallback:String)->String {
        if o.layer == .hub && !preview {return fallback}
        return o.assignmentTitle(button,in:.board) ?? fallback
    }
    private var topHint:String {
        let action=hint(.start,"Enter")
        let caps=o.assignmentTitle(.l3,in:.board) == nil && o.assignmentTitle(.r3,in:.board) == nil
        return "Start  "+action+(caps ? "   •   L3 / R3  Caps":"")
    }
    var body:some View {
        let hub = o.layer == .hub && !preview
        let style = o.theme
        let grid = preview ? o.keyboardGrid : o.grid
        let browsing = !preview && !hub && o.addressBrowser != nil
        VStack(spacing:0) {
            HStack(spacing:12) {
                Image(systemName:hub ? "square.grid.2x2.fill":"keyboard").foregroundStyle(style.light ? Color(white:0.23):Color.white)
                Text(hub ? "Quick launch" : browsing ? "Address or search":"Keyboard").fontWeight(.semibold)
                if !hub && o.caps {
                    Label("CAPS",systemImage:"capslock.fill")
                        .font(.system(size:13,weight:.bold))
                        .padding(.horizontal,8).padding(.vertical,4)
                        .foregroundStyle(style.light ? Color.white:.black)
                        .background(style.highlight,in:Capsule())
                }
                Spacer()
                if !hub {
                    if o.usingPads {
                        Thumb(left:true)
                        Thumb(left:false)
                        Text(o.dwell ? "Rest to type" : "Click either pad to type").font(.system(size:16,weight:.medium))
                    } else {
                        Label("D-pad",systemImage:"dpad.fill").foregroundStyle(style.highlight)
                        Text(o.dpadOnly ? "A / R4 to type" : "Rest on either pad for 0.4 s")
                            .font(.system(size:16,weight:.medium))
                            .overlay(alignment:.bottom) {
                                if o.returnProgress > 0 {
                                    ProgressView(value:o.returnProgress).tint(style.highlight)
                                        .offset(y:9).accessibilityLabel("Switch to trackpads")
                                }
                            }
                    }
                    Spacer()
                    Divider().frame(height:19)
                    Text(browsing ? "D-pad to navigate   •   Start to go":topHint).lineLimit(1).minimumScaleFactor(0.8).font(.system(size:16,weight:.medium))
                        .foregroundStyle(style.isGlass ? style.ink.opacity(0.87):Color.secondary)
                }
                Button {o.change(o.returnLayer)} label:{
                    Image(systemName:"xmark.circle.fill").font(.system(size:22)).foregroundStyle(style.ink.opacity(0.72))
                }.buttonStyle(.plain).help("Close").accessibilityLabel("Close overlay")
            }.font(.system(size:21)).frame(height:55)
            if browsing {
                HStack(spacing:7) {
                    Label("Sites",systemImage:"arrow.up").font(.system(size:15,weight:.medium))
                        .accessibilityLabel("Up from the number row for sites")
                    ForEach(Orbit.sites.indices,id:\.self) { i in
                        let active=o.siteIndex==i
                        Button {o.openSite(i)} label:{
                            Text(Orbit.sites[i].0).font(.system(size:17,weight:.semibold))
                                .frame(maxWidth:.infinity,minHeight:36)
                                .foregroundStyle(active ? (style.light ? .white:.black):style.ink)
                                .background(active ? style.highlight:style.key,in:RoundedRectangle(cornerRadius:9))
                        }.buttonStyle(.plain)
                    }
                }.padding(.bottom,8)
            }
            GeometryReader { proxy in
                VStack(spacing:7) {
                    ForEach(grid.indices,id:\.self) { i in
                        let line = grid[i]
                        let split = !hub && o.layout == .split && i < 4
                        let unit = (proxy.size.width+7-(split ? 29:0))/(hub ? 4 : 10)
                        HStack(spacing:7) {
                            ForEach(line.indices,id:\.self) { j in
                                if split && j == 5 {Color.clear.frame(width:22,height:1)}
                                let width = hub ? 1.0 : Orbit.keyboardWidths(i)[j]
                                Tile(o:o,s:line[j],i:i,j:j,hub:hub)
                                    .frame(width:max(1,unit*width-7),height:max(1,(proxy.size.height-28)/5))
                                    .overlay {
                                        if style.isGlass {
                                            RoundedRectangle(cornerRadius:style.radius)
                                                .strokeBorder(style.ink.opacity(0.13),lineWidth:1)
                                                .allowsHitTesting(false)
                                        }
                                    }
                            }
                        }
                    }
                }
            }
            HStack(spacing:22) {
                Prompt(key:"A",label:hint(.a,"Select"))
                Prompt(key:"B",label:hint(.b,"Back"))
                Spacer()
                if !hub {
                    Prompt(key:"X",label:hint(.x,"Backspace"))
                    Prompt(key:"Y",label:hint(.y,"Space"))
                    Prompt(key:"LB",label:hint(.lb,"Shift"))
                    Prompt(key:"RB",label:hint(.rb,"Symbols"))
                } else {Text("Either stick to move  ·  Click to open").foregroundStyle(.secondary)}
            }.frame(height:58)
        }
        .padding(.horizontal,23)
        .background {backing(style).allowsHitTesting(false).accessibilityHidden(true)}
        .foregroundStyle(style.ink).environment(\.colorScheme,style.light ? .light:.dark)
    }
}
struct Tile:View {
    @ObservedObject var o:Orbit
    let s:String, i:Int,j:Int,hub:Bool
    @State private var hover = false
    var body:some View {
        let style = o.theme
        let spot = Orbit.KeySpot(row:i,col:j)
        let dual = !hub && o.usingPads
        let l = dual && o.leftSpot == spot
        let r = dual && o.rightSpot == spot
        let on = o.row == i && o.col == j && !dual && o.siteIndex == nil
        let accent:Color = l && r ? style.ink : l ? (style.light ? .blue:leftColor) : r ? (style.light ? .brown:rightColor) : .clear
        let icon = ["⌫":"delete.left","Return":"return","⇧":"shift","⇧ ON":"shift.fill","Space":"space"][s]
        Button {o.select(s)} label:{
            HStack(spacing:10) {
                if hub {Image(systemName:icons[i*4+j]).foregroundStyle(on ? (style.light ? .white:.black) : style.highlight)}
                if let icon { Image(systemName:icon) }
                if icon == nil || s == "Space" {Text(s).lineLimit(1).minimumScaleFactor(0.65)}
            }
            .font(.system(size:hub ? 19 : i == 4 ? 20:28,weight:style == .contrast ? .bold : hub || i == 4 ? .medium:.regular,design:style.font))
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .foregroundStyle(on ? (style.light ? .white : .black) : style.ink)
            .background(on ? style.highlight : hover ? style.highlight.opacity(0.33) : style.key.opacity(i == 4 && !hub ? 0.72 : 1),in:RoundedRectangle(cornerRadius:style.radius))
            .overlay(RoundedRectangle(cornerRadius:style.radius).fill(accent.opacity(0.14)))
            .overlay(RoundedRectangle(cornerRadius:style.radius+1).inset(by:-1).stroke(on ? style.ink : (style == .contrast && !l && !r ? .white.opacity(0.68):accent),lineWidth:style == .contrast && !on && !l && !r ? 1:3))
            .overlay(alignment:.topLeading) {if l {Thumb(left:true).offset(x:3,y:3)}}
            .overlay(alignment:.topTrailing) {if r {Thumb(left:false).offset(x:-3,y:3)}}
            .overlay(alignment:.bottom) {if l || r {ProgressView(value:max(l ? o.progress[0]:0,r ? o.progress[1]:0)).tint(accent).padding(.horizontal,7).opacity((l && o.progress[0]>0) || (r && o.progress[1]>0) ? 1:0)}}
            .scaleEffect(o.feedback == s ? 0.93 : 1)
            .animation(.easeOut(duration:0.09),value:o.feedback == s)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover{hover = $0}.accessibilityLabel(s)
    }
}

enum GuideColors {
    static let background = Color(red:0.055,green:0.074,blue:0.103)
    static let sidebar = Color(red:0.043,green:0.057,blue:0.083)
    static let panel = Color(red:0.105,green:0.133,blue:0.178)
    static let secondary = Color(red:0.672,green:0.735,blue:0.813)
    static let border = Color.white.opacity(0.105)
    static let cool = Color(red:0.64,green:0.60,blue:1)
}

struct GuideCard<Content:View>:View {
    private let content:Content
    init(@ViewBuilder content:()->Content) {self.content=content()}
    var body:some View {
        VStack(alignment:.leading,spacing:14) {content}
            .frame(maxWidth:.infinity,alignment:.leading)
            .padding(18)
            .background(LinearGradient(colors:[GuideColors.panel,GuideColors.panel.opacity(0.72)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:14,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:14,style:.continuous).strokeBorder(GuideColors.border))
    }
}

struct GuideGroup<Content:View>:View {
    let title:String
    let icon:String?
    private let content:Content
    init(_ title:String,icon:String? = nil,@ViewBuilder content:()->Content) {
        self.title=title;self.icon=icon;self.content=content()
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:7) {
                if let icon {Image(systemName:icon).foregroundStyle(guideAccent)}
                Text(title)
            }.font(.system(size:15,weight:.semibold)).accessibilityAddTraits(.isHeader)
            GuideCard {content}
        }
    }
}

private struct GuideButton:ButtonStyle {
    var primary=false
    @Environment(\.isEnabled) var enabled
    @State private var hover=false
    func makeBody(configuration:Configuration)->some View {
        configuration.label
            .font(.system(size:13,weight:.semibold))
            .padding(.horizontal,13)
            .frame(height:33)
            .foregroundStyle(primary ? GuideColors.sidebar:Color.white)
            .background(primary ? guideAccent:Color.white.opacity(hover ? 0.15:0.085),in:RoundedRectangle(cornerRadius:8,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:8,style:.continuous).strokeBorder(primary ? .clear:GuideColors.border))
            .brightness(primary && hover ? 0.07:0)
            .opacity(!enabled ? 0.43:(configuration.isPressed ? 0.74:1))
            .contentShape(Rectangle())
            .onHover{hover=$0}
    }
}

struct GuideNote:View {
    let text:String
    init(_ text:String) {self.text=text}
    var body:some View {
        Text(text)
            .font(.system(size:13))
            .foregroundStyle(GuideColors.secondary)
            .lineSpacing(2)
            .fixedSize(horizontal:false,vertical:true)
    }
}

struct KeyToken:View {
    let name:String
    init(_ name:String) {self.name=name}
    var body:some View {
        let face=["A","B","X","Y"].contains(name)
        let shape=RoundedRectangle(cornerRadius:face ? 12.5:6,style:.circular)
        Text(name).font(.system(size:12,weight:.semibold))
            .padding(.horizontal,face ? 0:8)
            .frame(minWidth:25,minHeight:25)
            .foregroundStyle(face ? GuideColors.sidebar:guideAccent)
            .background(face ? guideAccent:Color.white.opacity(0.07),in:shape)
            .overlay(shape.strokeBorder(.white.opacity(0.16)))
            .fixedSize()
    }
}

private struct GuideMappings:View {
    let rows:[(String,String)]
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            ForEach(rows.indices,id:\.self) {i in
                if i>0 {Divider()}
                HStack(alignment:.firstTextBaseline,spacing:16) {
                    Text(rows[i].0).fontWeight(.medium).frame(width:158,alignment:.leading)
                    Text(rows[i].1).foregroundStyle(GuideColors.secondary)
                        .fixedSize(horizontal:false,vertical:true)
                }.padding(.vertical,9)
            }
        }.padding(.vertical,-5)
    }
}

private struct GuideToggle:View {
    let title:String
    @Binding var enabled:Bool
    var symbol:String?
    init(_ title:String,isOn:Binding<Bool>,symbol:String?=nil) {
        self.title=title;self._enabled=isOn;self.symbol=symbol
    }
    var body:some View {
        HStack(spacing:10) {
            if let symbol {Image(systemName:symbol).foregroundStyle(guideAccent).accessibilityHidden(true)}
            Text(title).fontWeight(symbol == nil ? .regular:.semibold).fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:5)
            Toggle(title,isOn:$enabled).labelsHidden()
        }.accessibilityElement(children:.combine)
    }
}

private struct GuideSpeed:View {
    let title:String
    @Binding var value:Double
    var range:ClosedRange<Double> = 0.3...2.5
    var step:Double = 0.05
    var format:String = "%.2g×"
    var multiplier:Double = 1
    var body:some View {
        HStack(spacing:12) {
            Text(title).frame(width:140,alignment:.leading)
            Slider(value:$value,in:range,step:step).labelsHidden().accessibilityLabel(title)
            Text(String(format:format,value*multiplier))
                .monospacedDigit().foregroundStyle(GuideColors.secondary)
                .frame(width:60,alignment:.trailing)
        }
    }
}

// Render the exact app artwork. Overlay only controls moving in this report.
// Coordinates match Icon.swift before the bitmap's scale and translation.
private struct SteamPadDrawing:View {
    var report=Pad()
    private static let art=Bundle.main.image(forResource:"ControllerMark")
    var body:some View {
        Canvas {context,size in
            guard let art=Self.art else {return}
            let scale=min(size.width/760,size.height/474)
            context.translateBy(x:size.width/2,y:size.height/2)
            context.scaleBy(x:scale,y:scale*1.29/1.26)
            let w=1024.0/1.26, h=1024.0/1.29
            context.draw(Image(nsImage:art),in:CGRect(x:-w/2,y:-h/2,width:w,height:h))
            func mark(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ r:Double,_ tint:Color) {
                let path=Path(roundedRect:CGRect(x:x-w/2,y:y-h/2,width:w,height:h),cornerRadius:r)
                context.fill(path,with:.color(tint))
            }
            for side in [-1.0,1.0] {
                let left=side<0, hue=left ? GuideColors.cool:guideAccent
                let x=side*150
                if report.held(left ? 0x4000000:0x400000) {mark(x,51,165,138,26,hue.opacity(0.6))}
                if report.held(left ? 0x2000000:0x200000) {
                    let dx=left ? report.leftX:report.px, dy=left ? report.scroll:report.py
                    mark(x+dx*68,51-dy*55,32,32,16,hue)
                }
                let dx=left ? report.lx:report.rx, dy=left ? report.ly:report.ry
                if report.held(left ? 32768:32) {mark(side*104,-105,96,96,48,hue.opacity(0.6))}
                if hypot(dx,dy)>0.08 {mark(side*104+dx*32,-105-dy*32,30,30,15,hue)}
                if report.held(left ? 16384:64) {mark(side*52,-170,43,16,8,hue)}
                if report.held(left ? 0x80000:512) {mark(side*208,-203,120,15,7,hue)}
                let trigger=Double(left ? report.lt:report.rt)/32768
                if trigger>0.08 {mark(side*208,-184,120*trigger,11,5,hue)}
                if report.held(left ? 131072:128) {mark(side*285,59,37,14,7,hue)}
                if report.held(left ? 262144:256) {mark(side*285,90,37,14,7,hue)}
            }
            if report.held(16) {mark(0,51,66,32,16,guideAccent)}
            if report.held(65536) {mark(0,-78,56,56,28,guideAccent)}
            for (x,y,mask) in [(-242.0,-143.0,8192),(-282,-103,4096),(-202,-103,2048),(-242,-63,1024)] where report.held(mask) {
                mark(x,y,30,30,7,GuideColors.cool)
            }
            for (x,y,mask) in [(241.0,-55.0,1),(289,-103,2),(193,-103,4),(241,-151,8)] where report.held(mask) {
                mark(x,y,38,38,19,guideAccent)
            }
        }.aspectRatio(760/474,contentMode:.fit).accessibilityHidden(true)
    }
}

private struct ControllerDiagram:View {
    @ObservedObject var preview:ControllerPreview
    var body:some View {SteamPadDrawing(report:preview.report)}
}

private struct GuideTab:View {
    let icon:String,title:String,selected:Bool,attention:Bool
    let action:()->Void
    @State private var hovering=false
    var body:some View {
        Button(action:action) {
            HStack(spacing:10) {
                Image(systemName:icon).font(.system(size:15,weight:.medium)).frame(width:20).foregroundStyle(selected ? guideAccent:GuideColors.secondary)
                Text(title).font(.system(size:14,weight:selected ? .semibold:.medium))
                Spacer()
                if attention {Circle().fill(.orange).frame(width:7,height:7)}
            }
            .padding(.horizontal,12)
            .frame(height:35)
            .foregroundStyle(selected ? Color.white:hovering ? .white:Color.white.opacity(0.80))
            .background(selected ? guideAccent.opacity(0.14):.white.opacity(hovering ? 0.06:0),in:RoundedRectangle(cornerRadius:9))
            .overlay(alignment:.leading) {if selected {Capsule().fill(guideAccent).frame(width:3,height:18)}}
            .animation(.easeOut(duration:0.13),value:selected)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover{hovering=$0}
            .accessibilityAddTraits(selected ? .isSelected:[])
    }
}

enum Creator {
    static let donate=URL(string:"https://cash.app/$JesseDalba")!
    static let support=URL(string:"https://www.gofundme.com/f/help-me-build-the-keys-bringing-back-the-grand-theft-auto")!
}

private enum SettingsTab:String,CaseIterable {
    case general="General", games="Games", motion="Pointer & haptics", profiles="Profiles", capture="Capture", feedback="Feedback"
}

struct ControllerFeedback {
    static let topics=["Bug report","Suggestion","Other feedback"]
    let topic:String
    let text:String
    var message:String {text.trimmingCharacters(in:.whitespacesAndNewlines)}
    var version:String {Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "0.0.2"}
    var report:String {"Steam Controller for Mac \(version) · \(topic)\n\n\(message)"}
    var issueURL:URL? {
        guard !message.isEmpty else {return nil}
        var parts=URLComponents(string:"https://github.com/jessedalba-afk/steam-controller-for-mac/issues/new")!
        let headline=String(message.prefix(65).prefix(while:{$0 != "\n"}))
        parts.queryItems=[URLQueryItem(name:"title",value:topic+" · "+headline),URLQueryItem(name:"body",value:report)]
        parts.percentEncodedQuery=parts.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B")
        guard let url=parts.url,url.absoluteString.utf8.count < 2000 else {return nil}
        return url
    }
}

private struct FeedbackSettings:View {
    @AppStorage("feedbackDraft") private var draft=""
    @AppStorage("feedbackTopic") private var topic=ControllerFeedback.topics[0]
    @State private var notice=""
    @State private var clear=false
    private var feedback:ControllerFeedback {ControllerFeedback(topic:topic,text:draft)}
    var body:some View {
        GuideGroup("Send feedback to Jesse",icon:"bubble.left.and.bubble.right") {
            Picker("Topic",selection:$topic) {
                ForEach(ControllerFeedback.topics,id:\.self) {Text($0).tag($0)}
            }.pickerStyle(.segmented).labelsHidden().tint(guideAccent.opacity(0.32))
            GuideNote(topic == "Bug report" ? "Which button did you press? Include the app, what happened and what you expected.":"What would make the controller easier or more fun to use?")
            TextEditor(text:$draft)
                .font(.system(size:15)).scrollContentBackground(.hidden).padding(8)
                .frame(height:118).background(Color.black.opacity(0.23),in:RoundedRectangle(cornerRadius:9))
                .overlay(RoundedRectangle(cornerRadius:9).stroke(.white.opacity(0.16)))
                .accessibilityLabel("Your feedback")
                .onChange(of:draft) {_,_ in notice=""}
            GuideNote("Draft saved on this Mac. GitHub issues are public. Leave out private details. Review in your browser and choose Submit new issue to send. A GitHub account is required.")
            HStack {
                Button("Review on GitHub…") {
                    if let url=feedback.issueURL {
                        notice=NSWorkspace.shared.open(url) ? "Finish submitting in your browser. Your draft is still here.":"Couldn’t open your browser. Copy your report to share it."
                    } else {
                        copy()
                        if let url=URL(string:"https://github.com/jessedalba-afk/steam-controller-for-mac/issues/new"),NSWorkspace.shared.open(url) {
                            notice="Paste your report into the issue and review it before submitting."
                        }
                    }
                }.buttonStyle(GuideButton(primary:true))
                Button("Copy report"){copy()}.buttonStyle(GuideButton())
                Spacer()
                Button("Clear draft"){clear=true}.buttonStyle(GuideButton())
                    .confirmationDialog("Clear your feedback draft?",isPresented:$clear,titleVisibility:.visible) {
                        Button("Clear draft",role:.destructive){draft="";notice=""}
                    }
            }.disabled(feedback.message.isEmpty)
            if !notice.isEmpty {GuideNote(notice)}
        }
    }
    private func copy() {
        let clipboard=NSPasteboard.general
        clipboard.clearContents()
        notice=clipboard.setString(feedback.report,forType:.string) ? "Copied. Share your report when you’re ready.":"Couldn’t copy your report."
    }
}

private struct RecordingControl:View {
    @ObservedObject var capture:MacCapture
    var body:some View {
        if capture.isRecording || capture.recordingPending {
            Button {capture.stop()} label:{
                Label(capture.recordingPending ? "Cancel recording":capture.isBusy ? "Saving…":"Stop recording",systemImage:"stop.circle.fill")
            }.buttonStyle(GuideButton(primary:true))
                .disabled(capture.isRecording && capture.isBusy)
        }
    }
}

private struct CaptureSettings:View {
    @ObservedObject var capture:MacCapture
    var body:some View {
        GuideGroup("Screen capture",icon:"record.circle") {
            HStack(spacing:12) {
                Text(capture.status).fontWeight(.medium).fixedSize(horizontal:false,vertical:true)
                Spacer(minLength:0)
                Button {capture.openFolder()} label:{
                    Label("Open folder",systemImage:"folder")
                }.buttonStyle(GuideButton())
            }
            Divider()
            HStack(spacing:8) {
                KeyToken("Start")
                Text("+")
                KeyToken("Select")
                Text("Use the two small buttons together.").foregroundStyle(GuideColors.secondary)
            }
            GuideMappings(rows:[
                ("Tap","Save a screenshot."),
                ("Hold for 0.8 seconds","Start a silent screen recording."),
                ("Press again","Stop recording and save the video.")
            ])
            Divider()
            GuideNote("Capture the screen under the pointer, including notifications. Screenshots and silent movies stay in Movies / Steam Controller on this Mac.")
            GuideNote("Mac requires Screen Recording. For iPad, connect one unlocked iPad by USB, tap Trust and close any live preview. Allow Camera for the iPad display, then press the buttons again.")
            Button("Screen Recording settings…") {
                if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(url)
                }
            }.buttonStyle(GuideButton())
        }
    }
}

private struct UpdateSettings:View {
    @ObservedObject var service=UpdateService.shared
    var body:some View {
        GuideGroup("Updates",icon:"arrow.triangle.2.circlepath") {
            if service.available {
                HStack(spacing:16) {
                    GuideToggle("Automatically check for updates",isOn:$service.automatic)
                    Button("Check now"){service.check()}.buttonStyle(GuideButton())
                }
            } else {
                GuideNote("This build does not have an update feed. Install a new release manually to update.")
            }
        }
    }
}

struct Guide:View {
    @ObservedObject var o:Orbit
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var error = ""
    @State private var keyboardHelp = false
    @State private var bindings = false
    @State private var moreButtons = false
    @State private var cardSettings = false
    @State private var settingsTab = SettingsTab.general
    private let titles=["Desktop","Keyboard","Gaming","iPad","Settings","Permissions","Accessibility","Input test","Controls"]
    private let symbols=["desktopcomputer","keyboard","gamecontroller","ipad","gearshape","lock.shield","accessibility","waveform.path.ecg","slider.horizontal.3"]
    private let details=[
        "Your Mac shortcuts and live controller.",
        "Choose a layout and theme.",
        "Choose who handles input and when to switch.",
        "Move between your Mac and iPad with Universal Control.",
        "Manage your controller and saved setups.",
        "Set up access on this Mac.",
        "Adjust how you type and move.",
        "Try each input without controlling other apps.",
        "Choose what your buttons do."
    ]
    private var page:Int {titles.indices.contains(o.page) ? o.page:0}
    private var connected:Bool {o.permissionsOK && o.live}
    private var battery:Int? {connected ? o.hid.battery:nil}
    private var linkColor:Color {
        if !o.permissionsOK {return .orange}
        return connected ? Color(red:0.33,green:0.90,blue:0.68):GuideColors.secondary
    }
    var body:some View {
        if o.showSetup {
            SetupWizard(o:o) {
                if !o.isTestRun {UserDefaults.standard.set(true,forKey:"setupFinished")}
                o.page=o.permissionsOK ? 0:5
                o.showSetup=false
            }
        } else {dashboard}
    }

    private var dashboard:some View {
        // Content with a wide ideal size must never resize or offset navigation.
        GeometryReader { bounds in
            HStack(spacing:0) {
                sidebar(compact:bounds.size.height < 605)
                    .frame(width:218,height:bounds.size.height,alignment:.topLeading)
                    .background(GuideColors.sidebar).clipped()
                Rectangle().fill(GuideColors.border).frame(width:1)
                detailPane
                    .frame(width:max(0,bounds.size.width-219),height:bounds.size.height,alignment:.topLeading)
                    .clipped()
            }
        }
        .frame(minWidth:860,idealWidth:930,maxWidth:.infinity,minHeight:550,idealHeight:664,maxHeight:.infinity)
        .font(.system(size:14)).foregroundStyle(Color.white.opacity(0.94))
        .preferredColorScheme(.dark).tint(Color(red:0.10,green:0.55,blue:0.87)).toggleStyle(.switch)
    }
    private var detailPane:some View {
        VStack(spacing:0) {
            HStack(alignment:.center,spacing:12) {
                VStack(alignment:.leading,spacing:5) {
                    Text(titles[page]).font(.system(size:25,weight:.bold,design:.rounded)).accessibilityAddTraits(.isHeader)
                    if page == 0 && connected {
                        HStack(spacing:6) {
                            Image(systemName:o.iPadTarget ? "ipad":"desktopcomputer").accessibilityHidden(true)
                            Text(o.layer == .desk ? (o.iPadTarget ? "Controlling iPad":"Controlling Mac"):o.sessionLabel)
                            Text("·")
                            Text(o.transport)
                        }.font(.system(size:13,weight:.medium)).foregroundStyle(GuideColors.secondary)
                    } else {GuideNote(details[page])}
                }
                Spacer(minLength:6)
                toolbar
            }.padding(.horizontal,27).padding(.top,21).padding(.bottom,16)
            if page == 4 {
                settingsNavigation.padding(.horizontal,27).padding(.bottom,18)
            }
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    if !o.permissionsOK && page != 5 {
                        HStack {
                            Label("Controller access needed",systemImage:"exclamationmark.triangle.fill").foregroundStyle(.orange)
                            Spacer()
                            Button("Set up"){o.page=5}.buttonStyle(GuideButton())
                        }
                    }
                    content
                }
                .frame(maxWidth:900,alignment:.leading)
                .frame(maxWidth:.infinity)
                .padding(.horizontal,27).padding(.top,1).padding(.bottom,28)
            }.id(page == 4 ? settingsTab.rawValue:titles[page])
        }.background(LinearGradient(colors:[Color(red:0.088,green:0.127,blue:0.18),GuideColors.background,GuideColors.background],startPoint:.topLeading,endPoint:.bottomTrailing))
    }

    private var settingsNavigation:some View {
        HStack(spacing:2) {
            ForEach(SettingsTab.allCases,id:\.self) { tab in
                let active = settingsTab == tab
                Button {settingsTab=tab} label:{
                    Text(tab.rawValue)
                        .font(.system(size:12,weight:.semibold))
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .foregroundStyle(active ? Color.white:GuideColors.secondary)
                        .frame(minWidth:0,maxWidth:.infinity,minHeight:30)
                        .background(active ? guideAccent.opacity(0.19):Color.clear,in:RoundedRectangle(cornerRadius:7))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(width:tab == .motion ? 124:nil)
                .accessibilityAddTraits(active ? .isSelected:[])
            }
        }.padding(3).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:10))
            .accessibilityElement(children:.contain).accessibilityLabel("Settings section")
    }
    private func sidebar(compact:Bool)->some View {
        VStack(alignment:.leading,spacing:compact ? 0:2) {
            HStack(spacing:7) {
                if let art=Bundle.main.image(forResource:"ControllerMark") {
                    Image(nsImage:art).resizable().scaledToFit()
                        .frame(width:48,height:48).accessibilityHidden(true)
                }
                VStack(alignment:.leading,spacing:2) {
                    Text("Steam Controller").font(.system(size:14,weight:.semibold)).fixedSize()
                    Text("for Mac   ·   0.0.2").font(.system(size:11,weight:.medium)).foregroundStyle(GuideColors.secondary)
                }
            }.padding(.leading,2).padding(.bottom,compact ? 4:12)
            ForEach(Orbit.pages,id:\.self) {i in
                if i==8 || i==7 {
                    Text(i==8 ? "CUSTOMIZE":"SYSTEM").tracking(1.1)
                        .font(.system(size:10,weight:.semibold)).foregroundStyle(GuideColors.secondary)
                        .padding(.leading,12).padding(.top,compact ? 5:12).padding(.bottom,3)
                }
                GuideTab(icon:symbols[i],title:titles[i],selected:page==i,attention:i==5 && !o.permissionsOK) {o.page=i}
                    .accessibilityIdentifier("OrbitSidebarItem")
            }
            Spacer(minLength:4)
            ViewThatFits(in:.vertical) {
                VStack(alignment:.leading,spacing:14) {
                    HStack(spacing:6) {
                        Text("JESSE DALBA")
                            .font(.system(size:10,weight:.semibold)).tracking(1.15)
                            .foregroundStyle(GuideColors.secondary)
                    }
                    .padding(.leading,8).help("Press LB or RB to change sections.")
                    Rectangle().fill(GuideColors.border).frame(height:1)
                }.fixedSize(horizontal:false,vertical:true)
                Color.clear.frame(height:0)
            }
            HStack(spacing:7) {
                Circle().fill(linkColor).frame(width:7,height:7)
                Text(!o.permissionsOK ? "Set up access":connected ? "Connected":"Disconnected")
                    .font(.system(size:12,weight:.medium)).lineLimit(1)
                if let battery {
                    Spacer(minLength:1)
                    Image(systemName:battery<20 ? "battery.0percent":battery<37 ? "battery.25percent":battery<63 ? "battery.50percent":battery<88 ? "battery.75percent":"battery.100percent")
                        .foregroundStyle(battery<20 ? .orange:guideAccent).accessibilityHidden(true)
                    Text("\(battery)%").monospacedDigit().font(.system(size:12))
                }
            }.help(o.status).padding(.vertical,10).padding(.horizontal,10)
                .frame(maxWidth:.infinity,alignment:.leading).background(linkColor.opacity(0.08),in:RoundedRectangle(cornerRadius:10))
        }
        .padding(.horizontal,14).padding(.vertical,compact ? 8:16)
        .frame(width:218,alignment:.leading)
    }
    @ViewBuilder private var toolbar:some View {
        switch page {
        case 0:
            if o.layer != .desk {modeButton(.desk,"Use desktop",icon:"desktopcomputer")}
            else if connected && o.iPadTarget {
                Label("Universal Control",systemImage:"ipad").font(.callout).foregroundStyle(guideAccent)
            }
            else {modeButton(.board,"Open keyboard",icon:"keyboard")}
        case 1: modeButton(.board,"Open keyboard",icon:"keyboard")
        case 2:
            modeButton(.steam,"Native",icon:"gamecontroller")
            modeButton(.play,"Mapped",icon:"keyboard",primary:false)
        case 3:
            if o.layer == .ipad {modeButton(.desk,"Use desktop",icon:"desktopcomputer")}
            else {modeButton(.ipad,"Use iPad",icon:"ipad",primary:false)}
        case 4:
            RecordingControl(capture:o.capture)
            Button {o.showSetup=true} label:{
                Label("Setup guide",systemImage:"book")
            }.buttonStyle(GuideButton())
        case 5: Button("Reopen app"){reopen()}.buttonStyle(GuideButton(primary:true))
        case 6: Button("Test inputs"){o.page=7}.buttonStyle(GuideButton())
        default: EmptyView()
        }
    }
    private func modeButton(_ mode:Layer,_ title:String,icon:String,primary:Bool=true)->some View {
        let active = mode == o.layer && connected
        return Button {
            guard o.permissionsOK else {o.page=5;return}
            if mode == .board || mode == .hub {
                NSApp.keyWindow?.orderOut(nil)
                NSApp.deactivate()
                DispatchQueue.main.asyncAfter(deadline:.now()+0.15){o.change(mode)}
            } else if mode == .desk && (o.controllerModeOn || o.layer == .play) {
                o.leaveGame(sendEscape:false)
            } else if mode == .steam {
                o.useNativeController()
            } else {o.change(mode)}
        } label:{
            Label(active ? "Active":title,systemImage:active ? "checkmark":icon)
        }.buttonStyle(GuideButton(primary:primary)).disabled(active)
    }
    @ViewBuilder private var content:some View {
        switch page {
        case 1: keyboardPage
        case 2: gamingPage
        case 3: ipadPage
        case 4: settingsPage
        case 5: permissionsPage
        case 6: accessPage
        case 7: testPage
        case 8: ControlsEditor(o:o)
        default: desktopPage
        }
    }
    private var desktopPage:some View {
        let ipad=connected && (o.layer == .ipad || (o.layer == .desk && o.iPadTarget))
        let profile:Profile=ipad ? .ipad:.mac
        let steam=o.dockedVideo ? "Home Screen":o.swipeInstead ? "Swipe assist":o.closeWindow ? "Close window":"Home Screen"
        return VStack(alignment:.leading,spacing:17) {
            hero
            VStack(alignment:.leading,spacing:10) {
                HStack {
                    Text(ipad ? "iPad buttons":"Button guide").font(.system(size:16,weight:.semibold))
                    Spacer()
                    Button {o.page=8} label:{
                        HStack(spacing:5) {
                            Text("Edit buttons").font(.system(size:13,weight:.semibold))
                            Image(systemName:"chevron.right").font(.system(size:11,weight:.semibold))
                        }.foregroundStyle(guideAccent)
                    }.buttonStyle(.plain)
                }
                GuideCard {
                    HStack(alignment:.top,spacing:17) {
                        VStack(spacing:12) {
                            shortcut("A",o.assignmentTitle(.a,in:profile) ?? "Select or click",o.assignmentTitle(.a,in:profile) == nil && o.assignmentTitle(.r4,in:profile) == nil ? "R4":nil)
                            shortcut("B",o.assignmentTitle(.b,in:profile) ?? (ipad && o.miniPlayer ? "Lower video / Back":"Go back"),!(ipad && o.miniPlayer) && o.assignmentTitle(.b,in:profile) == nil && o.assignmentTitle(.r5,in:profile) == nil ? "R5":nil)
                            shortcut("X",o.assignmentTitle(.x,in:profile) ?? "Backspace")
                            shortcut("Y",o.assignmentTitle(.y,in:profile) ?? (ipad ? "Next section":"Open keyboard"))
                        }
                        Divider()
                        VStack(spacing:12) {
                            shortcut("Start",o.assignmentTitle(.start,in:profile) ?? "Play or pause")
                            shortcut("Select",o.assignmentTitle(.select,in:profile) ?? "Toggle fullscreen")
                            shortcut("Steam",o.assignmentTitle(.steam,in:profile) ?? (ipad ? steam:"Mission Control"))
                            shortcut("•••",o.assignmentTitle(.center,in:profile) ?? (ipad ? "iPad dictation":"Toggle dictation"))
                        }
                    }
                    Divider()
                    DisclosureGroup("More shortcuts",isExpanded:$moreButtons) {
                        GuideMappings(rows:ipad ? [
                            ("Hold Steam","Show open apps. Aim at a card and tap Steam to swipe it up."),
                            ("D-pad","Move the highlight. A selects. R5 goes back."),
                            ("LB / RB","Previous or next section."),
                            ("Hold Select",o.padFullscreen == .docked ? "Lower the video inside its window.":"Toggle the app window or send the player key."),
                            ("Start + Select","USB iPad capture. Tap for a screenshot or hold to record."),
                            ("L4 / L5","Go forward or back in your browser.")
                        ] : [
                            ("Right stick click","Click, or hold for precision."),
                            ("Left stick click","Click the item under the pointer."),
                            ("RT / LT","Click or drag with RT. Right-click with LT."),
                            ("D-pad",o.macDpad == .items ? "Move between items. Hold ← for the sidebar. A selects.":"Send arrow keys. Confirm with A."),
                            ("LB / RB","Go back or forward in your browser."),
                            ("L4 / L5","Forward or back in a browser or Finder."),
                            ("Hold •••","Open Quick Launch."),
                            ("Steam + •••","Mute or unmute your Mac."),
                            ("Steam + left pad","Swipe left or right to seek in the focused video."),
                            ("Steam + right pad","Slide up or down for Mac volume."),
                            ("Start + Select","Tap for a screenshot. Hold for 0.8 seconds to record. Press both again to stop."),
                            ("All four rear buttons","Show the controller cheat sheet."),
                            ("Rear buttons + Start + Select","Press all six together to switch between Controller and Desktop.")
                        ]).padding(.top,10)
                    }
                }
            }
            if ipad {
                HStack {
                    Button {o.page=3} label:{Label("iPad settings",systemImage:"ipad")}.buttonStyle(GuideButton())
                    Spacer()
                    GuideNote("Hold Steam for open apps.")
                }
            } else {
                HStack(spacing:12) {
                    modeButton(.hub,"Quick launch",icon:"square.grid.2x2",primary:false)
                    Button {settingsTab = .motion;o.page=4} label:{Label("Pointer & haptics",systemImage:"waveform")}.buttonStyle(GuideButton())
                    Spacer(minLength:4)
                    Toggle("Auto keyboard",isOn:$o.auto).help("Show the keyboard when you click a text field with the controller")
                }
            }
        }
    }
    private func shortcut(_ key:String,_ action:String,_ alternate:String?=nil)->some View {
        HStack(spacing:9) {
            KeyToken(key)
            Text(action).lineLimit(1).minimumScaleFactor(0.85)
            Spacer(minLength:0)
            if let alternate {KeyToken(alternate).opacity(0.82)}
        }
    }
    private func functionRow(_ symbol:String,_ name:String,_ action:String) -> some View {
        HStack(spacing:10) {
            Image(systemName:symbol).font(.system(size:15,weight:.medium))
                .foregroundStyle(GuideColors.secondary).frame(width:20,height:24)
            Text(name).font(.system(size:13,weight:.semibold)).frame(width:68,alignment:.leading)
            Text(action).font(.system(size:13)).foregroundStyle(GuideColors.secondary)
        }.fixedSize()
    }
    private var hero:some View {
        let ipad=connected && o.iPadTarget
        return HStack(spacing:20) {
            ControllerDiagram(preview:o.preview)
                .frame(maxWidth:320,maxHeight:174)
                .shadow(color:.black.opacity(0.48),radius:8,y:8)
            VStack(alignment:.leading,spacing:9) {
                if !connected {
                    Text(o.permissionsOK ? "Connect your controller":"Finish setup").font(.title3.bold())
                    GuideNote(o.permissionsOK ? "Turn on the controller and check Bluetooth.":"Enable both permissions to begin.")
                } else if o.layer == .steam || o.layer == .play {
                    Text(o.sessionLabel).font(.title3.bold())
                    GuideNote(o.layer == .steam ? "The game has control. Press Steam to return to Desktop.":"Move with the left stick and aim with the right.")
                } else {
                    functionRow("cursorarrow","Right side","Point and click")
                    functionRow("arrow.up.arrow.down","Left side",ipad ? "Swipe and scroll":"Scroll")
                    functionRow("dpad.fill","D-pad",ipad ? "Move focus":(o.macDpad == .items ? "Navigate items":"Arrow keys"))
                }
                Button {o.page=o.permissionsOK ? 7:5} label:{
                    Label(o.permissionsOK ? "Test inputs":"Permissions",systemImage:o.permissionsOK ? "waveform.path.ecg":"lock.shield")
                }.buttonStyle(GuideButton()).padding(.top,4)
            }.frame(maxWidth:.infinity,alignment:.leading)
        }
        .padding(.vertical,9)
        .frame(minHeight:191)
        .padding(.horizontal,4)
        .overlay(alignment:.bottom){Divider()}
    }
    private var keyboardPage:some View {
        VStack(alignment:.leading,spacing:15) {
            Picker("Keyboard options",selection:$keyboardHelp) {
                Text("Appearance").tag(false)
                Text("How to type").tag(true)
            }.labelsHidden().pickerStyle(.segmented).tint(guideAccent.opacity(0.32))
            if keyboardHelp {
                GuideCard {
                    Label("Two ways to type",systemImage:"hand.tap").font(.headline).foregroundStyle(guideAccent)
                    GuideNote("Point with both trackpads and press to type. Use the D-pad to highlight a key. The left stick scrolls. Rest a thumb on a pad for 0.4 seconds to switch back.")
                    Divider()
                    GuideMappings(rows:[
                        ("A or R4 / B or R5","Type the highlighted key or dismiss the keyboard."),
                        ("X / Y","Hold to delete faster or insert a space."),
                        ("LB / RB","Shift one letter or switch symbols."),
                        ("L3 or R3","Toggle Caps Lock."),
                        ("L4 / L5","Copy or paste."),
                        ("Left stick","Scroll without changing text."),
                        ("LT / RT","Step back or forward one character."),
                        ("Select / Start","Tab or Enter. Keep typing after either key.")
                    ])
                }
                Button("Typing accessibility"){o.page=6}.buttonStyle(GuideButton())
            } else {
                keyboardPreview
                GuideCard {
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:8),count:4),spacing:8) {
                        ForEach(KeyTheme.allCases,id:\.self) {theme in
                            let selected=o.theme == theme
                            Button {o.theme=theme} label:{
                                HStack(spacing:5) {
                                    Image(systemName:selected ? "checkmark.circle.fill":"circle.fill")
                                        .font(.system(size:selected ? 13:9)).foregroundStyle(theme.highlight)
                                    Text(theme.displayName).font(.system(size:13,weight:.semibold,design:theme.font))
                                        .lineLimit(1).minimumScaleFactor(0.85)
                                }
                                .frame(maxWidth:.infinity,minHeight:34)
                                .background(theme.gradient,in:RoundedRectangle(cornerRadius:9))
                                .foregroundStyle(theme.ink)
                                .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(selected ? guideAccent:.white.opacity(0.14),lineWidth:selected ? 2:1))
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
                        }
                    }
                    Divider()
                    HStack(spacing:20) {
                        Picker("Layout",selection:$o.layout) {
                            ForEach(Layout.allCases,id:\.self) {Text($0.rawValue).tag($0)}
                        }.pickerStyle(.segmented).tint(guideAccent.opacity(0.32))
                        Spacer(minLength:4)
                        Toggle("Compact",isOn:$o.compact).fixedSize()
                    }
                    HStack(spacing:24) {
                        Toggle("Auto keyboard",isOn:$o.auto).fixedSize().help("Show the keyboard when you click a text field with the controller")
                        Toggle("D-pad only",isOn:$o.dpadOnly).fixedSize()
                        Spacer()
                        Button("Typing accessibility"){o.page=6}.buttonStyle(.link)
                    }
                }
            }
        }
    }
    private var keyboardPreview:some View {
        GeometryReader {g in
            let factor=min(g.size.width/980,g.size.height/465)
            Deck(o:o,preview:true).frame(width:980,height:465)
                .scaleEffect(factor*(o.compact ? 0.78:1))
                .position(x:g.size.width/2,y:g.size.height/2)
                .allowsHitTesting(false).accessibilityHidden(true)
        }.frame(height:225).frame(maxWidth:.infinity)
            .background(Color.black.opacity(0.16),in:RoundedRectangle(cornerRadius:15))
    }
    private var overrideCard:some View {
        GuideCard {
            GuideToggle("Override Steam",isOn:$o.priorityInput,symbol:"shield.lefthalf.filled")
            GuideNote(o.priorityInput ? "Reserves your Steam Controller on the desktop. Other controllers keep their own Steam shortcuts while it’s reserved." : "Both apps can receive input. If you see double clicks or scrolling, enable Override Steam.")
            if o.priorityInput && connected {
                let status = o.layer == .steam || o.iPadTarget || o.sharingForLaunch ? "Paused for native input" :
                    o.hid.exclusive ? (o.steamDesktop.shared ? "Controller reserved · Steam shortcuts shared":"Controller reserved") :
                    (o.status.contains("Shared input") ? "Shared input · toggle to retry":"Waiting for access")
                Label(status,
                      systemImage:"waveform.path.ecg")
                    .font(.system(size:12,weight:.semibold))
                    .foregroundStyle(o.hid.exclusive && !o.steamDesktop.shared ? guideAccent:Color.orange)
            }
        }
    }
    private var gamingPage:some View {
        VStack(alignment:.leading,spacing:18) {
            GuideCard {
                HStack(spacing:12) {
                    Label(o.controllerModeOn ? "Controller mode":o.layer == .play ? "Mapped controls":"Desktop mode",systemImage:o.controllerModeOn ? "gamecontroller.fill":"computermouse")
                        .font(.system(size:16,weight:.semibold))
                    Spacer()
                    Button(o.controllerModeOn ? "Use desktop":"Use controller") {
                        if o.permissionsOK {o.toggleControllerMode()} else {o.page=5}
                    }.buttonStyle(GuideButton(primary:true))
                }
                HStack(spacing:5) {
                    ForEach([Physical.l4,.l5,.r4,.r5,.start,.select],id:\.self) { key in
                        KeyToken(key.name)
                            .background(o.switchButtons & key.bit != 0 ? guideAccent.opacity(0.38):Color.clear,in:RoundedRectangle(cornerRadius:6))
                    }
                }
                GuideNote("Press all six together and release. Repeat for Desktop. Steam sends Escape.")
                GuideToggle("Map all controls in games",isOn:$o.mapAllControls)
                GuideNote(o.mapAllControls ? "The six-button switch maps all controls to keyboard and mouse in games without native support. Obelisk and Steam can read the controller directly." : "The six-button switch gives the game direct access to the physical controller. The game must support it.")
            }
            Picker("Gaming options",selection:$bindings) {
                Text("Game settings").tag(false)
                Text("Mapped keys").tag(true)
            }.labelsHidden().pickerStyle(.segmented).tint(guideAccent.opacity(0.32))
            if bindings {
                GuideCard {
                    GuideMappings(rows:[
                        ("Sticks or pads",o.gamePadMode == .split ? "Move on the left and aim on the right." : "Move with the left stick. Aim with either pad or the right stick."),
                        ("Steam","Release cursor. Click the game to resume."),
                        ("•••","Toggle voice chat with T."),
                        ("A or R4 / B or R5","Jump or send Escape."),
                        ("X / Y","R / E"),
                        ("LT / RT","Right-click or left-click."),
                        ("LB / RB","Q / F"),
                        ("L3 or L4 / R3 or L5","Shift / C"),
                        ("D-pad ↑ ← → ↓","1 / 2 / 3 / 4"),
                        ("Select / Start","Tab or "+Physical.start.title(.game)+".")
                    ])
                }
            } else {
                GuideCard {
                    HStack {
                        Label("Game trackpads",systemImage:"circle.grid.cross").font(.headline)
                        Spacer()
                        Picker("Game trackpads",selection:$o.gamePadMode) {
                            Text("Left + right sticks").tag(GamePadMode.split)
                            Text("Both → right stick").tag(GamePadMode.bothRight)
                        }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:310)
                    }
                    GuideNote(o.gamePadMode == .split ? "Hold forward on the left pad to keep moving. Aim on the right. Lift to return to the sticks." : "Aim with either pad. The right pad takes priority when you touch both. Use the left stick to move.")
                    GuideToggle("Feel ticks while sliding",isOn:$o.texture).disabled(o.strength==0)
                    GuideNote("Applies to this app’s pad mappings. Native Steam Input uses the game’s own layout.")
                }
                GuideCard {
                    GuideToggle("Override Steam",isOn:$o.priorityInput,symbol:"shield.lefthalf.filled")
                    GuideNote("Reserve the controller for Desktop and mapped games. Native mode shares it with the game or Steam Input.")
                    Divider()
                    HStack {
                        Text("Obelisk").font(.headline)
                        Spacer()
                        Button("Open with Steam Controller") {o.openObeliskForController()}
                            .buttonStyle(GuideButton()).disabled(o.launchingObelisk)
                    }
                    GuideToggle("Use Obelisk’s gamepad support",isOn:$o.allowNativeObelisk)
                    if o.allowNativeObelisk {
                        GuideToggle("Start Obelisk games in Controller mode",isOn:$o.startObeliskController)
                        GuideNote("Obelisk reads A, B, X, Y, the D-pad, both sticks and triggers directly. Steam returns to Desktop. For Player 1, close Obelisk first and use Open with Steam Controller.")
                    } else {
                        GuideNote("Use the six-button switch with Map all controls on to send keys and mouse movement instead.")
                    }
                    if !o.obeliskLaunchNote.isEmpty {GuideNote(o.obeliskLaunchNote)}
                    GuideToggle("Obelisk trackpads in native mode",isOn:$o.padSupplement)
                    GuideNote(o.gamePadMode == .split ? "When the game captures the cursor, the left pad holds movement keys and the right pad controls mouse aim. Turn off for gamepad-only input." : "With the cursor captured, either pad controls mouse aim. The left stick stays available to move.")
                }
                GuideGroup("Automatic switching",icon:"arrow.left.arrow.right") {
                    GuideToggle("Switch when a game captures the cursor",isOn:$o.automaticGames)
                    if !o.automaticGames {GuideNote("Enter and leave Controller mode with the six-button switch.")}
                    if o.automaticGames {
                        Divider()
                        HStack(spacing:24) {
                            GuideToggle("Steam games",isOn:$o.steamAuto,symbol:"gamecontroller.fill")
                            GuideToggle("Obelisk",isOn:o.gameSwitch(.obelisk),symbol:"diamond.fill")
                        }
                        Divider()
                        HStack(spacing:24) {
                            GuideToggle("CrossOver",isOn:o.gameSwitch(.crossover),symbol:"arrow.triangle.swap")
                            GuideToggle("Minecraft",isOn:o.gameSwitch(.minecraft),symbol:"cube.fill")
                        }
                        Divider()
                        HStack(spacing:24) {
                            GuideToggle("Browser games",isOn:$o.browserAuto,symbol:"globe")
                            GuideToggle("Other Mac games",isOn:o.gameSwitch(.other),symbol:"macwindow")
                        }
                        Divider()
                        GuideToggle("Rampage/Unreal",isOn:$o.rampageAuto,symbol:"play.rectangle.fill")
                        GuideNote("Press Play in editor")
                    }
                }
                GuideGroup("Layouts",icon:"slider.horizontal.3") {
                    GuideToggle("Read downloaded Steam layouts",isOn:$o.readLayouts)
                    GuideNote("Your bindings in Controls → WASD take priority over imported keys.")
                    if o.automaticGames {
                        Divider()
                        GuideToggle("Try Xbox if no layout matches",isOn:$o.preferXbox)
                        GuideNote("Use gamepad support when available. Other games fall back to keyboard and mouse if macOS blocks the virtual controller.")
                        if o.preferXbox {
                            Divider()
                            GuideToggle("Native Steam Input in Steam games",isOn:$o.allowNativeSteam)
                            if o.allowNativeSteam {GuideNote("Steam handles game controls and both pads. Turn off Guide Button Focuses Steam in Steam’s controller settings to prevent it taking focus.")}
                        }
                    }
                    Divider()
                    GuideToggle("Swap Start and Select",isOn:$o.swapMenu)
                }
            }

        }
    }
    private var ipadPage:some View {
        VStack(alignment:.leading,spacing:19) {
            GuideCard {
                GuideToggle("Cross to iPad automatically",isOn:$o.autoCross,symbol:"ipad")
                Picker("Mac edge",selection:$o.crossingEdge) {
                    ForEach(CrossingEdge.allCases,id:\.self) {Text($0.rawValue).tag($0)}
                }.pickerStyle(.segmented).tint(guideAccent.opacity(0.32)).disabled(!o.autoCross)
                HStack(spacing:11) {
                    Circle().fill(o.bridgeStatus == .ready ? guideAccent:.orange).frame(width:7,height:7)
                    Text(o.bridgeStatus == .ready ? (o.remoteFocus ? "iPad has keyboard focus":"iPad helper ready"):o.bridgeStatus.label)
                        .foregroundStyle(o.bridgeStatus == .ready ? guideAccent:.orange)
                        .font(.system(size:13,weight:.medium))
                    Spacer(minLength:0)
                    if o.autoCross && o.crossingEdge == .right && o.bridgeStatus == .ready {
                        Button("Test crossing") {o.testStickCrossing()}.buttonStyle(GuideButton())
                            .help("Start on the Mac. The pointer will move right and return without clicking.")
                    }
                }
                if o.speedUnavailable || o.lastAction != "Press Steam to check routing" {
                    GuideNote(o.speedUnavailable ? "Controller speed unavailable":o.lastAction)
                }
            }
            if o.autoCross && o.crossingEdge == .right && o.bridgeStatus == .ready {
                DisclosureGroup("Test video and window controls") {
                    GuideCard {
                        GuideNote("Start on the Mac with both sticks centered. Each test crosses to iPad and returns. For video tests, line up the pointer with the player first.")
                        HStack {
                            Button(o.padFullscreen == .window ? "Toggle app window":"Test video fullscreen") {o.testStickCrossing(.fullscreen)}
                            Button("Lower video") {o.testStickCrossing(.lower)}
                            if !o.dockedVideo {Button("Close iPad window or tab") {o.testStickCrossing(.close)}}
                        }.buttonStyle(GuideButton()).disabled(o.checkingPad || !connected || o.layer != .desk)
                        Divider()
                        HStack {
                            if o.canTryRemote {
                                Button("Return to Mac"){o.returnToMac()}.buttonStyle(GuideButton())
                                if !o.cards.active {Button("Test right stick"){o.tryStickRight()}.buttonStyle(GuideButton()).help("Move right one step without clicking.")}
                            } else {
                                Button("Move to iPad"){o.testStickCrossing(.stay)}
                                    .buttonStyle(GuideButton()).disabled(o.checkingPad || !connected || o.layer != .desk)
                            }
                            Button("Show open apps"){o.trySwitcher()}
                                .buttonStyle(GuideButton()).disabled(o.checkingPad || !connected || o.layer != .desk)
                            GuideNote("Leaves the pointer on iPad. Aim at a card with the right stick or D-pad.")
                        }
                        if o.canTryRemote {
                            HStack {
                                ForEach([Physical.left,.up,.down,.right],id:\.self) { direction in
                                    Button(direction.rawValue){o.tryDirection(direction)}
                                        .accessibilityLabel("D-pad " + direction.rawValue)
                                }
                                Button("A · Select"){o.trySelect()}
                                Button(o.dockedVideo && !o.cards.active ? "Tap B":"B · Back"){if o.canTryRemote {o.tapRemoteB()}}
                                if o.cards.active {
                                    Button("Swipe card"){o.tryCardSwipe()}
                                }
                            }.buttonStyle(GuideButton())
                            HStack {
                                if !o.cards.active {
                                    Button("Scroll up"){o.tryScroll(down:false)}
                                    Button("Scroll down"){o.tryScroll(down:true)}
                                    Button("Tap Select"){o.tryPlayer()}
                                    Button("Control Center"){if o.canTryRemote {o.requestPad(.controlCenter)}}
                                }
                            }.buttonStyle(GuideButton())
                            HStack {
                                Button("Home"){if o.canTryRemote {o.requestPad(.home)}}
                                Button("Play or pause"){if o.canTryRemote {o.requestPad(.play)}}
                                if !o.cards.active {
                                    Button("Previous section"){o.trySection(back:true)}
                                    Button("Next section"){o.trySection(back:false)}
                                }
                            }.buttonStyle(GuideButton())
                            GuideNote("Use Voice Control to try these buttons while the pointer is on iPad. Swipe card uses your Steam gesture and can close the app under the pointer.")
                        }
                    }
                }.font(.system(size:13,weight:.medium))
            }
            GuideGroup("Button actions",icon:"dpad.fill") {
                GuideNote("The D-pad moves the iPad focus outline. A selects. LB goes to the previous section. Y or RB goes to the next. With Video with Dock and Space, hold Up or Down to scroll.")
                Group {
                    HStack {
                        Text("A / R4 selects with")
                        Spacer()
                        Picker("Confirm item",selection:$o.padConfirmation) {
                            ForEach(PadConfirmation.allCases,id:\.self) {Text($0.rawValue).tag($0)}
                        }.labelsHidden().frame(width:196)
                    }
                    GuideNote(o.padConfirmation.focusNext ? "Sends Tab after every selection to focus the next group. Use a single key if this skips an item." : "Hold Select and tap Y to switch A between Space for buttons and ⌘O for Files. This setting applies across iPad apps.")
                }
                Divider()
                HStack {
                    Text("Select")
                    Spacer()
                    Picker("Fullscreen action",selection:$o.padFullscreen) {
                        ForEach(PadFullscreen.allCases,id:\.self) {Text($0.rawValue).tag($0)}
                    }.labelsHidden().frame(width:196)
                }
                GuideNote(selectHint)
                GuideNote("iPad volume · Hold Steam and slide on the right pad to toggle Control Center. Drag the volume slider with RT and the right stick.")
                Divider()
                GuideToggle("B lowers the YouTube player",isOn:$o.miniPlayer)
                if o.dockedVideo {
                    GuideNote("After using A, move the right stick or pad into the upper half of the video. Tap B or flick down from the top edge of the left pad to lower it. Start nearer the middle to scroll. On a channel, hold B to move the outline between sections. Release on YouTube’s Home icon and press A. R5 sends Back.")
                    GuideNote("Tap Steam for Home. Hold Steam to show open apps. While Video with Dock, Space and B lowering are on, this applies to every iPad app.")
                } else if o.miniPlayer {
                    GuideNote("Point at the video and tap B to lower it. With an item highlighted, B goes back. Hold B or use R5 for Back.")
                }
                Divider()
                if !o.dockedVideo {
                    Picker("Tap Steam",selection:Binding(get:{o.swipeInstead ? 2:(o.closeWindow ? 0:1)},set:{o.swipeInstead = $0 == 2;o.closeWindow = $0 == 0})) {
                        Text("Close window").tag(0)
                        Text("Home").tag(1)
                        Text("Swipe assist").tag(2)
                    }.pickerStyle(.segmented).tint(guideAccent.opacity(0.32))
                    if o.swipeInstead {GuideNote("After tapping Steam, swipe down past the bottom edge twice with the right pad.")}
                }
                DisclosureGroup("App Switcher",isExpanded:$cardSettings) {
                    VStack(alignment:.leading,spacing:10) {
                        GuideNote("Hold Steam for open apps. Aim at a card and swipe up on the left pad, or tap Steam. To clear several, hold Start and pause over each card in turn. Release to stop. B leaves the switcher.")
                        Picker("Card gesture",selection:$o.cardSwipe) {
                            ForEach(CardSwipe.allCases,id:\.self) {Text($0.rawValue).tag($0)}
                        }.pickerStyle(.segmented).tint(guideAccent.opacity(0.32)).disabled(!o.protectPages)
                        if o.protectPages {
                            GuideNote(o.cardSwipe.hint)
                            GuideNote(o.cardSwipe == .scroll || o.cardSwipe == .reverse
                                ? "Aim again and press X for a quick flick."
                                : "If a card springs back, aim again and press X to scroll it up.")
                        } else {GuideNote("Enable matched movement below to swipe cards.")}
                    }.padding(.top,7)
                }
            }
            GuideGroup("Pointer and swipes",icon:"cursorarrow") {
                GuideToggle("Match Mac movement and filter diagonal swipes",isOn:$o.protectPages)
                HStack(spacing:8) {
                    GuideSpeed(title:"iPad speed",value:$o.iPadScale,range:0.2...2.5,step:0.1,format:"%.1f×")
                    Button("Reset"){o.iPadScale=Orbit.defaultPadGain}
                }.disabled(!o.protectPages)
                GuideToggle("Stop at the first Home page",isOn:$o.guardWidgets).disabled(!o.protectPages)
                GuideNote("Select + ↑ or ↓ adjusts speed. On the first Home page, press Select + ← to mark it. Press Select + → inside apps to scroll freely.")
            }
            GuideGroup("Other shortcuts") {
                GuideMappings(rows:[
                    ("Right pad or stick","Move the pointer. Click either stick to select."),
                    ("Left pad or stick","Swipe through pages or scroll. In the App Switcher, flick the left pad up to dismiss a card."),
                    ("Y","Move focus to the next section."),
                    ("Steam + left pad","Swipe left or right to seek in players that support arrow keys."),
                    ("•••","Select a text field, then press to dictate on iPad."),
                    ("Start","Play or pause. In the App Switcher, dismiss the aimed card."),
                    ("LB / RB","Previous or next section."),
                    ("L4 / L5","Forward or back."),
                    ("B / R5",o.miniPlayer ? "Lower video or go back / always go back.":"Go back."),
                    ("X","Backspace.")
                ])
                Link("Set up iPad dictation",destination:URL(string:"https://support.apple.com/guide/ipad/ipad55d35a41/ipados")!)
                    .foregroundStyle(guideAccent).font(.system(size:13,weight:.medium))
            }
        }
    }
    private var selectHint:String {
        switch o.padFullscreen {
        case .window:return "Tap to toggle the app window. Hold to send F to the player."
        case .player:return "Tap to send F to a supported video player. Hold for the app window."
        case .docked:return "Aim inside the video, away from the title bar. Tap Select to expand or collapse the player. Hold to swipe down. This leaves the window size and Dock setting alone."
        case .swipe:return "Point at a YouTube video in landscape. Tap Select to expand or exit. Hold for the app window."
        case .doubleClick:return "Point at a player that supports double-click. Hold for the app window."
        }
    }
    private var outlineSetting:some View {
        HStack(spacing:12) {
            Text("Highlight color")
            Spacer()
            ColorPicker("Highlight color",selection:Binding(get:{Color(nsColor:o.highlight)},set:{o.highlight=NSColor($0)}),supportsOpacity:false)
                .labelsHidden().accessibilityLabel("D-pad highlight color")
            Button("Use white"){o.highlight = .white}.buttonStyle(GuideButton())
        }
    }
    @ViewBuilder private var settingsPage:some View {
        switch settingsTab {
        case .general: generalSettings
        case .games: gamingPage
        case .motion: motionSettings
        case .profiles: GuideGroup("Profiles and backups",icon:"person.crop.square.stack") {ProfileTools(o:o)}
        case .capture: CaptureSettings(capture:o.capture)
        case .feedback: FeedbackSettings()
        }
    }
    private var motionSettings:some View {
        VStack(alignment:.leading,spacing:19) {
            GuideGroup("Pointer and scrolling",icon:"cursorarrow") {
                GuideSpeed(title:"Right trackpad",value:$o.padSpeed,format:"%.2f×")
                GuideSpeed(title:"Right stick",value:$o.speed,format:"%.2f×")
                GuideSpeed(title:"Scrolling",value:$o.scrollSpeed,format:"%.2f×")
                GuideToggle("Reverse scrolling",isOn:$o.reverseScroll)
                GuideNote("Vertical scrolling settings apply to both Mac and iPad. Home Screen swipes are separate.")
                GuideToggle("Two-trackpad gestures",isOn:$o.gestures)
                if o.gestures {GuideNote("On Mac, touch both pads together. Spread or pinch to zoom in supported apps. Swipe both thumbs up for Mission Control.")}
                outlineSetting
                Divider()
                HStack {
                    GuideNote("Hold the right stick down for precision.")
                    Spacer()
                    Button("Reset speeds"){o.padSpeed=Orbit.defaultPadSpeed;o.speed=Orbit.defaultStickSpeed;o.scrollSpeed=1}
                }
            }
            GuideGroup("Haptics",icon:"waveform") {
                GuideSpeed(title:"Strength",value:$o.strength,range:0...1,format:"%.0f%%",multiplier:100)
                GuideToggle("Feel ticks while sliding and changing keys",isOn:$o.texture).disabled(o.strength == 0)
                haptics
            }
        }
    }
    private var generalSettings:some View {
        VStack(alignment:.leading,spacing:18) {
            GuideCard {
                HStack(spacing:12) {
                    if let art=Bundle.main.image(forResource:"ControllerMark") {
                        Image(nsImage:art).resizable().scaledToFit().frame(width:72,height:48).accessibilityHidden(true)
                    }
                    VStack(alignment:.leading,spacing:4) {
                        Text("Steam Controller").fontWeight(.semibold)
                        GuideNote(connected ? o.transport+(battery.map{"   ·   \($0)% battery"} ?? ""):o.permissionsOK ? "Disconnected":"Set up controller access")
                    }
                    Spacer()
                    Button {o.findController()} label:{
                        Label(o.finding ? "Stop tune":"Find controller",systemImage:o.finding ? "stop.circle":"waveform")
                    }.buttonStyle(GuideButton())
                        .disabled(!o.finding && (!connected || o.layer == .steam))
                        .help(o.finding ? "Silence the controller":"Play a short tune through the connected controller")
                }
                Divider()
                GuideNote("Click the controller icon in the menu bar to check the battery. Alerts appear at 15% and 5%.")
            }
            overrideCard
            GuideCard {
                GuideToggle("Open the keyboard for controller clicks in text fields",isOn:$o.auto)
                GuideToggle("Motion gestures",isOn:$o.shakeEnabled,symbol:"gyroscope")
                GuideNote(o.shakeEnabled ? "Shake for two seconds to ask before clearing text. Gyro aiming stays off." : "Gyro aiming and shake gestures are off in this app. Native Steam Input uses its own settings.")
                GuideToggle("Start at login",isOn:$login)
                    .onChange(of:login) { _,value in
                        do {
                            if value && SMAppService.mainApp.status != .enabled {try SMAppService.mainApp.register()}
                            if !value && SMAppService.mainApp.status == .enabled {try SMAppService.mainApp.unregister()}
                            error=""
                        } catch {
                            self.error=error.localizedDescription
                            login=SMAppService.mainApp.status == .enabled
                        }
                    }
                if !error.isEmpty {Text(error).foregroundStyle(.orange)}
            }
            UpdateSettings()
            let version=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String
            HStack(spacing:16) {
                VStack(alignment:.leading,spacing:4) {
                    Text("Steam Controller for Mac   ·   \(version ?? "0.0.2")").font(.system(size:13,weight:.semibold))
                    GuideNote("Made by Jesse Dalba")
                }
                Spacer()
                HStack(spacing:16) {
                    Link(destination:Creator.support) {
                        Label("Support Florida Man",systemImage:"heart")
                    }.help("Support Florida Man on GoFundMe").accessibilityLabel("Support Florida Man on GoFundMe")
                    Link(destination:Creator.donate) {
                        Label("Support the programmer",systemImage:"arrow.up.right")
                    }.help("Open Cash App for $JesseDalba").accessibilityLabel("Support the programmer on Cash App")
                }.font(.system(size:13,weight:.medium)).foregroundStyle(guideAccent)
            }.padding(.horizontal,2)
        }
    }
    private var haptics:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:9) {
                Button("Test left"){o.pulse(.left)}
                Button("Test right"){o.pulse(.right)}
                Button("Test both"){o.pulse()}
            }.buttonStyle(GuideButton()).disabled(o.strength == 0 || !connected || o.layer == .steam)
            if o.vibrationError {Text("Haptic command failed. Reconnect the controller.").foregroundStyle(.orange)}
        }
    }
    private var accessPage:some View {
        VStack(alignment:.leading,spacing:18) {
            GuideGroup("Typing",icon:"keyboard") {
                GuideToggle("Use only the D-pad to type",isOn:$o.dpadOnly)
                GuideToggle("Rest a thumb on a key to type",isOn:$o.dwell).disabled(o.dpadOnly)
                if o.dwell && !o.dpadOnly {
                    GuideSpeed(title:"Rest time",value:$o.dwellTime,range:0.35...1.5,format:"%.2f s")
                    GuideNote("Wait until the bar fills. Lift or move to type again. Return and Done always require a click.")
                }
                Divider()
                GuideToggle("Use the full keyboard on either pad",isOn:$o.fullPads).disabled(o.dpadOnly)
                GuideNote("Each pad reaches every key. Turn this off to split the layout between your thumbs.")
            }
            GuideGroup("Sensitivity",icon:"slider.horizontal.3") {
                GuideSpeed(title:"Stick dead zone",value:$o.dead,range:0.06...0.4,step:0.01,format:"%.0f%%",multiplier:100)
                GuideNote("Increase the dead zone if the pointer moves when both sticks are centered.")
                Divider()
                GuideSpeed(title:"Key repeat",value:$o.repeatRate,range:0.4...1.6,step:0.1,format:"%.1f×")
            }
            Button("Restore accessibility defaults"){
                o.dpadOnly=false;o.dwell=false;o.dead=0.17;o.repeatRate=1;o.fullPads=false;o.dwellTime=0.7
            }.buttonStyle(GuideButton())
        }
    }
    private var permissionsPage:some View {
        VStack(alignment:.leading,spacing:19) {
            GuideCard {
                HStack(spacing:14) {
                    Image(systemName:o.permissionsOK ? "checkmark.shield.fill":"lock.shield")
                        .font(.system(size:34)).foregroundStyle(o.permissionsOK ? guideAccent:.orange)
                    VStack(alignment:.leading,spacing:6) {
                        Text(o.permissionsOK ? "Access granted":o.access && o.listen ? "Reopen to finish":"Connect your controls")
                            .font(.system(size:18,weight:.semibold))
                        GuideNote(o.permissionsOK ? (o.controllerMode ? "Controller active":"Access is ready. Check the controller connection if it stays idle.") : "Enable Steam Controller for Mac in both lists, then reopen the app.")
                    }
                }
            }
            GuideCard {
                permissionRow("Accessibility","Move the pointer and interact with controls.",enabled:o.access) {
                    _=AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary)
                    settings("Accessibility")
                }
                Divider()
                permissionRow("Input Monitoring","Read buttons, sticks, triggers and trackpads.",enabled:o.listen) {
                    IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
                    settings("ListenEvent")
                }
            }
            if !o.permissionsOK {
                GuideNote("If the app is missing, drag it from Finder into each list. If both switches are on but access is denied, remove the old entry and add the installed app again.")
                Button("Reveal in Finder"){NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])}
                    .buttonStyle(GuideButton())
            } else {
                Button("Test inputs"){o.page=7}.buttonStyle(GuideButton())
            }
        }
    }
    private func permissionRow(_ title:String,_ help:String,enabled:Bool,action:@escaping()->Void)->some View {
        HStack(spacing:14) {
            VStack(alignment:.leading,spacing:6) {
                Text(title).font(.headline)
                GuideNote(help)
            }
            Spacer(minLength:8)
            Button(action:action) {
                if enabled {Label("Enabled",systemImage:"checkmark.circle.fill").foregroundStyle(guideAccent)}
                else {Text("Allow "+title)}
            }.buttonStyle(GuideButton(primary:!enabled))
                .accessibilityLabel(enabled ? title+" enabled":"Allow "+title)
        }
    }
    private func settings(_ item:String) {
        if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_"+item) {NSWorkspace.shared.open(url)}
    }
    private func reopen() {
        let config=NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance=true
        NSWorkspace.shared.openApplication(at:Bundle.main.bundleURL,configuration:config) {app,_ in if app != nil {NSApp.terminate(nil)}}
    }
    private var testPage:some View {
        let p=o.sample
        return VStack(alignment:.leading,spacing:16) {
            GameComparisonCard(o:o)
            GuideCard {
                HStack(spacing:16) {
                    VStack(alignment:.leading,spacing:11) {
                        Text(o.testing ? "Testing inputs":"Live preview").font(.system(size:18,weight:.semibold))
                        GuideNote(o.testing ? "Press B or R5 to end the test. Desktop actions are paused.":"Start the test, then move the sticks and touch both pads.")
                        Button(o.testing ? "End test":o.layer != .desk ? "Use desktop":"Start test") {
                            if !o.permissionsOK {o.page=5}
                            else if o.layer != .desk {o.change(.desk)}
                            else {o.setTesting(!o.testing)}
                        }.buttonStyle(GuideButton(primary:true)).disabled(!o.live && o.permissionsOK && !o.testing)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    SteamPadDrawing(report:p).frame(width:280,height:166).shadow(color:.black.opacity(0.3),radius:9,y:7)
                }
                HStack(spacing:12) {
                    Text("LT");ProgressView(value:min(1,Double(p.lt)/32767)).tint(GuideColors.cool)
                    ProgressView(value:min(1,Double(p.rt)/32767));Text("RT")
                }.font(.system(size:12,weight:.semibold))
            }
            GuideCard {XboxReference(steam:p.gameAxes(dead:o.dead,mode:o.gamePadMode),connected:o.live,mode:o.gamePadMode)}
            GuideCard {inputIndicators}
            haptics
        }
    }
    private var inputIndicators:some View {
        let p=o.sample
        let names=["A","B","X","Y","•••","R3","Start","R4","R5","RB","Down","Right","Left","Up","Select","L3","Steam","L4","L5","LB","R stick touch","R pad","R click","RT","L stick touch","L pad","L click","LT","R grip","L grip"]
        let targets=[0,2,3,4,5,6,7,9,10,11,12,13,14,15,16,17,18,19,21,25]
        let hits=targets.filter{o.litButtons & (1 << $0) != 0}.count
        let held=names.indices.filter{p.held(1 << $0)}.map{names[$0]}
        return VStack(alignment:.leading,spacing:12) {
            HStack {
                Text(hits==targets.count ? "All inputs tested":"Button check").font(.headline)
                Spacer()
                Text("\(hits) / \(targets.count)").monospacedDigit().foregroundStyle(guideAccent)
            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6),count:10),spacing:6) {
                ForEach(targets,id:\.self) {i in
                    let lit=o.litButtons & (1 << i) != 0
                    Text(names[i]).font(.system(size:12,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth:.infinity,minHeight:28)
                        .foregroundStyle(lit ? .black:.white.opacity(0.80))
                        .background(lit ? (p.held(1 << i) ? rightColor:guideAccent):.white.opacity(0.065),in:RoundedRectangle(cornerRadius:7))
                        .accessibilityValue(lit ? "Tested":"Not tested")
                }
            }
            Text(held.isEmpty ? "No buttons held":held.joined(separator:"  ·  "))
                .lineLimit(1).foregroundStyle(held.isEmpty ? GuideColors.secondary:guideAccent)
                .font(.system(size:13,weight:.medium))
        }
    }
}


private struct GameComparisonCard:View {
    @ObservedObject var o:Orbit
    @StateObject private var test=GameComparison()
    private let axes=["LX","LY","RX","RY","LT","RT"]
    private var summary:String {
        let a=test.steam,b=test.xbox
        guard a.connected && b.connected else {return "Connect both controllers to compare support."}
        let buttons=(a.supported ^ b.supported).nonzeroBitCount
        let axes=(a.axisSupport ^ b.axisSupport).nonzeroBitCount
        if buttons+axes>0 {return "Support differs · \(buttons) buttons · \(axes) axes"}
        return "Standard button and axis support matches"
    }
    var body:some View {
        GuideCard {
            HStack {
                Label("Game input comparison",systemImage:"gamecontroller")
                    .font(.system(size:16,weight:.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(test.running ? "Stop comparison":"Compare controllers") {
                    if test.running {test.stop();return}
                    guard o.permissionsOK else {o.page=5;return}
                    if o.layer != .steam || o.switchedByUser {o.useNativeController()}
                    test.start()
                }.buttonStyle(GuideButton(primary:!test.running))
            }
            if test.running || test.steam.connected || test.xbox.connected {
                Text(test.running ? summary:"Last input test").font(.system(size:13,weight:.semibold)).foregroundStyle(guideAccent)
                HStack(alignment:.top,spacing:14) {
                    device("Steam Controller",test.steam)
                    Divider()
                    device("Xbox",test.xbox)
                }
                GuideNote(test.running ? "Press each button, move both sticks and squeeze both triggers. Gold means active, blue means tested, gray means untested and a dash means unsupported." : "These are the last readings before the gamepad reader closed. Start a new comparison to clear them.")
            } else {
                GuideNote("Switch to Controller mode to compare the inputs a game can read from each device.")
            }
            if !test.status.isEmpty {GuideNote(test.status)}
        }
        .onDisappear {if test.running {test.stop()}}
        .onChange(of:o.layer) {_,layer in if layer != .steam && test.running {test.stop()}}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didResignActiveNotification)) {_ in
            if test.running {test.stop()}
        }
    }
    private func device(_ title:String,_ r:GameReading)->some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Text(title).font(.system(size:14,weight:.semibold))
                Spacer()
                Text(r.connected ? "Slot \(r.slot)":"Offline").foregroundStyle(GuideColors.secondary)
            }
            if r.connected {
                Text(r.name).lineLimit(1).help(r.name).foregroundStyle(GuideColors.secondary)
                Text("\((r.seen & r.supported).nonzeroBitCount)/\(r.supported.nonzeroBitCount) buttons pressed  ·  \((r.moved & r.axisSupport).nonzeroBitCount)/\(r.axisSupport.nonzeroBitCount) axes moved")
                    .monospacedDigit().fixedSize(horizontal:false,vertical:true)
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:5),spacing:4) {
                    ForEach(GameReading.labels.indices,id:\.self) {i in
                        control(GameReading.labels[i],i,r.supported,r.buttons,r.seen)
                    }
                }
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:3),spacing:4) {
                    ForEach(axes.indices,id:\.self) {i in
                        let value=r.axes[i]
                        let active:UInt32=abs(value)>0.08 ? 1 << i:0
                        control(axes[i],i,r.axisSupport,active,r.moved,value:String(format:"%.2f",value))
                    }
                }
                if r.pads>0 {
                    Text("Pads · \(r.touches.nonzeroBitCount) active · \(r.touchHistory.nonzeroBitCount)/\(r.pads) touched")
                        .foregroundStyle(GuideColors.secondary)
                }
            } else {GuideNote("Waiting for a connection")}
        }.font(.system(size:12)).frame(maxWidth:.infinity,alignment:.leading)
    }
    private func control(_ label:String,_ index:Int,_ support:UInt32,_ live:UInt32,_ history:UInt32,value:String?=nil)->some View {
        let bit=UInt32(1)<<index
        let available=support & bit != 0,active=live & bit != 0,seen=history & bit != 0
        let state = !available ? "Unsupported":active ? "Active":seen ? "Tested":"Untested"
        let tint:Color = !available ? .clear:active ? rightColor:seen ? guideAccent.opacity(0.22):.white.opacity(0.07)
        let suffix = available ? (value.map{" "+$0} ?? ""):" –"
        return Text(label+suffix).font(.system(size:11,weight:.semibold)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.75)
            .frame(maxWidth:.infinity,minHeight:23)
            .foregroundStyle(!available ? GuideColors.secondary:active ? GuideColors.sidebar:seen ? guideAccent:.white)
            .background(tint,in:RoundedRectangle(cornerRadius:5))
            .accessibilityLabel(label).accessibilityValue(state+suffix).help(state)
    }
}

// Read the physical reference only while Input test is visible. Never claim
// the Xbox controller, set its handlers or send it haptic commands.
private struct XboxReference:View {
    let steam:Pad
    let connected:Bool
    let mode:GamePadMode
    var body:some View {
        TimelineView(.periodic(from:.now,by:0.12)) { _ in
            let xbox=GCController.controllers().first {
                $0.productCategory.localizedCaseInsensitiveContains("xbox") ||
                $0.vendorName?.localizedCaseInsensitiveContains("xbox") == true
            }
            VStack(alignment:.leading,spacing:9) {
                Label("Compare game controls",systemImage:"gamecontroller").font(.headline)
                HStack(alignment:.top,spacing:20) {
                    VStack(alignment:.leading,spacing:7) {
                        Text("Steam Controller").foregroundStyle(guideAccent)
                        if connected {
                            readings("Left",steam.lx,steam.ly,Double(steam.lt)/32767)
                            readings("Right",steam.rx,steam.ry,Double(steam.rt)/32767)
                        } else {Text("Waiting for input")}
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    VStack(alignment:.leading,spacing:7) {
                        Text("Xbox reference").foregroundStyle(guideAccent)
                        if let gp=xbox?.extendedGamepad {
                            readings("Left",Double(gp.leftThumbstick.xAxis.value),Double(gp.leftThumbstick.yAxis.value),Double(gp.leftTrigger.value))
                            readings("Right",Double(gp.rightThumbstick.xAxis.value),Double(gp.rightThumbstick.yAxis.value),Double(gp.rightTrigger.value))
                        } else {Text("Waiting for input")}
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }
                GuideNote(mode == .split ? "Preview of this app’s stick mapping. Hold a pad off center to keep moving or aiming. Lift to return to the stick." : "Both pads control the right stick in this preview. The left stick controls movement.")
                if let gp=xbox?.extendedGamepad {
                    let values=[("A",gp.buttonA),("B",gp.buttonB),("X",gp.buttonX),("Y",gp.buttonY),
                                ("LB",gp.leftShoulder),("RB",gp.rightShoulder),("↑",gp.dpad.up),
                                ("↓",gp.dpad.down),("←",gp.dpad.left),("→",gp.dpad.right)]
                    let down=values.filter{$0.1.isPressed}.map{$0.0}
                    Text("Xbox · " + (down.isEmpty ? "No buttons held":down.joined(separator:"  ·  "))).font(.callout)
                } else {
                    GuideNote("No Xbox input available through macOS. Connect or wake the controller to compare sticks, triggers and buttons.")
                }
            }
        }
    }
    private func readings(_ side:String,_ x:Double,_ y:Double,_ trigger:Double)->some View {
        VStack(alignment:.leading,spacing:4) {
            Text(side).font(.subheadline.bold())
            Text(String(format:"X %+.2f  Y %+.2f",x,y))
                .font(.system(size:12,design:.monospaced))
            ProgressView(value:min(1,max(0,trigger))).tint(guideAccent).accessibilityLabel(side+" trigger")
        }
    }
}
