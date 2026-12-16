import Cocoa

// All rects use Accessibility's global, top-left coordinate space.
enum FocusGeometry {
    static func center(_ r:CGRect) -> CGPoint {CGPoint(x:r.midX,y:r.midY)}

    // Some web apps put AXPress on the entire page as well as on
    // its controls. Treat the page as a container, never a single button.
    static func groupingContainer(_ rect:CGRect,clip:CGRect)->Bool {
        rect.height>=280 || (rect.height>=100 && rect.width>=clip.width*0.75 && rect.height>=clip.height*0.5)
    }

    // Enter a newly opened window from its content, independent of the
    // position of the old Dock icon or folder. Never target window controls.
    static func entryOrder(_ items:[FocusItem],finder:Bool,preferred:Int?=nil) -> [Int] {
        let hasSidebar=items.contains{$0.sidebar && !$0.chrome}
        func priority(_ i:Int) -> Int {
            let item=items[i]
            let tinyPopup=item.role=="AXPopUpButton" && item.rect.width<42
            if i==preferred && !tinyPopup && !(hasSidebar && item.isEditor) {return 0}
            if item.finderIcon || item.sidebar || item.role=="AXRow" || item.role=="AXLink" {return 1}
            if item.role=="AXButton" && item.rect.width>=42 && item.rect.height>=26 {return 1}
            return 2
        }
        return items.indices.filter { i in
            let item=items[i]
            guard !item.isMenu, item.role != "AXDockItem", !item.chrome, item.rect.height>=10 else {return false}
            if finder {return item.finderIcon && !item.sidebar}
            return item.role != "AXButton" || item.rect.width>22 || item.rect.height>22
        }.sorted { a,b in
            if priority(a) != priority(b) {return priority(a)<priority(b)}
            let r=items[a].rect,s=items[b].rect
            if r.minY != s.minY {return r.minY<s.minY}
            return r.minX<s.minX
        }
    }

    // Rank by edge distance inside the current lane, then by diagonal cost.
    // A tall split pane shouldn't win over the immediately adjacent row.
    static func ranked(_ rects:[CGRect], from origin:CGPoint, direction d:Int, includeOffAxis:Bool=false) -> [Int] {
        let horizontal = d == 2048 || d == 4096
        let sign:CGFloat = d == 2048 || d == 1024 ? 1 : -1
        var items:[(Int,CGFloat)] = []
        for (index,r) in rects.enumerated() {
            guard r.width>=5,r.height>=5,!r.insetBy(dx:-1,dy:-1).contains(origin) else {continue}
            let dx = r.midX-origin.x, dy = r.midY-origin.y
            let front = sign * (horizontal ? dx:dy)
            let across = abs(horizontal ? dy:dx)
            let leading = max(0,front-(horizontal ? r.width:r.height)/2)
            let offset = max(0,across-(horizontal ? r.height:r.width)/2)
            guard front>2, includeOffAxis || offset<=front*2+12 else {continue}
            let score = leading + 0.25*front + 2.2*offset + 0.33*across + (offset>5 ? 22:0)
            items.append((index,score))
        }
        return items.sorted{$0.1 == $1.1 ? $0.0 < $1.0:$0.1 < $1.1}.map{$0.0}
    }

    // Two web navigation landmarks can sit on opposite sides of a window.
    // Use the active column, including its narrow accessory buttons, to
    // determine a pane boundary without reading titles or app identifiers.
    private static func sidebarColumn(_ items:[FocusItem],at origin:CGPoint) -> [Int] {
        let rows=items.indices.filter{items[$0].sidebar}.sorted{items[$0].rect.minX<items[$1].rect.minX}
        var group=[Int](),right = -CGFloat.infinity
        for row in rows {
            let frame=items[row].rect
            if frame.minX>origin.x && frame.minX>right+8 {break}
            if frame.minX>right+8 {group.removeAll(keepingCapacity:true)}
            right=max(right,frame.maxX)
            group.append(row)
        }
        return group
    }

