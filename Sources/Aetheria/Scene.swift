import Foundation
import simd

typealias Point = SIMD2<Float>
typealias Vec = SIMD4<Float>
typealias Color = SIMD3<Float>

func clamp(_ v: Float) -> Float { min(1, max(0, v)) }
func ease(_ a: Float, _ b: Float, _ v: Float) -> Float {
    let u = clamp((v - a) / (b - a))
    return u * u * (3 - 2 * u)
}
func fraction(_ x: Float) -> Float { x - floorf(x) }
func shore(_ x: Float) -> Float { 693 - 7 * ease(15, 608, x) - 25 * ease(608, 614, x) }

struct Seed {
    var state: UInt64 = 393227
    mutating func next() -> Float {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Float((state >> 41) & 0x7fffff) / 8388608
    }
    mutating func number(_ a: Float, _ b: Float) -> Float { a + (b-a)*next() }
}

struct Uniforms {
    var view = Vec(0,0,1536,1024)
    var clock = Vec.zero
    var pointer = Vec.zero
    var touch = Vec.zero
    var lamp = Vec.zero
    var sun = Vec.zero
}
enum Ink: Float { case spark, lantern, leaf, meteor, star, starling }
struct Sprite {
    let bounds, data, tint: Vec
    init(_ type: Ink, _ p: Point, _ size: Point, _ color: Color, _ opacity: Float, _ angle: Float = 0, _ seed: Float = 0, _ time: Float = 0) {
        bounds = Vec(p.x,p.y,size.x,size.y)
        data = Vec(angle,type.rawValue,seed,time)
        tint = Vec(color,opacity)
    }
}
struct Lantern {
    let from: Point
    let born, depth, seed, speed: Float
}
struct Spark {
    let from, velocity: Point
    let born, life, radius: Float
    let color: Color
    let isLeaf: Bool
}
struct Meteor {
    let from: Point
    let born, speed, angle, length, glow: Float
}

final class Scene {
    static let moon = Point(942,302)
    static let lamp = Point(555,628)
    static let gold = Color(1,0.50,0.077)
    static let vermilion = Color(1,0.085,0.018)
    var frame = Uniforms()
    var brushes: [Sprite] = []
    var reflectionCount = 0
    var flock = Flock()
    let swarm = Murmuration()
    var light = Light()
    var eclipse = false
    var interactions = true
    var guidePointer = false
    var time: Float = 0
    private var camera = Point.zero
    private var last = Point(-800,-800)
    private var pathLength: Float = 0
    private var moonGlow: Float = 0
    private var transit: Float = 0
    private var festivalAt: Float = -100
    private var windAt: Float = -100
    private var nextMeteor: Float = 2.8
    private var nextDrop: Float = 1.8
    private var nextLantern: Float = 2.2
    private var lastWish: Float = -10
    private var nextFlock: Float = 44
    private var lastCall: Float = -10
    private var drawing = false
    private var splash: (Point, Float)?
    private var lanterns: [Lantern] = []
    private var sparks: [Spark] = []
    private var meteors: [Meteor] = []
    private var random = Seed()
    private let seeds: [Vec]
    init() {
        var r = Seed()
        seeds = (0..<384).map { _ in Vec(r.next(),r.next(),r.next(),r.next()) }
        brushes.reserveCapacity(1300)
        flock.start(at: -3.6)
        for i in 0..<11 {
            let x = r.number(656,1480)
            lanterns.append(Lantern(from: Point(x,659), born: -r.number(1,20), depth: i == 3 ? 0.78 : r.number(0.05,0.55), seed: r.number(0,99), speed: r.number(14,24)))
        }
    }

