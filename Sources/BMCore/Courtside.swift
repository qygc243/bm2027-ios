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
    public var attack: Attack
    public var defense: Defense
    public var pace: Pace
    public var scorerID: Int?

    public init(attack: Attack = .balanced, defense: Defense = .balanced,
                pace: Pace = .normal, scorerID: Int? = nil) {
        self.attack = attack
        self.defense = defense
        self.pace = pace
        self.scorerID = scorerID
    }
}

public struct CourtsideBreak: Codable, Sendable {
    public let result: GameResult
    public let plans: [PeriodPlan]
}

struct GameCoaching {
    let teamID: Int
    let plans: [PeriodPlan]
    let stopAtBreak: Bool

    func plan(for period: Int) -> PeriodPlan {
        plans.indices.contains(period - 1) ? plans[period - 1] : plans.last ?? PeriodPlan()
    }
}
