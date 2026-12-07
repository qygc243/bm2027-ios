import Foundation
import XCTest
@testable import BMCore

final class RenewalsTests: XCTestCase {
    func testSalaryBasesMatchOriginalSmaliForRosterPlayers() throws {
        let roster = try Roster.bundled()
        let brown = try XCTUnwrap(roster.players.first { $0.englishName == "Jaylen Brown" })
        let tatum = try XCTUnwrap(roster.players.first { $0.englishName == "Jayson Tatum" })
        let vucevic = try XCTUnwrap(roster.players.first { $0.englishName == "Nikola Vucevic" })

        // Player.getValue uses raw=max(rating,60)+potential-age/3-40, with divisor 10 changed to 9;
        // ManagerMarket.getSalaryBase squares that Double, scales by 200/3, applies position,
        // 792-step and rating clamps, then the rings multiplier. Values below are hand-worked
        // from those smali steps using the roster's getAverageSkillAll rating.
        XCTAssertEqual(RenewalRules.salaryBase(for: brown), 29_807_764)
        XCTAssertEqual(RenewalRules.salaryBase(for: tatum), 25_100_328)
        XCTAssertEqual(RenewalRules.salaryBase(for: vucevic), 9_086_616)

        let coach = try XCTUnwrap(roster.coaches.first { $0.teamID == 1 })
        XCTAssertEqual(
            RenewalRules.salaryBase(for: coach),
            coach.techDev * 1_200_000 + (coach.techLevel + 6) * 750_000 - (coach.age > 55 ? 100_000 : 0)
        )
    }

    func testSalaryStepsProbabilityClampsAndAskSearch() {
        XCTAssertEqual(RenewalRules.salary(base: 100_000, step: -20), 84_000)
        XCTAssertEqual(RenewalRules.salary(base: 100_000, step: 0), 100_000)
        XCTAssertEqual(RenewalRules.salary(base: 100_000, step: 20), 115_000)

        XCTAssertEqual(RenewalRules.probability(years: 1, step: -20, loyalty: 1, askYears: 6), 0)
        XCTAssertEqual(RenewalRules.probability(years: 1, step: -20, loyalty: 3, askYears: 6), 10)
        XCTAssertEqual(RenewalRules.probability(years: 6, step: 20, loyalty: 6, askYears: 6), 100)
        XCTAssertEqual(RenewalRules.probability(years: 6, step: 15, loyalty: 3, askYears: 6), 74)
        XCTAssertEqual(RenewalRules.probability(years: 6, step: 16, loyalty: 3, askYears: 6), 76)
        XCTAssertEqual(RenewalRules.askingStep(years: 6, loyalty: 3), 16)
        XCTAssertEqual(RenewalRules.askingStep(years: 6, loyalty: 6), -12)
        XCTAssertEqual(RenewalRules.askingStep(years: 3, loyalty: 3), 20)
    }

    func testBundledRenewalRosterUsesRealSalariesAndExpiringPlayers() throws {
        var season = try Season(roster: .bundled(), seed: 24)
        let teamID = season.userTeamID
        let white = try XCTUnwrap(season.players.first { $0.name == "德里克·怀特" })
        XCTAssertEqual(white.salary, 20_071_429)
        XCTAssertEqual(white.contractYears, 4)

        let playerPayroll = season.players
            .filter { $0.teamID == teamID }
            .reduce(0) { $0 + ($1.contractYears >= 2 ? $1.salary : 0) }
        let coachSalary = season.coaches.first { $0.teamID == teamID }?.salary ?? 0
        XCTAssertEqual(
            season.renewalCommittedPayroll(teamID: teamID),
            playerPayroll + coachSalary
        )

        season = try settingDay(season, day: season.leagueCalendar.renewalsDay)
        let expiringNames = season.renewalAssets(for: teamID).compactMap { asset in
            season.players.first { $0.id == asset.assetID }?.name
        }
        XCTAssertEqual(
            expiringNames,
            ["尼古拉·武切维奇", "小罗恩·哈珀", "马克斯·舒尔加", "约翰·汤杰"]
        )
        XCTAssertEqual(season.players.first { $0.id == white.id }?.salary, 20_071_429)
        XCTAssertEqual(season.players.first { $0.id == white.id }?.contractYears, 4)
        XCTAssertGreaterThanOrEqual(season.renewalCommittedPayroll(teamID: teamID), white.salary)
    }

