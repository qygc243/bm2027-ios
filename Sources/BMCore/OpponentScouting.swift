import Foundation

public struct OpponentScouting: Sendable {
    public struct RecentResult: Sendable {
        public let id: Int
        public let won: Bool
    }

    public struct TeamStats: Sendable {
        public let winRate: Double
        public let wins: Int
        public let losses: Int
        public let pointsPerGame: Double
        public let pointsAgainstPerGame: Double
        public let pointDifferentialPerGame: Double
        public let fieldGoalPercentage: Double
        public let threePointPercentage: Double
        public let reboundsPerGame: Double
        public let assistsPerGame: Double
        public let turnoversPerGame: Double
        public let offenseRank: Int?
        public let defenseRank: Int?
    }

    public struct TeamSummary: Sendable {
        public let team: Team
        public let wins: Int
        public let losses: Int
        public let conferenceRank: Int
        public let lastFive: [RecentResult]
        public let restDays: Int?
        public let isBackToBack: Bool
        public let stats: TeamStats?
        public let topScorers: [PlayerAverages]
        public let injuredPlayers: [Player]
    }

    public struct HeadToHead: Sendable {
        public let fixture: Fixture
        public let result: GameResult?
        public let isCurrent: Bool
    }

    public let userTeam: TeamSummary
    public let opponent: TeamSummary
    public let gameNumber: Int
    public let headToHead: [HeadToHead]
    public let headToHeadWins: Int
    public let headToHeadLosses: Int
    public let remainingHeadToHeadGames: Int

    public static func make(season: Season, userTeamID: Int, fixture: Fixture) -> OpponentScouting? {
        guard fixture.includes(userTeamID),
              ((0...season.lastDay).contains(fixture.day) || season.postseasonGame(for: fixture.id) != nil),
              let userTeam = season.team(userTeamID),
              let opponent = season.team(fixture.opponent(of: userTeamID)) else {
            return nil
        }

        let resultByID = Dictionary(uniqueKeysWithValues: (season.results + season.postseasonResults)
            .filter { $0.fixture.day < fixture.day }
            .map { ($0.id, $0) })
        let userSummary = makeSummary(season: season, team: userTeam, before: fixture.day)
        let opponentSummary = makeSummary(season: season, team: opponent, before: fixture.day)
        var userFixtures = season.calendar
            .flatMap { $0 }
            .filter { $0.includes(userTeamID) }
        if fixture.day > season.lastDay {
            userFixtures.append(contentsOf: season.postseasonResults.map(\.fixture).filter { $0.includes(userTeamID) })
            userFixtures.append(fixture)
        }
        userFixtures = Dictionary(uniqueKeysWithValues: userFixtures.map { ($0.id, $0) })
            .values
            .sorted { $0.day < $1.day }

        var meetings = season.calendar
            .flatMap { $0 }
            .filter { $0.includes(userTeamID) && $0.includes(opponent.id) }
            .sorted { $0.day < $1.day }
            .map { scheduled in
                HeadToHead(
                    fixture: scheduled,
                    result: resultByID[scheduled.id],
                    isCurrent: scheduled.id == fixture.id
                )
            }
        if !meetings.contains(where: { $0.fixture.id == fixture.id }) {
            meetings.append(HeadToHead(fixture: fixture, result: nil, isCurrent: true))
        }

        let playedMeetings = meetings.compactMap(\.result)
        let wins = playedMeetings.filter { $0.winnerID == userTeamID }.count
        let losses = playedMeetings.count - wins

        return OpponentScouting(
            userTeam: userSummary,
            opponent: opponentSummary,
            gameNumber: (userFixtures.firstIndex { $0.id == fixture.id } ?? -1) + 1,
            headToHead: meetings,
            headToHeadWins: wins,
            headToHeadLosses: losses,
            remainingHeadToHeadGames: meetings.filter { $0.fixture.day > fixture.day }.count
        )
    }

    private static func makeSummary(
        season: Season,
        team: Team,
        before day: Int
    ) -> TeamSummary {
        let previousResults = season.results
            .filter { $0.fixture.includes(team.id) && $0.fixture.day < day }
            .sorted { $0.fixture.day < $1.fixture.day }
        let record = season.records[team.id] ?? TeamRecord(teamID: team.id)
        let games = record.wins + record.losses
        let wins = record.wins
        let losses = record.losses
        let aggregates = previousResults.reduce(into: Totals()) { totals, result in
            let box = result.home.teamID == team.id ? result.home : result.away
            totals.made += box.made
            totals.attempted += box.attempted
            totals.threeMade += box.threeMade
            totals.threeAttempted += box.threeAttempted
            totals.rebounds += box.rebounds
            totals.assists += box.assists
            totals.turnovers += box.turnovers
        }

        let stats: TeamStats? = games == 0 ? nil : TeamStats(
            winRate: Double(wins) / Double(games),
            wins: wins,
            losses: losses,
            pointsPerGame: Double(record.pointsFor) / Double(games),
            pointsAgainstPerGame: Double(record.pointsAgainst) / Double(games),
            pointDifferentialPerGame: Double(record.differential) / Double(games),
            fieldGoalPercentage: percent(aggregates.made, aggregates.attempted),
            threePointPercentage: percent(aggregates.threeMade, aggregates.threeAttempted),
            reboundsPerGame: Double(aggregates.rebounds) / Double(games),
            assistsPerGame: Double(aggregates.assists) / Double(games),
            turnoversPerGame: Double(aggregates.turnovers) / Double(games),
            offenseRank: season.offenseRank(of: team.id),
            defenseRank: season.defenseRank(of: team.id)
        )

        let previousRegularGameDay = season.calendar.prefix(day).enumerated().reversed().first { _, fixtures in
            fixtures.contains { $0.includes(team.id) }
        }?.offset
        let previousPostseasonGameDay = season.postseasonResults
            .filter { $0.fixture.includes(team.id) && $0.fixture.day < day }
            .map(\.fixture.day)
            .max()
        let previousGameDay = [previousRegularGameDay, previousPostseasonGameDay]
            .compactMap { $0 }
            .max()
        let restDays = previousGameDay.map { day - $0 - 1 }
        let rosterIDs = Set(season.roster(team.id).map(\.id))
        let scorers = season.playerAverages(teamID: team.id)
            .filter { rosterIDs.contains($0.playerID) }
            .sorted {
                if $0.points != $1.points { return $0.points > $1.points }
                return $0.playerID < $1.playerID
            }

        return TeamSummary(
            team: team,
            wins: wins,
            losses: losses,
            conferenceRank: season.conferenceRank(of: team.id),
            lastFive: previousResults.suffix(5).map {
                RecentResult(id: $0.id, won: $0.winnerID == team.id)
            },
            restDays: restDays,
            isBackToBack: restDays == 0,
            stats: stats,
            topScorers: Array(scorers.prefix(3)),
            injuredPlayers: season.roster(team.id).filter { $0.injuryState > 0 }
        )
    }

    private static func percent(_ made: Int, _ attempted: Int) -> Double {
        attempted == 0 ? 0 : Double(made) * 100 / Double(attempted)
    }

    private struct Totals {
        var made = 0
        var attempted = 0
        var threeMade = 0
        var threeAttempted = 0
        var rebounds = 0
        var assists = 0
        var turnovers = 0
    }
}
