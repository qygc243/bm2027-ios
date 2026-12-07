import Foundation
import XCTest
@testable import BMCore

final class OffseasonMarketTests: XCTestCase {
    func testAskingPriceDecayAndMaximumContractYears() throws {
        let seed: UInt64 = 2027
        let opening = try Season(roster: .bundled(), seed: seed)
        let freeAgencyDay = opening.leagueCalendar.freeAgencyDay

        XCTAssertEqual(FreeAgencyRules.askingMultiplier(in: try season(onDay: freeAgencyDay, seed: seed)), 1.0)
        XCTAssertEqual(
            FreeAgencyRules.askingMultiplier(in: try season(onDay: freeAgencyDay + 3, seed: seed)),
            0.75,
            accuracy: 0.000_001
        )
        XCTAssertEqual(FreeAgencyRules.askingMultiplier(in: try season(onDay: freeAgencyDay + 6, seed: seed)), 0.5)
        XCTAssertEqual(FreeAgencyRules.askingMultiplier(in: opening), 0.5)

        var market = try season(onDay: freeAgencyDay, seed: seed)
        let player = try XCTUnwrap(market.players.first { $0.rating >= 80 })
        let playerIndex = try XCTUnwrap(market.players.firstIndex { $0.id == player.id })
        market.players[playerIndex].teamID = 0
        market.players[playerIndex].salary = 0
        market.players[playerIndex].contractYears = 0
        let base = RenewalRules.scaledSalaryBase(for: player, salaryIndex: market.salaryIndex)
        for (ratio, expectedYears) in [(0.95, 5), (0.8, 3), (0.65, 2), (0.5, 1)] {
            let salary = Int(ceil(Double(base) * ratio))
            XCTAssertEqual(
                FreeAgencyRules.maximumYears(for: player, salary: salary, in: market),
                expectedYears
            )
        }
        var belowEighty = player
        belowEighty.rating = 79
        XCTAssertEqual(FreeAgencyRules.maximumYears(for: belowEighty, salary: 1, in: market), 5)

        let asset = RenewalAsset(kind: .player, assetID: player.id)
        let lowSalary = try XCTUnwrap(FreeAgencyRules.salary(for: asset, step: -20, in: market))
        let maximumYears = FreeAgencyRules.maximumYears(for: player, salary: lowSalary, in: market)
        let overLimit = FreeAgencyOffer(
            asset: asset,
            teamID: market.userTeamID,
            years: maximumYears + 1,
            step: -20,
            salary: lowSalary,
            probability: 100
        )
        XCTAssertEqual(FreeAgencyRules.probability(for: overLimit, in: market), 0)
        XCTAssertEqual(
            market.submitFreeAgencyBid(asset, years: maximumYears + 1, step: -20),
            .unavailable
        )

        var negotiationSeason = try season(onDay: freeAgencyDay + 1, seed: seed)
        let negotiationPlayer = try XCTUnwrap(negotiationSeason.players.first { $0.rating >= 80 })
        let negotiationIndex = try XCTUnwrap(
            negotiationSeason.players.firstIndex { $0.id == negotiationPlayer.id }
        )
        negotiationSeason.players[negotiationIndex].teamID = 0
        negotiationSeason.players[negotiationIndex].salary = 0
        negotiationSeason.players[negotiationIndex].contractYears = 0
        let negotiationAsset = RenewalAsset(kind: .player, assetID: negotiationPlayer.id)
        XCTAssertEqual(
            negotiationSeason.submitFreeAgencyOffer(negotiationAsset, years: 5, step: -20).result,
            .unavailable
        )
    }

