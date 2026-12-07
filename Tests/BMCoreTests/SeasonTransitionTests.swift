import Foundation
import XCTest
@testable import BMCore

final class SeasonTransitionTests: XCTestCase {
    func testRetirementRuleBoundariesAcrossRatingServiceAndTeamStatus() throws {
        let source = try XCTUnwrap(Season(roster: .bundled(), seed: 11).players.first)
        for age in [40, 41, 43, 44] {
            for rating in [79, 80, 90] {
                for yearsLeague in [2, 10] {
                    for teamID in [0, 1] {
                        var player = source
                        player.age = age
                        player.rating = rating
                        player.yearsLeague = yearsLeague
                        player.teamID = teamID
                        var random = GameRandom(state: UInt64(age * 10_000 + rating * 10 + yearsLeague + teamID))
                        let retires = SeasonTransitionRules.retirementCandidate(player, random: &random)

                        if age >= 44 {
                            XCTAssertTrue(retires)
                        } else if age >= 41 {
                            XCTAssertEqual(retires, rating < 80)
                        } else if yearsLeague <= 4 {
                            XCTAssertFalse(retires)
                        } else if age == 40 {
                            XCTAssertEqual(retires, teamID == 0)
                        }
                    }
                }
            }
        }
    }

    func testYoungRetirementUsesSeededRandomRollAndUnteamedBonus() throws {
        let source = try XCTUnwrap(Season(roster: .bundled(), seed: 12).players.first)
        var rostered = source
        rostered.age = 34
        rostered.rating = 75
        rostered.potential = 6
        rostered.yearsLeague = 10
        rostered.teamID = 1
        var unteamed = rostered
        unteamed.teamID = 0
        var rosteredRetirements = 0
        var unteamedRetirements = 0
        for seed in 1...100 {
            var rosteredRandom = GameRandom(state: UInt64(seed))
            var unteamedRandom = GameRandom(state: UInt64(seed))
            if SeasonTransitionRules.retirementCandidate(rostered, random: &rosteredRandom) {
                rosteredRetirements += 1
            }
            if SeasonTransitionRules.retirementCandidate(unteamed, random: &unteamedRandom) {
                unteamedRetirements += 1
            }
        }
        XCTAssertEqual(rosteredRetirements, 0)
        XCTAssertGreaterThan(unteamedRetirements, 0)
        XCTAssertLessThan(unteamedRetirements, 100)
    }

    func testLegacyPlayerCoachSeasonAndArchiveDecoding() throws {
        let roster = try Roster.bundled()
        let player = try XCTUnwrap(roster.players.first)
        var playerObject = try jsonObject(player)
        for key in ["retired", "retiredYear", "hallOfFameYear", "hallOfFameScore", "experience"] {
            playerObject.removeValue(forKey: key)
        }
        let decodedPlayer = try JSONDecoder().decode(Player.self, from: jsonData(playerObject))
        XCTAssertFalse(decodedPlayer.retired)
        XCTAssertNil(decodedPlayer.retiredYear)
        XCTAssertNil(decodedPlayer.hallOfFameYear)
        XCTAssertNil(decodedPlayer.hallOfFameScore)
        XCTAssertEqual(decodedPlayer.experience, 0)

        let coach = try XCTUnwrap(roster.coaches.first)
        var coachObject = try jsonObject(coach)
        coachObject.removeValue(forKey: "retired")
        XCTAssertFalse(try JSONDecoder().decode(Coach.self, from: jsonData(coachObject)).retired)

        let season = try Season(roster: roster, seed: 13)
        var seasonObject = try jsonObject(season)
        for key in ["foundingYear", "openingRatings", "seasonEndProcessed", "seasonTransitionReport"] {
            seasonObject.removeValue(forKey: key)
        }
        let decodedSeason = try JSONDecoder().decode(Season.self, from: jsonData(seasonObject))
        XCTAssertEqual(decodedSeason.foundingYear, decodedSeason.leagueCalendar.startYear)
        XCTAssertTrue(decodedSeason.openingRatings.isEmpty)
        XCTAssertFalse(decodedSeason.seasonEndProcessed)
        XCTAssertNil(decodedSeason.seasonTransitionReport)

        let archive = SeasonArchive(
            startYear: season.leagueCalendar.startYear,
            userTeamID: season.userTeamID,
            records: [],
            salaryCap: season.salaryCap,
            injuryLog: [],
            champion: nil,
            playerLines: []
        )
        var archiveObject = try jsonObject(archive)
        archiveObject.removeValue(forKey: "transitionReport")
        XCTAssertNil(try JSONDecoder().decode(SeasonArchive.self, from: jsonData(archiveObject)).transitionReport)
    }