    static func candidates(_ items:[FocusItem],from origin:CGPoint,direction:Int,finder:Bool,section:Bool) -> [Int] {
        let rects=items.map{$0.rect}
        let order=ranked(rects,from:origin,direction:direction)
        let current=items.filter{$0.rect.contains(origin)}.min {
            hypot($0.point.x-origin.x,$0.point.y-origin.y)<hypot($1.point.x-origin.x,$1.point.y-origin.y)
        }
        let vertical=direction==1024 || direction==8192
        let sidebar=sidebarColumn(items,at:origin)
        // At the top of a pane, keep going into the title bar. Its small
        // buttons can be far from the file column or offset from the toolbar.
        func titleBar() -> [Int] {
            guard direction==8192 else {return []}
            let above=ranked(rects,from:origin,direction:direction,includeOffAxis:true)
            let controls=above.filter {items[$0].chrome && items[$0].rect.maxY<=origin.y}
            let menus=above.filter {items[$0].role=="AXMenuBarItem"}
            if let current,current.sidebar {
                // Match the leading edge of the first row to the traffic
                // lights above it. Their centers are only a few pixels apart.
                let leading=controls.filter { i in
                    let r=items[i].rect
                    return r.width<=22 && abs(r.minX-current.rect.minX)<22
                }.sorted {abs(items[$0].rect.minX-current.rect.minX)<abs(items[$1].rect.minX-current.rect.minX)}
                return leading + controls.filter{!leading.contains($0)} + menus
            }
            return controls + menus
        }
        if current?.chrome==true && !vertical {
            return ranked(rects,from:origin,direction:direction,includeOffAxis:true).filter {
                let item=items[$0]
                return !item.isMenu && (item.chrome || item.rect.height<=46) &&
                    abs(item.point.y-origin.y)<=max(12,min(20,item.rect.height/2))
            }
        }
        if current?.chrome==true && vertical {
            let all=ranked(rects,from:origin,direction:direction,includeOffAxis:true)
            if direction==8192 {
                // The tab strip can be much narrower than the address bar.
                // Prefer a tab to jumping straight to the system menus.
                let tabs=all.filter{items[$0].tab && items[$0].rect.maxY<=origin.y}
                return tabs + titleBar().filter{!tabs.contains($0)}
            }
            if current?.tab==true {
                let fields=all.filter{items[$0].chrome && items[$0].isEditor && items[$0].point.y>origin.y}
                if !fields.isEmpty {return fields}
            }
            let below=all.filter { i in
                let item=items[i]
                return !item.isMenu && item.rect.minY>=origin.y && (!item.finderIcon || item.rect.height>=10)
            }
            return below
        }
        // Web navigation trees can have nested action buttons, headings and
        // thin timeline shortcuts. Traverse one actual row at a time.
        if let current, current.sidebar && vertical {
            func rowScore(_ rect:CGRect) -> CGFloat {
                // A small fixed cost keeps an offset accessory from beating
                // its row while preserving a consistent order across rows.
                let accessory:CGFloat = current.rect.width>=65 && rect.width<65 ? 3:0
                return abs(rect.midY-current.point.y)+accessory
            }
            let rows=sidebar.filter { i in
                let r=items[i].rect
                return direction==1024 ? r.midY>current.rect.maxY-1:r.midY<current.rect.minY+1
            }.sorted { i,j in
                let a=items[i].rect,b=items[j].rect
                if rowScore(a) != rowScore(b) {return rowScore(a)<rowScore(b)}
                return abs(a.midX-current.point.x)<abs(b.midX-current.point.x)
            }
            // When moving back up, favor an aligned row over an accessory
            // sharing the same height. Always offer an exit at the top.
            return rows + titleBar()
        }
        if current==nil && !section {
            // Start beside the real cursor, even in the empty space between
            // controls. Only use direction as a tiebreaker across a small gap.
            let nearby=items.indices.filter { i in
                let r=items[i].rect
                return !items[i].isMenu && r.insetBy(dx:-20,dy:-16).contains(origin)
            }.sorted { i,j in
                func distance(_ rect:CGRect)->CGFloat {
                    let x=max(0,abs(rect.midX-origin.x)-rect.width/2)
                    let y=max(0,abs(rect.midY-origin.y)-rect.height/2)
                    let ahead=vertical ? (rect.midY-origin.y)*(direction==1024 ? 1:-1):(rect.midX-origin.x)*(direction==2048 ? 1:-1)
                    return hypot(x,y)+(ahead<0 ? 3:0)
                }
                return distance(items[i].rect)<distance(items[j].rect)
            }
            if !nearby.isEmpty && !(direction==4096 && !sidebar.isEmpty && !nearby.contains(where:{items[$0].sidebar})) {
                return nearby + order.filter{!nearby.contains($0)}
            }
        }
        if finder,current?.finderIcon==true {
            // In list view a toolbar, scrollbar or Dock can be closer than
            // the next file. Keep vertical steps in the file column. Left
            // can still cross back to the Finder sidebar at the grid edge.
            let files=order.filter{items[$0].finderIcon && items[$0].rect.height>=10}
            if vertical {
                let aligned=files.filter{items[$0].rect.minX-3<=origin.x && origin.x<=items[$0].rect.maxX+3}
                return (aligned.isEmpty ? files:aligned) + titleBar()
            }
            let lane=files.filter{items[$0].rect.minY-3<=origin.y && origin.y<=items[$0].rect.maxY+3}
            if direction==2048 || (!section && !lane.isEmpty) {return lane}
        }
        if vertical {
            let aligned=order.filter{items[$0].rect.insetBy(dx:-3,dy:0).minX<=origin.x && origin.x<=items[$0].rect.maxX+3}
            if !aligned.isEmpty {return aligned+order.filter{!aligned.contains($0)}}
            return order
        }
        if current?.role=="AXMenuBarItem" {return order.filter{items[$0].role=="AXMenuBarItem"}}
        if current?.role=="AXDockItem" {return order.filter{items[$0].role=="AXDockItem"}}

        // A horizontal hold crosses a grid once. Repeats at a pane boundary
        // must not steer the pointer up to a toolbar or down to the Dock.
        let left=direction==4096
        if left && current?.sidebar==true {
            if section {return []}
            return order.filter {items[$0].sidebar && abs(items[$0].point.y-origin.y)<10}
        }
        let sameLane=order.filter {
            let item=items[$0]
            return !item.isMenu && item.role != "AXDockItem" && item.rect.height>=13 &&
                item.rect.minY-3<=origin.y && origin.y<=item.rect.maxY+3
        }
        if !left && current?.sidebar==true {
            // Window controls above a sidebar often lack its AX landmark.
            // Right must clear the whole column, not land on a title button
            // whose center is just right of the current row's midpoint.
            let sidebarRight=sidebar.map{items[$0].rect.maxX}.max() ?? origin.x
            let sidebarTop=sidebar.map{items[$0].rect.minY}.min() ?? origin.y
            let pane=ranked(rects,from:origin,direction:direction,includeOffAxis:true).filter {
                let item=items[$0]
                guard !item.sidebar,item.point.x>sidebarRight else {return false}
                return finder ? item.finderIcon:!item.isMenu && item.role != "AXDockItem" && item.rect.height>=13
            }
            let content=pane.filter{items[$0].point.y>=sidebarTop-2}
            return content + pane.filter{items[$0].point.y<sidebarTop-2}
        }
        if left && !sidebar.isEmpty && (section || current?.role=="AXRow" || current?.finderIcon==true || current?.isEditor==true || sameLane.isEmpty) {
            // Even a short sidebar can end well above the editor or last icon.
            // Cross directly from a text field, ignoring inline accessories.
            let rows=sidebar.filter{items[$0].rect.width>=65 && items[$0].point.x<origin.x}
            if !rows.isEmpty {
                return rows.sorted {abs(items[$0].point.y-origin.y)<abs(items[$1].point.y-origin.y)}
            }
        }
        if finder,current?.finderIcon==true {return []}
        if section && current != nil {return sameLane}
        return sameLane + order.filter{!sameLane.contains($0)}
    }

}

struct FocusItem {
    static let browsers = ["com.apple.safari","com.apple.safaritechnologypreview","com.google.chrome","org.mozilla.firefox","com.microsoft.edgemac","com.brave.browser","company.thebrowser.browser","com.vivaldi.vivaldi","com.operasoftware.opera","org.chromium.chromium","app.zen-browser.zen"]
    let element:AXUIElement
    let role:String
    let rect:CGRect
    let finderIcon:Bool
    var sidebar=false
    var chrome=false
    var tab=false
    static func browserAddress(bundle:String,role:String,identifier:String,toolbar:Bool,web:Bool)->Bool {
        guard !web,browsers.contains(bundle.lowercased()),
              ["AXTextField","AXComboBox","AXSearchField"].contains(role) else {return false}
        let id=identifier.lowercased().replacingOccurrences(of:"_",with:"")
        if ["webbrowseraddressandsearchfield","urlbar-input","urlbar","omnibox"].contains(id) {return true}
        // Chromium can expose the omnibox without an identifier. Don't
        // include separate search boxes or named controls in the fallback.
        return toolbar && role=="AXTextField" && id.isEmpty
    }
    var address:Bool {
        guard chrome,["AXTextField","AXComboBox","AXSearchField"].contains(role),rect.width>70 else {return false}
        var pid:pid_t=0
        guard AXUIElementGetPid(element,&pid) == .success,
              let app=NSRunningApplication(processIdentifier:pid) else {return false}
        var id:CFTypeRef?
        AXUIElementCopyAttributeValue(element,"AXIdentifier" as CFString,&id)
        return Self.browserAddress(bundle:app.bundleIdentifier ?? "",role:role,
                                   identifier:id as? String ?? "",toolbar:true,web:false)
    }
    var point:CGPoint {FocusGeometry.center(rect)}
    var isMenu:Bool {role == "AXMenuItem" || role == "AXMenuBarItem"}
    var isEditor:Bool {["AXTextField","AXTextArea","AXSearchField","AXComboBox","AXSecureTextField"].contains(role)}
}

