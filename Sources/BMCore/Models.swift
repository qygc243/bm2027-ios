import Foundation

public enum Conference: String, Codable, Sendable {
    case east, west
}

public enum Position: Int, Codable, CaseIterable, Sendable {
    case pointGuard = 1, shootingGuard, smallForward, powerForward, center

    public var code: String {
        switch self {
        case .pointGuard: return "PG"
        case .shootingGuard: return "SG"
        case .smallForward: return "SF"
        case .powerForward: return "PF"
        case .center: return "C"
        }
    }
}

public struct Team: Codable, Identifiable, Sendable {
    public let id: Int
    public let code: String
    public let city: String
    public let name: String
    public let conference: Conference
    public let division: Int
}

public struct PlayerHonors: Codable, Sendable {
    public let allStars: Int
    public let allStarsMvps: Int
    public let allTeam1: Int
    public let allTeam2: Int
    public let allTeam3: Int
    public let best3ptsers: Int
    public let bestBlockers: Int
    public let bestPassers: Int
    public let bestRebounders: Int
    public let bestRookie: Int
    public let bestScorers: Int
    public let bestStealers: Int
    public let defTeam1: Int
    public let defTeam2: Int
    public let defTeam3: Int
    public let dpoy: Int
    public let fmvps: Int
    public let mvps: Int
    public let rings: Int
    public let sixmans: Int
}

public struct Player: Codable, Identifiable, Sendable {
    public let id: Int
    public internal(set) var teamID: Int
    public let name: String
    public let englishName: String
    public let position: Position
    public let secondaryPosition: Position?
    public let rating: Int
    public let age: Int
    public let salary: Int
    public let contractYears: Int
    public let passing: Int
    public let rebounding: Int
    public let perimeter: Int
    public let interior: Int
    public let outsideTendency: Int
    public let potential: Int
    public let freeThrow: Int
    public let physique: Int
    public let block: Int
    public let steal: Int
    public let insideTendency: Int
    public let freeThrowTendency: Int
    public let offense: Int
    public let defense: Int
    public let yearsLeague: Int
    public let draft: Int
    public let height: Int
    public let weight: Int
    public let nationality: String
    public let injuryState: Int
    public let honors: PlayerHonors
}

public struct Coach: Codable, Identifiable, Sendable {
    public let id: Int
    public let name: String
    public let englishName: String
    public let teamID: Int
    public let age: Int
    public let contractYears: Int
    public let salary: Int
    public let techLevel: Int
    public let techDev: Int
    public let shotInsideBase: Int
    public let shotThreeBase: Int
    public let offenseBase: Int
    public let defenseBase: Int
    public let loyalty: Int
    public let yearsCoached: Int
}

public struct Roster: Codable, Sendable {
    public let teams: [Team]
    public let players: [Player]
    public let coaches: [Coach]

    public static func bundled() throws -> Roster {
        guard let url = Bundle.module.url(forResource: "rosters", withExtension: "json") else {
            throw GameError.rosterUnavailable
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
}

public struct RotationSlot: Codable, Identifiable, Equatable, Sendable {
    public let playerID: Int
    public let position: Position
    public var minutes: Int
    public let starter: Bool
    public var id: Int { playerID }

    public init(playerID: Int, position: Position, minutes: Int, starter: Bool) {
        self.playerID = playerID
        self.position = position
        self.minutes = minutes
        self.starter = starter
    }
}

public struct Fixture: Codable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let day: Int
    public let homeID: Int
    public let awayID: Int
    public let date: Date

    public func includes(_ teamID: Int) -> Bool { homeID == teamID || awayID == teamID }

    public func opponent(of teamID: Int) -> Int { homeID == teamID ? awayID : homeID }
}

public struct TeamRecord: Codable, Identifiable, Equatable, Sendable {
    public let teamID: Int
    public internal(set) var wins = 0
    public internal(set) var losses = 0
    public internal(set) var pointsFor = 0
    public internal(set) var pointsAgainst = 0

