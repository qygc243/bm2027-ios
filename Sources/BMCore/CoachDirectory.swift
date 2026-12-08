import Foundation

public enum CoachDirectoryScope: String, CaseIterable, Hashable, Sendable {
    case all
    case active
    case freeAgent
    case expiring

    public var title: String {
        switch self {
        case .all: return "全部"
        case .active: return "在任主帅"
        case .freeAgent: return "自由教练"
        case .expiring: return "到期合同"
        }
    }

    public var shortTitle: String {
        switch self {
        case .all: return ""
        case .active: return "在任"
        case .freeAgent: return "自由"
        case .expiring: return "到期"
        }
    }
}

public enum CoachSkillFilter: String, CaseIterable, Hashable, Sendable {
    case all
    case aOrAbove
    case sOrAbove

    public var title: String {
        switch self {
        case .all: return "全部"
        case .aOrAbove: return "A 及以上"
        case .sOrAbove: return "S 及以上"
        }
    }

    public var shortTitle: String {
        switch self {
        case .all: return ""
        case .aOrAbove: return "A+"
        case .sOrAbove: return "S+"
        }
    }

    public func matches(_ techLevel: Int) -> Bool {
        switch self {
        case .all: return true
        case .aOrAbove: return techLevel >= 1
        case .sOrAbove: return techLevel >= 2
        }
    }
}

public enum CoachStyleBias: String, CaseIterable, Hashable, Sendable {
    case all
    case offense
    case defense
    case threePoint
    case inside

    public var title: String {
        switch self {
        case .all: return "全部"
        case .offense: return "进攻型"
        case .defense: return "防守型"
        case .threePoint: return "三分流"
        case .inside: return "内线流"
        }
    }

    public func matches(_ coach: Coach) -> Bool {
        switch self {
        case .all:
            return true
        case .offense:
            return coach.offenseBase >= 41 && coach.offenseBase >= coach.defenseBase
        case .defense:
            return coach.defenseBase >= 41 && coach.defenseBase >= coach.offenseBase
        case .threePoint:
            return coach.shotThreeBase >= 42 || (coach.shotThreeBase - coach.shotInsideBase >= 2)
        case .inside:
            return coach.shotInsideBase >= 42 || (coach.shotInsideBase - coach.shotThreeBase >= 2)
        }
    }
}

public enum CoachDirectorySort: String, CaseIterable, Hashable, Sendable {
    case techLevel
    case techDev
    case winPct
    case salary
    case experience
    case age

    public var title: String {
        switch self {
        case .techLevel: return "执教"
        case .techDev: return "培养"
        case .winPct: return "胜率"
        case .salary: return "薪金"
        case .experience: return "资历"
        case .age: return "年龄"
        }
    }

    public var defaultAscending: Bool {
        self == .age
    }
}

public struct CoachDirectoryFilter: Equatable, Sendable {
    public var query: String = ""
    public var scope: CoachDirectoryScope = .all
    public var minSkill: CoachSkillFilter = .all
    public var style: CoachStyleBias = .all

    public init(
        query: String = "",
        scope: CoachDirectoryScope = .all,
        minSkill: CoachSkillFilter = .all,
        style: CoachStyleBias = .all
    ) {
        self.query = query
        self.scope = scope
        self.minSkill = minSkill
        self.style = style
    }

    public var isActive: Bool {
        scope != .all || minSkill != .all || style != .all
    }

    public var activeSummary: String {
        var parts: [String] = []
        if scope != .all { parts.append(scope.shortTitle) }
        if minSkill != .all { parts.append(minSkill.shortTitle) }
        if style != .all { parts.append(style.title) }
        return parts.joined(separator: "·")
    }
}

public struct CoachTacticalMetric: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let value: Int
    public let descriptor: String
    public let normalized: Double
    public let isStrength: Bool
}

public struct CoachDirectoryEntry: Identifiable, Sendable {
    public let coach: Coach
    public let teamCode: String?
    public let teamName: String
    public let isUserTeam: Bool
    public let isFreeAgent: Bool
    public let isExpiring: Bool
    public let wins: Int
    public let losses: Int
    public let winPct: Double?
    public let styleTag: String
    public let detailStyleSummary: String
    public let championships: Int
    public let coyAwards: Int
    public let tacticalMetrics: [CoachTacticalMetric]

