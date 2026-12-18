import Foundation
import XCTest
@testable import BMCore

final class FreeAgencyTests: XCTestCase {
    func testMarketListingsMatchIndividualNegotiationRules() throws {
        let calendar = try Season(roster: .bundled()).leagueCalendar
        for day in [60, calendar.tradeDeadlineDay + 1, calendar.freeAgencyDay, calendar.freeAgencyDay + 1] {
            let season = try season(onDay: day, seed: 2027)
            let listings = season.freeAgentListings
            XCTAssertEqual(listings.map(\.id), season.freeAgents.map(\.id))
            for item in listings {
                let asset = RenewalAsset(kind: .player, assetID: item.id)
                XCTAssertEqual(item.asking, FreeAgencyRules.salary(for: asset, step: 0, in: season))
                XCTAssertEqual(item.eligibility, season.freeAgencyEligibility(for: asset))
            }
        }
    }

    func testDirectNegotiationsAcceptEverySliderStepButNotOutOfRange() throws {
        let calendar = try Season(roster: .bundled()).leagueCalendar
        for day in [60, calendar.freeAgencyDay + 1] {
            var season = try season(onDay: day, seed: 2027)
            let player = try XCTUnwrap(season.freeAgents.first { $0.rating < 70 })
            let asset = RenewalAsset(kind: .player, assetID: player.id)
            let negotiation = try XCTUnwrap(season.prepareFreeAgencyNegotiation(for: asset))
            for step in -20...20 {
                var copy = season
                let offer = copy.submitFreeAgencyOffer(asset, years: negotiation.askYears, step: step)
                XCTAssertTrue([.accepted, .countered].contains(offer.result), "day \(day) step \(step)")
                XCTAssertEqual(offer.negotiation?.attempts, 1)
            }
            for step in [-21, 21] {
                XCTAssertEqual(season.submitFreeAgencyOffer(asset, years: 1, step: step).result, .unavailable)
            }
        }
    }

    func testCompetitiveBidCanBeWithdrawnAndResubmitted() throws {
        var season = try seasonAtFreeAgencyDay(seed: 101)
        season.prepareFreeAgency()
        let player = try XCTUnwrap(season.freeAgents.first)
        let asset = RenewalAsset(kind: .player, assetID: player.id)

        XCTAssertEqual(season.submitFreeAgencyBid(asset, years: 2, step: 11), .unavailable)
        guard case .accepted = season.submitFreeAgencyBid(asset, years: 2, step: 0) else {
            return XCTFail("Expected a valid bid")
        }
        XCTAssertTrue(season.withdrawFreeAgencyBid(asset))
        XCTAssertNil(season.freeAgencyBid(for: asset))
        XCTAssertFalse(season.freeAgencyBidAssetIDs.contains(asset))
        guard case .accepted = season.submitFreeAgencyBid(asset, years: 2, step: 0) else {
            return XCTFail("Expected a replacement bid")
        }
        XCTAssertTrue(season.freeAgencyBidAssetIDs.contains(asset))
    }

    func testCompetitiveMarketResolvesOnceAndPersistsReport() throws {
        var season = try seasonAtFreeAgencyDay(seed: 202)
        season.prepareFreeAgency()
        let firstOffers = season.freeAgencyMarketOffers
        XCTAssertEqual(season.freeAgencyMarketOffers, firstOffers)

        let report = season.resolveFreeAgency()
        XCTAssertTrue(season.freeAgencyResolved)
        XCTAssertEqual(season.resolveFreeAgency(), report)
        let decoded = try JSONDecoder().decode(Season.self, from: JSONEncoder().encode(season))
        XCTAssertEqual(decoded.freeAgencyReport, report)
    }

    func testAIPlayerMarketFillsRostersToSixteenWithoutExceedingEighteen() throws {
        var season = try seasonAtFreeAgencyDay(seed: 404)
        _ = season.resolveFreeAgency()

        let minimumSalary = SalaryRules.scaled(SalaryRules.minSalary, index: season.salaryIndex)
        for team in season.teams where team.id != season.userTeamID {
            let rosterCount = season.roster(team.id).count
            XCTAssertLessThanOrEqual(rosterCount, SalaryRules.rosterMax)
            if rosterCount < 16 {
                XCTAssertGreaterThanOrEqual(rosterCount, SalaryRules.rosterMin)
                XCTAssertGreaterThan(
                    season.renewalCommittedPayroll(teamID: team.id) + minimumSalary,
                    season.hardCap
                )
            }
        }
    }

