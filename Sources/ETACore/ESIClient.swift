import Foundation

public struct ESIError: LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

struct ESISystem: Codable, Sendable {
    let systemId: Int
    let name: String
    let securityStatus: Double
    let stargates: [Int]?
}

struct ESIStargate: Codable, Sendable {
    struct Destination: Codable, Sendable {
        let stargateId: Int
        let systemId: Int
    }
    let stargateId: Int
    let systemId: Int
    let name: String
    let position: Vec3
    let destination: Destination
}

private struct UniverseCache: Codable {
    var systems: [Int: ESISystem] = [:]
    var gates: [Int: ESIStargate] = [:]
}

/// Talks to EVE's public ESI API. Universe data (systems, stargates) is static, so it's
/// cached on disk in ~/Library/Application Support/EVE-ETA.
public actor ESIClient {
    private let base = "https://esi.evetech.net/latest/"
    private let session: URLSession
    private let cacheURL: URL
    private let systemListURL: URL
    private var cache = UniverseCache()
    private var cacheLoaded = false

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        return e
    }()

    public init() {
        let config = URLSessionConfiguration.default
        config.httpAdditionalHeaders = ["User-Agent": "EVE-ETA macOS app", "Accept": "application/json"]
        config.httpMaximumConnectionsPerHost = 16
        session = URLSession(configuration: config)

        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("EVE-ETA", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        cacheURL = dir.appendingPathComponent("universe-cache.json")
        systemListURL = dir.appendingPathComponent("systems.json")
    }

    // MARK: - Public API

    /// All k-space systems (wormhole and abyssal space excluded), sorted by name.
    public func allSystems() async throws -> [SolarSystem] {
        if let data = try? Data(contentsOf: systemListURL),
           let list = try? JSONDecoder().decode([SolarSystem].self, from: data), !list.isEmpty {
            return list
        }

        let ids: [Int] = try await get("universe/systems/")
        let kspace = ids.filter { $0 < 31_000_000 }
        let chunks = stride(from: 0, to: kspace.count, by: 1000).map {
            Array(kspace[$0..<min($0 + 1000, kspace.count)])
        }

        var result: [SolarSystem] = []
        try await withThrowingTaskGroup(of: [SolarSystem].self) { group in
            for chunk in chunks {
                group.addTask { try await self.names(for: chunk) }
            }
            for try await part in group { result += part }
        }
        result.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        if let data = try? JSONEncoder().encode(result) {
            try? data.write(to: systemListURL, options: .atomic)
        }
        return result
    }

    /// System IDs along the autopilot route, including origin and destination.
    public func route(from origin: Int, to destination: Int, flag: RouteFlag) async throws -> [Int] {
        if origin == destination { return [origin] }
        return try await get("route/\(origin)/\(destination)/", query: [URLQueryItem(name: "flag", value: flag.rawValue)])
    }

    /// Resolves the route into per-system hops with in-system warp distances.
    public func hops(for route: [Int], start: StartPoint = .star) async throws -> [SystemHop] {
        guard !route.isEmpty else { return [] }
        loadCacheIfNeeded()
        defer { saveCache() }

        let systems = try await fetchAll(route) { try await self.system($0) }

        // Every gate of every system we leave, so we can find which one leads onward.
        let gateIDs = Set(route.dropLast().flatMap { systems[$0]?.stargates ?? [] })
        var gates = try await fetchAll(Array(gateIDs)) { try await self.stargate($0) }

        var departure: [Int: ESIStargate] = [:]
        for i in 0..<(route.count - 1) {
            let from = route[i], to = route[i + 1]
            guard let gate = (systems[from]?.stargates ?? [])
                .compactMap({ gates[$0] })
                .first(where: { $0.destination.systemId == to }) else {
                throw ESIError("No stargate from \(systems[from]?.name ?? "\(from)") to \(systems[to]?.name ?? "\(to)").")
            }
            departure[i] = gate
        }

        var arrival: [Int: ESIStargate] = [:]
        for i in 1..<max(route.count, 1) {
            let id = departure[i - 1]!.destination.stargateId
            if gates[id] == nil { gates[id] = try await stargate(id) }
            arrival[i] = gates[id]
        }

        return route.enumerated().map { i, id in
            let sys = systems[id]
            let role: SystemHop.Role
            let distance: Double?
            if route.count == 1 {
                role = .single
                distance = nil
            } else if i == 0 {
                role = .origin
                let from: Vec3
                switch start {
                case .star:
                    from = Vec3(x: 0, y: 0, z: 0)
                case .position(let p):
                    from = p
                case .gate(let previous):
                    from = (systems[id]?.stargates ?? []).compactMap { gates[$0] }
                        .first { $0.destination.systemId == previous }?.position ?? Vec3(x: 0, y: 0, z: 0)
                }
                distance = departure[i]!.position.distance(to: from)
            } else if i == route.count - 1 {
                role = .destination
                distance = arrival[i]!.position.magnitude
            } else {
                role = .transit
                distance = arrival[i]!.position.distance(to: departure[i]!.position)
            }
            return SystemHop(index: i, systemID: id, name: sys?.name ?? "\(id)",
                             security: sys?.securityStatus ?? 0, role: role, warpDistance: distance)
        }
    }

    // MARK: - Character (requires an SSO access token)

    private struct ESILocation: Decodable {
        let solarSystemId: Int
        let stationId: Int?
        let structureId: Int?
    }

    private struct ESIShip: Decodable {
        let shipTypeId: Int
        let shipItemId: Int
        let shipName: String
    }

    private struct ESIType: Decodable {
        struct Attribute: Decodable {
            let attributeId: Int
            let value: Double
        }
        let typeId: Int
        let name: String
        let mass: Double?
        let dogmaAttributes: [Attribute]?
    }

    private struct ESIDockable: Decodable {
        let name: String
        let position: Vec3
    }

    public func location(characterID: Int, token: String) async throws -> CharacterLocation {
        let l: ESILocation = try await get("characters/\(characterID)/location/", token: token)
        return CharacterLocation(solarSystemID: l.solarSystemId, stationID: l.stationId, structureID: l.structureId)
    }

    public func ship(characterID: Int, token: String) async throws -> CharacterShip {
        let s: ESIShip = try await get("characters/\(characterID)/ship/", token: token)
        return CharacterShip(typeID: s.shipTypeId, itemID: s.shipItemId, name: s.shipName)
    }

    public func shipStats(typeID: Int) async throws -> ShipStats {
        let t: ESIType = try await get("universe/types/\(typeID)/")
        let attrs = Dictionary((t.dogmaAttributes ?? []).map { ($0.attributeId, $0.value) }, uniquingKeysWith: { a, _ in a })
        let mass = attrs[4] ?? t.mass ?? 0
        let warp = (attrs[1281] ?? 1) * (attrs[600] ?? 0)
        return ShipStats(typeID: t.typeId, typeName: t.name, warpSpeed: warp,
                         alignTime: ShipStats.alignTime(mass: mass, inertia: attrs[70] ?? 0),
                         maxVelocity: attrs[37] ?? 0)
    }

    public func station(_ id: Int) async throws -> DockedLocation {
        let d: ESIDockable = try await get("universe/stations/\(id)/")
        return DockedLocation(name: d.name, position: d.position)
    }

    /// Fails with 403 if the character has no docking access to the structure.
    public func structure(_ id: Int, token: String) async throws -> DockedLocation {
        let d: ESIDockable = try await get("universe/structures/\(id)/", token: token)
        return DockedLocation(name: d.name, position: d.position)
    }

    /// Sets the in-game autopilot destination, replacing existing waypoints
    /// (same as "Set Destination" in the game). Needs esi-ui.write_waypoint.v1.
    public func setAutopilotDestination(_ destinationID: Int, token: String) async throws {
        var comps = URLComponents(string: base + "ui/autopilot/waypoint/")!
        comps.queryItems = [
            URLQueryItem(name: "datasource", value: "tranquility"),
            URLQueryItem(name: "destination_id", value: String(destinationID)),
            URLQueryItem(name: "add_to_beginning", value: "false"),
            URLQueryItem(name: "clear_other_waypoints", value: "true"),
        ]
        var request = URLRequest(url: comps.url!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        if (response as? HTTPURLResponse)?.statusCode == 403 {
            throw ESIError("Your EVE login doesn't allow setting the destination yet. Log out and log in again to grant it.")
        }
        try Self.check(response, data)
    }

    // MARK: - Fetching

    private func system(_ id: Int) async throws -> ESISystem {
        if let s = cache.systems[id] { return s }
        let s: ESISystem = try await get("universe/systems/\(id)/")
        cache.systems[id] = s
        return s
    }

    private func stargate(_ id: Int) async throws -> ESIStargate {
        if let g = cache.gates[id] { return g }
        let g: ESIStargate = try await get("universe/stargates/\(id)/")
        cache.gates[id] = g
        return g
    }

    private struct NameEntry: Decodable {
        let id: Int
        let name: String
    }

    private func names(for ids: [Int]) async throws -> [SolarSystem] {
        let entries: [NameEntry] = try await post("universe/names/", body: ids)
        return entries.map { SolarSystem(id: $0.id, name: $0.name) }
    }

    private func fetchAll<T: Sendable>(_ ids: [Int], maxConcurrent: Int = 16,
                                       _ fetch: @escaping @Sendable (Int) async throws -> T) async throws -> [Int: T] {
        var results: [Int: T] = [:]
        try await withThrowingTaskGroup(of: (Int, T).self) { group in
            var pending = ids.makeIterator()
            for _ in 0..<maxConcurrent {
                guard let id = pending.next() else { break }
                group.addTask { (id, try await fetch(id)) }
            }
            while let (id, value) = try await group.next() {
                results[id] = value
                if let next = pending.next() {
                    group.addTask { (next, try await fetch(next)) }
                }
            }
        }
        return results
    }

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = [], token: String? = nil) async throws -> T {
        var comps = URLComponents(string: base + path)!
        comps.queryItems = [URLQueryItem(name: "datasource", value: "tranquility")] + query
        var request = URLRequest(url: comps.url!)
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.cachePolicy = .reloadIgnoringLocalCacheData
        }
        let (data, response) = try await session.data(for: request)
        try Self.check(response, data)
        return try Self.decoder.decode(T.self, from: data)
    }

    private func post<T: Decodable, B: Encodable>(_ path: String, body: B) async throws -> T {
        var comps = URLComponents(string: base + path)!
        comps.queryItems = [URLQueryItem(name: "datasource", value: "tranquility")]
        var request = URLRequest(url: comps.url!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await session.data(for: request)
        try Self.check(response, data)
        return try Self.decoder.decode(T.self, from: data)
    }

    private static func check(_ response: URLResponse, _ data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            struct Body: Decodable { let error: String }
            if let body = try? JSONDecoder().decode(Body.self, from: data) {
                throw ESIError("ESI: \(body.error) (HTTP \(http.statusCode))")
            }
            throw ESIError("ESI request failed (HTTP \(http.statusCode))")
        }
    }

    // MARK: - Disk cache

    private func loadCacheIfNeeded() {
        guard !cacheLoaded else { return }
        cacheLoaded = true
        if let data = try? Data(contentsOf: cacheURL),
           let loaded = try? Self.decoder.decode(UniverseCache.self, from: data) {
            cache = loaded
        }
    }

    private func saveCache() {
        if let data = try? Self.encoder.encode(cache) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    public func clearCache() {
        cache = UniverseCache()
        try? FileManager.default.removeItem(at: cacheURL)
        try? FileManager.default.removeItem(at: systemListURL)
    }
}
