import Foundation

public struct TradePick: Codable, Hashable, Sendable {
    public let draftYear: Int
    public let round: Int
    public let originalTeamID: Int

    public var key: String { "\(draftYear)-\(round)-\(originalTeamID)" }

    public init(draftYear: Int, round: Int, originalTeamID: Int) {
        self.draftYear = draftYear
        self.round = round
        self.originalTeamID = originalTeamID
    }
}

public struct TradeOffer: Sendable {
    public let partnerID: Int
    public let outgoingIDs: Set<Int>
    public let incomingIDs: Set<Int>
    public let outgoingPicks: Set<TradePick>
    public let incomingPicks: Set<TradePick>

    public init(
        partnerID: Int,
        outgoingIDs: Set<Int>,
        incomingIDs: Set<Int>,
        outgoingPicks: Set<TradePick> = [],
        incomingPicks: Set<TradePick> = []
    ) {
        self.partnerID = partnerID
        self.outgoingIDs = outgoingIDs
        self.incomingIDs = incomingIDs
        self.outgoingPicks = outgoingPicks
        self.incomingPicks = incomingPicks
    }
}

public enum TradeVerdict: String, Codable, Sendable {
    case accept
    case counter
    case reject
    case invalid
}

public enum TradeRules {
    public static let aiAIDailyProbability = 0.30
}

public struct TradeRulesCheck: Equatable, Sendable {
    public let isValid: Bool
    public let problem: String?

    public init(isValid: Bool, problem: String? = nil) {
        self.isValid = isValid
        self.problem = problem
    }
}

public struct TradeProposal: Identifiable, Sendable {
    public let partnerID: Int
    public let outgoingIDs: Set<Int>
    public let incomingIDs: Set<Int>
    public let outgoingPicks: Set<TradePick>
    public let incomingPicks: Set<TradePick>
    public let userGain: Double
    public let partnerQ: Double
    public let rulesCheck: TradeRulesCheck

    public var id: String {
        [
            "\(partnerID)",
            outgoingIDs.sorted().map(String.init).joined(separator: ","),
            incomingIDs.sorted().map(String.init).joined(separator: ","),
            outgoingPicks.sorted(by: tradePickOrder).map(\.key).joined(separator: ","),
            incomingPicks.sorted(by: tradePickOrder).map(\.key).joined(separator: ",")
        ].joined(separator: "|")
    }

    public var assetCount: Int {
        outgoingIDs.count + incomingIDs.count + outgoingPicks.count + incomingPicks.count
    }

    public var offer: TradeOffer {
        TradeOffer(
            partnerID: partnerID,
            outgoingIDs: outgoingIDs,
            incomingIDs: incomingIDs,
            outgoingPicks: outgoingPicks,
            incomingPicks: incomingPicks
        )
    }

    public init(
        partnerID: Int,
        outgoingIDs: Set<Int>,
        incomingIDs: Set<Int>,
        outgoingPicks: Set<TradePick> = [],
        incomingPicks: Set<TradePick> = [],
        userGain: Double,
        partnerQ: Double,
        rulesCheck: TradeRulesCheck
    ) {
        self.partnerID = partnerID
        self.outgoingIDs = outgoingIDs
        self.incomingIDs = incomingIDs
        self.outgoingPicks = outgoingPicks
        self.incomingPicks = incomingPicks
        self.userGain = userGain
        self.partnerQ = partnerQ
        self.rulesCheck = rulesCheck
    }
}

public struct IncomingTradeOffer: Codable, Hashable, Identifiable, Sendable {
    public let id: Int
    public let teamID: Int
    public let createdDay: Int
    public let expiresDay: Int
    public let userOutgoingIDs: Set<Int>
    public let userIncomingIDs: Set<Int>
    public let userOutgoingPicks: Set<TradePick>
    public let userIncomingPicks: Set<TradePick>

    public init(
        id: Int,
        teamID: Int,
        createdDay: Int,
        expiresDay: Int,
        userOutgoingIDs: Set<Int>,
        userIncomingIDs: Set<Int>,
        userOutgoingPicks: Set<TradePick> = [],
        userIncomingPicks: Set<TradePick> = []
    ) {
        self.id = id
        self.teamID = teamID
        self.createdDay = createdDay
        self.expiresDay = expiresDay
        self.userOutgoingIDs = userOutgoingIDs
        self.userIncomingIDs = userIncomingIDs
        self.userOutgoingPicks = userOutgoingPicks
        self.userIncomingPicks = userIncomingPicks
    }

    public var offer: TradeOffer {
        TradeOffer(
            partnerID: teamID,
            outgoingIDs: userOutgoingIDs,
            incomingIDs: userIncomingIDs,
            outgoingPicks: userOutgoingPicks,
            incomingPicks: userIncomingPicks
        )
    }
}

public struct TradePlayerSnapshot: Codable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let position: Position
    public let rating: Int

    public init(id: Int, name: String, position: Position, rating: Int) {
        self.id = id
        self.name = name
        self.position = position
        self.rating = rating
    }
}

public enum TradeAssetSnapshot: Codable, Hashable, Sendable {
    case player(TradePlayerSnapshot)
    case pick(TradePick)
}

public struct TradeRecord: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case user
        case aiOffer
        case ai
    }

    public let id: Int
    public let seasonStartYear: Int
    public let day: Int
    public let teamA: Int
    public let teamB: Int
    public let teamAReceived: [TradeAssetSnapshot]
    public let teamBReceived: [TradeAssetSnapshot]
    public let kind: Kind

    public init(
        id: Int,
        seasonStartYear: Int,
        day: Int,
        teamA: Int,
        teamB: Int,
        teamAReceived: [TradeAssetSnapshot],
        teamBReceived: [TradeAssetSnapshot],
        kind: Kind
    ) {
        self.id = id
        self.seasonStartYear = seasonStartYear
        self.day = day
        self.teamA = teamA
        self.teamB = teamB
        self.teamAReceived = teamAReceived
        self.teamBReceived = teamBReceived
        self.kind = kind
    }
}

struct TradeRosterAudit: Equatable, Sendable {
    let day: Int
    let kind: TradeRecord.Kind
    let teamA: Int
    let teamABefore: Int
    let teamAAfter: Int
    let teamB: Int
    let teamBBefore: Int
    let teamBAfter: Int
}

enum AITradeAttemptFailureReason {
    case noGapCandidate
    case noPackageFound
    case rules
}

struct AITradeAttemptFailureCounts: Equatable, Sendable {
    var noGapCandidate = 0
    var noPackageFound = 0
    var rules = 0

    mutating func record(_ reason: AITradeAttemptFailureReason) {
        switch reason {
        case .noGapCandidate: noGapCandidate += 1
        case .noPackageFound: noPackageFound += 1
        case .rules: rules += 1
        }
    }
}

public struct TradeEvaluation: Sendable {
    public let outgoing: [Player]
    public let incoming: [Player]
    public let outgoingPicks: [TradePick]
    public let incomingPicks: [TradePick]
    public let outgoingSalary: Int
    public let incomingSalary: Int
    public let salaryMatches: Bool
    public let salaryRatioMatches: Bool
    public let hardCapPasses: Bool
    public let problem: String?
    public let acceptance: Int
    public let failure: GameError?
    public let verdict: TradeVerdict
    public let interest: Double
    public let partnerReceiveValue: Double
    public let partnerRequiredValue: Double
    public let userGivenValue: Double
    public let userReceivedValue: Double
    public let assetNotes: [String]
    public let counterProposal: TradeProposal?
    public var netSalary: Int { incomingSalary - outgoingSalary }

    init(
        outgoing: [Player],
        incoming: [Player],
        outgoingPicks: [TradePick],
        incomingPicks: [TradePick],
        outgoingSalary: Int,
        incomingSalary: Int,
        salaryMatches: Bool,
        salaryRatioMatches: Bool,
        hardCapPasses: Bool,
        problem: String?,
        failure: GameError?,
        verdict: TradeVerdict,
        interest: Double,
        partnerReceiveValue: Double,
        partnerRequiredValue: Double,
        userGivenValue: Double,
        userReceivedValue: Double,
        assetNotes: [String],
        counterProposal: TradeProposal?
    ) {
        self.outgoing = outgoing
        self.incoming = incoming
        self.outgoingPicks = outgoingPicks
        self.incomingPicks = incomingPicks
        self.outgoingSalary = outgoingSalary
        self.incomingSalary = incomingSalary
        self.salaryMatches = salaryMatches
        self.salaryRatioMatches = salaryRatioMatches
        self.hardCapPasses = hardCapPasses
        self.problem = problem
        self.failure = failure
        self.verdict = verdict
        self.interest = interest
        self.partnerReceiveValue = partnerReceiveValue
        self.partnerRequiredValue = partnerRequiredValue
        self.userGivenValue = userGivenValue
        self.userReceivedValue = userReceivedValue
        self.assetNotes = assetNotes
        self.counterProposal = counterProposal
        acceptance = failure == nil ? Int(interest * 100) : 0
    }
}

private func tradePickOrder(_ lhs: TradePick, _ rhs: TradePick) -> Bool {
    if lhs.draftYear != rhs.draftYear { return lhs.draftYear < rhs.draftYear }
    if lhs.round != rhs.round { return lhs.round < rhs.round }
    return lhs.originalTeamID < rhs.originalTeamID
}

private struct TradePackage: Hashable {
    var playerIDs: Set<Int> = []
    var picks: Set<TradePick> = []

    var count: Int { playerIDs.count + picks.count }
}

private enum AITradeTarget {
    case player(Player)
    case pick(TradePick)

    var package: TradePackage {
        switch self {
        case .player(let player):
            TradePackage(playerIDs: [player.id])
        case .pick(let pick):
            TradePackage(picks: [pick])
        }
    }
}

