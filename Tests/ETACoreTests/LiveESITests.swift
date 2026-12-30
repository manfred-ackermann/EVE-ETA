import Testing
import Foundation
@testable import ETACore

/// Hits the real ESI API. Run with: EVEETA_LIVE=1 swift test --filter liveESI
@Test func liveESIJitaToAmarr() async throws {
    guard ProcessInfo.processInfo.environment["EVEETA_LIVE"] != nil else { return }
    do {
        let client = ESIClient()
        let systems = try await client.allSystems()
        #expect(systems.count > 5000)
        let jita = try #require(systems.first { $0.name == "Jita" })
        let amarr = try #require(systems.first { $0.name == "Amarr" })

        let route = try await client.route(from: jita.id, to: amarr.id, flag: .shortest)
        let hops = try await client.hops(for: route)
        #expect(hops.first?.role == .origin)
        #expect(hops.last?.role == .destination)

        let estimate = ETACalculator.estimate(hops: hops, settings: TravelSettings(warpSpeed: 3, alignTime: 6, gateTime: 15))
        print("Jita → Amarr: \(estimate.jumps) jumps, \(String(format: "%.0f", estimate.totalDistance / WarpMath.au)) AU, ETA \(DurationFormatter.string(estimate.total))")
        for leg in estimate.legs.prefix(4) {
            print("  \(leg.hop.name) \(leg.hop.displaySecurity): \(String(format: "%.1f", (leg.warpDistance ?? 0) / WarpMath.au)) AU, warp \(DurationFormatter.string(leg.warp))")
        }
    }
}

@Test func liveShipStatsAndDockedStart() async throws {
    guard ProcessInfo.processInfo.environment["EVEETA_LIVE"] != nil else { return }
    let client = ESIClient()
    let rifter = try await client.shipStats(typeID: 587)
    #expect(rifter.typeName == "Rifter")
    #expect(rifter.warpSpeed == 5)
    print("Rifter: \(rifter.warpSpeed) AU/s, \(String(format: "%.2f", rifter.alignTime)) s align, \(rifter.maxVelocity) m/s")

    let station = try await client.station(60003760)   // Jita 4-4
    let route = try await client.route(from: 30000142, to: 30002187, flag: .shortest)
    let fromStar = try await client.hops(for: route)
    let fromStation = try await client.hops(for: route, start: .position(station.position))
    let fromGate = try await client.hops(for: Array(route.dropFirst()), start: .gate(fromSystemID: route[0]))
    print("Origin warp — star: \(DistanceFormatter.string(fromStar[0].warpDistance!)), \(station.name): \(DistanceFormatter.string(fromStation[0].warpDistance!))")
    print("After jumping into \(fromGate[0].name): \(DistanceFormatter.string(fromGate[0].warpDistance!)) (transit value \(DistanceFormatter.string(fromStar[1].warpDistance!)))")
    #expect(abs(fromGate[0].warpDistance! - fromStar[1].warpDistance!) < 1)
}