    func testBirdRenewalMayExceedRenewalCeilingButNotHardCap() throws {
        var season = try season(onDay: Season(roster: .bundled(), seed: 101).leagueCalendar.freeAgencyDay, seed: 101)
        let teamID = season.userTeamID
        for index in season.players.indices where season.players[index].teamID == teamID {
            season.players[index].salary = 0
            season.players[index].pendingContract = nil
        }
        for index in season.coaches.indices where season.coaches[index].teamID == teamID {
            season.coaches[index].salary = 0
            season.coaches[index].pendingContract = nil
        }
        season.nextSeasonSalaryPenalties[teamID] = 0

        let bird = try XCTUnwrap(season.roster(teamID).first {
            PlayerRatings.overall(position: $0.position, skills: $0.skills) >= 83
        })
        let birdIndex = try XCTUnwrap(season.players.firstIndex { $0.id == bird.id })
        season.players[birdIndex].contractYears = 1
        let asset = RenewalAsset(kind: .player, assetID: bird.id)
        let committed = season.renewalCommittedPayroll(teamID: teamID, replacing: asset)
        let aboveRenewalCeiling = season.renewalCeiling - committed + 10_000
        XCTAssertGreaterThan(committed + aboveRenewalCeiling, season.renewalCeiling)
        XCTAssertLessThanOrEqual(committed + aboveRenewalCeiling, season.hardCap)
        XCTAssertTrue(season.hasBirdRights(asset))
        XCTAssertTrue(season.renewalOfferWithinCeiling(asset, salary: aboveRenewalCeiling))

        let aboveHardCap = season.hardCap - committed + 1_000
        XCTAssertFalse(season.renewalOfferWithinCeiling(asset, salary: aboveHardCap))

        let freeAgent = try XCTUnwrap(season.freeAgents.first)
        let minimumAsset = RenewalAsset(kind: .player, assetID: freeAgent.id)
        let minimumSalary = SalaryRules.scaled(SalaryRules.minSalary, index: season.salaryIndex)
        season.nextSeasonSalaryPenalties[teamID] = season.hardCap
        XCTAssertEqual(
            season.freeAgencySigningDecision(
                for: minimumAsset,
                salary: minimumSalary,
                years: 1,
                teamID: teamID
            ),
            .rejected
        )
        for player in season.roster(teamID).prefix(4) {
            season.players[season.players.firstIndex { $0.id == player.id }!].teamID = 0
        }
        XCTAssertLessThan(season.roster(teamID).count, SalaryRules.rosterMin)
        XCTAssertEqual(
            season.freeAgencySigningDecision(
                for: minimumAsset,
                salary: minimumSalary,
                years: 1,
                teamID: teamID
            ),
            .minimumException
        )
    }

