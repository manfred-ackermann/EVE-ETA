import Testing
import Foundation
@testable import ETACore

@Test func loopbackServerReceivesCallbackAndServesPage() async throws {
    let server = LoopbackCallbackServer()
    try await server.start(port: nil)   // any free port
    #expect(server.port > 0)

    async let callback = server.waitForCallback()
    let url = URL(string: "http://127.0.0.1:\(server.port)/callback?code=abc123&state=s1")!
    let (data, response) = try await URLSession.shared.data(from: url)

    #expect((response as? HTTPURLResponse)?.statusCode == 200)
    #expect(String(decoding: data, as: UTF8.self).contains("You're logged in"))
    let received = try await callback
    let items = URLComponents(url: received, resolvingAgainstBaseURL: false)?.queryItems ?? []
    #expect(items.first { $0.name == "code" }?.value == "abc123")
    #expect(items.first { $0.name == "state" }?.value == "s1")
}

@Test func loopbackServerStopCancelsWait() async throws {
    let server = LoopbackCallbackServer()
    try await server.start(port: nil)
    server.stop()
    await #expect(throws: CancellationError.self) { try await server.waitForCallback() }
}

@Test func callbackURLIsLocalhost() {
    #expect(EVESSO.callbackURL == "http://localhost:51735/callback")
}

@Test func loopbackServerAcceptsIPv6Localhost() async throws {
    let server = LoopbackCallbackServer()
    try await server.start(port: nil)
    async let callback = server.waitForCallback()
    let (_, response) = try await URLSession.shared.data(from: URL(string: "http://[::1]:\(server.port)/callback?code=x&state=y")!)
    #expect((response as? HTTPURLResponse)?.statusCode == 200)
    _ = try await callback
}
