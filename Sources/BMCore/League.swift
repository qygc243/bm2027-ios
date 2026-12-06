import Foundation

public struct SeasonPlayerLine: Codable, Sendable {
    public let playerID: Int
    public let teamID: Int
    public let totals: PlayerSeasonTotals

    public init(playerID: Int, teamID: Int, totals: PlayerSeasonTotals) {
        self.playerID = playerID
        self.teamID = teamID
        self.totals = totals
    }
}

public struct SeasonArchive: Codable, Sendable {
    public let startYear: Int
    public let userTeamID: Int
    public let records: [TeamRecord]
    public let salaryCap: Int
    public let injuryLog: [InjuryRecord]
    public let champion: Int?
    public let playerLines: [SeasonPlayerLine]

    public init(
        startYear: Int,
        userTeamID: Int,
        records: [TeamRecord],
        salaryCap: Int,
        injuryLog: [InjuryRecord],
        champion: Int?,
        playerLines: [SeasonPlayerLine]
    ) {
        self.startYear = startYear
        self.userTeamID = userTeamID
        self.records = records
        self.salaryCap = salaryCap
        self.injuryLog = injuryLog
        self.champion = champion
        self.playerLines = playerLines
    }

    init(season: Season) {
        let playedLines = season.results.flatMap { result in
            (result.home.players + result.away.players).filter { $0.minutes > 0 }
        }
        let linesByPlayer = Dictionary(grouping: playedLines, by: \.playerID)
        startYear = season.leagueCalendar.startYear
        userTeamID = season.userTeamID
        records = season.records.values.sorted { $0.teamID < $1.teamID }
        salaryCap = season.salaryCap
        injuryLog = season.injuryLog
        champion = season.postseason?.championID
        playerLines = season.players.sorted { $0.id < $1.id }.map { player in
            SeasonPlayerLine(
                playerID: player.id,
                teamID: player.teamID,
                totals: PlayerSeasonTotals(lines: linesByPlayer[player.id, default: []])
            )
        }
    }
}

public struct League: Codable, Sendable {
    public var season: Season
    public private(set) var history: [SeasonArchive]

    public init(season: Season, history: [SeasonArchive] = []) {
        self.season = season
        self.history = history
    }

    public mutating func startNextSeason() throws {
        guard season.phase == .complete else { throw GameError.seasonNotFinished }
        let archive = SeasonArchive(season: season)
        let nextSeason = Season(rollingOver: season)
        history.append(archive)
        season = nextSeason
    }
}
