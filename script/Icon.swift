import AppKit
import Foundation

let folder = URL(fileURLWithPath:".build/Aetheria.iconset")
try FileManager.default.createDirectory(at: folder,withIntermediateDirectories:true)
for pointSize in [16,32,128,256,512] {
    for factor in 1...2 {
        let n = pointSize*factor
        let cs = CGColorSpace(name:CGColorSpace.sRGB)!
        let c = CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:0,space:cs,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
        func rgb(_ hex:Int,_ alpha:CGFloat = 1) -> CGColor {
            CGColor(srgbRed:CGFloat(hex>>16)/255,green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:alpha)
        }
        func grad(_ colors:[Int]) -> CGGradient { CGGradient(colorsSpace:cs,colors:colors.map{rgb($0)} as CFArray,locations:nil)! }
        let square = CGPath(roundedRect:CGRect(x:100,y:100,width:824,height:824),cornerWidth:190,cornerHeight:190,transform:nil)
        c.setShadow(offset:CGSize(width:0,height:-12),blur:22,color:rgb(0x07031d,0.34))
        c.addPath(square); c.setFillColor(rgb(0x041331)); c.fillPath()
        c.addPath(square); c.clip()
        c.setShadow(offset:.zero,blur:0,color:nil)
        let center = CGPoint(x:517,y:533)
        c.drawRadialGradient(grad([0xffdda0,0xff9669,0xc83362,0x562456,0x1b1949,0x08132d]), startCenter:center,startRadius:170,endCenter:center,endRadius:510,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        let disk = CGRect(x:235,y:251,width:564,height:564)
        c.saveGState()
        c.setShadow(offset:.zero,blur:46,color:rgb(0xffbe5f))
        c.addEllipse(in:disk); c.setFillColor(rgb(0xfffbd7)); c.fillPath()
        c.addEllipse(in:disk); c.clip()
        c.drawLinearGradient(grad([0xfb733d,0xffcf67,0xfff9db]),start:CGPoint(x:512,y:270),end:CGPoint(x:512,y:800),options:[.drawsAfterEndLocation,.drawsBeforeStartLocation])
        c.restoreGState()
        func poly(_ hex:Int,_ points:[CGFloat]) {
            c.beginPath(); c.move(to:CGPoint(x:points[0],y:points[1]))
            for i in stride(from:2,to:points.count,by:2) { c.addLine(to:CGPoint(x:points[i],y:points[i+1])) }
            c.closePath(); c.setFillColor(rgb(hex)); c.fillPath()
        }
        poly(0x24235c,[100,301,267,472,346,379,448,405,550,294,688,411,742,377,947,514,940,91,88,91])
        poly(0x070f35,[95,431,187,338,285,366,404,258,530,279,611,244,738,331,815,316,924,416,948,90,88,90])
        poly(0x351e59,[276,426,499,517,717,681,574,446,466,380])
        poly(0x661746,[506,433,691,592,814,582,703,637])
        poly(0x160f36,[507,432,703,637,654,529,559,390])
        poly(0x290e34,[703,637,841,572,731,591])
        poly(0xda2b35,[205,357,392,465,555,510,495,386])
        poly(0x871036,[205,357,495,386,560,445])
        poly(0xfb5c2f,[321,837,659,449,511,368])
        poly(0xe4242a,[321,837,511,368,419,561])
        poly(0x981232,[511,368,659,449,561,376])
        poly(0xffae4a,[321,837,599,530,659,449])
        for (x,y) in [(756,778),(832,712),(236,701)] {
            let x=CGFloat(x), y=CGFloat(y)
            poly(0xfff5d4,[x-16,y,x-4,y+4,x,y+28,x+4,y+4,x+16,y,x+4,y-4,x,y-28,x-4,y-4])
        }
        c.addPath(square); c.setLineWidth(8); c.setStrokeColor(rgb(0xffeeee,0.27)); c.strokePath()
        let url = folder.appendingPathComponent("icon_\(pointSize)x\(pointSize)\(factor==2 ? "@2x" : "").png")
        try NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!.write(to:url)
    }
}
