import Foundation

public struct TravelSettings: Hashable, Sendable {
    /// Ship warp speed, AU/s.
    public var warpSpeed: Double
    /// Seconds to align before each warp.
    public var alignTime: Double
    /// Average seconds from landing on a gate until you're in the next system and ready
    /// to align again (approach, jump, session change, load grid).
    public var gateTime: Double
    /// Ship max subwarp velocity, m/s.
    public var subwarpSpeed: Double
    /// Count an align + warp from the star to the first gate in the origin system.
    public var includeOriginWarp: Bool
    /// Count an align + warp from the arrival gate to the star in the destination system.
    public var includeDestinationWarp: Bool

    public init(warpSpeed: Double, alignTime: Double, gateTime: Double, subwarpSpeed: Double = 200,
                includeOriginWarp: Bool = true, includeDestinationWarp: Bool = false) {
        self.warpSpeed = warpSpeed
        self.alignTime = alignTime
        self.gateTime = gateTime
        self.subwarpSpeed = subwarpSpeed
        self.includeOriginWarp = includeOriginWarp
        self.includeDestinationWarp = includeDestinationWarp
    }
}

public struct LegTiming: Identifiable, Hashable, Sendable {
    public var id: Int { hop.id }
    public let hop: SystemHop
    /// Metres warped in this system, nil if no warp counted.
    public let warpDistance: Double?
    public let align: Double
    public let warp: Double
    public let gate: Double
    public var total: Double { align + warp + gate }
    /// Seconds from departure until the end of this leg.
    public let cumulative: Double
}

public struct TripEstimate: Hashable, Sendable {
    public let legs: [LegTiming]
    public var jumps: Int { legs.filter { $0.gate > 0 }.count }
    public var total: Double { legs.last?.cumulative ?? 0 }
    public var totalAlign: Double { legs.reduce(0) { $0 + $1.align } }
    public var totalWarp: Double { legs.reduce(0) { $0 + $1.warp } }
    public var totalGate: Double { legs.reduce(0) { $0 + $1.gate } }
    public var totalDistance: Double { legs.reduce(0) { $0 + ($1.warpDistance ?? 0) } }
}

public enum ETACalculator {
    public static func estimate(hops: [SystemHop], settings: TravelSettings) -> TripEstimate {
        var cumulative = 0.0
        var legs: [LegTiming] = []

        for hop in hops {
            var distance: Double?
            switch hop.role {
            case .single: distance = nil
            case .origin: distance = settings.includeOriginWarp ? hop.warpDistance : nil
            case .transit: distance = hop.warpDistance
            case .destination: distance = settings.includeDestinationWarp ? hop.warpDistance : nil
            }

            // Below the game's minimum warp distance you'd just approach, so no warp is counted.
            if let d = distance, d < WarpMath.minimumWarpDistance { distance = nil }

            let align = distance != nil ? settings.alignTime : 0
            let warp = distance.map {
                WarpMath.warpTime(distance: $0, warpSpeedAU: settings.warpSpeed, subwarpSpeed: settings.subwarpSpeed)
            } ?? 0
            let leavesThroughGate = hop.role == .origin || hop.role == .transit
            let gate = leavesThroughGate ? settings.gateTime : 0

            cumulative += align + warp + gate
            legs.append(LegTiming(hop: hop, warpDistance: distance, align: align, warp: warp,
                                  gate: gate, cumulative: cumulative))
        }
        return TripEstimate(legs: legs)
    }
}

public enum DurationFormatter {
    /// "1h 04m 09s", "6m 12s", "42s".
    public static func string(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 { return String(format: "%dh %02dm %02ds", h, m, sec) }
        if m > 0 { return String(format: "%dm %02ds", m, sec) }
        return "\(sec)s"
    }
}

public enum DistanceFormatter {
    /// "42.1 AU", or "35,191 km" for short in-system hops.
    public static func string(_ metres: Double) -> String {
        let au = metres / WarpMath.au
        if au >= 0.1 { return String(format: "%.1f AU", au) }
        return "\((metres / 1000).rounded().formatted(.number.precision(.fractionLength(0)))) km"
    }
}
