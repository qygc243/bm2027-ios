import Foundation

public enum SeasonTransitionRules {
    public static let playoffPotentialBonus = 1
    public static let potentialCap = 11

    static func retirementCandidate(
        _ player: Player,
        random: inout GameRandom
    ) -> Bool {
        if player.age >= 44 { return true }
        if player.age >= 41 { return player.rating < 80 }
        guard player.yearsLeague > 4 else { return false }

        var ageScore = player.age
        if player.age > 34 {
            ageScore += 2 * (player.age - 34)
        }
        var retirementScore = ageScore > player.rating - 36 ? 1 : -1
        if player.teamID == 0 {
            var unteamedAgeBonus = player.age - 32
            if unteamedAgeBonus > 3 {
                unteamedAgeBonus = unteamedAgeBonus * 3 / 2
            }
            if unteamedAgeBonus > 0 {
                retirementScore += unteamedAgeBonus
            }
        }

        var upper = player.rating / 10
        if player.age < 32 {
            upper = min(upper, player.potential)
        }
        return Season.randomInt(0...upper, random: &random) < retirementScore
    }

    public static func hallOfFameScore(_ honors: PlayerHonors) -> Int {
        let subtotal = honors.mvps * 12
            + honors.allStarsMvps
            + honors.allTeam1 * 8
            + honors.allTeam2 * 6
            + honors.allTeam3 * 5
            + honors.fmvps * 7
            + honors.bestScorers * 6
            + honors.allStars * 2
            + honors.bestRebounders * 2
            + honors.bestPassers * 2
            + honors.bestBlockers
            + honors.bestStealers
            + honors.best3ptsers
            + honors.dpoy * 5
            + honors.defTeam1 * 3
            + honors.defTeam2 * 2
            + honors.sixmans * 2
        let ringWeight = subtotal > 30 ? 5 : 2
        return subtotal + honors.rings * ringWeight
    }

    static func expectedCoachWins(teamCount: Int, payrollRank: Int) -> Double {
        (Double(teamCount / 2) - Double(payrollRank)) * 0.9 + 41
    }

    static func coachReviewChances(
        wins: Int,
        expectedWins: Double,
        playoffWins: Int,
        age: Int
    ) -> (improve: Double, decline: Double) {
        let delta = Double(wins) - expectedWins
        let playoffBonus: Double
        switch playoffWins {
        case 12...: playoffBonus = 6
        case 8...: playoffBonus = 4
        case 4...: playoffBonus = 2
        default: playoffBonus = 0
        }
        return (
            min(45, max(2, 10 + delta / 82 * 120 + playoffBonus)),
            min(45, max(2, 10 - delta / 82 * 120 + (age >= 60 ? 10 : 0) - playoffBonus / 2))
        )
    }
}