    func testRolloverKeepsSignedSalaryAndAppliesPendingContract() throws {
        var previous = try Season(roster: .bundled(), seed: 14)
        let playerID = try XCTUnwrap(previous.roster(previous.userTeamID).first?.id)
        let index = try XCTUnwrap(previous.players.firstIndex { $0.id == playerID })
        previous.players[index].salary = 28_765_432
        previous.players[index].contractYears = 3
        previous.players[index].pendingContract = nil

        var next = try Season(rollingOver: previous)
        let unchanged = try XCTUnwrap(next.players.first { $0.id == playerID })
        XCTAssertEqual(unchanged.salary, 28_765_432)
        XCTAssertEqual(unchanged.contractYears, 2)
        XCTAssertEqual(unchanged.age, previous.players[index].age + 1)
        XCTAssertEqual(unchanged.yearsLeague, previous.players[index].yearsLeague + 1)

        previous.players[index].pendingContract = PendingContract(salary: 31_250_000, years: 4)
        next = try Season(rollingOver: previous)
        let signed = try XCTUnwrap(next.players.first { $0.id == playerID })
        XCTAssertEqual(signed.salary, 31_250_000)
        XCTAssertEqual(signed.contractYears, 4)
        XCTAssertNil(signed.pendingContract)
    }

    func testRetiredAssetsAreExcludedFromMarketsTradesRotationsAndPayroll() throws {
        var season = try season(onDay: Season(roster: .bundled(), seed: 15).leagueCalendar.freeAgencyDay, seed: 15)
        let freePlayer = try XCTUnwrap(season.freeAgents.first)
        let freePlayerIndex = try XCTUnwrap(season.players.firstIndex { $0.id == freePlayer.id })
        season.players[freePlayerIndex].retired = true
        season.players[freePlayerIndex].teamID = 0
        season.players[freePlayerIndex].salary = 0
        season.players[freePlayerIndex].contractYears = 0
        let playerAsset = RenewalAsset(kind: .player, assetID: freePlayer.id)
        XCTAssertFalse(season.freeAgents.contains { $0.id == freePlayer.id })
        XCTAssertNil(season.prepareFreeAgencyNegotiation(for: playerAsset))
        if case .unavailable = season.submitFreeAgencyBid(playerAsset, years: 2, step: 0) {
        } else {
            XCTFail("A retired free agent must not accept a bid")
        }

        let freeCoach = try XCTUnwrap(season.coaches.first { $0.teamID == 0 && !$0.retired })
        let coachIndex = try XCTUnwrap(season.coaches.firstIndex { $0.id == freeCoach.id })
        season.coaches[coachIndex].retired = true
        let coachAsset = RenewalAsset(kind: .coach, assetID: freeCoach.id)
        XCTAssertNil(season.prepareFreeAgencyNegotiation(for: coachAsset))
        season.prepareFreeAgency()
        XCTAssertFalse(season.freeAgencyMarketOffers.contains {
            $0.asset == playerAsset || $0.asset == coachAsset
        })
        _ = season.resolveFreeAgency()
        XCTAssertEqual(season.players.first { $0.id == freePlayer.id }?.teamID, 0)

        let rostered = try XCTUnwrap(season.roster(season.userTeamID).first)
        let partnerPlayer = try XCTUnwrap(season.roster(26).first)
        let rosteredIndex = try XCTUnwrap(season.players.firstIndex { $0.id == rostered.id })
        season.players[rosteredIndex].salary = 10_000_000
        let payrollBeforeRetirement = season.payroll(season.userTeamID)
        season.players[rosteredIndex].retired = true
        XCTAssertFalse(season.renewalAssets(for: season.userTeamID).contains(
            RenewalAsset(kind: .player, assetID: rostered.id)
        ))
        XCTAssertThrowsError(try season.releasePlayer(rostered.id))
        XCTAssertThrowsError(try season.evaluate(TradeOffer(
            partnerID: 26,
            outgoingIDs: [rostered.id],
            incomingIDs: [partnerPlayer.id]
        )))
        season.players[rosteredIndex].teamID = 0
        season.players[rosteredIndex].salary = 0
        XCTAssertFalse(season.roster(season.userTeamID).contains { $0.id == rostered.id })
        XCTAssertEqual(season.payroll(season.userTeamID), payrollBeforeRetirement - 10_000_000)
    }