private struct WeightedAITradeTarget {
    let target: AITradeTarget
    let gap: Double
}

private struct TradeRuleResult {
    let check: TradeRulesCheck
    let failure: GameError?
    let salaryMatches: Bool
    let salaryRatioMatches: Bool
    let hardCapPasses: Bool
}

private struct TradeValidationContext {
    let playersByID: [Int: Player]
    let tradeablePlayerIDsByTeam: [Int: Set<Int>]
    let salariesByPlayer: [Int: Int]
    let payrollByTeam: [Int: Int]
    let rosterCountByTeam: [Int: Int]
}

private struct TradeValuationContext {
    let picksByTeam: [Int: [TradePick]]
    let neutralPlayerValues: [Int: Double]
    let neutralPickValues: [String: Double]
    let strategies: [Int: TradeStrategy]
    let corePremiaByTeam: [Int: [Int: Double]]

    func value(teamID: Int, player: Player, isGiving: Bool) -> Double {
        (neutralPlayerValues[player.id] ?? 0)
            * TradeValuation.strategyFactor(for: player, strategy: strategies[teamID] ?? .neutral)
            * (isGiving ? 1 + corePremiaByTeam[teamID, default: [:]][player.id, default: 0] : 1)
    }

    func value(teamID: Int, pick: TradePick) -> Double {
        (neutralPickValues[pick.key] ?? 0)
            * TradeValuation.strategyFactor(for: pick, strategy: strategies[teamID] ?? .neutral)
    }

    func bundleValue(teamID: Int, players: [Player], picks: [TradePick], isGiving: Bool) -> Double {
        let values = players.map { value(teamID: teamID, player: $0, isGiving: isGiving) }
            + picks.map { value(teamID: teamID, pick: $0) }
        return TradeValuation.bundle(values)
    }
}

enum TradeStrategy: Equatable {
    case contender
    case rebuilding
    case neutral
}

extension TradeStrategy {
    var title: String {
        switch self {
        case .contender: return "争冠"
        case .rebuilding: return "重建"
        case .neutral: return "观望"
        }
    }
}

private let tradeBundleWeights = [1.0, 0.62, 0.42, 0.28, 0.18, 0.12, 0.08, 0.05, 0.04]

public struct TradePartnerSummary: Identifiable, Sendable {
    public let team: Team
    public let conferenceRank: Int
    public let rosterCount: Int
    public let strategyTitle: String
    public let patience: Int
    public var id: Int { team.id }
}

enum TradeValuation {
    static func playerValue(of player: Player, in season: Season) -> Double {
        let base = 100.0 * exp(Double(player.rating - 78) * 0.16)
        let ageMultiplier: Double
        switch player.age {
        case ...21: ageMultiplier = 1.18
        case 22...23: ageMultiplier = 1.14
        case 24...25: ageMultiplier = 1.08
        case 26...28: ageMultiplier = 1.03
        case 29...30: ageMultiplier = 1.00
        case 31: ageMultiplier = 0.94
        case 32: ageMultiplier = 0.88
        case 33: ageMultiplier = 0.82
        case 34: ageMultiplier = 0.76
        case 35...36: ageMultiplier = 0.68
        default: ageMultiplier = 0.60
        }
        let potentialMultiplier: Double
        if player.age <= 22 {
            potentialMultiplier = 1 + min(0.24, max(-0.10, Double(player.potential - 6) * 0.05))
        } else if player.age <= 25 {
            potentialMultiplier = 1 + min(0.15, max(-0.06, Double(player.potential - 6) * 0.03))
        } else if player.age <= 28 {
            potentialMultiplier = 1 + min(0.06, max(-0.03, Double(player.potential - 6) * 0.015))
        } else {
            potentialMultiplier = 1
        }
        let offseason = season.isOffseasonTradeWindow
        let salary = offseason ? season.nextSeasonTradeSalary(player) : player.salary
        let yearsLeft = offseason
            ? player.pendingContract?.years ?? (player.contractYears - 1)
            : player.contractYears
        let fair = RenewalRules.scaledSalaryBase(for: player, salaryIndex: season.salaryIndex)
        let salaryValue = min(0.5, max(-0.5, Double(fair - salary) / Double(max(fair, 1))))
        let contractMultiplier = min(
            1.15,
            max(0.82, 1 + 0.16 * salaryValue * Double(min(max(yearsLeft, 1), 3)) / 2)
        )
        let yearsMultiplier: Double
        switch yearsLeft {
        case ...1: yearsMultiplier = 0.88
        case 2: yearsMultiplier = 0.96
        default: yearsMultiplier = 1
        }
        let injuryMultiplier: Double
        switch player.injuryState {
        case ...0: injuryMultiplier = 1
        case 1...7: injuryMultiplier = 0.97
        default: injuryMultiplier = max(0.5, 1 - Double(player.injuryState) / 150)
        }
        return base * ageMultiplier * potentialMultiplier * contractMultiplier * yearsMultiplier * injuryMultiplier
    }

    static func pickValue(of pick: TradePick, in season: Season) -> Double {
        pickValue(of: pick, in: season, strengthRanks: strengthRanks(in: season))
    }

    static func pickValue(of pick: TradePick, in season: Season, strengthRanks: [Int: Int]) -> Double {
        let currentDraftYear = season.leagueCalendar.startYear + 1
        let yearsAhead = max(0, pick.draftYear - currentDraftYear)
        let expectedRank: Double
        if yearsAhead == 0 {
            expectedRank = Double(season.knownDraftRank(for: pick) ?? strengthRanks[pick.originalTeamID, default: 1])
        } else if yearsAhead == 1 {
            let rank = Double(strengthRanks[pick.originalTeamID, default: 1])
            expectedRank = 0.5 * rank + 0.5 * 15.5
        } else {
            expectedRank = 15.5
        }
        let rank = min(30, max(1, expectedRank))
        let base = pick.round == 1
            ? 25.0 + 495.0 * pow(0.88, rank - 1)
            : 6.0 + 20.0 * pow(0.94, rank - 1)
        return base * pow(0.95, Double(yearsAhead))
    }

    static func pickRange(of pick: TradePick, in season: Season) -> ClosedRange<Int> {
        pickRange(of: pick, in: season, strengthRanks: strengthRanks(in: season))
    }

    static func pickRange(of pick: TradePick, in season: Season, strengthRanks: [Int: Int]) -> ClosedRange<Int> {
        if let rank = season.knownDraftRank(for: pick) {
            let position = rank + (pick.round == 2 ? 30 : 0)
            return position...position
        }
        let currentDraftYear = season.leagueCalendar.startYear + 1
        let yearsAhead = max(0, pick.draftYear - currentDraftYear)
        let expectedRank: Double
        if yearsAhead == 0 {
            expectedRank = Double(season.knownDraftRank(for: pick) ?? strengthRanks[pick.originalTeamID, default: 1])
        } else if yearsAhead == 1 {
            expectedRank = 0.5 * Double(strengthRanks[pick.originalTeamID, default: 1]) + 0.5 * 15.5
        } else {
            expectedRank = 15.5
        }
        let lower = min(30, max(1, Int(expectedRank.rounded()) - 2))
        let upper = min(30, max(1, Int(expectedRank.rounded()) + 2))
        let offset = pick.round == 1 ? 0 : 30
        return (lower + offset)...(upper + offset)
    }

    static func teamStrengths(in season: Season) -> [Int: Double] {
        var ratingsByTeam: [Int: [Int]] = [:]
        ratingsByTeam.reserveCapacity(season.teams.count)
        for player in season.players where player.teamID > 0 && !player.retired {
            ratingsByTeam[player.teamID, default: []].append(player.rating)
        }
        var result: [Int: Double] = [:]
        result.reserveCapacity(season.teams.count)
        for team in season.teams {
            guard var ratings = ratingsByTeam[team.id], !ratings.isEmpty else {
                result[team.id] = 0
                continue
            }
            ratings.sort(by: >)
            let count = min(8, ratings.count)
            let sum = ratings.prefix(count).reduce(0, +)
            result[team.id] = Double(sum) / Double(count)
        }
        return result
    }

    static func strengthRank(of teamID: Int, in season: Season) -> Int {
        strengthRanks(in: season)[teamID] ?? 1
    }

    static func strengthRanks(in season: Season, strengths precomputed: [Int: Double]? = nil) -> [Int: Int] {
        let strengths = precomputed ?? teamStrengths(in: season)
        let ranked = season.teams.sorted {
            let left = strengths[$0.id, default: 0]
            let right = strengths[$1.id, default: 0]
            if left != right { return left < right }
            return $0.id < $1.id
        }
        return Dictionary(uniqueKeysWithValues: ranked.enumerated().map { ($0.element.id, $0.offset + 1) })
    }

    static func strategy(for teamID: Int, in season: Season, strengths precomputed: [Int: Double]? = nil,
                         conferenceRanks: [Int: Int]? = nil) -> TradeStrategy {
        let record = season.records[teamID]
        let games = (record?.wins ?? 0) + (record?.losses ?? 0)
        let rank: Int
        if season.phase == .regularSeason && games >= 15 {
            rank = conferenceRanks?[teamID] ?? season.conferenceRank(of: teamID)
        } else {
            guard let conference = season.team(teamID)?.conference else { return .neutral }
            let strengths = precomputed ?? teamStrengths(in: season)
            let ranked = season.teams.filter { $0.conference == conference }.sorted {
                let left = strengths[$0.id, default: 0]
                let right = strengths[$1.id, default: 0]
                if left != right { return left > right }
                return $0.id < $1.id
            }
            rank = (ranked.firstIndex { $0.id == teamID } ?? 0) + 1
        }
        if rank <= 4 { return .contender }
        if rank >= 11 { return .rebuilding }
        return .neutral
    }

