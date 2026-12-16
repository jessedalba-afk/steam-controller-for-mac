// Pure layout and order checks. No live Dock queries or pointer events.
import Cocoa

let left=4096,right=2048,up=8192,down=1024
let first=CGRect(x:-1270,y:10,width:46,height:52)
let last=CGRect(x:-700,y:11,width:43,height:48)
let bottom=CGRect(x:-1270,y:610,width:46,height:48)
for reversed in [true,false] {
    let sign = reversed ? -1:1
    for horizontal in [true,false] {
        let end=horizontal ? last:bottom
        for (direction,expected) in [(left,horizontal ? -sign:nil),(right,horizontal ? sign:nil),
                                     (up,horizontal ? nil:-sign),(down,horizontal ? nil:sign)] {
            let delta=DockNavigation.increment(horizontal:horizontal,direction:direction,
                                               first:reversed ? end:first,last:reversed ? first:end)
            precondition(delta==expected)
        }
    }
}
print("PASS   Horizontal and side Docks, reversed layouts and perpendicular exits")

// Magnification can put the pointer over a different tile than the current
// selection. Step by the selected identity's index in each live snapshot.
typealias Tile=DockNavigation.Tile<Int>
func step(_ items:[Tile],index:Int,delta:Int)->Int? {
    DockNavigation.neighbor(items.count,index:index,delta:delta){items[$0]}
}
var tiles=(0..<35).map{Tile.item($0)}
tiles.insert(.skip,at:27)
for index in tiles.indices {
    guard case .item(let value)=tiles[index] else {continue}
    precondition(step(tiles,index:index,delta:1) == (value==34 ? nil:value+1))
    precondition(step(tiles,index:index,delta:-1) == (value==0 ? nil:value-1))
}
precondition(step(tiles,index:27,delta:1)==27)
precondition(step(tiles,index:27,delta:-1)==26)
precondition(step([.item(0),.skip,.skip,.item(1)],index:0,delta:1)==1)
print("PASS   All adjacent pairs in a 35-tile Dock, separators and edge stops")

let blocked:[Tile]=[.item(0),.unavailable,.item(2)]
precondition(step(blocked,index:0,delta:1)==nil)
precondition(step(blocked,index:2,delta:-1)==nil)
precondition(step(tiles,index:-1,delta:1)==nil)
precondition(step(tiles,index:0,delta:2)==nil)
precondition(step([],index:0,delta:1)==nil)
print("PASS   Unavailable tiles, removed anchors and invalid directions cannot skip icons")

// Captured geometry, with Dock magnification enabled. A direct movement
// from x=733.525 to x=801.845 used to land two applications away.
let strip=CGRect(x:139,y:929,width:1234,height:43)
let origin=CGPoint(x:733.525,y:955.5)
let expanded=CGRect(x:698.025,y:894,width:71,height:83)
let neighbor=CGRect(x:769.025,y:899.359,width:65.641,height:77.641)
let aim=DockNavigation.aim(origin:origin,source:expanded,target:neighbor,list:strip,horizontal:true)
precondition(abs(aim.midX-origin.x-31)<0.01 && aim.midY==neighbor.midY)
let acrossSeparator=CGRect(x:1109.9,y:905,width:60,height:72)
let skip=DockNavigation.aim(origin:CGPoint(x:1043.525,y:955.5),source:expanded.offsetBy(dx:310,dy:0),
                            target:acrossSeparator,list:strip,horizontal:true)
precondition(abs(skip.midX-1088.475)<1)
let regular=CGRect(x:749,y:934,width:31,height:43)
precondition(DockNavigation.aim(origin:origin,source:regular.offsetBy(dx:-31,dy:0),target:regular,
                                 list:strip,horizontal:true)==regular)
func transpose(_ r:CGRect)->CGRect { CGRect(x:r.minY,y:r.minX,width:r.height,height:r.width) }
let side=DockNavigation.aim(origin:CGPoint(x:origin.y,y:origin.x),source:transpose(expanded),
                            target:transpose(neighbor),list:transpose(strip),horizontal:false)
precondition(abs(side.midY-aim.midX)<0.01 && side.midX==aim.midY)
print("PASS   Magnification-compensated cursor placement on both axes and across a separator")

for role in ["AXGrid","AXMenu","AXMenuItem"] {
    precondition(DockNavigation.capturesArrows(role:role,firstChild:nil))
}
precondition(DockNavigation.capturesArrows(role:"AXList",firstChild:"AXImage"))
precondition(!DockNavigation.capturesArrows(role:"AXList",firstChild:"AXDockItem"))
precondition(!DockNavigation.capturesArrows(role:"AXList",firstChild:nil))
print("PASS   Applications grid and Documents fan own arrows while the Dock strip stays navigable")
let screen=CGRect(x:0,y:0,width:1512,height:982)
let icons=[CGRect(x:-45,y:930,width:34,height:45),CGRect(x:359,y:690,width:34,height:45),
           CGRect(x:315,y:930,width:34,height:45),CGRect(x:349,y:930,width:34,height:45)]
precondition(DockNavigation.bottomIndex(icons,origin:CGPoint(x:359,y:800),screen:screen)==3)
precondition(DockNavigation.bottomIndex(icons,origin:CGPoint(x:5,y:800),screen:screen)==2)
precondition(DockNavigation.bottomIndex(icons,origin:CGPoint(x:359,y:970),screen:screen)==nil)
print("PASS   Down at the bottom chooses the nearest icon on the same screen")

let fanIcon=CGRect(x:1119,y:815,width:66,height:66)
let ring=StackRing.make(fanIcon,fan:true,screens:[screen])!
precondition(ring.marker && ring.rect==fanIcon.insetBy(dx:4,dy:4))
let gridCell=CGRect(x:1337,y:744,width:128,height:128)
let gridRing=StackRing.make(gridCell,fan:false,screens:[screen])!
precondition(!gridRing.marker && gridRing.rect==gridCell.insetBy(dx:6,dy:6))
precondition(StackRing.make(fanIcon.offsetBy(dx:325,dy:0),fan:true,screens:[screen])?.marker==false)
precondition(StackRing.make(.zero,fan:true,screens:[screen])==nil)
precondition(StackRing.make(fanIcon.offsetBy(dx:500,dy:0),fan:false,screens:[screen])==nil)
print("PASS   Fan marker stays on screen and the grid outline fits the selected cell")
