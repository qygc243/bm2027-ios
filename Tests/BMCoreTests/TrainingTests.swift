import Foundation
import XCTest
@testable import BMCore

final class TrainingTests: XCTestCase {
    func testProbabilityMassIsPreservedForGrowthAndDecline() throws {
        let source = try XCTUnwrap(Season(roster: .bundled(), seed: 31).players.first)
        let plans = TrainingRole.allCases.map(\.skills) + [[1, 5]]

        for position in Position.allCases {
            for age in [19, 27, 36] {
                var player = source
                player.position = position
                player.age = age
                player.potential = 7
                let probabilities = TrainingRules.rawProbabilities(for: player)
                let share = TrainingRules.transferShare(age: age, coachDev: 1)
                let baseline = (1...8).reduce(0.0) {
                    $0 + Double(probabilities[$1, default: 0])
                }

                for focus in plans {
                    for increment in [true, false] {
                        let adjusted = (1...8).reduce(0.0) { total, index in
                            total + Double(probabilities[index, default: 0])
                                * TrainingRules.multiplier(
                                    skillIndex: index,
                                    focus: focus,
                                    probabilities: probabilities,
                                    share: share,
                                    increment: increment
                                )
                        }
                        XCTAssertEqual(adjusted, baseline, accuracy: 1e-9)
                    }
                }
            }
        }
    }

    func testBalancedZeroShareTendenciesAndEmptyProbabilityGroupsAreUnchanged() {
        let probabilities = Dictionary(uniqueKeysWithValues: (1...8).map { ($0, 20) })
        XCTAssertEqual(
            TrainingRules.multiplier(
                skillIndex: 1, focus: [], probabilities: probabilities, share: 0.4, increment: true
            ),
            1
        )
        XCTAssertEqual(
            TrainingRules.multiplier(
                skillIndex: 1, focus: [1, 2], probabilities: probabilities, share: 0, increment: true
            ),
            1
        )
        XCTAssertEqual(
            TrainingRules.multiplier(
                skillIndex: 9, focus: [1, 2], probabilities: probabilities, share: 0.4, increment: true
            ),
            1
        )
        XCTAssertEqual(
            TrainingRules.multiplier(
                skillIndex: 1, focus: [1], probabilities: [:], share: 0.4, increment: false
            ),
            1
        )
    }

    func testWorkedThreeAndDExample() throws {
        var player = try XCTUnwrap(Season(roster: .bundled(), seed: 32).players.first)
        player.position = .smallForward
        player.age = 21
        player.potential = 7
        let probabilities = TrainingRules.rawProbabilities(for: player)
        let share = TrainingRules.transferShare(age: player.age, coachDev: 1)
        let focus = TrainingPlan.role(.threeAndD).focusSkills
        let focusMultiplier = TrainingRules.multiplier(
            skillIndex: 7,
            focus: focus,
            probabilities: probabilities,
            share: share,
            increment: true
        )
        let otherMultiplier = TrainingRules.multiplier(
            skillIndex: 2,
            focus: focus,
            probabilities: probabilities,
            share: share,
            increment: true
        )

        XCTAssertEqual(share, 0.45, accuracy: 1e-12)
        XCTAssertEqual(focusMultiplier, 1.7486, accuracy: 0.001)
        XCTAssertEqual(otherMultiplier, 0.55, accuracy: 1e-12)
    }

    func testAgeSharesAndCoachClamping() {
        for (age, expected) in [(23, 0.4), (24, 0.3), (27, 0.3), (28, 0.2), (31, 0.2), (32, 0.1)] {
            XCTAssertEqual(TrainingRules.ageShare(age: age), expected, accuracy: 1e-12)
        }
        XCTAssertEqual(TrainingRules.transferShare(age: 32, coachDev: -2), 0, accuracy: 1e-12)
        XCTAssertEqual(TrainingRules.transferShare(age: 18, coachDev: 10), 0.6, accuracy: 1e-12)
        XCTAssertEqual(TrainingRules.transferShare(age: 32, coachDev: 20), 0.6, accuracy: 1e-12)
        XCTAssertEqual(TrainingRules.transferShare(age: 23, coachDev: -20), 0, accuracy: 1e-12)
    }

