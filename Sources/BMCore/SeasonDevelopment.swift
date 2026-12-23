import Foundation

enum SeasonDevelopmentRules {
    static func gamePER(line: PlayerLine, won: Bool) -> Double {
        let totals = PlayerSeasonTotals(lines: [line])
        let efficiency = AwardCalculations.efficiency(totals: totals, wins: won ? 1 : 0)
        return (efficiency * 100).rounded(.toNearestOrEven) / 100
    }

    static func integerPER(_ per: Double) -> Int {
        Int(per + 0.5)
    }

    static func trainingMultiplier(
        _ probability: Int,
        player: Player,
        skillIndex: Int,
        increment: Bool,
        season: Season
    ) -> Int {
        guard season.trainingEnabled else { return probability }
        let plan = season.effectiveTrainingPlan(for: player)
        let coachDev = coachSkill(1, teamID: player.teamID, season: season)
        let share = TrainingRules.transferShare(age: player.age, coachDev: coachDev)
        let multiplier = TrainingRules.multiplier(
            skillIndex: skillIndex,
            focus: plan.focusSkills,
            probabilities: TrainingRules.rawProbabilities(for: player),
            share: share,
            increment: increment
        )
        return Int((Double(probability) * multiplier).rounded())
    }

    static func develop(
        playerIndex: Int,
        minutes: Int,
        per: Double,
        season: inout Season
    ) {
        guard season.players.indices.contains(playerIndex), !season.players[playerIndex].retired else { return }

        if minutes == 0, season.players[playerIndex].injuryState != 0 {
            let player = season.players[playerIndex]
            let level: Int
            switch player.injuryState {
            case ..<10: level = 0
            case 10..<50: level = 1
            case 50..<100: level = 2
            default: level = 3
            }
            let upper = 2 * (player.physique + player.energy)
            if Season.randomInt(0...upper, random: &season.random) < level {
                developSkills(playerIndex: playerIndex, increment: false, season: &season)
            }
        } else if minutes > 0 {
            let player = season.players[playerIndex]
            if player.rating < 85, per > 40 {
                developSkills(playerIndex: playerIndex, increment: true, season: &season)
            }
            let updatedPlayer = season.players[playerIndex]
            if updatedPlayer.rating >= 90,
               updatedPlayer.offense >= 85,
               minutes >= 48,
               per <= 8 {
                developSkills(playerIndex: playerIndex, increment: false, season: &season)
            }

            let integerPER = integerPER(per)
            let lower = min(integerPER, season.players[playerIndex].potential)
            let upper = max(integerPER, season.players[playerIndex].potential)
            let divisor = season.players[playerIndex].age >= 22 ? 3 : 2
            season.players[playerIndex].experience += Season.randomInt(
                lower...upper,
                random: &season.random
            ) / divisor
        }

        applyAgeExperience(playerIndex: playerIndex, season: &season)
        developPotential(playerIndex: playerIndex, season: &season)

        let player = season.players[playerIndex]
        let developmentValue = playerDevelopmentValue(player, season: season)
        if abs(player.experience) > developmentValue {
            if player.experience > developmentValue {
                season.players[playerIndex].experience -= developmentValue
                developSkills(playerIndex: playerIndex, increment: true, season: &season)
            } else {
                season.players[playerIndex].experience += developmentValue
                developSkills(playerIndex: playerIndex, increment: false, season: &season)
            }
        }

        if season.players[playerIndex].age > 34 {
            let physique = season.players[playerIndex].physique
            let delta = Season.randomInt(0...0, random: &season.random)
            updateSkill(
                playerIndex: playerIndex,
                skillIndex: 1,
                value: physique + delta,
                season: &season
            )
        }
    }

    static func developSkills(
        playerIndex: Int,
        increment: Bool,
        season: inout Season
    ) {
        guard season.players.indices.contains(playerIndex),
              increment || season.leagueCalendar.startYear != season.foundingYear else { return }

        for skillIndex in 1...11 {
            var selectedIndex = skillIndex
            if increment, skillIndex >= 9, isDefPlayer(season.players[playerIndex]) {
                let remap = Season.randomInt(0...2, random: &season.random)
                if remap != 0 {
                    selectedIndex -= 7
                } else if tendencyUpdateCut(
                    player: season.players[playerIndex],
                    skillIndex: selectedIndex,
                    season: &season
                ) != 0 {
                    continue
                }
            } else if increment, skillIndex >= 9,
                      tendencyUpdateCut(
                        player: season.players[playerIndex],
                        skillIndex: selectedIndex,
                        season: &season
                      ) != 0 {
                continue
            }

            if increment, cashPotential(season.players[playerIndex]) {
                let cashOut = Season.randomInt(0...1, random: &season.random)
                if cashOut != 0 { continue }
            }

            let player = season.players[playerIndex]
            let base = PlayerRatings.baseTable[selectedIndex][player.position.rawValue - 1]
            let probability = player.age <= 35
                ? 5 + base + player.potential
                : 5 + 33 - base - player.potential
            let adjustedProbability = trainingMultiplier(
                probability,
                player: player,
                skillIndex: selectedIndex,
                increment: increment,
                season: season
            )
            let finalProbability: Int
            if increment,
               player.teamID == season.userTeamID,
               player.age < 25,
               season.effectiveCoachPlan().futureStarID == player.id {
                finalProbability = Int((Double(adjustedProbability) * 1.25).rounded())
            } else {
                finalProbability = adjustedProbability
            }
            let roll = Season.randomInt(0...150, random: &season.random)
            guard roll < finalProbability else { continue }

            let currentSkill = skillValue(player, index: selectedIndex)
            if increment {
                if currentSkill >= 85,
                   Season.randomInt(0...1, random: &season.random) == 0 {
                    continue
                }
                let delta = Season.randomInt(0...1, random: &season.random)
                updateSkill(
                    playerIndex: playerIndex,
                    skillIndex: selectedIndex,
                    value: currentSkill + delta,
                    season: &season
                )
            } else {
                let delta = Season.randomInt(-2...0, random: &season.random)
                updateSkill(
                    playerIndex: playerIndex,
                    skillIndex: selectedIndex,
                    value: currentSkill + delta,
                    season: &season
                )
            }
        }
    }

