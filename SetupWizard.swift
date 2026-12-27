import SwiftUI
import IOKit.hid

/// The setup tour always lets the user move on. Permission prompts and controller
/// tests only start from the corresponding buttons.
struct SetupWizard: View {
    @ObservedObject var o: Orbit
    let finish: () -> Void

    private enum Step: Int, CaseIterable {
        case connect, access, practice, shortcuts, ipad
        var title: String {
            switch self {
            case .connect: "Connect"
            case .access: "Mac permissions"
            case .practice: "Try the controls"
            case .shortcuts: "Shortcuts"
            case .ipad: "iPad"
            }
        }
        var headline: String {
            switch self {
            case .connect: "Pair your controller"
            case .access: "Give your controller access"
            case .practice: "Try both hands"
            case .shortcuts: "Your first shortcuts"
            case .ipad: "Cross over to iPad"
            }
        }
    }

    @State private var step = Step.connect
    @State private var error = ""
    @State private var tried = false
    private let secondary = GuideColors.secondary
    private let line = Color.white.opacity(0.1)

    var body: some View {
        HStack(spacing: 0) {
            navigation.frame(width: 232)
            Rectangle().fill(line).frame(width: 1)
            VStack(spacing: 0) {
                HStack {
                    Text("STEP \(step.rawValue + 1) OF \(Step.allCases.count)")
                        .font(.system(size: 11, weight: .semibold)).tracking(1.2)
                        .foregroundStyle(secondary)
                    Spacer()
                    Button("Skip setup", action: leave)
                        .buttonStyle(SetupAction()).keyboardShortcut(.cancelAction)
                }.padding(.top, 21)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(step.headline)
                            .font(.system(size: 29, weight: .semibold))
                            .accessibilityAddTraits(.isHeader)
                        switch step {
                        case .connect: connection
                        case .access: permissions
                        case .practice: practice
                        case .shortcuts: shortcuts
                        case .ipad: ipad
                        }
                        if !error.isEmpty {
                            Label(error, systemImage: "exclamationmark.triangle")
                                .font(.callout).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.top, 15).padding(.bottom, 22)
                    .frame(maxWidth: 720, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }.id(step)
                Rectangle().fill(line).frame(height: 1)
                HStack {
                    if let previous = Step(rawValue: step.rawValue - 1) {
                        Button { go(previous) } label: {
                            Label("Back", systemImage: "arrow.left")
                        }.buttonStyle(SetupAction())
                    }
                    Spacer()
                    Button {
                        if let next = Step(rawValue: step.rawValue + 1) { go(next) }
                        else { leave() }
                    } label: {
                        HStack(spacing: 10) {
                            Text(step == .ipad ? "Open app" : "Continue")
                            Image(systemName: "arrow.right").accessibilityHidden(true)
                        }
                    }.buttonStyle(SetupAction(primary: true)).keyboardShortcut(.defaultAction)
                }.padding(.vertical, 18)
            }.padding(.horizontal, 32)
        }
        .frame(minWidth: 860, idealWidth: 930, maxWidth: .infinity, minHeight: 550, idealHeight: 664, maxHeight: .infinity)
        .background(GuideColors.background)
        .font(.system(size: 14)).foregroundStyle(Color(white: 0.95))
        .preferredColorScheme(.dark).tint(guideAccent)
        .onDisappear { endTest() }
    }