enum FocusDestination {
    case finder(pid_t)
    case application(URL)
    case changed(pid_t)

    func matches(pid:pid_t,bundleURL:URL?,finder:Bool)->Bool {
        switch self {
        case .finder(let owner):return finder && pid==owner
        case .application(let url):return url.standardizedFileURL.path==bundleURL?.standardizedFileURL.path
        case .changed(let old):return pid != old
        }
    }
}

// Keep all cross-process queries off the main thread. Never fetch titles,
// field values or page contents. The short cache holds control geometry only.
final class FocusControlIndex {
    private static let standard:Set<String> = [
        "AXButton","AXCheckBox","AXRadioButton","AXLink","AXRow","AXPopUpButton",
        "AXDisclosureTriangle","AXMenuButton","AXMenuItem","AXMenuBarItem","AXSwitch",
        "AXDockItem","AXTextField","AXTextArea","AXComboBox","AXSearchField","AXSecureTextField",
        "AXSegment","AXSlider","AXTab","AXColorWell","AXDateField","AXIncrementor"
    ]
    private let properties = ["AXRole","AXSubrole","AXPosition","AXSize","AXEnabled","AXHidden"] as CFArray
    private var lastRoot:AXUIElement?
    private var warmed:pid_t?
    let dockItems=DockNavigation()
    private var expires:TimeInterval = 0
    private var items:[FocusItem] = []
    private(set) var trackingMenu=false
    private(set) var stack:AXUIElement?
    private(set) var pendingDestination:FocusDestination?
    private var time:Double { ProcessInfo.processInfo.systemUptime }

    private func attr(_ el:AXUIElement,_ key:String) -> AnyObject? {
        var value:CFTypeRef?
        guard AXUIElementCopyAttributeValue(el,key as CFString,&value) == .success else {return nil}
        return value
    }
    private func child(_ el:AXUIElement,_ key:String) -> AXUIElement? {
        guard let item=attr(el,key),CFGetTypeID(item)==AXUIElementGetTypeID() else {return nil}
        return (item as! AXUIElement)
    }
    private func values(_ el:AXUIElement) -> [AnyObject]? {
        AXUIElementSetMessagingTimeout(el,0.045)
        var raw:CFArray?
        guard AXUIElementCopyMultipleAttributeValues(el,properties,[],&raw) == .success,
              let data=raw as? [AnyObject], data.count==6 else {return nil}
        return data
    }
    private func bounds(_ data:[AnyObject]) -> CGRect? {
        guard CFGetTypeID(data[2])==AXValueGetTypeID(),CFGetTypeID(data[3])==AXValueGetTypeID() else {return nil}
        var point=CGPoint.zero, size=CGSize.zero
        guard AXValueGetValue(data[2] as! AXValue,.cgPoint,&point),
              AXValueGetValue(data[3] as! AXValue,.cgSize,&size),point.x.isFinite,point.y.isFinite,
              size.width.isFinite,size.height.isFinite else {return nil}
        return CGRect(origin:point,size:size)
    }
    private func children(_ el:AXUIElement,_ key:String="AXChildren") -> [AXUIElement] {
        var arr:CFArray?
        guard AXUIElementCopyAttributeValues(el,key as CFString,0,160,&arr) == .success else {return []}
        return arr as? [AXUIElement] ?? []
    }
    private func actions(_ el:AXUIElement) -> [String] {
        var arr:CFArray?
        AXUIElementCopyActionNames(el,&arr)
        return arr as? [String] ?? []
    }

    private struct Node {
        let ref:AXUIElement
        let clip:CGRect
        var fileArea=false
        var sidebar=false
        var row=false
        var chrome=false
    }
    func collect(_ root:AXUIElement, screens:[CGRect], finder:Bool, deadline:Double) -> [FocusItem] {
        var pid:pid_t=0
        let local=AXUIElementGetPid(root,&pid) == .success && pid==getpid()
        var queue=[Node(ref:root,clip:.infinite)]
        var result:[FocusItem]=[]
        var visited=Set<AXUIElement>()
        var next=0
        while next<queue.count && next<450 && time<deadline {
            let node=queue[next], el=node.ref
            next+=1
            guard visited.insert(el).inserted,let data=values(el),let role=data[0] as? String,
                  data[5] as? Bool != true else {continue}
            let sub=data[1] as? String ?? ""
            if role=="AXScrollBar" || role=="AXSplitter" || (role=="AXMenuBar" && next != 1) {continue}
            let frame=bounds(data)
            var clip=node.clip
            if let frame, !frame.isEmpty {
                let visible=frame.intersection(clip)
                guard let shown=screens.map({visible.intersection($0)}).max(by:{$0.width*$0.height<$1.width*$1.height}),
                      shown.width>=5,shown.height>=5 else {continue}
                if ["AXScrollArea","AXWindow","AXSheet","AXTable","AXOutline","AXWebArea"].contains(role) {
                    clip=visible
                }
                let fileIcon=finder && !node.sidebar && !node.chrome && !node.row &&
                    (role=="AXImage" || (node.fileArea && (["AXRow","AXCell","AXLayoutItem"].contains(role) ||
                        (role=="AXGroup" && actions(el).contains("AXOpen")))))
                var selectable=Self.standard.contains(role) || fileIcon
                if !selectable && ["AXGroup","AXImage","AXCell","AXStaticText"].contains(role) && !node.row {
                    let container=role=="AXGroup" && (sub=="AXEmptyGroup" || FocusGeometry.groupingContainer(shown,clip:clip))
                    selectable = !container && actions(el).contains("AXPress")
                }
                if selectable {
                    if data[4] as? Bool != false,sub != "AXSeparatorDockItem" {
                        // Finder exposes section headings and clipped slivers
                        // as rows too. Neither is a useful place to land.
                        if fileIcon && shown.height<10 {continue}
                        if finder && node.sidebar && role=="AXRow" && (frame.height<22 || shown.height<12) {continue}
                        let inSidebar=node.sidebar || (local && attr(el,"AXIdentifier") as? String == "OrbitSidebarItem")
                        let tab=sub=="AXTabButton"
                        let chrome=node.chrome || tab || ["AXCloseButton","AXMinimizeButton","AXZoomButton","AXFullScreenButton"].contains(sub)
                        result.append(FocusItem(element:el,role:role,rect:shown,finderIcon:fileIcon,sidebar:inSidebar,chrome:chrome,tab:tab))
                    }
                    if role != "AXRow" || finder {continue}
                }
            }
            if ["AXStaticText","AXImage","AXProgressIndicator","AXBusyIndicator"].contains(role) {continue}
            let fileArea=node.fileArea || ["AXTable","AXGrid","AXOutline","AXList","AXBrowser","AXLayoutArea"].contains(role)
            let navigationLandmark = (sub=="AXLandmarkNavigation" || sub=="AXLandmarkComplementary") &&
                (frame.map{$0.height>$0.width && $0.width>=100 && $0.width<min(580,node.clip.width*0.54)} ?? false)
            let sidebar=node.sidebar || sub=="AXSourceList" || sub=="AXSidebar" || navigationLandmark ||
                (role=="AXOutline" && !node.fileArea && (frame?.width ?? 999)<300)
            var nodes:[AXUIElement]=[]
            if role=="AXTable" || role=="AXOutline" {nodes=children(el,"AXVisibleRows")}
            if finder && nodes.isEmpty && ["AXList","AXLayoutArea","AXGrid"].contains(role) {
                nodes=children(el,"AXVisibleChildren")
            }
            if nodes.isEmpty {nodes=children(el)}
            for item in nodes where queue.count<950 {
                queue.append(Node(ref:item,clip:clip,fileArea:fileArea,sidebar:sidebar,row:node.row || role=="AXRow",
                                  chrome:node.chrome || role=="AXToolbar"))
            }
        }
        return result
    }

