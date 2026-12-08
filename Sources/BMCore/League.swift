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
    public let championCoachID: Int?
    public let playerLines: [SeasonPlayerLine]
    public let awards: SeasonAwards?
    public let summary: SeasonSummary?
    public let transitionReport: SeasonTransitionReport?

    public init(
        startYear: Int,
        userTeamID: Int,
        records: [TeamRecord],
        salaryCap: Int,
        injuryLog: [InjuryRecord],
        champion: Int?,
        championCoachID: Int? = nil,
        playerLines: [SeasonPlayerLine],
        awards: SeasonAwards? = nil,
        summary: SeasonSummary? = nil,
        transitionReport: SeasonTransitionReport? = nil
    ) {
        self.startYear = startYear
        self.userTeamID = userTeamID
        self.records = records
        self.salaryCap = salaryCap
        self.injuryLog = injuryLog
        self.champion = champion
        self.championCoachID = championCoachID
        self.playerLines = playerLines
        self.awards = awards
        self.summary = summary
        self.transitionReport = transitionReport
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
        championCoachID = champion.flatMap { cid in
            season.coaches.first { $0.teamID == cid && !$0.retired }?.id
        }
        awards = season.awards
        summary = season.summary
        transitionReport = season.seasonTransitionReport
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
        if let foundingYear = history.first?.startYear {
            self.season.foundingYear = foundingYear
        }
    }

    public mutating func startNextSeason() throws {
        guard season.phase == .complete else { throw GameError.seasonNotFinished }
        var endingSeason = season
        endingSeason.finalizeAwardsIfNeeded()
        endingSeason.processOctoberTransitionCleanup()
        let archive = SeasonArchive(season: endingSeason)
        let nextSeason = try Season(rollingOver: endingSeason)
        history.append(archive)
        season = nextSeason
    }

    private enum CodingKeys: String, CodingKey {
        case season, history
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        var decodedSeason = try container.decode(Season.self, forKey: .season)
        history = try container.decodeIfPresent([SeasonArchive].self, forKey: .history) ?? []
        if let foundingYear = history.first?.startYear {
            decodedSeason.foundingYear = foundingYear
        }
        season = decodedSeason
    }
}
