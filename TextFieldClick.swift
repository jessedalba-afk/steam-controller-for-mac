import Cocoa

// Inspect roles and geometry only. Do not request the contents of an editor.
enum TextFieldProbe {
    static let roles:Set<String>=["AXTextField","AXTextArea","AXSearchField","AXComboBox","AXSecureTextField"]
    private static func attribute(_ el:AXUIElement,_ key:String) -> CFTypeRef? {
        var raw:CFTypeRef?
        return AXUIElementCopyAttributeValue(el,key as CFString,&raw) == .success ? raw:nil
    }
    private static func child(_ el:AXUIElement,_ key:String)->AXUIElement? {
        guard let v=attribute(el,key), CFGetTypeID(v)==AXUIElementGetTypeID() else {return nil}
        return (v as! AXUIElement)
    }
    static func editable(_ el:AXUIElement) -> Bool {
        guard let role=attribute(el,"AXRole") as? String,
              attribute(el,"AXEnabled") as? Bool != false,
              attribute(el,"AXReadOnly") as? Bool != true else {return false}
        // Chromium text areas may expose a writable value even when their
        // generic AXEditable flag is absent or false. Never read that value.
        if role=="AXTextArea" {
            var writable=DarwinBoolean(false)
            if AXUIElementIsAttributeSettable(el,"AXValue" as CFString,&writable) == .success {return writable.boolValue}
        }
        if let editable=attribute(el,"AXEditable") as? Bool {return editable}
        if role=="AXComboBox" {
            var writable=DarwinBoolean(false)
            if AXUIElementIsAttributeSettable(el,"AXValue" as CFString,&writable) == .success && !writable.boolValue {return false}
        }
        return roles.contains(role)
    }
    static func warmElectron(pid:pid_t) {
        guard let bundle=NSRunningApplication(processIdentifier:pid)?.bundleURL,
              FileManager.default.fileExists(atPath:bundle.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path),
              NSWorkspace.shared.frontmostApplication?.processIdentifier==pid else {return}
        let app=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.055)
        if attribute(app,"AXManualAccessibility") as? Bool != true {
            _=AXUIElementSetAttributeValue(app,"AXManualAccessibility" as CFString,kCFBooleanTrue)
        }
    }
    static func focusedEditor()->AXUIElement? {
        guard let pid=NSWorkspace.shared.frontmostApplication?.processIdentifier else {return nil}
        let app=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.06)
        guard let el=child(app,"AXFocusedUIElement") else {return nil}
        AXUIElementSetMessagingTimeout(el,0.06)
        return editable(el) ? el:nil
    }
    enum Target {case none, editor, address}
    static func isAddress(bundle:String,role:String,identifier:String,toolbar:Bool,web:Bool) -> Bool {
        FocusItem.browserAddress(bundle:bundle,role:role,identifier:identifier,toolbar:toolbar,web:web)
    }
    // Clear only the verified native address field, never the frontmost
    // selection. A focus change must not send a deletion to the new field.
    static func clearAddress(pid:pid_t,at point:CGPoint?=nil) {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier==pid,
              let el=focusedEditor(),let role=attribute(el,"AXRole") as? String,
              classify(el,role:role,pid:pid) == .address else {return}
        var owner:pid_t=0
        guard AXUIElementGetPid(el,&owner) == .success,owner==pid else {return}
        if let point {
            guard contains(el,point) else {return}
        } else {
            // Select + Y waits for the browser's location shortcut. If
            // typing has already begun, leave the new characters alone.
            var selection=CFRange()
            guard let range=attribute(el,"AXSelectedTextRange"),CFGetTypeID(range)==AXValueGetTypeID(),
                  AXValueGetValue(range as! AXValue,.cfRange,&selection),
                  selection.location==0,selection.length>0,
                  selection.length==attribute(el,"AXNumberOfCharacters") as? Int else {return}
        }
        _=AXUIElementSetAttributeValue(el,"AXValue" as CFString,"" as CFString)
    }
    private static func contains(_ el:AXUIElement,_ point:CGPoint)->Bool {
        guard let p=attribute(el,"AXPosition"),let s=attribute(el,"AXSize"),
              CFGetTypeID(p)==AXValueGetTypeID(),CFGetTypeID(s)==AXValueGetTypeID() else {return false}
        var origin=CGPoint.zero,size=CGSize.zero
        guard AXValueGetValue(p as! AXValue,.cgPoint,&origin),
              AXValueGetValue(s as! AXValue,.cgSize,&size) else {return false}
        return CGRect(origin:origin,size:size).contains(point)
    }
    private static func classify(_ el:AXUIElement,role:String,pid:pid_t)->Target {
        guard let bundle=NSRunningApplication(processIdentifier:pid)?.bundleIdentifier,
              Mac.browsers.contains(bundle.lowercased()) else {return .editor}
        var ancestor=child(el,"AXParent"),toolbar=false
        // A web page can have its own toolbar. Stop at its web area so
        // clicking an editor on the page never selects the URL instead.
        for _ in 0..<24 {
            guard let node=ancestor else {break}
            let parentRole=attribute(node,"AXRole") as? String ?? ""
            if ["AXWebArea","AXSheet","AXDialog"].contains(parentRole) {return .editor}
            if parentRole=="AXWindow" {break}
            if parentRole=="AXToolbar" {toolbar=true}
            ancestor=child(node,"AXParent")
        }
        return isAddress(bundle:bundle,role:role,identifier:attribute(el,"AXIdentifier") as? String ?? "",
                         toolbar:toolbar,web:false) ? .address:.editor
    }
    static func at(_ point:CGPoint,pid:pid_t)->Bool {
        target(at:point,pid:pid) != .none
    }
    static func target(at point:CGPoint,pid:pid_t)->Target {
        let app=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.075)
        let focused=child(app,"AXFocusedUIElement")
        var hit:AXUIElement?
        guard AXUIElementCopyElementAtPosition(app,Float(point.x),Float(point.y),&hit) == .success else {return .none}
        // Chrome opens a suggestions window over the address bar. Its
        // hit test returns a group in a separate window, even though the
        // focused browser field still occupies the clicked coordinates.
        if let hit,let focused,attribute(hit,"AXRole") as? String=="AXGroup",
           let role=attribute(focused,"AXRole") as? String,roles.contains(role),
           contains(focused,point),editable(focused),
           classify(focused,role:role,pid:pid) == .address {return .address}
        // A toolbar button can leave a field focused. Require the editor to
        // be in the clicked element's ancestry, never just anywhere in the app.
        for _ in 0..<9 {
            guard let el=hit else {return .none}
            AXUIElementSetMessagingTimeout(el,0.055)
            let role=attribute(el,"AXRole") as? String ?? ""
            if ["AXWindow","AXSheet","AXMenu","AXMenuItem","AXButton","AXLink","AXScrollBar"].contains(role) {return .none}
            let isFocused=focused.map{CFEqual($0,el)} == true || attribute(el,"AXFocused") as? Bool == true
            if isFocused && editable(el) {return classify(el,role:role,pid:pid)}
            hit=child(el,"AXParent")
        }
        return .none
    }
}

