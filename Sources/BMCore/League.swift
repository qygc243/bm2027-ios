import Foundation

public struct PlayerSingleGameHighs: Codable, Equatable, Sendable {
    public let points: Int
    public let rebounds: Int
    public let assists: Int
    public let steals: Int
    public let blocks: Int
    public let threeMade: Int

    public init(
        points: Int = 0,
        rebounds: Int = 0,
        assists: Int = 0,
        steals: Int = 0,
        blocks: Int = 0,
        threeMade: Int = 0
    ) {
        self.points = points
        self.rebounds = rebounds
        self.assists = assists
        self.steals = steals
        self.blocks = blocks
        self.threeMade = threeMade
    }

    public init(lines: [PlayerLine]) {
        points = lines.map(\.points).max() ?? 0
        rebounds = lines.map(\.rebounds).max() ?? 0
        assists = lines.map(\.assists).max() ?? 0
        steals = lines.map(\.steals).max() ?? 0
        blocks = lines.map(\.blocks).max() ?? 0
        threeMade = lines.map(\.threeMade).max() ?? 0
    }

    public var hasAny: Bool {
        points > 0 || rebounds > 0 || assists > 0 || steals > 0 || blocks > 0 || threeMade > 0
    }

    public func merged(with other: PlayerSingleGameHighs) -> PlayerSingleGameHighs {
        PlayerSingleGameHighs(
            points: max(points, other.points),
            rebounds: max(rebounds, other.rebounds),
            assists: max(assists, other.assists),
            steals: max(steals, other.steals),
            blocks: max(blocks, other.blocks),
            threeMade: max(threeMade, other.threeMade)
        )
    }
}

public struct SeasonPlayerLine: Codable, Sendable {
    public let playerID: Int
    public let teamID: Int
    public let totals: PlayerSeasonTotals
    public let highs: PlayerSingleGameHighs?

    public init(
        playerID: Int,
        teamID: Int,
        totals: PlayerSeasonTotals,
        highs: PlayerSingleGameHighs? = nil
    ) {
        self.playerID = playerID
        self.teamID = teamID
        self.totals = totals
        self.highs = highs
    }

    private enum CodingKeys: String, CodingKey {
        case playerID, teamID, totals, highs
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        playerID = try container.decode(Int.self, forKey: .playerID)
        teamID = try container.decode(Int.self, forKey: .teamID)
        totals = try container.decode(PlayerSeasonTotals.self, forKey: .totals)
        highs = try container.decodeIfPresent(PlayerSingleGameHighs.self, forKey: .highs)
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
    public let classicGames: [ClassicGame]?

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
        classicGames = nil
    }

    init(season: Season) {
        var linesByPlayer: [Int: [PlayerLine]] = [:]
        var lastTeam: [Int: Int] = [:]
        for result in season.results {
            for side in [result.home, result.away] {
                for line in side.players where line.minutes > 0 {
                    linesByPlayer[line.playerID, default: []].append(line)
                    lastTeam[line.playerID] = side.teamID
                }
            }
        }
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
        classicGames = season.classicGames
        playerLines = season.players.sorted { $0.id < $1.id }.map { player in
            let pLines = linesByPlayer[player.id, default: []]
            return SeasonPlayerLine(
                playerID: player.id,
                teamID: lastTeam[player.id] ?? player.teamID,
                totals: PlayerSeasonTotals(lines: pLines),
                highs: pLines.isEmpty ? nil : PlayerSingleGameHighs(lines: pLines)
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
