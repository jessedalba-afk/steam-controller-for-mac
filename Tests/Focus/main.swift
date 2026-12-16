// This test creates its own invisible, off-screen mock app. It does not
// move the pointer, post events, read other apps or open a controller.
import Cocoa

let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
let panel=NSPanel(contentRect:NSRect(x:-4400,y:-4400,width:580,height:340),
                  styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
panel.alphaValue=0
panel.isReleasedWhenClosed=false
panel.ignoresMouseEvents=true
panel.hidesOnDeactivate=false
final class Fixture:NSObject {
    var confirmations=0
    @objc func confirm() {confirmations+=1}
}
let fixture=Fixture()
func mockButton(_ x:Int,_ y:Int,_ width:Int,_ enabled:Bool=true) {
    let button=NSButton(title:"Option",target:fixture,action:#selector(Fixture.confirm))
    button.frame=NSRect(x:x,y:y,width:width,height:35)
    button.isEnabled=enabled
    panel.contentView!.addSubview(button)
}
mockButton(10,240,150)
mockButton(10,190,150)
mockButton(10,140,150)
mockButton(200,190,90,false)
mockButton(310,190,100)
mockButton(310,140,100)
let field=NSTextField(frame:NSRect(x:310,y:240,width:120,height:24))
panel.contentView!.addSubview(field)
panel.orderFrontRegardless()

let geometry=FocusGeometry.self
let lane=[CGRect(x:0,y:0,width:180,height:32),CGRect(x:0,y:38,width:180,height:32),
          CGRect(x:187,y:32,width:50,height:32),CGRect(x:0,y:76,width:180,height:32)]
let middle=geometry.center(lane[1])
precondition(geometry.ranked(lane,from:middle,direction:8192).first==0)
precondition(geometry.ranked(lane,from:middle,direction:1024).first==3)
precondition(geometry.ranked(lane,from:middle,direction:2048).first==2)
precondition(geometry.ranked(lane,from:middle,direction:4096).isEmpty)
let icons=(0..<8).map { index in
    CGRect(x:-1280+index%4*100,y:260+index/4*100,width:60,height:60)
}
precondition(geometry.ranked(icons,from:geometry.center(icons[5]),direction:8192).first==1)
precondition(geometry.ranked(icons,from:geometry.center(icons[2]),direction:2048).first==3)
precondition(geometry.ranked(icons,from:geometry.center(icons[3]),direction:4096).first==2)
print("PASS   Sidebar lanes, edge, app icons and negative display coordinates")

do {
    // The last icon is far below the last sidebar row. A tap stays in
    // the grid and holding reaches the sidebar without spilling past it.
    let element=AXUIElementCreateApplication(getpid())
    func fixtureItem(_ role:String,_ x:Int,_ y:Int,_ w:Int,_ h:Int,sidebar:Bool=false,file:Bool=false)->FocusItem {
        FocusItem(element:element,role:role,rect:CGRect(x:x,y:y,width:w,height:h),finderIcon:file,sidebar:sidebar)
    }
    let items=[
        fixtureItem("AXRow",20,110,140,30,sidebar:true),
        fixtureItem("AXImage",180,650,70,70,file:true),
        fixtureItem("AXImage",270,650,70,70,file:true),
        fixtureItem("AXMenuBarItem",0,0,44,26),
        fixtureItem("AXMenuBarItem",44,0,54,26),
        fixtureItem("AXDockItem",450,770,60,60),
        fixtureItem("AXButton",445,100,35,35)
    ]
    func next(_ i:Int,_ d:Int,hold:Bool=false) -> Int? {
        geometry.candidates(items,from:items[i].point,direction:d,finder:true,section:hold).first
    }
    precondition(next(2,4096)==1 && next(2,4096,hold:true)==0)
    precondition(next(1,4096)==0 && next(0,4096,hold:true)==nil)
    precondition(next(0,2048)==1 && next(1,2048)==2)
    precondition(next(2,2048,hold:true)==nil)
    precondition(next(4,4096)==3 && next(4,2048)==nil)
    precondition(next(5,4096)==nil)
    for role in ["AXTextField","AXTextArea","AXSearchField","AXComboBox","AXSecureTextField"] {
        precondition(fixtureItem(role,0,0,40,20).isEditor)
    }
    precondition(!items.contains{$0.isEditor})
    print("PASS   Short sidebar, return to grid, held direction boundaries, menu bars and editor roles")

    var toolbar=fixtureItem("AXButton",188,28,88,24)
    toolbar.chrome=true
    let folder=[
        toolbar,items[0],items[3],items[5],
        fixtureItem("AXRow",180,140,500,24,file:true),
        fixtureItem("AXRow",180,116,500,24,file:true),
        fixtureItem("AXRow",180,164,500,24,file:true),
        fixtureItem("AXRow",180,104,500,6,file:true)
    ]
    precondition(geometry.entryOrder(folder,finder:true)==[5,4,6])
    precondition(geometry.entryOrder(folder,finder:true,preferred:4).first==4)
    precondition(geometry.entryOrder(Array(folder.prefix(4)),finder:true).isEmpty)
    func fileStep(_ i:Int,_ d:Int)->Int? {
        geometry.candidates(folder,from:folder[i].point,direction:d,finder:true,section:false).first
    }
    precondition(fileStep(5,1024)==4 && fileStep(4,1024)==6 && fileStep(6,8192)==4)
    precondition(fileStep(6,1024)==nil && fileStep(4,2048)==nil && fileStep(5,8192)==0)
    precondition(fileStep(5,4096)==1 && fileStep(1,2048)==5)
    print("PASS   Finder folder entry, selected file, one-row stepping, sidebar and lower boundary")

    let trafficLights=[18,38,58].map { x -> FocusItem in
        var button=fixtureItem("AXButton",x,31,14,14)
        button.chrome=true
        return button
    }
    let travel=folder+trafficLights
    func stepInWindow(_ i:Int,_ direction:Int)->Int? {
        geometry.candidates(travel,from:travel[i].point,direction:direction,finder:true,section:false).first
    }
    precondition(stepInWindow(5,8192)==0 && stepInWindow(0,4096)==10)
    precondition(stepInWindow(10,4096)==9 && stepInWindow(9,4096)==8)
    precondition(stepInWindow(8,2048)==9 && stepInWindow(8,1024)==1)
    precondition(stepInWindow(1,8192)==8 && stepInWindow(0,1024)==5)
    print("PASS   Top file and sidebar reach the toolbar, window buttons and back")
    let corner=trafficLights.map { item -> FocusItem in
        FocusItem(element:element,role:"AXButton",rect:item.rect.offsetBy(dx:0,dy:17),finderIcon:false,chrome:true)
    } + [
        fixtureItem("AXPopUpButton",10,86,88,32,sidebar:true),
        fixtureItem("AXButton",8,133,244,30,sidebar:true),
        fixtureItem("AXButton",88,40,32,32),
        fixtureItem("AXMenuBarItem",0,0,50,28),
        fixtureItem("AXMenuBarItem",50,0,70,28)]
    func cornerStep(_ i:Int,_ direction:Int)->Int? {
        geometry.candidates(corner,from:corner[i].point,direction:direction,finder:false,section:false).first
    }
    precondition(cornerStep(4,8192)==3 && cornerStep(3,8192)==0)
    precondition(cornerStep(0,8192)==6 && cornerStep(6,2048)==7)
    precondition(cornerStep(0,1024)==3 && cornerStep(3,1024)==4)
    precondition(cornerStep(2,2048)==5 && cornerStep(5,4096)==2)
    print("PASS   Bidirectional navigation across a web sidebar, title bar and menus")
    let window=[toolbar,items[3],items[5],fixtureItem("AXButton",4,5,16,16),
                fixtureItem("AXRow",40,120,200,24),fixtureItem("AXTextField",300,300,120,22)]
    precondition(geometry.entryOrder(window,finder:false)==[4,5])
    precondition(geometry.entryOrder(window,finder:false,preferred:5)==[5,4])
    let url=URL(fileURLWithPath:"/Applications/Fixture.app")
    let launch=FocusDestination.application(url)
    precondition(launch.matches(pid:42,bundleURL:url,finder:false))
    precondition(!launch.matches(pid:42,bundleURL:URL(fileURLWithPath:"/Applications/Other.app"),finder:false))
    precondition(!FocusDestination.changed(42).matches(pid:42,bundleURL:url,finder:false))
    precondition(FocusDestination.finder(42).matches(pid:42,bundleURL:nil,finder:true))
    precondition(!FocusDestination.finder(42).matches(pid:43,bundleURL:nil,finder:true))
    print("PASS   Dock launch destination, focused control and exclusion of window chrome")

    let webControls=[
        fixtureItem("AXPopUpButton",1441,40,24,24),
        fixtureItem("AXButton",23,143,54,56,sidebar:true),
        fixtureItem("AXButton",23,207,54,56,sidebar:true),
        fixtureItem("AXLink",131,653,318,48),
        fixtureItem("AXTextArea",280,820,680,52)
    ]
    let webArea=CGRect(x:0,y:71,width:1512,height:862)
    precondition(geometry.groupingContainer(CGRect(x:0,y:71,width:1504,height:862),clip:webArea))
    precondition(!geometry.groupingContainer(CGRect(x:23,y:207,width:54,height:56),clip:webArea))
    precondition(!geometry.groupingContainer(CGRect(x:139,y:443,width:196,height:196),clip:webArea))
    for focus in [0,4] {
        let first=geometry.entryOrder(webControls,finder:false,preferred:focus).first!
        precondition(first==1)
        precondition(geometry.candidates(webControls,from:webControls[first].point,direction:1024,finder:false,section:false).first==2)
    }
    print("PASS   Web app content, sidebar entry and first Down after opening from Dock")

    // A web sidebar with nested row actions, an unmarked title bar above
    // it, a timeline rail, and a second navigation landmark on the right.
    let split=[
        fixtureItem("AXButton",8,133,244,30,sidebar:true),
        fixtureItem("AXButton",8,164,244,30,sidebar:true),
        fixtureItem("AXButton",8,195,236,30,sidebar:true),
        fixtureItem("AXButton",224,165,24,24,sidebar:true),
        fixtureItem("AXButton",188,42,28,28),
        fixtureItem("AXPopUpButton",268,42,233,28),
        fixtureItem("AXButton",277,143,36,10),
        fixtureItem("AXButton",364,175,161,22),
        fixtureItem("AXTextArea",376,832,713,40),
        fixtureItem("AXButton",324,838,28,28),
        fixtureItem("AXButton",1221,169,269,23,sidebar:true),
        fixtureItem("AXButton",1221,243,269,23,sidebar:true)
    ]
    func move(_ i:Int,_ d:Int) -> [Int] {
        geometry.candidates(split,from:split[i].point,direction:d,finder:false,section:false)
    }
    for i in 0...3 {
        let right=move(i,2048)
        precondition(right.first==7 && right.allSatisfy{split[$0].point.x>252})
    }
    precondition(move(8,4096).first==2)
    precondition(move(0,1024).first==1 && move(1,1024).first==2)
    precondition(move(2,8192).first==1 && move(1,8192).first==0)
    precondition(move(2,1024).isEmpty && move(10,1024).first==11)
    let sidebarOnly=Array(split.prefix(5))
    precondition(geometry.candidates(sidebarOnly,from:split[0].point,direction:2048,finder:false,section:false).isEmpty)
    print("PASS   Editor to sidebar, right to content, separate landmarks and one row per step")
}

do {
    var queue=FocusQueue()
    var latest=0
    queue.begin()
    queue.queue {latest=1}
    queue.queue {latest=2}
    guard case .move(let repeatMove)=queue.finish(hasTarget:true) else {fatalError("Missing repeat")}
    repeatMove()
    precondition(latest==2 && !queue.busy)
    queue.begin()
    queue.queue {preconditionFailure("Confirmation must cancel held repeats")}
    queue.confirm()
    queue.confirm()
    queue.queue {preconditionFailure("New movement must wait for confirmation")}
    guard case .nativeConfirm=queue.finish(hasTarget:false) else {fatalError("Lost native Return")}
    guard case .idle=queue.finish(hasTarget:false) else {fatalError("Duplicate Return")}
    queue.begin()
    queue.confirm()
    guard case .activate=queue.finish(hasTarget:true) else {fatalError("Must use selected control")}
    print("PASS   Rapid A, native Return, duplicate prevention and held direction coalescing")
}

let nav=FocusNavigation()
nav.pointerClicked(at:.zero,clicks:2)
precondition(nav.engaged)
nav.move(4096,whileActive:{false},fallback:{preconditionFailure("Inactive navigation should not send a key")})
precondition(!nav.engaged && !nav.activate())
print("PASS   Inactive cancellation and native fallback")

DispatchQueue.global().asyncAfter(deadline:.now()+0.1) {
    let client=AXUIElementCreateApplication(getpid())
    var raw:CFTypeRef?
    guard AXUIElementCopyAttributeValue(client,"AXWindows" as CFString,&raw) == .success,
          let root=(raw as? [AXUIElement])?.first else {fatalError("Cannot inspect the mock app")}
    let index=FocusControlIndex()
    let controls=index.collect(root,screens:[CGRect(x:-9000,y:-9000,width:18000,height:18000)],
                               finder:false,deadline:ProcessInfo.processInfo.systemUptime+1)
    precondition(controls.count==6 && controls.filter{$0.role=="AXTextField"}.count==1)
    let rows=controls.filter{$0.rect.midX < -4200}.sorted{$0.rect.midY<$1.rect.midY}
    precondition(rows.count==3)
    let order=geometry.ranked(controls.map{$0.rect},from:rows[1].point,direction:2048)
    let button=controls[order[0]]
    precondition(button.role=="AXButton" && abs(button.rect.midY-rows[1].rect.midY)<1)
    precondition(button.rect.midX > -4100,"The disabled button was not skipped")
    let offScreen=index.collect(root,screens:[CGRect(x:0,y:0,width:1800,height:1200)],
                                finder:false,deadline:ProcessInfo.processInfo.systemUptime+1)
    precondition(offScreen.isEmpty)
    print("PASS   Mock AppKit controls, disabled items, text fields and screen clipping")
    // In-process calls can report an AX error after triggering the target.
    // Check the observable result, never retry a press on an error.
    _=AXUIElementPerformAction(button.element,"AXPress" as CFString)
    DispatchQueue.main.asyncAfter(deadline:.now()+0.3) {
        precondition(fixture.confirmations==1)
        print("PASS   Mock app AXPress on the chosen button")
        app.terminate(nil)
    }
}

do {
    let e=AXUIElementCreateApplication(getpid())
    func item(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ role:String,_ tab:Bool=false) -> FocusItem {
        FocusItem(element:e,role:role,rect:CGRect(x:x,y:y,width:w,height:h),finderIcon:false,chrome:true,tab:tab)
    }
    let browser=[item(114,33,256,41,"AXRadioButton",true),item(352,33,256,41,"AXRadioButton",true),
                 item(171,79,995,34,"AXTextField"),item(58,45,16,16,"AXButton")]
    func neighbor(_ i:Int,_ d:Int)->Int? {
        FocusGeometry.candidates(browser,from:browser[i].point,direction:d,finder:false,section:false).first
    }
    precondition(neighbor(0,2048)==1 && neighbor(1,4096)==0)
    precondition(neighbor(0,1024)==2 && neighbor(2,8192)==1)
    print("PASS   Chrome tab strip and address bar navigate in both directions")
}
app.run()