    private func element(at p:CGPoint) -> AXUIElement? {
        let system=AXUIElementCreateSystemWide()
        // Changing the timeout on the system object affects the whole
        // process, so restore it as soon as hit testing completes.
        AXUIElementSetMessagingTimeout(system,0.05)
        defer {AXUIElementSetMessagingTimeout(system,0)}
        var el:AXUIElement?
        guard AXUIElementCopyElementAtPosition(system,Float(p.x),Float(p.y),&el) == .success else {return nil}
        return el
    }
    private func menu(at point:CGPoint) -> AXUIElement? {
        guard let el=element(at:point) else {return nil}
        AXUIElementSetMessagingTimeout(el,0.03)
        switch attr(el,"AXRole") as? String {
        case "AXMenu": return el
        case "AXMenuItem":return child(el,"AXParent")
        case "AXMenuBarItem":
            if let open=children(el).first, (attr(open,"AXVisible") as? Bool)==true || (attr(el,"AXSelected") as? Bool)==true {return open}
            return nil
        default:return nil
        }
    }

    // Recheck the live hit target. An obscured window, moved row or sheet
    // must never receive a click at a stale position.
    // Chromium can expose a full-window, empty group until the first
    // mouse move. It is safe to hover a control in this same window.
    // Activation always calls hit again with the strict default.
    private func hit(_ item:FocusItem,hover:Bool=false) -> Bool {
        var current=element(at:item.point)
        // A floating desktop accessory can cover a screen-sized rectangle
        // with a mostly transparent AX dialog. Ask the active application
        // directly for native, pressable controls in its focused window.
        // Never use a coordinate click through another process.
        if let global=current,item.chrome,(!item.isEditor || item.address),!item.finderIcon,
           let front=NSWorkspace.shared.frontmostApplication {
            var owner:pid_t=0,overlay:pid_t=0
            if AXUIElementGetPid(item.element,&owner) == .success,owner==front.processIdentifier,
               AXUIElementGetPid(global,&overlay) == .success,overlay != owner,
               let floating=child(global,"AXWindow"),
               attr(floating,"AXSubrole") as? String=="AXDialog",
               let area=values(floating).flatMap(bounds),area.height>600,area.width>500,
               (item.address || actions(item.element).contains("AXPress")) {
                let app=AXUIElementCreateApplication(owner)
                AXUIElementSetMessagingTimeout(app,0.04)
                var local:AXUIElement?
                if let window=child(item.element,"AXWindow"),let focus=child(app,"AXFocusedWindow"),
                   CFEqual(window,focus),AXUIElementCopyElementAtPosition(app,Float(item.point.x),Float(item.point.y),&local) == .success {
                    current=local
                }
            }
        }
        let start=current
        for _ in 0..<8 {
            guard let el=current else {break}
            if CFEqual(el,item.element) {return true}
            AXUIElementSetMessagingTimeout(el,0.03)
            if let role=attr(el,"AXRole") as? String,Self.standard.contains(role) && role != "AXTextField" && item.role != "AXGroup" {break}
            current=child(el,"AXParent")
        }
        // Chrome returns a generic hit group instead of the radio button
        // for a tab, and overlays the omnibox with its suggestions window.
        // Require the live foreground window, a stable center and a real
        // native control. Never relax the check for web content or buttons.
        if item.tab || (item.chrome && item.isEditor),
           let start,attr(start,"AXRole") as? String=="AXGroup",
           let window=child(item.element,"AXWindow"),let hitWindow=child(start,"AXWindow"),
           let rect=values(item.element).flatMap(bounds),rect.contains(item.point) {
            var pid:pid_t=0,hitPID:pid_t=0
            if AXUIElementGetPid(item.element,&pid) == .success,
               AXUIElementGetPid(start,&hitPID) == .success,hitPID==pid,
               let front=NSWorkspace.shared.frontmostApplication,front.processIdentifier==pid,
               let main=child(AXUIElementCreateApplication(pid),"AXMainWindow"),CFEqual(window,main) {
                if CFEqual(window,hitWindow) {return true}
                if item.isEditor,attr(item.element,"AXFocused") as? Bool==true {return true}
            }
        }
        guard hover,let start,attr(start,"AXRole") as? String=="AXGroup",
              !item.isMenu,!item.finderIcon,item.role != "AXDockItem",
              let group=values(start).flatMap(bounds),
              let window=child(item.element,"AXWindow"),let owner=child(start,"AXWindow"),
              CFEqual(window,owner),let area=values(window).flatMap(bounds),
              group.width >= area.width*0.85, group.height >= area.height*0.80,
              children(start).isEmpty, !actions(start).contains("AXPress") else {return false}
        return true
    }

