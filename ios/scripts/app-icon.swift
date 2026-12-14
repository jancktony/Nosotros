import AppKit
// The existing Android launcher vector, rendered as an opaque iOS asset without changing the brand.
let size=1024
let context=CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
context.setFillColor(CGColor(red:11/255,green:15/255,blue:20/255,alpha:1));context.fill(CGRect(x:0,y:0,width:size,height:size))
context.translateBy(x:0,y:CGFloat(size));context.scaleBy(x:CGFloat(size)/108,y:-CGFloat(size)/108)
let mint=CGColor(red:94/255,green:234/255,blue:212/255,alpha:1),pink=CGColor(red:249/255,green:168/255,blue:212/255,alpha:1)
context.setStrokeColor(mint);context.setLineWidth(4);context.setLineCap(.round);context.move(to:CGPoint(x:38,y:66));context.addCurve(to:CGPoint(x:70,y:42),control1:CGPoint(x:44,y:50),control2:CGPoint(x:64,y:58));context.strokePath()
context.setFillColor(mint);context.fillEllipse(in:CGRect(x:30,y:58,width:16,height:16));context.setFillColor(pink);context.fillEllipse(in:CGRect(x:62,y:34,width:16,height:16))
let image=NSBitmapImageRep(cgImage:context.makeImage()!);let data=image.representation(using:.png,properties:[:])!
try data.write(to:URL(fileURLWithPath:"ios/Nosotros/Assets.xcassets/AppIcon.appiconset/AppIcon.png"))