    func testFinalsSettlementRetiresPlayersPreservesDataAndRunsOnceAfterReload() throws {
        var season = try Season(roster: .bundled(), seed: 16)
        for index in season.players.indices {
            season.players[index].age = 25
            season.players[index].yearsLeague = 0
        }
        for index in season.coaches.indices {
            season.coaches[index].age = 30
        }
        let playerID = try XCTUnwrap(season.rotation(season.userTeamID).first?.playerID)
        let playerIndex = try XCTUnwrap(season.players.firstIndex { $0.id == playerID })
        let originalName = season.players[playerIndex].name
        let originalPosition = season.players[playerIndex].position
        season.players[playerIndex].age = 44
        season.players[playerIndex].yearsLeague = 12
        season.players[playerIndex].salary = 24_000_000
        season.players[playerIndex].contractYears = 2
        season.players[playerIndex].pendingContract = PendingContract(salary: 25_000_000, years: 3)
        season.players[playerIndex].passing = 85
        var honors = zeroedHonors(season.players[playerIndex].honors)
        honors.mvps = 10
        season.players[playerIndex].honors = honors
        let nonHallPlayer = try XCTUnwrap(season.freeAgents.first { $0.id != playerID })
        let nonHallIndex = try XCTUnwrap(season.players.firstIndex { $0.id == nonHallPlayer.id })
        season.players[nonHallIndex].age = 44
        season.players[nonHallIndex].yearsLeague = 12
        var nonHallHonors = zeroedHonors(season.players[nonHallIndex].honors)
        nonHallHonors.mvps = 9
        nonHallHonors.fmvps = 1
        nonHallHonors.allStars = 1
        season.players[nonHallIndex].honors = nonHallHonors
        let previousPenalty = season.salaryPenalties[season.userTeamID, default: 0]

        season.processSeasonEndTransitions()
        let report = try XCTUnwrap(season.seasonTransitionReport)
        let player = try XCTUnwrap(season.players.first { $0.id == playerID })
        XCTAssertTrue(player.retired)
        XCTAssertEqual(player.retiredYear, season.leagueCalendar.startYear)
        XCTAssertEqual(player.teamID, 0)
        XCTAssertEqual(player.salary, 0)
        XCTAssertEqual(player.contractYears, 0)
        XCTAssertNil(player.pendingContract)
        XCTAssertEqual(player.name, originalName)
        XCTAssertEqual(player.position, originalPosition)
        XCTAssertEqual(player.hallOfFameScore, 120)
        XCTAssertEqual(player.hallOfFameYear, season.leagueCalendar.startYear)
        XCTAssertTrue(report.hallOfFame.contains(playerID))
        XCTAssertEqual(report.hallOfFame.count, 1)
        XCTAssertNil(season.players.first { $0.id == nonHallPlayer.id }?.hallOfFameScore)
        XCTAssertTrue(report.retirees.contains {
            $0.playerID == playerID && $0.becameCoach && $0.hallOfFame
        })
        XCTAssertNotNil(report.potentialElevenBeforePlayoffReward)
        XCTAssertNotNil(report.potentialElevenAfterPlayoffReward)
        XCTAssertFalse(season.rotation(season.userTeamID).contains { $0.playerID == playerID })
        XCTAssertEqual(season.salaryPenalties[season.userTeamID, default: 0], previousPenalty)
        let playerCoachID = try XCTUnwrap(report.newCoachesFromPlayers.first { coachID in
            season.coaches.first(where: { $0.id == coachID })?.name == originalName
        })
        let playerCoach = try XCTUnwrap(season.coaches.first { $0.id == playerCoachID })
        XCTAssertEqual(playerCoach.englishName, player.englishName)
        XCTAssertEqual(playerCoach.age, player.age)

        let encoded = try JSONEncoder().encode(season)
        var reloaded = try JSONDecoder().decode(Season.self, from: encoded)
        let originalCoachCount = reloaded.coaches.count
        let originalReport = try XCTUnwrap(reloaded.seasonTransitionReport)
        let randomState = reloaded.random.state
        reloaded.processSeasonEndTransitions()
        XCTAssertEqual(reloaded.coaches.count, originalCoachCount)
        XCTAssertEqual(reloaded.seasonTransitionReport, originalReport)
        XCTAssertEqual(reloaded.random.state, randomState)
    }

    func testPlayoffWinsAddOnePotentialUpToCap() throws {
        var season = try Season(roster: .bundled(), seed: 20)
        for index in season.players.indices {
            season.players[index].age = 25
            season.players[index].yearsLeague = 0
        }
        for index in season.coaches.indices {
            season.coaches[index].age = 30
        }

        let playoffTeamID = season.userTeamID
        let opponentTeamID = try XCTUnwrap(season.teams.first { $0.id != playoffTeamID }?.id)
        let nonPlayoffTeamID = try XCTUnwrap(
            season.teams.first { $0.id != playoffTeamID && $0.id != opponentTeamID }?.id
        )
        let risingPlayerID = try XCTUnwrap(season.roster(playoffTeamID).first?.id)
        let cappedPlayerID = try XCTUnwrap(season.roster(playoffTeamID).dropFirst().first?.id)
        let unchangedPlayerID = try XCTUnwrap(season.roster(nonPlayoffTeamID).first?.id)
        let risingPlayerIndex = try XCTUnwrap(season.players.firstIndex { $0.id == risingPlayerID })
        let cappedPlayerIndex = try XCTUnwrap(season.players.firstIndex { $0.id == cappedPlayerID })
        let unchangedPlayerIndex = try XCTUnwrap(season.players.firstIndex { $0.id == unchangedPlayerID })
        season.players[risingPlayerIndex].potential = 8
        season.players[cappedPlayerIndex].potential = 11
        season.players[unchangedPlayerIndex].potential = 8

        var postseason = Postseason(
            leagueCalendar: season.leagueCalendar,
            eastStandings: season.standings(.east),
            westStandings: season.standings(.west)
        )
        let playoffDay = season.leagueCalendar.playoffsStartDay
        let playoffWins = (0..<2).map { gameNumber in
            let fixture = Fixture(
                id: 1_000_000 + gameNumber,
                day: playoffDay + gameNumber,
                homeID: playoffTeamID,
                awayID: opponentTeamID,
                date: season.leagueCalendar.date(of: playoffDay + gameNumber)
            )
            return GameResult(
                fixture: fixture,
                home: BoxScore(teamID: playoffTeamID, periods: [100], players: []),
                away: BoxScore(teamID: opponentTeamID, periods: [90], players: [])
            )
        }
        postseason.append(playoffWins)
        season.postseason = postseason

        season.processSeasonEndTransitions()

        XCTAssertEqual(season.players.first { $0.id == risingPlayerID }?.potential, 9)
        XCTAssertEqual(season.players.first { $0.id == cappedPlayerID }?.potential, 11)
        XCTAssertEqual(season.players.first { $0.id == unchangedPlayerID }?.potential, 8)
    }