    static func tendencyUpdateCut(
        player: Player,
        skillIndex: Int,
        season: inout Season
    ) -> Int {
        let difference = skillValue(player, index: skillIndex)
            - skillValue(player, index: skillIndex - 7)
        if difference > 5 { return 1 }
        if difference == 4 || difference == 5 {
            return Season.randomInt(0...1, random: &season.random)
        }
        return Season.randomInt(0...0, random: &season.random)
    }

    static func isDefPlayer(_ player: Player) -> Bool {
        player.offense < 80
            && player.defense - player.offense >= player.position.rawValue + 7
    }

    static func cashPotential(_ player: Player) -> Bool {
        let potential = min(11, max(5, player.potential))
        return player.rating >= potential * 7 + 22
    }

    private static func applyAgeExperience(playerIndex: Int, season: inout Season) {
        let player = season.players[playerIndex]
        if player.teamID == 0, player.age > 22 {
            let upper = (player.age - player.potential) / 2
            season.players[playerIndex].experience -= Season.randomInt(
                0...upper,
                random: &season.random
            )
        }

        if player.age < 33 {
            let check = Season.randomInt(0...16, random: &season.random)
            if player.potential + 5 > check {
                let upper = 2 * (33 - player.age)
                season.players[playerIndex].experience += Season.randomInt(
                    0...upper,
                    random: &season.random
                )
            }
            if player.potential >= 10 {
                season.players[playerIndex].experience += 5
            }
        } else {
            let check = Season.randomInt(0...35, random: &season.random)
            if player.potential + 6 < check {
                let upper = 3 * (player.age - 20)
                season.players[playerIndex].experience -= Season.randomInt(
                    0...upper,
                    random: &season.random
                )
            }
        }
    }

    private static func developPotential(playerIndex: Int, season: inout Season) {
        let originalPotential = season.players[playerIndex].potential
        guard originalPotential < 11,
              Season.randomInt(0...500, random: &season.random) == 0 else { return }
        let randomDelta = Season.randomInt(-1...1, random: &season.random)
        let delta = max(0, randomDelta)
        let updatedPotential = min(10, max(1, originalPotential + delta))
        season.players[playerIndex].potential = updatedPotential
        if updatedPotential == 10,
           Season.randomInt(0...1, random: &season.random) == 0 {
            season.players[playerIndex].potential = originalPotential
        }
    }

    private static func playerDevelopmentValue(_ player: Player, season: Season) -> Int {
        if player.age <= 33 {
            var value = 2 * (player.rating - 36) + 8 * (player.age - 10) - 2 * player.potential
            value -= 12 * coachSkill(1, teamID: player.teamID, season: season)
            if player.rating >= 90 {
                value *= 2
            } else if player.rating >= 85 {
                value += value / 2
            }
            return value
        }

        let value = player.rating + 8 * (46 - player.age) + 2 * player.potential
        if player.rating >= 90 { return value - value / 2 }
        if player.rating >= 85 { return value - value / 3 }
        return value
    }

    static func coachSkill(_ index: Int, teamID: Int, season: Season) -> Int {
        guard let coach = season.coach(of: teamID) else {
            return index <= 2 ? -2 : 40
        }
        switch index {
        case 1: return coach.techDev
        case 2: return coach.techLevel
        case 3: return coach.shotInsideBase
        case 4: return coach.shotThreeBase
        case 5: return coach.offenseBase
        default: return 0
        }
    }

    static func skillValue(_ player: Player, index: Int) -> Int {
        switch index {
        case 1: player.physique
        case 2: player.block
        case 3: player.steal
        case 4: player.rebounding
        case 5: player.passing
        case 6: player.interior
        case 7: player.perimeter
        case 8: player.midRange
        case 9: player.insideTendency
        case 10: player.outsideTendency
        case 11: player.midRangeTendency
        default: 0
        }
    }

    static func updateSkill(
        playerIndex: Int,
        skillIndex: Int,
        value: Int,
        minimum: Int = 25,
        season: inout Season
    ) {
        let value = min(99, max(minimum, value))
        switch skillIndex {
        case 1: season.players[playerIndex].physique = value
        case 2: season.players[playerIndex].block = value
        case 3: season.players[playerIndex].steal = value
        case 4: season.players[playerIndex].rebounding = value
        case 5: season.players[playerIndex].passing = value
        case 6: season.players[playerIndex].interior = value
        case 7: season.players[playerIndex].perimeter = value
        case 8: season.players[playerIndex].midRange = value
        case 9: season.players[playerIndex].insideTendency = value
        case 10: season.players[playerIndex].outsideTendency = value
        case 11: season.players[playerIndex].midRangeTendency = value
        default: return
        }

        let player = season.players[playerIndex]
        season.players[playerIndex].rating = PlayerRatings.overall(position: player.position, skills: player.skills)
        season.players[playerIndex].offense = PlayerRatings.offense(position: player.position, skills: player.skills)
        season.players[playerIndex].defense = PlayerRatings.defense(position: player.position, skills: player.skills)
    }
}