    func testSeededContractYearsStayWithinOriginalAgeRanges() throws {
        let roster = try Roster.bundled()
        let source = try XCTUnwrap(roster.players.first)
        let sourceCoach = try XCTUnwrap(roster.coaches.first)
        for (age, range) in [(25, 2...6), (26, 1...6), (30, 1...6), (31, 1...4), (34, 1...4), (35, 1...2)] {
            var player = source
            player.age = age
            var random = GameRandom(state: UInt64(age))
            XCTAssertTrue(range.contains(RenewalRules.yearsContract(for: player, random: &random)))
        }
        for (age, range) in [(63, 1...4), (64, 1...2)] {
            var coach = sourceCoach
            coach.age = age
            var random = GameRandom(state: UInt64(age))
            XCTAssertTrue(range.contains(RenewalRules.yearsContract(for: coach, random: &random)))
        }
    }

    func testCounterProgressionPatienceBreakOffAndCounterAcceptance() throws {
        var season = try preparedUserRenewalSeason()
        let asset = RenewalAsset(kind: .player, assetID: 3)
        let originalSalary = try XCTUnwrap(season.players.first { $0.id == asset.assetID }).salary
        let originalYears = try XCTUnwrap(season.players.first { $0.id == asset.assetID }).contractYears

        let first = season.submitRenewal(asset, years: 1, step: -20)
        XCTAssertEqual(first.result, .countered)
        XCTAssertEqual(first.negotiation?.history.last?.text.hasPrefix("太低了，至少 "), true)
        let counter = try XCTUnwrap(first.negotiation?.counterStep)
        let accepted = season.acceptRenewalCounter(asset)
        XCTAssertEqual(accepted.result, .accepted)
        XCTAssertEqual(season.players.first { $0.id == asset.assetID }?.salary, originalSalary)
        XCTAssertEqual(season.players.first { $0.id == asset.assetID }?.contractYears, originalYears)
        XCTAssertEqual(
            season.players.first { $0.id == asset.assetID }?.pendingContract,
            PendingContract(
                salary: try XCTUnwrap(season.renewalSalary(for: asset, step: counter)),
                years: try XCTUnwrap(accepted.negotiation?.counterYears)
            )
        )

        var matchedSeason = try preparedUserRenewalSeason(seed: 18)
        XCTAssertEqual(matchedSeason.submitRenewal(asset, years: 1, step: -20).result, .countered)
        let standingCounter = try XCTUnwrap(matchedSeason.negotiation(for: asset))
        let matched = matchedSeason.submitRenewal(
            asset,
            years: try XCTUnwrap(standingCounter.counterYears),
            step: try XCTUnwrap(standingCounter.counterStep)
        )
        XCTAssertEqual(matched.result, .accepted)

        var brokenSeason = try preparedUserRenewalSeason(seed: 19)
        var counterSteps: [Int] = []
        for attempt in 1...5 {
            let outcome = brokenSeason.submitRenewal(asset, years: 1, step: -20)
            if attempt < 5 {
                XCTAssertEqual(outcome.result, .countered)
                counterSteps.append(try XCTUnwrap(outcome.negotiation?.counterStep))
                XCTAssertEqual(outcome.negotiation?.patience, 5 - attempt)
                XCTAssertEqual(outcome.negotiation?.history.last?.text.hasPrefix("可以再近一点：") ?? false, attempt > 1)
            } else {
                XCTAssertEqual(outcome.result, .broken)
                XCTAssertEqual(outcome.negotiation?.status, .broken)
                XCTAssertEqual(outcome.negotiation?.patience, 0)
                XCTAssertTrue(outcome.negotiation?.history.last?.text.hasPrefix("谈崩了") ?? false)
            }
        }
        XCTAssertEqual(counterSteps, counterSteps.sorted(by: >))
        XCTAssertNil(brokenSeason.players.first { $0.id == asset.assetID }?.pendingContract)
    }