    func testCoachReviewFormulaAndRetirementBoundariesAndGeneratedRanges() throws {
        XCTAssertEqual(SeasonTransitionRules.expectedCoachWins(teamCount: 30, payrollRank: 4), 50.9, accuracy: 0.000_001)
        let chances = SeasonTransitionRules.coachReviewChances(
            wins: 52,
            expectedWins: 50.9,
            playoffWins: 4,
            age: 59
        )
        XCTAssertEqual(chances.improve, 13.609_756, accuracy: 0.000_01)
        XCTAssertEqual(chances.decline, 7.390_244, accuracy: 0.000_01)

        var season = try Season(roster: .bundled(), seed: 17)
        for index in season.players.indices {
            season.players[index].age = 25
            season.players[index].yearsLeague = 0
        }
        for index in season.coaches.indices {
            season.coaches[index].age = 30
        }
        let userCoachIndex = try XCTUnwrap(season.coaches.firstIndex { $0.teamID == season.userTeamID })
        let freeCoachIndex = try XCTUnwrap(season.coaches.firstIndex { $0.teamID == 0 && !$0.retired })
        let belowTeamBoundaryIndex = try XCTUnwrap(season.coaches.firstIndex {
            $0.teamID != 0 && $0.teamID != season.userTeamID && !$0.retired
        })
        let belowFreeBoundaryIndex = try XCTUnwrap(season.coaches.firstIndex {
            $0.teamID == 0 && $0.id != season.coaches[freeCoachIndex].id && !$0.retired
        })
        season.coaches[userCoachIndex].age = 80
        season.coaches[userCoachIndex].pendingContract = PendingContract(salary: 8_000_000, years: 2)
        season.coaches[freeCoachIndex].age = 64
        season.coaches[belowTeamBoundaryIndex].age = 79
        season.coaches[belowFreeBoundaryIndex].age = 63
        let userCoachID = season.coaches[userCoachIndex].id
        let freeCoachID = season.coaches[freeCoachIndex].id
        let belowTeamCoachID = season.coaches[belowTeamBoundaryIndex].id
        let belowFreeCoachID = season.coaches[belowFreeBoundaryIndex].id
        let originalCoachIDs = Set(season.coaches.map(\.id))

        season.processSeasonEndTransitions()
        let report = try XCTUnwrap(season.seasonTransitionReport)
        XCTAssertTrue(season.coaches.first { $0.id == userCoachID }?.retired == true)
        XCTAssertTrue(season.coaches.first { $0.id == freeCoachID }?.retired == true)
        XCTAssertFalse(season.coaches.first { $0.id == belowTeamCoachID }?.retired ?? true)
        XCTAssertFalse(season.coaches.first { $0.id == belowFreeCoachID }?.retired ?? true)
        XCTAssertEqual(season.coaches.first { $0.id == userCoachID }?.pendingContract, nil)
        XCTAssertTrue(report.userCoachRetired)
        XCTAssertEqual(report.retiredCoaches.count, 2)
        XCTAssertEqual(report.generatedCoaches, 2)
        let generated = season.coaches.filter { !originalCoachIDs.contains($0.id) }
        XCTAssertEqual(generated.count, 2)
        for coach in generated {
            XCTAssertTrue((30...60).contains(coach.age))
            XCTAssertTrue((-2...2).contains(coach.techLevel))
            XCTAssertTrue((-2...2).contains(coach.techDev))
            XCTAssertTrue((35...45).contains(coach.shotInsideBase))
            XCTAssertTrue((35...45).contains(coach.shotThreeBase))
            XCTAssertTrue((35...45).contains(coach.offenseBase))
            XCTAssertTrue((35...45).contains(coach.defenseBase))
            XCTAssertEqual(coach.teamID, 0)
            XCTAssertEqual(coach.salary, 0)
            XCTAssertEqual(coach.contractYears, 0)
        }
    }

