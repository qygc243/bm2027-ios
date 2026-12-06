import Foundation

public struct PlayerSkills: Codable, Equatable, Sendable {
    public var passing: Int
    public var rebounding: Int
    public var perimeter: Int
    public var interior: Int
    public var midRange: Int
    public var physique: Int
    public var block: Int
    public var steal: Int
    public var insideTendency: Int
    public var outsideTendency: Int
    public var midRangeTendency: Int

    public init(
        passing: Int,
        rebounding: Int,
        perimeter: Int,
        interior: Int,
        midRange: Int,
        physique: Int,
        block: Int,
        steal: Int,
        insideTendency: Int,
        outsideTendency: Int,
        midRangeTendency: Int
    ) {
        self.passing = passing
        self.rebounding = rebounding
        self.perimeter = perimeter
        self.interior = interior
        self.midRange = midRange
        self.physique = physique
        self.block = block
        self.steal = steal
        self.insideTendency = insideTendency
        self.outsideTendency = outsideTendency
        self.midRangeTendency = midRangeTendency
    }
}

public extension Player {
    var skills: PlayerSkills {
        PlayerSkills(
            passing: passing,
            rebounding: rebounding,
            perimeter: perimeter,
            interior: interior,
            midRange: midRange,
            physique: physique,
            block: block,
            steal: steal,
            insideTendency: insideTendency,
            outsideTendency: outsideTendency,
            midRangeTendency: midRangeTendency
        )
    }
}

public enum PlayerRatings {
    private static let baseTable: [[Int]] = [
        [],
        [11, 12, 13, 15, 14],
        [7, 9, 11, 14, 15],
        [14, 13, 12, 9, 7],
        [10, 10, 12, 13, 14],
        [17, 15, 14, 12, 11],
        [11, 12, 13, 15, 16],
        [15, 16, 13, 12, 11],
        [12, 12, 13, 11, 10],
        [11, 12, 13, 15, 16],
        [15, 16, 13, 12, 11],
        [12, 12, 13, 11, 10],
        [41, 43, 47, 50, 49],
        [50, 51, 49, 46, 44],
        [91, 94, 95, 96, 93],
        [125, 135, 125, 125, 122]
    ]

    public static func overall(position: Position, skills: PlayerSkills) -> Int {
        grade(attack(position: position, skills: skills) + defenseScore(position: position, skills: skills),
              denominator: base(14, position))
    }

    public static func offense(position: Position, skills: PlayerSkills) -> Int {
        grade(attack(position: position, skills: skills), denominator: base(13, position))
    }

    public static func defense(position: Position, skills: PlayerSkills) -> Int {
        grade(defenseScore(position: position, skills: skills), denominator: base(12, position))
    }

    public static func tendency(position: Position, skills: PlayerSkills) -> Int {
        ((base(9, position) * skills.insideTendency
            + base(10, position) * skills.outsideTendency
            + base(11, position) * skills.midRangeTendency) / 30 * 110) / base(15, position)
    }

    private static func attack(position: Position, skills: PlayerSkills) -> Int {
        skills.passing * 8 / 10 * base(5, position)
            + ((skills.interior * 6 + skills.insideTendency * 4) / 10) * base(6, position)
            + ((skills.perimeter * 6 + skills.outsideTendency * 4) / 10) * base(7, position)
            + ((skills.midRange * 6 + skills.midRangeTendency * 4) / 10) * base(8, position)
    }

    private static func defenseScore(position: Position, skills: PlayerSkills) -> Int {
        skills.physique * base(1, position)
            + skills.block * base(2, position)
            + skills.steal * base(3, position)
            + skills.rebounding * base(4, position)
    }

    private static func grade(_ sum: Int, denominator: Int) -> Int {
        var value = Double(sum) / Double(denominator)
        value = value / 0.75 - 25
        value = min(110, max(40, value))
        return Int(floor(value + 0.5))
    }

    private static func base(_ index: Int, _ position: Position) -> Int {
        baseTable[index][position.rawValue - 1]
    }
}