    func testRenewalCapBoundaryAndGateCondition() throws {
        var season = try preparedUserRenewalSeason()
        let asset = RenewalAsset(kind: .player, assetID: 3)
        let committed = season.renewalCommittedPayroll(teamID: season.userTeamID, replacing: asset)
        let offerAtCeiling = season.renewalCeiling - committed

        XCTAssertEqual(season.renewalPayrollAfterSigning(asset, salary: offerAtCeiling), season.renewalCeiling)
        XCTAssertTrue(season.renewalOfferWithinCeiling(asset, salary: offerAtCeiling))
        XCTAssertTrue(season.renewalOfferWithinCeiling(asset, salary: offerAtCeiling + 1_000))
        let offerAtHardCap = season.hardCap - committed
        XCTAssertTrue(season.renewalOfferWithinCeiling(asset, salary: offerAtHardCap))
        XCTAssertFalse(season.renewalOfferWithinCeiling(asset, salary: offerAtHardCap + 1_000))
        XCTAssertTrue(season.requiresRenewalGate(whenAdvancingTo: season.leagueCalendar.freeAgencyDay - 1))
        XCTAssertFalse(season.requiresRenewalGate(whenAdvancingTo: season.leagueCalendar.freeAgencyDay - 2))

        let negotiationIndex = try XCTUnwrap(season.renewalNegotiations.firstIndex { $0.asset == asset })
        season.renewalNegotiations[negotiationIndex].status = .signed
        let playerIndex = try XCTUnwrap(season.players.firstIndex { $0.id == asset.assetID })
        season.players[playerIndex].pendingContract = PendingContract(salary: 1_000_000, years: 2)
        XCTAssertFalse(season.requiresRenewalGate(whenAdvancingTo: season.leagueCalendar.freeAgencyDay - 1))
    }

    func testSignedPlayerIsExcludedFromGateAndRetainedAtFreeAgency() throws {
        var season = try preparedUserRenewalSeason()
        let asset = RenewalAsset(kind: .player, assetID: 3)
        XCTAssertEqual(season.submitRenewal(asset, years: 1, step: -20).result, .countered)
        XCTAssertEqual(season.acceptRenewalCounter(asset).result, .accepted)
        XCTAssertTrue(season.isRenewalSigned(asset))
        XCTAssertFalse(season.outstandingUserRenewalAssets.contains(asset))

        let pending = try XCTUnwrap(season.players.first { $0.id == asset.assetID }?.pendingContract)
        season = try settingDay(season, day: season.leagueCalendar.freeAgencyDay - 1)
        _ = try season.simulateNextDay()

        let player = try XCTUnwrap(season.players.first { $0.id == asset.assetID })
        XCTAssertEqual(season.day, season.leagueCalendar.freeAgencyDay)
        XCTAssertEqual(player.teamID, season.userTeamID)
        XCTAssertEqual(player.pendingContract, pending)
        XCTAssertFalse(season.freeAgents.contains { $0.id == asset.assetID })
    }

    func testAIRenewalAndNegotiationSaveLoadAreDeterministic() throws {
        var first = try Season(roster: .bundled(), seed: 23)
        var second = try Season(roster: .bundled(), seed: 23)
        try prepareAIExpiration(&first)
        try prepareAIExpiration(&second)

        first.prepareRenewals()
        second.prepareRenewals()
        XCTAssertTrue(first.renewalsProcessed)
        XCTAssertEqual(first.renewalNews, second.renewalNews)
        XCTAssertEqual(
            first.players.map { "\($0.id):\($0.pendingContract?.salary ?? -1):\($0.pendingContract?.years ?? -1)" },
            second.players.map { "\($0.id):\($0.pendingContract?.salary ?? -1):\($0.pendingContract?.years ?? -1)" }
        )
        XCTAssertEqual(
            first.coaches.map { "\($0.id):\($0.pendingContract?.salary ?? -1):\($0.pendingContract?.years ?? -1)" },
            second.coaches.map { "\($0.id):\($0.pendingContract?.salary ?? -1):\($0.pendingContract?.years ?? -1)" }
        )

        var userSeason = try preparedUserRenewalSeason()
        let userAsset = RenewalAsset(kind: .player, assetID: 3)
        XCTAssertEqual(userSeason.submitRenewal(userAsset, years: 1, step: -20).result, .countered)
        let decoded = try JSONDecoder().decode(Season.self, from: JSONEncoder().encode(userSeason))
        XCTAssertEqual(decoded.renewalNegotiations, userSeason.renewalNegotiations)
        XCTAssertEqual(
            decoded.players.first { $0.id == userAsset.assetID }?.pendingContract,
            userSeason.players.first { $0.id == userAsset.assetID }?.pendingContract
        )
    }

    func testNaturalAIRenewalsMeetMinimumCommittedRoster() throws {
        var season = try Season(roster: .bundled(), seed: 38)
        season = try settingDay(season, day: season.leagueCalendar.renewalsDay)
        season.prepareRenewals()

        for team in season.teams where team.id != season.userTeamID {
            let retainedCount = season.roster(team.id).filter {
                $0.contractYears > 1 || $0.pendingContract != nil
            }.count
            XCTAssertGreaterThanOrEqual(
                retainedCount,
                SalaryRules.rosterMin,
                "AI team \(team.id) has only \(retainedCount) committed players"
            )
        }
    }