    func testOctoberCleanupRetiresEligibleVeteranFreeAgents() throws {
        var season = try Season(roster: .bundled(), seed: 18)
        for index in season.players.indices {
            season.players[index].teamID = season.userTeamID
            season.players[index].age = 30
            season.players[index].yearsLeague = 3
            var honors = season.players[index].honors
            honors.mvps = 10
            season.players[index].honors = honors
        }
        let freeAgentIndices = Array(season.players.indices.prefix(85))
        let youngStarIndex = freeAgentIndices[0]
        let veteranIndex = freeAgentIndices[1]
        season.players[youngStarIndex].age = 23
        season.players[youngStarIndex].rating = 93
        season.players[veteranIndex].age = 34
        for index in freeAgentIndices {
            season.players[index].teamID = 0
        }
        let youngStarID = season.players[youngStarIndex].id
        let veteranID = season.players[veteranIndex].id
        for index in season.coaches.indices {
            season.coaches[index].teamID = 0
            season.coaches[index].retired = false
        }

        season.processOctoberTransitionCleanup()
        let report = try XCTUnwrap(season.seasonTransitionReport)
        XCTAssertEqual(season.freeAgents.count, 84)
        XCTAssertEqual(report.retirees.count, 1)
        XCTAssertEqual(report.hallOfFame.count, 1)
        XCTAssertTrue(season.players.first { $0.id == veteranID }?.retired == true)
        XCTAssertTrue(season.freeAgents.contains { $0.id == youngStarID })
        XCTAssertEqual(season.players.first { $0.id == youngStarID }?.rating, 93)
        XCTAssertEqual(season.coaches.filter { $0.teamID == 0 && !$0.retired }.count, 20)
    }

    func testDevelopmentBoundsFoundingSeasonAndAgeDirection() throws {
        var season = try Season(roster: .bundled(), seed: 19)
        let youngIndex = try XCTUnwrap(season.players.firstIndex {
            $0.teamID == season.userTeamID && !$0.retired && $0.rating < 85
        })
        let oldIndex = try XCTUnwrap(season.players.firstIndex {
            $0.teamID == season.userTeamID && !$0.retired && $0.rating >= 90 && $0.offense >= 85
        })
        season.foundingYear = season.leagueCalendar.startYear
        let baseline = (1...11).map {
            SeasonDevelopmentRules.skillValue(season.players[youngIndex], index: $0)
        }
        SeasonDevelopmentRules.developSkills(playerIndex: youngIndex, increment: false, season: &season)
        XCTAssertEqual(
            (1...11).map { SeasonDevelopmentRules.skillValue(season.players[youngIndex], index: $0) },
            baseline
        )

        season.foundingYear -= 1
        var youngBase = season.players[youngIndex]
        youngBase.age = 22
        youngBase.potential = 10
        var youngDeltas: [Int] = []
        for seed in 1...30 {
            season.players[youngIndex] = youngBase
            season.random = GameRandom(state: UInt64(seed))
            for _ in 0..<82 {
                SeasonDevelopmentRules.develop(
                    playerIndex: youngIndex,
                    minutes: 30,
                    per: 50,
                    season: &season
                )
            }
            youngDeltas.append(season.players[youngIndex].rating - youngBase.rating)
        }
        let meanYoungDelta = Double(youngDeltas.reduce(0, +)) / Double(youngDeltas.count)
        XCTAssertGreaterThan(meanYoungDelta, 0)

        season.players[oldIndex].age = 36
        let oldBase = season.players[oldIndex]
        var oldDeltas: [Int] = []
        for seed in 101...130 {
            season.players[oldIndex] = oldBase
            season.random = GameRandom(state: UInt64(seed))
            for _ in 0..<82 {
                SeasonDevelopmentRules.develop(
                    playerIndex: oldIndex,
                    minutes: 48,
                    per: 0,
                    season: &season
                )
            }
            oldDeltas.append(season.players[oldIndex].rating - oldBase.rating)
        }
        let meanOldDelta = Double(oldDeltas.reduce(0, +)) / Double(oldDeltas.count)
        XCTAssertLessThan(meanOldDelta, 0)
        for index in [youngIndex, oldIndex] {
            for skill in 1...11 {
                XCTAssertTrue((25...99).contains(SeasonDevelopmentRules.skillValue(season.players[index], index: skill)))
            }
            XCTAssertTrue((1...10).contains(season.players[index].potential))
        }
        XCTAssertEqual(SeasonDevelopmentRules.coachSkill(1, teamID: -1, season: season), -2)
        XCTAssertEqual(SeasonDevelopmentRules.coachSkill(2, teamID: -1, season: season), -2)
        XCTAssertEqual(SeasonDevelopmentRules.coachSkill(3, teamID: -1, season: season), 40)
        XCTAssertEqual(
            SeasonDevelopmentRules.trainingMultiplier(
                27,
                player: season.players[youngIndex],
                skillIndex: 1,
                increment: true,
                season: season
            ),
            27
        )
    }

    func testSkillChangesRecalculateRatingOffenseAndDefense() throws {
        var season = try Season(roster: .bundled(), seed: 20)
        let index = try XCTUnwrap(season.players.firstIndex { $0.teamID == season.userTeamID })
        SeasonDevelopmentRules.updateSkill(playerIndex: index, skillIndex: 1, value: 500, season: &season)
        XCTAssertEqual(season.players[index].physique, 99)
        XCTAssertEqual(season.players[index].rating, PlayerRatings.overall(
            position: season.players[index].position,
            skills: season.players[index].skills
        ))
        XCTAssertEqual(season.players[index].offense, PlayerRatings.offense(
            position: season.players[index].position,
            skills: season.players[index].skills
        ))
        XCTAssertEqual(season.players[index].defense, PlayerRatings.defense(
            position: season.players[index].position,
            skills: season.players[index].skills
        ))
        SeasonDevelopmentRules.updateSkill(playerIndex: index, skillIndex: 1, value: -100, season: &season)
        XCTAssertEqual(season.players[index].physique, 25)
    }