extension Season {
    mutating func processSeasonEndTransitions() {
        guard !seasonEndProcessed else { return }
        seasonEndProcessed = true

        var report = SeasonTransitionReport()
        let teamCoachIDs = coaches.indices.filter {
            coaches[$0].teamID != 0 && !coaches[$0].retired
        }
        for index in teamCoachIDs {
            let teamID = coaches[index].teamID
            let oldTechLevel = coaches[index].techLevel
            let oldTechDev = coaches[index].techDev
            if teamID != userTeamID {
                driftCoachStyle(at: index)
            }

            let record = records[teamID] ?? TeamRecord(teamID: teamID)
            let playoffWins = playoffWins(for: teamID)
            let payrollRank = teams.filter { payroll($0.id) > payroll(teamID) }.count + 1
            let teamCount = teams.isEmpty ? 30 : teams.count
            let expectedWins = SeasonTransitionRules.expectedCoachWins(
                teamCount: teamCount,
                payrollRank: payrollRank
            )
            reviewCoach(
                at: index,
                wins: record.wins,
                playoffWins: playoffWins,
                expectedWins: expectedWins,
                age: coaches[index].age + 1
            )

            if teamID == userTeamID {
                report.userCoachReview = UserCoachReview(
                    coachID: coaches[index].id,
                    name: coaches[index].name,
                    techLevelDelta: coaches[index].techLevel - oldTechLevel,
                    techDevDelta: coaches[index].techDev - oldTechDev,
                    wins: record.wins,
                    expectedWins: expectedWins,
                    playoffWins: playoffWins
                )
            }
            if coaches[index].age + 1 >= 81 {
                retireCoach(at: index, into: &report)
                if teamID == userTeamID { report.userCoachRetired = true }
            }
        }

        let freeCoachIDs = coaches.indices.filter {
            coaches[$0].teamID == 0 && !coaches[$0].retired
        }
        for index in freeCoachIDs {
            driftCoachStyle(at: index)
            if coaches[index].age + 1 >= 65 {
                retireCoach(at: index, into: &report)
            }
        }

        let retiredCoachCount = report.retiredCoaches.count
        if retiredCoachCount > 0 {
            for _ in 0..<retiredCoachCount {
                coaches.append(makeRandomCoach(id: (coaches.map(\.id).max() ?? 0) + 1))
            }
            report.generatedCoaches = retiredCoachCount
        }

        report.potentialElevenBeforePlayoffReward = players.filter {
            !$0.retired && $0.potential == 11
        }.count
        for index in players.indices where !players[index].retired {
            rewardPlayoffPotential(for: index)
            assignSecondaryPosition(to: index)
            if players[index].teamID == 0 {
                updateFreeAgentSkills(at: index)
            } else {
                updateRosteredSkills(at: index)
            }
        }
        report.potentialElevenAfterPlayoffReward = players.filter {
            !$0.retired && $0.potential == 11
        }.count

        var retiredPlayerIDs: [Int] = []
        for index in players.indices where !players[index].retired {
            guard SeasonTransitionRules.retirementCandidate(players[index], random: &random) else {
                continue
            }
            retiredPlayerIDs.append(players[index].id)
            retirePlayer(at: index, into: &report, allowCoachConversion: true)
        }

        let futureCoachID = effectiveCoachPlan().futureCoachID
        for playerID in retiredPlayerIDs {
            guard let player = players.first(where: { $0.id == playerID }) else { continue }
            let isDesignatedFutureCoach = playerID == futureCoachID && player.age >= 30
            let qualifies = player.passing >= 85
                || (isDesignatedFutureCoach && Season.randomInt(0...99, random: &random) < 60)
            guard qualifies else { continue }
            let newCoach = makeRandomCoach(
                id: (coaches.map(\.id).max() ?? 0) + 1,
                name: player.name,
                englishName: player.englishName,
                age: player.age
            )
            coaches.append(newCoach)
            report.newCoachesFromPlayers.append(newCoach.id)
            if let entryIndex = report.retirees.firstIndex(where: { $0.playerID == playerID }) {
                let oldEntry = report.retirees[entryIndex]
                report.retirees[entryIndex] = RetireeEntry(
                    playerID: oldEntry.playerID,
                    name: oldEntry.name,
                    position: oldEntry.position,
                    age: oldEntry.age,
                    rating: oldEntry.rating,
                    yearsLeague: oldEntry.yearsLeague,
                    lastTeamID: oldEntry.lastTeamID,
                    becameCoach: true,
                    hallOfFame: oldEntry.hallOfFame
                )
            }
        }

        report.userTeamRatingChanges = players.compactMap { player in
            guard !player.retired, player.teamID == userTeamID,
                  let openingRating = openingRatings[player.id] else { return nil }
            return UserTeamRatingChange(playerID: player.id, from: openingRating, to: player.rating)
        }
        seasonTransitionReport = report
    }

    mutating func processOctoberTransitionCleanup() {
        var report = seasonTransitionReport ?? SeasonTransitionReport()
        let freeAgentCount = freeAgents.count
        if freeAgentCount > 80 {
            let selected = freeAgents.filter {
                $0.age >= 33 && $0.yearsLeague > 2
            }.sorted {
                if $0.age != $1.age { return $0.age > $1.age }
                if $0.rating != $1.rating { return $0.rating < $1.rating }
                return $0.id < $1.id
            }.prefix(freeAgentCount - 80)
            for player in selected {
                guard let index = players.firstIndex(where: { $0.id == player.id }) else { continue }
                retirePlayer(at: index, into: &report, allowCoachConversion: false)
            }
        }

        let freeCoaches = coaches.indices.filter {
            coaches[$0].teamID == 0 && !coaches[$0].retired
        }.sorted {
            let left = coaches[$0].techLevel + coaches[$0].techDev
            let right = coaches[$1].techLevel + coaches[$1].techDev
            if left != right { return left < right }
            if coaches[$0].age != coaches[$1].age { return coaches[$0].age > coaches[$1].age }
            return coaches[$0].id < coaches[$1].id
        }
        if freeCoaches.count > 20 {
            for index in freeCoaches.prefix(freeCoaches.count - 20) {
                retireCoach(at: index, into: &report)
            }
        }
        seasonTransitionReport = report
    }

