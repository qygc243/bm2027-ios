import Foundation

public enum RenewalAssetKind: String, Codable, Equatable, Hashable, Sendable {
    case player
    case coach
}

public struct RenewalAsset: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let kind: RenewalAssetKind
    public let assetID: Int

    public var key: String { "\(kind.rawValue)-\(assetID)" }
    public var id: String { key }

    public init(kind: RenewalAssetKind, assetID: Int) {
        self.kind = kind
        self.assetID = assetID
    }
}

public struct PendingContract: Codable, Equatable, Sendable {
    public let salary: Int
    public let years: Int

    public init(salary: Int, years: Int) {
        self.salary = salary
        self.years = years
    }
}

public enum RenewalNegotiationStatus: String, Codable, Equatable, Sendable {
    case notStarted
    case negotiating
    case signed
    case broken
}

public struct RenewalMessage: Codable, Equatable, Identifiable, Sendable {
    public enum Speaker: String, Codable, Equatable, Sendable {
        case player
        case manager
    }

    public let id: Int
    public let speaker: Speaker
    public let text: String

    public init(id: Int, speaker: Speaker, text: String) {
        self.id = id
        self.speaker = speaker
        self.text = text
    }
}

public struct RenewalNegotiation: Codable, Equatable, Identifiable, Sendable {
    public let startYear: Int
    public let asset: RenewalAsset
    public let askYears: Int
    public let askStep: Int
    public var status: RenewalNegotiationStatus
    public var patience: Int
    public var attempts: Int
    public var counterStep: Int?
    public var counterYears: Int?
    public var history: [RenewalMessage]

    public var id: String { "\(startYear)-\(asset.key)" }
    public var initialOfferStep: Int { max(-20, askStep - 6) }

    public init(startYear: Int, asset: RenewalAsset, askYears: Int, askStep: Int) {
        self.startYear = startYear
        self.asset = asset
        self.askYears = askYears
        self.askStep = askStep
        status = .notStarted
        patience = 5
        attempts = 0
        counterStep = nil
        counterYears = nil
        history = []
    }
}

public struct RenewalOfferOutcome: Equatable, Sendable {
    public enum Result: Equatable, Sendable {
        case accepted
        case countered
        case broken
        case capExceeded
        case unavailable
    }

    public let result: Result
    public let negotiation: RenewalNegotiation?

    public init(result: Result, negotiation: RenewalNegotiation?) {
        self.result = result
        self.negotiation = negotiation
    }
}

public enum RenewalRules {
    public static func salaryBase(for player: Player) -> Int {
        let rating = player.rating
        let ageDivisor = player.age / 3 == 10 ? 9 : player.age / 3
        let rawValue = max(rating, 60) + player.potential - ageDivisor - 40
        let value = Double(abs(rawValue) * rawValue) / 12 - 10
        var amount = Int(value * value / 3 * 200)
        if amount > 2_000_000 && player.age < 34 && rating < 80 {
            amount = 2_000_000
        }

        var adjusted = amount * (player.secondaryPosition == nil ? 10 : 11)
        if adjusted >= 960_000 {
            adjusted = adjusted / 792 * 792
        }
        if rating < 80 {
            if rating < 70 {
                adjusted += 800_000
            } else if rating < 75 {
                adjusted += 1_500_000
            } else {
                adjusted += 2_000_000
            }
        }
        let maximum = 0x2AEA540
        if adjusted > maximum {
            adjusted = maximum + (adjusted - maximum) * 2 / 10
        }
        let rings = player.honors.rings
        return abs(adjusted * (rings + 30) / 30)
    }

    public static func salaryBase(for coach: Coach) -> Int {
        coach.techDev * 1_200_000
            + (coach.techLevel + 6) * 750_000
            - (coach.age > 55 ? 100_000 : 0)
    }

    public static func scaledSalaryBase(for player: Player, salaryIndex: Double) -> Int {
        SalaryRules.scaled(salaryBase(for: player), index: salaryIndex)
    }

    public static func scaledSalaryBase(for coach: Coach, salaryIndex: Double) -> Int {
        SalaryRules.scaled(salaryBase(for: coach), index: salaryIndex)
    }