    static func strategyFactor(for player: Player, teamID: Int, in season: Season) -> Double {
        strategyFactor(for: player, strategy: strategy(for: teamID, in: season))
    }

    static func strategyFactor(for player: Player, strategy: TradeStrategy) -> Double {
        switch strategy {
        case .contender:
            if player.age >= 28 && player.rating >= 80 { return 1.15 }
            if player.age <= 23 { return 0.90 }
            return 1
        case .rebuilding:
            if player.age <= 23 { return 1.15 }
            if player.age >= 30 { return 0.85 }
            return 1
        case .neutral:
            return 1
        }
    }

    static func strategyFactor(for pick: TradePick, teamID: Int, in season: Season) -> Double {
        strategyFactor(for: pick, strategy: strategy(for: teamID, in: season))
    }

    static func strategyFactor(for pick: TradePick, strategy: TradeStrategy) -> Double {
        switch strategy {
        case .contender: return 0.80
        case .rebuilding: return 1.15
        case .neutral: return 1
        }
    }

    static func corePremiumDetails(
        for player: Player,
        teamID: Int,
        in season: Season
    ) -> (value: Double, label: String?) {
        let coreIDs = Set(season.roster(teamID).sorted {
            if $0.rating != $1.rating { return $0.rating > $1.rating }
            return $0.id < $1.id
        }.prefix(3).map(\.id))
        return corePremiumDetails(for: player, coreIDs: coreIDs)
    }

    static func corePremiumDetails(
        for player: Player,
        coreIDs: Set<Int>
    ) -> (value: Double, label: String?) {
        var ratingPremium = 0.0
        if coreIDs.contains(player.id) {
            switch player.rating {
            case 90...: ratingPremium = 0.30
            case 86...89: ratingPremium = 0.20
            case 83...85: ratingPremium = 0.12
            case 80...82: ratingPremium = 0.06
            default: break
            }
        }
        let youngPremium = player.age <= 23 && player.potential >= 8 ? 0.12 : 0
        if youngPremium > 0 && youngPremium >= ratingPremium {
            return (youngPremium, "年轻核心 +12%")
        }
        if ratingPremium > 0 {
            return (ratingPremium, "核心 +\(Int((ratingPremium * 100).rounded()))%")
        }
        return (0, nil)
    }

    static func corePremium(for player: Player, teamID: Int, in season: Season) -> Double {
        corePremiumDetails(for: player, teamID: teamID, in: season).value
    }

    static func corePremium(for player: Player, coreIDs: Set<Int>) -> Double {
        corePremiumDetails(for: player, coreIDs: coreIDs).value
    }

    static func bundle(_ values: [Double]) -> Double {
        values.sorted(by: >).enumerated().reduce(0) { total, pair in
            total + pair.element * tradeBundleWeights[min(pair.offset, tradeBundleWeights.count - 1)]
        }
    }
}

public extension Season {
    var tradeWindowOpen: Bool {
        let calendar = leagueCalendar
        let regularWindow = calendar.openingDay...calendar.tradeDeadlineDay
        if regularWindow.contains(day) { return true }
        return postseason?.championID != nil
            && day >= calendar.playoffsStartDay
            && day <= calendar.freeAgencyLastDay
    }

    var tradeWindowStatus: String {
        if tradeWindowOpen, day <= leagueCalendar.tradeDeadlineDay {
            let remaining = leagueCalendar.tradeDeadlineDay - day
            return remaining == 0 ? "交易截止日" : "距交易截止 \(remaining) 天"
        }
        if tradeWindowOpen { return "休赛期交易窗口，7 月 7 日关闭" }
        if day > leagueCalendar.tradeDeadlineDay, postseason?.championID == nil {
            return "交易已截止，总决赛结束后重新开放"
        }
        if day > leagueCalendar.freeAgencyLastDay { return "交易窗口已关闭" }
        return "交易窗口尚未开启"
    }

    func owner(of pick: TradePick) -> Int {
        pickOwners[pick.key] ?? pick.originalTeamID
    }

    internal func draftBoard(from initial: DraftState, lottery: LotteryResult) -> DraftState {
        var state = initial
        state.createPicks(order: lottery.firstRoundOrder, secondRoundOrder: lottery.secondRoundOrder)
        for index in state.picks.indices {
            let pick = state.picks[index].asset(year: previewDraftYear)
            state.picks[index].originalTeamID = pick.originalTeamID
            state.picks[index].teamID = owner(of: pick)
        }
        return state
    }

    var remainingDraftPicks: [DraftPick] {
        guard day <= leagueCalendar.draftRound2Day, var state = draftState, !state.finished else { return [] }
        if state.picks.isEmpty, let lotteryResult {
            state = draftBoard(from: state, lottery: lotteryResult)
        }
        return state.picks.filter { slot in
            slot.playerID == nil && !slot.passed && !state.completedRounds.contains(slot.round)
                && (slot.round == 2 || day <= leagueCalendar.draftRound1Day)
                && slot.teamID == owner(of: slot.asset(year: previewDraftYear))
        }
    }

    internal mutating func discardUsedPickOffers() {
        guard !tradeOffers.isEmpty else { return }
        let year = previewDraftYear
        let available = Set(remainingDraftPicks.map { $0.asset(year: year) })
        tradeOffers.removeAll { offer in
            offer.userIncomingPicks.union(offer.userOutgoingPicks).contains {
                $0.draftYear == year && !available.contains($0)
            }
        }
    }

    func tradablePicks(of teamID: Int) -> [TradePick] {
        allTradablePicks.filter { owner(of: $0) == teamID }.sorted(by: tradePickOrder)
    }

    func isTradable(_ pick: TradePick, from teamID: Int) -> Bool {
        guard (1...2).contains(pick.round), team(pick.originalTeamID) != nil,
              owner(of: pick) == teamID else { return false }
        if tradableDraftYears.contains(pick.draftYear) { return true }
        guard pick.draftYear == previewDraftYear else { return false }
        guard day <= leagueCalendar.draftRound2Day, let state = draftState, !state.finished,
              !state.completedRounds.contains(pick.round),
              pick.round == 2 || day <= leagueCalendar.draftRound1Day else { return false }
        if state.picks.isEmpty { return knownDraftRank(for: pick) != nil }
        return state.picks.contains {
            $0.teamID == teamID && $0.playerID == nil && !$0.passed && $0.asset(year: previewDraftYear) == pick
        }
    }

    func neutralValue(of player: Player) -> Double {
        TradeValuation.playerValue(of: player, in: self)
    }

    func neutralValue(of pick: TradePick) -> Double {
        TradeValuation.pickValue(of: pick, in: self)
    }

    func bundleValue(players: [Player], picks: [TradePick]) -> Double {
        let values = players.map(neutralValue(of:)) + picks.map(neutralValue(of:))
        return TradeValuation.bundle(values)
    }

    func tradeValueRange(for pick: TradePick) -> ClosedRange<Int> {
        TradeValuation.pickRange(of: pick, in: self)
    }

    func tradeValueRanges(for picks: [TradePick]) -> [String: ClosedRange<Int>] {
        guard !picks.isEmpty else { return [:] }
        let ranks = TradeValuation.strengthRanks(in: self)
        var out: [String: ClosedRange<Int>] = [:]
        out.reserveCapacity(picks.count)
        for pick in picks {
            out[pick.key] = TradeValuation.pickRange(of: pick, in: self, strengthRanks: ranks)
        }
        return out
    }

    func tradePartnerSummaries(excluding teamID: Int) -> [TradePartnerSummary] {
        let strengths = TradeValuation.teamStrengths(in: self)
        let ranks = conferenceRanks
        var rosterCounts: [Int: Int] = [:]
        for p in players where p.teamID > 0 && !p.retired {
            rosterCounts[p.teamID, default: 0] += 1
        }
        return teams
            .filter { $0.id != teamID }
            .sorted { $0.name < $1.name }
            .map { team in
                TradePartnerSummary(
                    team: team,
                    conferenceRank: ranks[team.id, default: 0],
                    rosterCount: rosterCounts[team.id, default: 0],
                    strategyTitle: TradeValuation.strategy(for: team.id, in: self, strengths: strengths, conferenceRanks: ranks).title,
                    patience: tradePatience(for: team.id)
                )
            }
    }

    func tradeStrategy(for teamID: Int) -> String {
        TradeValuation.strategy(for: teamID, in: self).title
    }

    func tradePatience(for teamID: Int) -> Int {
        min(5, max(0, tradePatience[teamID] ?? 5))
    }

