import Cocoa

// All test coordinates are synthetic. The only AX request goes to this
// process's own off-screen panel, with no activation or system input.
let geo = KeyboardGeometry.self
let screen = CGRect(x: 0, y: 50, width: 1512, height: 904)
let top = CGRect(x: 275, y: 830, width: 950, height: 100)
let bottom = CGRect(x: 110, y: 70, width: 890, height: 50)
let low = geo.frame(in:screen,avoiding:top,compact:false)
let high = geo.frame(in:screen,avoiding:bottom,compact:false,previous:low)
precondition(low.width == 980 && low.height == 465 && low.maxY < top.minY)
precondition(high.width == 980 && high.height == 465 && high.minY > bottom.maxY)
precondition(geo.frame(in:screen,avoiding:top,compact:true).width == 980 * 0.78)
let middle = CGRect(x:180,y:418,width:960,height:150)
let small = geo.frame(in:screen,avoiding:middle,compact:false,previous:high)
precondition(small.width < 980 && screen.contains(small) && !small.intersects(middle))
precondition(geo.frame(in:screen,avoiding:middle.offsetBy(dx:5,dy:-1),compact:false,previous:small) == small)
print("PASS   Full-size and compact keyboards, side changes, shrinking and stable placement")

let screens = [screen, CGRect(x:-1920,y:150,width:1920,height:1000),
               CGRect(x:0,y:1000,width:1350,height:730), CGRect(x:0,y:-820,width:1320,height:810)]
for (i,display) in screens.enumerated() {
    let ax = CGRect(x:display.midX-100,y:1000-display.midY-10,width:200,height:20)
    let converted = geo.cocoa(ax,primaryTop:1000)
    precondition(converted.midY == display.midY)
    precondition(geo.display(screens,target:converted,fallback:.zero) == i)
    precondition(geo.display(screens,target:nil,fallback:CGPoint(x:display.midX,y:display.midY)) == i)
}
print("PASS   Global AX coordinates, negative origins, stacked monitors and pointer fallback")

for display in screens + [CGRect(x:0,y:0,width:850,height:480),CGRect(x:-700,y:-400,width:650,height:380)] {
    for compact in [false,true] {
        var previous: CGRect?
        for j in 0...120 {
            let point = CGPoint(x:display.midX,y:display.minY + display.height * CGFloat(j) / 120)
            let caret = CGRect(x:point.x,y:point.y-11,width:0,height:22)
            for field in [display, CGRect(x:point.x-210,y:point.y-25,width:420,height:50),nil] {
                let block = geo.protected(in:display,field:field,caret:field == display ? caret:nil,fallback:point)
                let result = geo.frame(in:display,avoiding:block,compact:compact,previous:previous)
                precondition(result.width > 0 && result.height > 0 && display.contains(result))
                precondition(abs(result.width / result.height - 980.0/465.0) < 0.001)
                precondition(!result.intersects(block) && !result.contains(point))
                previous = result
            }
        }
    }
}
print("PASS   Moving insertion lines, edge clicks, short fields and click-only positioning")

final class PlacementFixture: NSApplication {
    override func accessibilityHitTest(_ point: NSPoint) -> Any? {
        return document.accessibilityHitTest(point)
    }
}
final class Document: NSTextView {
    override func isAccessibilityFocused() -> Bool { true }
}
let app = PlacementFixture.shared
app.setActivationPolicy(.prohibited)
let fixturePanel = NSPanel(contentRect: NSRect(x:-4400,y:-4400,width:650,height:530),
                           styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
fixturePanel.alphaValue = 0
fixturePanel.isReleasedWhenClosed = false
fixturePanel.ignoresMouseEvents = true
fixturePanel.hidesOnDeactivate = false
let document = Document(frame: NSRect(x:20,y:20,width:600,height:460))
document.isVerticallyResizable = false
document.isHorizontallyResizable = false
document.string = "First line\nSecond line\nThird line"
document.setSelectedRange(NSRange(location: 3,length:0))
fixturePanel.contentView!.addSubview(document)
fixturePanel.orderFrontRegardless()
let origin = fixturePanel.convertPoint(toScreen: CGPoint(x:20,y:480))
let click = CGPoint(x:origin.x+25,y:NSScreen.screens[0].frame.maxY-origin.y+10)
DispatchQueue.global().asyncAfter(deadline:.now()+0.1) {
    let first = KeyboardEditorProbe.locate(pid:getpid(),point:click)
    guard let field = first?.field else { fatalError("Missing text area bounds") }
    precondition(field.contains(click) && field.width == 600 && field.height == 460)
    DispatchQueue.main.sync { document.setSelectedRange(NSRange(location: 26,length:0)) }
    let next = KeyboardEditorProbe.locate(pid:getpid(),point:click)
    guard let a = first?.caret, let b = next?.caret else { fatalError("Missing insertion line bounds") }
    precondition(a.height > 0 && a.width > 0 && a.midY < b.midY)
    print("PASS   Off-screen AppKit AXFocused editor and moving AXBoundsForRange insertion line")
    DispatchQueue.main.async { app.terminate(nil) }
}
app.run()
