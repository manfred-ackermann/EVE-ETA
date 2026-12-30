import Foundation

/// Typical base values per hull class — tweak to match your actual fit and skills.
struct ShipPreset: Identifiable, Hashable {
    let name: String
    let warpSpeed: Double
    let alignTime: Double
    let subwarpSpeed: Double
    var id: String { name }

    static let all: [ShipPreset] = [
        ShipPreset(name: "Shuttle", warpSpeed: 8.0, alignTime: 2.0, subwarpSpeed: 600),
        ShipPreset(name: "Interceptor", warpSpeed: 8.0, alignTime: 2.0, subwarpSpeed: 450),
        ShipPreset(name: "Frigate", warpSpeed: 5.0, alignTime: 3.0, subwarpSpeed: 350),
        ShipPreset(name: "Destroyer", warpSpeed: 4.5, alignTime: 4.0, subwarpSpeed: 280),
        ShipPreset(name: "Cruiser", warpSpeed: 3.0, alignTime: 6.0, subwarpSpeed: 220),
        ShipPreset(name: "Battlecruiser", warpSpeed: 2.7, alignTime: 9.0, subwarpSpeed: 160),
        ShipPreset(name: "Battleship", warpSpeed: 2.0, alignTime: 12.0, subwarpSpeed: 110),
        ShipPreset(name: "Industrial", warpSpeed: 4.5, alignTime: 8.0, subwarpSpeed: 160),
        ShipPreset(name: "Blockade Runner", warpSpeed: 8.0, alignTime: 4.0, subwarpSpeed: 200),
        ShipPreset(name: "Freighter", warpSpeed: 1.37, alignTime: 40.0, subwarpSpeed: 70),
        ShipPreset(name: "Jump Freighter", warpSpeed: 1.5, alignTime: 35.0, subwarpSpeed: 70),
    ]
}