    func testAIRenewalFloorUsesScaledMinimumWhenStepZeroExceedsCeiling() throws {
        var season = try Season(roster: .bundled(), seed: 39)
        let teamID = try XCTUnwrap(season.teams.first { $0.id != season.userTeamID }?.id)
        let teamIndices = season.players.indices.filter { season.players[$0].teamID == teamID }
        XCTAssertGreaterThanOrEqual(teamIndices.count, 2)
        let expiringIndex = try XCTUnwrap(teamIndices.first {
            PlayerRatings.overall(position: season.players[$0].position, skills: season.players[$0].skills) < 83
        })
        let committedIndex = try XCTUnwrap(teamIndices.first { $0 != expiringIndex })
        let expiringID = season.players[expiringIndex].id
        let committedSalary = season.renewalCeiling + 1_000_000

        for index in teamIndices where index != expiringIndex && index != committedIndex {
            season.players[index].teamID = 0
        }
        season.players[expiringIndex].contractYears = 1
        season.players[expiringIndex].pendingContract = nil
        season.players[committedIndex].contractYears = 2
        season.players[committedIndex].salary = committedSalary
        season.players[committedIndex].pendingContract = nil

        season = try settingDay(season, day: season.leagueCalendar.renewalsDay)
        season.prepareRenewals()

        let player = try XCTUnwrap(season.players.first { $0.id == expiringID })
        XCTAssertEqual(
            player.pendingContract?.salary,
            SalaryRules.scaled(SalaryRules.minSalary, index: season.salaryIndex)
        )
        XCTAssertGreaterThan(season.renewalCommittedPayroll(teamID: teamID), season.renewalCeiling)
    }

    func testNaturalAIRenewalPendingContractsAreDeterministicForSameSeed() throws {
        var first = try Season(roster: .bundled(), seed: 40)
        var second = try Season(roster: .bundled(), seed: 40)
        first = try settingDay(first, day: first.leagueCalendar.renewalsDay)
        second = try settingDay(second, day: second.leagueCalendar.renewalsDay)

        first.prepareRenewals()
        second.prepareRenewals()

        XCTAssertEqual(first.renewalNews, second.renewalNews)
        XCTAssertEqual(
            first.players.map { "\($0.id):\($0.pendingContract?.salary ?? -1):\($0.pendingContract?.years ?? -1)" },
            second.players.map { "\($0.id):\($0.pendingContract?.salary ?? -1):\($0.pendingContract?.years ?? -1)" }
        )
        XCTAssertEqual(
            first.coaches.map { "\($0.id):\($0.pendingContract?.salary ?? -1):\($0.pendingContract?.years ?? -1)" },
            second.coaches.map { "\($0.id):\($0.pendingContract?.salary ?? -1):\($0.pendingContract?.years ?? -1)" }
        )
    }

    func testPendingContractsApplyAtRolloverAndUnrenewedAssetsEnterPools() throws {
        var season = try Season(roster: .bundled(), seed: 3)
        let playerID = 3
        let playerIndex = try XCTUnwrap(season.players.firstIndex { $0.id == playerID })
        season.players[playerIndex].pendingContract = PendingContract(salary: 18_250_000, years: 4)
        season.players[playerIndex].contractYears = 1
        season.players[playerIndex].salary = 4_000_000
        let coachIndex = try XCTUnwrap(season.coaches.firstIndex { $0.teamID == season.userTeamID })
        let coachID = season.coaches[coachIndex].id
        season.coaches[coachIndex].pendingContract = PendingContract(salary: 5_500_000, years: 3)
        season.coaches[coachIndex].contractYears = 1
        season = try settingDay(season, day: season.yearLastDay + 1)
        var league = League(season: season)
        try league.startNextSeason()
        XCTAssertEqual(league.season.players.first { $0.id == playerID }?.salary, 18_250_000)
        XCTAssertEqual(league.season.players.first { $0.id == playerID }?.contractYears, 4)
        XCTAssertNil(league.season.players.first { $0.id == playerID }?.pendingContract)
        XCTAssertEqual(league.season.coaches.first { $0.id == coachID }?.salary, 5_500_000)
        XCTAssertEqual(league.season.coaches.first { $0.id == coachID }?.contractYears, 3)
        XCTAssertNil(league.season.coaches.first { $0.id == coachID }?.pendingContract)

        var releaseSeason = try Season(roster: .bundled(), seed: 4)
        let releasedPlayerID = 3
        let releasedPlayerIndex = try XCTUnwrap(releaseSeason.players.firstIndex { $0.id == releasedPlayerID })
        releaseSeason.players[releasedPlayerIndex].contractYears = 0
        releaseSeason.players[releasedPlayerIndex].salary = 10_000_000
        let releasedCoachIndex = try XCTUnwrap(releaseSeason.coaches.firstIndex { $0.teamID == releaseSeason.userTeamID })
        let releasedCoachID = releaseSeason.coaches[releasedCoachIndex].id
        releaseSeason.coaches[releasedCoachIndex].contractYears = 0
        releaseSeason = try settingDay(releaseSeason, day: releaseSeason.leagueCalendar.freeAgencyDay)
        releaseSeason.finishRenewalsIfNeeded()
        XCTAssertEqual(releaseSeason.players.first { $0.id == releasedPlayerID }?.teamID, 0)
        XCTAssertEqual(releaseSeason.players.first { $0.id == releasedPlayerID }?.salary, 0)
        XCTAssertTrue(releaseSeason.freeAgents.contains { $0.id == releasedPlayerID })
        XCTAssertFalse(releaseSeason.rotation(releaseSeason.userTeamID).contains { $0.playerID == releasedPlayerID })
        XCTAssertEqual(releaseSeason.coaches.first { $0.id == releasedCoachID }?.teamID, 0)
    }