    func testGamePERUsesSingleGameEfficiencyAndOriginalRounding() {
        var line = PlayerLine(playerID: 1, name: "Sample", minutes: 32)
        line.insideMade = 8
        line.insideAttempted = 12
        line.midMade = 2
        line.midAttempted = 5
        line.threeMade = 3
        line.threeAttempted = 7
        line.freeThrowsMade = 4
        line.freeThrowsAttempted = 5
        line.offensiveRebounds = 4
        line.defensiveRebounds = 5
        line.assists = 7
        line.steals = 2
        line.blocks = 1

        let wonPER = SeasonDevelopmentRules.gamePER(line: line, won: true)
        let lostPER = SeasonDevelopmentRules.gamePER(line: line, won: false)
        XCTAssertEqual(wonPER, 39.1, accuracy: 0.000_001)
        XCTAssertEqual(lostPER, 34.2, accuracy: 0.000_001)
        XCTAssertEqual(SeasonDevelopmentRules.integerPER(wonPER), 39)
        XCTAssertEqual(SeasonDevelopmentRules.integerPER(wonPER + 0.5), 40)
    }

    func testHallOfFameWeightsAndRingMultiplier() throws {
        let source = try XCTUnwrap(Season(roster: .bundled(), seed: 21).players.first)
        var honors = zeroedHonors(source.honors)
        honors.mvps = 2
        honors.fmvps = 1
        honors.allTeam1 = 1
        honors.allStarsMvps = 3
        honors.rings = 2
        XCTAssertEqual(SeasonTransitionRules.hallOfFameScore(honors), 52)

        honors = zeroedHonors(source.honors)
        honors.allStars = 1
        honors.rings = 3
        XCTAssertEqual(SeasonTransitionRules.hallOfFameScore(honors), 8)
        honors.rings = 0
        honors.mvps = 10
        XCTAssertEqual(SeasonTransitionRules.hallOfFameScore(honors), 122)
    }

