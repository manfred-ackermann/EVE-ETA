import Testing
@testable import ETACore

@Test func longWarpHasAllThreePhases() {
    // 3 AU/s, 10 AU: accel ≈ 8.6s, cruise 2s, decel ≈ 22.2s (100 m/s dropout).
    let t = WarpMath.warpTime(distance: 10 * WarpMath.au, warpSpeedAU: 3, subwarpSpeed: 220)
    #expect(abs(t - 32.8) < 0.3)
}

@Test func fasterShipsWarpFaster() {
    let d = 25 * WarpMath.au
    let slow = WarpMath.warpTime(distance: d, warpSpeedAU: 2, subwarpSpeed: 200)
    let fast = WarpMath.warpTime(distance: d, warpSpeedAU: 8, subwarpSpeed: 200)
    #expect(fast < slow)
}

@Test func warpTimeIsContinuousAtCruiseThreshold() {
    // k = 3 → j = 1 → minimum cruise distance = 1 AU + 3 AU.
    let threshold = 4 * WarpMath.au
    let below = WarpMath.warpTime(distance: threshold - 1, warpSpeedAU: 3)
    let above = WarpMath.warpTime(distance: threshold + 1, warpSpeedAU: 3)
    #expect(abs(above - below) < 0.01)
}

@Test func zeroDistanceIsFree() {
    #expect(WarpMath.warpTime(distance: 0, warpSpeedAU: 3) == 0)
}

@Test func estimateSumsLegs() {
    let hops = [
        SystemHop(index: 0, systemID: 1, name: "A", security: 1, role: .origin, warpDistance: 5 * WarpMath.au),
        SystemHop(index: 1, systemID: 2, name: "B", security: 0.5, role: .transit, warpDistance: 10 * WarpMath.au),
        SystemHop(index: 2, systemID: 3, name: "C", security: 0.3, role: .destination, warpDistance: 3 * WarpMath.au),
    ]
    let s = TravelSettings(warpSpeed: 3, alignTime: 6, gateTime: 15, subwarpSpeed: 220,
                           includeOriginWarp: false, includeDestinationWarp: false)
    let e = ETACalculator.estimate(hops: hops, settings: s)
    let warpB = WarpMath.warpTime(distance: 10 * WarpMath.au, warpSpeedAU: 3, subwarpSpeed: 220)

    #expect(e.jumps == 2)
    #expect(e.totalAlign == 6)
    #expect(abs(e.total - (15 + 6 + warpB + 15)) < 1e-9)

    var withEnds = s
    withEnds.includeOriginWarp = true
    withEnds.includeDestinationWarp = true
    #expect(ETACalculator.estimate(hops: hops, settings: withEnds).totalAlign == 18)
}

@Test func securityDisplayRounding() {
    let hop = { (s: Double) in SystemHop(index: 0, systemID: 0, name: "", security: s, role: .single, warpDistance: nil) }
    #expect(hop(0.01).displaySecurity == 0.1)
    #expect(hop(0.449).displaySecurity == 0.4)
    #expect(hop(0.9459).displaySecurity == 0.9)
    #expect(hop(-0.2).displaySecurity == -0.2)
}

@Test func shortHopsAreNotWarped() {
    let hops = [
        SystemHop(index: 0, systemID: 1, name: "A", security: 1, role: .origin, warpDistance: 1 * WarpMath.au),
        SystemHop(index: 1, systemID: 2, name: "B", security: 1, role: .transit, warpDistance: 100_000),
        SystemHop(index: 2, systemID: 3, name: "C", security: 1, role: .destination, warpDistance: nil),
    ]
    let e = ETACalculator.estimate(hops: hops, settings: TravelSettings(warpSpeed: 3, alignTime: 6, gateTime: 15))
    #expect(e.legs[1].warp == 0 && e.legs[1].align == 0 && e.legs[1].gate == 15)
}

@Test func distanceFormatting() {
    #expect(DistanceFormatter.string(42.12 * WarpMath.au) == "42.1 AU")
    #expect(DistanceFormatter.string(35_191_000).hasSuffix(" km"))
}
