import Foundation

public struct PlayerSeasonTotals: Codable, Equatable, Sendable {
    public let games: Int
    public let starts: Int
    public let minutes: Int
    public let points: Int
    public let insideMade: Int
    public let insideAttempted: Int
    public let midMade: Int
    public let midAttempted: Int
    public let threeMade: Int
    public let threeAttempted: Int
    public let freeThrowsMade: Int
    public let freeThrowsAttempted: Int
    public let offensiveRebounds: Int
    public let defensiveRebounds: Int
    public let assists: Int
    public let steals: Int
    public let blocks: Int
    public let turnovers: Int
    public let fouls: Int

    public var rebounds: Int { offensiveRebounds + defensiveRebounds }
    public var made: Int { insideMade + midMade + threeMade }
    public var attempted: Int { insideAttempted + midAttempted + threeAttempted }
    public var trueShooting: Double? {
        let attempts = Double(attempted) + 0.44 * Double(freeThrowsAttempted)
        guard attempts > 0 else { return nil }
        return Double(points) / (2 * attempts)
    }

    public init(
        games: Int = 0,
        starts: Int = 0,
        minutes: Int = 0,
        points: Int = 0,
        insideMade: Int = 0,
        insideAttempted: Int = 0,
        midMade: Int = 0,
        midAttempted: Int = 0,
        threeMade: Int = 0,
        threeAttempted: Int = 0,
        freeThrowsMade: Int = 0,
        freeThrowsAttempted: Int = 0,
        offensiveRebounds: Int = 0,
        defensiveRebounds: Int = 0,
        assists: Int = 0,
        steals: Int = 0,
        blocks: Int = 0,
        turnovers: Int = 0,
        fouls: Int = 0
    ) {
        self.games = games
        self.starts = starts
        self.minutes = minutes
        self.points = points
        self.insideMade = insideMade
        self.insideAttempted = insideAttempted
        self.midMade = midMade
        self.midAttempted = midAttempted
        self.threeMade = threeMade
        self.threeAttempted = threeAttempted
        self.freeThrowsMade = freeThrowsMade
        self.freeThrowsAttempted = freeThrowsAttempted
        self.offensiveRebounds = offensiveRebounds
        self.defensiveRebounds = defensiveRebounds
        self.assists = assists
        self.steals = steals
        self.blocks = blocks
        self.turnovers = turnovers
        self.fouls = fouls
    }

    public static func sum(_ list: [PlayerSeasonTotals]) -> PlayerSeasonTotals {
        PlayerSeasonTotals(
            games: list.reduce(0) { $0 + $1.games },
            starts: list.reduce(0) { $0 + $1.starts },
            minutes: list.reduce(0) { $0 + $1.minutes },
            points: list.reduce(0) { $0 + $1.points },
            insideMade: list.reduce(0) { $0 + $1.insideMade },
            insideAttempted: list.reduce(0) { $0 + $1.insideAttempted },
            midMade: list.reduce(0) { $0 + $1.midMade },
            midAttempted: list.reduce(0) { $0 + $1.midAttempted },
            threeMade: list.reduce(0) { $0 + $1.threeMade },
            threeAttempted: list.reduce(0) { $0 + $1.threeAttempted },
            freeThrowsMade: list.reduce(0) { $0 + $1.freeThrowsMade },
            freeThrowsAttempted: list.reduce(0) { $0 + $1.freeThrowsAttempted },
            offensiveRebounds: list.reduce(0) { $0 + $1.offensiveRebounds },
            defensiveRebounds: list.reduce(0) { $0 + $1.defensiveRebounds },
            assists: list.reduce(0) { $0 + $1.assists },
            steals: list.reduce(0) { $0 + $1.steals },
            blocks: list.reduce(0) { $0 + $1.blocks },
            turnovers: list.reduce(0) { $0 + $1.turnovers },
            fouls: list.reduce(0) { $0 + $1.fouls }
        )
    }

