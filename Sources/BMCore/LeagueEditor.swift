import Foundation

public enum LeagueDifficulty: String, Codable, CaseIterable, Equatable, Sendable, Identifiable {
    case casual
    case standard
    case manager

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .casual: "休闲"
        case .standard: "标准"
        case .manager: "经理"
        }
    }

    public var summary: String {
        switch self {
        case .casual: "交易友好 +8%，签约要价 -6%，伤病率 -25%"
        case .standard: "原版默认平衡数值"
        case .manager: "AI 交易门槛 +8%，签约要价 +6%"
        }
    }

    /// Multiplier applied to AI trade acceptance threshold (> 1.0 makes AI tougher).
    public var tradeThresholdMultiplier: Double {
        switch self {
        case .casual: 0.92
        case .standard: 1.0
        case .manager: 1.08
        }
    }

    /// Multiplier applied to player contract / FA salary ask.
    public var contractAskMultiplier: Double {
        switch self {
        case .casual: 0.94
        case .standard: 1.0
        case .manager: 1.06
        }
    }

    func contractAsk(_ base: Int) -> Int {
        Int((Double(base) * contractAskMultiplier).rounded())
    }

    public var injuryChanceMultiplier: Double {
        switch self {
        case .casual: 0.75
        case .standard: 1.0
        case .manager: 1.0
        }
    }
}

public struct NewLeagueOptions: Codable, Equatable, Sendable {
    public static let minSalaryCap = 120_000_000
    public static let maxSalaryCap = 250_000_000
    public static let defaultSalaryCap = 155_000_000

    public var userTeamID: Int
    public var scenarioID: String
    public var autoHistoricalDrafts: Bool?
    public var difficulty: LeagueDifficulty
    public var initialSalaryCap: Int
    public var injuriesEnabled: Bool
    public var staminaEnabled: Bool
    public var seed: UInt64

    public init(
        userTeamID: Int = 1,
        scenarioID: String = EraScenarioCatalog.defaultScenarioID,
        autoHistoricalDrafts: Bool? = nil,
        difficulty: LeagueDifficulty = .standard,
        initialSalaryCap: Int = NewLeagueOptions.defaultSalaryCap,
        injuriesEnabled: Bool = true,
        staminaEnabled: Bool = true,
        seed: UInt64 = UInt64(Date().timeIntervalSince1970)
    ) {
        self.userTeamID = userTeamID
        self.scenarioID = scenarioID
        self.autoHistoricalDrafts = autoHistoricalDrafts
        self.difficulty = difficulty
        self.initialSalaryCap = min(max(initialSalaryCap, Self.minSalaryCap), Self.maxSalaryCap)
        self.injuriesEnabled = injuriesEnabled
        self.staminaEnabled = staminaEnabled
        self.seed = seed == 0 ? 2027 : seed
    }
}

public struct TeamEditDraft: Equatable, Sendable {
    public let teamID: Int
    public var city: String
    public var name: String
    public var code: String
    public var conference: Conference

    public init(teamID: Int, city: String, name: String, code: String, conference: Conference) {
        self.teamID = teamID
        self.city = city
        self.name = name
        self.code = code
        self.conference = conference
    }

    public init(team: Team) {
        self.teamID = team.id
        self.city = team.city
        self.name = team.name
        self.code = team.code
        self.conference = team.conference
    }
}

public enum LeaguePayrollSort: String, CaseIterable, Equatable, Sendable, Identifiable {
    case payroll
    case capRoom
    case avgRating
    case expiring

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .payroll: "总薪资"
        case .capRoom: "帽下空间"
        case .avgRating: "队均综评"
        case .expiring: "到期人数"
        }
    }
}

public struct LeaguePayrollRow: Identifiable, Sendable {
    public let team: Team
    public let payroll: Int
    public let capRoom: Int
    public let hardCapRoom: Int
    public let avgRating: Int
    public let rosterCount: Int
    public let expiringCount: Int
    public let topPlayers: [Player]
    public let isUserTeam: Bool

    public var id: Int { team.id }
    public var isOverCap: Bool { capRoom < 0 }
    public var isNearHardCap: Bool { hardCapRoom <= 15_000_000 }
}

public struct LeaguePayrollOverview: Sendable {
    public let salaryCap: Int
    public let hardCap: Int
    public let midLevelException: Int
    public let averagePayroll: Int
    public let overCapCount: Int
    public let rows: [LeaguePayrollRow]
}

public extension Season {
    init(roster: Roster, options: NewLeagueOptions, startYear: Int? = nil) throws {
        let scenario = EraScenarioCatalog.scenario(id: options.scenarioID)
        let effectiveStartYear = startYear ?? scenario.startYear
        try self.init(roster: roster, userTeamID: options.userTeamID, seed: options.seed, startYear: effectiveStartYear)
        self.scenarioID = scenario.id
        self.autoHistoricalDrafts = options.autoHistoricalDrafts ?? scenario.defaultAutoHistoricalDrafts
        self.difficulty = options.difficulty
        self.injuriesEnabled = options.injuriesEnabled
        self.staminaEnabled = options.staminaEnabled
        self.setSalaryCap(options.initialSalaryCap)
        if self.autoHistoricalDrafts {
            self.applyAutoHistoricalDraftClass(for: effectiveStartYear + 1, seed: options.seed)
        }
    }