    public static func salary(base: Int, step: Int) -> Int {
        let boundedStep = min(20, max(-20, step))
        return abs((base + boundedStep * base / 130) / 1_000 * 1_000)
    }

    public static func probability(years: Int, step: Int, loyalty: Int?, askYears: Int) -> Int {
        let boundedStep = min(20, max(-20, step))
        let boundedYears = min(years, askYears)
        let index = Double(boundedStep + 20) / 5
        var value = Double(boundedYears * 4 - 25 + 40) + (index * 8 - 21)
        if let loyalty {
            value += Double(loyalty - 3) * 15
        }
        if value < -10 { return 0 }
        if value < 10 { return 10 }
        if value > 100 { return 100 }
        return Int(value.rounded())
    }

    public static func askingStep(years: Int, loyalty: Int?, maximumYears: Int = 6) -> Int {
        for step in -20...20 where probability(
            years: years,
            step: step,
            loyalty: loyalty,
            askYears: maximumYears
        ) >= 75 {
            return step
        }
        return 20
    }

    static func respond(
        negotiation: inout RenewalNegotiation,
        offeredYears: Int,
        offeredStep: Int,
        salary: Int,
        accepted: Bool,
        counterSalary: (Int) -> Int?
    ) -> RenewalOfferOutcome.Result {
        negotiation.attempts += 1
        negotiation.history.append(RenewalMessage(
            id: negotiation.attempts * 2,
            speaker: .manager,
            text: "报价：\(offeredYears) 年，年薪 \(salary.formatted())."
        ))
        if accepted {
            negotiation.status = .signed
            negotiation.history.append(RenewalMessage(
                id: negotiation.attempts * 2 + 1,
                speaker: .player,
                text: "好，我接受这份合同。"
            ))
            return .accepted
        }

        negotiation.patience = max(0, negotiation.patience - 1)
        if negotiation.patience == 0 {
            negotiation.status = .broken
            negotiation.history.append(RenewalMessage(
                id: negotiation.attempts * 2 + 1,
                speaker: .player,
                text: "谈崩了，本赛季不会再与你续约。"
            ))
            return .broken
        }

        let progress = min(0.6, 0.15 * Double(negotiation.attempts))
        let proposedCounter = offeredStep < negotiation.askStep
            ? negotiation.askStep - Int((Double(negotiation.askStep - offeredStep) * progress).rounded())
            : offeredStep
        negotiation.counterStep = min(proposedCounter, negotiation.counterStep ?? 20)
        negotiation.counterYears = negotiation.askYears
        negotiation.status = .negotiating
        let counter = negotiation.counterStep.flatMap(counterSalary) ?? salary
        let response: String
        if offeredStep >= negotiation.askStep && offeredYears != negotiation.askYears {
            response = "钱没问题，但我想要 \(negotiation.askYears) 年：\(counter.formatted())，就这么定。"
        } else if offeredStep >= negotiation.askStep {
            response = "让我再想想……这样吧：\(counter.formatted())，马上签。"
        } else if negotiation.attempts == 1 {
            response = "太低了，至少 \(counter.formatted())。"
        } else {
            response = "可以再近一点：\(counter.formatted())，就这么定。"
        }
        negotiation.history.append(RenewalMessage(
            id: negotiation.attempts * 2 + 1,
            speaker: .player,
            text: response
        ))
        return .countered
    }

    static func yearsContract(for player: Player, random: inout GameRandom) -> Int {
        let range: ClosedRange<Int>
        switch player.age {
        case ...25: range = 2...6
        case 26...30: range = 1...6
        case 31...34: range = 1...4
        default: range = 1...2
        }
        return min(6, max(1, Season.randomInt(range, random: &random)))
    }

    static func yearsContract(for coach: Coach, random: inout GameRandom) -> Int {
        let range = coach.age >= 64 ? 1...2 : 1...4
        return min(6, max(1, Season.randomInt(range, random: &random)))
    }

    static func gaussianIndex(_ range: ClosedRange<Int>, random: inout GameRandom) -> Int {
        let values = (0..<3).map { _ in Season.randomInt(range, random: &random) }.sorted()
        return values[1]
    }
}
