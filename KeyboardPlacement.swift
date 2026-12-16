import Cocoa

// AX and CG use the top left of the primary display. AppKit uses its bottom
// left, including for displays arranged above or to the left of that display.
enum KeyboardGeometry {
    static func cocoa(_ rect: CGRect, primaryTop: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryTop - rect.maxY, width: rect.width, height: rect.height)
    }

    static func display(_ frames: [CGRect], target: CGRect?, fallback: CGPoint) -> Int? {
        if let target {
            let areas = frames.map { frame -> CGFloat in
                let overlap = frame.intersection(target)
                return overlap.isNull ? 0 : overlap.width * overlap.height
            }
            if let best = areas.indices.max(by: { areas[$0] < areas[$1] }), areas[best] > 0 { return best }
        }
        return frames.firstIndex { $0.contains(fallback) } ?? frames.indices.first
    }

    // Keep an entire short prompt visible. In a full document protect the
    // insertion line and some surrounding context, even with a zero-width caret.
    static func protected(in screen: CGRect, field: CGRect?, caret: CGRect?, fallback: CGPoint) -> CGRect {
        let visible = field?.intersection(screen)
        if let visible, !visible.isEmpty, visible.height <= min(200, screen.height * 0.32) {
            return visible
        }
        if let caret, caret.height > 0, caret.height < screen.height * 0.3,
           screen.contains(CGPoint(x: caret.midX, y: caret.midY)) {
            return CGRect(x: caret.minX, y: caret.minY, width: max(2,caret.width), height: caret.height)
                .insetBy(dx: -12, dy: -9)
        }
        var point = fallback
        if let visible, !visible.isEmpty, !visible.contains(point) {
            point = CGPoint(x: visible.midX, y: visible.midY)
        }
        return CGRect(x: point.x - 16, y: point.y - 16, width: 32, height: 32)
    }

    static func frame(in screen: CGRect, avoiding target: CGRect, compact: Bool, previous: CGRect? = nil) -> CGRect {
        let available = screen.insetBy(dx: min(15,screen.width/16), dy: min(12,screen.height/16))
        let scale = min(compact ? 0.78 : 1, available.width / 980, screen.height * 0.62 / 465)
        let gap = min(12,screen.height/24)
        let exclusion = target.insetBy(dx: -gap, dy: -gap)
        let clear = exclusion.intersection(available)
        let below = clear.isEmpty ? available.height : max(0, clear.minY - available.minY)
        let above = clear.isEmpty ? available.height : max(0, available.maxY - clear.maxY)
        let fit = min(scale, max(below, above) / 465)
        // Avoid bouncing between edges or changing scale for every small
        // change in caret height. Always move if the line is about to be covered.
        if let previous, available.contains(previous), !previous.intersects(exclusion),
           previous.width <= 980 * scale + 0.01, previous.width >= 980 * fit * 0.92 {
            return previous
        }
        let width = 980 * fit, height = 465 * fit
        let bottom = below >= height - 0.001
        return CGRect(x: available.midX - width/2, y: bottom ? available.minY : available.maxY-height,
                      width: width, height: height)
    }
}

// No editor value, selected text, title or clipboard access. Read only the
// focused editable element's position, size and insertion range geometry.
enum KeyboardEditorProbe {
    struct Anchor {
        var field: CGRect?
        var caret: CGRect?
    }
    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element,name as CFString,&result) == .success ? result:nil
    }
    private static func child(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        guard let raw = attribute(element,name), CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        return (raw as! AXUIElement)
    }
    private static func read<T>(_ raw: CFTypeRef?, _ type: AXValueType, into result: inout T) -> Bool {
        guard let raw, CFGetTypeID(raw) == AXValueGetTypeID() else { return false }
        let value = raw as! AXValue
        return AXValueGetType(value) == type && withUnsafeMutablePointer(to: &result) { AXValueGetValue(value,type,$0) }
    }
    private static func insertion(_ editor: AXUIElement) -> CGRect? {
        var selection = CFRange()
        guard read(attribute(editor,"AXSelectedTextRange"),.cfRange,into:&selection),
              selection.location >= 0, selection.length >= 0, selection.location <= Int.max - selection.length else { return nil }
        let end = selection.location + selection.length
        // Some editors only supply bounds for a nonempty range.
        for length in 0...1 {
            var range = CFRange(location: max(0,end-length), length: length)
            guard let parameter = AXValueCreate(.cfRange,&range) else { continue }
            var raw: CFTypeRef?
            var rect = CGRect.zero
            if AXUIElementCopyParameterizedAttributeValue(editor,"AXBoundsForRange" as CFString,parameter,&raw) == .success,
               read(raw,.cgRect,into:&rect), rect.minX.isFinite, rect.minY.isFinite,
               rect.width.isFinite, rect.height.isFinite, rect.height > 0 {
                rect.size.width = max(2,rect.width)
                return rect
            }
        }
        return nil
    }

    static func locate(pid: pid_t, point: CGPoint) -> Anchor? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.05)
        let focus = child(app,"AXFocusedUIElement")
        let deadline = ProcessInfo.processInfo.systemUptime + 0.13
        func inspect(_ element: AXUIElement, focused: Bool) -> Anchor? {
            AXUIElementSetMessagingTimeout(element,0.04)
            guard let role = attribute(element,"AXRole") as? String,
                  focused || attribute(element,"AXFocused") as? Bool == true,
                  ["AXTextField","AXSearchField","AXSecureTextField","AXTextArea","AXComboBox"].contains(role)
                    || attribute(element,"AXEditable") as? Bool == true else { return nil }
            var p = CGPoint.zero, size = CGSize.zero
            var result = Anchor()
            if read(attribute(element,"AXPosition"),.cgPoint,into:&p),
               read(attribute(element,"AXSize"),.cgSize,into:&size), p.x.isFinite, p.y.isFinite,
               size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 {
                result.field = CGRect(origin:p,size:size)
            }
            if role != "AXSecureTextField", attribute(element,"AXSubrole") as? String != "AXSecureTextField" {
                result.caret = insertion(element)
            }
            return result.field == nil && result.caret == nil ? nil : result
        }
        if let focus, let editor = inspect(focus,focused:true) { return editor }
        // Some web views expose focus only on the clicked ancestor.
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(app,Float(point.x),Float(point.y),&hit) == .success else { return nil }
        for _ in 0..<8 {
            guard let element = hit, ProcessInfo.processInfo.systemUptime < deadline else { break }
            if let editor = inspect(element,focused:false) { return editor }
            hit = child(element,"AXParent")
        }
        return nil
    }
}

