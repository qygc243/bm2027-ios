import Foundation

public enum Conference: String, Codable, Sendable {
    case east, west
}

public enum Position: Int, Codable, CaseIterable, Equatable, Hashable, Sendable {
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
    public internal(set) var code: String
    public internal(set) var city: String
    public internal(set) var name: String
    public internal(set) var conference: Conference
    public let division: Int

    public init(id: Int, code: String, city: String, name: String, conference: Conference, division: Int) {
        self.id = id
        self.code = code
        self.city = city
        self.name = name
        self.conference = conference
        self.division = division
    }
}

public struct PlayerHonors: Codable, Sendable {
    public internal(set) var allStars: Int
    public internal(set) var allStarsMvps: Int
    public internal(set) var allTeam1: Int
    public internal(set) var allTeam2: Int
    public internal(set) var allTeam3: Int
    public internal(set) var best3ptsers: Int
    public internal(set) var bestBlockers: Int
    public internal(set) var bestPassers: Int
    public internal(set) var bestRebounders: Int
    public internal(set) var bestRookie: Int
    public internal(set) var bestScorers: Int
    public internal(set) var bestStealers: Int
    public internal(set) var defTeam1: Int
    public internal(set) var defTeam2: Int
    public internal(set) var defTeam3: Int
    public internal(set) var dpoy: Int
    public internal(set) var fmvps: Int
    public internal(set) var mvps: Int
    public internal(set) var rings: Int
    public internal(set) var sixmans: Int
}

public struct Player: Codable, Identifiable, Sendable {
    public private(set) var id: Int
    public internal(set) var teamID: Int
    public internal(set) var name: String
    public internal(set) var englishName: String
    public internal(set) var position: Position
    public internal(set) var secondaryPosition: Position?
    public internal(set) var rating: Int
    public internal(set) var age: Int
    public internal(set) var salary: Int
    public internal(set) var contractYears: Int
    public internal(set) var passing: Int
    public internal(set) var rebounding: Int
    public internal(set) var perimeter: Int
    public internal(set) var interior: Int
    public internal(set) var outsideTendency: Int
    public internal(set) var potential: Int
    public internal(set) var midRange: Int
    public internal(set) var physique: Int
    public internal(set) var block: Int
    public internal(set) var steal: Int
    public internal(set) var insideTendency: Int
    public internal(set) var midRangeTendency: Int
    public internal(set) var offense: Int
    public internal(set) var defense: Int
    public internal(set) var yearsLeague: Int
    public internal(set) var loyalty: Int
    public internal(set) var draft: Int
    public let height: Int
    public let weight: Int
    public let nationality: String
    public internal(set) var injuryState: Int
    public internal(set) var energy: Int = 99
    public internal(set) var honors: PlayerHonors
    public internal(set) var pendingContract: PendingContract? = nil
    public internal(set) var retired = false
    public internal(set) var retiredYear: Int?
    public internal(set) var hallOfFameYear: Int?
    public internal(set) var hallOfFameScore: Int?
    public internal(set) var experience = 0
    public internal(set) var imageID: Int? = nil

    private enum CodingKeys: String, CodingKey {
        case id, teamID, name, englishName, position, secondaryPosition, rating, age, salary, contractYears
        case passing, rebounding, perimeter, interior, outsideTendency, potential, midRange = "freeThrow", physique
        case block, steal, insideTendency, midRangeTendency = "freeThrowTendency", offense, defense, yearsLeague, draft
        case height, weight, nationality, injuryState, energy, honors, loyalty, pendingContract
        case retired, retiredYear, hallOfFameYear, hallOfFameScore, experience, imageID
    }

    public static func defaultLoyalty(id: Int) -> Int { 2 + id % 3 }
}

