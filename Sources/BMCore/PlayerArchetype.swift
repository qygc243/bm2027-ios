import Foundation

public enum PlayerArchetype {
    public static func label(position: Position, secondaryPosition: Position?, skills: PlayerSkills) -> String {
        let offense = PlayerRatings.offense(position: position, skills: skills)
        let defense = PlayerRatings.defense(position: position, skills: skills)
        let tendency = PlayerRatings.tendency(position: position, skills: skills)
        let pass = skills.passing
        let type: String
        if offense >= 85 && defense >= 85 && pass >= 75 {
            type = "全能型"
        } else if offense >= 80 && offense - defense > 10 && tendency >= pass {
            type = "进攻型"
        } else if defense >= 80 && defense - offense > 10 {
            type = "防守型"
        } else if pass >= 90 && tendency < pass {
            type = "组织型"
        } else if skills.physique >= 85 {
            type = "运动型"
        } else if tendency >= 90 || (skills.physique < 80 && pass >= 85) {
            type = "技术型"
        } else {
            type = "常规型"
        }

        let function: (name: String, sum: Int, count: Int)?
        if pass >= 80 && skills.interior >= 80 && skills.midRange >= 80 && skills.perimeter >= 80 && defense >= 85 {
            function = ("多面", pass + skills.interior + skills.midRange + skills.perimeter + defense, 5)
        } else if skills.interior >= 80 && skills.midRange >= 80 && skills.perimeter >= 80 {
            function = ("终结", skills.interior + skills.midRange + skills.perimeter, 3)
        } else if skills.interior < 80 && skills.midRange >= 80 && skills.perimeter >= 80 {
            function = ("投射", skills.midRange + skills.perimeter, 2)
        } else if tendency >= 80 && skills.interior >= 80 && skills.physique >= 80 {
            function = ("冲筐", tendency + skills.interior + skills.physique, 3)
        } else if (position.rawValue >= 4 || secondaryPosition == .center),
                  skills.block >= 80 && skills.rebounding >= 80 && defense >= 85 {
            function = ("护框", skills.block + skills.rebounding, 2)
        } else if skills.block >= 80 && skills.steal >= 80 && defense >= 85 {
            function = ("领防", skills.block + skills.steal, 2)
        } else if skills.perimeter >= 80 {
            function = ("底角", skills.perimeter, 1)
        } else {
            function = nil
        }

        guard let function else { return type + "体系球员" }
        var level = 0
        for (index, cutoff) in [83, 88, 93, 98].enumerated() {
            guard function.sum >= (cutoff - function.count) * function.count else { break }
            level = index + 1
        }
        return type + function.name + ["球员", "好手", "精英", "专家", "大师"][level]
    }
}

public extension Player {
    var archetype: String {
        PlayerArchetype.label(position: position, secondaryPosition: secondaryPosition, skills: skills)
    }
}
