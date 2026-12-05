import Foundation

public struct Season: Codable, Sendable {
    public let teams: [Team]
    public private(set) var players: [Player]
    public let coaches: [Coach]
    public let userTeamID: Int
    public let leagueCalendar: LeagueCalendar
    public let calendar: [[Fixture]]
    public private(set) var day = 0
    public private(set) var results: [GameResult] = []
    public private(set) var records: [Int: TeamRecord]
    private var rotations: [Int: [RotationSlot]]
    private var random: GameRandom

    public init(roster: Roster, userTeamID: Int = 1, seed: UInt64 = 2027, startYear: Int = 2026) throws {
        let ids = Set(roster.teams.map(\.id))
        let squads = Dictionary(grouping: roster.players, by: \.teamID)
        let teamCoaches = Dictionary(grouping: roster.coaches.filter { $0.teamID != 0 }, by: \.teamID)
        guard ids.count == 30, roster.teams.count == 30, ids.contains(userTeamID),
              Set(roster.players.map(\.id)).count == roster.players.count,
              roster.players.allSatisfy({ $0.teamID == 0 || ids.contains($0.teamID) }),
              roster.coaches.allSatisfy({ $0.teamID == 0 || ids.contains($0.teamID) }),
              ids.allSatisfy({ (squads[$0]?.count ?? 0) >= 5 }),
              ids.allSatisfy({ teamCoaches[$0]?.count == 1 }) else {
            throw GameError.rosterUnavailable
        }
        teams = roster.teams
        players = roster.players
        coaches = roster.coaches
        self.userTeamID = userTeamID
        leagueCalendar = LeagueCalendar(startYear: startYear)
        calendar = SeasonSchedule.makeCalendar(teams: roster.teams, leagueCalendar: leagueCalendar, seed: seed)
        records = Dictionary(uniqueKeysWithValues: ids.map { ($0, TeamRecord(teamID: $0)) })
        rotations = Dictionary(uniqueKeysWithValues: roster.teams.map {
            ($0.id, Self.autoRotation(for: squads[$0.id, default: []]))
        })
        random = GameRandom(state: seed)
    }

    public var nextFixture: Fixture? { upcoming(limit: 1).first }
    public var userResults: [GameResult] { results.filter { $0.fixture.includes(userTeamID) } }
    public var freeAgents: [Player] { players.filter { $0.teamID == 0 } }
    public var currentDate: Date { leagueCalendar.date(of: min(day, lastDay)) }
    public var lastDay: Int { calendar.count - 1 }

    public func team(_ id: Int) -> Team? { teams.first { $0.id == id } }
    public func roster(_ id: Int) -> [Player] {
        guard team(id) != nil else { return [] }
        return players.filter { $0.teamID == id }
    }
    public func coach(of teamID: Int) -> Coach? {
        guard team(teamID) != nil else { return nil }
        return coaches.first { $0.teamID == teamID }
    }
    public func nextGameDay(for teamID: Int) -> Int? {
        guard day <= lastDay else { return nil }
        return calendar[day...].firstIndex { fixtures in fixtures.contains { $0.includes(teamID) } }
    }
    public func gameDay(ofNext n: Int, for teamID: Int) -> Int? {
        guard n > 0, day <= lastDay else { return nil }
        var upcomingCount = 0
        for gameDay in day...lastDay where calendar[gameDay].contains(where: { $0.includes(teamID) }) {
            upcomingCount += 1
            if upcomingCount == n { return gameDay }
        }
        return nil
    }
    public func rotation(_ id: Int) -> [RotationSlot] { rotations[id] ?? [] }

    public func upcoming(limit: Int) -> [Fixture] {
        guard limit > 0, day <= lastDay else { return [] }
        var fixtures: [Fixture] = []
        for games in calendar[day...] {
            if let fixture = games.first(where: { $0.includes(userTeamID) }) {
                fixtures.append(fixture)
                if fixtures.count == limit { break }
            }
        }
        return fixtures
    }

    public func standings(_ conference: Conference) -> [TeamRecord] {
        teams.filter { $0.conference == conference }.compactMap { records[$0.id] }.sorted {
            if $0.winRate != $1.winRate { return $0.winRate > $1.winRate }
            if $0.differential != $1.differential { return $0.differential > $1.differential }
            return $0.teamID < $1.teamID
        }
    }

    public static func autoRotation(for players: [Player]) -> [RotationSlot] {
        guard players.count >= 5 else { return [] }
        var available = players.sorted { $0.rating == $1.rating ? $0.id < $1.id : $0.rating > $1.rating }
        let starterMinutes = players.count >= 9 ? [34, 35, 36, 35, 30] : Array(repeating: 48, count: 5)
        var slots = Position.allCases.enumerated().map { index, position in
            let match = available.firstIndex { $0.position == position }
                ?? available.firstIndex { $0.secondaryPosition == position } ?? 0
            let player = available.remove(at: match)
            return RotationSlot(playerID: player.id, position: position, minutes: starterMinutes[index], starter: true)
        }
        if players.count >= 9 {
            for (player, minutes) in zip(available, [23, 19, 16, 12]) {
                slots.append(RotationSlot(playerID: player.id, position: player.position, minutes: minutes, starter: false))
            }
        }
        return slots
    }