    private mutating func rewardPlayoffPotential(for playerIndex: Int) {
        let teamID = players[playerIndex].teamID
        guard teamID != 0,
              postseasonResults.contains(where: {
                  $0.fixture.day >= leagueCalendar.playoffsStartDay && $0.winnerID == teamID
              }) else { return }
        let potential = players[playerIndex].potential
        players[playerIndex].potential = min(
            SeasonTransitionRules.potentialCap,
            potential + SeasonTransitionRules.playoffPotentialBonus
        )
    }

    private mutating func assignSecondaryPosition(to playerIndex: Int) {
        guard players[playerIndex].secondaryPosition == nil else { return }
        let potential = players[playerIndex].potential
        guard Season.randomInt(-80...potential, random: &random) > 0 else { return }
        let position = players[playerIndex].position
        let secondaryRawValue: Int
        if position.rawValue == 5 {
            secondaryRawValue = 4
        } else if position.rawValue == 1 {
            secondaryRawValue = 2
        } else {
            let adjacent = Season.randomInt(0...1, random: &random)
            secondaryRawValue = position.rawValue + (adjacent == 0 ? -1 : 1)
        }
        players[playerIndex].secondaryPosition = Position(rawValue: secondaryRawValue)
    }

    private mutating func updateFreeAgentSkills(at playerIndex: Int) {
        for skillIndex in 1...11 {
            let delta = Season.randomInt(-2...2, random: &random)
            SeasonDevelopmentRules.updateSkill(
                playerIndex: playerIndex,
                skillIndex: skillIndex,
                value: SeasonDevelopmentRules.skillValue(players[playerIndex], index: skillIndex) + delta,
                season: &self
            )
        }
    }

    private mutating func updateRosteredSkills(at playerIndex: Int) {
        let teamID = players[playerIndex].teamID
        if updateSelect(5, teamID: teamID) {
            if updateOrNot(1, teamID: teamID) {
                let delta = Season.randomInt(0...2, random: &random)
                updateSkillRemove(playerIndex: playerIndex, skillIndex: 5, delta: delta)
            }
            let insideDelta = skillInSelect(
                coachSkill: 3,
                offset: 0,
                teamID: teamID,
                playerIndex: playerIndex
            )
            if insideDelta != 0 {
                skillExSelect(iterations: insideDelta, offset: 0, teamID: teamID, playerIndex: playerIndex)
            }
            if updateOrNot(2, teamID: teamID) {
                let exteriorDelta = skillInSelect(
                    coachSkill: 3,
                    offset: -3,
                    teamID: teamID,
                    playerIndex: playerIndex
                )
                if exteriorDelta != 0 {
                    skillExSelect(
                        iterations: exteriorDelta,
                        offset: -3,
                        teamID: teamID,
                        playerIndex: playerIndex
                    )
                }
            }
        } else {
            if updateOrNot(1, teamID: teamID) {
                skillDefenseSelect(coachSkill: 0, offset: 0, playerIndex: playerIndex, teamID: teamID)
            }
            if updateOrNot(2, teamID: teamID) {
                skillDefenseSelect(coachSkill: 2, offset: 2, playerIndex: playerIndex, teamID: teamID)
            }
        }
    }

    private mutating func updateSelect(_ index: Int, teamID: Int) -> Bool {
        Season.randomInt(0...99, random: &random)
            < SeasonDevelopmentRules.coachSkill(index, teamID: teamID, season: self)
    }

    private mutating func updateOrNot(_ index: Int, teamID: Int) -> Bool {
        let threshold = 50 + 5 * SeasonDevelopmentRules.coachSkill(index, teamID: teamID, season: self)
        return Season.randomInt(0...99, random: &random) < threshold
    }

    private mutating func skillInSelect(
        coachSkill: Int,
        offset: Int,
        teamID: Int,
        playerIndex: Int
    ) -> Int {
        let skill = SeasonDevelopmentRules.coachSkill(coachSkill, teamID: teamID, season: self)
        let skillIndex = 9 + offset
        let skillDelta: Int
        let iterations: Int
        switch skill {
        case 44...:
            skillDelta = 6
            iterations = -2
        case 42...43:
            skillDelta = 4
            iterations = 0
        case 39...41:
            skillDelta = 2
            iterations = 2
        case 37...38:
            skillDelta = 0
            iterations = 4
        default:
            skillDelta = -2
            iterations = 6
        }
        updateSkillRemove(playerIndex: playerIndex, skillIndex: skillIndex, delta: skillDelta)
        return iterations
    }