    func testAutomaticRolesByPositionAndTieOrder() throws {
        let source = try XCTUnwrap(Season(roster: .bundled(), seed: 33).players.first)
        let expected: [(Position, TrainingRole)] = [
            (.pointGuard, .playmaker),
            (.shootingGuard, .threeAndD),
            (.smallForward, .playmaker),
            (.powerForward, .rimProtector),
            (.center, .rimProtector)
        ]

        for (position, role) in expected {
            var player = source
            player.position = position
            player.passing = 70
            player.rebounding = 70
            player.perimeter = 70
            player.interior = 70
            player.midRange = 70
            player.physique = 70
            player.block = 70
            player.steal = 70
            XCTAssertEqual(TrainingRules.autoRole(for: player), role, position.code)
        }
    }

    func testEffectivePlansAndTrainingMutations() throws {
        let roster = try Roster.bundled()
        let userTeamID = try XCTUnwrap(roster.teams.first { $0.code == "BOS" }?.id)
        var season = try Season(roster: roster, userTeamID: userTeamID, seed: 34)
        let userRoster = season.roster(userTeamID)
        let userPlayer = try XCTUnwrap(userRoster.first)
        let secondUserPlayer = try XCTUnwrap(userRoster.dropFirst().first)
        let otherTeamPlayer = try XCTUnwrap(season.players.first {
            $0.teamID != 0 && $0.teamID != userTeamID && !$0.retired
        })

        XCTAssertEqual(season.effectiveTrainingPlan(for: userPlayer), .balanced)
        try season.setTrainingPlan(playerID: userPlayer.id, plan: .role(.threeAndD))
        XCTAssertEqual(season.effectiveTrainingPlan(for: userPlayer), .role(.threeAndD))
        XCTAssertEqual(
            season.effectiveTrainingPlan(for: otherTeamPlayer),
            .role(TrainingRules.autoRole(for: otherTeamPlayer))
        )
        var freeAgent = userPlayer
        freeAgent.teamID = 0
        XCTAssertEqual(season.effectiveTrainingPlan(for: freeAgent), .balanced)
        var retired = userPlayer
        retired.retired = true
        XCTAssertEqual(season.effectiveTrainingPlan(for: retired), .balanced)

        try season.setTrainingPlan(playerID: secondUserPlayer.id, plan: .custom([7, 3]))
        XCTAssertEqual(season.trainingPlans[secondUserPlayer.id], .custom([3, 7]))
        XCTAssertThrowsError(try season.setTrainingPlan(playerID: otherTeamPlayer.id, plan: .balanced)) {
            XCTAssertEqual($0 as? GameError, .playerNotOnUserTeam)
        }

        for invalidSkills in [[], [1, 2, 3, 4], [1, 1], [0], [9]] {
            XCTAssertThrowsError(
                try season.setTrainingPlan(playerID: userPlayer.id, plan: .custom(invalidSkills))
            ) {
                XCTAssertEqual($0 as? GameError, .invalidTrainingPlan)
            }
        }

        try season.setTrainingPlan(playerID: userPlayer.id, plan: .balanced)
        XCTAssertNil(season.trainingPlans[userPlayer.id])
        try season.setTrainingPlan(playerID: userPlayer.id, plan: .custom([2, 6]))
        season.assignTrainingByPosition()
        XCTAssertEqual(
            season.trainingPlans.count,
            season.roster(userTeamID).count
        )
        for player in season.roster(userTeamID) {
            XCTAssertEqual(
                season.trainingPlans[player.id],
                .role(TrainingRules.autoRole(for: player))
            )
        }
    }

    func testRolloverKeepsOnlyCurrentUserPlansAndSnapshotsSkills() throws {
        let roster = try Roster.bundled()
        let userTeamID = try XCTUnwrap(roster.teams.first { $0.code == "BOS" }?.id)
        var previous = try Season(roster: roster, userTeamID: userTeamID, seed: 35)
        let userRoster = previous.roster(userTeamID)
        let keptPlayer = try XCTUnwrap(userRoster.first)
        let droppedPlayer = try XCTUnwrap(userRoster.dropFirst().first)
        try previous.setTrainingPlan(playerID: keptPlayer.id, plan: .role(.scorer))
        try previous.setTrainingPlan(playerID: droppedPlayer.id, plan: .role(.rimProtector))
        previous.players[previous.players.firstIndex { $0.id == droppedPlayer.id }!].teamID = 0
        previous.trainingPlans[999_999] = .role(.playmaker)
        previous.trainingEnabled = false

        let next = try Season(rollingOver: previous)
        XCTAssertEqual(next.trainingPlans[keptPlayer.id], .role(.scorer))
        XCTAssertNil(next.trainingPlans[droppedPlayer.id])
        XCTAssertNil(next.trainingPlans[999_999])
        XCTAssertFalse(next.trainingEnabled)
        XCTAssertEqual(next.openingSkills.count, next.players.count)
        XCTAssertEqual(
            next.openingSkills[keptPlayer.id],
            next.players.first { $0.id == keptPlayer.id }?.skills
        )
    }

