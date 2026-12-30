import Foundation

/// A k-space solar system that can be picked as origin or destination.
public struct SolarSystem: Codable, Hashable, Identifiable, Sendable {
    public let id: Int
    public let name: String

    public init(id: Int, name: String) {
        self.id = id
        self.name = name
    }
}

public struct Vec3: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public func distance(to other: Vec3) -> Double {
        let dx = x - other.x, dy = y - other.y, dz = z - other.z
        return (dx * dx + dy * dy + dz * dz).squareRoot()
    }

    /// Distance from the system origin, which is where the star sits.
    public var magnitude: Double { distance(to: Vec3(x: 0, y: 0, z: 0)) }
}

/// Route preference, mirrors the in-game autopilot setting.
public enum RouteFlag: String, CaseIterable, Identifiable, Sendable {
    case shortest, secure, insecure

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .shortest: return "Shortest"
        case .secure: return "Prefer safer"
        case .insecure: return "Prefer less secure"
        }
    }
}

/// One system along the route, with the static geometry needed for timing.
public struct SystemHop: Identifiable, Hashable, Sendable {
    public enum Role: Hashable, Sendable {
        /// The only system (origin == destination).
        case single
        /// First system: you start in space and warp to the departure gate.
        case origin
        /// Pass-through system: land on the arrival gate, warp to the departure gate.
        case transit
        /// Last system: you arrive on a gate and optionally warp onward.
        case destination
    }

    public var id: Int { index }
    public let index: Int
    public let systemID: Int
    public let name: String
    public let security: Double
    public let role: Role
    /// Origin: star → departure gate. Transit: arrival gate → departure gate.
    /// Destination: arrival gate → star. Single: nil. Metres.
    public let warpDistance: Double?

    public init(index: Int, systemID: Int, name: String, security: Double, role: Role, warpDistance: Double?) {
        self.index = index
        self.systemID = systemID
        self.name = name
        self.security = security
        self.role = role
        self.warpDistance = warpDistance
    }

    /// Security status rounded the way the game displays it.
    public var displaySecurity: Double {
        if security > 0 && security < 0.05 { return 0.1 }
        return (security * 10).rounded() / 10
    }
}