    mutating func setDifficulty(_ difficulty: LeagueDifficulty) {
        self.difficulty = difficulty
    }

    mutating func setSalaryCap(_ cap: Int) {
        let clamped = min(max(cap, NewLeagueOptions.minSalaryCap), max(salaryCap, NewLeagueOptions.maxSalaryCap))
        salaryIndex = Double(clamped) / Double(SalaryRules.baseCap)
    }

    mutating func updateTeam(_ draft: TeamEditDraft) throws {
        guard let idx = teams.firstIndex(where: { $0.id == draft.teamID }) else {
            throw GameError.rosterUnavailable
        }
        let trimmedCity = draft.city.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawCode = draft.code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let cleanedCode = String(rawCode.prefix(4))
        guard !trimmedCity.isEmpty, !trimmedName.isEmpty, !cleanedCode.isEmpty else {
            throw GameError.invalidTrade
        }
        try setConference(draft.conference, at: idx)
        teams[idx].city = trimmedCity
        teams[idx].name = trimmedName
        teams[idx].code = cleanedCode
    }

    private mutating func setConference(_ conference: Conference, at index: Int) throws {
        let source = teams[index].conference
        guard source != conference else { return }
        guard teams.filter({ $0.conference == source }).count > 10 else {
            throw GameError.conferenceMinimum
        }
        teams[index].conference = conference
    }

    mutating func resetTeamToDefault(_ teamID: Int) throws {
        let bundled = try Roster.bundled()
        guard let original = bundled.teams.first(where: { $0.id == teamID }),
              let idx = teams.firstIndex(where: { $0.id == teamID }) else {
            throw GameError.rosterUnavailable
        }
        try setConference(original.conference, at: idx)
        teams[idx].city = original.city
        teams[idx].name = original.name
        teams[idx].code = original.code
    }

    mutating func switchUserTeam(to teamID: Int) throws {
        guard teams.contains(where: { $0.id == teamID }) else {
            throw GameError.rosterUnavailable
        }
        guard teamID != userTeamID else { return }
        userTeamID = teamID
        teamCoachPlan = nil
        trainingPlans = [:]
        if rotations[teamID] == nil || !validRotation(rotation(teamID), for: teamID) {
            rotations[teamID] = Self.autoRotation(for: roster(teamID))
        }
    }

    func teamAverageRating(_ teamID: Int) -> Int {
        let top = roster(teamID).sorted { $0.rating > $1.rating }.prefix(8)
        guard !top.isEmpty else { return 0 }
        let sum = top.reduce(0) { $0 + $1.rating }
        return Int((Double(sum) / Double(top.count)).rounded())
    }

    func teamTierLabel(_ teamID: Int) -> String {
        let avg = teamAverageRating(teamID)
        if avg >= 83 { return "争冠" }
        if avg >= 79 { return "季后赛" }
        return "重建"
    }

    func leaguePayrollOverview(
        sort: LeaguePayrollSort = .payroll,
        ascending: Bool = false
    ) -> LeaguePayrollOverview {
        let cap = salaryCap
        let hard = hardCap
        var rows: [LeaguePayrollRow] = teams.map { team in
            let squad = roster(team.id)
            let pay = payroll(team.id)
            let expiring = squad.filter { $0.contractYears <= 1 }.count
            let top = Array(squad.sorted { $0.salary > $1.salary }.prefix(3))
            return LeaguePayrollRow(
                team: team,
                payroll: pay,
                capRoom: cap - pay,
                hardCapRoom: hard - pay,
                avgRating: teamAverageRating(team.id),
                rosterCount: squad.count,
                expiringCount: expiring,
                topPlayers: top,
                isUserTeam: team.id == userTeamID
            )
        }

        rows.sort { lhs, rhs in
            let cmp: Bool
            switch sort {
            case .payroll:
                cmp = lhs.payroll == rhs.payroll ? lhs.team.id < rhs.team.id : (ascending ? lhs.payroll < rhs.payroll : lhs.payroll > rhs.payroll)
            case .capRoom:
                cmp = lhs.capRoom == rhs.capRoom ? lhs.team.id < rhs.team.id : (ascending ? lhs.capRoom < rhs.capRoom : lhs.capRoom > rhs.capRoom)
            case .avgRating:
                cmp = lhs.avgRating == rhs.avgRating ? lhs.team.id < rhs.team.id : (ascending ? lhs.avgRating < rhs.avgRating : lhs.avgRating > rhs.avgRating)
            case .expiring:
                cmp = lhs.expiringCount == rhs.expiringCount ? lhs.team.id < rhs.team.id : (ascending ? lhs.expiringCount < rhs.expiringCount : lhs.expiringCount > rhs.expiringCount)
            }
            return cmp
        }

        let avgPay = rows.isEmpty ? 0 : rows.reduce(0) { $0 + $1.payroll } / rows.count
        let overCount = rows.filter { $0.payroll > cap }.count
        return LeaguePayrollOverview(
            salaryCap: cap,
            hardCap: hard,
            midLevelException: midLevelExceptionAmount,
            averagePayroll: avgPay,
            overCapCount: overCount,
            rows: rows
        )
    }
}