    func evaluate(_ offer: TradeOffer, includeCounter: Bool = true) throws -> TradeEvaluation {
        guard tradeWindowOpen else { throw GameError.tradeWindowClosed }
        guard offer.partnerID != userTeamID, team(offer.partnerID) != nil else {
            throw GameError.invalidTrade
        }
        let rule = tradeRuleResult(
            teamA: userTeamID,
            teamB: offer.partnerID,
            packageA: TradePackage(playerIDs: offer.outgoingIDs, picks: offer.outgoingPicks),
            packageB: TradePackage(playerIDs: offer.incomingIDs, picks: offer.incomingPicks)
        )
        if rule.failure == .invalidTrade || rule.failure == .tradeAssetLimit {
            throw rule.failure!
        }
        let outgoing = players.filter { offer.outgoingIDs.contains($0.id) }.sorted { $0.id < $1.id }
        let incoming = players.filter { offer.incomingIDs.contains($0.id) }.sorted { $0.id < $1.id }
        let salaryBasis: (Player) -> Int = { isOffseasonTradeWindow ? nextSeasonTradeSalary($0) : $0.salary }
        let partner = offer.partnerID
        let strategy = TradeValuation.strategy(for: partner, in: self)
        let partnerReceive = packageValue(
            teamID: partner,
            strategy: strategy,
            players: outgoing,
            picks: Array(offer.outgoingPicks),
            isGiving: false
        )
        let partnerGive = packageValue(
            teamID: partner,
            strategy: strategy,
            players: incoming,
            picks: Array(offer.incomingPicks),
            isGiving: true
        )
        let required = partnerGive * (1 + 0.03 * Double(5 - tradePatience(for: partner)))
            * difficulty.tradeThresholdMultiplier
        let q = required == 0 ? 0 : partnerReceive / required
        let interest = Self.interest(for: q)
        let verdict: TradeVerdict
        if rule.failure != nil {
            verdict = .invalid
        } else if q >= 1 {
            verdict = .accept
        } else if q >= 0.9 {
            verdict = .counter
        } else {
            verdict = .reject
        }
        let counter = (includeCounter && verdict == .counter) ? counterProposal(for: offer) : nil
        let userGiven = bundleValue(players: outgoing, picks: Array(offer.outgoingPicks))
        let userReceived = bundleValue(players: incoming, picks: Array(offer.incomingPicks))
        return TradeEvaluation(
            outgoing: outgoing,
            incoming: incoming,
            outgoingPicks: offer.outgoingPicks.sorted(by: tradePickOrder),
            incomingPicks: offer.incomingPicks.sorted(by: tradePickOrder),
            outgoingSalary: outgoing.reduce(0) { $0 + salaryBasis($1) },
            incomingSalary: incoming.reduce(0) { $0 + salaryBasis($1) },
            salaryMatches: rule.salaryMatches,
            salaryRatioMatches: rule.salaryRatioMatches,
            hardCapPasses: rule.hardCapPasses,
            problem: rule.check.problem,
            failure: rule.failure,
            verdict: verdict,
            interest: interest,
            partnerReceiveValue: partnerReceive,
            partnerRequiredValue: required,
            userGivenValue: userGiven,
            userReceivedValue: userReceived,
            assetNotes: assetNotes(for: offer, strategy: strategy),
            counterProposal: counter
        )
    }

    @discardableResult
    mutating func submit(_ offer: TradeOffer, force: Bool = false) throws -> Bool {
        guard tradeWindowOpen else { throw GameError.tradeWindowClosed }
        if !force, tradePatience(for: offer.partnerID) == 0 {
            throw GameError.tradePartnerUnavailable
        }
        let evaluation = try evaluate(offer, includeCounter: false)
        if let failure = evaluation.failure { throw failure }
        guard force || evaluation.verdict == .accept else {
            tradePatience[offer.partnerID] = max(0, tradePatience(for: offer.partnerID) - 1)
            return false
        }
        try executeTrade(
            teamA: userTeamID,
            teamB: offer.partnerID,
            packageA: TradePackage(playerIDs: offer.outgoingIDs, picks: offer.outgoingPicks),
            packageB: TradePackage(playerIDs: offer.incomingIDs, picks: offer.incomingPicks),
            kind: .user
        )
        return true
    }

    @discardableResult
    mutating func accept(_ proposal: TradeProposal) throws -> Bool {
        guard tradeWindowOpen else { throw GameError.tradeWindowClosed }
        guard proposal.partnerID != userTeamID, team(proposal.partnerID) != nil else {
            throw GameError.invalidTrade
        }
        try executeTrade(
            teamA: userTeamID,
            teamB: proposal.partnerID,
            packageA: TradePackage(playerIDs: proposal.outgoingIDs, picks: proposal.outgoingPicks),
            packageB: TradePackage(playerIDs: proposal.incomingIDs, picks: proposal.incomingPicks),
            kind: .user
        )
        return true
    }

    @discardableResult
    mutating func acceptIncomingTradeOffer(id: Int) throws -> Bool {
        guard tradeWindowOpen else { throw GameError.tradeWindowClosed }
        guard let offer = tradeOffers.first(where: { $0.id == id }), offer.expiresDay >= day else {
            throw GameError.invalidTrade
        }
        try executeTrade(
            teamA: offer.teamID,
            teamB: userTeamID,
            packageA: TradePackage(playerIDs: offer.userIncomingIDs, picks: offer.userIncomingPicks),
            packageB: TradePackage(playerIDs: offer.userOutgoingIDs, picks: offer.userOutgoingPicks),
            kind: .aiOffer
        )
        tradeOffers.removeAll { $0.id == id }
        return true
    }

    mutating func rejectIncomingTradeOffer(id: Int) {
        tradeOffers.removeAll { $0.id == id }
    }
}

fileprivate extension Season {
    var isOffseasonTradeWindow: Bool {
        tradeWindowOpen && day > leagueCalendar.tradeDeadlineDay
    }

    func nextSeasonTradeSalary(_ player: Player) -> Int {
        player.pendingContract?.salary ?? (player.contractYears >= 2 ? player.salary : 0)
    }

    func knownDraftRank(for pick: TradePick) -> Int? {
        guard pick.draftYear == previewDraftYear else { return nil }
        if let slot = draftState?.picks.first(where: { $0.asset(year: previewDraftYear) == pick }) {
            return slot.position
        }
        return publishedOrder(round: pick.round)?.firstIndex(of: pick.originalTeamID).map { $0 + 1 }
    }
}

private extension Season {
    var conferenceRanks: [Int: Int] {
        var ranks: [Int: Int] = [:]
        for conference in [Conference.east, .west] {
            for (index, record) in standings(conference).enumerated() {
                ranks[record.teamID] = index + 1
            }
        }
        return ranks
    }

    var tradableDraftYears: ClosedRange<Int> {
        let first = leagueCalendar.startYear + (day < leagueCalendar.draftRound1Day ? 1 : 2)
        return first...(first + 4)
    }

    var allTradablePicks: [TradePick] {
        let years = tradableDraftYears
        let pending = years.contains(previewDraftYear) ? [] : remainingDraftPicks.map { $0.asset(year: previewDraftYear) }
        return pending + years.flatMap { year in
            (1...2).flatMap { round in
                teams.map { TradePick(draftYear: year, round: round, originalTeamID: $0.id) }
            }
        }
    }

    static func interest(for q: Double) -> Double {
        min(1, max(0, (q - 0.7) / 0.4))
    }