    private func windowItems(app:AXUIElement,pid:pid_t,root:AXUIElement,finder:Bool,origin:CGPoint,screens:[CGRect])->[FocusItem] {
        var items=collect(root,screens:screens,finder:finder,deadline:time+0.12)
        // Some Chromium windows initially publish only the three
        // standard window buttons. Request the app's accessibility tree
        // once, then retry before the first press jumps to a title button.
        if !finder, warmed != pid, items.count<=3,
           items.allSatisfy({$0.role=="AXButton" && $0.rect.width<=22}) {
            warmed=pid
            if let frameworks=NSRunningApplication(processIdentifier:pid)?.bundleURL?.appendingPathComponent("Contents/Frameworks"),
               FileManager.default.fileExists(atPath:frameworks.appendingPathComponent("Electron Framework.framework").path) {
                _=AXUIElementSetAttributeValue(app,"AXManualAccessibility" as CFString,kCFBooleanTrue)
            }
            _=element(at:origin)
            Thread.sleep(forTimeInterval:0.055)
            items=collect(root,screens:screens,finder:false,deadline:time+0.12)
        }
        // Some windows expose traffic lights only as window attributes.
        // Keep them in the navigation graph, but exclude them from entry.
        for key in ["AXCloseButton","AXMinimizeButton","AXZoomButton","AXFullScreenButton"] {
            guard let button=child(root,key), !items.contains(where:{CFEqual(button,$0.element)}),
                  let data=values(button),data[4] as? Bool != false,data[5] as? Bool != true,
                  let rect=bounds(data),!rect.isEmpty,
                  screens.contains(where:{$0.contains(FocusGeometry.center(rect))}) else {continue}
            items.append(FocusItem(element:button,role:"AXButton",rect:rect,finderIcon:false,chrome:true))
        }
        return items
    }

    func destination(_ item:FocusItem,pid:pid_t,finder:Bool) -> FocusDestination? {
        if finder && (item.finderIcon || (item.sidebar && item.role=="AXRow")) {return .finder(pid)}
        guard item.role=="AXDockItem",let sub=attr(item.element,"AXSubrole") as? String else {return nil}
        if sub=="AXApplicationDockItem",let url=attr(item.element,"AXURL") as? URL,url.isFileURL {
            return .application(url)
        }
        if sub=="AXApplicationDockItem" || sub=="AXMinimizedWindowDockItem" {return .changed(pid)}
        return nil
    }

    func entry(pid:pid_t,finder:Bool,origin:CGPoint,screens:[CGRect],sidebarOnly:Bool=false) -> FocusItem? {
        expires=0
        let app=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.06)
        guard let root=child(app,"AXFocusedWindow") ?? child(app,"AXMainWindow"),
              child(app,"AXShownMenuUIElement")==nil else {return nil}
        let fresh=windowItems(app:app,pid:pid,root:root,finder:finder,origin:origin,screens:screens)
        if sidebarOnly && !fresh.contains(where:{$0.sidebar && $0.rect.contains(origin)}) {return nil}
        let focused=child(app,"AXFocusedUIElement")
        var preferred=focused.flatMap { el in fresh.firstIndex(where:{CFEqual(el,$0.element)}) }
        let limit=time+0.06
        if finder {
            preferred=fresh.indices.first { i in
                fresh[i].finderIcon && time<limit && attr(fresh[i].element,"AXSelected") as? Bool==true
            } ?? preferred
        }
        let order=FocusGeometry.entryOrder(fresh,finder:finder,preferred:preferred)
        return order.prefix(12).lazy.map{fresh[$0]}.first{self.hit($0,hover:true)}
    }

    // Read only the Dock selection and its geometry. A fan has no
    // container bounds, so its individual image is the source of truth.
    func stackSelection(_ stack:AXUIElement,dock:pid_t,screens:[CGRect])->(open:Bool,ring:StackRing?) {
        let owner=AXUIElementCreateApplication(dock)
        AXUIElementSetMessagingTimeout(owner,0.035)
        guard let focus=child(owner,"AXFocusedUIElement"),CFEqual(focus,stack) else {return (false,nil)}
        AXUIElementSetMessagingTimeout(focus,0.035)
        guard let selected=(attr(focus,"AXSelectedChildren") as? [AXUIElement])?.first,
              let data=values(selected),data[0] as? String=="AXImage",
              let rect=bounds(data),data[5] as? Bool != true else {return (true,nil)}
        let fan=attr(focus,"AXRole") as? String=="AXList"
        return (true,StackRing.make(rect,fan:fan,screens:screens))
    }

    // Chromium exposes its toolbar menus in a separate window. Before
    // the first arrow the previous web element can still report focus.
    private func trackingPopup(_ app:AXUIElement)->Bool {
        if let focus=child(app,"AXFocusedUIElement"),attr(focus,"AXRole") as? String=="AXMenuItem" {return true}
        guard let panel=(attr(app,"AXWindows") as? [AXUIElement])?.first,
              attr(panel,"AXSubrole") as? String=="AXUnknown" else {return false}
        var nodes=[panel]
        for _ in 0..<3 {
            nodes=Array(nodes.prefix(4).flatMap{attr($0,"AXChildren") as? [AXUIElement] ?? []}.prefix(6))
            if nodes.contains(where:{["AXMenu","AXMenuItem"].contains(attr($0,"AXRole") as? String ?? "")}) {return true}
            if nodes.isEmpty {break}
        }
        return false
    }

    func next(pid:pid_t,dock:pid_t?,finder:Bool,origin:CGPoint,direction:Int,screens:[CGRect],section:Bool=false,previous:FocusItem?=nil,afterClick:Int=0) -> FocusItem? {
        let app=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.06)
        // Stacks and context menus are hosted by Dock, even while another
        // app remains frontmost. Let AppKit track the rows and submenus
        // with arrow keys, Return and Escape. Never move the mouse off
        // the menu to the next icon while AppKit is tracking it.
        pendingDestination=nil
        stack=nil
        if let dock {
            let owner=AXUIElementCreateApplication(dock)
            AXUIElementSetMessagingTimeout(owner,0.035)
            if let focus=child(owner,"AXFocusedUIElement"),
               let role=attr(focus,"AXRole") as? String {
                let first=role=="AXList" ? (attr(focus,"AXChildren") as? [AXUIElement])?.first:nil
                if DockNavigation.capturesArrows(role:role,firstChild:first.flatMap{attr($0,"AXRole") as? String}) {
                    trackingMenu=true
                    if role=="AXGrid" || role=="AXList" {stack=focus}
                    return nil
                }
            }
        }
        if trackingPopup(app) {trackingMenu=true;return nil}
        let menu=child(app,"AXShownMenuUIElement") ?? self.menu(at:origin)
        trackingMenu = menu != nil
        if menu==nil,afterClick>0 {
            // A physical controller click bypasses AX activation. Rebuild the
            // file list on the first direction, even in a reused Finder window.
            if let tile=element(at:origin),attr(tile,"AXSubrole") as? String=="AXApplicationDockItem",
               let url=attr(tile,"AXURL") as? URL,url.isFileURL {
                // The first D-pad press can precede the app's activation.
                // Wait for this exact launch, never search the old window.
                pendingDestination = .application(url)
                return nil
            }
            // Return in a stack leaves the pointer over the original folder.
            // Once the stack has closed, continue inside the new window.
            if let tile=element(at:origin),attr(tile,"AXSubrole") as? String=="AXFolderDockItem" {
                return entry(pid:pid,finder:finder,origin:origin,screens:screens)
            }
            if finder,let item=entry(pid:pid,finder:true,origin:origin,screens:screens,
                                     sidebarOnly:afterClick==1) {return item}
        }
        if menu==nil,let dock {
            let step=dockItems.step(pid:dock,origin:origin,direction:direction,previous:previous,screens:screens)
            if step.handled {return step.target}
        }
        // AppKit owns tracking across an open menu bar and submenus.
        // Hand it a horizontal arrow even if a row was just highlighted.
        if trackingMenu && (direction==2048 || direction==4096) {return nil}
        let window=child(app,"AXFocusedWindow") ?? child(app,"AXMainWindow")
        guard let root=menu ?? window ?? (finder ? app:nil) else {return nil}
        let start=time
        if start>=expires || lastRoot.map({!CFEqual(root,$0)}) != false || menu != nil {
            items=menu != nil ? collect(root,screens:screens,finder:false,deadline:start+0.12)
                : windowItems(app:app,pid:pid,root:root,finder:finder,origin:origin,screens:screens)
            if menu==nil,let bar=child(app,"AXMenuBar") {
                items+=collect(bar,screens:screens,finder:false,deadline:time+0.04)
            }
            lastRoot=root
            expires=start+0.50
        }
        // Search the window first. Only a Down press with no reachable
        // row left should transfer selection to the bottom Dock.
        let options=items
        let order=FocusGeometry.candidates(options,from:origin,direction:direction,finder:finder,section:section)
        for index in order.prefix(8) {
            if hit(options[index],hover:true) {return options[index]}
            if time>start+0.21 {break}
        }
        expires=0
        if direction==1024,!section,menu==nil,let dock,dock != pid,
           previous?.role != "AXDockItem",
           let tile=dockItems.bottom(pid:dock,origin:origin,screens:screens),hit(tile,hover:true) {
            return tile
        }
        return nil
    }
    enum Action { case press(String), click(Int), address, cancel }
    func prepare(_ item:FocusItem) -> Action {
        expires=0
        guard let data=values(item.element),data[4] as? Bool != false,data[5] as? Bool != true,
              let rect=bounds(data) else {return .cancel}
        if item.role=="AXDockItem" {
            let current=FocusItem(element:item.element,role:item.role,rect:rect,finderIcon:false)
            guard hit(current),actions(item.element).contains("AXPress") else {return .cancel}
            return .press("AXPress")
        }
        guard rect.contains(item.point),hit(item) else {return .cancel}
        let names=actions(item.element)
        if item.tab {return actions(item.element).contains("AXPress") ? .press("AXPress"):.cancel}
        if item.address {return .address}
        if item.isEditor {return .click(1)}
        if item.finderIcon {return names.contains("AXOpen") ? .press("AXOpen"):.click(2)}
        if names.contains("AXPress") {return .press("AXPress")}
        if item.isMenu && names.contains("AXPick") {return .press("AXPick")}
        return .click(1)
    }
}