final class TextFieldClick {
    enum Source {
        case controller, otherMouse
        func allows(_ layer:Layer,auto:Bool) -> Bool {
            layer == .board || (self == .controller && auto && layer == .desk)
        }
    }
    // Global CG coordinates, delivered on the main thread before a new
    // keyboard is presented and when focus moves between visible editors.
    var onEditorClick: ((CGPoint) -> Void)?
    private var monitors:[Any]=[]
    private weak var orbit:Orbit?
    private var generation=0
    private var automatic=false
    private var startPoint:CGPoint?
    private let worker=DispatchQueue(label:"SteamController.TextField",qos:.userInitiated)
    private var warmedPID:pid_t? // Accessed only on the serial worker.
    private var pending:DispatchWorkItem?
    private var ignore:(NSWindow?)->Bool = {_ in false}

    func start(_ app:Orbit,ignore:@escaping (NSWindow?)->Bool) {
        guard monitors.isEmpty,!app.isTestRun else {return}
        orbit=app
        self.ignore=ignore
        let mask:NSEvent.EventTypeMask=[.leftMouseDown,.leftMouseUp]
        if let monitor=NSEvent.addGlobalMonitorForEvents(matching:mask,handler:{[weak self] in self?.mouse($0)}) {monitors.append(monitor)}
        if let monitor=NSEvent.addLocalMonitorForEvents(matching:mask,handler:{[weak self] event in
            if self?.ignore(event.window) != true {self?.mouse(event)}
            return event
        }) {monitors.append(monitor)}
    }
    func stop() {
        cancel()
        for monitor in monitors {NSEvent.removeMonitor(monitor)}
        monitors.removeAll()
    }
    func cancel() {
        invalidate()
        automatic=false
        startPoint=nil
    }
    private func invalidate() {
        generation &+= 1
        pending?.cancel()
        pending=nil
    }
    private func eligible(_ source:Source) -> Bool {
        guard let o=orbit, o.permissionsOK, o.live, !o.testing, !o.isTestRun,
              !o.iPadTarget, o.handoff==nil, !o.checkingPad, o.clearTarget==nil else {return false}
        // A manually opened keyboard also follows new fields. Only an
        // automatically opened one can be dismissed by clicking elsewhere.
        return source.allows(o.layer,auto:o.auto)
    }
    private func mouse(_ event:NSEvent) {
        // Only a controller activation may open the panel. Ordinary clicks
        // can move or dismiss it while it's already on screen.
        guard eligible(.otherMouse), let point=event.cgEvent?.location else {startPoint=nil;return}
        if event.type == .leftMouseDown {
            invalidate()
            startPoint=point
        } else {
            defer {startPoint=nil}
            guard let startPoint,hypot(point.x-startPoint.x,point.y-startPoint.y)<7 else {return}
            clicked(at:point,source:.otherMouse)
        }
    }
    func clicked(at point:CGPoint,source:Source) {
        guard eligible(source),let pid=NSWorkspace.shared.frontmostApplication?.processIdentifier else {return}
        invalidate()
        inspect(point,pid:pid,source:source,token:generation,second:false)
    }
    private func inspect(_ point:CGPoint,pid:pid_t,source:Source,token:Int,second:Bool) {
        let task=DispatchWorkItem { [weak self] in
            guard let self,token==self.generation,self.eligible(source),self.orbit?.left==false,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier==pid else {return}
            self.worker.async { [weak self] in
                let target=TextFieldProbe.target(at:point,pid:pid)
                let valid=target != .none
                // A fresh Electron window can initially expose just its
                // title bar. Let the existing delayed retry see the web tree.
                if !valid, !second, let self, self.warmedPID != pid {
                    self.warmedPID=pid
                    TextFieldProbe.warmElectron(pid:pid)
                }
                DispatchQueue.main.async { [weak self] in
                    guard let self,let o=self.orbit,token==self.generation,self.eligible(source),!o.left,
                          NSWorkspace.shared.frontmostApplication?.processIdentifier==pid else {return}
                    if valid {
                        let address = target == .address && source == .controller
                        if address {
                            TextFieldProbe.clearAddress(pid:pid,at:point)
                        }
                        self.onEditorClick?(point)
                        if o.layer == .desk {
                            o.change(.board)
                            self.automatic=true
                        }
                        o.addressBrowser=address ? pid:nil
                    } else if !second {
                        self.inspect(point,pid:pid,source:source,token:token,second:true)
                    } else if self.automatic && o.layer == .board {
                        o.change(.desk)
                    }
                }
            }
        }
        pending=task
        DispatchQueue.main.asyncAfter(deadline:.now()+(second ? 0.15:0.09),execute:task)
    }
}
