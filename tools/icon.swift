import AppKit
for n in [16,32,128,256,512] {
 for s in 1...2 {
    let px = n*s
    let image = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:px,pixelsHigh:px,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let ctx = NSGraphicsContext(bitmapImageRep:image)!
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x:CGFloat(px)/1024,y:CGFloat(px)/1024)
    func color(_ r:CGFloat,_ g:CGFloat,_ b:CGFloat)-> NSColor { NSColor(srgbRed:r/255,green:g/255,blue:b/255,alpha:1) }
    func layer(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ corner:CGFloat,_ top:NSColor,_ bottom:NSColor) {
        let path = NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:corner,yRadius:corner)
        NSGradient(starting:bottom,ending:top)!.draw(in:path,angle:90)
    }
    layer(92,88,840,840,188,color(54,65,84),color(16,19,29))
    layer(198,180,628,610,140,color(5,14,25),color(5,14,25))
    layer(202,224,620,574,132,color(104,246,202),color(26,153,140))
    layer(227,322,570,477,113,color(174,255,225),color(90,229,199))
    for (i,h) in [84,180,302,146,224].enumerated() {
        let h = CGFloat(h)
        layer(CGFloat(302+92*i),556-h/2,52,h,26,color(27,54,67),color(17,34,48))
    }
    ctx.flushGraphics()
    try image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"Keytone.iconset/icon_\(n)x\(n)\(s == 2 ? "@2x" : "").png"))
 }
}
