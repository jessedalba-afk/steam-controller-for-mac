import AppKit

// One silhouette for the app, sidebar and menu bar. Points use a 1024-square
// artboard. The menu template uses transparent cutouts at small sizes.
private let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x:x-w/2, y:y-h/2, width:w, height:h), xRadius:r, yRadius:r)
}
private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> NSBezierPath {
    NSBezierPath(ovalIn: NSRect(x:x-r,y:y-r,width:r*2,height:r*2))
}
private func controller() -> NSBezierPath {
    let p=NSBezierPath()
    p.move(to:NSPoint(x:-224,y:209))
    p.curve(to:NSPoint(x:224,y:209), controlPoint1:NSPoint(x:-130,y:214), controlPoint2:NSPoint(x:130,y:214))
    p.curve(to:NSPoint(x:331,y:117), controlPoint1:NSPoint(x:289,y:205), controlPoint2:NSPoint(x:316,y:183))
    p.curve(to:NSPoint(x:359,y:-161),controlPoint1:NSPoint(x:351,y:32),controlPoint2:NSPoint(x:373,y:-86))
    p.curve(to:NSPoint(x:234,y:-205),controlPoint1:NSPoint(x:349,y:-231),controlPoint2:NSPoint(x:290,y:-251))
    p.curve(to:NSPoint(x:114,y:-146),controlPoint1:NSPoint(x:189,y:-168),controlPoint2:NSPoint(x:170,y:-146))
    p.line(to:NSPoint(x:-114,y:-146))
    p.curve(to:NSPoint(x:-234,y:-205),controlPoint1:NSPoint(x:-170,y:-146),controlPoint2:NSPoint(x:-189,y:-168))
    p.curve(to:NSPoint(x:-359,y:-161),controlPoint1:NSPoint(x:-290,y:-251),controlPoint2:NSPoint(x:-349,y:-231))
    p.curve(to:NSPoint(x:-331,y:117),controlPoint1:NSPoint(x:-373,y:-86),controlPoint2:NSPoint(x:-351,y:32))
    p.curve(to:NSPoint(x:-224,y:209),controlPoint1:NSPoint(x:-316,y:183),controlPoint2:NSPoint(x:-289,y:205))
    p.close()
    return p
}
private func draw(_ n: Int, template: Bool = false) -> Data {
    let image=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,
                               samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
                               bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    defer {NSGraphicsContext.restoreGraphicsState()}
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:image)
    let ctx=NSGraphicsContext.current!.cgContext
    let scale=CGFloat(n)/1024
    ctx.scaleBy(x:scale,y:scale)
    ctx.translateBy(x:512,y:512)
    let small=n<=32 || template
    let ink=NSColor.black
    let shell=controller()
    ctx.scaleBy(x:template ? 1.37:1.26,y:template ? 1.45:1.29)
    if !template {
        // A fine black edge keeps the white outline legible against paper.
        ink.setStroke()
        shell.lineJoinStyle = .round
        shell.lineWidth=small ? 26:15
        shell.stroke()
    }
    (template ? ink:NSColor.white).setFill()
    shell.fill()
    ink.setFill()
    if template {ctx.setBlendMode(.clear)}
    for side:CGFloat in [-1,1] {
        let x=side*150
        box(x,-51,small ? 172:167,small ? 128:140,26).fill()
        circle(side*104,105,small ? 44:49).fill()
    }
    let crossWidth:CGFloat=small ? 42:36
    box(-242,103,115,crossWidth,8).fill()
    box(-242,103,crossWidth,115,8).fill()
    for (x,y) in [(241,151),(193,103),(289,103),(241,55)] {
        circle(CGFloat(x),CGFloat(y),small ? 20:19).fill()
    }
    circle(0,78,small ? 26:29).fill()
    box(0,-51,small ? 56:67,small ? 31:33,16).fill()
    if !small {
        for side:CGFloat in [-1,1] {
            box(side*52,170,40,14,7).fill()
        }
        NSColor.white.setFill()
        for x:CGFloat in [-16,0,16] {circle(x,-51,4).fill()}
        circle(0,78,14).fill()
        if n>=128 {
            for side:CGFloat in [-1,1] {
                for i in -2...2 {
                    for j in -2...2 {
                        circle(side*150+CGFloat(i)*25,-51+CGFloat(j)*21,3.6).fill()
                    }
                }
            }
        }
    }
    return image.representation(using:.png,properties:[:])!
}
for size in [16,32,128,256,512] {
    for density in [1,2] {
        let suffix=density==1 ? "":"@2x"
        let name="icon_\(size)x\(size)\(suffix).png"
        try draw(size*density).write(to:output.appendingPathComponent(name))
    }
}
let resources=output.deletingLastPathComponent()
try draw(128,template:true).write(to:resources.appendingPathComponent("Trackpads.png"))
try draw(1024).write(to:resources.appendingPathComponent("ControllerMark.png"))
