import Foundation
import Observation
import ETACore

@MainActor
@Observable
final class RouteViewModel {
    private(set) var systems: [SolarSystem] = []
    private(set) var isLoadingSystems = false
    private(set) var isCalculating = false
    private(set) var hops: [SystemHop] = []
    var errorMessage: String?

    var origin: SolarSystem? {
        didSet {
            UserDefaults.standard.set(origin?.id, forKey: "originID")
            if origin != oldValue { scheduleCalculation() }
        }
    }
    var destination: SolarSystem? {
        didSet {
            UserDefaults.standard.set(destination?.id, forKey: "destinationID")
            if destination != oldValue { scheduleCalculation() }
        }
    }
    var flag: RouteFlag = RouteFlag(rawValue: UserDefaults.standard.string(forKey: "routeFlag") ?? "") ?? .shortest {
        didSet {
            UserDefaults.standard.set(flag.rawValue, forKey: "routeFlag")
            if flag != oldValue { scheduleCalculation() }
        }
    }

    // MARK: Character state (only populated when logged in)

    let auth: AuthManager
    /// Where the first warp starts. Set from the character's location; `.star` otherwise.
    private(set) var start: StartPoint = .star {
        didSet { if start != oldValue { scheduleCalculation() } }
    }
    private(set) var startDescription: String?
    private(set) var characterSystemName: String?
    private(set) var ship: ShipStats?
    private(set) var isRefreshingCharacter = false
    var characterError: String?
    private(set) var isSettingWaypoint = false
    /// Short-lived feedback after pushing the destination to the game.
    private(set) var waypointMessage: (text: String, isError: Bool)?
    var followLocation: Bool = UserDefaults.standard.bool(forKey: "followLocation") {
        didSet {
            UserDefaults.standard.set(followLocation, forKey: "followLocation")
            restartFollowing()
            if followLocation && !oldValue { Task { await refreshCharacter() } }
        }
    }

    private let client = ESIClient()
    private var lowercasedNames: [(String, SolarSystem)] = []
    private var systemsByID: [Int: SolarSystem] = [:]
    private var lastCharacterSystemID: Int?
    private var followTask: Task<Void, Never>?
    private static let followInterval: Duration = .seconds(15)
    private var calculationTask: Task<Void, Never>?
    private var calculationGeneration = 0

    init(auth: AuthManager) {
        self.auth = auth
    }

    var canCalculate: Bool { origin != nil && destination != nil }

    func loadSystems() async {
        guard systems.isEmpty, !isLoadingSystems else { return }
        isLoadingSystems = true
        defer { isLoadingSystems = false }
        do {
            systems = try await client.allSystems()
            lowercasedNames = systems.map { ($0.name.lowercased(), $0) }
            systemsByID = Dictionary(uniqueKeysWithValues: systems.map { ($0.id, $0) })
            let defaults = UserDefaults.standard
            if origin == nil, let id = defaults.object(forKey: "originID") as? Int { origin = systemsByID[id] }
            if destination == nil, let id = defaults.object(forKey: "destinationID") as? Int { destination = systemsByID[id] }

            if auth.character != nil {
                await refreshCharacter()          // a location change triggers recalculation
                restartFollowing()
            }
        } catch {
            errorMessage = "Couldn't load the system list: \(error.localizedDescription)"
        }
    }

