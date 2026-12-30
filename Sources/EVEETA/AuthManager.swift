import AppKit
import Foundation
import Observation
import ETACore

/// Handles EVE SSO login, keeps the refresh token in the Keychain and hands out
/// fresh access tokens.
///
/// Login opens in the default browser; EVE then redirects to `http://localhost:51735/callback`,
/// which a short-lived local server (`LoopbackCallbackServer`) receives.
@MainActor
@Observable
final class AuthManager {
    private(set) var character: EVECharacter?
    private(set) var isSigningIn = false
    var errorMessage: String?

    private var accessToken: String?
    private var expiresAt = Date.distantPast
    private var refreshToken: String?
    private var callbackServer: LoopbackCallbackServer?

    private struct StoredLogin: Codable {
        let character: EVECharacter
        let refreshToken: String
    }
    private static let keychainAccount = "login"


    init() {
        if let data = Keychain.load(account: Self.keychainAccount),
           let stored = try? JSONDecoder().decode(StoredLogin.self, from: data) {
            character = stored.character
            refreshToken = stored.refreshToken
        }
    }

    func signIn() async {
        guard !isSigningIn else { return }
        isSigningIn = true
        errorMessage = nil
        defer { isSigningIn = false }

        let pkce = EVESSO.PKCE()
        let state = UUID().uuidString
        let url = EVESSO.authorizeURL(challenge: pkce.challenge, state: state)

        do {
            let callback = try await presentLogin(url: url)
            let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
            guard items.first(where: { $0.name == "state" })?.value == state else {
                throw ESIError("Login response didn't match the request. Please try again.")
            }
            guard let code = items.first(where: { $0.name == "code" })?.value else {
                let reason = items.first(where: { $0.name == "error_description" || $0.name == "error" })?.value
                throw ESIError("Login was not completed\(reason.map { ": \($0)" } ?? ".")")
            }
            let tokens = try await EVESSO.exchange(code: code, verifier: pkce.verifier)
            try store(tokens)
        } catch is CancellationError {
            // User cancelled.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() {
        Keychain.delete(account: Self.keychainAccount)
        character = nil
        accessToken = nil
        refreshToken = nil
        expiresAt = .distantPast
    }

    /// A non-expired access token, refreshing it if needed.
    func validAccessToken() async throws -> String {
        if let accessToken, expiresAt.timeIntervalSinceNow > 60 { return accessToken }
        guard let refreshToken else { throw ESIError("Not logged in.") }
        do {
            let tokens = try await EVESSO.refresh(refreshToken)
            try store(tokens)
            return tokens.accessToken
        } catch is ESIError {
            // The SSO rejected the refresh token (network errors are URLErrors and pass through).
            signOut()
            throw ESIError("Your EVE login expired. Please log in again.")
        }
    }

    private func store(_ tokens: EVESSO.Tokens) throws {
        let character = try EVESSO.character(fromAccessToken: tokens.accessToken)
        self.character = character
        accessToken = tokens.accessToken
        refreshToken = tokens.refreshToken   // refresh tokens rotate
        expiresAt = tokens.expiresAt
        if let data = try? JSONEncoder().encode(StoredLogin(character: character, refreshToken: tokens.refreshToken)) {
            Keychain.save(data, account: Self.keychainAccount)
        }
    }

    private func presentLogin(url: URL) async throws -> URL {
        let server = LoopbackCallbackServer()
        callbackServer = server
        defer {
            server.stop()
            if callbackServer === server { callbackServer = nil }
        }
        try await server.start()
        guard NSWorkspace.shared.open(url) else { throw ESIError("Couldn't open your web browser.") }
        let callback = try await server.waitForCallback()
        NSApp.activate(ignoringOtherApps: true)
        return callback
    }

    /// Abandons a login that's waiting for the browser.
    func cancelSignIn() {
        callbackServer?.stop()
    }
}