    public var id: Int { coach.id }
    public var gamesPlayed: Int { wins + losses }
}

public struct CoachDirectorySummary: Sendable {
    public let totalCount: Int
    public let activeCount: Int
    public let freeAgentCount: Int
}

public extension Coach {
    var primaryStyleTag: String {
        if shotThreeBase >= 42 && shotThreeBase - shotInsideBase >= 2 {
            return "三分流"
        }
        if shotInsideBase >= 42 && shotInsideBase - shotThreeBase >= 2 {
            return "内线流"
        }
        if offenseBase >= 41 && offenseBase - defenseBase >= 2 {
            return "进攻型"
        }
        if defenseBase >= 41 && defenseBase - offenseBase >= 2 {
            return "防守型"
        }
        if shotThreeBase >= 42 {
            return "三分流"
        }
        if shotInsideBase >= 42 {
            return "内线流"
        }
        return "攻守均衡"
    }

    var detailStyleSummary: String {
        var parts: [String] = []
        if offenseBase - defenseBase >= 2 {
            parts.append("进攻")
        } else if defenseBase - offenseBase >= 2 {
            parts.append("防守")
        }
        if shotThreeBase - shotInsideBase >= 2 {
            parts.append("三分流")
        } else if shotInsideBase - shotThreeBase >= 2 {
            parts.append("内线流")
        }
        return parts.isEmpty ? "攻守均衡" : parts.joined(separator: " · ")
    }

    var tacticalMetrics: [CoachTacticalMetric] {
        [
            Self.makeMetric(id: "offense", title: "进攻调度", value: offenseBase),
            Self.makeMetric(id: "defense", title: "防守体系", value: defenseBase),
            Self.makeMetric(id: "inside", title: "内线强攻", value: shotInsideBase),
            Self.makeMetric(id: "three", title: "外线三分", value: shotThreeBase)
        ]
    }

    private static func makeMetric(id: String, title: String, value: Int) -> CoachTacticalMetric {
        let clamped = min(46, max(34, value))
        let normalized = Double(clamped - 33) / 13.0
        let descriptor: String
        let isStrength: Bool
        switch value {
        case 43...:
            descriptor = "极高"
            isStrength = true
        case 41...42:
            descriptor = "强"
            isStrength = true
        case 39...40:
            descriptor = "均衡"
            isStrength = false
        default:
            descriptor = "偏低"
            isStrength = false
        }
        return CoachTacticalMetric(
            id: id,
            title: title,
            value: value,
            descriptor: descriptor,
            normalized: min(1.0, max(0.14, normalized)),
            isStrength: isStrength
        )
    }
}

public extension Season {
    private var visibleCoaches: [Coach] {
        let nonRetired = coaches.filter { !$0.retired }
        let activeKeys = Set(
            nonRetired
                .filter { $0.teamID > 0 }
                .map { "\($0.name)|\($0.englishName.lowercased())" }
        )
        var seenFreeKeys = Set<String>()
        return nonRetired.filter { coach in
            guard coach.teamID == 0 else { return true }
            let key = "\(coach.name)|\(coach.englishName.lowercased())"
            if activeKeys.contains(key) { return false }
            return seenFreeKeys.insert(key).inserted
        }
    }

    func coachDirectorySummary() -> CoachDirectorySummary {
        let active = visibleCoaches
        let freeAgents = active.filter { $0.teamID == 0 }.count
        return CoachDirectorySummary(
            totalCount: active.count,
            activeCount: active.count - freeAgents,
            freeAgentCount: freeAgents
        )
    }