    public func validRotation(_ slots: [RotationSlot], for teamID: Int) -> Bool {
        let starters = slots.filter(\.starter)
        let members = Set(roster(teamID).map(\.id))
        return starters.count == 5 && Set(starters.map(\.position)).count == 5
            && Set(slots.map(\.id)).count == slots.count
            && slots.allSatisfy { members.contains($0.playerID) && ($0.starter ? 1...48 : 0...48).contains($0.minutes) }
            && slots.reduce(0) { $0 + $1.minutes } == 240
    }

    public mutating func setRotation(_ slots: [RotationSlot], for teamID: Int) throws {
        guard validRotation(slots, for: teamID) else { throw GameError.invalidRotation }
        rotations[teamID] = slots
    }

    @discardableResult
    public mutating func simulate(through targetDay: Int) throws -> GameResult? {
        guard day <= lastDay, targetDay >= day else { throw GameError.seasonFinished }
        let indexed = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0) })
        var squads: [Int: [Participant]] = [:]
        for (team, rotation) in rotations {
            squads[team] = rotation.compactMap { slot in
                indexed[slot.id].map { Participant(player: $0, slot: slot) }
            }
        }
        var userResult: GameResult?
        for round in calendar[day...min(targetDay, lastDay)] {
            for fixture in round {
                let result = MatchEngine.play(fixture,
                    home: squads[fixture.homeID, default: []], away: squads[fixture.awayID, default: []], random: &random)
                results.append(result)
                if fixture.includes(userTeamID) { userResult = result }
                record(result.home, opponent: result.away)
                record(result.away, opponent: result.home)
            }
            day += 1
        }
        return userResult
    }

    private mutating func record(_ side: BoxScore, opponent: BoxScore) {
        guard var row = records[side.teamID] else { return }
        row.pointsFor += side.points
        row.pointsAgainst += opponent.points
        if side.points > opponent.points { row.wins += 1 } else { row.losses += 1 }
        records[side.teamID] = row
    }

    public func evaluate(_ offer: TradeOffer) throws -> TradeEvaluation {
        guard offer.partnerID != userTeamID, team(offer.partnerID) != nil,
              !offer.outgoingIDs.isEmpty, !offer.incomingIDs.isEmpty else { throw GameError.invalidTrade }
        let ours = roster(userTeamID), theirs = roster(offer.partnerID)
        let outgoing = ours.filter { offer.outgoingIDs.contains($0.id) }
        let incoming = theirs.filter { offer.incomingIDs.contains($0.id) }
        guard outgoing.count == offer.outgoingIDs.count, incoming.count == offer.incomingIDs.count,
              ours.count - outgoing.count + incoming.count >= 5,
              theirs.count - incoming.count + outgoing.count >= 5 else { throw GameError.invalidTrade }
        return TradeEvaluation(outgoing: outgoing, incoming: incoming)
    }

    @discardableResult
    public mutating func submit(_ offer: TradeOffer) throws -> Bool {
        let evaluation = try evaluate(offer)
        guard evaluation.salaryMatches else { throw GameError.salaryMismatch }
        var quote = GameRandom(state: UInt64(day + offer.partnerID * 99) ^ 0x137C7)
        for id in offer.outgoingIDs.sorted() + [0] + offer.incomingIDs.sorted() {
            quote.state = quote.next() ^ UInt64(id)
        }
        guard quote.unit() < Double(evaluation.acceptance) / 100 else { return false }
        for i in players.indices {
            if offer.outgoingIDs.contains(players[i].id) {
                players[i].teamID = offer.partnerID
            } else if offer.incomingIDs.contains(players[i].id) {
                players[i].teamID = userTeamID
            }
        }
        for id in [userTeamID, offer.partnerID] where !validRotation(rotation(id), for: id) {
            let slots = Self.autoRotation(for: roster(id))
            try setRotation(slots, for: id)
        }
        return true
    }
}

public struct TradeOffer: Sendable {
    public let partnerID: Int
    public let outgoingIDs: Set<Int>
    public let incomingIDs: Set<Int>

    public init(partnerID: Int, outgoingIDs: Set<Int>, incomingIDs: Set<Int>) {
        self.partnerID = partnerID
        self.outgoingIDs = outgoingIDs
        self.incomingIDs = incomingIDs
    }
}

public struct TradeEvaluation: Sendable {
    public let outgoingSalary: Int
    public let incomingSalary: Int
    public let salaryMatches: Bool
    public let acceptance: Int

    public var netSalary: Int { incomingSalary - outgoingSalary }

    init(outgoing: [Player], incoming: [Player]) {
        outgoingSalary = outgoing.reduce(0) { $0 + $1.salary }
        incomingSalary = incoming.reduce(0) { $0 + $1.salary }
        let lower = min(outgoingSalary, incomingSalary)
        salaryMatches = max(outgoingSalary, incomingSalary) <= lower + lower / 4 + 250_000
        func value(_ players: [Player]) -> Double {
            players.reduce(0) { total, player in
                total + pow(Double(max(0, player.rating - 55)), 1.25)
                    + Double(max(0, 30 - player.age)) * 1.3 - Double(player.salary) / 7_000_000
            }
        }
        acceptance = salaryMatches ? min(98, max(2, Int((50 + (value(outgoing) - value(incoming)) * 1.25).rounded()))) : 0
    }
}
