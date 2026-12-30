import Testing
import Foundation
@testable import ETACore

@Test func pkceMatchesRFC7636Example() {
    let pkce = EVESSO.PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
    #expect(pkce.challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
}

@Test func randomPKCEIsURLSafe() {
    let pkce = EVESSO.PKCE()
    #expect(pkce.verifier.count >= 43)
    #expect(!pkce.verifier.contains(where: { "+/=".contains($0) }))
}

@Test func characterIsReadFromAccessToken() throws {
    let payload = #"{"sub":"CHARACTER:EVE:2112625428","name":"Test Pilot","scp":["esi-location.read_location.v1"]}"#
    let token = "eyJhbGciOiJSUzI1NiJ9." + Data(payload.utf8).base64URLEncoded() + ".sig"
    let character = try EVESSO.character(fromAccessToken: token)
    #expect(character == EVECharacter(id: 2112625428, name: "Test Pilot"))
}

@Test func authorizeURLHasPKCEAndScopes() {
    let url = EVESSO.authorizeURL(clientID: "abc", challenge: "xyz", state: "s1").absoluteString
    #expect(url.hasPrefix("https://login.eveonline.com/v2/oauth/authorize?"))
    #expect(url.contains("code_challenge=xyz"))
    #expect(url.contains("code_challenge_method=S256"))
    #expect(url.contains("redirect_uri=http://localhost:51735/callback"))
    #expect(url.contains("esi-location.read_ship_type.v1"))
}

@Test func alignTimeFormula() {
    // Rifter: mass 1,067,000 kg, inertia 3.2 → ≈ 2.37 s
    #expect(abs(ShipStats.alignTime(mass: 1_067_000, inertia: 3.2) - 2.367) < 0.01)
}