    func validationContext() -> TradeValidationContext {
        let offseason = isOffseasonTradeWindow
        let playersByID = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0) })
        let rosters = Dictionary(grouping: players.filter { !$0.retired }, by: \.teamID)
        let tradeablePlayerIDs = Dictionary(uniqueKeysWithValues: teams.map { currentTeam in
            (currentTeam.id, Set(rosters[currentTeam.id, default: []].filter {
                isTradeable($0, from: currentTeam.id)
            }.map(\.id)))
        })
        let salaries = Dictionary(uniqueKeysWithValues: players.map {
            ($0.id, offseason ? nextSeasonTradeSalary($0) : $0.salary)
        })
        let payrolls = Dictionary(uniqueKeysWithValues: teams.map {
            ($0.id, offseason ? renewalCommittedPayroll(teamID: $0.id) : payroll($0.id))
        })
        return TradeValidationContext(
            playersByID: playersByID,
            tradeablePlayerIDsByTeam: tradeablePlayerIDs,
            salariesByPlayer: salaries,
            payrollByTeam: payrolls,
            rosterCountByTeam: rosters.mapValues(\.count)
        )
    }

    func valuationContext() -> TradeValuationContext {
        let neutralPlayers = Dictionary(uniqueKeysWithValues: players.map { ($0.id, neutralValue(of: $0)) })
        let picks = allTradablePicks
        let strengths = TradeValuation.teamStrengths(in: self)
        let strengthRanks = TradeValuation.strengthRanks(in: self, strengths: strengths)
        let neutralPicks = Dictionary(uniqueKeysWithValues: picks.map {
            ($0.key, TradeValuation.pickValue(of: $0, in: self, strengthRanks: strengthRanks))
        })
        let ranks = phase == .regularSeason && records.values.contains { $0.wins + $0.losses >= 15 }
            ? conferenceRanks : nil
        let strategies = Dictionary(uniqueKeysWithValues: teams.map {
            ($0.id, TradeValuation.strategy(for: $0.id, in: self, strengths: strengths, conferenceRanks: ranks))
        })
        var corePremia: [Int: [Int: Double]] = [:]
        for currentTeam in teams {
            let members = roster(currentTeam.id)
            let coreIDs = Set(members.sorted {
                if $0.rating != $1.rating { return $0.rating > $1.rating }
                return $0.id < $1.id
            }.prefix(3).map(\.id))
            corePremia[currentTeam.id] = Dictionary(uniqueKeysWithValues: members.map {
                ($0.id, TradeValuation.corePremium(for: $0, coreIDs: coreIDs))
            })
        }
        return TradeValuationContext(
            picksByTeam: Dictionary(grouping: picks, by: owner(of:)),
            neutralPlayerValues: neutralPlayers,
            neutralPickValues: neutralPicks,
            strategies: strategies,
            corePremiaByTeam: corePremia
        )
    }

    func packageValue(
        teamID: Int,
        strategy: TradeStrategy,
        players packagePlayers: [Player],
        picks: [TradePick],
        isGiving: Bool
    ) -> Double {
        let values = packagePlayers.map { player in
            let premium = isGiving ? TradeValuation.corePremium(for: player, teamID: teamID, in: self) : 0
            return neutralValue(of: player)
                * TradeValuation.strategyFactor(for: player, strategy: strategy)
                * (1 + premium)
        } + picks.map { pick in
            neutralValue(of: pick) * TradeValuation.strategyFactor(for: pick, strategy: strategy)
        }
        return TradeValuation.bundle(values)
    }

    func assetNotes(for offer: TradeOffer, strategy: TradeStrategy) -> [String] {
        var notes: [String] = []
        let partnerID = offer.partnerID
        for player in players where offer.outgoingIDs.contains(player.id) || offer.incomingIDs.contains(player.id) {
            let isPartnerAsset = offer.incomingIDs.contains(player.id)
            let factor = TradeValuation.strategyFactor(for: player, strategy: strategy)
            if factor != 1 {
                let percent = Int(((factor - 1) * 100).rounded())
                let label = percent > 0
                    ? "对方重视 +\(percent)%"
                    : "对方看低 −\(abs(percent))%"
                notes.append("\(player.name)：\(label)")
            }
            if isPartnerAsset {
                if let label = TradeValuation.corePremiumDetails(for: player, teamID: partnerID, in: self).label {
                    notes.append("\(player.name)：\(label)")
                }
            }
            if player.injuryState > 0 {
                let injury = player.injuryState <= 7
                    ? 0.97
                    : max(0.5, 1 - Double(player.injuryState) / 150)
                notes.append("\(player.name)：伤病 −\(Int(((1 - injury) * 100).rounded()))%")
            }
        }
        for pick in offer.outgoingPicks.union(offer.incomingPicks) {
            let factor = TradeValuation.strategyFactor(for: pick, strategy: strategy)
            if factor != 1 {
                let percent = Int(((factor - 1) * 100).rounded())
                let label = percent > 0
                    ? "对方重视 +\(percent)%"
                    : "对方看低 −\(abs(percent))%"
                notes.append("\(pick.draftYear) 年第 \(pick.round) 轮：\(label)")
            }
        }
        return notes
    }

    func tradeRuleResult(
        teamA: Int,
        teamB: Int,
        packageA: TradePackage,
        packageB: TradePackage,
        context: TradeValidationContext? = nil
    ) -> TradeRuleResult {
        guard teamA != teamB, team(teamA) != nil, team(teamB) != nil else {
            return TradeRuleResult(
                check: TradeRulesCheck(isValid: false, problem: GameError.invalidTrade.localizedDescription),
                failure: .invalidTrade,
                salaryMatches: false,
                salaryRatioMatches: false,
                hardCapPasses: false
            )
        }
        guard packageA.playerIDs.count <= 5, packageB.playerIDs.count <= 5,
              packageA.picks.count <= 4, packageB.picks.count <= 4 else {
            return TradeRuleResult(
                check: TradeRulesCheck(isValid: false, problem: GameError.tradeAssetLimit.localizedDescription),
                failure: .tradeAssetLimit,
                salaryMatches: false,
                salaryRatioMatches: false,
                hardCapPasses: false
            )
        }
        guard packageA.count > 0, packageB.count > 0 else {
            return TradeRuleResult(
                check: TradeRulesCheck(isValid: false, problem: GameError.invalidTrade.localizedDescription),
                failure: .invalidTrade,
                salaryMatches: false,
                salaryRatioMatches: false,
                hardCapPasses: false
            )
        }

        let playerIndex = context?.playersByID ?? Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0) })
        let playersA = packageA.playerIDs.compactMap { playerIndex[$0] }
        let playersB = packageB.playerIDs.compactMap { playerIndex[$0] }
        let validPlayersA = context.map {
            packageA.playerIDs.isSubset(of: $0.tradeablePlayerIDsByTeam[teamA, default: []])
        } ?? playersA.allSatisfy { isTradeable($0, from: teamA) }
        let validPlayersB = context.map {
            packageB.playerIDs.isSubset(of: $0.tradeablePlayerIDsByTeam[teamB, default: []])
        } ?? playersB.allSatisfy { isTradeable($0, from: teamB) }
        guard playersA.count == packageA.playerIDs.count,
              playersB.count == packageB.playerIDs.count,
              validPlayersA,
              validPlayersB,
              packageA.picks.allSatisfy({ isTradable($0, from: teamA) }),
              packageB.picks.allSatisfy({ isTradable($0, from: teamB) }) else {
            return TradeRuleResult(
                check: TradeRulesCheck(isValid: false, problem: GameError.invalidTrade.localizedDescription),
                failure: .invalidTrade,
                salaryMatches: false,
                salaryRatioMatches: false,
                hardCapPasses: false
            )
        }

        let offseason = isOffseasonTradeWindow
        let salary: (Player) -> Int = { player in
            context?.salariesByPlayer[player.id] ?? (offseason ? self.nextSeasonTradeSalary(player) : player.salary)
        }
        let outgoingA = playersA.reduce(0) { $0 + salary($1) }
        let outgoingB = playersB.reduce(0) { $0 + salary($1) }
        let payrollA = context?.payrollByTeam[teamA] ?? (offseason ? renewalCommittedPayroll(teamID: teamA) : payroll(teamA))
        let payrollB = context?.payrollByTeam[teamB] ?? (offseason ? renewalCommittedPayroll(teamID: teamB) : payroll(teamB))
        let payrollAfterA = payrollA - outgoingA + outgoingB
        let payrollAfterB = payrollB - outgoingB + outgoingA
        let userSalaryMatches = payrollAfterA <= salaryCap
            || Double(outgoingB) <= Double(outgoingA) * SalaryRules.tradeOverCapRatio
        let partnerSalaryMatches = payrollAfterB <= salaryCap
            || Double(outgoingA) <= Double(outgoingB) * SalaryRules.tradeOverCapRatio
        let hardCapViolationA = payrollAfterA > hardCap && payrollAfterA > payrollA
        let hardCapViolationB = payrollAfterB > hardCap && payrollAfterB > payrollB
        let salaryMatches = userSalaryMatches && partnerSalaryMatches
            && !hardCapViolationA && !hardCapViolationB
        let rosterA = context?.rosterCountByTeam[teamA] ?? roster(teamA).count
        let rosterB = context?.rosterCountByTeam[teamB] ?? roster(teamB).count
        let rosterAfterA = rosterA - playersA.count + playersB.count
        let rosterAfterB = rosterB - playersB.count + playersA.count
        let rosterProblem: String?
        if (rosterAfterA > SalaryRules.rosterMax && rosterAfterA > rosterA)
            || (rosterAfterB > SalaryRules.rosterMax && rosterAfterB > rosterB) {
            let teamID = rosterAfterA > SalaryRules.rosterMax && rosterAfterA > rosterA ? teamA : teamB
            rosterProblem = "\(team(teamID)?.name ?? "球队") 交易后超过 18 人"
        } else if (rosterAfterA < SalaryRules.rosterMin && rosterAfterA < rosterA)
                    || (rosterAfterB < SalaryRules.rosterMin && rosterAfterB < rosterB) {
            let teamID = rosterAfterA < SalaryRules.rosterMin && rosterAfterA < rosterA ? teamA : teamB
            rosterProblem = "\(team(teamID)?.name ?? "球队") 交易后不足 13 人"
        } else {
            rosterProblem = nil
        }
        let failure: GameError?
        let problem: String?
        if hardCapViolationA || hardCapViolationB {
            let teamID = hardCapViolationA ? teamA : teamB
            problem = "\(team(teamID)?.name ?? "球队") 交易后超过硬工资帽"
            failure = .salaryMismatch
        } else if !userSalaryMatches {
            problem = "\(team(teamA)?.name ?? "球队") 交易后超帽，收进薪金不能超过送出的 110%"
            failure = .salaryMismatch
        } else if !partnerSalaryMatches {
            problem = "\(team(teamB)?.name ?? "球队") 交易后超帽，收进薪金不能超过送出的 110%"
            failure = .salaryMismatch
        } else if let rosterProblem {
            problem = rosterProblem
            failure = .rosterLimit
        } else {
            problem = nil
            failure = nil
        }
        return TradeRuleResult(
            check: TradeRulesCheck(isValid: failure == nil, problem: problem),
            failure: failure,
            salaryMatches: salaryMatches,
            salaryRatioMatches: userSalaryMatches && partnerSalaryMatches,
            hardCapPasses: !hardCapViolationA && !hardCapViolationB
        )
    }

    func isTradeable(_ player: Player, from teamID: Int) -> Bool {
        guard player.teamID == teamID, !player.retired else { return false }
        guard isOffseasonTradeWindow else { return true }
        guard nextSeasonTradeSalary(player) > 0 else { return false }
        let asset = RenewalAsset(kind: .player, assetID: player.id)
        return !renewalNegotiations.contains {
            $0.asset == asset && $0.status == .negotiating
        }
    }

    mutating func executeTrade(
        teamA: Int,
        teamB: Int,
        packageA: TradePackage,
        packageB: TradePackage,
        kind: TradeRecord.Kind
    ) throws {
        guard tradeWindowOpen else { throw GameError.tradeWindowClosed }
        let rules = tradeRuleResult(teamA: teamA, teamB: teamB, packageA: packageA, packageB: packageB)
        if let failure = rules.failure { throw failure }
        let playersA = players.filter { packageA.playerIDs.contains($0.id) }
        let playersB = players.filter { packageB.playerIDs.contains($0.id) }
        func snapshots(_ players: [Player], _ picks: Set<TradePick>) -> [TradeAssetSnapshot] {
            players.sorted { $0.id < $1.id }.map {
                .player(TradePlayerSnapshot(id: $0.id, name: $0.name, position: $0.position, rating: $0.rating))
            } + picks.sorted(by: tradePickOrder).map(TradeAssetSnapshot.pick)
        }
        let receivedByA = snapshots(playersB, packageB.picks)
        let receivedByB = snapshots(playersA, packageA.picks)
        let rosterABefore = roster(teamA).count
        let rosterBBefore = roster(teamB).count
        for index in players.indices {
            if packageA.playerIDs.contains(players[index].id) {
                players[index].teamID = teamB
                if teamA == userTeamID { trainingPlans.removeValue(forKey: players[index].id) }
            } else if packageB.playerIDs.contains(players[index].id) {
                players[index].teamID = teamA
                if teamB == userTeamID { trainingPlans.removeValue(forKey: players[index].id) }
            }
        }
        let wasOnClock = awaitingUserDraftPick
        for pick in packageA.picks { pickOwners[pick.key] = teamB }
        for pick in packageB.picks { pickOwners[pick.key] = teamA }
        if var state = draftState {
            for index in state.picks.indices {
                let slot = state.picks[index]
                guard slot.playerID == nil, !slot.passed else { continue }
                let asset = slot.asset(year: previewDraftYear)
                guard packageA.picks.contains(asset) || packageB.picks.contains(asset) else { continue }
                state.picks[index].originalTeamID = asset.originalTeamID
                state.picks[index].teamID = owner(of: asset)
            }
            draftState = state
        }
        for playerID in packageA.playerIDs.union(packageB.playerIDs) {
            recentlyTradedDay[playerID] = day
        }
        for teamID in [teamA, teamB] where !validRotation(rotation(teamID), for: teamID) {
            try setRotation(Self.autoRotation(for: roster(teamID)), for: teamID)
        }
        let nextID = (tradeHistory.map(\.id).max() ?? 0) + 1
        tradeHistory.append(TradeRecord(
            id: nextID,
            seasonStartYear: leagueCalendar.startYear,
            day: day,
            teamA: teamA,
            teamB: teamB,
            teamAReceived: receivedByA,
            teamBReceived: receivedByB,
            kind: kind
        ))
        if tradeHistory.count > 300 {
            tradeHistory.removeFirst(tradeHistory.count - 300)
        }
        tradeRosterAudits.append(TradeRosterAudit(
            day: day,
            kind: kind,
            teamA: teamA,
            teamABefore: rosterABefore,
            teamAAfter: roster(teamA).count,
            teamB: teamB,
            teamBBefore: rosterBBefore,
            teamBAfter: roster(teamB).count
        ))
        if wasOnClock && !awaitingUserDraftPick { prepareDraft() }
        if day >= leagueCalendar.draftRound1Day && day <= leagueCalendar.draftRound2Day {
            let moved = packageA.picks.union(packageB.picks)
            tradeOffers.removeAll {
                !moved.isDisjoint(with: $0.userIncomingPicks) || !moved.isDisjoint(with: $0.userOutgoingPicks)
            }
        }
    }
}

