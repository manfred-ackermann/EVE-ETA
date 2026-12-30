import Foundation

/// EVE Online warp-time model.
///
/// Warp has three phases:
///  * acceleration — speed grows exponentially at rate `k` (the warp speed in AU/s),
///    covering exactly 1 AU before reaching max warp speed,
///  * cruise at `k` AU/s,
///  * deceleration — speed decays exponentially at rate `j = min(k / 3, 2)` until it
///    drops below the ship's dropout speed (`min(subwarp / 2, 100)` m/s).
///
/// Warps too short to reach max speed peak at a lower speed instead.
public enum WarpMath {
    /// One astronomical unit in metres, as used by the game.
    public static let au: Double = 149_597_870_700

    /// The game refuses warps shorter than 150 km.
    public static let minimumWarpDistance: Double = 150_000

    /// Seconds spent in warp for a given distance.
    /// - Parameters:
    ///   - distance: metres
    ///   - warpSpeedAU: ship warp speed in AU/s
    ///   - subwarpSpeed: ship max velocity in m/s (affects the drop-out point only)
    public static func warpTime(distance: Double, warpSpeedAU: Double, subwarpSpeed: Double = 200) -> Double {
        guard distance > 0, warpSpeedAU > 0 else { return 0 }

        let k = warpSpeedAU
        let j = min(k / 3, 2)
        let maxSpeed = k * au                       // m/s
        let dropout = max(1, min(subwarpSpeed / 2, 100))

        let accelDistance = maxSpeed / k            // == 1 AU
        let decelDistance = maxSpeed / j
        let minimumCruiseDistance = accelDistance + decelDistance

        if distance >= minimumCruiseDistance {
            let accelTime = log(maxSpeed / k) / k
            let decelTime = log(maxSpeed / dropout) / j
            let cruiseTime = (distance - minimumCruiseDistance) / maxSpeed
            return accelTime + cruiseTime + decelTime
        } else {
            let peakSpeed = distance * k * j / (k + j)
            let accelTime = log(max(peakSpeed / k, 1)) / k
            let decelTime = log(max(peakSpeed / dropout, 1)) / j
            return accelTime + decelTime
        }
    }
}
