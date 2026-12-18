import Foundation

public struct PeriodPlan: Codable, Equatable, Sendable {
    public enum Attack: String, Codable, CaseIterable, Sendable {
        case balanced = "均衡", paint = "冲筐", perimeter = "三分"
    }
    public enum Defense: String, Codable, CaseIterable, Sendable {
        case balanced = "均衡", protectRim = "护框", closeOut = "扑外线"
    }
    public enum Pace: String, Codable, CaseIterable, Sendable {
        case normal = "常规", slow = "压节奏", fast = "提速"
    }
    public enum Timing: String, Codable, CaseIterable, Sendable {
        case normal = "常规", quick = "抢攻", hold = "压时间"

        func seconds(normal: Int, secondChance: Bool) -> Int {
            let limit = secondChance ? 14 : 24
            switch self {
            case .normal: return min(normal, limit)
            case .quick: return 5
            case .hold: return limit
            }
        }
    }
    public var attack: Attack
    public var defense: Defense
    public var pace: Pace
    public var scorerID: Int?
    public var pressureID: Int?
    public var timing: Timing?
    public var tacticalFoul: Bool?

    public init(attack: Attack = .balanced, defense: Defense = .balanced,
                pace: Pace = .normal, scorerID: Int? = nil, pressureID: Int? = nil,
                timing: Timing? = nil, tacticalFoul: Bool? = nil) {
        self.attack = attack
        self.defense = defense
        self.pace = pace
        self.scorerID = scorerID
        self.pressureID = pressureID
        self.timing = timing
        self.tacticalFoul = tacticalFoul
    }
}

public enum TacticalFoul: String, Sendable {
    case inbound = "对方边线球"
    case bonus = "对方两罚"

    public static let seconds = 2

    static func outcome(events: [PlayByPlayEvent], period: Int, defending: Int) -> TacticalFoul {
        let limit = period > 4 ? 3 : 4
        var count = 0
        for event in events.reversed() {
            guard event.period == period else { break }
            guard event.kind == .foul, event.teamID == defending else { continue }
            count += 1
            if event.clockSeconds <= 120 || count >= limit { return .bonus }
        }
        return .inbound
    }
}

public struct CourtsideBreak: Codable, Sendable {
    public let result: GameResult
    public let plans: [PeriodPlan]
    var latePlans: [Int: [PeriodPlan]]?
    var possessionRule: PossessionRule?

    public var inPossessionMode: Bool {
        latePlans?[plans.count] != nil && result.playByPlay.last?.kind != .periodEnd
    }

    public var nextPeriod: Int { inPossessionMode ? plans.count : plans.count + 1 }
    public var currentPlan: PeriodPlan {
        var plan = latePlans?[plans.count]?.last ?? plans.last ?? PeriodPlan()
        plan.timing = nil
        plan.tacticalFoul = nil
        return plan
    }

    public func foulOutcome(for teamID: Int) -> TacticalFoul? {
        guard inPossessionMode, possessionRule == .liveRebounds, secondsLeft > TacticalFoul.seconds,
              result.fixture.includes(teamID), attackingTeamID == result.fixture.opponent(of: teamID) else { return nil }
        let box = teamID == result.home.teamID ? result.home : result.away
        guard box.players.contains(where: { $0.minutes > 0 && $0.fouls < 6 }) else { return nil }
        return TacticalFoul.outcome(events: result.playByPlay, period: nextPeriod, defending: teamID)
    }

    public var canChooseTiming: Bool { inPossessionMode && possessionRule == .liveRebounds }

    public func timingCost(_ timing: PeriodPlan.Timing) -> Int {
        min(secondsLeft, timing.seconds(normal: 14, secondChance: result.playByPlay.last?.kind == .offensiveRebound))
    }

    public var nextPossession: Int? {
        inPossessionMode ? latePlans?[plans.count]?.count : nil
    }

    public var secondsLeft: Int {
        guard let nextPossession else { return 0 }
        return nextPossession == 0 ? 120 : result.playByPlay.last?.clockSeconds ?? 0
    }

    public var attackingTeamID: Int? {
        guard inPossessionMode, let last = result.playByPlay.last else { return nil }
        if possessionRule == .liveRebounds {
            switch last.kind {
            case .offensiveRebound, .defensiveRebound, .steal: return last.teamID
            default: return result.fixture.opponent(of: last.teamID)
            }
        }
        // A single trip can include a foul, several free throws and a rebound at one timestamp.
        let events = result.playByPlay.reversed().prefix { $0.kind != .periodStart }
        let trips = Set(events.map(\.clockSeconds)).count
        return trips.isMultiple(of: 2) ? result.fixture.homeID : result.fixture.awayID
    }

    var validStop: Bool {
        let number = plans.count
        guard let last = result.playByPlay.last, last.period == number else { return false }
        for (period, decisions) in latePlans ?? [:] {
            guard period >= 4, period <= number else { return false }
            let clocks = result.playByPlay.lazy.filter {
                $0.period == period && $0.clockSeconds <= 120 && $0.kind != .periodEnd
            }.map(\.clockSeconds)
            guard Set(clocks).count == decisions.count else { return false }
        }
        if inPossessionMode { return number >= 4 && secondsLeft > 0 && secondsLeft <= 120 }
        return last.kind == .periodEnd && (number < 4 || result.home.points == result.away.points)
    }
}

struct GameCoaching {
    let teamID: Int
    let plans: [PeriodPlan]
    let stopAtBreak: Bool
    var latePlans: [Int: [PeriodPlan]] = [:]
    var finishPlan: PeriodPlan?

    func plan(for period: Int) -> PeriodPlan {
        plans.indices.contains(period - 1) ? plans[period - 1] : finishPlan ?? plans.last ?? PeriodPlan()
    }
}
