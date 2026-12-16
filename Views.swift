import IOKit.hid
import SwiftUI
import ServiceManagement

let guideAccent = Color(white:0.95)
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
                    Text(browsing ? "Right stick ↑↓ suggestions   •   Start to go":topHint).lineLimit(1).minimumScaleFactor(0.8).font(.system(size:16,weight:.medium))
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

private enum GuideColors {
    static let background = Color(white:0.095)
    static let sidebar = Color(white:0.075)
    static let panel = Color(white:0.137)
    static let secondary = Color(white:0.73)
    static let border = Color.white.opacity(0.105)
    static let cool = Color(white:0.84)
}

struct GuideCard<Content:View>:View {
    private let content:Content
    init(@ViewBuilder content:()->Content) {self.content=content()}
    var body:some View {
        VStack(alignment:.leading,spacing:14) {content}
            .frame(maxWidth:.infinity,alignment:.leading)
            .padding(18)
            .background(GuideColors.panel,in:RoundedRectangle(cornerRadius:11,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:11,style:.continuous).strokeBorder(GuideColors.border))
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

private struct GuideNote:View {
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
                Image(systemName:icon).font(.system(size:15,weight:.medium)).frame(width:20).foregroundStyle(selected ? Color.white:GuideColors.secondary)
                Text(title).font(.system(size:14,weight:selected ? .semibold:.medium))
                Spacer()
                if attention {Circle().fill(.orange).frame(width:7,height:7)}
            }
            .padding(.horizontal,12)
            .frame(height:35)
            .foregroundStyle(selected ? guideAccent:hovering ? .white:Color.white.opacity(0.77))
            .background(selected ? Color.white.opacity(0.14):.white.opacity(hovering ? 0.06:0),in:RoundedRectangle(cornerRadius:7))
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
    case general="General", motion="Pointer & haptics", profiles="Profiles", capture="Capture", feedback="Feedback"
}

struct ControllerFeedback {
    static let topics=["Bug report","Suggestion","Other feedback"]
    let topic:String
    let text:String
    var message:String {text.trimmingCharacters(in:.whitespacesAndNewlines)}
    var version:String {Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "0.0.1"}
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
            }.pickerStyle(.segmented).labelsHidden().tint(Color(white:0.42))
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
        "Switch between desktop controls and gameplay.",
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
        return connected ? guideAccent:GuideColors.secondary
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
        HStack(spacing:0) {
            sidebar
            Rectangle().fill(GuideColors.border).frame(width:1)
            VStack(spacing:0) {
                HStack(alignment:.center,spacing:12) {
                    VStack(alignment:.leading,spacing:5) {
                        Text(titles[page]).font(.system(size:24,weight:.semibold)).accessibilityAddTraits(.isHeader)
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
                    Picker("Settings section",selection:$settingsTab) {
                        ForEach(SettingsTab.allCases,id:\.self) {Text($0.rawValue).tag($0)}
                    }.pickerStyle(.segmented).tint(Color(white:0.42)).labelsHidden()
                        .padding(.horizontal,27).padding(.bottom,18)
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
            }.background(GuideColors.background)
        }
        .frame(minWidth:860,idealWidth:930,maxWidth:.infinity,minHeight:550,idealHeight:664,maxHeight:.infinity)
        .font(.system(size:14)).foregroundStyle(Color.white.opacity(0.94))
        .preferredColorScheme(.dark).tint(Color(white:0.72)).toggleStyle(.switch)
    }
    private var sidebar:some View {
        VStack(alignment:.leading,spacing:2) {
            HStack(spacing:7) {
                if let art=Bundle.main.image(forResource:"ControllerMark") {
                    Image(nsImage:art).resizable().scaledToFit()
                        .frame(width:48,height:48).accessibilityHidden(true)
                }
                VStack(alignment:.leading,spacing:2) {
                    Text("Steam Controller").font(.system(size:14,weight:.semibold)).fixedSize()
                    Text("for Mac").font(.system(size:12,weight:.medium)).foregroundStyle(GuideColors.secondary)
                }
            }.padding(.leading,2).padding(.bottom,12)
            ForEach(Orbit.pages,id:\.self) {i in
                if i==8 || i==7 {
                    Text(i==8 ? "Customize":"System")
                        .font(.system(size:11,weight:.semibold)).foregroundStyle(GuideColors.secondary)
                        .padding(.leading,12).padding(.top,12).padding(.bottom,3)
                }
                GuideTab(icon:symbols[i],title:titles[i],selected:page==i,attention:i==5 && !o.permissionsOK) {o.page=i}
                    .accessibilityIdentifier("OrbitSidebarItem")
            }
            Spacer(minLength:4)
            ViewThatFits(in:.vertical) {
                VStack(alignment:.leading,spacing:14) {
                    HStack(spacing:6) {
                        Text("MADE BY JESSE DALBA")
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
            }.help(o.status).padding(.vertical,11).padding(.horizontal,8)
        }
        .padding(.horizontal,14).padding(.vertical,16)
        .frame(width:218).background(GuideColors.sidebar)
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
            modeButton(.play,"WASD",icon:"keyboard",primary:false)
            modeButton(.steam,"Game",icon:"gamecontroller")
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
                            shortcut("Y",o.assignmentTitle(.y,in:profile) ?? (ipad ? "Change D-pad mode":"Open keyboard"))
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
                            ("D-pad",o.padDpad == .items ? "Move the highlight. A selects. R5 goes back.":"Move the pointer. A clicks."),
                            ("LB / RB",o.padDpad == .items ? "Previous or next section.":"Back or forward."),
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
                            ("Steam + swipe","Slide up or down on either pad for Mac volume."),
                            ("Start + Select","Tap for a screenshot. Hold for 0.8 seconds to record. Press both again to stop."),
                            ("All four rear buttons","Show the controller cheat sheet.")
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
                    GuideNote(o.layer == .steam ? "The game has control. Hold Start + Select + B for one second to return to Desktop.":"Move with the left stick and aim with the right.")
                } else {
                    functionRow("cursorarrow","Right side","Point and click")
                    functionRow("arrow.up.arrow.down","Left side",ipad ? "Swipe and scroll":"Scroll")
                    functionRow("dpad.fill","D-pad",ipad ? (o.padDpad == .items ? "Move focus":"Move pointer"):(o.macDpad == .items ? "Navigate items":"Arrow keys"))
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
            }.labelsHidden().pickerStyle(.segmented).tint(Color(white:0.42))
            if keyboardHelp {
                GuideCard {
                    Label("Two ways to type",systemImage:"hand.tap").font(.headline).foregroundStyle(guideAccent)
                    GuideNote("Point with both trackpads and press to type. Use the D-pad or left stick for one highlighted key. Rest a thumb on a pad for 0.4 seconds to switch back.")
                    Divider()
                    GuideMappings(rows:[
                        ("A or R4 / B or R5","Type the highlighted key or dismiss the keyboard."),
                        ("X / Y","Hold to delete faster or insert a space."),
                        ("LB / RB","Shift one letter or switch symbols."),
                        ("L3 or R3","Toggle Caps Lock."),
                        ("L4 / L5","Copy or paste."),
                        ("Right stick","Move the caret through text."),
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
                        }.pickerStyle(.segmented).tint(Color(white:0.42))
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
    private var gamingPage:some View {
        VStack(alignment:.leading,spacing:18) {
            Picker("Gaming options",selection:$bindings) {
                Text("Automatic switching").tag(false)
                Text("WASD controls").tag(true)
            }.labelsHidden().pickerStyle(.segmented).tint(Color(white:0.42))
            if bindings {
                GuideCard {
                    GuideMappings(rows:[
                        ("Left / right stick","Move with WASD and aim with the mouse."),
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
                    GuideToggle("Steam games",isOn:$o.steamAuto,symbol:"gamecontroller.fill")
                    GuideNote("Hand off the controller when a Steam game opens. Desktop controls return when you switch to a Mac app.")
                    Divider()
                    GuideToggle("RAMPAGE",isOn:$o.rampageAuto,symbol:"play.rectangle.fill")
                    GuideNote("Press Start in the KeysGame editor to play. Hold Start for 1.1 seconds to stop the session.")
                    HStack(spacing:18) {
                        Label("A   Jump",systemImage:"arrow.up").foregroundStyle(guideAccent)
                        Text("B   Crouch")
                        Text("L3   Sprint")
                        Text("Select   Camera")
                    }.font(.system(size:13,weight:.medium))
                }
                GuideCard {
                    GuideToggle("Swap Start and Select",isOn:$o.swapMenu)
                    GuideNote("Use this if the two small menu buttons are reversed.")
                }
            }
            HStack(spacing:7) {
                KeyToken("Start");Text("+");KeyToken("Select");Text("+");KeyToken("B")
                Text("Hold for one second to switch game mode.").foregroundStyle(GuideColors.secondary)
            }
            if o.layer == .play || o.layer == .steam {modeButton(.desk,"Use desktop",icon:"desktopcomputer")}
        }
    }
    private var ipadPage:some View {
        VStack(alignment:.leading,spacing:19) {
            GuideCard {
                GuideToggle("Cross to iPad automatically",isOn:$o.autoCross,symbol:"ipad")
                Picker("Mac edge",selection:$o.crossingEdge) {
                    ForEach(CrossingEdge.allCases,id:\.self) {Text($0.rawValue).tag($0)}
                }.pickerStyle(.segmented).tint(Color(white:0.42)).disabled(!o.autoCross)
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
                                if o.padDpad == .items && !o.cards.active {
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
                HStack {
                    Text("D-pad")
                    Spacer()
                    Picker("D-pad mode",selection:$o.padDpad) {
                        ForEach(IPadDpad.allCases,id:\.self) {Text($0.rawValue).tag($0)}
                    }.labelsHidden().pickerStyle(.segmented).tint(Color(white:0.42)).frame(maxWidth:265)
                }
                if o.padDpad == .pointer {
                    GuideSpeed(title:"Tap distance",value:$o.padTapDistance,range:PadHover.tapRange,step:4,format:"%.0f")
                    GuideNote("Tap to aim at a thumbnail. A or R4 clicks. Hold Up or Down to scroll, or Left or Right to glide. Y switches modes.")
                } else {
                    GuideNote("Tap the D-pad to move. LB and RB switch sections. A opens the highlighted item. B goes back one step. Y switches to Pointer.")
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
                GuideNote("iPad volume · Hold Steam and slide on the right pad to toggle Control Center. Drag the volume slider with RT and the right stick. The left pad adjusts Mac volume.")
                Divider()
                GuideToggle("B lowers the YouTube player",isOn:$o.miniPlayer)
                if o.dockedVideo {
                    GuideNote("Aim at the upper half of the video. Tap B or flick down from the top edge of the left pad to lower it. Start nearer the middle to scroll. On a channel, hold B to move the outline between sections. Release on YouTube’s Home icon and press A. R5 sends Back.")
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
                    }.pickerStyle(.segmented).tint(Color(white:0.42))
                    if o.swipeInstead {GuideNote("After tapping Steam, swipe down past the bottom edge twice with the right pad.")}
                }
                DisclosureGroup("App Switcher",isExpanded:$cardSettings) {
                    VStack(alignment:.leading,spacing:10) {
                        GuideNote("Hold Steam for open apps. Aim at a card and swipe up on the left pad, or tap Steam. To clear several, hold Start and pause over each card in turn. Release to stop. B leaves the switcher.")
                        Picker("Card gesture",selection:$o.cardSwipe) {
                            ForEach(CardSwipe.allCases,id:\.self) {Text($0.rawValue).tag($0)}
                        }.pickerStyle(.segmented).tint(Color(white:0.42)).disabled(!o.protectPages)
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
                    ("Y","Switch between item and pointer navigation."),
                    ("•••","Select a text field, then press to dictate on iPad."),
                    ("Start","Play or pause. In the App Switcher, dismiss the aimed card."),
                    ("LB / RB",o.padDpad == .items ? "Previous or next section.":"Back or forward."),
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
                GuideToggle("Show battery percentage in the menu bar",isOn:$o.showMenuBattery)
                GuideNote("Alerts at 15% and 5% stay on even when the percentage is hidden.")
            }
            GuideCard {
                GuideToggle("Open the keyboard for controller clicks in text fields",isOn:$o.auto)
                GuideToggle("Ask to clear text after a two-second shake",isOn:$o.shakeEnabled)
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
                    Text("Steam Controller for Mac   ·   \(version ?? "0.0.1")").font(.system(size:13,weight:.semibold))
                    GuideNote("Made by Jesse Dalba")
                }
                Spacer()
                HStack(spacing:16) {
                    Link(destination:Creator.support) {
                        Label("Support THE KEYS",systemImage:"heart")
                    }.help("Support Jesse’s game on GoFundMe").accessibilityLabel("Support THE KEYS on GoFundMe")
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
