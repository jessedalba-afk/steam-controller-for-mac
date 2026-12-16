import Cocoa

// Compare motion over 60–85 ms, so gravity cancels regardless of grip.
// A fast jolt can start the timer but only repeated reversals keep it alive.
struct ShakeDetector {
    private var history:[(Double,SIMD3<Double>)] = []
    private var first:Double?
    private var last = -10.0
    private var fired = false
    private var previous = SIMD3<Double>.zero
    private var turns = 0
    mutating func sample(_ acceleration:SIMD3<Double>?,at t:Double) -> Bool {
        guard let a=acceleration else {self=ShakeDetector();return false}
        if t-last > 0.26 {first=nil;turns=0;previous = .zero;fired=false}
        history.removeAll{t-$0.0 > 0.09}
        history.append((t,a))
        guard let ref=history.first, t-ref.0 >= 0.05 else {return false}
        let delta=a-ref.1
        guard (delta*delta).sum() > 1.5*1.5 else {return false}
        if first == nil {first=t; previous=delta}
        else if (delta*previous).sum() < -1 {turns+=1;previous=delta}
        last=t
        guard !fired, let start=first,t-start >= 2,turns >= 8 else {return false}
        fired=true
        return true
    }
}

// Only act on the exact editable, non-secure Mac control that had focus
// when the question appeared. Never send Select All to a window or Finder.
struct ClearTarget {
    let field:AXUIElement
    let length:Int
    static func focused() -> ClearTarget? {
        guard let front=NSWorkspace.shared.frontmostApplication else {return nil}
        let system=AXUIElementCreateApplication(front.processIdentifier)
        AXUIElementSetMessagingTimeout(system,0.12)
        var obj:CFTypeRef?
        guard AXUIElementCopyAttributeValue(system,kAXFocusedUIElementAttribute as CFString,&obj) == .success,let obj else {return nil}
        let field=obj as! AXUIElement
        AXUIElementSetMessagingTimeout(field,0.12)
        func attr(_ key:String)->AnyObject? {
            var value:CFTypeRef?
            guard AXUIElementCopyAttributeValue(field,key as CFString,&value) == .success else {return nil}
            return value
        }
        var pid:pid_t=0, writable:DarwinBoolean=false
        guard AXUIElementGetPid(field,&pid) == .success, pid==NSWorkspace.shared.frontmostApplication?.processIdentifier,
              ["AXTextField","AXTextArea","AXSearchField"].contains(attr("AXRole") as? String ?? ""),
              attr("AXSubrole") as? String != "AXSecureTextField",
              AXUIElementIsAttributeSettable(field,"AXSelectedText" as CFString,&writable) == .success,writable.boolValue,
              let length=attr("AXNumberOfCharacters") as? Int, length>0 else {return nil}
        return ClearTarget(field:field,length:length)
    }
    func erase() -> Bool {
        guard let current=Self.focused(), CFEqual(field,current.field), length==current.length else {return false}
        var range=CFRange(location:0,length:length)
        guard let value=AXValueCreate(.cfRange,&range),
              AXUIElementSetAttributeValue(field,"AXSelectedTextRange" as CFString,value) == .success else {return false}
        return AXUIElementSetAttributeValue(field,"AXSelectedText" as CFString,"" as CFString) == .success
    }
}