    private func artPoint(_ normalized: Point) -> Point {
        let v = frame.view
        return Point(v.x,v.y) + normalized * Point(v.z,v.w)
    }
    func toggleMoon() {
        eclipse.toggle()
        for i in 0..<10 { shootingStar(delay: 0.16 + Float(i)*0.37 + random.next()*0.48) }
        burst(at: Self.moon, count: 92, radius: 145)
    }
    func festival() {
        festivalAt = time
        lanterns.removeAll { $0.born > time }
        for i in 0..<58 {
            let x = random.number(594,1512)
            let depth = i%12 == 0 ? random.number(0.78,1) : powf(random.next(),2)*0.75+0.03
            lanterns.append(Lantern(from: Point(x,random.number(646,660)), born: time+random.number(0,4.6), depth: depth, seed: random.number(4,99), speed: random.number(18,44)))
        }
        if lanterns.count>122 { lanterns.removeFirst(lanterns.count-122) }
        for i in 0..<6 { shootingStar(delay: Float(i)*0.74) }
        burst(at: Self.lamp, count: 80)
    }
    func callCranes() {
        if time-lastCall < 1 { return }
        lastCall = time
        windAt = time
        flock.start(at: time)
        nextFlock = time+43
        for _ in 0..<56 {
            let p = Point(random.number(90,618),random.number(150,427))
            sparks.append(Spark(from: p, velocity: Point(random.number(65,201),random.number(-80,16)), born: time+random.next()*0.9,life: random.number(2.7,5.3), radius: random.number(3,12),color: Self.vermilion,isLeaf: true))
        }
    }
    private func shootingStar(delay: Float) {
        meteors.append(Meteor(from: Point(random.number(700,1690),random.number(-85,118)),born: time+delay,speed: random.number(346,589),angle: random.number(2.54,2.81),length: random.number(80,163),glow: random.number(0.5,1)))
    }
    private func wish(at p: Point) {
        lastWish = time
        let depth = random.number(0.52,1.03)
        lanterns.append(Lantern(from: p,born: time,depth: depth,seed: random.number(0,99),speed: random.number(18,34)))
        if lanterns.count>122 { lanterns.removeFirst() }
        burst(at:p,count:21)
    }
    private func burst(at p: Point, count: Int, radius: Float = 0, water: Bool = false) {
        for _ in 0..<count {
            let theta = random.number(0,2 * .pi)
            let unit = Point(cosf(theta),sinf(theta))
            let start = p + unit*radius
            var velocity = unit*random.number(12,115) - Point(0,25)
            if water { velocity.y = -abs(velocity.y) }
            let color = water && !eclipse ? Color(0.32,0.86,1) : Self.gold
            sparks.append(Spark(from:start,velocity:velocity,born:time,life:random.number(0.56,1.9),radius:random.number(3,13),color:color,isLeaf:false))
        }
    }
    func press(_ location: Point) {
        guard interactions else { return }
        let p = artPoint(location)
        drawing = false
        if simd_distance(p,Self.moon)<151 {
            toggleMoon()
        } else if simd_distance(p,Self.lamp)<75 {
            festival()
        } else if p.y>shore(p.x) {
            splash = (p,4.6)
            burst(at:p,count:38,water:true)
        } else if (p.x<380 && p.y<618) || (p.x<737 && p.y>300 && p.y<511) {
            callCranes()
        } else {
            wish(at:p)
            swarm.nextShape()
            drawing = true
        }
    }
    func step(dt: Float, aspect: Float, cursor: Point?, held: Bool) {
        time += dt
        let cursor = interactions ? cursor : nil
        let a = min(1,aspect/1.5)
        let extent = Point(1536*a,1024*a*1.5/aspect)*0.979
        let pad = (Point(1536,1024)-extent)*0.5
        let goal = (cursor ?? Point(0.5,0.5)) - 0.5
        camera += (goal-camera) * (1-expf(-dt*3.3))
        let start = pad + camera*Point(24,16)
        frame.view = Vec(start.x,start.y,extent.x,extent.y)
        let p = cursor.map(artPoint) ?? Point(-800,-800)
        let speed = last.x<0 || p.x<0 ? 0 : simd_distance(p,last)
        let moved = min(1,speed / max(0.1,480*dt))
        let wake = speed>0.03 && speed<420 && p.y>shore(p.x) ? min(1.1,0.16+speed*0.08) : 0
        if !held { drawing = false }
        if held && drawing && time-lastWish>0.32 && p.x>0 && p.y<shore(p.x) { wish(at:p) }
        if speed>0.35 && speed<420 {
            pathLength += speed
            let count = min(30,Int(pathLength/5))
            pathLength -= Float(count*5)
            for i in 0..<count {
                let pt = p + (last-p)*(Float(i)/Float(count))
                let v = Point(random.number(-19,19),random.number(-29,10))
                let color = pt.y>shore(pt.x) && !eclipse ? Color(0.19,0.78,1) : Self.gold
                sparks.append(Spark(from:pt,velocity:v,born:time,life:random.number(0.28,1.1),radius:random.number(3,10),color:color,isLeaf:false))
            }
        }
        if time>nextDrop {
            nextDrop = time + random.number(2.2,5.2)
            if splash == nil { splash = (Point(random.number(38,1480),random.number(708,963)),0.79) }
        }
        if time>nextFlock { flock.start(at:time); nextFlock = time+random.number(41,72) }
        if time>nextMeteor { shootingStar(delay:0); nextMeteor = time+random.number(6,16) }
        if time>nextLantern {
            nextLantern = time+random.number(2.1,4.8)
            if lanterns.count<14 {
                lanterns.append(Lantern(from:Point(random.number(631,1485),657),born:time,depth:random.number(0.06,0.57),seed:random.number(0,99),speed:random.number(12,22)))
            }
        }
        transit = clamp(transit+(eclipse ? 1 : -1)*dt/3.5)
        let e = ease(0,1,transit)
        light.update(time:time)
        frame.sun = light.value * (1-ease(0,0.85,e))
        moonGlow += ((1-ease(115,245,simd_distance(p,Self.moon)))-moonGlow)*min(1,dt*5)
        let lamp = 0.23 + 0.075*sinf(4*time) + 0.08*cosf(7.18*time) + 0.66*(1-ease(18,130,simd_distance(p,Self.lamp)))
        let wind = 1-ease(0,3.5,time-windAt)
        let flash = 1-ease(0,9,time-festivalAt)
        frame.lamp = Vec(lamp,wind,moved,dt)
        frame.clock = Vec(time,e,moonGlow,flash)
        frame.pointer = Vec(p.x,p.y,last.x,last.y)
        frame.touch = Vec(wake,splash?.1 ?? 0,splash?.0.x ?? 0,splash?.0.y ?? 0)
        splash = nil
        last = p
        brushes.removeAll(keepingCapacity:true)
        lights()
        reflectionCount = brushes.count
        sky()
        swarm.update(dt:dt,pointer:p,eclipse:e,daylight:frame.sun.x+frame.sun.y,into:&brushes)
        foliage()
        transient()
        if guidePointer && p.x>0 {
            let glow = 0.83 + sinf(time*3)*0.14
            brushes.append(Sprite(.star,p,Point(13,20),Color(1,0.83,0.41),glow,0.18))
        }
        flock.update(time:time,eclipse:e)
    }
    private func lights() {
        lanterns.removeAll { (time-$0.born)*($0.speed+19*$0.depth) > $0.from.y+95 }
        for l in lanterns where time>=l.born {
            let age = time-l.born, z = l.depth, seed = l.seed
            let drift = sinf(seed + age*0.57)
            let x = (drift-sinf(seed))*(8+11*z) + age*(3+5*z)
            let p = l.from + Point(x,-age*(l.speed+19*z)) - camera*z*19
            let a = ease(0,0.84,age)
            let size = (1.55+16.3*z*z)*(0.54+0.46*a)
            let opacity = a*(0.7+0.3*z)*(1-0.98*frame.sun.x)
            brushes.append(Sprite(.lantern,p,Point(repeating:size*4.4),Self.gold,opacity,0.12*drift+0.048*sinf(seed+time*1.5),seed,time))
            if z>0.4 {
                for i in 0..<7 {
                    let phase = fraction(Float(i)*0.382+time*0.46+seed)
                    let v = Point(sinf(Float(i)*4.94+seed+phase*5)*size, size*(0.76+phase*4))
                    brushes.append(Sprite(.spark,p+v,Point(repeating:4.5*z),Self.gold,(1-phase)*opacity))
                }
            }
        }
        for s in seeds.prefix(94) {
            let base = Point(30+743*s.x,398+259*s.y)
            let angle = time*(0.26+0.46*s.w)+74*s.x
            var p = base + Point(30*sinf(angle),22*cosf(angle*1.37))
            let d = simd_distance(last,p)
            p += (p-last)*(1-ease(0,150,d))*0.55
            let alpha = powf(0.5+0.5*sinf(time*(1.37+s.x)+s.z*30),2)
            brushes.append(Sprite(.spark,p,Point(repeating:4+12*s.z),Self.gold,(0.13+alpha)*0.85*(1-frame.sun.x)))
        }
    }