    private var navigation: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let art = Bundle.main.image(forResource: "ControllerMark") {
                Image(nsImage: art).resizable().scaledToFit()
                    .frame(width: 108, height: 93).accessibilityHidden(true)
            }
            Text("Steam Controller\nfor Mac")
                .font(.system(size: 20, weight: .semibold)).lineSpacing(1)
                .padding(.horizontal, 9).padding(.bottom, 17)
            ForEach(Step.allCases, id: \.self) { page in
                let selected = page == step
                Button { go(page) } label: {
                    HStack(spacing: 11) {
                        if complete(page) {
                            Image(systemName: "checkmark.circle.fill")
                                .frame(width: 20).accessibilityLabel("Ready")
                        } else {
                            Text(String(page.rawValue + 1)).font(.system(size: 12, weight: .medium))
                                .frame(width: 20, height: 20)
                                .overlay(Circle().strokeBorder(.primary.opacity(0.36)))
                        }
                        Text(page.title).fontWeight(selected ? .semibold : .medium)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10).frame(height: 39)
                    .foregroundStyle(selected ? Color.white : Color(white: 0.76))
                    .background(selected ? guideAccent.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer(minLength: 12)
            Button(action: openGuide) {
                Label("Full setup guide", systemImage: "book")
            }.buttonStyle(SetupAction()).help("Open the detailed guide in TextEdit")
        }
        .padding(.horizontal, 20).padding(.top, 17).padding(.bottom, 20)
        .background(GuideColors.sidebar)
    }

    private func complete(_ page: Step) -> Bool {
        switch page {
        case .connect: o.live || o.hid.device != nil
        case .access: o.permissionsOK
        case .practice: tried
        case .shortcuts: false
        case .ipad: o.bridgeStatus == .ready && o.iPadTarget
        }
    }

    private var connection: some View {
        Group {
            note("Start with your dual-stick Steam Controller, a charged battery and Bluetooth on your Mac. You can leave Steam closed.")
            GuideCard {
                instruction("1", "Start Bluetooth pairing", "With the controller off, hold B + RB + Steam through the second chime. Wait for two blue pulses. Use LB instead of RB for the second Bluetooth slot.")
                Divider()
                instruction("2", "Select Steam Controller", "In Bluetooth, choose Connect beside Steam Ctrl (BT) FXA… A steady blue light means you’re connected.")
                HStack(spacing: 16) {
                    Button("Open Bluetooth") { openSettings("com.apple.BluetoothSettings") }
                        .buttonStyle(SetupAction())
                    Link("Valve pairing help ↗", destination: URL(string: "https://help.steampowered.com/en/faqs/view/33E8-5EDF-24E6-4CFB")!)
                }
            }
            if complete(.connect) {
                Label(o.live ? "Controller connected · " + o.transport : "Controller detected · check permissions next", systemImage: "checkmark.circle.fill")
            } else {
                note("Waiting for a controller. If Bluetooth says Connected, keep going. Input Monitoring may be needed before the app can see it.")
            }
        }
    }

    private var permissions: some View {
        Group {
            note("Turn on Steam Controller for Mac in each list. Come back here after each change. Only grant access to the copy you installed.")
            GuideCard {
                permission("Accessibility", "Move the pointer, click and type.", o.access) {
                    _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                    openSettings("com.apple.preference.security?Privacy_Accessibility")
                }
                Divider()
                permission("Input Monitoring", "Read buttons, sticks and trackpads.", o.listen) {
                    IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
                    openSettings("com.apple.preference.security?Privacy_ListenEvent")
                }
            }
            if o.permissionsOK {
                Label("Both permissions are ready.", systemImage: "checkmark.circle.fill")
            } else {
                note("Choose Quit & Reopen if prompted. If a switch is missing or stale, reveal this copy in Finder and add it to the affected list. Remove only an outdated entry for this app.")
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                    .buttonStyle(SetupAction())
            }
        }
    }

    private var practice: some View {
        let ready = o.permissionsOK && o.live && o.layer == .desk
        return VStack(alignment: .leading, spacing: 18) {
            note("Start the test before pressing anything. While the test is active, desktop controls pause. B or R5 ends the test.")
            GuideCard {
                HStack {
                    Text(o.testing ? "Test active" : "Button check").font(.headline)
                    Spacer()
                    Button(o.testing ? "End test" : "Start test") {
                        o.setTesting(!o.testing)
                    }.buttonStyle(SetupAction()).disabled(!ready && !o.testing)
                }
                HStack(spacing: 9) {
                    ForEach([Physical.a, .x, .y, .left, .right, .leftPad, .rightPad], id: \.self) { key in
                        let pressed = o.testing && o.litButtons & key.bit != 0
                        Text(key.rawValue).font(.system(size: 12, weight: .medium))
                            .frame(maxWidth: .infinity, minHeight: 31)
                            .foregroundStyle(pressed ? Color.black : Color.white)
                            .background(pressed ? Color.white : Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 6))
                            .accessibilityLabel(key.name).accessibilityValue(pressed ? "Checked" : "Waiting")
                    }
                }.onChange(of: o.litButtons) { _, value in
                    if o.testing && value != 0 { tried = true }
                }
                note("Tap A, X and Y. Press left and right on the D-pad, then click both trackpads. Each key lights up as you go.")
            }
            if ready {
                note("After the test, move the right stick or pad to point. The left stick or pad scrolls. A clicks and B goes back. Open Input test later for every button, trigger and stick.")
            } else {
                note(!o.permissionsOK ? "Finish Mac permissions first." : !o.live ? "Wake your controller, then try again." : "Return to Desktop mode to run this test.")
                Button(!o.permissionsOK ? "Mac permissions" : !o.live ? "Check Bluetooth" : "Use desktop") {
                    if !o.permissionsOK { go(.access) }
                    else if !o.live { go(.connect) }
                    else { o.change(.desk) }
                }.buttonStyle(SetupAction())
            }
        }
    }

