import Foundation
import simd

enum Formation: Int, CaseIterable {
    case wild, spiral, infinity, heart
    var title: String { ["Free Flight","Whirlpool","Infinity","Heart"][rawValue] }
}

private struct Starling {
    var p, v: SIMD3<Float>
    let label: Float
    let offsets: SIMD3<Float>
    let phase: Float
    let size: Float
    let wingRate: Float
}

// A moving 3D stream tube determines the large-scale shape. Individuals
// steer toward nearby birds, separate at close range and bank into turns.
// Steering targets at the tail see a delayed history of the cursor.
final class Murmuration {
    var enabled = true
    var mode: Formation = .wild
    private var birds: [Starling] = []
    private var history = [Point](repeating:Point(1130,234),count:80)
    private var head = 0
    private var center = Point(1130,234)
    private var lastMouse = Point(-800,-800)
    private var lastMoved: Float = -10
    private var lastShape: Float = -20
    private var shapeIndex = 0
    private var special: Formation = .wild
    private var attract: Float = 0
    private var clock: Float = 0
    private var historyTime: Float = 0
    private let count = 1580
    private var cells = [Int](repeating:-1,count:58*40*11)
    private var next = [Int](repeating:-1,count:1580)
    private var oldV = [Color](repeating:.zero,count:1580)

    init() {
        var r = Seed()
        func bell() -> Float { (r.next()+r.next()+r.next()+r.next()-2)*1.56 }
        for i in 0..<count {
            let u = Float(i)/Float(count)
            let offset = Color(bell(),bell(),bell())
            let p = field(u,offset,0,.wild)
            let bird = Starling(p:p + Color(center.x,center.y,0),v:Color(50,0,0),label:u,offsets:offset,phase:r.next()*6.283,size:r.number(0.72,1.39),wingRate:r.number(28,44))
            birds.append(bird)
        }
    }

    func nextShape() {
        special = [Formation.heart,.infinity,.spiral][shapeIndex%3]
        shapeIndex += 1
        lastShape = clock
        lastMoved = clock+2.3
    }
    func choose(_ formation:Formation) {
        mode = formation
        lastShape = -20
        enabled = true
    }

    private func field(_ u:Float,_ g:Color,_ t:Float,_ shape:Formation) -> Color {
        let angle = u*6.2831853
        switch shape {
        case .wild:
            let a = 2*u-1
            let bend = sinf(3.8*a+1.03*t)
            let roll = cosf(5.21*a-0.78*t)
            let fold = cosf(t*0.52+0.6)
            let depth = sinf(3*a-t*0.87)
            let x = (242+58*cosf(t*0.72))*a + 78*fold*bend + 20*roll
            let y = 54*bend + 47*roll + a*72*sinf(0.56*t) + 24*depth
            let width = (13+18*(1+cosf(t*1.26+5*a)))*(1-0.43*abs(a))
            let sway = sinf(g.x*2+t*1.57+angle*1.31)
            return Color(x+g.x*width*0.83, y+(g.y+sway*0.23)*width*0.72, depth*84+g.z*44)
        case .spiral:
            let phi = angle*2.23+t*0.9
            let r = 37+u*171+11*g.y
            return Color((r+g.x*10)*cosf(phi),r*sinf(phi)*0.81,g.z*28-90+u*180)
        case .infinity:
            let phi = angle+t*0.61
            let a = sinf(phi)
            return Color(223*a+g.x*11,99*sinf(2*phi)+g.y*10,115*cosf(phi)+24*g.z)
        case .heart:
            let phi = angle+t*0.28
            let s = sinf(phi)
            let x = 155*s*s*s
            let y = -126*cosf(phi) + 49*cosf(2*phi) + 20*cosf(3*phi)+10*cosf(4*phi)-17
            return Color(x+g.x*11,y+g.y*10,45*sinf(2*phi+t)+g.z*30)
        }
    }

    private func bucket(_ p: Color) -> Int {
        let x = min(56,max(1,Int((p.x+240)/36)))
        let y = min(38,max(1,Int((p.y+208)/36)))
        let z = min(9,max(1,Int((p.z+320)/60)))
        return (z*40+y)*58+x
    }