    func testCodableRoundTripAndLegacySaveDefaults() throws {
        let roster = try Roster.bundled()
        let userTeamID = try XCTUnwrap(roster.teams.first { $0.code == "BOS" }?.id)
        var season = try Season(roster: roster, userTeamID: userTeamID, seed: 36)
        let player = try XCTUnwrap(season.roster(userTeamID).first)
        try season.setTrainingPlan(playerID: player.id, plan: .custom([8, 3]))
        season.trainingEnabled = false

        let data = try JSONEncoder().encode(season)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(object["trainingEnabled"])
        let roundTrip = try JSONDecoder().decode(Season.self, from: data)
        XCTAssertEqual(roundTrip.trainingPlans[player.id], .custom([3, 8]))
        XCTAssertEqual(roundTrip.openingSkills, season.openingSkills)
        XCTAssertTrue(roundTrip.trainingEnabled)

        object.removeValue(forKey: "trainingPlans")
        object.removeValue(forKey: "openingSkills")
        let legacyData = try JSONSerialization.data(withJSONObject: object)
        let legacy = try JSONDecoder().decode(Season.self, from: legacyData)
        XCTAssertTrue(legacy.trainingPlans.isEmpty)
        XCTAssertTrue(legacy.openingSkills.isEmpty)
    }

    func testSeededSeasonTrainingPreservesLeagueSkillGainsAndFavorsFocusSkills() throws {
        let baseline = try simulateSeasons(trainingEnabled: false, count: 1)[0]
        let trained = try simulateSeasons(trainingEnabled: true, count: 1)[0]
        let relativeGainDifference = Double(abs(baseline.skillGains - trained.skillGains))
            / Double(max(1, baseline.skillGains))

        XCTAssertLessThan(relativeGainDifference, 0.03)
        XCTAssertGreaterThan(trained.bosFocusSkillChange, trained.bosNonFocusSkillChange)
    }

    func testThreeSeasonTrainingMetrics() throws {
        guard ProcessInfo.processInfo.environment["RUN_M37_SIM"] == "1" else {
            throw XCTSkip("Set RUN_M37_SIM=1 to run the three-season training metrics.")
        }
        let disabled = try simulateSeasons(trainingEnabled: false, count: 3)
        let enabled = try simulateSeasons(trainingEnabled: true, count: 3)

        for index in 0..<3 {
            let baseline = disabled[index]
            let trained = enabled[index]
            let relativeGainDifference = Double(abs(baseline.skillGains - trained.skillGains))
                / Double(max(1, baseline.skillGains))
            print(
                "M37 season \(index + 1) year=\(trained.year) "
                    + "disabled[leagueRosteredMean=\(format(baseline.startMean))→\(format(baseline.endMean)) "
                    + "rostered90+=\(baseline.rostered90) skillPoints=+\(baseline.skillGains)/-\(baseline.skillLosses) "
                    + "BOSMeanChange=\(format(baseline.bosMeanRatingChange)) "
                    + "BOSFocus=\(format(baseline.bosFocusSkillChange)) "
                    + "BOSNonFocus=\(format(baseline.bosNonFocusSkillChange))] "
                    + "enabled[leagueRosteredMean=\(format(trained.startMean))→\(format(trained.endMean)) "
                    + "rostered90+=\(trained.rostered90) skillPoints=+\(trained.skillGains)/-\(trained.skillLosses) "
                    + "BOSMeanChange=\(format(trained.bosMeanRatingChange)) "
                    + "BOSFocus=\(format(trained.bosFocusSkillChange)) "
                    + "BOSNonFocus=\(format(trained.bosNonFocusSkillChange))] "
                    + "skillGainRelativeDifference=\(String(format: "%.3f%%", relativeGainDifference * 100))"
            )
        }
    }

