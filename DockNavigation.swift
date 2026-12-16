import Cocoa

/// Magnification changes Dock frames continuously. Walk the current AX child
/// order by identity, reading a new frame only when landing or confirming.
final class DockNavigation {
    private let properties = ["AXRole","AXSubrole","AXPosition","AXSize","AXEnabled","AXHidden"] as CFArray

    private func attribute(_ item:AXUIElement,_ key:String)->CFTypeRef? {
        var result:CFTypeRef?
        guard AXUIElementCopyAttributeValue(item,key as CFString,&result) == .success else {return nil}
        return result
    }

    private func frame(_ position:CFTypeRef,_ size:CFTypeRef)->CGRect? {
        guard CFGetTypeID(position)==AXValueGetTypeID(),CFGetTypeID(size)==AXValueGetTypeID() else {return nil}
        var p=CGPoint.zero,s=CGSize.zero
        guard AXValueGetValue(position as! AXValue,.cgPoint,&p),
              AXValueGetValue(size as! AXValue,.cgSize,&s),
              p.x.isFinite,p.y.isFinite,s.width.isFinite,s.height.isFinite,s.width>0,s.height>0 else {return nil}
        return CGRect(origin:p,size:s)
    }

    private func bounds(_ item:AXUIElement)->CGRect? {
        guard let p=attribute(item,"AXPosition"),let s=attribute(item,"AXSize") else {return nil}
        return frame(p,s)
    }

    // Never jump past an unreadable icon. Only a known separator, disabled
    // tile or hidden child can safely be skipped during a press.
    enum Tile<T> {case item(T),skip,unavailable}
    static func neighbor<T>(_ count:Int,index:Int,delta:Int,read:(Int)->Tile<T>)->T? {
        guard (0..<count).contains(index),delta==1 || delta == -1 else {return nil}
        var i=index+delta
        while (0..<count).contains(i) {
            switch read(i) {
            case .skip:i+=delta
            case .unavailable:return nil
            case .item(let value):return value
            }
        }
        return nil
    }

    private func tile(_ item:AXUIElement,screens:[CGRect])->Tile<FocusItem> {
        AXUIElementSetMessagingTimeout(item,0.04)
        var raw:CFArray?
        guard AXUIElementCopyMultipleAttributeValues(item,properties,[],&raw) == .success,
              let values=raw as? [AnyObject],values.count==6,let role=values[0] as? String else {return .unavailable}
        guard role=="AXDockItem",values[1] as? String != "AXSeparatorDockItem",
              values[4] as? Bool != false,values[5] as? Bool != true else {return .skip}
        guard let rect=frame(values[2],values[3]),
              let shown=screens.map({rect.intersection($0)}).max(by:{$0.width*$0.height<$1.width*$1.height}),
              shown.width>=5,shown.height>=5 else {return .unavailable}
        return .item(FocusItem(element:item,role:role,rect:shown,finderIcon:false))
    }

    func live(_ item:FocusItem,screens:[CGRect])->FocusItem? {
        guard item.role=="AXDockItem",case .item(let updated)=tile(item.element,screens:screens) else {return nil}
        return updated
    }

    static func increment(horizontal:Bool,direction:Int,first:CGRect?,last:CGRect?)->Int? {
        let sign:Int
        switch (horizontal,direction) {
        case (true,2048),(false,1024):sign=1
        case (true,4096),(false,8192):sign = -1
        default:return nil
        }
        guard let first,let last else {return sign}
        let reversed=horizontal ? last.midX<first.midX:last.midY<first.midY
        return reversed ? -sign:sign
    }

    // Dock magnification pushes adjacent icons away from the pointer. Moving
    // to a magnified neighbor's *current* center can overshoot by one tile
    // when the Dock reflows. AXList keeps its resting thickness. Icons grow
    // equally on both axes, so use that thickness to recover resting spacing.
    static func aim(origin:CGPoint,source:CGRect,target:CGRect,list:CGRect,horizontal:Bool)->CGRect {
        let thickness=horizontal ? list.height:list.width
        let sourceGrowth=max(0,(horizontal ? source.height:source.width)-thickness)
        let targetGrowth=max(0,(horizontal ? target.height:target.width)-thickness)
        let pitch=max((horizontal ? source.width:source.height)-sourceGrowth,
                      (horizontal ? target.width:target.height)-targetGrowth)
        let growth=(sourceGrowth+targetGrowth)/2
        guard thickness>0,pitch>0,growth>0.5 else {return target}
        let correction=growth/(pitch+growth)
        return horizontal ? target.offsetBy(dx:(origin.x-target.midX)*correction,dy:0)
                          : target.offsetBy(dx:0,dy:(origin.y-target.midY)*correction)
    }