    private func sky() {
        let e = frame.clock.y
        let darkness = 1-frame.sun.x-frame.sun.y
        let blue = Color(0.57,0.85,1)
        let starlight = blue + (Color(1,0.5,0.17)-blue)*e
        for s in seeds.suffix(219) {
            let p = Point(16+1503*s.x, 5+341*s.y*s.y)
            if simd_distance(p,Self.moon)<150 || (p.x<520 && p.y>88) { continue }
            let brightness = powf(0.5+0.5*cosf(s.z*67+time*(0.87+s.x*1.5)),3)
            let size = 2+8*s.w*s.w
            brushes.append(Sprite(.star,p,Point(size,size*1.16),starlight,(0.1+brightness*0.61)*s.w*darkness,0.13))
        }
        meteors.removeAll { time-$0.born>1.87 }
        for m in meteors where time>=m.born {
            let age = time-m.born
            let direction = Point(cosf(m.angle),sinf(m.angle))
            let head = m.from + direction*(age*m.speed)
            let alpha = ease(0,0.34,age)*(1-ease(0.64,1.84,age))*m.glow*(0.12+0.88*darkness)
            let length = m.length*(1.0+0.25*age)
            let w = head-direction*(0.89*length)
            brushes.append(Sprite(.meteor,w,Point(length,13),starlight,alpha,m.angle))
            brushes.append(Sprite(.star,head,Point(13,25),starlight,alpha*0.84,0.34))
            for j in 0..<20 {
                let s = seeds[j]
                let pos = head-direction*(s.y*length*1.6)+Point(0,(s.x-0.5)*13*s.y)
                brushes.append(Sprite(.spark,pos,Point(repeating:3.5),starlight,alpha*s.z*(1-s.y)))
            }
        }
        // A spiral of sparks hugs the lunar limb when the pointer approaches.
        if moonGlow>0.01 || e>0.45 {
            for s in seeds.prefix(120) {
                let phi = 6.2831853*s.x + time*(0.085+0.24*s.y)
                let k = fraction(s.z+time*0.19)
                let radial = Point(cosf(phi),sinf(phi))
                let pos = Self.moon + radial*(143+k*k*(37+s.w*46))
                let a = (moonGlow+e*0.58)*sinf(.pi*k)
                brushes.append(Sprite(.spark,pos,Point(repeating:3+5*s.w),Self.gold,a))
            }
        }
    }

