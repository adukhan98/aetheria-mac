import Foundation

enum Lighting: Int, CaseIterable {
    case local, cycle, morning, golden, evening
    var title: String { ["Local Time","Day in 36 Seconds","Daylight","Golden Hour","Moonlight"][rawValue] }
}

struct Light {
    var mode: Lighting = .local
    var explicitMix: Vec?
    private var changed: Float = 0
    private var sampled: Float = -60
    private var local = Vec.zero
    private var origin = Vec.zero
    private(set) var value = Vec.zero
    static let day = Vec(1,0,0,0)
    static let dusk = Vec(0,1,0,0)
    static let night = Vec.zero

    // Artistic schedule with seasonal twilight and the local DST shift.
    // No coordinates, location permission, or network services are needed.
    static func localLight(_ date: Date) -> Vec {
        var cal = Calendar(identifier:.gregorian)
        cal.timeZone = .autoupdatingCurrent
        let parts = cal.dateComponents([.hour,.minute,.second],from:date)
        let hour = Float(parts.hour ?? 0) + Float(parts.minute ?? 0)/60 + Float(parts.second ?? 0)/3600
        let dayOfYear = Float(cal.ordinality(of:.day,in:.year,for:date) ?? 172)
        let dst = Float(cal.timeZone.daylightSavingTimeOffset(for:date)/3600)
        let summer = cosf((dayOfYear-172)*2*Float.pi/365.25)
        let dawn = 6.2 - 1.52*summer + dst
        let dusk = 18.32 + 1.55*summer + dst
        let day = ease(dawn,dawn+1.8,hour)*(1-ease(dusk-1.85,dusk,hour))
        let lit = ease(dawn-0.91,dawn,hour)*(1-ease(dusk,dusk+1.02,hour))
        return Vec(day,max(0,lit-day),hour<12 ? lit-day : 0,0)
    }
    mutating func set(_ next:Lighting,at time:Float) {
        origin = value
        changed = time
        mode = next
    }
    mutating func update(time:Float) {
        if let forced = explicitMix { value = forced; return }
        if time-sampled>=12 { local = Self.localLight(Date()); sampled = time }
        var goal = local
        switch mode {
        case .local: break
        case .cycle:
            let t = (time-changed).truncatingRemainder(dividingBy:36)
            let day = ease(6,11,t)*(1-ease(18,23,t))
            let lit = ease(1,5,t)*(1-ease(25,30,t))
            goal = Vec(day,lit-day,t<12 ? lit-day : 0,0)
        case .morning: goal = Self.day
        case .golden: goal = Self.dusk
        case .evening: goal = Self.night
        }
        value = origin + (goal-origin)*(changed==0 ? 1 : ease(0,1.6,time-changed))
    }
}