    init(lines: [PlayerLine]) {
        games = lines.count
        starts = lines.filter { $0.starter == true }.count
        minutes = lines.reduce(0) { $0 + $1.minutes }
        points = lines.reduce(0) { $0 + $1.points }
        insideMade = lines.reduce(0) { $0 + $1.insideMade }
        insideAttempted = lines.reduce(0) { $0 + $1.insideAttempted }
        midMade = lines.reduce(0) { $0 + $1.midMade }
        midAttempted = lines.reduce(0) { $0 + $1.midAttempted }
        threeMade = lines.reduce(0) { $0 + $1.threeMade }
        threeAttempted = lines.reduce(0) { $0 + $1.threeAttempted }
        freeThrowsMade = lines.reduce(0) { $0 + $1.freeThrowsMade }
        freeThrowsAttempted = lines.reduce(0) { $0 + $1.freeThrowsAttempted }
        offensiveRebounds = lines.reduce(0) { $0 + $1.offensiveRebounds }
        defensiveRebounds = lines.reduce(0) { $0 + $1.defensiveRebounds }
        assists = lines.reduce(0) { $0 + $1.assists }
        steals = lines.reduce(0) { $0 + $1.steals }
        blocks = lines.reduce(0) { $0 + $1.blocks }
        turnovers = lines.reduce(0) { $0 + $1.turnovers }
        fouls = lines.reduce(0) { $0 + $1.fouls }
    }
}

public struct PlayerGameLogEntry: Identifiable, Sendable {
    public let result: GameResult
    public let teamID: Int
    public let line: PlayerLine?
    public let roundLabel: String?

    init(result: GameResult, teamID: Int, line: PlayerLine?, roundLabel: String? = nil) {
        self.result = result
        self.teamID = teamID
        self.line = line
        self.roundLabel = roundLabel
    }

    public var id: Int { result.id }
    public var opponentID: Int { result.fixture.opponent(of: teamID) }
    public var isHome: Bool { result.fixture.homeID == teamID }
    public var won: Bool { result.winnerID == teamID }
    public var teamPoints: Int { result.home.teamID == teamID ? result.home.points : result.away.points }
    public var opponentPoints: Int { result.home.teamID == teamID ? result.away.points : result.home.points }
}

public struct PlayerProfile: Sendable {
    public let player: Player
    public let totals: PlayerSeasonTotals
    public let gameLog: [PlayerGameLogEntry]
    public let postseasonTotals: PlayerSeasonTotals
    public let postseasonGameLog: [PlayerGameLogEntry]
    public let injuries: [InjuryRecord]
}

public enum PotentialGrade {
    public static func label(for potential: Int) -> String {
        switch potential {
        case 11...: "S+"
        case 10: "S"
        case 8...9: "A"
        case 7: "B"
        case 6: "C"
        case 5: "D"
        default: "E"
        }
    }
}

public enum CoachSkillGrade {
    public static func label(for value: Int) -> String {
        switch value {
        case 3...: "S+"
        case 2: "S"
        case 1: "A"
        case 0: "B"
        case -1: "C"
        case -2: "D"
        default: "E"
        }
    }
}

public enum LoyaltyGrade {
    public static func label(for loyalty: Int) -> String {
        switch loyalty {
        case 6...: "S+"
        case 5: "S"
        case 4: "A"
        case 3: "B"
        case 2: "C"
        case 1: "D"
        default: "E"
        }
    }
}

public enum PlayerDraft {
    public static func label(for draft: Int) -> String {
        guard draft > 0 else { return "—" }
        let year = draft / 100
        let pick = draft % 100
        return pick == 0 ? "\(year) · 落选" : "\(year) · 第 \(pick) 顺位"
    }
}

public extension PlayerHonors {
    var entries: [(title: String, count: Int, major: Bool)] {
        [
            ("总冠军", rings, true),
            ("MVP", mvps, true),
            ("FMVP", fmvps, true),
            ("全明星", allStars, false),
            ("全明星 MVP", allStarsMvps, false),
            ("最佳一阵", allTeam1, false),
            ("最佳二阵", allTeam2, false),
            ("最佳三阵", allTeam3, false),
            ("防守一阵", defTeam1, false),
            ("防守二阵", defTeam2, false),
            ("防守三阵", defTeam3, false),
            ("最佳防守球员", dpoy, false),
            ("最佳第六人", sixmans, false),
            ("得分王", bestScorers, false),
            ("篮板王", bestRebounders, false),
            ("助攻王", bestPassers, false),
            ("抢断王", bestStealers, false),
            ("盖帽王", bestBlockers, false),
            ("三分王", best3ptsers, false),
            ("最佳新秀", bestRookie, false)
        ]
        .filter { $0.count > 0 }
    }
}