enum FocusHighlight {
    static let key="highlightRGB"
    static func load() -> NSColor {
        guard let n=UserDefaults.standard.object(forKey:key) as? Int else {return .white}
        return NSColor(srgbRed:CGFloat(n>>16 & 255)/255,green:CGFloat(n>>8 & 255)/255,blue:CGFloat(n & 255)/255,alpha:1)
    }
    static func save(_ color:NSColor) {
        guard let c=color.usingColorSpace(.sRGB) else {return}
        let n=Int((c.redComponent*255).rounded())*65536+Int((c.greenComponent*255).rounded())*256+Int((c.blueComponent*255).rounded())
        UserDefaults.standard.set(n,forKey:key)
    }
}
struct StackRing:Equatable {
    let rect:CGRect
    let marker:Bool

    static func make(_ rect:CGRect,fan:Bool,screens:[CGRect])->Self? {
        guard rect.width>=16,rect.height>=16,
              let screen=screens.first(where:{$0.contains(FocusGeometry.center(rect))}) else {return nil}
        // The fan's icons overlap slightly. Keep the stroke within its row
        // and the pointer on the side opposite the filename.
        let inset=min(fan ? 4.0:6.0,min(rect.width,rect.height)/6)
        let box=rect.insetBy(dx:inset,dy:inset).intersection(screen)
        return Self(rect:box,marker:fan && screen.maxX-box.maxX>=29)
    }
}

private final class TargetOutline:NSView {
    var color:NSColor = .white {didSet {needsDisplay=true}}
    var stack:StackRing? {didSet {needsDisplay=true}}
    override func draw(_ dirtyRect:NSRect) {
        let marker=stack?.marker == true
        var frame=bounds
        if marker {frame.size.width-=24}
        let radius:CGFloat=stack == nil ? 7:13
        let path=NSBezierPath(roundedRect:frame.insetBy(dx:stack == nil ? 3.5:5,dy:stack == nil ? 3.5:5),xRadius:radius,yRadius:radius)
        let rgb=color.usingColorSpace(.sRGB) ?? .white
        let luminance=rgb.redComponent*0.213+rgb.greenComponent*0.715+rgb.blueComponent*0.072
        let edge:NSColor=luminance<0.4 ? .white:.black
        let width:CGFloat=stack == nil ? 3:marker ? 5:4
        edge.withAlphaComponent(0.94).setStroke()
        path.lineWidth=width+(stack == nil ? 3:4)
        path.stroke()
        color.setStroke()
        path.lineWidth=width
        path.stroke()
        if marker {
            let x=frame.maxX+3,y=frame.midY
            let arrow=NSBezierPath()
            arrow.move(to:NSPoint(x:x,y:y))
            arrow.line(to:NSPoint(x:x+15,y:y+11))
            arrow.line(to:NSPoint(x:x+15,y:y-11))
            arrow.close()
            arrow.lineJoinStyle = .round
            arrow.lineWidth=4
            edge.setStroke();arrow.stroke()
            color.setFill();arrow.fill()
        }
    }
}

// A busy accessibility request can outlast several controller reports.
// Keep only the newest repeat and let one confirmation supersede all repeats.
struct FocusQueue {
    private(set) var busy=false
    private var pending:(()->Void)?
    private var confirming=false
    enum Completion {case idle, move(()->Void), activate, nativeConfirm}

    mutating func queue(_ action:@escaping ()->Void) {
        if busy && !confirming {pending=action}
    }
    mutating func begin() {busy=true}
    mutating func confirm() {busy=true;confirming=true;pending=nil}
    mutating func finish(hasTarget:Bool) -> Completion {
        defer {self=FocusQueue()}
        if confirming {return hasTarget ? .activate:.nativeConfirm}
        if let pending {return .move(pending)}
        return .idle
    }
}