    private var shortcuts: some View {
        Group {
            note("Squeeze all four back buttons together to see the controls whenever you need a reminder.")
            GuideCard {
                shortcut("Y", "Open the keyboard. Choose a key with the D-pad or both pads. Start sends Return and B dismisses.")
                Divider()
                shortcut("Steam + •••", "Mute or unmute the Mac. Hold Steam and swipe up or down on either pad to adjust volume.")
                Divider()
                shortcut("Start + Select", "Tap together for a screenshot. Hold for 0.8 seconds to record. Press both again to stop.")
                Divider()
                shortcut("L4 + L5 + R4 + R5 + Start + Select", "Press all six at once to switch between Controller and Desktop. Press Steam to send Escape.")
            }
            note("Captures use your Mac display and save to Movies / Steam Controller. macOS may ask for Screen Recording access on first use. Recordings are silent.")
        }
    }

    private var ipad: some View {
        Group {
            note("Optional. Your controller stays connected to the Mac. You can finish here and set up iPad later.")
            GuideCard {
                instruction("1", "Try your Mac trackpad first", "With Universal Control enabled, push the pointer across the edge of your Mac display onto the iPad.")
                Link("Set up Universal Control ↗", destination: URL(string: "https://support.apple.com/en-us/102459")!)
                Divider()
                instruction("2", "Install the optional iPad helper", "Follow the full setup guide, then choose your Mac screen edge in iPad settings. Try the right stick across that edge.")
                Label(o.bridgeStatus == .ready ? "iPad helper ready" : "iPad helper unavailable", systemImage: o.bridgeStatus == .ready ? "checkmark.circle.fill" : "info.circle")
            }
            note("In Files, press LB or RB to switch sections. Tap the D-pad to move the highlight and A to open. B goes back one step. Press Y to move to the next section.")
        }
    }

    private func shortcut(_ title: String, _ description: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text(title).font(.system(size: 13, weight: .semibold)).frame(width: 137, alignment: .leading)
            note(description)
        }
    }
    private func instruction(_ number: String, _ title: String, _ description: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number).font(.system(size: 12, weight: .semibold))
                .frame(width: 23, height: 23).background(.white.opacity(0.11), in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                Text(title).fontWeight(.semibold)
                note(description)
            }
        }
    }
    private func permission(_ title: String, _ description: String, _ granted: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).fontWeight(.semibold)
                note(description)
            }
            Spacer(minLength: 0)
            if granted {
                Label("Enabled", systemImage: "checkmark.circle.fill")
            } else {
                Button("Allow " + title, action: action).buttonStyle(SetupAction())
            }
        }
    }
    private func note(_ value: String) -> some View {
        Text(value).foregroundStyle(secondary).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
    }
    private func endTest() {
        if o.testing { o.setTesting(false) }
    }
    private func go(_ page: Step) {
        endTest()
        error = ""
        step = page
    }
    private func leave() {
        endTest()
        finish()
    }
    private func openSettings(_ pane: String) {
        guard let url = URL(string: "x-apple.systempreferences:" + pane), NSWorkspace.shared.open(url) else {
            error = "Open System Settings from the Apple menu to continue."
            return
        }
    }
    private func openGuide() {
        endTest()
        guard let guide = Bundle.main.url(forResource: "Setup", withExtension: "md"),
              let editor = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TextEdit") else {
            error = "Open docs/Setup.md in the source package to read the guide."
            return
        }
        NSWorkspace.shared.open([guide], withApplicationAt: editor, configuration: .init()) { _, failure in
            if failure != nil {
                DispatchQueue.main.async { error = "The guide could not open in TextEdit." }
            }
        }
    }
}

private struct SetupAction: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 15).frame(height: 35)
            .foregroundStyle(primary ? Color.black : Color.white)
            .background(primary ? guideAccent : Color.white.opacity(hovering ? 0.16 : 0.09), in: RoundedRectangle(cornerRadius: 8))
            .opacity(!enabled ? 0.5 : configuration.isPressed ? 0.72 : 1)
            .contentShape(Rectangle()).onHover { hovering = $0 }
    }
}
