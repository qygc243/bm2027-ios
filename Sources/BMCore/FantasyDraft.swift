import Foundation

public struct FantasyPick: Identifiable, Codable, Equatable, Sendable {
    public let id: Int
    public let teamID: Int
    public let playerID: Int
    public let name: String
    public let position: Position
    public let rating: Int
    public let salary: Int
    public let years: Int
}

public struct FantasyDraft: Sendable {
    public let options: NewLeagueOptions
    public let order: [Int]
    public let rounds: Int
    public let teams: [Team]
    public private(set) var picks: [FantasyPick] = []
    public private(set) var available: [Player]
    public private(set) var favorites: Set<Int> = []
    private let roster: Roster
    private var positions: [Int: [Position: Int]] = [:]
    private static let salaryShares = [250, 180, 130, 100, 70, 50, 40, 30, 25, 20, 17, 16, 15, 14, 13]

    public static func roundCount(for roster: Roster) -> Int {
        guard !roster.teams.isEmpty else { return 0 }
        return min(salaryShares.count, roster.players.filter { !$0.retired }.count / roster.teams.count)
    }

    public init(options: NewLeagueOptions, firstPick: Int? = nil) throws {
        try self.init(options: options, firstPick: firstPick, savedOrder: nil)
        advanceToUser()
    }

    private init(options: NewLeagueOptions, firstPick: Int?, savedOrder: [Int]?) throws {
        let roster = try EraScenarioCatalog.roster(for: options.scenarioID)
        let ids = roster.teams.map(\.id)
        let pool = roster.players.filter { !$0.retired }
        guard ids.count == 30, ids.contains(options.userTeamID),
              EraScenarioCatalog.scenario(id: options.scenarioID).id == options.scenarioID,
              pool.count >= ids.count * 10,
              (NewLeagueOptions.minSalaryCap...NewLeagueOptions.maxSalaryCap).contains(options.initialSalaryCap)
        else { throw GameError.rosterUnavailable }
        var rng = GameRandom(state: options.seed)
        var order = savedOrder ?? ids.shuffled(using: &rng)
        guard order.count == ids.count, Set(order) == Set(ids) else { throw GameError.unsupportedSave }
        if let firstPick {
            guard (1...ids.count).contains(firstPick) else { throw GameError.rosterUnavailable }
            order.removeAll { $0 == options.userTeamID }
            order.insert(options.userTeamID, at: firstPick - 1)
        }
        self.options = options
        self.order = order
        self.roster = roster
        teams = roster.teams
        rounds = Self.roundCount(for: roster)
        available = pool.sorted { $0.rating != $1.rating ? $0.rating > $1.rating : $0.id < $1.id }
    }

    public var isComplete: Bool { picks.count == rounds * order.count }
    public var round: Int { min(rounds, picks.count / order.count + 1) }
    public var userPicks: [FantasyPick] { picks.filter { $0.teamID == options.userTeamID } }
    public var nextUserPick: Int? {
        guard !isComplete, round < rounds else { return nil }
        let slot = picks.count % order.count
        return (round + 1) * order.count - slot
    }
    public var contract: (salary: Int, years: Int) {
        let share = Self.salaryShares[round - 1]
        // Shares are per mille of the opening cap, rounded down to whole thousands.
        let salary = options.initialSalaryCap * share / 1_000_000 * 1_000
        let years = round <= 3 ? 4 : (round <= 6 ? 3 : (round <= 10 ? 2 : 1))
        return (max(SalaryRules.minSalary, salary), years)
    }

    public mutating func toggleFavorite(_ id: Int) {
        guard available.contains(where: { $0.id == id }) else { return }
        if !favorites.insert(id).inserted { favorites.remove(id) }
    }

    public func recommendation() -> Player? {
        guard !isComplete else { return nil }
        return available[bestIndex(for: options.userTeamID)]
    }

    @discardableResult
    public mutating func select(_ id: Int) -> Bool {
        guard !isComplete, let index = available.firstIndex(where: { $0.id == id }) else { return false }
        record(at: index)
        advanceToUser()
        return true
    }

    public mutating func finish() {
        while !isComplete { record(at: bestIndex(for: currentTeam)) }
    }

    private var currentTeam: Int {
        let slot = picks.count % order.count
        return order[round.isMultiple(of: 2) ? order.count - slot - 1 : slot]
    }

    private mutating func advanceToUser() {
        while !isComplete && currentTeam != options.userTeamID { record(at: bestIndex(for: currentTeam)) }
    }

    private mutating func record(at index: Int) {
        let player = available.remove(at: index)
        let team = currentTeam
        let terms = contract
        positions[team, default: [:]][player.position, default: 0] += 1
        picks.append(FantasyPick(id: picks.count + 1, teamID: team, playerID: player.id,
                                 name: player.name, position: player.position, rating: player.rating,
                                 salary: terms.salary, years: terms.years))
    }

    private func bestIndex(for team: Int) -> Int {
        let depth = positions[team, default: [:]]
        var rng = GameRandom(state: options.seed &+ UInt64(team) &* 7919)
        let youthWeight = 0.12 + rng.unit() * 0.55
        let prefersDefense = rng.unit() > 0.5
        var best = 0
        var high = -Double.infinity
        let number = round
        for (index, p) in available.enumerated() {
            let count = depth[p.position, default: 0]
            let upside = Double(max(0, 27 - p.age)) * Double(p.potential) / 10
            let fit = prefersDefense ? p.defense : p.offense
            var score = Double(p.rating) + youthWeight * upside + Double(fit) * 0.08
            score -= Double(max(0, p.age - 31)) * youthWeight
            score += rng.unit() * 2
            if count == 0 && number >= 3 { score += Double(min(18, (number - 2) * 3)) }
            if count >= 2 { score -= Double(count - 1) * 5 }
            if count == 1 && number >= 8 { score += 4 }
            if score > high { high = score; best = index }
        }
        return best
    }

    // Store the actual board, not just user choices: an AI tuning change must not rewrite earlier rounds.
    private struct Checkpoint: Codable {
        let options: NewLeagueOptions
        let order: [Int]
        let ids: [Int]
        let favorites: Set<Int>
    }

    public func checkpoint() throws -> Data {
        try JSONEncoder().encode(Checkpoint(options: options, order: order,
                                             ids: picks.map(\.playerID), favorites: favorites))
    }

    public init(resuming data: Data) throws {
        let saved = try JSONDecoder().decode(Checkpoint.self, from: data)
        try self.init(options: saved.options, firstPick: nil, savedOrder: saved.order)
        guard saved.ids.count <= rounds * order.count else { throw GameError.unsupportedSave }
        for id in saved.ids {
            guard let index = available.firstIndex(where: { $0.id == id }) else { throw GameError.unsupportedSave }
            record(at: index)
        }
        guard isComplete || currentTeam == options.userTeamID else { throw GameError.unsupportedSave }
        favorites = saved.favorites
    }

    public func makeLeague() throws -> League {
        guard isComplete else { throw GameError.incompleteLineup }
        let assignments = Dictionary(uniqueKeysWithValues: picks.map { ($0.playerID, $0) })
        var players = roster.players
        for i in players.indices where !players[i].retired {
            let pick = assignments[players[i].id]
            players[i].teamID = pick?.teamID ?? 0
            players[i].salary = pick?.salary ?? 0
            players[i].contractYears = pick?.years ?? 0
            players[i].pendingContract = nil
        }
        let drafted = Roster(teams: teams, players: players, coaches: roster.coaches)
        var season = try Season(roster: drafted, options: options)
        season.fantasyPicks = picks
        return League(season: season)
    }
}
