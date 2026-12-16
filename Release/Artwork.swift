import AppKit

let ratio=CGFloat(Double(CommandLine.arguments[1])!)
let width=672, height=392
let image=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width*Int(ratio),pixelsHigh:height*Int(ratio),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:image)
let c=NSGraphicsContext.current!.cgContext
c.scaleBy(x:ratio,y:ratio)
func color(_ hex:Int,_ alpha:CGFloat=1)->NSColor {
    NSColor(srgbRed:CGFloat((hex >> 16)&255)/255,green:CGFloat((hex >> 8)&255)/255,blue:CGFloat(hex&255)/255,alpha:alpha)
}
func glow(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ tint:NSColor) {
    let colors=[tint.cgColor,tint.withAlphaComponent(0).cgColor] as CFArray
    let grad=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:colors,locations:nil)!
    let point=CGPoint(x:x,y:y)
    c.drawRadialGradient(grad,startCenter:point,startRadius:0,endCenter:point,endRadius:radius,options:[])
}
func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ font:NSFont,_ tint:NSColor) {
    let label=NSAttributedString(string:text,attributes:[.font:font,.foregroundColor:tint])
    label.draw(at:NSPoint(x:(x-label.size().width/2).rounded(),y:(y-label.size().height/2).rounded()))
}
let bounds=NSRect(x:0,y:0,width:width,height:height)
NSGradient(colors:[color(0x1b232d),color(0x121820),color(0x0b1016)])!.draw(in:bounds,angle:-90)
glow(159,187,206,color(0xdfe3ef,0.085))
glow(513,187,206,color(0xe6ebff,0.08))
for x in [164.0,508.0] {
    let pad=NSBezierPath(roundedRect:NSRect(x:x-77,y:112,width:154,height:154),xRadius:37,yRadius:37)
    color(0xffffff,0.035).setFill();pad.fill()
    color(0xffffff,0.085).setStroke();pad.lineWidth=1;pad.stroke()
}
for left in [true,false] {
    for i in 0..<6 {
        for j in 0..<4 {
            let x=left ? 36+i*10 : width-36-i*10
            let y=height-39-j*10
            color(0xe6ebef,0.18-Double(i+j)*0.013).setFill()
            NSBezierPath(ovalIn:NSRect(x:x-1,y:y-1,width:2,height:2)).fill()
        }
    }
}
label("Steam Controller for Mac",336,343,.systemFont(ofSize:29,weight:.bold),color(0xf8fbff))
label("Drag the controller to Applications to install.",336,308,.systemFont(ofSize:16,weight:.medium),color(0xc1cedb))
let arrow=NSBezierPath()
arrow.move(to:NSPoint(x:299,y:189));arrow.line(to:NSPoint(x:373,y:189))
arrow.move(to:NSPoint(x:353,y:209));arrow.line(to:NSPoint(x:373,y:189));arrow.line(to:NSPoint(x:353,y:169))
arrow.lineCapStyle = .round;arrow.lineJoinStyle = .round;arrow.lineWidth=6
color(0xf4f5f7).setStroke();arrow.stroke()
color(0xffffff,0.105).setFill()
NSRect(x:57,y:71,width:558,height:1).fill()
label("Open the app from Applications, then follow the setup steps.",336,42,.systemFont(ofSize:14,weight:.medium),color(0xb4c2cf))
if CommandLine.arguments.count>3 {
    let path=CommandLine.arguments[3]
    let controller=NSImage(contentsOfFile:path)!
    controller.draw(in:NSRect(x:104,y:129,width:120,height:120))
    let folder=NSWorkspace.shared.icon(forFile:"/Applications")
    folder.draw(in:NSRect(x:448,y:129,width:120,height:120))
    for (x,name) in [(164.0,"Steam Controller for Mac"),(508.0,"Applications")] {
        label(name,x,96,.systemFont(ofSize:13,weight:.medium),.white)
    }
}
try image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