    func testOffseasonReleaseChargesNextSeasonPenaltyAndRemovesRotationSlot() throws {
        var season = try seasonAtFreeAgencyDay(seed: 505)
        let player = try XCTUnwrap(season.roster(season.userTeamID).first { $0.contractYears >= 2 })
        let salary = player.salary

        XCTAssertEqual(try season.releasePlayer(player.id), salary)
        XCTAssertEqual(season.nextSeasonSalaryPenalties[season.userTeamID], salary)
        XCTAssertFalse(season.roster(season.userTeamID).contains { $0.id == player.id })
        XCTAssertFalse(season.rotation(season.userTeamID).contains { $0.playerID == player.id })
    }

    func testBidHonorsMinimumContractExceptionAndRosterMaximum() throws {
        var season = try seasonAtFreeAgencyDay(seed: 606)
        season.prepareFreeAgency()
        let limit = SalaryRules.scaled(SalaryRules.minContractExceptionLimit, index: season.salaryIndex)
        let offers = season.freeAgents.flatMap { player in
            FreeAgencyRules.bidSteps.compactMap { step -> (RenewalAsset, Int, Int)? in
                guard let salary = FreeAgencyRules.salary(
                    for: RenewalAsset(kind: .player, assetID: player.id),
                    step: step,
                    in: season
                ) else { return nil }
                return (RenewalAsset(kind: .player, assetID: player.id), step, salary)
            }
        }
        let exceptionOffer = try XCTUnwrap(offers.first { $0.2 <= limit })
        let aboveExceptionOffer = try XCTUnwrap(offers.first { $0.2 > limit && $0.0 != exceptionOffer.0 })
        season.nextSeasonSalaryPenalties[season.userTeamID] = season.renewalCap * 2

        guard case .accepted = season.submitFreeAgencyBid(exceptionOffer.0, years: 1, step: exceptionOffer.1) else {
            return XCTFail("Minimum-contract exception should permit the offer over the cap")
        }
        XCTAssertEqual(
            season.submitFreeAgencyBid(aboveExceptionOffer.0, years: 1, step: aboveExceptionOffer.1),
            .capExceeded
        )

        let rosterSpace = SalaryRules.rosterMax - season.roster(season.userTeamID).count
        let movedPlayers = Array(season.freeAgents.filter { $0.id != exceptionOffer.0.assetID }.prefix(rosterSpace))
        XCTAssertEqual(movedPlayers.count, rosterSpace)
        for player in movedPlayers {
            guard let index = season.players.firstIndex(where: { $0.id == player.id }) else { continue }
            season.players[index].teamID = season.userTeamID
        }
        XCTAssertEqual(season.roster(season.userTeamID).count, SalaryRules.rosterMax)
        let usedAssets: Set<RenewalAsset> = [exceptionOffer.0, aboveExceptionOffer.0]
        let lastFreeAgent = try XCTUnwrap(season.freeAgents.first {
            !usedAssets.contains(RenewalAsset(kind: .player, assetID: $0.id))
        })
        XCTAssertEqual(
            season.submitFreeAgencyBid(
                RenewalAsset(kind: .player, assetID: lastFreeAgent.id),
                years: 1,
                step: -20
            ),
            .rosterLimit
        )
    }

    func testDirectSigningUsesOffseasonPendingAndInSeasonImmediateContracts() throws {
        var offseason = try season(
            onDay: try Season(roster: .bundled(), seed: 707).leagueCalendar.freeAgencyDay + 1,
            seed: 707
        )
        clearUserPayroll(&offseason)
        let offseasonPlayer = try XCTUnwrap(offseason.freeAgents.first)
        let offseasonAsset = RenewalAsset(kind: .player, assetID: offseasonPlayer.id)
        try completeDirectSigning(for: offseasonAsset, in: &offseason)
        let pending = try XCTUnwrap(offseason.players.first { $0.id == offseasonPlayer.id })
        XCTAssertEqual(pending.teamID, offseason.userTeamID)
        XCTAssertEqual(pending.salary, 0)
        XCTAssertEqual(pending.contractYears, 0)
        XCTAssertNotNil(pending.pendingContract)

        var inSeason = try season(onDay: 20, seed: 708)
        clearUserPayroll(&inSeason)
        let inSeasonPlayer = try XCTUnwrap(inSeason.freeAgents.first)
        let inSeasonAsset = RenewalAsset(kind: .player, assetID: inSeasonPlayer.id)
        try completeDirectSigning(for: inSeasonAsset, in: &inSeason)
        let signed = try XCTUnwrap(inSeason.players.first { $0.id == inSeasonPlayer.id })
        XCTAssertEqual(signed.teamID, inSeason.userTeamID)
        XCTAssertGreaterThan(signed.salary, 0)
        XCTAssertGreaterThan(signed.contractYears, 0)
        XCTAssertNil(signed.pendingContract)
    }

