// Aetheria • X film. Native re-render with timed mouse gestures and a moving camera.
// The desktop build never uses these controls. All time codes are at 30 fps.
import AppKit
import Metal
import CoreText
import simd

let width = 1920, height = 1080
let frameCount = 768
let clickFrames = [48, 132, 328, 387, 488]
let proof = CommandLine.arguments.contains("--proof")
let scale = proof ? 1 : 1.5
let W = Int(CGFloat(width)*scale), H = Int(CGFloat(height)*scale)
let proofFrames = Set([0,17,34,49,66,92,112,135,159,186,216,234,254,275,298,326,334,355,378,391,425,459,482,495,524,551,579,603,626,663,702,743,767])

func soft(_ x:Float) -> Float {
    let t = clamp(x)
    return t*t*t*(10+t*(-15+6*t))
}
func ramp(_ f:Float, _ a:Float, _ b:Float) -> Float { soft((f-a)/(b-a)) }
func mix(_ a:Point,_ b:Point,_ x:Float) -> Point { a + (b-a)*x }
func sweep(_ f:Float,_ start:Float,_ end:Float,_ a:Point,_ b:Point,_ c:Point,_ d:Point) -> Point {
    let t = ease(start,end,f), u = 1-t
    return a*(u*u*u) + b*(3*u*u*t) + c*(3*u*t*t) + d*(t*t*t)
}

// Use the very same hit testing that handles desktop clicks.
func gesture(_ f:Float) -> Point? {
    let first = Point(0.783,0.325), second = Point(0.739,0.232)
    let ripple = Point(0.674,0.815), lamp = Point(0.359,0.633), moon = Point(0.61,0.252)
    switch f {
    case ..<15: return sweep(f,-39,15,Point(0.73,0.203),Point(0.74,0.31),Point(0.53,0.36),Point(0.464,0.19))
    case 15..<48: return sweep(f,15,46,Point(0.464,0.19),Point(0.512,0.06),Point(0.68,0.46),first)
    case 48..<109: return sweep(f,52,88,first,Point(0.761,0.286),Point(0.671,0.236),Point(0.617,0.268))
    case 109..<132: return sweep(f,109,130,Point(0.617,0.268),Point(0.642,0.261),Point(0.694,0.199),second)
    case 132..<213: return sweep(f,136,174,second,Point(0.705,0.256),Point(0.657,0.331),Point(0.628,0.302))
    case 213..<256: return sweep(f,213,256,Point(0.628,0.302),Point(0.59,0.349),Point(0.50,0.33),Point(0.459,0.165))
    case 256..<301: return sweep(f,256,301,Point(0.459,0.165),Point(0.61,0.334),Point(0.755,0.14),Point(0.82,0.431))
    case 301..<328: return sweep(f,301,326,Point(0.82,0.431),Point(0.84,0.615),Point(0.784,0.743),ripple)
    case 328..<387: return sweep(f,331,384,ripple,Point(0.51,0.965),Point(0.369,0.796),lamp)
    case 387..<488: return sweep(f,404,485,lamp,Point(0.328,0.48),Point(0.747,0.535),moon)
    case 488..<544: return sweep(f,492,540,moon,Point(0.612,0.373),Point(0.762,0.489),Point(0.898,0.242))
    default: return nil
    }
}
func camera(_ f:Float) -> Vec {
    // Kneel in toward the shape in the sky, drift back for the time lapse,
    // then follow the wake to the traveler's lantern.
    let birds = ramp(f,60,103)*(1-ramp(f,177,223))
    let water = ramp(f,287,345)*(1-ramp(f,392,455))
    let solar = ramp(f,489,543)*(1-ramp(f,567,662))
    let push = 0.04 * (1-ramp(f,0,49))
    let magnification = 1 + 0.935*birds + 0.44*water + 0.43*solar + push
    let pivot = Point(0.742,0.032)*birds + mix(Point(0.70,0.93),Point(0.295,0.791),ramp(f,325,389))*water
                + Point(0.666,0.053)*solar + Point(0.53,0.4)*(1-birds-water-solar)
    let d = 1/magnification
    return Vec(pivot.x*(1-d),pivot.y*(1-d),d,d)
}
func light(_ f:Float) -> Vec {
    let noon = ease(104,159,f)*(1-ease(215,260,f))
    let evening = (1-noon)*(1-ease(266,316,f))
    return Vec(noon,evening,0,0)
}
func artPoint(_ p:Point,_ camera:Vec) -> CGPoint {
    CGPoint(x:Double((p.x-camera.x)/camera.z)*1920,y:Double(1-(p.y-camera.y)/camera.w)*1080)
}