private func tradeSubsets<Element>(_ values: [Element], maximumCount: Int) -> [[Element]] {
    var subsets: [[Element]] = [[]]
    guard maximumCount > 0 else { return subsets }
    func append(from start: Int, remaining: Int, current: [Element]) {
        guard remaining > 0, start < values.count else { return }
        for index in start..<values.count {
            let next = current + [values[index]]
            subsets.append(next)
            append(from: index + 1, remaining: remaining - 1, current: next)
        }
    }
    append(from: 0, remaining: maximumCount, current: [])
    return subsets
}

private extension Season {
    func candidatePlayers(
        from teamID: Int,
        valuedFor valuationTeamID: Int,
        validation: TradeValidationContext,
        valuation: TradeValuationContext
    ) -> [Player] {
        let tradablePlayers = roster(teamID)
            .filter { validation.tradeablePlayerIDsByTeam[teamID, default: []].contains($0.id) }
        let value: (Player) -> Double = { player in
            if valuationTeamID == userTeamID {
                return valuation.neutralPlayerValues[player.id, default: 0]
            }
            return valuation.value(teamID: valuationTeamID, player: player, isGiving: true)
        }
        let ranked = tradablePlayers.sorted {
            let left = value($0)
            let right = value($1)
            if left != right { return left > right }
            return $0.id < $1.id
        }
        let leading = Array(ranked.prefix(8))
        let leadingIDs = Set(leading.map(\.id))
        let salaryFillers = tradablePlayers
            .filter { !leadingIDs.contains($0.id) }
            .sorted {
                let left = validation.salariesByPlayer[$0.id, default: 0]
                let right = validation.salariesByPlayer[$1.id, default: 0]
                if left != right { return left > right }
                return $0.id < $1.id
            }
            .prefix(2)
            .map { $0 }
        return leading + salaryFillers
    }

    func candidatePicks(
        from teamID: Int,
        valuedFor valuationTeamID: Int,
        valuation: TradeValuationContext
    ) -> [TradePick] {
        valuation.picksByTeam[teamID, default: []].sorted {
            let left = valuationTeamID == userTeamID
                ? valuation.neutralPickValues[$0.key, default: 0]
                : valuation.value(teamID: valuationTeamID, pick: $0)
            let right = valuationTeamID == userTeamID
                ? valuation.neutralPickValues[$1.key, default: 0]
                : valuation.value(teamID: valuationTeamID, pick: $1)
            if left != right { return left > right }
            return tradePickOrder($0, $1)
        }
    }

    func tradePackages(
        base: TradePackage = TradePackage(),
        candidatePlayers: [Player],
        candidatePicks: [TradePick]
    ) -> [TradePackage] {
        guard base.playerIDs.count <= 5, base.picks.count <= 4 else { return [] }
        let availablePlayers = candidatePlayers.filter { !base.playerIDs.contains($0.id) }
        let availablePicks = candidatePicks.filter { !base.picks.contains($0) }
        let playerSets = tradeSubsets(availablePlayers, maximumCount: min(3, 5 - base.playerIDs.count))
        let pickSets = tradeSubsets(availablePicks, maximumCount: min(2, 4 - base.picks.count))
        var packages: [TradePackage] = []
        for playerSet in playerSets {
            for pickSet in pickSets {
                let package = TradePackage(
                    playerIDs: base.playerIDs.union(playerSet.map(\.id)),
                    picks: base.picks.union(pickSet)
                )
                if package.count > 0 { packages.append(package) }
            }
        }
        return packages
    }

    func packagePlayers(_ package: TradePackage, validation: TradeValidationContext) -> [Player] {
        package.playerIDs.compactMap { validation.playersByID[$0] }.sorted { $0.id < $1.id }
    }

    func neutralPackageValue(_ package: TradePackage, valuation: TradeValuationContext) -> Double {
        let values = package.playerIDs.compactMap { valuation.neutralPlayerValues[$0] }
            + package.picks.compactMap { valuation.neutralPickValues[$0.key] }
        return TradeValuation.bundle(values)
    }

    func valuedPackage(
        _ package: TradePackage,
        teamID: Int,
        isGiving: Bool,
        validation: TradeValidationContext,
        valuation: TradeValuationContext
    ) -> Double {
        valuation.bundleValue(
            teamID: teamID,
            players: packagePlayers(package, validation: validation),
            picks: Array(package.picks),
            isGiving: isGiving
        )
    }

    func partnerQ(
        teamID: Int,
        receives: TradePackage,
        gives: TradePackage,
        validation: TradeValidationContext,
        valuation: TradeValuationContext,
        patience: Int? = nil
    ) -> Double {
        let receiveValue = valuedPackage(
            receives,
            teamID: teamID,
            isGiving: false,
            validation: validation,
            valuation: valuation
        )
        let giveValue = valuedPackage(
            gives,
            teamID: teamID,
            isGiving: true,
            validation: validation,
            valuation: valuation
        )
        let required = giveValue
            * (1 + 0.03 * Double(5 - (patience ?? tradePatience(for: teamID))))
            * difficulty.tradeThresholdMultiplier
        return required == 0 ? 0 : receiveValue / required
    }

    func proposal(
        partnerID: Int,
        userGives: TradePackage,
        partnerGives: TradePackage,
        partnerQ: Double,
        valuation: TradeValuationContext
    ) -> TradeProposal {
        TradeProposal(
            partnerID: partnerID,
            outgoingIDs: userGives.playerIDs,
            incomingIDs: partnerGives.playerIDs,
            outgoingPicks: userGives.picks,
            incomingPicks: partnerGives.picks,
            userGain: neutralPackageValue(partnerGives, valuation: valuation)
                - neutralPackageValue(userGives, valuation: valuation),
            partnerQ: partnerQ,
            rulesCheck: TradeRulesCheck(isValid: true)
        )
    }

    func bestSeekProposals(
        outgoing userPackage: TradePackage,
        partnerIDs: [Int]
    ) throws -> [TradeProposal] {
        guard tradeWindowOpen else { throw GameError.tradeWindowClosed }
        guard userPackage.count > 0 else { throw GameError.invalidTrade }
        let validation = validationContext()
        let valuation = valuationContext()
        guard userPackage.playerIDs.allSatisfy({
            validation.tradeablePlayerIDsByTeam[userTeamID, default: []].contains($0)
        }), userPackage.picks.allSatisfy({
            isTradable($0, from: userTeamID)
        }) else {
            throw GameError.invalidTrade
        }
        let userValue = neutralPackageValue(userPackage, valuation: valuation)
        var bestByPartner: [Int: TradeProposal] = [:]
        for partnerID in partnerIDs.sorted() where partnerID != userTeamID {
            let players = candidatePlayers(
                from: partnerID,
                valuedFor: userTeamID,
                validation: validation,
                valuation: valuation
            )
            let picks = candidatePicks(from: partnerID, valuedFor: userTeamID, valuation: valuation)
            let receive = valuedPackage(userPackage, teamID: partnerID, isGiving: false,
                                        validation: validation, valuation: valuation)
            let threshold = (1 + 0.03 * Double(5 - tradePatience(for: partnerID))) * difficulty.tradeThresholdMultiplier
            let pickSets = tradeSubsets(picks, maximumCount: 2).map { group in
                (picks: group, values: group.map { valuation.value(teamID: partnerID, pick: $0) },
                 neutral: group.compactMap { valuation.neutralPickValues[$0.key] })
            }
            // All candidate picks are tradable; only the players change salary and roster eligibility.
            for group in tradeSubsets(players, maximumCount: 3) {
                let ids = Set(group.map(\.id))
                let sample = TradePackage(playerIDs: ids, picks: ids.isEmpty ? Set(picks.prefix(1)) : [])
                guard tradeRuleResult(teamA: userTeamID, teamB: partnerID, packageA: userPackage,
                                      packageB: sample, context: validation).failure == nil else { continue }
                let playerValues = group.map { valuation.value(teamID: partnerID, player: $0, isGiving: true) }
                let neutral = group.compactMap { valuation.neutralPlayerValues[$0.id] }
                for selected in pickSets where !ids.isEmpty || !selected.picks.isEmpty {
                    let give = TradeValuation.bundle(playerValues + selected.values)
                    let required = give * threshold
                    guard required > 0, receive >= required else { continue }
                    let gain = TradeValuation.bundle(neutral + selected.neutral) - userValue
                    let assetCount = userPackage.count + ids.count + selected.picks.count
                    if let best = bestByPartner[partnerID],
                       best.userGain > gain || (best.userGain == gain && best.assetCount <= assetCount) {
                        continue
                    }
                    bestByPartner[partnerID] = proposal(
                        partnerID: partnerID, userGives: userPackage,
                        partnerGives: TradePackage(playerIDs: ids, picks: Set(selected.picks)),
                        partnerQ: receive / required, valuation: valuation
                    )
                }
            }
        }
        return bestByPartner.values.sorted {
            if $0.userGain != $1.userGain { return $0.userGain > $1.userGain }
            if $0.assetCount != $1.assetCount { return $0.assetCount < $1.assetCount }
            return $0.partnerID < $1.partnerID
        }
    }