    func testThreeSeasonRolloverMetrics() throws {
        guard ProcessInfo.processInfo.environment["RUN_M36_SIM"] == "1" else {
            throw XCTSkip("Set RUN_M36_SIM=1 to run the three-rollover metrics.")
        }
        let roster = try Roster.bundled()
        let bostonID = try XCTUnwrap(roster.teams.first { $0.code == "BOS" }?.id)
        var league = League(season: try Season(roster: roster, userTeamID: bostonID, seed: 2027))

        for seasonNumber in 1...3 {
            let startedAt = Date()
            let startRoster = league.season.players.filter { $0.teamID != 0 && !$0.retired }
            let startMean = meanRating(startRoster)
            var previousTeamIDByPlayerID: [Int: Int] = [:]
            var unrenewedAIPlayerIDs = Set<Int>()
            var bird83RenewedPlayerIDs = Set<Int>()
            while league.season.phase != .complete {
                for player in league.season.players where player.teamID != 0 && !player.retired {
                    previousTeamIDByPlayerID[player.id] = player.teamID
                }
                if league.season.day == league.season.leagueCalendar.freeAgencyDay - 1 {
                    unrenewedAIPlayerIDs = Set(league.season.players.compactMap { player in
                        guard !player.retired,
                              player.teamID != 0,
                              player.teamID != league.season.userTeamID,
                              player.rating >= 80,
                              player.contractYears <= 1,
                              player.pendingContract == nil else { return nil }
                        return player.id
                    })
                }
                if league.season.day == league.season.leagueCalendar.freeAgencyDay {
                    bird83RenewedPlayerIDs = Set(league.season.players.compactMap { player in
                        guard !player.retired,
                              player.teamID != 0,
                              player.teamID != league.season.userTeamID,
                              player.rating >= 83,
                              player.contractYears <= 1,
                              player.pendingContract != nil else { return nil }
                        return player.id
                    })
                }
                if league.season.awaitingUserDraftPick {
                    XCTAssertTrue(league.season.autoResolveUserDraftPick())
                    continue
                }
                _ = try league.season.simulateNextDay()
            }
            for player in league.season.players where player.teamID != 0 && !player.retired {
                previousTeamIDByPlayerID[player.id] = player.teamID
            }
            let freeAgentsBeforeCleanup = league.season.freeAgents
            let freeAgents80BeforeCleanup = freeAgentsBeforeCleanup.filter { $0.rating >= 80 }.count
            let freeAgents85BeforeCleanup = freeAgentsBeforeCleanup.filter { $0.rating >= 85 }.count
            league.season.processOctoberTransitionCleanup()
            let endingSeason = league.season
            let report = try XCTUnwrap(endingSeason.seasonTransitionReport)
            let endingPlayersByID = Dictionary(uniqueKeysWithValues: endingSeason.players.map { ($0.id, $0) })
            let endRoster = endingSeason.players.filter { $0.teamID != 0 && !$0.retired }
            let endMean = meanRating(endRoster)
            let potentialElevenBefore = try XCTUnwrap(report.potentialElevenBeforePlayoffReward)
            let potentialElevenAfter = try XCTUnwrap(report.potentialElevenAfterPlayoffReward)
            let rosteredRetirees = report.retirees.filter { $0.lastTeamID != nil }.count
            let freeAgentRetirees = report.retirees.count - rosteredRetirees
            let topRetirees = report.retirees.sorted {
                if $0.rating != $1.rating { return $0.rating > $1.rating }
                return $0.playerID < $1.playerID
            }.prefix(10).map { entry in
                let teamName = entry.lastTeamID.flatMap { endingSeason.team($0)?.code } ?? "FA"
                return "\(entry.name)(\(entry.age),\(entry.rating),\(teamName))"
            }.joined(separator: "; ")
            let rostered90 = endRoster.filter { $0.rating >= 90 }.count
            let topFreeAgents = endingSeason.freeAgents.sorted {
                if $0.rating != $1.rating { return $0.rating > $1.rating }
                return $0.id < $1.id
            }.prefix(10).map { player in
                let previousTeam = previousTeamIDByPlayerID[player.id].map { String($0) } ?? "FA"
                return "\(player.name)(\(player.age),\(player.rating),\(previousTeam))"
            }.joined(separator: "; ")
            let signedByOctober = unrenewedAIPlayerIDs.filter {
                guard let player = endingPlayersByID[$0] else { return false }
                return player.teamID != 0 && !player.retired
            }.count
            let freeAgents83 = endingSeason.freeAgents
                .filter { $0.rating >= 83 }
                .sorted {
                    if $0.rating != $1.rating { return $0.rating > $1.rating }
                    return $0.id < $1.id
                }
                .map { "\($0.name)(\($0.age),\($0.rating))" }
                .joined(separator: "; ")
            let guaranteeMisses = freeAgentsBeforeCleanup
                .filter { PlayerRatings.overall(position: $0.position, skills: $0.skills) >= 83 }
                .sorted {
                    let left = PlayerRatings.overall(position: $0.position, skills: $0.skills)
                    let right = PlayerRatings.overall(position: $1.position, skills: $1.skills)
                    if left != right { return left > right }
                    return $0.id < $1.id
                }
                .map { player in
                    let misses = guaranteeMissCounts(for: player, in: endingSeason)
                    return "\(player.name):mleUsed=\(misses.mleUsed),hardCap=\(misses.hardCap),"
                        + "rosterFull=\(misses.rosterFull),other=\(misses.other)"
                }
                .joined(separator: "; ")
            let mleSignings = endingSeason.midLevelExceptionUsedTeamIDs.count
            let guaranteeSignings = endingSeason.freeAgencyNews.filter { $0.text.contains("保障签约") }.count
            let aiReleases = endingSeason.freeAgencyNews.filter { $0.text.contains("裁掉") }.count
            let aiPenaltyTotal = endingSeason.nextSeasonSalaryPenalties.reduce(0) { total, entry in
                total + (entry.key == endingSeason.userTeamID ? 0 : entry.value)
            }
            let teamsOverHardCap = endingSeason.teams.filter {
                endingSeason.renewalCommittedPayroll(teamID: $0.id) > endingSeason.hardCap
            }.count
            let aiRosterCounts = endingSeason.teams
                .filter { $0.id != endingSeason.userTeamID }
                .map { endingSeason.roster($0.id).count }
            let aiRosterMinimum = aiRosterCounts.min() ?? 0
            let aiRosterMaximum = aiRosterCounts.max() ?? 0
            print(
                "M36 season \(seasonNumber) year=\(endingSeason.leagueCalendar.startYear) "
                    + "retirees=\(report.retirees.count) rostered=\(rosteredRetirees) FA=\(freeAgentRetirees) "
                    + "top10=[\(topRetirees)] HOF=\(report.hallOfFame.count) "
                    + "coachesRetired=\(report.retiredCoaches.count) generated=\(report.generatedCoaches) "
                    + "fromPlayers=\(report.newCoachesFromPlayers.count) "
                    + "leagueRosteredMean=\(String(format: "%.2f→%.2f", startMean, endMean)) "
                    + "potential11=\(potentialElevenBefore)→\(potentialElevenAfter) "
                    + "FAsBeforeCleanup=\(freeAgentsBeforeCleanup.count) "
                    + "FAs80+=\(freeAgents80BeforeCleanup) FAs85+=\(freeAgents85BeforeCleanup) "
                    + "FAsAtRollover=\(endingSeason.freeAgents.count) top10FAsAfterCleanup=[\(topFreeAgents)] "
                    + "aiExpiring80NotRenewed=\(unrenewedAIPlayerIDs.count) "
                    + "aiExpiring80SignedByOctober=\(signedByOctober) rostered90+=\(rostered90) "
                    + "FA83=[\(freeAgents83)] guaranteeMisses=[\(guaranteeMisses)] "
                    + "bird83Renewed=\(bird83RenewedPlayerIDs.count) "
                    + "mleSignings=\(mleSignings) guaranteeSignings=\(guaranteeSignings) "
                    + "aiReleases=\(aiReleases) aiPenaltyTotal=\(aiPenaltyTotal) "
                    + "teamsOverHardCap=\(teamsOverHardCap) "
                    + "aiRosterMin/Max=\(aiRosterMinimum)/\(aiRosterMaximum) "
                    + "wall=\(String(format: "%.2f", Date().timeIntervalSince(startedAt)))s"
            )
            try league.startNextSeason()
        }
    }