    func testRegularSeasonReleaseChargesCurrentPenaltyAndEnforcesRosterMinimum() throws {
        var season = try self.season(onDay: 20, seed: 808)
        let player = try XCTUnwrap(season.roster(season.userTeamID).first { $0.salary > 0 })
        let salary = player.salary
        XCTAssertEqual(try season.releasePlayer(player.id), salary)
        XCTAssertEqual(season.salaryPenalties[season.userTeamID], salary)

        var minimumRoster = try self.season(onDay: 20, seed: 809)
        let userRoster = minimumRoster.roster(minimumRoster.userTeamID)
        for player in userRoster.dropFirst(SalaryRules.rosterMin) {
            guard let index = minimumRoster.players.firstIndex(where: { $0.id == player.id }) else { continue }
            minimumRoster.players[index].teamID = 0
        }
        let remaining = try XCTUnwrap(minimumRoster.roster(minimumRoster.userTeamID).first)
        XCTAssertThrowsError(try minimumRoster.releasePlayer(remaining.id)) {
            XCTAssertEqual($0 as? GameError, .rosterMinimum)
        }
    }

    func testReplacingCoachChargesRemainingOffseasonPenalty() throws {
        var season = try seasonAtFreeAgencyDay(seed: 909)
        clearUserPayroll(&season)
        guard let currentIndex = season.coaches.firstIndex(where: { $0.teamID == season.userTeamID }),
              let replacement = season.coaches.first(where: { $0.teamID == 0 }) else {
            return XCTFail("Expected a current and a free coach")
        }
        season.coaches[currentIndex].salary = 5_000_000
        season.coaches[currentIndex].contractYears = 3
        let oldCoachID = season.coaches[currentIndex].id
        let asset = RenewalAsset(kind: .coach, assetID: replacement.id)

        guard case .accepted = season.submitFreeAgencyBid(asset, years: 5, step: 20) else {
            return XCTFail("Expected a valid coach bid")
        }
        let report = season.resolveFreeAgency()
        XCTAssertTrue(report.signings.contains { $0.asset == asset && $0.teamID == season.userTeamID })
        XCTAssertEqual(season.nextSeasonSalaryPenalties[season.userTeamID], 10_000_000)
        XCTAssertEqual(season.coaches.first { $0.id == oldCoachID }?.teamID, 0)
        XCTAssertEqual(season.coaches.first { $0.id == replacement.id }?.teamID, season.userTeamID)
    }

    func testLegacySaveDefaultsFreeAgencyState() throws {
        let season = try Season(roster: .bundled(), seed: 303)
        let encoded = try JSONEncoder().encode(season)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        for key in [
            "nextSeasonSalaryPenalties", "freeAgencyNegotiations", "freeAgencyBids",
            "freeAgencyBidAssetIDs", "freeAgencyMarket", "freeAgencyReport",
            "freeAgencyResolved", "freeAgencyReportPresented", "releasedPlayerIDs"
        ] {
            object.removeValue(forKey: key)
        }
        let oldSave = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(Season.self, from: oldSave)
        XCTAssertTrue(decoded.nextSeasonSalaryPenalties.isEmpty)
        XCTAssertTrue(decoded.freeAgencyBids.isEmpty)
        XCTAssertNil(decoded.freeAgencyMarket)
        XCTAssertNil(decoded.freeAgencyReport)
        XCTAssertFalse(decoded.freeAgencyResolved)
    }

    private func seasonAtFreeAgencyDay(seed: UInt64) throws -> Season {
        try season(onDay: try Season(roster: .bundled(), seed: seed).leagueCalendar.freeAgencyDay, seed: seed)
    }

    private func season(onDay day: Int, seed: UInt64) throws -> Season {
        let season = try Season(roster: .bundled(), seed: seed)
        let encoded = try JSONEncoder().encode(season)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object["day"] = day
        return try JSONDecoder().decode(Season.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private func clearUserPayroll(_ season: inout Season) {
        for index in season.players.indices where season.players[index].teamID == season.userTeamID {
            season.players[index].salary = 0
            season.players[index].pendingContract = nil
        }
        for index in season.coaches.indices where season.coaches[index].teamID == season.userTeamID {
            season.coaches[index].salary = 0
            season.coaches[index].pendingContract = nil
        }
        season.salaryPenalties[season.userTeamID] = 0
        season.nextSeasonSalaryPenalties[season.userTeamID] = 0
    }

    private func completeDirectSigning(for asset: RenewalAsset, in season: inout Season) throws {
        let negotiation = try XCTUnwrap(season.prepareFreeAgencyNegotiation(for: asset))
        XCTAssertEqual(negotiation.patience, 5)
        let offer = season.submitFreeAgencyOffer(
            asset,
            years: negotiation.askYears,
            step: negotiation.askStep
        )
        let result = offer.result == .countered
            ? season.acceptFreeAgencyCounter(asset).result
            : offer.result
        XCTAssertEqual(result, .accepted)
    }
}