    func counterProposal(for offer: TradeOffer) -> TradeProposal? {
        let partnerID = offer.partnerID
        let userPackage = TradePackage(playerIDs: offer.outgoingIDs, picks: offer.outgoingPicks)
        let partnerPackage = TradePackage(playerIDs: offer.incomingIDs, picks: offer.incomingPicks)
        let validation = validationContext()
        let valuation = valuationContext()
        let userPlayers = roster(userTeamID).filter {
            validation.tradeablePlayerIDsByTeam[userTeamID, default: []].contains($0.id)
                && !userPackage.playerIDs.contains($0.id)
        }.sorted {
            let left = valuation.value(teamID: partnerID, player: $0, isGiving: false)
            let right = valuation.value(teamID: partnerID, player: $1, isGiving: false)
            if left != right { return left < right }
            return $0.id < $1.id
        }
        let userPicks = valuation.picksByTeam[userTeamID, default: []]
            .filter { !userPackage.picks.contains($0) }
            .sorted {
                let left = valuation.value(teamID: partnerID, pick: $0)
                let right = valuation.value(teamID: partnerID, pick: $1)
                if left != right { return left < right }
                return tradePickOrder($0, $1)
            }
        var additions: [(TradePackage, Double)] = []
        for player in userPlayers {
            let package = TradePackage(playerIDs: userPackage.playerIDs.union([player.id]), picks: userPackage.picks)
            guard package.playerIDs.count <= 5 else { continue }
            let rules = tradeRuleResult(teamA: userTeamID, teamB: partnerID, packageA: package, packageB: partnerPackage, context: validation)
            guard rules.failure == nil else { continue }
            let q = partnerQ(teamID: partnerID, receives: package, gives: partnerPackage, validation: validation, valuation: valuation)
            if q >= 1 { additions.append((package, valuation.value(teamID: partnerID, player: player, isGiving: false))) }
        }
        for pick in userPicks {
            let package = TradePackage(playerIDs: userPackage.playerIDs, picks: userPackage.picks.union([pick]))
            guard package.picks.count <= 4 else { continue }
            let rules = tradeRuleResult(teamA: userTeamID, teamB: partnerID, packageA: package, packageB: partnerPackage, context: validation)
            guard rules.failure == nil else { continue }
            let q = partnerQ(teamID: partnerID, receives: package, gives: partnerPackage, validation: validation, valuation: valuation)
            if q >= 1 { additions.append((package, valuation.value(teamID: partnerID, pick: pick))) }
        }
        if let chosen = additions.min(by: {
            if $0.1 != $1.1 { return $0.1 < $1.1 }
            return $0.0.count < $1.0.count
        }) {
            let q = partnerQ(teamID: partnerID, receives: chosen.0, gives: partnerPackage, validation: validation, valuation: valuation)
            return proposal(partnerID: partnerID, userGives: chosen.0, partnerGives: partnerPackage, partnerQ: q, valuation: valuation)
        }

        let originalGiveValue = valuedPackage(partnerPackage, teamID: partnerID, isGiving: true, validation: validation, valuation: valuation)
        var reductions: [(TradePackage, Double)] = []
        for id in partnerPackage.playerIDs.sorted() {
            let reduced = TradePackage(playerIDs: partnerPackage.playerIDs.subtracting([id]), picks: partnerPackage.picks)
            guard reduced.count > 0 else { continue }
            let rules = tradeRuleResult(teamA: userTeamID, teamB: partnerID, packageA: userPackage, packageB: reduced, context: validation)
            guard rules.failure == nil else { continue }
            let q = partnerQ(teamID: partnerID, receives: userPackage, gives: reduced, validation: validation, valuation: valuation)
            guard q >= 1 else { continue }
            let loss = originalGiveValue - valuedPackage(reduced, teamID: partnerID, isGiving: true, validation: validation, valuation: valuation)
            reductions.append((reduced, loss))
        }
        for pick in partnerPackage.picks.sorted(by: tradePickOrder) {
            let reduced = TradePackage(playerIDs: partnerPackage.playerIDs, picks: partnerPackage.picks.subtracting([pick]))
            guard reduced.count > 0 else { continue }
            let rules = tradeRuleResult(teamA: userTeamID, teamB: partnerID, packageA: userPackage, packageB: reduced, context: validation)
            guard rules.failure == nil else { continue }
            let q = partnerQ(teamID: partnerID, receives: userPackage, gives: reduced, validation: validation, valuation: valuation)
            guard q >= 1 else { continue }
            let loss = originalGiveValue - valuedPackage(reduced, teamID: partnerID, isGiving: true, validation: validation, valuation: valuation)
            reductions.append((reduced, loss))
        }
        guard let chosen = reductions.min(by: {
            if $0.1 != $1.1 { return $0.1 < $1.1 }
            return $0.0.count < $1.0.count
        }) else { return nil }
        let q = partnerQ(teamID: partnerID, receives: userPackage, gives: chosen.0, validation: validation, valuation: valuation)
        return proposal(partnerID: partnerID, userGives: userPackage, partnerGives: chosen.0, partnerQ: q, valuation: valuation)
    }

    mutating func processDailyTradeEvents(on simulatedDay: Int) -> [IncomingTradeOffer] {
        if simulatedDay - tradePatienceRestoredDay >= 5 {
            let restores = (simulatedDay - tradePatienceRestoredDay) / 5
            for currentTeam in teams {
                tradePatience[currentTeam.id] = min(5, tradePatience(for: currentTeam.id) + restores)
            }
            tradePatienceRestoredDay += restores * 5
        }
        guard tradeWindowOpen else { return [] }
        let expired = tradeOffers.filter { $0.expiresDay < simulatedDay }
        expiredTradeOfferCount += expired.count
        let currentOffers = tradeOffers
        tradeOffers = currentOffers.filter {
            $0.expiresDay >= simulatedDay && offerAssetsRemainValid($0)
        }

        var newOffers: [IncomingTradeOffer] = []
        if tradeOffers.count < 3, random.unit() < 0.20,
           let offer = createAIUserOffer(on: simulatedDay) {
            tradeOffers.append(offer)
            newOffers.append(offer)
        }
        if random.unit() < TradeRules.aiAIDailyProbability {
            createAITrade(on: simulatedDay)
        }
        return newOffers
    }

    func offerAssetsRemainValid(_ offer: IncomingTradeOffer) -> Bool {
        let packageA = TradePackage(playerIDs: offer.userIncomingIDs, picks: offer.userIncomingPicks)
        let packageB = TradePackage(playerIDs: offer.userOutgoingIDs, picks: offer.userOutgoingPicks)
        let validation = validationContext()
        return packageA.playerIDs.allSatisfy {
            validation.tradeablePlayerIDsByTeam[offer.teamID, default: []].contains($0)
        } && packageB.playerIDs.allSatisfy {
            validation.tradeablePlayerIDsByTeam[userTeamID, default: []].contains($0)
        } && packageA.picks.allSatisfy {
            isTradable($0, from: offer.teamID)
        } && packageB.picks.allSatisfy {
            isTradable($0, from: userTeamID)
        }
    }

