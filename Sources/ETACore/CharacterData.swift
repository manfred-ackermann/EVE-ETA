import Foundation

/// Where a character is right now.
public struct CharacterLocation: Hashable, Sendable {
    public let solarSystemID: Int
    public let stationID: Int?
    public let structureID: Int?
}

/// The ship a character is currently in.
public struct CharacterShip: Hashable, Sendable {
    public let typeID: Int
    public let itemID: Int
    public let name: String
}

/// Base (unfitted, unskilled) hull stats derived from the ship type's dogma attributes.
public struct ShipStats: Hashable, Sendable {
    public let typeID: Int
    public let typeName: String
    /// AU/s
    public let warpSpeed: Double
    /// seconds
    public let alignTime: Double
    /// m/s
    public let maxVelocity: Double

    /// Align time = ln(2) × inertia modifier × mass / 10⁶.
    public static func alignTime(mass: Double, inertia: Double) -> Double {
        log(2) * inertia * mass / 1_000_000
    }
}

/// A station or structure, used as the starting point for the first warp.
public struct DockedLocation: Hashable, Sendable {
    public let name: String
    public let position: Vec3
}

/// Where the first warp in the origin system starts.
public enum StartPoint: Hashable, Sendable {
    /// Unknown position: approximate with the system's star.
    case star
    /// A known position, e.g. the station you're docked in.
    case position(Vec3)
    /// The gate you arrived on, coming from the given system.
    case gate(fromSystemID: Int)
}
