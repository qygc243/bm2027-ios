import Foundation

public enum DraftPotentialFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case aOrBetter = "A 及以上"
    case sOrBetter = "S 及以上"

    public var id: String { rawValue }

    public var minimumValue: Int {
        switch self {
        case .all: return 0
        case .aOrBetter: return 8
        case .sOrBetter: return 10
        }
    }
}

public enum DraftMinRatingFilter: Int, CaseIterable, Identifiable, Sendable {
    case all = 0
    case r70 = 70
    case r75 = 75

    public var id: Int { rawValue }

    public var label: String {
        switch self {
        case .all: return "全部"
        case .r70: return "70+"
        case .r75: return "75+"
        }
    }
}

public enum DraftProspectSort: String, CaseIterable, Identifiable, Sendable {
    case mockRank = "模拟"
    case rating = "综评"
    case potential = "潜力"
    case offense = "进攻"
    case defense = "防守"
    case age = "年龄"

    public var id: String { rawValue }

    public var defaultAscending: Bool {
        switch self {
        case .mockRank, .age: return true
        default: return false
        }
    }
}

public struct DraftProspectFilter: Equatable, Sendable {
    public var query: String = ""
    public var position: Position? = nil
    public var potential: DraftPotentialFilter = .all
    public var minRating: DraftMinRatingFilter = .all

    public init(
        query: String = "",
        position: Position? = nil,
        potential: DraftPotentialFilter = .all,
        minRating: DraftMinRatingFilter = .all
    ) {
        self.query = query
        self.position = position
        self.potential = potential
        self.minRating = minRating
    }

    public var activeCount: Int {
        var count = 0
        if position != nil { count += 1 }
        if potential != .all { count += 1 }
        if minRating != .all { count += 1 }
        return count
    }

    public var compactLabel: String {
        var parts: [String] = []
        if let position { parts.append(position.code) }
        if potential != .all { parts.append(potential == .sOrBetter ? "S+" : "A+") }
        if minRating != .all { parts.append(minRating.label) }
        return parts.isEmpty ? "筛选" : parts.joined(separator: "·")
    }
}

public struct DraftProspectEntry: Identifiable, Sendable {
    public let id: Int
    public let player: Player
    public let mockRank: Int
    public let archetype: String
    public let isWatched: Bool
}

public struct UserDraftPickSummary: Identifiable, Equatable, Sendable {
    public let round: Int
    public let projectedPick: Int
    public let originTeamID: Int
    public let originTeamName: String
    public let isTraded: Bool

    public var id: String { "\(round)-\(projectedPick)-\(originTeamID)" }

    public var shortLabel: String {
        let roundTitle = round == 1 ? "首轮" : "次轮"
        if isTraded {
            return "\(roundTitle) #\(projectedPick)（原属\(originTeamName)）"
        }
        return "\(roundTitle) #\(projectedPick)"
    }
}

public struct DraftPreviewSummary: Equatable, Sendable {
    public let draftYear: Int
    public let prospectCount: Int
    public let watchedCount: Int
    public let daysUntilLottery: Int
    public let daysUntilDraft: Int
    public let isOrderAnnounced: Bool
    public let isDraftFinished: Bool
    public let userPicks: [UserDraftPickSummary]
}

public struct MockDraftSlot: Identifiable, Sendable {
    public let pickNumber: Int
    public let ownerTeamID: Int
    public let ownerTeamName: String
    public let ownerTeamCode: String
    public let originTeamID: Int
    public let originTeamName: String
    public let isUserPick: Bool
    public let isTraded: Bool
    public let originWins: Int
    public let originLosses: Int
    public let top1OddsPercent: Double?
    public let top4OddsPercent: Double?
    public let projectedProspect: DraftProspectEntry?
    public let isLockedOrder: Bool

    public var id: Int { pickNumber }
}

public extension Season {
    private static let nbaLotteryTop1Odds: [Double] = [
        14.0, 14.0, 14.0, 12.5, 10.5, 9.0, 7.5, 6.0, 4.5, 3.0, 2.0, 1.5, 1.0, 0.5
    ]

    private static let nbaLotteryTop4Odds: [Double] = [
        52.1, 52.1, 52.1, 48.1, 42.1, 37.2, 31.9, 26.3, 20.3, 13.9, 9.4, 7.1, 4.8, 2.4
    ]

    var previewDraftYear: Int {
        leagueCalendar.startYear + 1
    }