    private func meanRating(_ players: [Player]) -> Double {
        guard !players.isEmpty else { return 0 }
        return Double(players.reduce(0) { $0 + $1.rating }) / Double(players.count)
    }

    private struct GuaranteeMissCounts {
        var mleUsed = 0
        var hardCap = 0
        var rosterFull = 0
        var other = 0
    }

    private func guaranteeMissCounts(for player: Player, in season: Season) -> GuaranteeMissCounts {
        var counts = GuaranteeMissCounts()
        let signedPlayerIDs = Set((season.freeAgencyReport?.signings ?? []).compactMap {
            $0.asset.kind == .player ? $0.asset.assetID : nil
        })
        let minimumException = SalaryRules.scaled(
            SalaryRules.minContractExceptionLimit,
            index: season.salaryIndex
        )
        let asking = FreeAgencyRules.salary(
            for: RenewalAsset(kind: .player, assetID: player.id),
            step: 0,
            in: season
        ) ?? 0
        for team in season.teams where team.id != season.userTeamID {
            let squad = season.roster(team.id)
            let releaseCandidate = squad.count >= SalaryRules.rosterMax
                ? squad.filter {
                    !signedPlayerIDs.contains($0.id)
                        && $0.draft / 100 != season.leagueCalendar.startYear
                        && ($0.pendingContract?.salary
                            ?? ($0.contractYears >= 2 ? $0.salary : 0)) <= minimumException
                }.sorted {
                    let left = PlayerRatings.overall(position: $0.position, skills: $0.skills)
                    let right = PlayerRatings.overall(position: $1.position, skills: $1.skills)
                    if left != right { return left < right }
                    let leftSalary = $0.pendingContract?.salary ?? ($0.contractYears >= 2 ? $0.salary : 0)
                    let rightSalary = $1.pendingContract?.salary ?? ($1.contractYears >= 2 ? $1.salary : 0)
                    if leftSalary != rightSalary { return leftSalary < rightSalary }
                    return $0.id < $1.id
                }.first
                : nil
            if squad.count >= SalaryRules.rosterMax && releaseCandidate == nil {
                counts.rosterFull += 1
                continue
            }
            let payroll = season.renewalCommittedPayroll(teamID: team.id)
            let hasCapRoom = asking <= season.renewalCap - payroll
            if !hasCapRoom && season.midLevelExceptionUsedTeamIDs.contains(team.id) {
                counts.mleUsed += 1
                continue
            }
            let salary = hasCapRoom ? asking : min(asking, season.midLevelExceptionAmount)
            let replacementPayroll = payroll + (releaseCandidate.map {
                ($0.pendingContract?.salary
                    ?? ($0.contractYears < 2 ? 0 : $0.salary))
                    - ($0.pendingContract?.salary
                        ?? ($0.contractYears >= 2 ? $0.salary : 0))
            } ?? 0)
            if replacementPayroll + salary > season.hardCap {
                counts.hardCap += 1
                continue
            }
            let initialYears = FreeAgencyRules.maximumYears(for: player, salary: salary, in: season)
            let oneYearDecision = season.freeAgencySigningDecision(
                for: RenewalAsset(kind: .player, assetID: player.id),
                salary: salary,
                years: 1,
                teamID: team.id,
                replacingPlayerID: releaseCandidate?.id
            )
            let years = oneYearDecision == .midLevelException
                ? min(initialYears, 3)
                : initialYears
            let decision = season.freeAgencySigningDecision(
                for: RenewalAsset(kind: .player, assetID: player.id),
                salary: salary,
                years: years,
                teamID: team.id,
                replacingPlayerID: releaseCandidate?.id
            )
            if decision == .rejected {
                counts.other += 1
            }
        }
        return counts
    }

    private func zeroedHonors(_ source: PlayerHonors) -> PlayerHonors {
        var honors = source
        honors.allStars = 0
        honors.allStarsMvps = 0
        honors.allTeam1 = 0
        honors.allTeam2 = 0
        honors.allTeam3 = 0
        honors.best3ptsers = 0
        honors.bestBlockers = 0
        honors.bestPassers = 0
        honors.bestRebounders = 0
        honors.bestRookie = 0
        honors.bestScorers = 0
        honors.bestStealers = 0
        honors.defTeam1 = 0
        honors.defTeam2 = 0
        honors.defTeam3 = 0
        honors.dpoy = 0
        honors.fmvps = 0
        honors.mvps = 0
        honors.rings = 0
        honors.sixmans = 0
        return honors
    }

    private func season(onDay day: Int, seed: UInt64) throws -> Season {
        let season = try Season(roster: .bundled(), seed: seed)
        var object = try jsonObject(season)
        object["day"] = day
        return try JSONDecoder().decode(Season.self, from: jsonData(object))
    }

    private func jsonObject<T: Encodable>(_ value: T) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
    }

    private func jsonData(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object)
    }
}