    func suggestions(for query: String, limit: Int = 8) -> [SolarSystem] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        var prefix: [SolarSystem] = [], contains: [SolarSystem] = []
        for (name, system) in lowercasedNames {
            if name.hasPrefix(q) { prefix.append(system) }
            else if contains.count < limit && name.contains(q) { contains.append(system) }
            if prefix.count >= limit { break }
        }
        return Array((prefix + contains).prefix(limit))
    }

    /// The user typed an origin themselves: forget the character-derived start point.
    func originPickedManually() {
        start = .star
        startDescription = nil
        followLocation = false
    }

    func swap() {
        (origin, destination) = (destination, origin)
        originPickedManually()
    }

    /// Recalculates shortly after inputs change; several changes in a row coalesce into one run.
    private func scheduleCalculation() {
        calculationTask?.cancel()
        calculationTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            await self?.calculate()
        }
    }

    func calculate() async {
        calculationGeneration += 1
        let generation = calculationGeneration
        guard let origin, let destination else {
            hops = []
            errorMessage = nil
            isCalculating = false
            return
        }
        isCalculating = true
        errorMessage = nil
        do {
            let route = try await client.route(from: origin.id, to: destination.id, flag: flag)
            let newHops = try await client.hops(for: route, start: start)
            guard generation == calculationGeneration else { return }   // superseded
            hops = newHops
        } catch {
            guard generation == calculationGeneration else { return }
            hops = []
            errorMessage = error.localizedDescription
        }
        isCalculating = false
    }

    func clearCache() async {
        await client.clearCache()
        systems = []
        await loadSystems()
    }

    // MARK: - Character

    func signIn() async {
        await auth.signIn()
        if auth.character != nil {
            lastCharacterSystemID = nil
            await refreshCharacter()
            restartFollowing()
        }
    }

    func signOut() {
        followTask?.cancel()
        auth.signOut()
        ship = nil
        characterSystemName = nil
        characterError = nil
        lastCharacterSystemID = nil
        start = .star
        startDescription = nil
    }

    /// Pulls the character's location and ship, sets the origin, and recalculates if anything moved.
    func refreshCharacter() async {
        guard let character = auth.character, !isRefreshingCharacter else { return }
        isRefreshingCharacter = true
        defer { isRefreshingCharacter = false }

        do {
            let token = try await auth.validAccessToken()
            async let locationRequest = client.location(characterID: character.id, token: token)
            async let shipRequest = client.ship(characterID: character.id, token: token)
            let (location, currentShip) = try await (locationRequest, shipRequest)

            if ship?.typeID != currentShip.typeID {
                ship = try await client.shipStats(typeID: currentShip.typeID)
            }

            guard let system = systemsByID[location.solarSystemID] else {
                characterSystemName = "Unknown space"
                characterError = "You're in wormhole or otherwise unrouteable space."
                return
            }
            characterError = nil
            characterSystemName = system.name

            let (newStart, description) = await startPoint(for: location, token: token)
            let previousSystem = lastCharacterSystemID
            lastCharacterSystemID = location.solarSystemID

            // Staying in space in the same system after a jump: keep the arrival-gate start.
            if case .gate = start, newStart == .star, previousSystem == location.solarSystemID,
               origin?.id == location.solarSystemID {
                return
            }

            origin = system
            start = newStart
            startDescription = description
        } catch {
            characterError = error.localizedDescription
        }
    }

    /// Sends the current destination to the in-game autopilot.
    func setInGameDestination() async {
        guard let destination, auth.character != nil, !isSettingWaypoint else { return }
        isSettingWaypoint = true
        defer { isSettingWaypoint = false }
        do {
            let token = try await auth.validAccessToken()
            try await client.setAutopilotDestination(destination.id, token: token)
            showWaypointMessage("Autopilot destination set to \(destination.name)", isError: false)
        } catch {
            showWaypointMessage(error.localizedDescription, isError: true)
        }
    }

    private func showWaypointMessage(_ text: String, isError: Bool) {
        waypointMessage = (text, isError)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(isError ? 8 : 4))
            if self?.waypointMessage?.text == text { self?.waypointMessage = nil }
        }
    }

    private func startPoint(for location: CharacterLocation, token: String) async -> (StartPoint, String) {
        if let stationID = location.stationID {
            if let station = try? await client.station(stationID) {
                return (.position(station.position), "Docked at \(station.name)")
            }
            return (.star, "Docked (position unknown, using star)")
        }
        if let structureID = location.structureID {
            if let structure = try? await client.structure(structureID, token: token) {
                return (.position(structure.position), "Docked at \(structure.name)")
            }
            return (.star, "Docked in a structure (position unknown, using star)")
        }
        if let previous = lastCharacterSystemID, previous != location.solarSystemID {
            let name = systemsByID[previous]?.name ?? "previous system"
            return (.gate(fromSystemID: previous), "In space, on the gate from \(name)")
        }
        return (.star, "In space (position unknown, using star)")
    }

    private func restartFollowing() {
        followTask?.cancel()
        followTask = nil
        guard followLocation, auth.character != nil else { return }
        followTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.followInterval)
                guard !Task.isCancelled else { break }
                await self?.refreshCharacter()
            }
        }
    }
}
