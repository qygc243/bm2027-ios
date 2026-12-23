import Foundation

public enum SummerGoal: String, Codable, CaseIterable, Sendable {
    case shooting, finishing, creating, rebounding

    public var skill: String {
        switch self {
        case .shooting: "外线"
        case .finishing: "内线"
        case .creating: "传球"
        case .rebounding: "篮板"
        }
    }

    public var target: Int {
        switch self {
        case .shooting: 3
        case .finishing: 5
        case .creating: 6
        case .rebounding: 8
        }
    }

    public var metric: String {
        switch self {
        case .shooting: "三分命中"
        case .finishing: "内线命中"
        case .creating: "助攻"
        case .rebounding: "篮板"
        }
    }

    public func progress(_ line: PlayerLine) -> Int {
        switch self {
        case .shooting: line.threeMade
        case .finishing: line.insideMade
        case .creating: line.assists
        case .rebounding: line.rebounds
        }
    }

    fileprivate var skillIndex: Int {
        switch self {
        case .shooting: 7
        case .finishing: 6
        case .creating: 5
        case .rebounding: 4
        }
    }

    public func value(for player: Player) -> Int {
        SeasonDevelopmentRules.skillValue(player, index: skillIndex)
    }

    fileprivate func plan(for id: Int) -> TeamCoachPlan {
        switch self {
        case .shooting: TeamCoachPlan(starPlayerIDs: [id], attackZone: 1, shotPreference: 1)
        case .finishing: TeamCoachPlan(starPlayerIDs: [id], attackZone: 0)
        case .creating: TeamCoachPlan(playmakerID: id)
        case .rebounding: TeamCoachPlan(overallStyle: 0.8, defenseStrategy: 0)
        }
    }
}

public struct SummerGame: Codable, Sendable, Equatable, Identifiable {
    public let result: GameResult
    public let playerID: Int
    public let goal: SummerGoal
    public let before: Int
    public let after: Int
    public var id: Int { result.id }
    public var line: PlayerLine? {
        result.home.players.first { $0.id == playerID } ?? result.away.players.first { $0.id == playerID }
    }
}

public struct SummerLeagueReport: Codable, Sendable, Equatable {
    public static let gameCount = 3
    public let year: Int
    public let teamID: Int
    public fileprivate(set) var games: [SummerGame]
    public var wins: Int { games.filter { $0.result.winnerID == teamID }.count }
    public var gains: Int { games.filter { $0.after > $0.before }.count }

    public func canTrain(_ player: Player, goal: SummerGoal) -> Bool {
        goal.value(for: player) < 99 && !games.contains {
            $0.playerID == player.id && $0.goal == goal && $0.after > $0.before
        }
    }
}

public extension Season {
    var upcomingSummer: SummerLeagueReport {
        let year = leagueCalendar.startYear + 1
        if let summerLeague, summerLeague.year == year { return summerLeague }
        return SummerLeagueReport(year: year, teamID: userTeamID, games: [])
    }

    var summerCandidates: [Player] {
        let rookies = Set(draftState?.prospectIDs ?? [])
        return summerSquad(userTeamID).filter { $0.age <= 24 || rookies.contains($0.id) }
    }

    var nextSummerFixture: Fixture? {
        let report = upcomingSummer
        let index = report.games.count
        guard phase == .complete, index < SummerLeagueReport.gameCount,
              report.teamID == userTeamID, summerSquad(userTeamID).count >= 5,
              !summerCandidates.isEmpty else { return nil }
        let played = Set(report.games.map { $0.result.fixture.opponent(of: userTeamID) })
        let others = teams.map(\.id).filter { $0 != userTeamID }.sorted()
        guard !others.isEmpty else { return nil }
        let start = Int((random.state ^ UInt64(truncatingIfNeeded: report.year)) % UInt64(others.count))
        let order = others.dropFirst(start) + others.prefix(start)
        guard let opponent = order.first(where: { !played.contains($0) && summerSquad($0).count >= 5 }) else {
            return nil
        }
        let day = leagueCalendar.summerLeagueDay + 2 * index
        return Fixture(id: -900_001 - index, day: day,
                       homeID: index == 1 ? opponent : userTeamID,
                       awayID: index == 1 ? userTeamID : opponent, date: leagueCalendar.date(of: day))
    }

