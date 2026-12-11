import Foundation

// This choreography is shared by the in-app showcase and the social clip.
struct Showcase {
    static let duration = 32
    var elapsed: Float = -0.00001
    private var savedMode: Formation = .wild
    private var savedVisible = true
    private var savedInteraction = true
    private var savedEclipse = false
    var isFinished: Bool { elapsed >= Float(Self.duration) }
    mutating func drive(_ scene:Scene, dt:Float) -> Point? {
        let prev = elapsed
        elapsed += dt
        let t = elapsed
        func crossed(_ v:Float) -> Bool { prev < v && t >= v }
        if crossed(0) {
            savedMode = scene.swarm.mode
            savedVisible = scene.swarm.enabled
            savedInteraction = scene.interactions
            savedEclipse = scene.eclipse
            scene.swarm.choose(.wild)
            scene.interactions = true
            scene.eclipse = false
        }
        let day = ease(4.3,7,t)*(1-ease(9.5,12,t))
        let sunset = (1-day)*(1-ease(12.2,15.3,t)+ease(29,32,t))
        scene.light.explicitMix = Vec(day,sunset,0,0)
        if crossed(2.1) { scene.press(Point(0.777,0.29)) }
        if crossed(7.4) { scene.press(Point(0.79,0.26)) }
        if crossed(11.7) { scene.press(Point(0.56,0.82)) }
        if crossed(13.2) { scene.press(Point(0.36,0.61)) }
        if crossed(17.2) || crossed(23.2) { scene.press(Point(0.615,0.30)) }
        if crossed(20.1) { scene.press(Point(0.28,0.33)) }
        if crossed(25.6) { scene.press(Point(0.79,0.315)) }
        switch t {
        case 0..<2.1:
            let k = ease(0,2.1,t)
            return Point(0.45+0.327*k,0.24+0.115*sinf(k*5))
        case 2.1..<5.5:
            let k = ease(2.1,5.5,t)
            return Point(0.777-0.164*k,0.29+0.023*sinf(6*k))
        case 5.5..<9.9:
            let k = ease(5.5,9.9,t)
            return Point(0.613+0.18*sinf(3.14*k),0.29-0.075*sinf(6.28*k))
        case 9.9..<13.2:
            let k = ease(9.9,13.2,t)
            return Point(0.613+0.34*sinf(4.6*k)+0.085*k,0.29+0.51*ease(0.04,0.44,k)-0.19*ease(0.72,1,k))
        case 13.2..<17.2:
            let k = ease(13.2,17.2,t)
            return Point(0.36+0.255*k+0.186*sinf(3.14*k),0.61-0.31*k-0.14*sinf(3.14*k))
        case 17.2..<20.1:
            let k = ease(17.2,20.1,t)
            return Point(0.615-0.335*k,0.30-0.16*sinf(k*3.14))
        case 22.3..<25.6:
            let k = ease(22.3,25.6,t)
            return Point(0.45+0.34*k,0.33+0.16*sinf(k*6.28))
        case 25.6..<29.5:
            let k = ease(25.6,29.5,t)
            return Point(0.79-0.18*k,0.315+0.085*sinf(k*6.28))
        default: return nil
        }
    }
    func restore(_ scene:Scene) {
        scene.swarm.choose(savedMode)
        scene.swarm.enabled = savedVisible
        scene.interactions = savedInteraction
        scene.eclipse = savedEclipse
        scene.light.explicitMix = nil
    }
}