    private func rankedDraftProspects(watchlist: Set<Int>) -> [DraftProspectEntry] {
        let prospectIDs = draftState?.prospectIDs ?? []
        guard !prospectIDs.isEmpty else { return [] }
        let playerByID = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0) })
        let candidates = prospectIDs.compactMap { playerByID[$0] }.filter { !$0.retired && $0.teamID == 0 }
        let sorted = candidates.sorted { lhs, rhs in
            let lScore = Self.prospectScoutingScore(lhs)
            let rScore = Self.prospectScoutingScore(rhs)
            if lScore != rScore { return lScore > rScore }
            if lhs.rating != rhs.rating { return lhs.rating > rhs.rating }
            if lhs.potential != rhs.potential { return lhs.potential > rhs.potential }
            return lhs.id < rhs.id
        }
        return sorted.enumerated().map { index, player in
            DraftProspectEntry(
                id: player.id,
                player: player,
                mockRank: index + 1,
                archetype: PlayerArchetype.label(
                    position: player.position,
                    secondaryPosition: player.secondaryPosition,
                    skills: player.skills
                ),
                isWatched: watchlist.contains(player.id)
            )
        }
    }

    private static func prospectScoutingScore(_ player: Player) -> Double {
        let ageBonus = Double(max(0, 22 - player.age)) * 1.4
        return Double(player.rating) * 1.35 + Double(player.potential) * 4.2 + ageBonus
    }

    internal func publishedOrder(round: Int) -> [Int]? {
        if let lotteryResult {
            let order = round == 1 ? lotteryResult.firstRoundOrder : lotteryResult.secondRoundOrder
            if !order.isEmpty { return order }
        }
        guard let draftState, !draftState.order.isEmpty else { return nil }
        if round == 1 { return draftState.order }
        let order = draftState.picks.filter { $0.round == 2 }.sorted { $0.position < $1.position }
            .map { $0.originalTeamID ?? $0.teamID }
        return order.isEmpty ? nil : order
    }

    private func projectedOrderTeamIDs(round: Int = 1) -> (order: [Int], locked: Bool) {
        if let order = publishedOrder(round: round) { return (order, true) }
        let ordered = teams.map(\.id).sorted { lhs, rhs in
            let l = records[lhs]
            let r = records[rhs]
            let lw = l?.wins ?? 0
            let ll = l?.losses ?? 0
            let rw = r?.wins ?? 0
            let rl = r?.losses ?? 0
            let lPct = (lw + ll) > 0 ? Double(lw) / Double(lw + ll) : 0.5
            let rPct = (rw + rl) > 0 ? Double(rw) / Double(rw + rl) : 0.5
            if lPct != rPct { return lPct < rPct }
            if lw != rw { return lw < rw }
            return lhs < rhs
        }
        return (ordered, false)
    }

    func draftPreviewSummary(watchlist: Set<Int> = []) -> DraftPreviewSummary {
        let board = rankedDraftProspects(watchlist: watchlist)
        let (order, locked) = projectedOrderTeamIDs()
        let teamByID = Dictionary(uniqueKeysWithValues: teams.map { ($0.id, $0) })
        let draftYear = previewDraftYear

        var userPicks: [UserDraftPickSummary] = []
        for (idx, originID) in order.enumerated() {
            let pick1 = TradePick(draftYear: draftYear, round: 1, originalTeamID: originID)
            if owner(of: pick1) == userTeamID {
                userPicks.append(
                    UserDraftPickSummary(
                        round: 1,
                        projectedPick: idx + 1,
                        originTeamID: originID,
                        originTeamName: teamByID[originID]?.name ?? "球队 \(originID)",
                        isTraded: originID != userTeamID
                    )
                )
            }
        }
        for (idx, originID) in projectedOrderTeamIDs(round: 2).order.enumerated() {
            let pick2 = TradePick(draftYear: draftYear, round: 2, originalTeamID: originID)
            if owner(of: pick2) == userTeamID {
                userPicks.append(
                    UserDraftPickSummary(
                        round: 2,
                        projectedPick: 30 + idx + 1,
                        originTeamID: originID,
                        originTeamName: teamByID[originID]?.name ?? "球队 \(originID)",
                        isTraded: originID != userTeamID
                    )
                )
            }
        }
        userPicks.sort { lhs, rhs in
            if lhs.round != rhs.round { return lhs.round < rhs.round }
            return lhs.projectedPick < rhs.projectedPick
        }

        return DraftPreviewSummary(
            draftYear: draftYear,
            prospectCount: board.count,
            watchedCount: board.filter(\.isWatched).count,
            daysUntilLottery: max(0, leagueCalendar.lotteryDay - day),
            daysUntilDraft: max(0, leagueCalendar.draftRound1Day - day),
            isOrderAnnounced: locked,
            isDraftFinished: draftState?.finished ?? false,
            userPicks: userPicks
        )
    }

    func draftProspectBoard(
        filter: DraftProspectFilter = DraftProspectFilter(),
        sort: DraftProspectSort = .mockRank,
        ascending: Bool? = nil,
        watchlist: Set<Int> = []
    ) -> [DraftProspectEntry] {
        var entries = rankedDraftProspects(watchlist: watchlist)
        let q = filter.query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        entries = entries.filter { entry in
            let p = entry.player
            if let pos = filter.position, p.position != pos && p.secondaryPosition != pos {
                return false
            }
            if p.potential < filter.potential.minimumValue {
                return false
            }
            if p.rating < filter.minRating.rawValue {
                return false
            }
            if !q.isEmpty {
                let hitName = p.name.lowercased().contains(q)
                let hitEn = p.englishName.lowercased().contains(q)
                let hitNat = p.nationality.lowercased().contains(q)
                let hitArch = entry.archetype.lowercased().contains(q)
                let hitPos = p.position.code.lowercased().contains(q)
                if !(hitName || hitEn || hitNat || hitArch || hitPos) {
                    return false
                }
            }
            return true
        }

        let isAsc = ascending ?? sort.defaultAscending
        entries.sort { lhs, rhs in
            let cmp: Int
            switch sort {
            case .mockRank:
                cmp = lhs.mockRank - rhs.mockRank
            case .rating:
                cmp = lhs.player.rating - rhs.player.rating
            case .potential:
                cmp = lhs.player.potential - rhs.player.potential
            case .offense:
                cmp = lhs.player.offense - rhs.player.offense
            case .defense:
                cmp = lhs.player.defense - rhs.player.defense
            case .age:
                cmp = lhs.player.age - rhs.player.age
            }
            if cmp != 0 { return isAsc ? (cmp < 0) : (cmp > 0) }
            if lhs.mockRank != rhs.mockRank { return lhs.mockRank < rhs.mockRank }
            return lhs.id < rhs.id
        }
        return entries
    }

    func mockDraftFirstRound(watchlist: Set<Int> = []) -> [MockDraftSlot] {
        let (order, locked) = projectedOrderTeamIDs()
        let teamByID = Dictionary(uniqueKeysWithValues: teams.map { ($0.id, $0) })
        let draftYear = previewDraftYear

        var remaining = rankedDraftProspects(watchlist: watchlist)
        var slots: [MockDraftSlot] = []

        for (index, originID) in order.enumerated() {
            let pickNum = index + 1
            let pick = TradePick(draftYear: draftYear, round: 1, originalTeamID: originID)
            let ownerID = owner(of: pick)
            let ownerTeam = teamByID[ownerID]
            let originTeam = teamByID[originID]
            let originRec = records[originID]

            let ownerRoster = players.filter { $0.teamID == ownerID && !$0.retired }
            let chosenIndex: Int? = {
                guard !remaining.isEmpty else { return nil }
                let topWindow = min(3, remaining.count)
                for idx in 0..<topWindow {
                    if DraftRules.needs(remaining[idx].player, roster: ownerRoster) {
                        return idx
                    }
                }
                return 0
            }()
            let projected = chosenIndex.map { remaining.remove(at: $0) }

            let top1Odds: Double? = (!locked && index < Self.nbaLotteryTop1Odds.count)
                ? Self.nbaLotteryTop1Odds[index]
                : nil
            let top4Odds: Double? = (!locked && index < Self.nbaLotteryTop4Odds.count)
                ? Self.nbaLotteryTop4Odds[index]
                : nil

            slots.append(
                MockDraftSlot(
                    pickNumber: pickNum,
                    ownerTeamID: ownerID,
                    ownerTeamName: ownerTeam?.name ?? "球队 \(ownerID)",
                    ownerTeamCode: ownerTeam?.code ?? "NBA",
                    originTeamID: originID,
                    originTeamName: originTeam?.name ?? "球队 \(originID)",
                    isUserPick: ownerID == userTeamID,
                    isTraded: ownerID != originID,
                    originWins: originRec?.wins ?? 0,
                    originLosses: originRec?.losses ?? 0,
                    top1OddsPercent: top1Odds,
                    top4OddsPercent: top4Odds,
                    projectedProspect: projected,
                    isLockedOrder: locked
                )
            )
        }
        return slots
    }
}
