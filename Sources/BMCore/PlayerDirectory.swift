import Foundation

public enum PlayerDirectoryScope: String, CaseIterable, Identifiable, Sendable {
    case all = "全联盟"
    case freeAgents = "自由球员"
    case expiring = "到期合同"
    case injured = "伤病"
    case watched = "已关注"
    case userTeam = "本队"

    public var id: String { rawValue }
}

public enum PlayerDirectoryAgeBand: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case under25 = "≤24"
    case prime = "25–29"
    case veteran = "30+"

    public var id: String { rawValue }

    public func matches(_ age: Int) -> Bool {
        switch self {
        case .all: return true
        case .under25: return age <= 24
        case .prime: return (25...29).contains(age)
        case .veteran: return age >= 30
        }
    }
}

public enum PlayerDirectorySort: String, CaseIterable, Identifiable, Sendable {
    case overall = "综评"
    case potential = "潜力"
    case age = "年龄"
    case salary = "薪金"
    case points = "得分"
    case rebounds = "篮板"
    case assists = "助攻"

    public var id: String { rawValue }
}

public struct PlayerDirectoryFilter: Equatable, Sendable {
    public var query: String = ""
    public var scope: PlayerDirectoryScope = .all
    public var position: Position? = nil
    public var ageBand: PlayerDirectoryAgeBand = .all
    public var minOverall: Int = 0

    public init(
        query: String = "",
        scope: PlayerDirectoryScope = .all,
        position: Position? = nil,
        ageBand: PlayerDirectoryAgeBand = .all,
        minOverall: Int = 0
    ) {
        self.query = query
        self.scope = scope
        self.position = position
        self.ageBand = ageBand
        self.minOverall = minOverall
    }

    public var hasActiveFilters: Bool {
        scope != .all || position != nil || ageBand != .all || minOverall > 0
    }
}

public struct PlayerDirectoryEntry: Identifiable, Sendable {
    public let id: Int
    public let player: Player
    public let teamName: String
    public let isUserTeam: Bool
    public let isFreeAgent: Bool
    public let isExpiring: Bool
    public let injuryDays: Int
    public let isWatched: Bool
    public let gamesPlayed: Int
    public let pointsPerGame: Double
    public let reboundsPerGame: Double
    public let assistsPerGame: Double
    public let fieldGoalPct: Double
    public let askingSalary: Int

    public var effectiveSalary: Int {
        isFreeAgent ? askingSalary : player.salary
    }

    public var contractSummary: String {
        if isFreeAgent {
            return "要价 \(Self.formatWan(askingSalary))"
        }
        return "\(Self.formatWan(player.salary))/\(max(1, player.contractYears))年"
    }

    public var contractDetail: String {
        if isFreeAgent {
            return "要价 \(Self.formatWan(askingSalary)) · 1 年"
        }
        return "\(Self.formatWan(player.salary)) · 剩 \(max(1, player.contractYears)) 年"
    }

    public var seasonStatLine: String {
        guard gamesPlayed > 0 else { return "本季尚未出场" }
        let p = String(format: "%.1f", pointsPerGame)
        let r = String(format: "%.1f", reboundsPerGame)
        let a = String(format: "%.1f", assistsPerGame)
        let fg = String(format: "%.1f%%", fieldGoalPct * 100)
        return "\(p) 分 · \(r) 板 · \(a) 助 · \(fg)"
    }

    public static func formatWan(_ amount: Int) -> String {
        let wan = Int((Double(amount) / 10_000.0).rounded())
        if wan >= 100 {
            return "\(wan)万"
        }
        return "\(max(1, wan))万"
    }
}

public struct WatchlistSummary: Equatable, Sendable {
    public let total: Int
    public let expiring: Int
    public let freeAgents: Int
    public let injured: Int

    public init(entries: [PlayerDirectoryEntry]) {
        total = entries.count
        expiring = entries.lazy.filter { !$0.isFreeAgent && $0.isExpiring }.count
        freeAgents = entries.lazy.filter(\.isFreeAgent).count
        injured = entries.lazy.filter { $0.injuryDays > 0 }.count
    }
}

public extension Season {
    func isWatched(_ playerID: Int) -> Bool {
        watchlist.contains(playerID)
    }

    @discardableResult
    mutating func toggleWatchlist(_ playerID: Int) -> Bool {
        if let idx = watchlist.firstIndex(of: playerID) {
            watchlist.remove(at: idx)
            return false
        }
        guard players.contains(where: { $0.id == playerID && !$0.retired }) else {
            return false
        }
        watchlist.append(playerID)
        return true
    }

