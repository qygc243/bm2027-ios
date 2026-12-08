import XCTest
@testable import BMCore

final class TeamManagementTests: XCTestCase {
    func testCoachPlanSanitizesAgeAndRosterAndPersistsThroughCodable() throws {
        let roster = try Roster.bundled()
        var season = try Season(roster: roster, userTeamID: 1, seed: 2027)
        let teamRoster = season.roster(1)
        let young = try XCTUnwrap(teamRoster.first { $0.age < 25 })
        let vet = try XCTUnwrap(teamRoster.first { $0.age >= 30 })
        let otherTeamPlayer = try XCTUnwrap(season.roster(2).first)

        let plan = TeamCoachPlan(
            starPlayerIDs: [teamRoster[0].id, otherTeamPlayer.id, teamRoster[1].id],
            playmakerID: teamRoster[2].id,
            futureStarID: young.id,
            futureCoachID: vet.id,
            overallStyle: 0.2,
            attackZone: 0.8,
            shotPreference: 0.9,
            defenseStrategy: 0.7
        )
        season.updateCoachPlan(plan)

        let effective = season.effectiveCoachPlan()
        XCTAssertEqual(effective.starPlayerIDs, [teamRoster[0].id])
        XCTAssertEqual(effective.playmakerID, teamRoster[2].id)
        XCTAssertEqual(effective.futureStarID, young.id)
        XCTAssertEqual(effective.futureCoachID, vet.id)
        XCTAssertEqual(effective.overallStyle, 0.2, accuracy: 1e-6)

        // Age constraints enforced
        let invalidFuture = TeamCoachPlan(
            starPlayerIDs: [teamRoster[0].id],
            futureStarID: vet.id,
            futureCoachID: young.id
        )
        season.updateCoachPlan(invalidFuture)
        XCTAssertNil(season.effectiveCoachPlan().futureStarID)
        XCTAssertNil(season.effectiveCoachPlan().futureCoachID)

        // Codable round-trip
        season.updateCoachPlan(plan)
        let data = try JSONEncoder().encode(season)
        let decoded = try JSONDecoder().decode(Season.self, from: data)
        XCTAssertEqual(decoded.effectiveCoachPlan(), effective)
    }

    func testTeamStatsAggregatesRegularSeasonAccurately() throws {
        let roster = try Roster.bundled()
        var season = try Season(roster: roster, userTeamID: 1, seed: 2027)
        for _ in 0..<20 {
            _ = try season.simulateNextDay()
        }

        let summary = season.teamStats(teamID: 1, postseason: false)
        XCTAssertGreaterThan(summary.games, 0)
        XCTAssertGreaterThan(summary.pointsForPerGame, 70)
        XCTAssertGreaterThan(summary.pointsAgainstPerGame, 70)
        XCTAssertGreaterThan(summary.fieldGoalPct, 0.3)
        XCTAssertLessThan(summary.fieldGoalPct, 0.7)
        XCTAssertFalse(summary.rows.isEmpty)

        // Sum of player points equals team pointsForPerGame * games
        let totalPlayerPoints = summary.rows.reduce(0) { $0 + $1.points }
        XCTAssertEqual(Double(totalPlayerPoints) / Double(summary.games), summary.pointsForPerGame, accuracy: 0.01)

        // Postseason stats should be empty during early regular season
        let ps = season.teamStats(teamID: 1, postseason: true)
        XCTAssertEqual(ps.games, 0)
        XCTAssertTrue(ps.rows.isEmpty)
    }

    func testTeamFinancesAndInfoSnapshots() throws {
        let roster = try Roster.bundled()
        var season = try Season(roster: roster, userTeamID: 1, seed: 2027)
        for _ in 0..<15 {
            _ = try season.simulateNextDay()
        }

        let finances = season.teamFinances(teamID: 1)
        XCTAssertEqual(finances.salaryCap, season.salaryCap)
        XCTAssertEqual(finances.hardCap, season.hardCap)
        XCTAssertEqual(finances.rosterCount, season.roster(1).count)
        XCTAssertNotNil(finances.coachRow)
        XCTAssertEqual(finances.playerRows.count, season.roster(1).count)
        XCTAssertEqual(finances.yearlyTotals.count, 4)
        XCTAssertEqual(finances.yearlyTotals[0], finances.currentPayroll)

        let info = season.teamInfo(teamID: 1, archives: [])
        let totalGames = info.wins + info.losses
        let splitGames = info.homeWins + info.homeLosses + info.awayWins + info.awayLosses
        XCTAssertEqual(totalGames, splitGames)
        XCTAssertEqual(info.topStars.count, 3)
        XCTAssertFalse(info.draftPicks.isEmpty)
        XCTAssertNotNil(info.coach)
    }

    func testCoachPlanAffectsMatchEngineUsageAndThreePointRate() throws {
        let roster = try Roster.bundled()
        let season = try Season(roster: roster, userTeamID: 1, seed: 2027)
        let homeRoster = season.roster(1)
        let awayRoster = season.roster(2)
        let homeParticipants = season.effectiveRotation(for: 1).compactMap { slot in
            homeRoster.first { $0.id == slot.playerID }.map { Participant(player: $0, slot: slot) }
        }
        let awayParticipants = season.effectiveRotation(for: 2).compactMap { slot in
            awayRoster.first { $0.id == slot.playerID }.map { Participant(player: $0, slot: slot) }
        }
        let fixture = Fixture(id: 1, day: 1, homeID: 1, awayID: 2, date: Date())

        let threeHeavy = TeamCoachPlan(attackZone: 1.0, shotPreference: 1.0)
        let midHeavy = TeamCoachPlan(attackZone: 0.0, shotPreference: 0.0)

        var threeHeavyAttempts = 0
        var midHeavyAttempts = 0
        for seed: UInt64 in 1...40 {
            var r1 = GameRandom(state: seed)
            let g1 = MatchEngine.play(fixture, home: homeParticipants, away: awayParticipants, homeCoachPlan: threeHeavy, random: &r1)
            threeHeavyAttempts += g1.home.players.reduce(0) { $0 + $1.threeAttempted }

            var r2 = GameRandom(state: seed)
            let g2 = MatchEngine.play(fixture, home: homeParticipants, away: awayParticipants, homeCoachPlan: midHeavy, random: &r2)
            midHeavyAttempts += g2.home.players.reduce(0) { $0 + $1.threeAttempted }
        }
        XCTAssertGreaterThan(threeHeavyAttempts, midHeavyAttempts)
    }
}