    private struct SeasonMetrics {
        let year: Int
        let startMean: Double
        let endMean: Double
        let rostered90: Int
        let skillGains: Int
        let skillLosses: Int
        let bosMeanRatingChange: Double
        let bosFocusSkillChange: Double
        let bosNonFocusSkillChange: Double
    }

    private func simulateSeasons(trainingEnabled: Bool, count: Int) throws -> [SeasonMetrics] {
        let roster = try Roster.bundled()
        let bostonID = try XCTUnwrap(roster.teams.first { $0.code == "BOS" }?.id)
        var season = try Season(roster: roster, userTeamID: bostonID, seed: 2027)
        var metrics: [SeasonMetrics] = []

        for _ in 0..<count {
            season.trainingEnabled = trainingEnabled
            if trainingEnabled {
                season.assignTrainingByPosition()
            }
            let startMean = meanRating(season.players.filter { $0.teamID != 0 && !$0.retired })
            while season.phase != .complete {
                if season.awaitingUserDraftPick {
                    XCTAssertTrue(season.autoResolveUserDraftPick())
                } else {
                    _ = try season.simulateNextDay()
                }
            }

            let endRoster = season.players.filter { $0.teamID != 0 && !$0.retired }
            let skillTotals = leagueSkillTotals(season)
            let bosRoster = season.roster(bostonID)
            let bosMeanRatingChange = mean(
                bosRoster.map { Double($0.rating - season.openingRatings[$0.id, default: $0.rating]) }
            )
            let (focusChange, nonFocusChange) = bosSkillChanges(in: season, teamID: bostonID)
            metrics.append(
                SeasonMetrics(
                    year: season.leagueCalendar.startYear,
                    startMean: startMean,
                    endMean: meanRating(endRoster),
                    rostered90: endRoster.filter { $0.rating >= 90 }.count,
                    skillGains: skillTotals.gains,
                    skillLosses: skillTotals.losses,
                    bosMeanRatingChange: bosMeanRatingChange,
                    bosFocusSkillChange: focusChange,
                    bosNonFocusSkillChange: nonFocusChange
                )
            )

            if metrics.count < count {
                var league = League(season: season)
                try league.startNextSeason()
                season = league.season
            }
        }
        return metrics
    }

    private func leagueSkillTotals(_ season: Season) -> (gains: Int, losses: Int) {
        var gains = 0
        var losses = 0
        for player in season.players {
            guard let openingSkills = season.openingSkills[player.id] else { continue }
            let opening = skillValues(openingSkills)
            let current = skillValues(player.skills)
            for index in 0..<8 {
                let change = current[index] - opening[index]
                if change > 0 {
                    gains += change
                } else {
                    losses -= change
                }
            }
        }
        return (gains, losses)
    }

    private func bosSkillChanges(in season: Season, teamID: Int) -> (focus: Double, nonFocus: Double) {
        var focusChanges: [Int] = []
        var otherChanges: [Int] = []
        for player in season.roster(teamID) {
            guard let openingSkills = season.openingSkills[player.id] else { continue }
            let focus = Set(season.effectiveTrainingPlan(for: player).focusSkills)
            guard !focus.isEmpty else { continue }
            let oldValues = skillValues(openingSkills)
            let newValues = skillValues(player.skills)
            for index in 1...8 {
                let change = newValues[index - 1] - oldValues[index - 1]
                if focus.contains(index) {
                    focusChanges.append(change)
                } else {
                    otherChanges.append(change)
                }
            }
        }
        return (mean(focusChanges.map(Double.init)), mean(otherChanges.map(Double.init)))
    }

    private func meanRating(_ players: [Player]) -> Double {
        mean(players.map { Double($0.rating) })
    }

    private func mean(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        return values.reduce(0, +) / Double(values.count)
    }

    private func skillValues(_ skills: PlayerSkills) -> [Int] {
        [
            skills.physique, skills.block, skills.steal, skills.rebounding,
            skills.passing, skills.interior, skills.perimeter, skills.midRange
        ]
    }

    private func format(_ value: Double) -> String {
        String(format: "%.2f", value)
    }
}