let cs = CGColorSpace(name:CGColorSpace.sRGB)!
let ink = CGColor(srgbRed:0.026,green:0.024,blue:0.070,alpha:1)
let milk = CGColor(srgbRed:1,green:0.987,blue:0.953,alpha:1)
let gold = CGColor(srgbRed:1,green:0.848,blue:0.578,alpha:1)
func words(_ c:CGContext,_ value:String,_ face:NSFont,_ x:CGFloat,_ y:CGFloat,_ color:CGColor,_ space:CGFloat=0) {
    let attrs: [NSAttributedString.Key:Any] = [.font:face,.foregroundColor:NSColor(cgColor:color)!, .kern:space]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string:value,attributes:attrs))
    c.saveGState()
    c.textMatrix = .identity
    c.textPosition = CGPoint(x:x,y:y)
    CTLineDraw(line,c)
    c.restoreGState()
}
func serif(_ n:CGFloat,_ italic:Bool=false) -> NSFont {
    let name = italic ? "Baskerville-Italic" : "Baskerville"
    return NSFont(name:name,size:n) ?? NSFont.systemFont(ofSize:n,weight:.medium)
}
func shade(_ c:CGContext,alpha:CGFloat) {
    let shades = [CGColor(srgbRed:0.013,green:0.007,blue:0.045,alpha:0.89),
                  CGColor(srgbRed:0.013,green:0.007,blue:0.055,alpha:0.66),
                  CGColor(srgbRed:0.013,green:0.007,blue:0.055,alpha:0)]
    let g = CGGradient(colorsSpace:cs,colors:shades as CFArray,locations:[0,0.48,1])!
    c.saveGState()
    c.setAlpha(alpha)
    c.scaleBy(x:1.87,y:1)
    c.drawRadialGradient(g,startCenter:CGPoint(x:0,y:48),startRadius:0,endCenter:CGPoint(x:0,y:48),endRadius:638,options:[])
    c.restoreGState()
}
func title(_ c:CGContext,frame f:Float) {
    let intro = 1-ramp(f,54,72)
    let afternoon = ramp(f,207,223)*(1-ramp(f,282,306))
    let question = ramp(f,427,443)*(1-ramp(f,488,506))
    let end = ramp(f,628,665)
    let alpha = max(intro,afternoon,question,end)
    if alpha<0.001 { return }
    shade(c,alpha:CGFloat(alpha))
    c.saveGState()
    c.setShadow(offset:CGSize(width:0,height:-2),blur:13,color:CGColor(gray:0,alpha:0.48))
    c.setAlpha(CGFloat(alpha))
    let up = CGFloat((1-alpha)*27)
    if intro>0 {
        words(c,"I put 1,580 birds",.systemFont(ofSize:77,weight:.semibold),106,218+up,milk,-2.0)
        words(c,"on my desktop.",serif(101,true),103,126+up,gold,-1.8)
    } else if afternoon>0 {
        words(c,"The sky follows",.systemFont(ofSize:74,weight:.semibold),106,218-up,milk,-2.0)
        words(c,"my Mac’s clock.",serif(98,true),103,126-up,gold,-1.4)
    } else if question>0 {
        words(c,"What if I click",.systemFont(ofSize:74,weight:.semibold),106,218-up,milk,-2.0)
        words(c,"the moon?",serif(98,true),103,126-up,gold,-1.4)
    } else if end>0 {
        words(c,"Aetheria",serif(152),100,201-up,milk,-4.0)
        let appear = CGFloat(ramp(f,648,679))
        c.setAlpha(appear)
        words(c,"An interactive wallpaper for Mac",.systemFont(ofSize:47,weight:.medium),109,130-22*(1-appear),milk,-0.6)
    }
    c.restoreGState()
}
func mouse(_ c:CGContext,frame f:Float,crop:Vec) {
    guard let loc = gesture(f) else { return }
    let p = artPoint(loc,crop)
    var squeeze:Float = 1
    for when in clickFrames {
        let t = f-Float(when)
        if t > -3 && t < 10 { squeeze -= 0.22*ease(-3,0,t)*(1-ease(0,9,t)) }
        if t<0 || t>22 { continue }
        let age = CGFloat(t/22)
        c.saveGState()
        let q = artPoint(gesture(Float(when))!,crop)
        let r = 9 + 57*(1-pow(1-age,3))
        let box = CGRect(x:q.x-r,y:q.y-r,width:r*2,height:2*r)
        c.setAlpha((1-age)*0.93)
        c.setStrokeColor(ink.copy(alpha:0.57)!)
        c.setLineWidth(6*(1-age)+1)
        c.strokeEllipse(in:box)
        c.setStrokeColor(milk)
        c.setLineWidth(3*(1-age)+1.5)
        c.strokeEllipse(in:box)
        c.restoreGState()
    }
    let fade = (1-ramp(f,67,85))+ramp(f,111,122)-ramp(f,148,164)+ramp(f,193,216)-ramp(f,503,526)
    c.saveGState()
    c.translateBy(x:p.x,y:p.y)
    let size = CGFloat(squeeze)*1.14
    c.scaleBy(x:size,y:-size)
    c.setAlpha(CGFloat(clamp(fade)))
    c.setShadow(offset:CGSize(width:0,height:-3),blur:6,color:CGColor(gray:0,alpha:0.63))
    c.setFillColor(CGColor(gray:0.038,alpha:1))
    c.setStrokeColor(CGColor(gray:1,alpha:1))
    c.setLineWidth(2.9)
    c.setLineJoin(.round)
    c.move(to:.zero)
    for p in [CGPoint(x:0,y:41),CGPoint(x:10.6,y:31),CGPoint(x:18.5,y:48.6),CGPoint(x:26.4,y:45),CGPoint(x:18.6,y:27.4),CGPoint(x:34,y:27.4)] { c.addLine(to:p) }
    c.closePath()
    c.drawPath(using:.fillStroke)
    c.restoreGState()
}