    mutating func createAIUserOffer(on simulatedDay: Int) -> IncomingTradeOffer? {
        let currentOffers = Set(tradeOffers.map(\.teamID))
        let eligibleTeams = teams.filter {
            $0.id != userTeamID && tradePatience(for: $0.id) > 0 && !currentOffers.contains($0.id)
        }.sorted { $0.id < $1.id }
        guard !eligibleTeams.isEmpty else { return nil }
        let partnerID = eligibleTeams[Self.randomInt(0...(eligibleTeams.count - 1), random: &random)].id
        let validation = validationContext()
        let valuation = valuationContext()
        let targets = roster(userTeamID)
            .filter {
                validation.tradeablePlayerIDsByTeam[userTeamID, default: []].contains($0.id)
                    && !isRecentlyTraded($0.id, on: simulatedDay)
            }
            .sorted {
                let left = valuation.value(teamID: partnerID, player: $0, isGiving: false)
                let right = valuation.value(teamID: partnerID, player: $1, isGiving: false)
                if left != right { return left > right }
                return $0.id < $1.id
            }
            .prefix(8)
        let targetOptions = Array(targets)
        guard !targetOptions.isEmpty else { return nil }
        let target = targetOptions[Self.randomInt(0...(targetOptions.count - 1), random: &random)]
        let userPackage = TradePackage(playerIDs: [target.id])
        let players = candidatePlayers(from: partnerID, valuedFor: userTeamID, validation: validation, valuation: valuation)
        let picks = candidatePicks(from: partnerID, valuedFor: userTeamID, valuation: valuation)
        var best: (TradePackage, Double, Double)?
        for package in tradePackages(candidatePlayers: players, candidatePicks: picks) {
            let rules = tradeRuleResult(teamA: userTeamID, teamB: partnerID, packageA: userPackage, packageB: package, context: validation)
            guard rules.failure == nil else { continue }
            let q = partnerQ(teamID: partnerID, receives: userPackage, gives: package, validation: validation, valuation: valuation)
            guard q >= 1 else { continue }
            let gain = neutralPackageValue(package, valuation: valuation)
                - neutralPackageValue(userPackage, valuation: valuation)
            if let current = best {
                if gain > current.1 || (gain == current.1 && package.count < current.0.count) {
                    best = (package, gain, q)
                }
            } else {
                best = (package, gain, q)
            }
        }
        guard let best else { return nil }
        let id = leagueCalendar.startYear * 10_000 + simulatedDay * 10 + tradeOffers.count + 1
        return IncomingTradeOffer(
            id: id,
            teamID: partnerID,
            createdDay: simulatedDay,
            expiresDay: simulatedDay + 5,
            userOutgoingIDs: userPackage.playerIDs,
            userIncomingIDs: best.0.playerIDs,
            userOutgoingPicks: userPackage.picks,
            userIncomingPicks: best.0.picks
        )
    }

    mutating func createAITrade(on simulatedDay: Int) {
        let aiTeams = teams.filter { $0.id != userTeamID }.sorted { $0.id < $1.id }
        guard aiTeams.count > 1 else { return }
        let validation = validationContext()
        let valuation = valuationContext()
        for _ in 0..<10 {
            let teamA = aiTeams[Self.randomInt(0...(aiTeams.count - 1), random: &random)].id
            let strategyA = valuation.strategies[teamA]
            let otherTeams = aiTeams.filter { $0.id != teamA }
            let differentStanceTeams = otherTeams.filter {
                valuation.strategies[$0.id] != strategyA
            }
            let teamBPool = differentStanceTeams.isEmpty ? otherTeams : differentStanceTeams
            let teamB = teamBPool[Self.randomInt(0...(teamBPool.count - 1), random: &random)].id

            let targetPlayers = roster(teamB)
                .filter {
                    validation.tradeablePlayerIDsByTeam[teamB, default: []].contains($0.id)
                        && !isRecentlyTraded($0.id, on: simulatedDay)
                }
                .sorted { $0.id < $1.id }
            let targetOptions = targetPlayers.map { player in
                WeightedAITradeTarget(
                    target: .player(player),
                    gap: valuation.value(teamID: teamA, player: player, isGiving: false)
                        - valuation.value(teamID: teamB, player: player, isGiving: true)
                )
            } + valuation.picksByTeam[teamB, default: []].sorted(by: tradePickOrder).map { pick in
                WeightedAITradeTarget(
                    target: .pick(pick),
                    gap: valuation.value(teamID: teamA, pick: pick)
                        - valuation.value(teamID: teamB, pick: pick)
                )
            }
            let positiveTargets = targetOptions.filter { $0.gap > 0 }
            guard let target = weightedAITradeTarget(from: positiveTargets) else {
                aiTradeAttemptFailures.record(.noGapCandidate)
                continue
            }
            let teamBPackage = target.target.package
            let playersA = candidatePlayers(from: teamA, valuedFor: teamB, validation: validation, valuation: valuation)
            let picksA = candidatePicks(from: teamA, valuedFor: teamB, valuation: valuation)
            var best: (TradePackage, Double, Int)?
            var hasRulesPassingPackage = false
            var hasRulesRejectedPackage = false
            for packageA in tradePackages(candidatePlayers: playersA, candidatePicks: picksA) {
                guard !packageA.playerIDs.isEmpty || !teamBPackage.playerIDs.isEmpty else { continue }
                let rules = tradeRuleResult(
                    teamA: teamA,
                    teamB: teamB,
                    packageA: packageA,
                    packageB: teamBPackage,
                    context: validation
                )
                guard rules.failure == nil else {
                    hasRulesRejectedPackage = true
                    continue
                }
                hasRulesPassingPackage = true
                let qA = partnerQ(
                    teamID: teamA,
                    receives: teamBPackage,
                    gives: packageA,
                    validation: validation,
                    valuation: valuation,
                    patience: 5
                )
                guard qA >= 1.01 else { continue }
                let qB = partnerQ(
                    teamID: teamB,
                    receives: packageA,
                    gives: teamBPackage,
                    validation: validation,
                    valuation: valuation,
                    patience: 5
                )
                guard qB >= 1 else { continue }
                let givenValue = valuedPackage(
                    packageA,
                    teamID: teamA,
                    isGiving: true,
                    validation: validation,
                    valuation: valuation
                )
                if let current = best {
                    if givenValue < current.1 || (givenValue == current.1 && packageA.count < current.2) {
                        best = (packageA, givenValue, packageA.count)
                    }
                } else {
                    best = (packageA, givenValue, packageA.count)
                }
            }
            guard let best else {
                aiTradeAttemptFailures.record(
                    !hasRulesPassingPackage && hasRulesRejectedPackage ? .rules : .noPackageFound
                )
                continue
            }
            do {
                try executeTrade(
                    teamA: teamA,
                    teamB: teamB,
                    packageA: best.0,
                    packageB: teamBPackage,
                    kind: .ai
                )
                return
            } catch {
                aiTradeAttemptFailures.record(.rules)
            }
        }
    }

    mutating func weightedAITradeTarget(
        from candidates: [WeightedAITradeTarget]
    ) -> WeightedAITradeTarget? {
        let total = candidates.reduce(0) { $0 + $1.gap }
        guard total > 0 else { return nil }
        let threshold = random.unit() * total
        var cumulative = 0.0
        for candidate in candidates {
            cumulative += candidate.gap
            if threshold < cumulative { return candidate }
        }
        return candidates.last
    }

    func isRecentlyTraded(_ playerID: Int, on simulatedDay: Int) -> Bool {
        guard let tradedDay = recentlyTradedDay[playerID] else { return false }
        return simulatedDay - tradedDay < 30
    }
}

extension Season {
    func tradeCandidatePlayerIDs(from teamID: Int, valuedFor valuationTeamID: Int) -> [Int] {
        let validation = validationContext()
        let valuation = valuationContext()
        return candidatePlayers(
            from: teamID,
            valuedFor: valuationTeamID,
            validation: validation,
            valuation: valuation
        ).map(\.id)
    }

    mutating func processDailyTrades(on simulatedDay: Int) -> [IncomingTradeOffer] {
        guard aiTradingEnabled else { return [] }
        return processDailyTradeEvents(on: simulatedDay)
    }
}

public extension Season {
    func seekOffers(outgoingIDs: Set<Int>, outgoingPicks: Set<TradePick>) throws -> [TradeProposal] {
        let package = TradePackage(playerIDs: outgoingIDs, picks: outgoingPicks)
        return try bestSeekProposals(
            outgoing: package,
            partnerIDs: teams.map(\.id).filter { $0 != userTeamID }
        ).prefix(10).map { $0 }
    }

    func askPartner(
        partnerID: Int,
        outgoingIDs: Set<Int>,
        outgoingPicks: Set<TradePick>,
        incomingIDs: Set<Int>,
        incomingPicks: Set<TradePick>
    ) throws -> [TradeProposal] {
        guard tradeWindowOpen else { throw GameError.tradeWindowClosed }
        guard partnerID != userTeamID, team(partnerID) != nil else { throw GameError.invalidTrade }
        guard tradePatience(for: partnerID) > 0 else { throw GameError.tradePartnerUnavailable }
        let userPackage = TradePackage(playerIDs: outgoingIDs, picks: outgoingPicks)
        let requestedPartnerPackage = TradePackage(playerIDs: incomingIDs, picks: incomingPicks)
        if requestedPartnerPackage.count == 0 {
            guard userPackage.count > 0 else { return [] }
            return try bestSeekProposals(outgoing: userPackage, partnerIDs: [partnerID]).prefix(3).map { $0 }
        }
        let validation = validationContext()
        let valuation = valuationContext()
        let players = candidatePlayers(
            from: userTeamID,
            valuedFor: partnerID,
            validation: validation,
            valuation: valuation
        )
        let picks = candidatePicks(from: userTeamID, valuedFor: partnerID, valuation: valuation)
        var proposals: [TradeProposal] = []
        for package in tradePackages(base: userPackage, candidatePlayers: players, candidatePicks: picks) {
            let rules = tradeRuleResult(
                teamA: userTeamID,
                teamB: partnerID,
                packageA: package,
                packageB: requestedPartnerPackage,
                context: validation
            )
            guard rules.failure == nil else { continue }
            let q = partnerQ(
                teamID: partnerID,
                receives: package,
                gives: requestedPartnerPackage,
                validation: validation,
                valuation: valuation
            )
            guard q >= 1 else { continue }
            proposals.append(proposal(
                partnerID: partnerID,
                userGives: package,
                partnerGives: requestedPartnerPackage,
                partnerQ: q,
                valuation: valuation
            ))
        }
        return proposals.sorted {
            let left = neutralPackageValue(TradePackage(playerIDs: $0.outgoingIDs, picks: $0.outgoingPicks), valuation: valuation)
            let right = neutralPackageValue(TradePackage(playerIDs: $1.outgoingIDs, picks: $1.outgoingPicks), valuation: valuation)
            if left != right { return left < right }
            if $0.assetCount != $1.assetCount { return $0.assetCount < $1.assetCount }
            return $0.id < $1.id
        }.prefix(3).map { $0 }
    }
}
