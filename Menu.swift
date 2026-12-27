import SwiftUI

enum PadArtwork {
    static let controller:NSImage = {
        let image = Bundle.main.image(forResource:"Trackpads") ?? NSImage(systemSymbolName:"gamecontroller.fill",accessibilityDescription:nil)!
        image.size = NSSize(width:23,height:23)
        image.isTemplate = true
        image.accessibilityDescription = "Steam Controller for Mac"
        return image
    }()
    static let recording:NSImage = {
        let icon=NSImage(size:controller.size,flipped:false) { rect in
            controller.draw(in:rect)
            NSColor.black.setFill()
            NSBezierPath(ovalIn:NSRect(x:17,y:17,width:5,height:5)).fill()
            return true
        }
        icon.isTemplate=true
        icon.accessibilityDescription="Recording"
        return icon
    }()
}
private struct ControllerStatusCard:View {
    let name:String
    let detail:String
    let battery:Int?
    let recording:String?
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:10) {
                Image(nsImage:Bundle.main.image(forResource:"ControllerMark") ?? PadArtwork.controller)
                    .resizable().scaledToFit().frame(width:56,height:50)
                    .accessibilityHidden(true)
                VStack(alignment:.leading,spacing:4) {
                    Text(name).font(.system(size:14,weight:.semibold))
                    Text(detail).font(.system(size:12)).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength:0)
                if let battery {
                    HStack(spacing:4) {
                        Image(systemName:battery<20 ? "battery.0percent":battery<37 ? "battery.25percent":battery<63 ? "battery.50percent":battery<88 ? "battery.75percent":"battery.100percent")
                            .accessibilityHidden(true)
                        Text("\(battery)%").monospacedDigit()
                    }.font(.system(size:12,weight:.medium))
                        .foregroundStyle(battery<=5 ? Color.red:battery<=15 ? Color.orange:.primary)
                        .accessibilityLabel("Battery \(battery) percent")
                }
            }
            if let recording {
                Divider()
                Label(recording,systemImage:"record.circle")
                    .font(.system(size:12,weight:.medium))
                    .padding(.bottom,6)
            }
        }.padding(.horizontal,12).padding(.vertical,8)
            .background(guideAccent.opacity(0.09),in:RoundedRectangle(cornerRadius:12))
            .frame(width:305,alignment:.leading)
            .accessibilityElement(children:.combine)
    }
}

extension App:NSMenuDelegate {
    func setupMenu() {
        let menu=NSMenu(title:"Steam Controller for Mac")
        menu.autoenablesItems=false
        menu.delegate=self
        item.menu=menu
        item.button?.image=PadArtwork.controller
        item.button?.imagePosition = .imageOnly
        item.button?.font = .monospacedDigitSystemFont(ofSize:12,weight:.medium)
        refreshStatus()
    }

    func refreshStatus() {
        guard let button=item.button else {return}
        // Keep the controller silhouette at a constant width. The charge
        // and capture text live in the dropdown. A dot marks active capture.
        let icon = orbit.capture.isRecording ? PadArtwork.recording:PadArtwork.controller
        if button.image !== icon {button.image=icon}
        let info = orbit.capture.isRecording ? orbit.capture.status:orbit.status
        let tooltip = "Steam Controller for Mac · "+info
        if button.toolTip != tooltip {
            button.toolTip=tooltip
            button.setAccessibilityLabel(tooltip)
        }
    }

    func menuNeedsUpdate(_ menu:NSMenu) {
        let mode=orbit.layer == .desk ? (orbit.iPadTarget ? "iPad":"Mac"):orbit.sessionLabel
        let detail = !orbit.permissionsOK ? "Controller access needed":orbit.live ? mode+"  ·  "+orbit.transport:"Disconnected"
        let recording=(orbit.capture.recordingPending || orbit.capture.isRecording) ? orbit.capture.status:nil
        Self.fillMenu(menu,target:self,detail:detail,battery:orbit.live ? orbit.hid.battery:nil,recording:recording,
                      canFind:orbit.live && orbit.hid.device != nil && orbit.layer != .steam,finding:orbit.finding)
    }

    static func fillMenu(_ menu:NSMenu,target:App?,detail:String,battery:Int?,recording:String?,canFind:Bool=false,finding:Bool=false) {
        menu.removeAllItems()
        let card=ControllerStatusCard(name:"Steam Controller",detail:detail,battery:battery,recording:recording)
        let header=NSHostingView(rootView:card)
        header.setFrameSize(header.fittingSize)
        let status=NSMenuItem()
        status.view=header
        status.title="Steam Controller · "+detail
        menu.addItem(status)
        menu.addItem(.separator())
        func command(_ title:String,_ symbol:String,_ tag:Int,key:String) {
            let entry=NSMenuItem(title:title,action:#selector(menuAction(_:)),keyEquivalent:key)
            entry.target=target
            entry.tag=tag
            entry.image=NSImage(systemSymbolName:symbol,accessibilityDescription:nil)
            menu.addItem(entry)
        }
        if let app=target {
            command(app.orbit.controllerModeOn ? "Use desktop":"Use controller","gamecontroller.fill",24,key:"")
            menu.item(withTag:24)?.toolTip="L4 + L5 + R4 + R5 + Start + Select"
            menu.item(withTag:24)?.isEnabled=app.orbit.permissionsOK
            command("Override Steam","shield.lefthalf.filled",21,key:"")
            menu.item(withTag:21)?.state=app.orbit.priorityInput ? .on:.off
            command("Automatic switching","arrow.left.arrow.right",25,key:"")
            menu.item(withTag:25)?.state=app.orbit.automaticGames ? .on:.off
            if app.orbit.automaticGames {
                command("Rampage/Unreal","play.rectangle",22,key:"")
                menu.item(withTag:22)?.state=app.orbit.rampageAuto ? .on:.off
            }
            command("Gaming settings…","gamecontroller",23,key:"")
            menu.addItem(.separator())
        }
        command(finding ? "Stop tune":"Find controller",finding ? "stop.circle":"waveform",11,key:"")
        menu.item(withTag:11)?.isEnabled = finding || canFind
        menu.item(withTag:11)?.toolTip = finding ? "Stop the controller tune" :
            canFind ? "Play a short tune through the controller":"Connect the controller and leave Game mode to play a tune."
        command("Settings…","gearshape",9,key:",")
        command("Quit Steam Controller","power",10,key:"q")
    }

    @objc private func menuAction(_ sender:NSMenuItem) {
        switch sender.tag {
        case 24:orbit.toggleControllerMode()
        case 25:orbit.automaticGames.toggle()
        case 21:orbit.priorityInput.toggle()
        case 22:orbit.rampageAuto.toggle()
        case 23:orbit.page=2;orbit.showSetup=false;openGuide()
        case 11:orbit.findController()
        case 9:
            orbit.page=4
            orbit.showSetup=false
            openGuide()
        case 10:NSApp.terminate(nil)
        default:break
        }
    }
}
