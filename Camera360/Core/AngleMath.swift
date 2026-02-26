import Foundation

enum AngleMath {
    static func normalizeYaw(_ yawDeg: Double) -> Double {
        var value = yawDeg.truncatingRemainder(dividingBy: 360)
        if value < 0 { value += 360 }
        return value
    }

    static func shortestYawDistanceDeg(from a: Double, to b: Double) -> Double {
        let aa = normalizeYaw(a)
        let bb = normalizeYaw(b)
        let delta = abs(aa - bb)
        return min(delta, 360 - delta)
    }

    static func signedShortestYawDeltaDeg(from current: Double, to target: Double) -> Double {
        let c = normalizeYaw(current)
        let t = normalizeYaw(target)
        var delta = t - c
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }
        return delta
    }

    static func angularDistanceDeg(yawA: Double, pitchA: Double, yawB: Double, pitchB: Double) -> Double {
        let yawDist = shortestYawDistanceDeg(from: yawA, to: yawB)
        let pitchDist = abs(pitchA - pitchB)
        return hypot(yawDist, pitchDist)
    }
}