    private mutating func skillExSelect(
        iterations: Int,
        offset: Int,
        teamID: Int,
        playerIndex: Int
    ) {
        let coachSkill = SeasonDevelopmentRules.coachSkill(4, teamID: teamID, season: self)
        let count = max(1, abs(iterations))
        for _ in 0..<count {
            let drawRange: ClosedRange<Int>
            let selectsElevenWhenZero: Bool
            switch coachSkill {
            case 44...: drawRange = 0...3; selectsElevenWhenZero = false
            case 42...43: drawRange = 0...2; selectsElevenWhenZero = false
            case 39...41: drawRange = 0...1; selectsElevenWhenZero = false
            default: drawRange = 0...2; selectsElevenWhenZero = true
            }
            let draw = Season.randomInt(drawRange, random: &random)
            let initialIndex = (selectsElevenWhenZero ? draw == 0 : draw != 0) ? 11 : 10
            let selectedIndex = iterations > 0 ? initialIndex : (initialIndex == 10 ? 11 : 10)
            updateSkillRemove(
                playerIndex: playerIndex,
                skillIndex: selectedIndex + offset,
                delta: iterations > 0 ? 1 : -1
            )
        }
    }

    private mutating func skillDefenseSelect(
        coachSkill: Int,
        offset: Int,
        playerIndex: Int,
        teamID: Int
    ) {
        let skill = SeasonDevelopmentRules.coachSkill(coachSkill, teamID: teamID, season: self)
        let firstDelta: Int
        switch skill {
        case 44...: firstDelta = 4
        case 42...43: firstDelta = 3
        case 39...41: firstDelta = 2
        case 37...38: firstDelta = 1
        default: firstDelta = 0
        }
        updateSkillRemove(
            playerIndex: playerIndex,
            skillIndex: 2 + offset,
            delta: firstDelta
        )
        updateSkillRemove(
            playerIndex: playerIndex,
            skillIndex: 3 - offset,
            delta: 4 - firstDelta
        )
    }

    private mutating func updateSkillRemove(playerIndex: Int, skillIndex: Int, delta: Int) {
        guard players.indices.contains(playerIndex) else { return }
        var appliedDelta = delta
        if delta > 0 {
            if SeasonDevelopmentRules.cashPotential(players[playerIndex]),
               Season.randomInt(0...1, random: &random) != 0 {
                return
            }
            if skillIndex >= 9, SeasonDevelopmentRules.isDefPlayer(players[playerIndex]) {
                guard Season.randomInt(0...2, random: &random) == 0 else { return }
            }
            appliedDelta = SeasonDevelopmentRules.tendencyUpdateCut(
                player: players[playerIndex],
                skillIndex: skillIndex,
                season: &self
            )
            guard appliedDelta != 0 else { return }
        }

        let oldSkill = SeasonDevelopmentRules.skillValue(players[playerIndex], index: skillIndex)
        var updatedSkill = oldSkill + appliedDelta
        if updatedSkill < 10 {
            updatedSkill = 10
        } else if updatedSkill > 85 {
            updatedSkill = oldSkill < 85 ? 85 : oldSkill
        }
        SeasonDevelopmentRules.updateSkill(
            playerIndex: playerIndex,
            skillIndex: skillIndex,
            value: updatedSkill,
            season: &self
        )
    }

    private mutating func driftCoachStyle(at coachIndex: Int) {
        func adjust(_ value: Int, random: inout GameRandom) -> Int {
            min(45, max(35, value + Season.randomInt(-1...1, random: &random)))
        }
        coaches[coachIndex].offenseBase = adjust(coaches[coachIndex].offenseBase, random: &random)
        coaches[coachIndex].defenseBase = adjust(coaches[coachIndex].defenseBase, random: &random)
        coaches[coachIndex].shotInsideBase = adjust(coaches[coachIndex].shotInsideBase, random: &random)
        coaches[coachIndex].shotThreeBase = adjust(coaches[coachIndex].shotThreeBase, random: &random)
    }

    private mutating func reviewCoach(
        at coachIndex: Int,
        wins: Int,
        playoffWins: Int,
        expectedWins: Double,
        age: Int
    ) {
        let delta = Double(wins) - expectedWins
        let chances = SeasonTransitionRules.coachReviewChances(
            wins: wins,
            expectedWins: expectedWins,
            playoffWins: playoffWins,
            age: age
        )
        let techLevelRoll = Season.randomInt(0...99, random: &random)
        if Double(techLevelRoll) < chances.improve {
            coaches[coachIndex].techLevel = min(3, coaches[coachIndex].techLevel + 1)
        } else if Double(techLevelRoll) < chances.improve + chances.decline {
            coaches[coachIndex].techLevel = max(-3, coaches[coachIndex].techLevel - 1)
        }

        let techDevRoll = Season.randomInt(0...99, random: &random)
        if playoffWins >= 4, techDevRoll < 30 {
            coaches[coachIndex].techDev = min(3, coaches[coachIndex].techDev + 1)
        } else if delta < -10, techDevRoll < 25 {
            coaches[coachIndex].techDev = max(-3, coaches[coachIndex].techDev - 1)
        } else if age >= 60, techDevRoll < 20 {
            coaches[coachIndex].techDev = max(-3, coaches[coachIndex].techDev - 1)
        }
    }