    private func foliage() {
        for s in seeds.prefix(46) {
            let seed = s.x*88
            let z = s.w*s.w
            let period = 9+8*s.z
            let stage = fraction(s.y+time/period)
            let start = Point(41+581*s.x,190+222*s.x+51*s.z)
            let bottom = 737+266*s.w
            let phase = stage*11.7+seed
            let flutter = sinf(phase)*cosf(phase*0.43)
            let size = 3.7+11*z
            var p = Point(start.x+stage*(230+383*z)+62*sinf(phase),start.y+(bottom-start.y)*stage+19*flutter)
            p -= camera*(z*48+6)
            let delta = p-last
            let closeness = 1-ease(0,145,simd_length(delta))
            p += Point(-delta.y,delta.x)*closeness + delta*closeness*0.42
            let lit = 0.72+0.28*cosf(phase*1.5)
            let color = (Self.vermilion + Color(0.04,0.12,0.018)*s.z)*lit
            let angle = sinf(phase*0.71)*1.16+phase*0.31
            let scale = 0.18+0.82*abs(cosf(phase*1.24))
            let a = ease(0,0.06,stage)*(1-ease(0.88,1,stage))
            brushes.append(Sprite(.leaf,p,Point(size*scale,size),color,a,angle,seed,time))
        }
    }
    private func transient() {
        sparks.removeAll { time-$0.born > $0.life }
        if sparks.count>800 { sparks.removeFirst(sparks.count-800) }
        for s in sparks where s.born<=time {
            let age = time-s.born
            let k = age/s.life
            let a = (1-ease(0.14,1,k)) * (0.77+0.23*cosf(s.radius*age*2))
            if s.isLeaf {
                let delta = s.velocity*age + Point(36*sinf(age*2.4),32*age*age)
                let w = s.radius*(0.17+0.83*abs(sinf(s.radius+age*3)))
                brushes.append(Sprite(.leaf,s.from+delta,Point(w,s.radius),s.color,a,age*2+s.radius))
            } else {
                let delta = s.velocity*(1-expf(-age*2.3))*0.54 + Point(3*sinf(age*8),12*age*age)
                brushes.append(Sprite(.spark,s.from+delta,Point(repeating:s.radius),s.color,a))
            }
        }
    }
}
