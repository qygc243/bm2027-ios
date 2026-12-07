import Foundation

public enum TrainingRole: String, Codable, CaseIterable, Sendable {
    case playmaker
    case threeAndD
    case scorer
    case stretchBig
    case rimProtector

    public var title: String {
        switch self {
        case .playmaker: return "组织核心"
        case .threeAndD: return "3D 侧翼"
        case .scorer: return "得分手"
        case .stretchBig: return "空间内线"
        case .rimProtector: return "护框内线"
        }
    }

    public var skills: [Int] {
        switch self {
        case .playmaker: return [5, 8, 3]
        case .threeAndD: return [7, 3, 1]
        case .scorer: return [6, 8, 7]
        case .stretchBig: return [7, 4, 8]
        case .rimProtector: return [2, 4, 1]
        }
    }
}

public enum TrainingPlan: Codable, Equatable, Sendable {
    case balanced
    case role(TrainingRole)
    case custom([Int])

    public var focusSkills: [Int] {
        switch self {
        case .balanced: return []
        case .role(let role): return role.skills
        case .custom(let skills): return skills.sorted()
        }
    }
}

public enum TrainingRules {
    public static func ageShare(age: Int) -> Double {
        switch age {
        case ...23: return 0.40
        case 24...27: return 0.30
        case 28...31: return 0.20
        default: return 0.10
        }
    }

    public static func transferShare(age: Int, coachDev: Int) -> Double {
        min(0.6, max(0, ageShare(age: age) + 0.05 * Double(coachDev)))
    }

    public static func autoRole(for player: Player) -> TrainingRole {
        let positionIndex = player.position.rawValue - 1
        var bestRole = TrainingRole.allCases[0]
        var bestScore = score(bestRole, player: player, positionIndex: positionIndex)
        for role in TrainingRole.allCases.dropFirst() {
            let roleScore = score(role, player: player, positionIndex: positionIndex)
            if roleScore > bestScore {
                bestRole = role
                bestScore = roleScore
            }
        }
        return bestRole
    }

    public static func multiplier(
        skillIndex: Int,
        focus: [Int],
        probabilities: [Int: Int],
        share: Double,
        increment: Bool
    ) -> Double {
        guard (1...8).contains(skillIndex), !focus.isEmpty, share > 0 else { return 1 }
        let focusedSkills = Set(focus)
        let focusProbability = focusedSkills.reduce(0) { $0 + probabilities[$1, default: 0] }
        let otherProbability = (1...8)
            .filter { !focusedSkills.contains($0) }
            .reduce(0) { $0 + probabilities[$1, default: 0] }
        guard focusProbability > 0, otherProbability > 0 else { return 1 }

        if increment {
            return focusedSkills.contains(skillIndex)
                ? 1 + share * Double(otherProbability) / Double(focusProbability)
                : 1 - share
        }
        return focusedSkills.contains(skillIndex)
            ? 1 - share
            : 1 + share * Double(focusProbability) / Double(otherProbability)
    }

    public static func rawProbabilities(for player: Player) -> [Int: Int] {
        Dictionary(uniqueKeysWithValues: (1...8).map { index in
            let base = PlayerRatings.baseTable[index][player.position.rawValue - 1]
            let probability = player.age <= 35
                ? 5 + base + player.potential
                : 5 + 33 - base - player.potential
            return (index, probability)
        })
    }

    private static func score(_ role: TrainingRole, player: Player, positionIndex: Int) -> Int {
        role.skills.reduce(0) { total, index in
            total + PlayerRatings.baseTable[index][positionIndex] * 1_000
                + skillValue(player, index: index)
        }
    }

    private static func skillValue(_ player: Player, index: Int) -> Int {
        switch index {
        case 1: return player.physique
        case 2: return player.block
        case 3: return player.steal
        case 4: return player.rebounding
        case 5: return player.passing
        case 6: return player.interior
        case 7: return player.perimeter
        case 8: return player.midRange
        default: return 0
        }
    }
}
