import SwiftUI

private struct DockWave:Shape {
    var ratio:CGFloat
    var animatableData:CGFloat {get {ratio} set {ratio=newValue}}
    func path(in r:CGRect)->Path {let x=r.width*ratio,l=max(1,x-34),right=min(r.width-1,x+34),y=r.height-2;var p=Path();p.move(to:.init(x:1,y:y));p.addLine(to:.init(x:l,y:y));p.addCurve(to:.init(x:x,y:5),control1:.init(x:(l+x)/2,y:y),control2:.init(x:(l+x)/2,y:5));p.addCurve(to:.init(x:right,y:y),control1:.init(x:(right+x)/2,y:5),control2:.init(x:(right+x)/2,y:y));p.addLine(to:.init(x:r.width-1,y:y));return p}
}
private struct DockNotch:Shape {
    var ratio:CGFloat
    var animatableData:CGFloat {get {ratio} set {ratio=newValue}}
    func path(in r:CGRect)->Path {let w=r.width,h=r.height,x=w*ratio,l=max(26,x-34),right=min(w-26,x+34);var p=Path();p.move(to:.init(x:26,y:1));p.addLine(to:.init(x:l,y:1));p.addCurve(to:.init(x:x,y:27),control1:.init(x:(l+x)/2,y:1),control2:.init(x:(l+x)/2,y:27));p.addCurve(to:.init(x:right,y:1),control1:.init(x:(right+x)/2,y:27),control2:.init(x:(right+x)/2,y:1));p.addLine(to:.init(x:w-26,y:1));p.addQuadCurve(to:.init(x:w-1,y:26),control:.init(x:w-1,y:1));p.addLine(to:.init(x:w-1,y:h-26));p.addQuadCurve(to:.init(x:w-26,y:h-1),control:.init(x:w-1,y:h-1));p.addLine(to:.init(x:26,y:h-1));p.addQuadCurve(to:.init(x:1,y:h-26),control:.init(x:1,y:h-1));p.addLine(to:.init(x:1,y:26));p.addQuadCurve(to:.init(x:26,y:1),control:.init(x:1,y:1));p.closeSubpath();return p}
}
private struct DockBeam:Shape {
    var ratio:CGFloat
    var animatableData:CGFloat {get {ratio} set {ratio=newValue}}
    func path(in r:CGRect)->Path {let x=r.width*ratio;var p=Path();p.move(to:.init(x:x-10,y:1));p.addLine(to:.init(x:x+10,y:1));p.addLine(to:.init(x:x+32,y:r.height-6));p.addLine(to:.init(x:x-32,y:r.height-6));p.closeSubpath();return p}
}
struct NativeDockChrome:View {
    let ratio:CGFloat;let style:String;let accent:Color
    var body:some View {GeometryReader {g in ZStack {
        if style=="notch" {DockNotch(ratio:ratio).fill(.ultraThinMaterial);DockNotch(ratio:ratio).stroke(Color.primary.opacity(0.15),lineWidth:1);Circle().fill(accent.opacity(0.24)).overlay(Circle().stroke(accent,lineWidth:1)).frame(width:36,height:36).position(x:g.size.width*ratio,y:9)}
        else {Capsule().fill(.ultraThinMaterial);Capsule().stroke(Color.primary.opacity(0.15),lineWidth:1)
            if style=="spotlight" {DockBeam(ratio:ratio).fill(LinearGradient(colors:[accent.opacity(0.5),accent.opacity(0)],startPoint:.top,endPoint:.bottom));Capsule().fill(accent).frame(width:22,height:3).position(x:g.size.width*ratio,y:2)}
            else {DockWave(ratio:ratio).stroke(accent.opacity(0.12),lineWidth:7);DockWave(ratio:ratio).stroke(accent,lineWidth:1.6)}
        }
    }}.allowsHitTesting(false)
    }
}