final class FocusNavigation {
    private let worker=DispatchQueue(label:"SteamController.Focus",qos:.userInitiated)
    private let controls=FocusControlIndex()
    private var outline:NSPanel?
    var highlight=FocusHighlight.load() {didSet {(outline?.contentView as? TargetOutline)?.color=highlight}}
    private var target:FocusItem?
    private var current:()->Bool = {false}
    private var inputActive:()->Bool = {false}
    private var entering=false
    private var recentClick:(point:CGPoint,count:Int,until:Double)?
    private var watch:Timer?
    private var generation=0
    private var queue=FocusQueue()
    private var stackRevision=0
    private var nativeMenuUntil=0.0
    private var deadline=0.0
    var onInvalidate:()->Void = {}
    var onNativeConfirm:()->Void = {}
    var onEditorActivated:(CGPoint)->Void = {_ in}
    var menuSelected:Bool {target?.isMenu == true || ProcessInfo.processInfo.systemUptime<nativeMenuUntil}
    var engaged:Bool {queue.busy || target != nil || nativeMenuUntil>0 || recentClick != nil}

    func pointerClicked(at point:CGPoint,clicks:Int) {
        recentClick=(point,clicks,ProcessInfo.processInfo.systemUptime+8)
    }

    private func invalidate() {cancel();onInvalidate()}
    func cancel() {
        guard engaged || watch != nil else {return}
        generation &+= 1
        stackRevision &+= 1
        current={false};queue=FocusQueue();target=nil;nativeMenuUntil=0
        inputActive={false};entering=false;recentClick=nil
        watch?.invalidate();watch=nil
        outline?.orderOut(nil)
    }