public extension Season {
    func playerProfile(_ playerID: Int) -> PlayerProfile? {
        guard let player = players.first(where: { $0.id == playerID }) else { return nil }

        var playedEntries: [PlayerGameLogEntry] = []
        for result in results {
            for box in [result.home, result.away] {
                guard let line = box.players.first(where: { $0.playerID == playerID && $0.minutes > 0 }) else {
                    continue
                }
                playedEntries.append(PlayerGameLogEntry(result: result, teamID: box.teamID, line: line))
            }
        }

        let playedIDs = Set(playedEntries.map(\.id))
        var gameLog = playedEntries
        var loggedIDs = playedIDs
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!

        for injury in injuryLog where injury.playerID == playerID {
            guard let endDate = utc.date(byAdding: .day, value: injury.days, to: injury.date) else { continue }
            for result in results where result.fixture.includes(injury.teamID)
                && result.fixture.date >= injury.date
                && result.fixture.date < endDate
                && !loggedIDs.contains(result.id) {
                let played = [result.home, result.away].contains { box in
                    box.players.contains { $0.playerID == playerID && $0.minutes > 0 }
                }
                guard !played else { continue }
                gameLog.append(PlayerGameLogEntry(result: result, teamID: injury.teamID, line: nil))
                loggedIDs.insert(result.id)
            }
        }

        gameLog.sort {
            if $0.result.fixture.date != $1.result.fixture.date {
                return $0.result.fixture.date > $1.result.fixture.date
            }
            return $0.id > $1.id
        }

        let totals = PlayerSeasonTotals(lines: playedEntries.compactMap(\.line))
        var postseasonPlayedEntries: [PlayerGameLogEntry] = []
        for result in postseasonResults {
            for box in [result.home, result.away] {
                guard let line = box.players.first(where: { $0.playerID == playerID && $0.minutes > 0 }) else {
                    continue
                }
                postseasonPlayedEntries.append(PlayerGameLogEntry(
                    result: result,
                    teamID: box.teamID,
                    line: line,
                    roundLabel: postseasonRoundLabel(for: result.fixture)
                ))
            }
        }
        let postseasonPlayedIDs = Set(postseasonPlayedEntries.map(\.id))
        var postseasonGameLog = postseasonPlayedEntries
        var loggedPostseasonIDs = postseasonPlayedIDs
        for injury in injuryLog where injury.playerID == playerID {
            guard let endDate = utc.date(byAdding: .day, value: injury.days, to: injury.date) else { continue }
            for result in postseasonResults where result.fixture.includes(injury.teamID)
                && result.fixture.date >= injury.date
                && result.fixture.date < endDate
                && !loggedPostseasonIDs.contains(result.id) {
                let played = [result.home, result.away].contains { box in
                    box.players.contains { $0.playerID == playerID && $0.minutes > 0 }
                }
                guard !played else { continue }
                postseasonGameLog.append(PlayerGameLogEntry(
                    result: result,
                    teamID: injury.teamID,
                    line: nil,
                    roundLabel: postseasonRoundLabel(for: result.fixture)
                ))
                loggedPostseasonIDs.insert(result.id)
            }
        }
        postseasonGameLog.sort {
            if $0.result.fixture.date != $1.result.fixture.date {
                return $0.result.fixture.date > $1.result.fixture.date
            }
            return $0.id > $1.id
        }
        let injuries = injuryLog.filter { $0.playerID == playerID }.sorted { $0.date > $1.date }

        return PlayerProfile(
            player: player,
            totals: totals,
            gameLog: gameLog,
            postseasonTotals: PlayerSeasonTotals(lines: postseasonPlayedEntries.compactMap(\.line)),
            postseasonGameLog: postseasonGameLog,
            injuries: injuries
        )
    }
}