    func testOldSaveWithoutRenewalFieldsAndPendingContractsDecodes() throws {
        let season = try Season(roster: .bundled(), seed: 7)
        let encoded = try JSONEncoder().encode(season)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        for key in ["renewalNegotiations", "renewalNews", "renewalsProcessed", "renewalsFinished"] {
            object.removeValue(forKey: key)
        }
        object["players"] = (object["players"] as? [[String: Any]])?.map { player in
            var player = player
            player.removeValue(forKey: "pendingContract")
            return player
        }
        object["coaches"] = (object["coaches"] as? [[String: Any]])?.map { coach in
            var coach = coach
            coach.removeValue(forKey: "pendingContract")
            return coach
        }
        let oldSave = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(Season.self, from: oldSave)
        XCTAssertTrue(decoded.renewalNegotiations.isEmpty)
        XCTAssertNil(decoded.renewalNews)
        XCTAssertFalse(decoded.renewalsProcessed)
        XCTAssertFalse(decoded.renewalsFinished)
        XCTAssertTrue(decoded.players.allSatisfy { $0.pendingContract == nil })
        XCTAssertTrue(decoded.coaches.allSatisfy { $0.pendingContract == nil })
    }

    private func preparedUserRenewalSeason(seed: UInt64 = 7) throws -> Season {
        var season = try Season(roster: .bundled(), seed: seed)
        guard season.players.contains(where: { $0.id == 3 }) else {
            throw GameError.rosterUnavailable
        }
        for index in season.players.indices where season.players[index].teamID == season.userTeamID {
            season.players[index].salary = 0
            season.players[index].contractYears = season.players[index].id == 3 ? 0 : 2
        }
        if let coachIndex = season.coaches.firstIndex(where: { $0.teamID == season.userTeamID }) {
            season.coaches[coachIndex].salary = 0
            season.coaches[coachIndex].contractYears = 2
        }
        season = try settingDay(season, day: season.leagueCalendar.renewalsDay)
        season.prepareRenewals()
        return season
    }

    private func prepareAIExpiration(_ season: inout Season) throws {
        let aiTeamID = season.teams.first { $0.id != season.userTeamID }?.id ?? 2
        if let playerIndex = season.players.firstIndex(where: { $0.teamID == aiTeamID }) {
            season.players[playerIndex].contractYears = 1
        }
        if let coachIndex = season.coaches.firstIndex(where: { $0.teamID == aiTeamID }) {
            season.coaches[coachIndex].contractYears = 1
        }
        for index in season.players.indices where season.players[index].teamID == aiTeamID {
            season.players[index].salary = 0
        }
        if let coachIndex = season.coaches.firstIndex(where: { $0.teamID == aiTeamID }) {
            season.coaches[coachIndex].salary = 0
        }
        season = try settingDay(season, day: season.leagueCalendar.renewalsDay)
    }

    private func settingDay(_ season: Season, day: Int) throws -> Season {
        let encoded = try JSONEncoder().encode(season)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object["day"] = day
        return try JSONDecoder().decode(Season.self, from: JSONSerialization.data(withJSONObject: object))
    }
}
