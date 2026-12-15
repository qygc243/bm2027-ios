import XCTest
@testable import BMCore

final class ScenarioRosterNormalizationTests: XCTestCase {
    func testEveryScenarioHasUniquePlayersValidContractsAndLegalRosters() throws {
        for scenario in EraScenarioCatalog.all {
            let roster = try EraScenarioCatalog.roster(for: scenario.id)
            let active = roster.players.filter { !$0.retired }
            var owners: [String: String] = [:]
            for player in active {
                for key in player.identityKeys {
                    XCTAssertNil(owners[key], "\(scenario.id) duplicate \(player.name) / \(owners[key] ?? "")")
                    owners[key] = player.name
                }
            }
            for player in active where player.teamID != 0 {
                XCTAssertGreaterThan(player.salary, 0, "\(scenario.id) \(player.name) salary")
                XCTAssertGreaterThan(player.contractYears, 0, "\(scenario.id) \(player.name) years")
            }
            for team in roster.teams {
                let count = active.filter { $0.teamID == team.id }.count
                XCTAssertLessThanOrEqual(count, SalaryRules.rosterMax, "\(scenario.id) \(team.name)")
                XCTAssertGreaterThanOrEqual(count, 11, "\(scenario.id) \(team.name)")
            }
            XCTAssertNoThrow(try Season(roster: roster, options: NewLeagueOptions(userTeamID: 1, scenarioID: scenario.id)))
        }
    }

    func testHistoricalPayrollsAreScaledToModernEconomy() throws {
        let target = Double(RosterNormalization.targetAveragePayroll)
        for id in ["1971", "alltime", "1983", "1996", "2015"] {
            let roster = try EraScenarioCatalog.roster(for: id)
            let total = roster.players.filter { $0.teamID != 0 && !$0.retired }.reduce(0) { $0 + $1.salary }
            let average = Double(total) / Double(roster.teams.count)
            XCTAssertEqual(average / target, 1, accuracy: 0.12, "\(id) average payroll \(average)")
            XCTAssertTrue(roster.players.allSatisfy { $0.salary <= RosterNormalization.maxPlayerSalary })
        }
    }

    func testAllTimeLegendAppearsOnceAndRiordanKeepsDistinctName() throws {
        let alltime = try EraScenarioCatalog.roster(for: "alltime")
        XCTAssertEqual(alltime.players.filter { $0.englishName == "Ray Allen" || $0.name == "雷-阿伦" }.count, 1)
        let classic = try EraScenarioCatalog.roster(for: "1971")
        XCTAssertEqual(classic.players.first { $0.englishName == "Mike Riordan" }?.name, "迈克-里奥丹")
    }

    func testRolloverTrimsAIRostersButLeavesUserTeam() throws {
        var season = try Season(roster: EraScenarioCatalog.roster(for: "2025"), options: NewLeagueOptions(userTeamID: 1))
        let pending = season.pendingProspectIDs
        let free = season.players.indices.filter { season.players[$0].teamID == 0 && !season.players[$0].retired && !pending.contains(season.players[$0].id) }
        for index in free.prefix(8) {
            season.players[index].teamID = 2
            season.players[index].salary = SalaryRules.minSalary
            season.players[index].contractYears = 3
        }
        XCTAssertGreaterThan(season.roster(2).count, SalaryRules.rosterMax)
        let next = try Season(rollingOver: season)
        XCTAssertLessThanOrEqual(next.roster(2).count, SalaryRules.rosterMax)
    }

    func testUserRotationIsRepairedWhenRenewalsReleasePlayers() throws {
        var season = try Season(roster: EraScenarioCatalog.roster(for: "2025"), options: NewLeagueOptions(userTeamID: 1))
        let starter = try XCTUnwrap(season.rotation(1).first { $0.starter })
        let index = try XCTUnwrap(season.players.firstIndex { $0.id == starter.playerID })
        season.players[index].contractYears = 1
        season.finishRenewalsIfNeeded()
        XCTAssertEqual(season.players[index].teamID, 0)
        XCTAssertTrue(season.validRotation(season.rotation(1), for: 1))
    }
}

final class ScenarioCareerStressTests: XCTestCase {
    func testHistoricalScenariosPlayFullSeasonAndRollOver() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["BM_STRESS"] == "1")
        for id in ["1971", "alltime", "2015", "1983"] {
            var league = League(season: try Season(
                roster: EraScenarioCatalog.roster(for: id),
                options: NewLeagueOptions(userTeamID: 1, scenarioID: id, seed: 77)
            ))
            for _ in 0..<2 {
                var season = league.season
                var steps = 0
                while season.phase != .complete && steps < 600 {
                    steps += 1
                    if season.awaitingUserDraftPick {
                        XCTAssertTrue(season.autoResolveUserDraftPick(), id)
                        continue
                    }
                    _ = try season.simulateNextDay()
                }
                XCTAssertEqual(season.phase, .complete, id)
                for team in season.teams where team.id != 1 {
                    XCTAssertLessThanOrEqual(season.roster(team.id).count, SalaryRules.rosterMax + 2, "\(id) \(team.name)")
                }
                league.season = season
                try league.startNextSeason()
                for team in league.season.teams where team.id != 1 {
                    XCTAssertLessThanOrEqual(league.season.roster(team.id).count, SalaryRules.rosterMax, "\(id) \(team.name)")
                }
                let payrolls = league.season.teams.map { league.season.payroll($0.id) }
                XCTAssertGreaterThan(payrolls.min() ?? 0, SalaryRules.minSalary * 8, id)
            }
        }
    }
}

final class OffseasonFlowTests: XCTestCase {
    func testLotteryHappensAfterTheLatestPossibleFinalsGame() throws {
        for year in [1971, 1996, 2025, 2026] {
            let calendar = LeagueCalendar(startYear: year)
            let finalsGame7 = calendar.playoffsStartDay + PostseasonRound.finals.dayOffset + 12
            XCTAssertGreaterThan(calendar.lotteryDay, finalsGame7, "\(year)")
            XCTAssertLessThan(calendar.lotteryDay, calendar.renewalsDay, "\(year)")
        }
    }

    func testFreeAgencyEligibilityExplainsWhoCanBeSigned() throws {
        var season = try Season(roster: EraScenarioCatalog.roster(for: "2025"), options: NewLeagueOptions(userTeamID: 1))
        let assets = season.freeAgents.map { RenewalAsset(kind: .player, assetID: $0.id) }
        let states: [FreeAgencyEligibility] = assets.map { season.freeAgencyEligibility(for: $0) }
        let asking: [Int] = assets.map { FreeAgencyRules.salary(for: $0, step: 0, in: season) ?? Int.max }
        let cheapest: Int = try XCTUnwrap(asking.indices.min { asking[$0] < asking[$1] })
        let asset: RenewalAsset = assets[cheapest]
        print("FA eligibility signable=\(states.filter(\.canSign).count) total=\(states.count)")
        XCTAssertTrue(season.freeAgencyEligibility(for: asset).canSign)
        let others: [Int] = season.players.indices.filter { index in
            let player = season.players[index]
            return player.teamID == 0 && !player.retired && player.id != asset.assetID
                && !season.pendingProspectIDs.contains(player.id)
        }
        for index in others.prefix(SalaryRules.rosterMax - season.roster(1).count) {
            season.players[index].teamID = 1
            season.players[index].salary = SalaryRules.minSalary
            season.players[index].contractYears = 1
        }
        XCTAssertEqual(season.freeAgencyEligibility(for: asset), .rosterFull)
    }
}