    func testTradeCannotIncreasePayrollAboveHardCap() throws {
        var season = try Season(roster: .bundled(), seed: 151)
        let userTeamID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userTeamID }?.id)
        for index in season.players.indices where
            season.players[index].teamID == userTeamID || season.players[index].teamID == partnerID {
            season.players[index].salary = 0
        }
        for index in season.coaches.indices where
            season.coaches[index].teamID == userTeamID || season.coaches[index].teamID == partnerID {
            season.coaches[index].salary = 0
        }
        season.salaryPenalties[userTeamID] = 0
        season.salaryPenalties[partnerID] = 0

        let outgoing = try XCTUnwrap(season.roster(userTeamID).first)
        let remaining = try XCTUnwrap(season.roster(userTeamID).first { $0.id != outgoing.id })
        let incoming = try XCTUnwrap(season.roster(partnerID).first)
        let outgoingSalary = 10_000_000
        let incomingSalary = 10_500_000
        let userPayrollBefore = season.hardCap - 250_000
        season.players[season.players.firstIndex { $0.id == outgoing.id }!].salary = outgoingSalary
        season.players[season.players.firstIndex { $0.id == remaining.id }!].salary =
            userPayrollBefore - outgoingSalary
        season.players[season.players.firstIndex { $0.id == incoming.id }!].salary = incomingSalary

        let offer = TradeOffer(
            partnerID: partnerID,
            outgoingIDs: [outgoing.id],
            incomingIDs: [incoming.id]
        )
        let evaluation = try season.evaluate(offer)
        XCTAssertFalse(evaluation.salaryMatches)
        XCTAssertTrue(evaluation.problem?.contains("硬工资帽") == true)
        XCTAssertThrowsError(try season.submit(offer))
    }

    func testMLEIsAppliedOnceForAIAndUserAndLimitedToThreeYears() throws {
        let initial = try Season(roster: .bundled(), seed: 202)
        let freeAgencyDay = initial.leagueCalendar.freeAgencyDay
        var aiSeason = try season(onDay: freeAgencyDay, seed: 202)
        aiSeason.prepareFreeAgency()
        let minException = SalaryRules.scaled(
            SalaryRules.minContractExceptionLimit,
            index: aiSeason.salaryIndex
        )
        let mleAmount = aiSeason.midLevelExceptionAmount
        XCTAssertEqual(mleAmount % 1_000, 0)
        let aiTargetPlayer = try XCTUnwrap(aiSeason.freeAgents.first {
            PlayerRatings.overall(position: $0.position, skills: $0.skills) >= 83
        })
        let aiSecondTargetPlayer = try XCTUnwrap(aiSeason.freeAgents.first {
            $0.id != aiTargetPlayer.id
                && PlayerRatings.overall(position: $0.position, skills: $0.skills) >= 83
        })
        let aiTarget = (player: aiTargetPlayer, salary: mleAmount)
        let aiSecondTarget = (player: aiSecondTargetPlayer, salary: mleAmount)
        try prepareAISquadsForIsolatedMarket(
            &aiSeason,
            preserving: [aiTarget.player.id, aiSecondTarget.player.id]
        )
        let aiTeamID = try XCTUnwrap(aiSeason.teams.first { $0.id != aiSeason.userTeamID }?.id)
        while aiSeason.roster(aiTeamID).count > SalaryRules.rosterMax - 1 {
            let player = try XCTUnwrap(aiSeason.roster(aiTeamID).last)
            aiSeason.players[aiSeason.players.firstIndex { $0.id == player.id }!].teamID = 0
        }
        prepareUpgradeReleaseCandidate(&aiSeason, teamID: aiTeamID)
        clearPayroll(&aiSeason, teamID: aiTeamID, nextSeasonPenalty: aiSeason.salaryCap + 1_000)
        let aiAsset = RenewalAsset(kind: .player, assetID: aiTarget.player.id)
        XCTAssertEqual(
            aiSeason.freeAgencySigningDecision(
                for: aiAsset,
                salary: aiTarget.salary,
                years: 1,
                teamID: aiTeamID
            ),
            .midLevelException
        )
        let secondAI = try XCTUnwrap(aiSeason.teams.first {
            $0.id != aiSeason.userTeamID && $0.id != aiTeamID
        }?.id)
        while aiSeason.roster(secondAI).count > SalaryRules.rosterMax - 1 {
            let player = try XCTUnwrap(aiSeason.roster(secondAI).last)
            aiSeason.players[aiSeason.players.firstIndex { $0.id == player.id }!].teamID = 0
        }
        clearPayroll(&aiSeason, teamID: secondAI, nextSeasonPenalty: aiSeason.salaryCap + 1_000)
        XCTAssertEqual(
            aiSeason.freeAgencySigningDecision(
                for: RenewalAsset(kind: .player, assetID: aiSecondTarget.player.id),
                salary: aiSecondTarget.salary,
                years: 4,
                teamID: secondAI
            ),
            .rejected
        )

        aiSeason.freeAgencyMarket = FreeAgencyMarket(offers: [
            FreeAgencyOffer(
                asset: aiAsset,
                teamID: aiTeamID,
                years: 1,
                step: 0,
                salary: aiTarget.salary,
                probability: 100
            )
        ])
        XCTAssertFalse(aiSeason.midLevelExceptionUsedTeamIDs.contains(aiTeamID))
        let aiReport = aiSeason.resolveFreeAgency()
        XCTAssertTrue(aiReport.signings.contains { $0.asset == aiAsset && $0.teamID == aiTeamID })
        XCTAssertTrue(aiSeason.midLevelExceptionUsedTeamIDs.contains(aiTeamID))
        XCTAssertEqual(
            aiSeason.freeAgencySigningDecision(
                for: RenewalAsset(kind: .player, assetID: aiSecondTarget.player.id),
                salary: aiSecondTarget.salary,
                years: 1,
                teamID: aiTeamID
            ),
            .rejected
        )
        XCTAssertGreaterThan(aiTarget.salary, minException)
        XCTAssertLessThanOrEqual(aiTarget.salary, mleAmount)

        var userSeason = try season(onDay: freeAgencyDay, seed: 303)
        userSeason.prepareFreeAgency()
        let userTarget = try XCTUnwrap(mlePlayer(in: userSeason, excluding: []))
        let userSecondTarget = try XCTUnwrap(mlePlayer(in: userSeason, excluding: [userTarget.player.id]))
        try prepareAISquadsForIsolatedMarket(
            &userSeason,
            preserving: [userTarget.player.id, userSecondTarget.player.id]
        )
        let userTeamID = userSeason.userTeamID
        while userSeason.roster(userTeamID).count >= SalaryRules.rosterMax {
            let player = try XCTUnwrap(userSeason.roster(userTeamID).last)
            userSeason.players[userSeason.players.firstIndex { $0.id == player.id }!].teamID = 0
        }
        clearPayroll(&userSeason, teamID: userTeamID, nextSeasonPenalty: userSeason.salaryCap + 1_000)
        let userAsset = RenewalAsset(kind: .player, assetID: userTarget.player.id)
        userSeason.freeAgencyMarket = FreeAgencyMarket()
        guard case .accepted = userSeason.submitFreeAgencyBid(userAsset, years: 1, step: 0) else {
            return XCTFail("The user team should be able to use the MLE once.")
        }
        XCTAssertFalse(userSeason.midLevelExceptionUsedTeamIDs.contains(userTeamID))
        let userReport = userSeason.resolveFreeAgency()
        XCTAssertTrue(userReport.signings.contains { $0.asset == userAsset && $0.teamID == userTeamID })
        XCTAssertTrue(userSeason.midLevelExceptionUsedTeamIDs.contains(userTeamID))
        XCTAssertEqual(
            userSeason.freeAgencySigningDecision(
                for: RenewalAsset(kind: .player, assetID: userSecondTarget.player.id),
                salary: userSecondTarget.salary,
                years: 1,
                teamID: userTeamID
            ),
            .rejected
        )
    }

    func testAIMidLevelExceptionRequiresOverall83ButUserCanUseItForAnyPlayer() throws {
        let initial = try Season(roster: .bundled(), seed: 313)
        var season = try season(onDay: initial.leagueCalendar.freeAgencyDay, seed: 313)
        let freeAgents = Array(season.freeAgents.prefix(2))
        XCTAssertEqual(freeAgents.count, 2)
        let belowID = freeAgents[0].id
        let atThresholdID = freeAgents[1].id
        setOverall(
            &season.players[try XCTUnwrap(season.players.firstIndex { $0.id == belowID })],
            to: 82
        )
        setOverall(
            &season.players[try XCTUnwrap(season.players.firstIndex { $0.id == atThresholdID })],
            to: 83
        )
        let belowPlayer = try XCTUnwrap(season.players.first { $0.id == belowID })
        let thresholdPlayer = try XCTUnwrap(season.players.first { $0.id == atThresholdID })
        XCTAssertEqual(
            PlayerRatings.overall(position: belowPlayer.position, skills: belowPlayer.skills),
            82
        )
        XCTAssertEqual(
            PlayerRatings.overall(position: thresholdPlayer.position, skills: thresholdPlayer.skills),
            83
        )

        let teamID = try XCTUnwrap(season.teams.first { $0.id != season.userTeamID }?.id)
        while season.roster(teamID).count >= SalaryRules.rosterMax {
            let player = try XCTUnwrap(season.roster(teamID).last)
            season.players[season.players.firstIndex { $0.id == player.id }!].teamID = 0
        }
        clearPayroll(&season, teamID: teamID, nextSeasonPenalty: season.salaryCap + 1_000)
        let salary = season.midLevelExceptionAmount
        let belowAsset = RenewalAsset(kind: .player, assetID: belowID)
        let thresholdAsset = RenewalAsset(kind: .player, assetID: atThresholdID)
        XCTAssertEqual(
            season.freeAgencySigningDecision(
                for: belowAsset,
                salary: salary,
                years: 1,
                teamID: teamID
            ),
            .rejected
        )
        XCTAssertEqual(
            season.freeAgencySigningDecision(
                for: thresholdAsset,
                salary: salary,
                years: 1,
                teamID: teamID
            ),
            .midLevelException
        )

        let userTeamID = season.userTeamID
        while season.roster(userTeamID).count >= SalaryRules.rosterMax {
            let player = try XCTUnwrap(season.roster(userTeamID).last)
            season.players[season.players.firstIndex { $0.id == player.id }!].teamID = 0
        }
        clearPayroll(&season, teamID: userTeamID, nextSeasonPenalty: season.salaryCap + 1_000)
        XCTAssertEqual(
            season.freeAgencySigningDecision(
                for: belowAsset,
                salary: salary,
                years: 1,
                teamID: userTeamID
            ),
            .midLevelException
        )
    }

    func testAIUpgradeReleasesOnlyAfterSigningAndProtectsMarketSignings() throws {
        let initial = try Season(roster: .bundled(), seed: 404)
        var season = try season(onDay: initial.leagueCalendar.freeAgencyDay, seed: 404)
        season.prepareFreeAgency()
        let teamID = try XCTUnwrap(season.teams.first { $0.id != season.userTeamID }?.id)
        let incoming = Array(season.freeAgents.sorted {
            PlayerRatings.overall(position: $0.position, skills: $0.skills)
                > PlayerRatings.overall(position: $1.position, skills: $1.skills)
        }.prefix(2))
        XCTAssertEqual(incoming.count, 2)
        let incomingIDs = Set(incoming.map(\.id))

        while season.roster(teamID).count > 16 {
            let player = try XCTUnwrap(season.roster(teamID).last)
            season.players[season.players.firstIndex { $0.id == player.id }!].teamID = 0
        }
        while season.roster(teamID).count < 16 {
            let player = try XCTUnwrap(season.freeAgents.first { !incomingIDs.contains($0.id) })
            let index = try XCTUnwrap(season.players.firstIndex { $0.id == player.id })
            season.players[index].teamID = teamID
            season.players[index].salary = 0
            season.players[index].contractYears = 2
            season.players[index].pendingContract = nil
            season.players[index].draft = 0
        }

        let minimumSalary = SalaryRules.scaled(SalaryRules.minSalary, index: season.salaryIndex)
        let releaseCandidates = Array(
            season.roster(teamID)
                .filter { !incomingIDs.contains($0.id) }
                .sorted { $0.id < $1.id }
                .prefix(1)
        )
        XCTAssertEqual(releaseCandidates.count, 1)
        for (offset, candidate) in releaseCandidates.enumerated() {
            let index = try XCTUnwrap(season.players.firstIndex { $0.id == candidate.id })
            setSkills(&season.players[index], to: 20)
            season.players[index].draft = 0
            season.players[index].salary = minimumSalary + offset * 1_000
            season.players[index].contractYears = 2
            season.players[index].pendingContract = nil
        }
        for player in season.roster(teamID) where !releaseCandidates.contains(where: { $0.id == player.id }) {
            let index = try XCTUnwrap(season.players.firstIndex { $0.id == player.id })
            setSkills(&season.players[index], to: 100)
            season.players[index].salary = 5_000_000
            season.players[index].contractYears = 2
            season.players[index].pendingContract = nil
        }
        for player in season.freeAgents where !incomingIDs.contains(player.id) {
            let index = try XCTUnwrap(season.players.firstIndex { $0.id == player.id })
            setSkills(&season.players[index], to: 20)
        }
        for (offset, player) in incoming.enumerated() {
            let index = try XCTUnwrap(season.players.firstIndex { $0.id == player.id })
            setSkills(&season.players[index], to: offset == 0 ? 50 : 100)
        }

        season.nextSeasonSalaryPenalties[teamID] = 0
        let expectedPenalty = minimumSalary
        let firstAsset = RenewalAsset(kind: .player, assetID: incoming[0].id)
        let secondAsset = RenewalAsset(kind: .player, assetID: incoming[1].id)
        season.freeAgencyMarket = FreeAgencyMarket(offers: [
            FreeAgencyOffer(
                asset: firstAsset,
                teamID: teamID,
                years: 1,
                step: 0,
                salary: minimumSalary,
                probability: 100
            ),
            FreeAgencyOffer(
                asset: secondAsset,
                teamID: teamID,
                years: 1,
                step: 0,
                salary: minimumSalary,
                probability: 90
            )
        ])
        XCTAssertTrue(releaseCandidates.allSatisfy { candidate in
            season.players.first { $0.id == candidate.id }?.teamID == teamID
        })
        XCTAssertEqual(season.roster(teamID).count, 16)

        let report = season.resolveFreeAgency()
        XCTAssertTrue(report.signings.contains { $0.asset == firstAsset && $0.teamID == teamID })
        XCTAssertFalse(report.signings.contains { $0.asset == secondAsset && $0.teamID == teamID })
        XCTAssertEqual(season.players.first { $0.id == incoming[0].id }?.teamID, teamID)
        XCTAssertNotEqual(season.players.first { $0.id == incoming[1].id }?.teamID, teamID)
        XCTAssertFalse(report.releasedPlayers.contains(incoming[0].id))
        XCTAssertTrue(releaseCandidates.allSatisfy { candidate in
            report.releasedPlayers.contains(candidate.id)
                && season.players.first { $0.id == candidate.id }?.teamID != teamID
        })
        XCTAssertEqual(season.roster(teamID).count, 16)
        XCTAssertEqual(
            season.nextSeasonSalaryPenalties[teamID],
            expectedPenalty
        )
    }

    func testJulySevenGuaranteeSignsAnEligibleHighRatedFreeAgent() throws {
        let initial = try Season(roster: .bundled(), seed: 505)
        var season = try season(onDay: initial.leagueCalendar.freeAgencyLastDay, seed: 505)
        season.prepareFreeAgency()
        let target = try XCTUnwrap(season.freeAgents.first {
            PlayerRatings.overall(position: $0.position, skills: $0.skills) >= 83
        })
        for player in season.freeAgents where player.id != target.id {
            let index = try XCTUnwrap(season.players.firstIndex { $0.id == player.id })
            setSkills(&season.players[index], to: 20)
        }

        for team in season.teams where team.id != season.userTeamID {
            while season.roster(team.id).count > SalaryRules.rosterMax {
                let player = try XCTUnwrap(season.roster(team.id).last)
                season.players[season.players.firstIndex { $0.id == player.id }!].teamID = 0
            }
            while season.roster(team.id).count < SalaryRules.rosterMax {
                let player = try XCTUnwrap(season.freeAgents.first { $0.id != target.id })
                let index = try XCTUnwrap(season.players.firstIndex { $0.id == player.id })
                season.players[index].teamID = team.id
                season.players[index].draft = 0
                season.players[index].contractYears = 2
            }
            for player in season.roster(team.id) {
                let index = try XCTUnwrap(season.players.firstIndex { $0.id == player.id })
                setSkills(&season.players[index], to: 100)
                season.players[index].draft = 0
                season.players[index].salary = 0
                season.players[index].contractYears = 2
                season.players[index].pendingContract = nil
            }
            clearPayroll(&season, teamID: team.id, nextSeasonPenalty: season.salaryCap + 1_000)
        }
        for player in season.freeAgents where player.id != target.id {
            let index = try XCTUnwrap(season.players.firstIndex { $0.id == player.id })
            setSkills(&season.players[index], to: 20)
        }
        season.freeAgencyReport = FreeAgencyReport(
            userBidResults: [],
            signings: [],
            passes: 1,
            fallbackGenerated: 0
        )

        season.processDailyFreeAgencyMarket()

        let signed = try XCTUnwrap(season.players.first { $0.id == target.id })
        XCTAssertNotEqual(signed.teamID, 0)
        XCTAssertTrue(season.freeAgencyReport?.signings.contains {
            $0.asset.assetID == target.id && $0.teamID == signed.teamID
        } == true)
        XCTAssertTrue(season.freeAgencyNews.contains { $0.text.contains("保障签约") })
        let guaranteeNews = try XCTUnwrap(season.freeAgencyNews.first { $0.text.contains("保障签约") })
        XCTAssertEqual(guaranteeNews.day, season.day)
        XCTAssertTrue(season.midLevelExceptionUsedTeamIDs.contains(signed.teamID))
    }

    func testFreeAgencyNewsUsesEventDayAndCollapsesLowPriorityActivity() throws {
        let initial = try Season(roster: .bundled(), seed: 616)
        var season = try season(onDay: initial.leagueCalendar.freeAgencyDay + 3, seed: 616)
        let firstAIName = try XCTUnwrap(season.teams.first { $0.id != season.userTeamID }?.name)
        let userName = try XCTUnwrap(season.team(season.userTeamID)?.name)
        let firstDay = season.leagueCalendar.freeAgencyDay
        let secondDay = firstDay + 1
        let thirdDay = firstDay + 2
        let fourthDay = firstDay + 3
        season.freeAgencyNews = [
            FreeAgencyNewsEntry(day: firstDay, text: "\(firstAIName)签下 普通球员（70）· 500 万 × 1 年"),
            FreeAgencyNewsEntry(day: firstDay, text: "\(firstAIName)裁掉 普通球员（69）"),
            FreeAgencyNewsEntry(day: firstDay, text: "\(firstAIName)签下 中产球员（72）· 1400 万 × 1 年 · 中产例外"),
            FreeAgencyNewsEntry(day: secondDay, text: "\(userName)签下 自家球员（60）· 300 万 × 1 年"),
            FreeAgencyNewsEntry(day: secondDay, text: "\(firstAIName)签下 高评分球员（78）· 700 万 × 1 年"),
            FreeAgencyNewsEntry(day: secondDay, text: "\(firstAIName)裁掉 高评分球员（76）"),
            FreeAgencyNewsEntry(day: thirdDay, text: "\(firstAIName)裁掉 普通球员（69）"),
            FreeAgencyNewsEntry(day: fourthDay, text: "\(firstAIName)签下 普通球员（70）· 500 万 × 1 年")
        ]

        let news = season.userNews().filter {
            $0.id.hasPrefix("free-agency-news-") || $0.id.hasPrefix("free-agency-summary-")
        }
        func text(for item: NewsItem) -> String? {
            guard case .story(let text) = item.kind else { return nil }
            return text
        }
        let summaries = news.filter { $0.id.hasPrefix("free-agency-summary-") }
        XCTAssertEqual(summaries.count, 3)
        XCTAssertTrue(summaries.contains {
            $0.date == season.leagueCalendar.date(of: firstDay)
                && text(for: $0) == "其他球队完成 1 笔底薪签约、裁掉 1 人"
        })
        XCTAssertTrue(summaries.contains {
            $0.date == season.leagueCalendar.date(of: thirdDay)
                && text(for: $0) == "其他球队裁掉 1 人"
        })
        XCTAssertTrue(summaries.contains {
            $0.date == season.leagueCalendar.date(of: fourthDay)
                && text(for: $0) == "其他球队完成 1 笔底薪签约"
        })
        XCTAssertFalse(summaries.contains { $0.date == season.leagueCalendar.date(of: secondDay) })
        XCTAssertTrue(news.contains {
            $0.date == season.leagueCalendar.date(of: firstDay)
                && text(for: $0)?.contains("中产球员") == true
        })
        XCTAssertTrue(news.contains {
            $0.date == season.leagueCalendar.date(of: secondDay)
                && text(for: $0)?.contains("自家球员") == true
        })
        XCTAssertTrue(news.contains {
            $0.date == season.leagueCalendar.date(of: secondDay)
                && text(for: $0)?.contains("高评分球员") == true
        })
    }

    func testJulyCalendarRolloverAndSkippedInjuryHealing() throws {
        let initial = try Season(roster: .bundled(), seed: 606)
        var previous = try season(
            onDay: initial.leagueCalendar.freeAgencyDay + 8,
            seed: 606
        )
        XCTAssertEqual(previous.yearLastDay, previous.leagueCalendar.offseasonEndDay)
        XCTAssertEqual(previous.phase, .complete)

        let skippedDays = previous.leagueCalendar.nextOpeningDay - previous.leagueCalendar.offseasonEndDay
        let playerID = try XCTUnwrap(previous.roster(previous.userTeamID).first?.id)
        let index = try XCTUnwrap(previous.players.firstIndex { $0.id == playerID })
        previous.players[index].injuryState = skippedDays + 5
        previous.midLevelExceptionUsedTeamIDs.insert(previous.userTeamID)
        previous.freeAgencyNews = [FreeAgencyNewsEntry(day: previous.day, text: "季末新闻")]

        let next = try Season(rollingOver: previous)
        XCTAssertEqual(next.players.first { $0.id == playerID }?.injuryState, 5)
        XCTAssertTrue(next.midLevelExceptionUsedTeamIDs.isEmpty)
        XCTAssertTrue(next.freeAgencyNews.isEmpty)

        var league = League(season: previous)
        try league.startNextSeason()
        XCTAssertEqual(league.season.leagueCalendar.startYear, previous.leagueCalendar.startYear + 1)
        XCTAssertEqual(league.season.day, league.season.leagueCalendar.openingDay)
    }

    func testLegacySaveDefaultsNewOffseasonFields() throws {
        let season = try Season(roster: .bundled(), seed: 707)
        let encoded = try JSONEncoder().encode(season)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "freeAgencyNews")
        object.removeValue(forKey: "midLevelExceptionUsedTeamIDs")

        let decoded = try JSONDecoder().decode(
            Season.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        XCTAssertTrue(decoded.freeAgencyNews.isEmpty)
        XCTAssertTrue(decoded.midLevelExceptionUsedTeamIDs.isEmpty)
    }

    private func season(onDay day: Int, seed: UInt64) throws -> Season {
        let original = try Season(roster: .bundled(), seed: seed)
        let encoded = try JSONEncoder().encode(original)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object["day"] = day
        return try JSONDecoder().decode(
            Season.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
    }

    private func prepareAISquadsForIsolatedMarket(
        _ season: inout Season,
        preserving playerIDs: Set<Int>
    ) throws {
        let draftMarker = season.leagueCalendar.startYear * 100 + 1
        for team in season.teams where team.id != season.userTeamID {
            while season.roster(team.id).count > SalaryRules.rosterMax {
                let player = try XCTUnwrap(season.roster(team.id).last)
                season.players[season.players.firstIndex { $0.id == player.id }!].teamID = 0
            }
            while season.roster(team.id).count < SalaryRules.rosterMax {
                let player = try XCTUnwrap(season.freeAgents.first { !playerIDs.contains($0.id) })
                season.players[season.players.firstIndex { $0.id == player.id }!].teamID = team.id
            }
            for player in season.roster(team.id) {
                let index = try XCTUnwrap(season.players.firstIndex { $0.id == player.id })
                season.players[index].draft = draftMarker
                season.players[index].salary = 0
                season.players[index].contractYears = 2
                season.players[index].pendingContract = nil
                setSkills(&season.players[index], to: 100)
            }
        }
        for player in season.freeAgents where !playerIDs.contains(player.id) {
            let index = try XCTUnwrap(season.players.firstIndex { $0.id == player.id })
            setSkills(&season.players[index], to: 20)
        }
    }

    private func clearPayroll(_ season: inout Season, teamID: Int, nextSeasonPenalty: Int) {
        for index in season.players.indices where season.players[index].teamID == teamID {
            season.players[index].salary = 0
            season.players[index].pendingContract = nil
        }
        for index in season.coaches.indices where season.coaches[index].teamID == teamID {
            season.coaches[index].salary = 0
            season.coaches[index].pendingContract = nil
        }
        season.nextSeasonSalaryPenalties[teamID] = nextSeasonPenalty
    }

    private func prepareUpgradeReleaseCandidate(_ season: inout Season, teamID: Int) {
        guard season.roster(teamID).count >= 16,
              let player = season.roster(teamID).first,
              let index = season.players.firstIndex(where: { $0.id == player.id }) else { return }
        season.players[index].draft = 0
        season.players[index].salary = 0
        season.players[index].contractYears = 2
        season.players[index].pendingContract = nil
    }

    private func mlePlayer(
        in season: Season,
        excluding excludedIDs: Set<Int>,
        minimumOverall: Int = 0
    ) -> (player: Player, salary: Int)? {
        let minimum = SalaryRules.scaled(
            SalaryRules.minContractExceptionLimit,
            index: season.salaryIndex
        )
        return season.freeAgents.sorted { $0.id < $1.id }.compactMap { player in
            guard !excludedIDs.contains(player.id),
                  PlayerRatings.overall(position: player.position, skills: player.skills) >= minimumOverall else {
                return nil
            }
            let asset = RenewalAsset(kind: .player, assetID: player.id)
            guard let salary = FreeAgencyRules.salary(for: asset, step: 0, in: season),
                  salary > minimum,
                  salary <= season.midLevelExceptionAmount else { return nil }
            return (player, salary)
        }.first
    }

    private func setSkills(_ player: inout Player, to value: Int) {
        player.passing = value
        player.rebounding = value
        player.perimeter = value
        player.interior = value
        player.midRange = value
        player.physique = value
        player.block = value
        player.steal = value
        player.insideTendency = value
        player.outsideTendency = value
        player.midRangeTendency = value
    }

    private func setOverall(_ player: inout Player, to desiredOverall: Int) {
        for baseValue in 1...100 {
            setSkills(&player, to: baseValue)
            for passing in 1...100 {
                player.passing = passing
                if PlayerRatings.overall(position: player.position, skills: player.skills) == desiredOverall {
                    return
                }
            }
        }
        XCTFail("Unable to construct an overall \(desiredOverall) player.")
    }
}