extension Player {
    func assigningDraftID(_ id: Int) -> Player {
        var copy = self
        copy.id = id
        return copy
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        teamID = try container.decode(Int.self, forKey: .teamID)
        name = try container.decode(String.self, forKey: .name)
        englishName = try container.decode(String.self, forKey: .englishName)
        position = try container.decode(Position.self, forKey: .position)
        secondaryPosition = try container.decodeIfPresent(Position.self, forKey: .secondaryPosition)
        rating = try container.decode(Int.self, forKey: .rating)
        age = try container.decode(Int.self, forKey: .age)
        salary = try container.decode(Int.self, forKey: .salary)
        contractYears = try container.decode(Int.self, forKey: .contractYears)
        passing = try container.decode(Int.self, forKey: .passing)
        rebounding = try container.decode(Int.self, forKey: .rebounding)
        perimeter = try container.decode(Int.self, forKey: .perimeter)
        interior = try container.decode(Int.self, forKey: .interior)
        outsideTendency = try container.decode(Int.self, forKey: .outsideTendency)
        potential = try container.decode(Int.self, forKey: .potential)
        midRange = try container.decode(Int.self, forKey: .midRange)
        physique = try container.decode(Int.self, forKey: .physique)
        block = try container.decode(Int.self, forKey: .block)
        steal = try container.decode(Int.self, forKey: .steal)
        insideTendency = try container.decode(Int.self, forKey: .insideTendency)
        midRangeTendency = try container.decode(Int.self, forKey: .midRangeTendency)
        offense = try container.decode(Int.self, forKey: .offense)
        defense = try container.decode(Int.self, forKey: .defense)
        yearsLeague = try container.decode(Int.self, forKey: .yearsLeague)
        loyalty = try container.decodeIfPresent(Int.self, forKey: .loyalty) ?? Self.defaultLoyalty(id: id)
        draft = try container.decode(Int.self, forKey: .draft)
        height = try container.decode(Int.self, forKey: .height)
        weight = try container.decode(Int.self, forKey: .weight)
        nationality = try container.decode(String.self, forKey: .nationality)
        injuryState = try container.decode(Int.self, forKey: .injuryState)
        energy = min(100, max(0, try container.decodeIfPresent(Int.self, forKey: .energy) ?? 99))
        honors = try container.decode(PlayerHonors.self, forKey: .honors)
        pendingContract = try container.decodeIfPresent(PendingContract.self, forKey: .pendingContract)
        retired = try container.decodeIfPresent(Bool.self, forKey: .retired) ?? false
        retiredYear = try container.decodeIfPresent(Int.self, forKey: .retiredYear)
        hallOfFameYear = try container.decodeIfPresent(Int.self, forKey: .hallOfFameYear)
        hallOfFameScore = try container.decodeIfPresent(Int.self, forKey: .hallOfFameScore)
        experience = try container.decodeIfPresent(Int.self, forKey: .experience) ?? 0
        imageID = try container.decodeIfPresent(Int.self, forKey: .imageID)
    }
}

public struct PlayerEdit: Codable, Equatable, Sendable {
    public var name: String
    public var englishName: String
    public var position: Position
    public var secondaryPosition: Position?
    public var age: Int
    public var potential: Int
    public var loyalty: Int
    public var yearsLeague: Int
    public var salary: Int
    public var contractYears: Int
    public var injuryState: Int
    public var energy: Int
    public var skills: PlayerSkills

    public init(_ player: Player) {
        name = player.name
        englishName = player.englishName
        position = player.position
        secondaryPosition = player.secondaryPosition
        age = player.age
        potential = player.potential
        loyalty = player.loyalty
        yearsLeague = player.yearsLeague
        salary = player.salary
        contractYears = player.contractYears
        injuryState = player.injuryState
        energy = player.energy
        skills = player.skills
    }
}

public struct InjuryRecord: Codable, Equatable, Sendable {
    public let playerID: Int
    public let teamID: Int
    public let date: Date
    public let days: Int
}

public struct Coach: Codable, Identifiable, Sendable {
    public let id: Int
    public let name: String
    public let englishName: String
    public internal(set) var teamID: Int
    public internal(set) var age: Int
    public internal(set) var contractYears: Int
    public internal(set) var salary: Int
    public internal(set) var pendingContract: PendingContract? = nil
    public internal(set) var techLevel: Int
    public internal(set) var techDev: Int
    public internal(set) var shotInsideBase: Int
    public internal(set) var shotThreeBase: Int
    public internal(set) var offenseBase: Int
    public internal(set) var defenseBase: Int
    public let loyalty: Int
    public internal(set) var yearsCoached: Int
    public internal(set) var retired = false
}