func export() throws {
    let renderer = try Renderer()
    let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:W,height:H,mipmapped:false)
    desc.storageMode = .shared
    desc.usage = [.renderTarget,.shaderRead]
    guard let output = renderer.device.makeTexture(descriptor:desc),
          let cg = CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:W*4,space:cs,
                             bitmapInfo:CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
          let base = cg.data else { throw Failure("Unable to allocate video frame") }
    cg.scaleBy(x:scale,y:scale)
    let scene = renderer.scene
    for i in -60..<frameCount {
        try autoreleasepool {
            let f = Float(i), pos = gesture(f)
            if clickFrames.contains(i), let pos { scene.press(pos) }
            scene.light.explicitMix = light(f)
            let crop = camera(f)
            guard let cb = renderer.draw(to:output,dt:1/30,cursor:pos,held:false,framing:crop) else { throw Failure("No frame") }
            cb.waitUntilCompleted()
            if let error = cb.error { throw error }
            guard i>=0 && (!proof || proofFrames.contains(i)) else { return }
            output.getBytes(base,bytesPerRow:W*4,from:MTLRegionMake2D(0,0,W,H),mipmapLevel:0)
            title(cg,frame:f)
            mouse(cg,frame:f,crop:crop)
            cg.flush()
            if proof {
                let preview = NSBitmapImageRep(cgImage:cg.makeImage()!)
                let path = String(format:".build/x/proof-%03d.jpg",i)
                try preview.representation(using:.jpeg,properties:[.compressionFactor:0.96])!.write(to:URL(fileURLWithPath:path))
            } else {
                try FileHandle.standardOutput.write(contentsOf:Data(bytesNoCopy:base,count:W*H*4,deallocator:.none))
            }
        }
    }
}
do { try export() } catch {
    FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
    exit(1)
}