    // A grid and a fan both take native arrow/Return/Escape input. The
    // fan reports a zero frame and the same AXList role as the Dock strip.
    static func capturesArrows(role:String,firstChild:String?) -> Bool {
        switch role {
        case "AXMenu","AXMenuItem","AXGrid":return true
        case "AXList":return firstChild=="AXImage"
        default:return false
        }
    }

    static func bottomIndex(_ rects:[CGRect],origin:CGPoint,screen:CGRect)->Int? {
        rects.indices.filter { i in
            let r=rects[i]
            return screen.contains(CGPoint(x:r.midX,y:r.midY)) && r.midY>origin.y &&
                r.maxY>=screen.maxY-20
        }.min { abs(rects[$0].midX-origin.x)<abs(rects[$1].midX-origin.x) }
    }

    func bottom(pid:pid_t,origin:CGPoint,screens:[CGRect])->FocusItem? {
        let app=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.04)
        guard let screen=screens.first(where:{$0.contains(origin)}),
              let lists=attribute(app,"AXChildren") as? [AXUIElement] else {return nil}
        for list in lists {
            guard attribute(list,"AXRole") as? String=="AXList",
                  let strip=bounds(list),strip.width>strip.height,strip.intersects(screen),
                  let children=attribute(list,"AXChildren") as? [AXUIElement] else {continue}
            let choices=children.compactMap { item -> FocusItem? in
                guard case .item(let candidate)=tile(item,screens:screens) else {return nil}
                return candidate
            }
            if let i=Self.bottomIndex(choices.map{$0.rect},origin:origin,screen:screen) {return choices[i]}
        }
        return nil
    }

    func step(pid:pid_t,origin:CGPoint,direction:Int,previous:FocusItem?,screens:[CGRect])->(handled:Bool,target:FocusItem?) {
        let anchor:AXUIElement
        if let previous,previous.role=="AXDockItem",previous.rect.insetBy(dx:-4,dy:-4).contains(origin) {
            // Even when the pointer now hits a different magnified tile,
            // keep stepping from the last intentionally selected item.
            var owner:pid_t=0
            guard AXUIElementGetPid(previous.element,&owner) == .success,owner==pid else {return (false,nil)}
            anchor=previous.element
        } else {
            let app=AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app,0.04)
            var hit:AXUIElement?
            guard AXUIElementCopyElementAtPosition(app,Float(origin.x),Float(origin.y),&hit) == .success,
                  let hit else {return (false,nil)}
            AXUIElementSetMessagingTimeout(hit,0.04)
            guard attribute(hit,"AXRole") as? String=="AXDockItem" else {return (false,nil)}
            anchor=hit
        }
        AXUIElementSetMessagingTimeout(anchor,0.04)
        guard let parent=attribute(anchor,"AXParent"),CFGetTypeID(parent)==AXUIElementGetTypeID() else {return (true,nil)}
        let list=parent as! AXUIElement
        AXUIElementSetMessagingTimeout(list,0.04)
        guard attribute(list,"AXRole") as? String=="AXList" else {return (false,nil)}
        let horizontal:Bool
        switch attribute(list,"AXOrientation") as? String {
        case "AXHorizontalOrientation":horizontal=true
        case "AXVerticalOrientation":horizontal=false
        default:
            guard let rect=bounds(list) else {return (false,nil)}
            horizontal=rect.width>=rect.height
        }
        guard Self.increment(horizontal:horizontal,direction:direction,first:nil,last:nil) != nil else {return (false,nil)}
        guard let items=attribute(list,"AXChildren") as? [AXUIElement],
              let index=items.firstIndex(where:{CFEqual($0,anchor)}),
              let first=items.first,let last=items.last else {return (true,nil)}
        AXUIElementSetMessagingTimeout(first,0.04)
        AXUIElementSetMessagingTimeout(last,0.04)
        guard let delta=Self.increment(horizontal:horizontal,direction:direction,first:bounds(first),last:bounds(last)) else {return (false,nil)}
        let target=Self.neighbor(items.count,index:index,delta:delta) {tile(items[$0],screens:screens)}
        guard let target,let source=bounds(anchor),let strip=bounds(list) else {return (true,target)}
        let aim=Self.aim(origin:origin,source:source,target:target.rect,list:strip,horizontal:horizontal)
        return (true,FocusItem(element:target.element,role:target.role,rect:aim,finderIcon:false))
    }
}