    func playerDirectory(
        filter: PlayerDirectoryFilter = PlayerDirectoryFilter(),
        sort: PlayerDirectorySort = .overall,
        ascending: Bool = false
    ) -> [PlayerDirectoryEntry] {
        let entries = buildDirectoryEntries(watchedOnly: filter.scope == .watched)
        let trimmed = filter.query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let filtered = entries.filter { entry in
            switch filter.scope {
            case .all:
                break
            case .freeAgents:
                if !entry.isFreeAgent { return false }
            case .expiring:
                if entry.isFreeAgent || !entry.isExpiring { return false }
            case .injured:
                if entry.injuryDays <= 0 { return false }
            case .watched:
                if !entry.isWatched { return false }
            case .userTeam:
                if !entry.isUserTeam { return false }
            }
            if let pos = filter.position,
               entry.player.position != pos && entry.player.secondaryPosition != pos {
                return false
            }
            if !filter.ageBand.matches(entry.player.age) {
                return false
            }
            if filter.minOverall > 0 && entry.player.rating < filter.minOverall {
                return false
            }
            if !trimmed.isEmpty {
                let inName = entry.player.name.lowercased().contains(trimmed)
                let inTeam = entry.teamName.lowercased().contains(trimmed)
                if !inName && !inTeam { return false }
            }
            return true
        }

        return filtered.sorted { lhs, rhs in
            let lv = sortValue(lhs, by: sort)
            let rv = sortValue(rhs, by: sort)
            if abs(lv - rv) > 0.0001 {
                return ascending ? (lv < rv) : (lv > rv)
            }
            if lhs.player.rating != rhs.player.rating {
                return lhs.player.rating > rhs.player.rating
            }
            return lhs.id < rhs.id
        }
    }

    func watchlistEntries() -> [PlayerDirectoryEntry] {
        let allByID = Dictionary(uniqueKeysWithValues: buildDirectoryEntries(watchedOnly: true).map { ($0.id, $0) })
        return watchlist.compactMap { allByID[$0] }
    }

    func watchlistSummary() -> WatchlistSummary {
        WatchlistSummary(entries: watchlistEntries())
    }

    private func buildDirectoryEntries(watchedOnly: Bool) -> [PlayerDirectoryEntry] {
        guard !watchedOnly || !watchlist.isEmpty else { return [] }
        let teamNameByID = Dictionary(uniqueKeysWithValues: teams.map { ($0.id, $0.name) })
        let watchedSet = Set(watchlist)
        let undraftedProspectIDs = pendingProspectIDs

        struct StatAcc {
            var games = 0
            var pts = 0
            var reb = 0
            var ast = 0
            var fgm = 0
            var fga = 0
        }
        var statsByID: [Int: StatAcc] = [:]
        for game in results {
            for side in [game.home, game.away] {
                for line in side.players where line.minutes > 0 {
                    if watchedOnly && !watchedSet.contains(line.playerID) { continue }
                    var acc = statsByID[line.playerID] ?? StatAcc()
                    acc.games += 1
                    acc.pts += line.points
                    acc.reb += line.rebounds
                    acc.ast += line.assists
                    acc.fgm += line.made
                    acc.fga += line.attempted
                    statsByID[line.playerID] = acc
                }
            }
        }

        let minSal = SalaryRules.scaled(SalaryRules.minSalary, index: salaryIndex)

        return players.compactMap { player -> PlayerDirectoryEntry? in
            guard !player.retired, !watchedOnly || watchedSet.contains(player.id) else { return nil }
            let isFA = player.teamID == 0
            if isFA && undraftedProspectIDs.contains(player.id) { return nil }
            let tName = isFA ? "自由球员" : (teamNameByID[player.teamID] ?? "未知球队")
            let acc = statsByID[player.id]
            let g = acc?.games ?? 0
            let dg = Double(max(1, g))
            let fgPct = (acc?.fga ?? 0) > 0 ? Double(acc?.fgm ?? 0) / Double(acc?.fga ?? 1) : 0
            let ask = max(minSal, RenewalRules.salary(base: FreeAgencyRules.marketSalaryBase(for: player, in: self), step: 0))

            return PlayerDirectoryEntry(
                id: player.id,
                player: player,
                teamName: tName,
                isUserTeam: player.teamID == userTeamID,
                isFreeAgent: isFA,
                isExpiring: !isFA && player.contractYears <= 1,
                injuryDays: player.injuryState,
                isWatched: watchedSet.contains(player.id),
                gamesPlayed: g,
                pointsPerGame: g > 0 ? Double(acc?.pts ?? 0) / dg : 0,
                reboundsPerGame: g > 0 ? Double(acc?.reb ?? 0) / dg : 0,
                assistsPerGame: g > 0 ? Double(acc?.ast ?? 0) / dg : 0,
                fieldGoalPct: fgPct,
                askingSalary: ask
            )
        }
    }

    private func sortValue(_ entry: PlayerDirectoryEntry, by sort: PlayerDirectorySort) -> Double {
        switch sort {
        case .overall: return Double(entry.player.rating)
        case .potential: return Double(entry.player.potential)
        case .age: return Double(entry.player.age)
        case .salary: return Double(entry.effectiveSalary)
        case .points: return entry.pointsPerGame
        case .rebounds: return entry.reboundsPerGame
        case .assists: return entry.assistsPerGame
        }
    }
}