    public var id: Int { teamID }
    public var winRate: Double { wins + losses == 0 ? 0 : Double(wins) / Double(wins + losses) }
    public var differential: Int { pointsFor - pointsAgainst }
}

public struct PlayerLine: Codable, Identifiable, Equatable, Sendable {
    public let playerID: Int
    public let name: String
    public internal(set) var minutes: Int
    public internal(set) var points = 0
    public internal(set) var insideMade = 0
    public internal(set) var insideAttempted = 0
    public internal(set) var midMade = 0
    public internal(set) var midAttempted = 0
    public internal(set) var threeMade = 0
    public internal(set) var threeAttempted = 0
    public internal(set) var freeThrowsMade = 0
    public internal(set) var freeThrowsAttempted = 0
    public internal(set) var offensiveRebounds = 0
    public internal(set) var defensiveRebounds = 0
    public internal(set) var assists = 0
    public internal(set) var steals = 0
    public internal(set) var blocks = 0
    public internal(set) var turnovers = 0
    public internal(set) var fouls = 0

    public var id: Int { playerID }
    public var made: Int { insideMade + midMade + threeMade }
    public var attempted: Int { insideAttempted + midAttempted + threeAttempted }
    public var rebounds: Int { offensiveRebounds + defensiveRebounds }
}

public struct BoxScore: Codable, Equatable, Sendable {
    public let teamID: Int
    public internal(set) var periods: [Int] = []
    public internal(set) var players: [PlayerLine]

    public var points: Int { periods.reduce(0, +) }
    public var minutes: Int { players.reduce(0) { $0 + $1.minutes } }
    public var rebounds: Int { players.reduce(0) { $0 + $1.rebounds } }
    public var insideMade: Int { players.reduce(0) { $0 + $1.insideMade } }
    public var insideAttempted: Int { players.reduce(0) { $0 + $1.insideAttempted } }
    public var midMade: Int { players.reduce(0) { $0 + $1.midMade } }
    public var midAttempted: Int { players.reduce(0) { $0 + $1.midAttempted } }
    public var threeMade: Int { players.reduce(0) { $0 + $1.threeMade } }
    public var threeAttempted: Int { players.reduce(0) { $0 + $1.threeAttempted } }
    public var freeThrowsMade: Int { players.reduce(0) { $0 + $1.freeThrowsMade } }
    public var freeThrowsAttempted: Int { players.reduce(0) { $0 + $1.freeThrowsAttempted } }
    public var offensiveRebounds: Int { players.reduce(0) { $0 + $1.offensiveRebounds } }
    public var defensiveRebounds: Int { players.reduce(0) { $0 + $1.defensiveRebounds } }
    public var assists: Int { players.reduce(0) { $0 + $1.assists } }
    public var steals: Int { players.reduce(0) { $0 + $1.steals } }
    public var blocks: Int { players.reduce(0) { $0 + $1.blocks } }
    public var turnovers: Int { players.reduce(0) { $0 + $1.turnovers } }
    public var fouls: Int { players.reduce(0) { $0 + $1.fouls } }
    public var made: Int { players.reduce(0) { $0 + $1.made } }
    public var attempted: Int { players.reduce(0) { $0 + $1.attempted } }
}

public struct GameResult: Codable, Identifiable, Equatable, Sendable {
    public let fixture: Fixture
    public let home: BoxScore
    public let away: BoxScore
    public var id: Int { fixture.id }
    public var winnerID: Int { home.points > away.points ? home.teamID : away.teamID }
    public var playerOfGame: PlayerLine? {
        let winner = winnerID == home.teamID ? home : away
        return winner.players.max { lhs, rhs in
            4 * lhs.points + 3 * lhs.rebounds + 4 * lhs.assists <
            4 * rhs.points + 3 * rhs.rebounds + 4 * rhs.assists
        }
    }
}

public enum GameError: LocalizedError, Equatable, Sendable {
    case rosterUnavailable, invalidRotation, seasonFinished, invalidTrade, salaryMismatch, unsupportedSave

    public var errorDescription: String? {
        switch self {
        case .rosterUnavailable: return "无法读取内置名单。"
        case .invalidRotation: return "需要五个不同位置的首发球员，全队时间合计 240 分钟；单人最多 48 分钟。"
        case .seasonFinished: return "常规赛已结束。"
        case .invalidTrade: return "请选择双方各至少一名球员，并确保交易后双方均至少有五人。"
        case .salaryMismatch: return "报价未通过游戏内薪资匹配。"
        case .unsupportedSave: return "存档版本不受支持。"
        }
    }
}
