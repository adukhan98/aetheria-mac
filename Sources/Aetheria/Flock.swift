import Foundation
import simd

struct Feather {
    var xy: Vec
    var color: Vec
    init(_ p: Point,_ c: Vec) { xy = Vec(p.x,p.y,0,1); color = c }
}

// Articulated wings in local 3D, seen from a slightly elevated side view.
// Distal joints lag the shoulder, and the primaries spread on the downstroke.
struct Flock {
    var verts: [Feather] = []
    private var epoch: Float = 0
    private let formation: [Point] = [
        Point(0,0),Point(-83,39),Point(-105,-31),Point(-157,83),
        Point(-184,-39),Point(-247,126),Point(-286,-66),Point(-383,-92),Point(-422,-57)
    ]
    mutating func start(at time: Float) { epoch = time }
    mutating func update(time: Float, eclipse: Float) {
        verts.removeAll(keepingCapacity:true)
        let age = time-epoch
        if age<0 || age>20 { return }
        for (i,d) in formation.enumerated().reversed() {
            let f = Float(i)
            let pos = 377 + 94*age + d.x
            if pos<380 || pos>1594 { continue }
            let y = 338 + d.y + sinf(age*0.84+f)*9 - 0.095*(pos-661)
            let phase = 8.7*age+f*3.7+1.4*sinf(age*0.84+f)
            let flap = 0.24 + 0.76*ease(-0.82,-0.11,sinf(1.5*age+f))
            let center = Point(pos,y+flap*sinf(phase-0.43)*2.1)
            let scale = (0.89-f*0.042)*(1+0.12*sinf(age*0.8+f))
            let againstMoon = 1-ease(131,178,simd_distance(center,Scene.moon))
            let alpha = ease(397,673,pos)
            let white = (1-0.7*againstMoon*(1-eclipse))*(1-0.35*eclipse)
            let color = Vec(0.95*white,0.94*white,0.92*white,alpha)
            crane(center,scale,phase,flap,0.33+0.19*sinf(age+f),color)
        }
    }
    private mutating func triangle(_ a:Point,_ b:Point,_ c:Point,_ ink:Vec) {
        verts.append(Feather(a,ink)); verts.append(Feather(b,ink)); verts.append(Feather(c,ink))
    }
    private mutating func quad(_ a:Point,_ b:Point,_ c:Point,_ d:Point,_ ink:Vec) {
        triangle(a,b,c,ink); triangle(a,c,d,ink)
    }
    private mutating func crane(_ p:Point,_ scale:Float,_ phase:Float,_ flap:Float,_ roll:Float,_ ice:Vec) {
        let black = Vec(0.018,0.028,0.062,ice.w)
        let shade = ice*Vec(0.59,0.72,0.91,1)
        func xy(_ x: Float,_ y: Float) -> Point { p+Point(x,y)*scale }
        for side: Float in [-1,1] {
            if side>0 {
                // A long trailing pair of legs, folded tail, keel, neck and bill.
                for y: Float in [1.2,2.5] {
                    quad(xy(-6,0),xy(-24,y),xy(-26,y+0.72),xy(-6,1.6),black)
                }
                triangle(xy(-14,-2.6),xy(-4,-1),xy(-7,2),black)
                quad(xy(-10,0),xy(-3,-2.6),xy(8,-0.5),xy(0,3),ice)
                triangle(xy(-10,0),xy(0,3),xy(-3,0.3),shade)
                quad(xy(3,-1.8),xy(15,-2.3),xy(15,-0.8),xy(3,2.1),ice)
                quad(xy(13,-2.1),xy(17,-3.3),xy(19,-1.6),xy(15,-0.8),black)
                triangle(xy(15,-2.8),xy(17,-3.8),xy(19,-2.2),Vec(0.96,0.11,0.035,ice.w))
                triangle(xy(18,-2.7),xy(24,-2),xy(18,-1.5),Vec(0.97,0.65,0.27,ice.w))
            }
            let shoulder = (0.14+sinf(phase)*0.92*flap)
            let elbow = sinf(phase-0.68)*flap*1.04 - 0.025
            let wrist = sinf(phase-1.18)*flap*1.28 - 0.16
            func segment(_ angle:Float,_ span:Float) -> Point {
                let z = cosf(angle)*span*side
                return Point(-z*0.35,-sinf(angle)*span+roll*z)*scale
            }
            let a = xy(4,-1), b = a+segment(shoulder,10)+Point(2*scale,0)
            let c = b+segment(elbow,10)-Point(scale,0)
            let d = c+segment(wrist,13)
            let wing = side>0 ? ice : shade
            quad(a,b,b-Point(11*scale,0),xy(-7,1),wing)
            quad(b,c,c-Point(8*scale,0),b-Point(11*scale,0),wing)
            for i in 0..<7 {
                let j = Float(i)/6
                let vertex = c-Point(j*9*scale,0)
                let tip = d-Point(j*(13+flap*3)*scale,0) - (d-c)*(j*j*0.65)
                let base = vertex+(tip-vertex)*0.46
                quad(vertex,base,base-Point(2.2*scale,0),vertex-Point(1.7*scale,0),wing)
                triangle(base,tip,base-Point(2.45*scale,0),black)
            }
        }
    }
}
