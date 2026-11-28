import AppKit

// Draw one master and downsample it so the app bundle and toolbar share the same mark.
let side: CGFloat = 1024
let image = NSImage(size: NSSize(width: side, height: side))
image.lockFocus()
let face = NSBezierPath(roundedRect: NSRect(x: 67, y: 60, width: 890, height: 890), xRadius: 215, yRadius: 215)
NSGradient(colors: [
    NSColor(srgbRed: 0.14, green: 0.14, blue: 0.16, alpha: 1),
    NSColor(srgbRed: 0.34, green: 0.34, blue: 0.37, alpha: 1),
    NSColor(srgbRed: 0.68, green: 0.68, blue: 0.71, alpha: 1)
])!.draw(in: face, angle: 60)
func island(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ alpha: CGFloat) {
    let p = NSBezierPath()
    p.move(to: NSPoint(x: x, y: y))
    p.curve(to: NSPoint(x: x+w*0.32, y: y+h*0.55), controlPoint1: NSPoint(x: x-w*0.03, y: y+h*0.28), controlPoint2: NSPoint(x: x+w*0.19, y: y+h*0.36))
    p.curve(to: NSPoint(x: x+w*0.68, y:y+h*0.81), controlPoint1:NSPoint(x:x+w*0.47,y:y+h*0.9),controlPoint2:NSPoint(x:x+w*0.55,y:y+h))
    p.curve(to:NSPoint(x:x+w,y:y+h*0.18),controlPoint1:NSPoint(x:x+w*0.81,y:y+h*0.64),controlPoint2:NSPoint(x:x+w*1.02,y:y+h*0.35))
    p.curve(to:NSPoint(x:x,y:y),controlPoint1:NSPoint(x:x+w*0.99,y:y-h*0.12),controlPoint2:NSPoint(x:x+w*0.07,y:y-h*0.18))
    p.close()
    NSColor.white.withAlphaComponent(alpha).setFill()
    p.fill()
}
island(205, 325, 614, 370, 0.38)
island(205, 292, 535, 315, 0.9)
let horizon = NSBezierPath(roundedRect:NSRect(x:370,y:213,width:284,height:27),xRadius:13.5,yRadius:13.5)
NSColor.white.withAlphaComponent(0.78).setFill()
horizon.fill()
image.unlockFocus()
guard CommandLine.arguments.count == 3 else { exit(2) }
let pixelSize = Int(CommandLine.arguments[1])!
let rep = NSBitmapImageRep(bitmapDataPlanes:nil, pixelsWide:pixelSize, pixelsHigh:pixelSize, bitsPerSample:8, samplesPerPixel:4, hasAlpha:true, isPlanar:false, colorSpaceName:.deviceRGB, bytesPerRow:0, bitsPerPixel:0)!
let context = NSGraphicsContext(bitmapImageRep:rep)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
context.imageInterpolation = .high
image.draw(in:NSRect(x:0,y:0,width:pixelSize,height:pixelSize))
NSGraphicsContext.restoreGraphicsState()
try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
