import Foundation
import CryptoKit

public struct EVECharacter: Codable, Hashable, Sendable {
    public let id: Int
    public let name: String

    public init(id: Int, name: String) {
        self.id = id
        self.name = name
    }

    public var portraitURL: URL {
        URL(string: "https://images.evetech.net/characters/\(id)/portrait?size=128")!
    }
}

/// EVE Online SSO (OAuth 2.0 authorization code flow with PKCE, for native apps).
/// No client secret is involved — just the public client ID of an application
/// registered at https://developers.eveonline.com.
public enum EVESSO {
    /// Client ID of the "EVE ETA" application on developers.eveonline.com.
    /// Public by design: native apps use PKCE, so no client secret is shipped.
    public static let clientID = "3dd0957c4d11433ea4a602549ba6641e"
    /// Must match the callback URL registered for the application. Served by
    /// `LoopbackCallbackServer` while a login is in progress.
    public static let callbackURL = "http://localhost:\(LoopbackCallbackServer.defaultPort)\(LoopbackCallbackServer.callbackPath)"
    public static let scopes = [
        "esi-location.read_location.v1",
        "esi-location.read_ship_type.v1",
        "esi-universe.read_structures.v1",
        "esi-ui.write_waypoint.v1",
    ]

    private static let authorizeEndpoint = "https://login.eveonline.com/v2/oauth/authorize"
    private static let tokenEndpoint = URL(string: "https://login.eveonline.com/v2/oauth/token")!

    public struct PKCE: Sendable {
        public let verifier: String
        public let challenge: String

        public init() {
            var bytes = [UInt8](repeating: 0, count: 32)
            _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
            self.init(verifier: Data(bytes).base64URLEncoded())
        }

        public init(verifier: String) {
            self.verifier = verifier
            self.challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncoded()
        }
    }

    public struct Tokens: Codable, Sendable {
        public let accessToken: String
        public let refreshToken: String
        public let expiresAt: Date
    }

    public static func authorizeURL(clientID: String = clientID, challenge: String, state: String) -> URL {
        var comps = URLComponents(string: authorizeEndpoint)!
        comps.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: callbackURL),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "scope", value: scopes.joined(separator: " ")),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
        ]
        return comps.url!
    }

    public static func exchange(code: String, verifier: String, clientID: String = clientID) async throws -> Tokens {
        try await tokenRequest([
            "grant_type": "authorization_code",
            "code": code,
            "client_id": clientID,
            "code_verifier": verifier,
        ])
    }

    public static func refresh(_ refreshToken: String, clientID: String = clientID) async throws -> Tokens {
        try await tokenRequest([
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": clientID,
        ])
    }

    /// Reads the character from the access token (a JWT whose `sub` is "CHARACTER:EVE:<id>").
    /// The token comes straight from the SSO over TLS, so the signature isn't re-verified here.
    public static func character(fromAccessToken token: String) throws -> EVECharacter {
        let parts = token.split(separator: ".")
        guard parts.count == 3, let payload = Data(base64URLEncoded: String(parts[1])) else {
            throw ESIError("The login token couldn't be read.")
        }
        struct Claims: Decodable {
            let sub: String
            let name: String
        }
        let claims = try JSONDecoder().decode(Claims.self, from: payload)
        guard let id = claims.sub.split(separator: ":").last.flatMap({ Int($0) }) else {
            throw ESIError("The login token has no character ID.")
        }
        return EVECharacter(id: id, name: claims.name)
    }

    private static func tokenRequest(_ fields: [String: String]) async throws -> Tokens {
        var request = URLRequest(url: tokenEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("login.eveonline.com", forHTTPHeaderField: "Host")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        request.httpBody = fields
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            struct Failure: Decodable {
                let error: String?
                let error_description: String?
            }
            let failure = try? JSONDecoder().decode(Failure.self, from: data)
            throw ESIError("EVE login failed: \(failure?.error_description ?? failure?.error ?? "HTTP \(status)")")
        }

        struct Response: Decodable {
            let access_token: String
            let refresh_token: String
            let expires_in: Double
        }
        let r = try JSONDecoder().decode(Response.self, from: data)
        return Tokens(accessToken: r.access_token, refreshToken: r.refresh_token,
                      expiresAt: Date().addingTimeInterval(r.expires_in))
    }
}

extension Data {
    func base64URLEncoded() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    init?(base64URLEncoded string: String) {
        var s = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        s += String(repeating: "=", count: (4 - s.count % 4) % 4)
        self.init(base64Encoded: s)
    }
}