    private mutating func retireCoach(at coachIndex: Int, into report: inout SeasonTransitionReport) {
        let coach = coaches[coachIndex]
        report.retiredCoaches.append(RetiredCoachEntry(
            coachID: coach.id,
            name: coach.name,
            age: coach.age,
            formerTeamID: coach.teamID == 0 ? nil : coach.teamID,
            techLevel: coach.techLevel,
            techDev: coach.techDev
        ))
        coaches[coachIndex].retired = true
        coaches[coachIndex].teamID = 0
        coaches[coachIndex].salary = 0
        coaches[coachIndex].contractYears = 0
        coaches[coachIndex].pendingContract = nil
    }

    private mutating func retirePlayer(
        at playerIndex: Int,
        into report: inout SeasonTransitionReport,
        allowCoachConversion: Bool
    ) {
        let player = players[playerIndex]
        let lastTeamID = player.teamID == 0 ? nil : player.teamID
        let score = SeasonTransitionRules.hallOfFameScore(player.honors)
        let hallOfFame = score >= 120
        players[playerIndex].retired = true
        players[playerIndex].retiredYear = leagueCalendar.startYear
        players[playerIndex].teamID = 0
        players[playerIndex].salary = 0
        players[playerIndex].contractYears = 0
        players[playerIndex].pendingContract = nil
        if hallOfFame {
            players[playerIndex].hallOfFameYear = leagueCalendar.startYear
            players[playerIndex].hallOfFameScore = score
            report.hallOfFame.append(player.id)
        }
        if let lastTeamID {
            rotations[lastTeamID]?.removeAll { $0.playerID == player.id }
            if lastTeamID != userTeamID {
                rotations[lastTeamID] = Self.autoRotation(for: roster(lastTeamID))
            } else {
                repairRotation(for: lastTeamID)
            }
        }
        report.retirees.append(RetireeEntry(
            playerID: player.id,
            name: player.name,
            position: player.position,
            age: player.age,
            rating: player.rating,
            yearsLeague: player.yearsLeague,
            lastTeamID: lastTeamID,
            becameCoach: allowCoachConversion && player.passing >= 85,
            hallOfFame: hallOfFame
        ))
    }

    private func playoffWins(for teamID: Int) -> Int {
        postseasonResults.filter {
            $0.fixture.day >= leagueCalendar.playoffsStartDay && $0.winnerID == teamID
        }.count
    }

    private mutating func makeRandomCoach(
        id: Int,
        name: String? = nil,
        englishName: String? = nil,
        age overrideAge: Int? = nil
    ) -> Coach {
        let identity = DraftRules.internationalNameAndNationality(random: &random)
        let generatedAge = Season.randomInt(30...60, random: &random)
        let loyalty = Season.randomInt(2...4, random: &random)
        let topCoachRoll = Season.randomInt(1...5, random: &random)
        let techLevel: Int
        let techDev: Int
        if topCoachRoll == 0 {
            techLevel = 2
            techDev = 2
        } else {
            techLevel = gaussianValue(-2...2)
            techDev = gaussianValue(-2...2)
        }
        let offense = Season.randomInt(35...45, random: &random)
        let defense = Season.randomInt(35...45, random: &random)
        let inside = Season.randomInt(35...45, random: &random)
        let three = gaussianValue(35...45)
        return Coach(
            id: id,
            name: name ?? identity.name,
            englishName: englishName ?? identity.name,
            teamID: 0,
            age: overrideAge ?? generatedAge,
            contractYears: 0,
            salary: 0,
            pendingContract: nil,
            techLevel: techLevel,
            techDev: techDev,
            shotInsideBase: inside,
            shotThreeBase: three,
            offenseBase: offense,
            defenseBase: defense,
            loyalty: loyalty,
            yearsCoached: 0
        )
    }

    private mutating func gaussianValue(_ range: ClosedRange<Int>) -> Int {
        (0..<3).map { _ in Season.randomInt(range, random: &random) }.sorted()[1]
    }
}
