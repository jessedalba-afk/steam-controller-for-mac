// The fixture owns no controller or event monitors. Only this process is
// queried, and its invisible panel never takes focus from the user.
import Cocoa

final class FixtureApplication: NSApplication {
    override func accessibilityHitTest(_ point: NSPoint) -> Any? {
        // WindowServer doesn't route normal hit tests to an off-screen panel.
        // Delegate the selected control's real accessibility response to AppKit.
        let local = fixturePanel.convertPoint(fromScreen: point)
        return fixturePanel.contentView?.subviews.first { $0.frame.contains(local) }?.accessibilityHitTest(point)
    }
}

// Simulate only the focus bit. Roles, subroles, disabled state, parents and
// value writability come from real AppKit controls.
private weak var focused: NSView?
final class Field: NSTextField {
    override func isAccessibilityFocused() -> Bool { self === focused }
}
final class Search: NSSearchField {
    override func isAccessibilityFocused() -> Bool { self === focused }
}
final class Secure: NSSecureTextField {
    override func isAccessibilityFocused() -> Bool { self === focused }
}
final class Combo: NSComboBox {
    override func isAccessibilityFocused() -> Bool { self === focused }
}
final class Area: NSTextView {
    override func isAccessibilityFocused() -> Bool { self === focused }
}

let app = FixtureApplication.shared
app.setActivationPolicy(.prohibited)
let fixturePanel = NSPanel(contentRect: NSRect(x: -4400, y: -4400, width: 500, height: 540),
    styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
fixturePanel.alphaValue = 0
fixturePanel.ignoresMouseEvents = true
fixturePanel.hidesOnDeactivate = false
fixturePanel.isReleasedWhenClosed = false

let disabled = Field()
disabled.isEnabled = false
let selectable = Field()
selectable.isEditable = false
selectable.isSelectable = true
let readOnly = Area()
readOnly.isEditable = false
// A picker-only combo can still be focused, enabled, and exposed as AXComboBox.
let picker = Combo()
picker.isEditable = false
let samples: [(name: String, view: NSView, writable: Bool)] = [
    ("field", Field(), true), ("search", Search(), true),
    ("text area", Area(), true), ("combo", Combo(), true),
    ("secure field", Secure(), true), ("button", NSButton(), false),
    ("label", NSTextField(labelWithString: "Label"), false),
    ("selection only", selectable, false), ("disabled", disabled, false),
    ("read-only text area", readOnly, false), ("picker-only combo", picker, false)
]
let top = NSScreen.screens[0].frame.maxY
var locations = [CGPoint]()
for (i, sample) in samples.enumerated() {
    if let area = sample.view as? NSTextView {
        area.isVerticallyResizable = false
        area.isHorizontallyResizable = false
    }
    sample.view.frame = CGRect(x: 20, y: 10 + i * 48, width: 420, height: 30)
    fixturePanel.contentView!.addSubview(sample.view)
    let center = CGPoint(x: sample.view.frame.midX, y: sample.view.frame.midY)
    let point = fixturePanel.convertPoint(toScreen: center)
    locations.append(CGPoint(x: point.x, y: top - point.y))
}
fixturePanel.orderFrontRegardless()

DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) {
    let pid = getpid()
    let client = AXUIElementCreateApplication(pid)
    for (i, point) in locations.enumerated() {
        let (name, writable) = DispatchQueue.main.sync {
            focused = samples[i].view
            return (samples[i].name, samples[i].writable)
        }
        // Verify the fixture actually resolves. A failed hit test must not
        // make disabled or read-only cases pass accidentally.
        var target: AXUIElement?
        guard AXUIElementCopyElementAtPosition(client, Float(point.x), Float(point.y), &target) == .success,
              let target else { fatalError("No AppKit hit for \(name)") }
        precondition(TextFieldProbe.editable(target) == writable, "Unexpected editability for \(name)")
        precondition(TextFieldProbe.at(point, pid: pid) == writable, "Unexpected automatic keyboard for \(name)")
    }
    print("PASS   Focused field, search, text area, combo box and secure field")
    print("PASS   Button, label, selectable text, disabled field, read-only text area and picker-only combo")
    DispatchQueue.main.sync { focused = samples[0].view }
    precondition(TextFieldProbe.at(locations[0], pid: pid))
    for point in locations.dropFirst() {
        precondition(!TextFieldProbe.at(point, pid: pid), "Another control inherited a field's focus")
    }
    precondition(!TextFieldProbe.at(CGPoint(x: -8000, y: -8000), pid: pid))
    DispatchQueue.main.sync { focused = nil }
    precondition(!TextFieldProbe.at(locations[0], pid: pid))
    print("PASS   Unfocused editor, stale focus on another control, blank space and focus loss")
    DispatchQueue.main.async { app.terminate(nil) }
}
do {
    func address(_ app:String,_ role:String="AXTextField",id:String="",toolbar:Bool=true,web:Bool=false)->Bool {
        TextFieldProbe.isAddress(bundle:app,role:role,identifier:id,toolbar:toolbar,web:web)
    }
    precondition(address("com.google.Chrome") && address("com.apple.Safari",id:"WEB_BROWSER_ADDRESS_AND_SEARCH_FIELD"))
    precondition(address("org.mozilla.firefox",id:"urlbar-input",toolbar:false))
    precondition(!address("com.openai.codex") && !address("com.google.Chrome",web:true))
    precondition(!address("com.google.Chrome","AXTextArea") && !address("com.apple.Safari",toolbar:false))
    precondition(!address("com.google.Chrome","AXSecureTextField"))
    precondition(!address("org.mozilla.firefox","AXSearchField",id:"searchbar"))
    precondition(!address("com.google.Chrome",id:"find_in_page"))
    precondition(!address("com.google.Chrome",id:"omnibox",web:true))
    print("PASS   Browser addresses are distinct from web forms, passwords and app editors")
}

app.run()