    func update(dt: Float, pointer: Point, eclipse: Float, daylight:Float, into out: inout [Sprite]) {
        guard enabled else { return }
        clock += dt
        let t = clock
        if pointer.x>=0 && simd_distance(pointer,lastMouse)>0.52 && lastMouse.x>=0 { lastMoved = max(t,lastMoved) }
        lastMouse = pointer
        let idle = Point(1079+203*sinf(t*0.34)+51*cosf(t*0.65),252+111*sinf(0.51*t)-18*cosf(0.91*t))
        let follows = pointer.x<0 ? 0 : 1-ease(1.6,4.6,t-lastMoved)
        attract += (follows-attract)*(1-expf(-dt*4.5))
        let shaped = t-lastShape<5.25 || mode != .wild
        let target = shaped ? Point(min(1305,max(235,pointer.x)),min(816,max(202,pointer.y))) : Point(min(1460,max(76,pointer.x)),min(949,max(81,pointer.y)))
        let goal = idle + (target-idle)*attract
        center += (goal-center)*(1-expf(-dt*6.6))
        historyTime += dt*60
        while historyTime>=1 {
            head = (head+1)%history.count
            history[head] = center
            historyTime -= 1
        }
        let transient = (1-ease(3.8,5.8,t-lastShape))
        let shape = transient>0 ? special : mode
        let morph = transient>0 ? transient*ease(0,0.94,t-lastShape) : 1
        let h = min(dt,0.047)
        cells.withUnsafeMutableBufferPointer { $0.update(repeating:-1) }
        for i in 0..<count {
            let idx = bucket(birds[i].p)
            next[i] = cells[idx]
            cells[idx] = i
            oldV[i] = birds[i].v
        }
        let inkColor = Color(0.63,0.86,1) + Color(0.37,-0.50,-0.95)*eclipse
        for i in 0..<count {
            var b = birds[i]
            let u = b.label
            let lag = Int((1-u)*(shape == .wild ? 33 : 9))
            let anchor = history[(head+history.count-lag)%history.count]
            var offset = field(u,b.offsets,t,shape)
            if morph<1 {
                let base = field(u,b.offsets,t,mode)
                offset = base + (offset-base)*morph
            }
            let turbulent = t*(1.52+0.16*b.offsets.x)+b.phase
            offset.x += sinf(turbulent)*6
            offset.y += cosf(1.37*turbulent)*7
            let goal = Color(anchor.x,anchor.y,0) + offset
            let cell = bucket(b.p)
            var flock = Color.zero, avoid = Color.zero, neighbors: Float = 0
            // Sample a different adjacent sector each frame. The contiguous
            // hash grid bounds work even when every bird converges on a click.
            for c in [cell,cell+(i.isMultiple(of:2) ? 1 : -1),cell+(i.isMultiple(of:3) ? 58 : -58)] {
                var j = cells[c]
                var samples = 0
                while j>=0 && samples<12 {
                    let diff = b.p-birds[j].p
                    let d = simd_length_squared(diff)
                    if d>0 && d<900 {
                        flock += oldV[j]
                        neighbors += 1
                        if d<112 { avoid += diff*(1-d/112) }
                    }
                    samples += 1
                    j = next[j]
                }
            }
            let spring = 33+3*b.offsets.z
            var accel = (goal-b.p)*spring - b.v*9.4 + avoid*14
            if neighbors>0 { accel += (flock/neighbors-b.v)*2.1 }
            b.v += accel*h
            b.v *= min(1,1080/max(1,simd_length(b.v)))
            b.p += b.v*h
            birds[i] = b
            let depth = clamp(0.5+b.p.z/412)
            let size = (1.51+depth*1.95)*b.size
            let angle = atan2f(b.v.y,b.v.x)
            let flap = sinf(t*b.wingRate+b.phase)
            let alpha = min(1,0.64+depth*0.40)
            out.append(Sprite(.starling,Point(b.p.x,b.p.y),Point(repeating:size),inkColor,alpha,angle,flap,daylight))
        }
    }
}