extension Coach {
    private enum CodingKeys: String, CodingKey {
        case id, name, englishName, teamID, age, contractYears, salary, pendingContract
        case techLevel, techDev, shotInsideBase, shotThreeBase, offenseBase, defenseBase
        case loyalty, yearsCoached, retired
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        englishName = try container.decode(String.self, forKey: .englishName)
        teamID = try container.decode(Int.self, forKey: .teamID)
        age = try container.decode(Int.self, forKey: .age)
        contractYears = try container.decode(Int.self, forKey: .contractYears)
        salary = try container.decode(Int.self, forKey: .salary)
        pendingContract = try container.decodeIfPresent(PendingContract.self, forKey: .pendingContract)
        techLevel = try container.decode(Int.self, forKey: .techLevel)
        techDev = try container.decode(Int.self, forKey: .techDev)
        shotInsideBase = try container.decode(Int.self, forKey: .shotInsideBase)
        shotThreeBase = try container.decode(Int.self, forKey: .shotThreeBase)
        offenseBase = try container.decode(Int.self, forKey: .offenseBase)
        defenseBase = try container.decode(Int.self, forKey: .defenseBase)
        loyalty = try container.decode(Int.self, forKey: .loyalty)
        yearsCoached = try container.decode(Int.self, forKey: .yearsCoached)
        retired = try container.decodeIfPresent(Bool.self, forKey: .retired) ?? false
    }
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
    public internal(set) var starter: Bool? = nil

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
    public let playByPlay: [PlayByPlayEvent]
    public var id: Int { fixture.id }
    public var winnerID: Int { home.points > away.points ? home.teamID : away.teamID }
    public var playerOfGame: PlayerLine? {
        let winner = winnerID == home.teamID ? home : away
        return winner.players.max { lhs, rhs in
            4 * lhs.points + 3 * lhs.rebounds + 4 * lhs.assists <
            4 * rhs.points + 3 * rhs.rebounds + 4 * rhs.assists
        }
    }

    public init(fixture: Fixture, home: BoxScore, away: BoxScore, playByPlay: [PlayByPlayEvent] = []) {
        self.fixture = fixture
        self.home = home
        self.away = away
        self.playByPlay = playByPlay
    }

    private enum CodingKeys: String, CodingKey {
        case fixture, home, away, playByPlay
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        fixture = try container.decode(Fixture.self, forKey: .fixture)
        home = try container.decode(BoxScore.self, forKey: .home)
        away = try container.decode(BoxScore.self, forKey: .away)
        playByPlay = try container.decodeIfPresent([PlayByPlayEvent].self, forKey: .playByPlay) ?? []
    }
}

public enum GameError: LocalizedError, Equatable, Sendable {
    case rosterUnavailable, invalidRotation, incompleteLineup, seasonFinished, seasonNotFinished
    case invalidTrade, salaryMismatch, rosterLimit, unsupportedSave, playerNotFound
    case playerNotOnUserTeam, rosterMinimum, freeAgencyUnavailable, invalidTrainingPlan
    case tradeWindowClosed, tradePartnerUnavailable, tradeAssetLimit
    case shortRoster(String)
    case conferenceMinimum
    case draftLocked
    case duplicatePlayerName(String)

    public var errorDescription: String? {
        switch self {
        case .rosterUnavailable: return "无法读取内置名单。"
        case .invalidRotation: return "每个位置需要分配 48 分钟，且不能重复安排球员或位置。"
        case .shortRoster(let name): return "「\(name)」可出场球员不足 5 人，请先通过联盟编辑补齐阵容。"
        case .conferenceMinimum: return "为保证附加赛正常进行，东、西部各需至少 10 支球队。请先从另一分区调入一支球队。"
        case .incompleteLineup: return "首发阵容未满 5 人，请先完成排阵。"
        case .seasonFinished: return "赛季已结束。"
        case .seasonNotFinished: return "本赛季还没结束。"
        case .invalidTrade: return "交易双方各至少要有一项资产。"
        case .salaryMismatch: return "报价未通过游戏内薪资匹配。"
        case .rosterLimit: return "交易后球队人数不符合规则。"
        case .unsupportedSave: return "存档版本不受支持。"
        case .playerNotFound: return "找不到这名球员。"
        case .playerNotOnUserTeam: return "只能处理自己球队的球员。"
        case .rosterMinimum: return "常规赛阵容不能少于 13 人。"
        case .freeAgencyUnavailable: return "当前日期无法进行这项自由市场操作。"
        case .invalidTrainingPlan: return "自定义训练需要选择 1 至 3 项不同技能。"
        case .tradeWindowClosed: return "现在不在交易窗口内。"
        case .tradePartnerUnavailable: return "对方暂停谈判，耐心恢复后再来。"
        case .tradeAssetLimit: return "每方最多 5 名球员、4 个选秀权。"
        case .draftLocked: return "选秀已开始，不能再调整本届名单。"
        case .duplicatePlayerName(let name): return "「\(name)」已在当前存档中，不能重复添加。"
        }
    }
}