    func isSummerGame(_ fixture: Fixture) -> Bool {
        fixture.id < 0 && summerLeague?.games.contains(where: { $0.result.fixture == fixture }) == true
    }

    func gameRoundLabel(for fixture: Fixture) -> String {
        if isSummerGame(fixture) { return "夏季联赛" }
        return postseasonRoundLabel(for: fixture) ?? "常规赛"
    }

    mutating func playSummerGame(fixture: Fixture, playerID: Int, goal: SummerGoal) throws {
        var report = upcomingSummer
        guard fixture == nextSummerFixture,
              let player = summerCandidates.first(where: { $0.id == playerID }),
              let index = players.firstIndex(where: { $0.id == playerID }),
              report.canTrain(player, goal: goal) else { throw SummerError.unavailable }

        let ourSide = summerLineup(userTeamID, featured: player)
        let opponent = summerLineup(fixture.opponent(of: userTeamID), featured: nil)
        let home = fixture.homeID == userTeamID
        let plan = goal.plan(for: playerID)
        // Summer games must not change the seed for next season's schedule or rookie class.
        var generator = GameRandom(state: random.state ^ UInt64(truncatingIfNeeded: fixture.id))
        let result = MatchEngine.play(fixture, home: home ? ourSide : opponent, away: home ? opponent : ourSide,
                                      homeCoachPlan: home ? plan : nil, awayCoachPlan: home ? nil : plan,
                                      recordPlayByPlay: true, random: &generator)
        guard let line = (home ? result.home : result.away).players.first(where: { $0.id == playerID }) else {
            throw SummerError.unavailable
        }
        let before = goal.value(for: player)
        if goal.progress(line) >= goal.target {
            SeasonDevelopmentRules.updateSkill(playerIndex: index, skillIndex: goal.skillIndex,
                                               value: before + 1, minimum: 1, season: &self)
        }
        report.games.append(SummerGame(result: result, playerID: playerID, goal: goal,
                                       before: before, after: goal.value(for: players[index])))
        summerLeague = report
    }

    private func summerSquad(_ id: Int) -> [Player] {
        roster(id).filter { $0.injuryState == 0 }.sorted {
            if $0.age != $1.age { return $0.age < $1.age }
            if $0.rating != $1.rating { return $0.rating > $1.rating }
            return $0.id < $1.id
        }
    }

    private func summerLineup(_ teamID: Int, featured: Player?) -> [Participant] {
        var pool = summerSquad(teamID).filter { $0.id != featured?.id }
        var starters: [Player] = []
        var bench: [Position: Player] = [:]
        var positions = Position.allCases
        if let featured {
            positions.removeAll { $0 == featured.position }
            positions.insert(featured.position, at: 0)
        }
        for position in positions {
            if let featured, position == featured.position {
                starters.append(featured)
            } else {
                let index = pool.firstIndex { $0.position == position || $0.secondaryPosition == position } ?? 0
                starters.append(pool.remove(at: index))
            }
        }
        for position in positions where !pool.isEmpty {
            let index = pool.firstIndex { $0.position == position || $0.secondaryPosition == position } ?? 0
            bench[position] = pool.remove(at: index)
        }
        var participants: [Participant] = []
        for (position, player) in zip(positions, starters) {
            let minutes = bench[position] == nil ? 48 : (player.id == featured?.id ? 36 : 30)
            let slot = RotationSlot(playerID: player.id, position: position, minutes: minutes, starter: true)
            participants.append(Participant(player: player, slot: slot))
            if let sub = bench[position] {
                let backup = RotationSlot(playerID: sub.id, position: position, minutes: 48 - minutes, starter: false)
                participants.append(Participant(player: sub, slot: backup))
            }
        }
        return participants
    }
}

private enum SummerError: LocalizedError {
    case unavailable
    var errorDescription: String? { "夏联场次或球员状态已变化，请重新选择。" }
}