    private func show(_ rect:CGRect,stack:StackRing?=nil) {
        guard let screen=NSScreen.screens.first else {return}
        if outline==nil {
            let p=NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            p.ignoresMouseEvents=true;p.isOpaque=false;p.backgroundColor = .clear;p.hasShadow=false
            p.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle,.stationary]
            p.isReleasedWhenClosed=false;p.level = .popUpMenu;p.hidesOnDeactivate=false
            let ring=TargetOutline();ring.color=highlight
            p.contentView=ring
            p.setAccessibilityElement(false)
            outline=p
        }
        let frame=CGRect(x:rect.minX,y:screen.frame.maxY-rect.maxY,width:rect.width,height:rect.height)
        (outline?.contentView as? TargetOutline)?.stack=stack
        var panel=frame.insetBy(dx:-5,dy:-5)
        if stack?.marker==true {panel.size.width+=24}
        outline?.setFrame(panel,display:true)
        outline?.orderFrontRegardless()
    }

    private static func unchanged(_ pid:pid_t,_ point:CGPoint) -> Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier==pid,
              let cursor=CGEvent(source:nil)?.location else {return false}
        return hypot(cursor.x-point.x,cursor.y-point.y)<4
    }

    // Called on the main run loop. Coalesce held directions while a busy app
    // is answering so queued input cannot carry on after the user stops.
    func move(_ direction:Int,section:Bool=false,whileActive:@escaping ()->Bool,fallback:@escaping ()->Void) {
        guard whileActive() else {cancel();return}
        if entering {return}
        if queue.busy {
            queue.queue { [weak self] in self?.move(direction,section:section,whileActive:whileActive,fallback:fallback) }
            return
        }
        guard let app=NSWorkspace.shared.frontmostApplication,let screen=NSScreen.screens.first,
              let here=CGEvent(source:nil)?.location else {cancel();fallback();return}
        let pid=app.processIdentifier
        let finder=app.bundleIdentifier=="com.apple.finder"
        let dock=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.dock").first?.processIdentifier
        let frames=NSScreen.screens.map {
            CGRect(x:$0.frame.minX,y:screen.frame.maxY-$0.frame.maxY,width:$0.frame.width,height:$0.frame.height)
        }
        let d=direction & -direction
        guard [1024,2048,4096,8192].contains(d) else {cancel();return}
        let token=generation
        queue.begin()
        let index=controls, previous=target
        let afterClick=recentClick.flatMap {
            ProcessInfo.processInfo.systemUptime<$0.until && hypot(here.x-$0.point.x,here.y-$0.point.y)<7 ? $0.count:nil
        } ?? 0
        recentClick=nil
        worker.async { [weak self] in
            let candidate=index.next(pid:pid,dock:dock,finder:finder,origin:here,direction:d,screens:frames,section:section,previous:previous,afterClick:afterClick)
            let nativeMenu=index.trackingMenu, destination=index.pendingDestination, stack=index.stack
            DispatchQueue.main.async { [weak self] in
                guard let self,self.generation==token else {return}
                if let destination {
                    self.beginEntry(destination,at:here,whileActive:whileActive)
                    return
                }
                guard whileActive(),Self.unchanged(pid,here) else {self.invalidate();return}
                self.nativeMenuUntil=0
                self.stackRevision &+= 1
                guard let candidate else {
                    // Keep a valid selection at the outer edge. Native arrows
                    // remain available when this app exposes no usable target.
                    if nativeMenu {
                        self.watch?.invalidate();self.watch=nil
                        self.target=nil;self.outline?.orderOut(nil)
                        self.nativeMenuUntil=ProcessInfo.processInfo.systemUptime+6
                    }
                    if self.target == nil {fallback()}
                    if let stack,let dock {
                        self.followStack(stack,dock:dock,pid:pid,origin:here,screens:frames,
                                         revision:self.stackRevision,active:whileActive)
                    }
                    guard self.generation==token,whileActive(),Self.unchanged(pid,here) else {
                        if self.generation==token {self.invalidate()}
                        return
                    }
                    self.finishMove()
                    return
                }
                self.highlight(candidate,pid:pid,frames:frames,whileActive:whileActive)
            }
        }
    }

    // AppKit moves the selection after receiving the arrow and may scroll
    // the grid. Follow that selection without moving the mouse or stealing
    // Return. Each new direction or dismissal retires the previous observer.
    private func followStack(_ stack:AXUIElement,dock:pid_t,pid:pid_t,origin:CGPoint,
                             screens:[CGRect],revision:Int,active:@escaping ()->Bool,step:Int=0) {
        let delay=[0.025,0.05,0.10,0.16][min(step,3)]
        DispatchQueue.main.asyncAfter(deadline:.now()+delay) { [weak self] in
            guard let self,self.stackRevision==revision else {return}
            guard active(),Self.unchanged(pid,origin) else {self.invalidate();return}
            let index=self.controls
            self.worker.async { [weak self] in
                let selection=index.stackSelection(stack,dock:dock,screens:screens)
                DispatchQueue.main.async { [weak self] in
                    guard let self,self.stackRevision==revision else {return}
                    guard selection.open,active(),Self.unchanged(pid,origin) else {self.invalidate();return}
                    self.nativeMenuUntil=ProcessInfo.processInfo.systemUptime+6
                    if let ring=selection.ring {
                        if self.outline?.isVisible != true || (self.outline?.contentView as? TargetOutline)?.stack != ring {
                            self.show(ring.rect,stack:ring)
                        }
                    } else {self.outline?.orderOut(nil)}
                    self.followStack(stack,dock:dock,pid:pid,origin:origin,screens:screens,
                                     revision:revision,active:active,step:step+1)
                }
            }
        }
    }

    private func highlight(_ candidate:FocusItem,pid:pid_t,frames:[CGRect],whileActive:@escaping ()->Bool) {
        let token=generation,index=controls
        inputActive=whileActive
        entering=false
        self.target=candidate
        self.current={whileActive() && Self.unchanged(pid,candidate.point)}
        let event=CGEvent(mouseEventSource:nil,mouseType:.mouseMoved,mouseCursorPosition:candidate.point,mouseButton:.left)
        event?.post(tap:.cghidEventTap)
        self.show(candidate.rect)
        if candidate.role=="AXDockItem" {
            // The Dock animates under the cursor for several frames.
            // Follow the selected AX item, never the moving hit target.
            for delay in [0.055,0.16,0.30] {
                self.worker.asyncAfter(deadline:.now()+delay) { [weak self] in
                    guard let live=index.dockItems.live(candidate,screens:frames) else {return}
                    DispatchQueue.main.async { [weak self] in
                        guard let self,self.generation==token,!self.queue.busy,self.current(),
                              let item=self.target,CFEqual(item.element,live.element) else {return}
                        self.show(live.rect)
                    }
                }
            }
        }
        self.deadline=ProcessInfo.processInfo.systemUptime+6
        self.watch?.invalidate()
        let timer=Timer(timeInterval:0.10,repeats:true) { [weak self] t in
            guard let self else {t.invalidate();return}
            if ProcessInfo.processInfo.systemUptime>self.deadline || !self.current() {self.invalidate()}
        }
        self.watch=timer
        RunLoop.main.add(timer,forMode:.common)
        // Let WindowServer apply the hover before a second input.
        DispatchQueue.main.asyncAfter(deadline:.now()+0.018) { [weak self] in
            guard let self,self.generation==token else {return}
            self.finishMove()
        }
    }

    // AXPress may return before the new window exists. Keep the D-pad
    // session alive across that PID change, but do not forward repeated A
    // presses or held directions to a control that has not been shown yet.
    private func beginEntry(_ destination:FocusDestination,at origin:CGPoint,whileActive:@escaping ()->Bool) {
        cancel()
        entering=true
        queue.begin()
        enter(destination,at:origin,token:generation,whileActive:whileActive,
              until:ProcessInfo.processInfo.systemUptime+3)
    }
    private func enter(_ destination:FocusDestination,at origin:CGPoint,token:Int,
                       whileActive:@escaping ()->Bool,until:Double) {
        DispatchQueue.main.asyncAfter(deadline:.now()+0.16) { [weak self] in
            guard let self,self.generation==token else {return}
            guard whileActive(),ProcessInfo.processInfo.systemUptime<until,let here=CGEvent(source:nil)?.location,
                  hypot(here.x-origin.x,here.y-origin.y)<4,let screen=NSScreen.screens.first else {
                self.invalidate();return
            }
            guard let app=NSWorkspace.shared.frontmostApplication,
                  destination.matches(pid:app.processIdentifier,bundleURL:app.bundleURL,finder:app.bundleIdentifier=="com.apple.finder") else {
                self.enter(destination,at:origin,token:token,whileActive:whileActive,until:until)
                return
            }
            let frames=NSScreen.screens.map {
                CGRect(x:$0.frame.minX,y:screen.frame.maxY-$0.frame.maxY,width:$0.frame.width,height:$0.frame.height)
            }
            let index=self.controls,pid=app.processIdentifier,finder=app.bundleIdentifier=="com.apple.finder"
            self.worker.async { [weak self] in
                let item=index.entry(pid:pid,finder:finder,origin:origin,screens:frames)
                DispatchQueue.main.async { [weak self] in
                    guard let self,self.generation==token else {return}
                    guard whileActive(),Self.unchanged(pid,origin) else {self.invalidate();return}
                    if let item {
                        self.highlight(item,pid:pid,frames:frames,whileActive:whileActive)
                    } else {
                        self.enter(destination,at:origin,token:token,whileActive:whileActive,until:until)
                    }
                }
            }
        }
    }

    private func finishMove() {
        switch queue.finish(hasTarget:target != nil) {
        case .idle:break
        case .move(let action):action()
        case .activate:_=activate()
        case .nativeConfirm:rememberMenuChoice();onNativeConfirm()
        }
    }

    private func rememberMenuChoice() {
        stackRevision &+= 1
        outline?.orderOut(nil)
        // Return can select an app's window from its Dock menu. Preserve
        // that origin just as for a direct pointer click on the icon.
        if nativeMenuUntil>0,let point=CGEvent(source:nil)?.location {
            pointerClicked(at:point,clicks:1)
        }
        nativeMenuUntil=0
    }

    // false asks Orbit for the normal Return fallback. A stale selection
    // consumes the press instead of accidentally confirming a new dialog.
    @discardableResult func activate() -> Bool {
        if entering {return true}
        if queue.busy {queue.confirm();return true}
        guard let item=target else {rememberMenuChoice();return false}
        guard current() else {invalidate();return true}
        guard let app=NSWorkspace.shared.frontmostApplication else {invalidate();return true}
        let token=generation, index=controls
        let pid=app.processIdentifier,finder=app.bundleIdentifier=="com.apple.finder"
        queue.confirm()
        outline?.orderOut(nil)
        worker.async { [weak self] in
            let action=index.prepare(item)
            let destination=index.destination(item,pid:pid,finder:finder)
            DispatchQueue.main.async { [weak self] in
                guard let self,self.generation==token else {return}
                guard self.current() else {self.invalidate();return}
                if case .cancel=action {self.invalidate();return}
                if let destination {
                    self.beginEntry(destination,at:item.point,whileActive:self.inputActive)
                } else {self.invalidate()}
                switch action {
                case .cancel:return
                case .address:
                    // Use the browser's location command even if a floating
                    // accessory covers the physical center of the address.
                    for down in [true,false] {
                        let key=CGEvent(keyboardEventSource:nil,virtualKey:37,keyDown:down)
                        key?.flags = .maskCommand
                        key?.postToPid(pid)
                    }
                case .press(let name):
                    self.worker.async {_ = AXUIElementPerformAction(item.element,name as CFString)}
                case .click(let count):
                    for click in 1...count {
                        for type:CGEventType in [.leftMouseDown,.leftMouseUp] {
                            let event=CGEvent(mouseEventSource:nil,mouseType:type,mouseCursorPosition:item.point,mouseButton:.left)
                            event?.flags=[]
                            event?.setIntegerValueField(.mouseEventClickState,value:Int64(click))
                            event?.post(tap:.cghidEventTap)
                        }
                    }
                }
                if item.isEditor {self.onEditorActivated(item.point)}
            }
        }
        return true
    }
}