final class KeyboardPlacement {
    var place: ((CGRect) -> Void)?
    var clickedPoint: CGPoint? {
        didSet {
            guard let clickedPoint, panel != nil else { return }
            anchorPoint = clickedPoint
            generation &+= 1
            position(nil)
            refresh()
        }
    }
    private weak var panel: NSPanel?
    private var timer: Timer?
    private let queue = DispatchQueue(label:"SteamController.KeyboardPlacement",qos:.userInitiated)
    private var generation = 0
    private var reading = false
    private var compact = false
    private var anchorPoint = CGPoint.zero
    private var previous: CGRect?
    private var process: pid_t?
    private var screens = [CGRect]()

    func start(panel: NSPanel, compact: Bool) {
        timer?.invalidate()
        generation &+= 1
        self.panel = panel
        self.compact = compact
        previous = nil
        process = NSWorkspace.shared.frontmostApplication?.processIdentifier
        anchorPoint = clickedPoint ?? CGEvent(source:nil)?.location ?? .zero
        position(nil)
        let timer = Timer(timeInterval:0.24,repeats:true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            self.refresh()
        }
        timer.tolerance = 0.04
        self.timer = timer
        RunLoop.main.add(timer,forMode:.common)
        refresh()
    }

    func stop() {
        generation &+= 1
        timer?.invalidate()
        timer = nil
        panel = nil
        previous = nil
        clickedPoint = nil
        process = nil
        screens = []
    }

    private func refresh() {
        guard panel?.isVisible == true else { stop(); return }
        guard !reading, let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }
        if pid != process {
            process = pid
            anchorPoint = CGEvent(source:nil)?.location ?? anchorPoint
            previous = nil
            position(nil)
        }
        reading = true
        let token = generation, point = anchorPoint
        queue.async { [weak self] in
            let anchor = KeyboardEditorProbe.locate(pid:pid,point:point)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.reading = false
                guard self.generation == token, self.panel?.isVisible == true,
                      NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
                // Keep the previous position during a transient AX timeout.
                if anchor != nil || self.screens != NSScreen.screens.map(\.visibleFrame) { self.position(anchor) }
            }
        }
    }

    private func position(_ anchor: KeyboardEditorProbe.Anchor?) {
        guard let panel else { return }
        let displays = NSScreen.screens
        guard let primary = displays.first else { return }
        let top = primary.frame.maxY
        let fallback = CGPoint(x:anchorPoint.x,y:top-anchorPoint.y)
        let field = anchor?.field.map { KeyboardGeometry.cocoa($0,primaryTop:top) }
        let caret = anchor?.caret.map { KeyboardGeometry.cocoa($0,primaryTop:top) }
        screens = displays.map(\.visibleFrame)
        guard let i = KeyboardGeometry.display(displays.map(\.frame),target:caret ?? field,fallback:fallback) else { return }
        let protected = KeyboardGeometry.protected(in:screens[i],field:field,caret:caret,fallback:fallback)
        let frame = KeyboardGeometry.frame(in:screens[i],avoiding:protected,compact:compact,previous:previous)
        guard !frame.isEmpty, frame != previous else { return }
        previous = frame
        if let place { place(frame) } else { panel.setFrame(frame,display:true) }
    }
}