    func coachDirectory(
        filter: CoachDirectoryFilter = CoachDirectoryFilter(),
        sort: CoachDirectorySort = .techLevel,
        ascending: Bool = false,
        archives: [SeasonArchive] = []
    ) -> [CoachDirectoryEntry] {
        let teamByID = Dictionary(uniqueKeysWithValues: teams.map { ($0.id, $0) })
        let trimmedQuery = filter.query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        var coyByCoachID: [Int: Int] = [:]
        var ringsByCoachID: [Int: Int] = [:]

        for archive in archives {
            if let winner = archive.awards?.coach {
                coyByCoachID[winner.coachID, default: 0] += 1
            }
            if let champCoachID = archive.championCoachID {
                ringsByCoachID[champCoachID, default: 0] += 1
            }
        }
        if let currentWinner = awards?.coach {
            coyByCoachID[currentWinner.coachID, default: 0] += 1
        }
        if let currentChampionTeamID = postseason?.championID,
           let champCoach = coaches.first(where: { $0.teamID == currentChampionTeamID && !$0.retired }) {
            ringsByCoachID[champCoach.id, default: 0] += 1
        }

        var entries: [CoachDirectoryEntry] = visibleCoaches.compactMap { coach in
            let isFA = coach.teamID == 0
            let isUser = coach.teamID == userTeamID
            let isExpiring = !isFA && coach.contractYears <= 1
            let team = teamByID[coach.teamID]
            let teamName = isFA ? "自由教练" : (team?.name ?? "球队 \(coach.teamID)")

            switch filter.scope {
            case .all: break
            case .active: if isFA { return nil }
            case .freeAgent: if !isFA { return nil }
            case .expiring: if !isExpiring { return nil }
            }

            if !filter.minSkill.matches(coach.techLevel) { return nil }
            if !filter.style.matches(coach) { return nil }

            if !trimmedQuery.isEmpty {
                let matchesName = coach.name.lowercased().contains(trimmedQuery)
                    || coach.englishName.lowercased().contains(trimmedQuery)
                let matchesTeam = teamName.lowercased().contains(trimmedQuery)
                    || (team?.code.lowercased().contains(trimmedQuery) ?? false)
                if !matchesName && !matchesTeam { return nil }
            }

            let record = isFA ? nil : records[coach.teamID]
            let wins = record?.wins ?? 0
            let losses = record?.losses ?? 0
            let totalGames = wins + losses
            let winPct: Double? = (!isFA && totalGames > 0) ? (Double(wins) / Double(totalGames)) : nil

            return CoachDirectoryEntry(
                coach: coach,
                teamCode: team?.code,
                teamName: teamName,
                isUserTeam: isUser,
                isFreeAgent: isFA,
                isExpiring: isExpiring,
                wins: wins,
                losses: losses,
                winPct: winPct,
                styleTag: coach.primaryStyleTag,
                detailStyleSummary: coach.detailStyleSummary,
                championships: ringsByCoachID[coach.id, default: 0],
                coyAwards: coyByCoachID[coach.id, default: 0],
                tacticalMetrics: coach.tacticalMetrics
            )
        }

        entries.sort { lhs, rhs in
            let primary: ComparisonResult
            switch sort {
            case .techLevel:
                primary = Self.compare(lhs.coach.techLevel, rhs.coach.techLevel)
            case .techDev:
                primary = Self.compare(lhs.coach.techDev, rhs.coach.techDev)
            case .winPct:
                let lw = lhs.winPct ?? -1
                let rw = rhs.winPct ?? -1
                if lhs.winPct == nil && rhs.winPct != nil { return false }
                if lhs.winPct != nil && rhs.winPct == nil { return true }
                primary = Self.compare(lw, rw)
            case .salary:
                let ls = lhs.isFreeAgent ? 0 : lhs.coach.salary
                let rs = rhs.isFreeAgent ? 0 : rhs.coach.salary
                primary = Self.compare(ls, rs)
            case .experience:
                primary = Self.compare(lhs.coach.yearsCoached, rhs.coach.yearsCoached)
            case .age:
                primary = Self.compare(lhs.coach.age, rhs.coach.age)
            }

            if primary != .orderedSame {
                return ascending ? (primary == .orderedAscending) : (primary == .orderedDescending)
            }
            if lhs.coach.techLevel != rhs.coach.techLevel {
                return lhs.coach.techLevel > rhs.coach.techLevel
            }
            if lhs.coach.techDev != rhs.coach.techDev {
                return lhs.coach.techDev > rhs.coach.techDev
            }
            if lhs.isFreeAgent != rhs.isFreeAgent {
                return !lhs.isFreeAgent
            }
            return lhs.coach.id < rhs.coach.id
        }

        return entries
    }

    private static func compare<T: Comparable>(_ lhs: T, _ rhs: T) -> ComparisonResult {
        if lhs < rhs { return .orderedAscending }
        if lhs > rhs { return .orderedDescending }
        return .orderedSame
    }
}
