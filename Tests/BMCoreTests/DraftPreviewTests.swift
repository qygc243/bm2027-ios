import XCTest
@testable import BMCore

final class DraftPreviewTests: XCTestCase {
    func testLotteryLocksBothRoundsBeforeDraftDay() throws {
        var season = try Season(roster: .bundled())
        let year = season.previewDraftYear
        let first = TradePick(draftYear: year, round: 1, originalTeamID: 1)
        let second = TradePick(draftYear: year, round: 2, originalTeamID: 1)
        season.lotteryResult = LotteryResult(
            seeds: [], lotteryPicks: Array(1...14), firstRoundOrder: Array(1...30),
            secondRoundOrder: Array((1...30).reversed())
        )
        XCTAssertTrue(season.draftState?.order.isEmpty == true)
        XCTAssertEqual(season.neutralValue(of: first), 520)
        XCTAssertEqual(season.tradeValueRange(for: first), 1...1)
        XCTAssertEqual(season.tradeValueRange(for: second), 60...60)
        XCTAssertEqual(season.draftPreviewSummary().userPicks.map(\.projectedPick), [1, 60])
        let future = TradePick(draftYear: year + 1, round: 1, originalTeamID: 1)
        XCTAssertGreaterThan(season.tradeValueRange(for: future).count, 1)
    }

    func testDifficultyAffectsDirectOfferAndPlayerAsks() throws {
        var season = try Season(roster: .bundled())
        let player = try XCTUnwrap(season.roster(1).max { $0.rating < $1.rating })
        let asset = RenewalAsset(kind: .player, assetID: player.id)
        let offer = TradeOffer(partnerID: 2, outgoingIDs: [], incomingIDs: [],
            outgoingPicks: [season.tradablePicks(of: 1)[0]], incomingPicks: [season.tradablePicks(of: 2)[0]])
        let standard = try season.evaluate(offer, includeCounter: false).partnerRequiredValue
        let renewal = try XCTUnwrap(season.renewalSalaryBase(for: asset))
        let market = FreeAgencyRules.marketSalaryBase(for: player, in: season)
        for difficulty in [LeagueDifficulty.casual, .manager] {
            season.setDifficulty(difficulty)
            XCTAssertEqual(try season.evaluate(offer, includeCounter: false).partnerRequiredValue,
                           standard * difficulty.tradeThresholdMultiplier, accuracy: 0.001)
            XCTAssertEqual(season.renewalSalaryBase(for: asset), difficulty.contractAsk(renewal))
            XCTAssertEqual(FreeAgencyRules.marketSalaryBase(for: player, in: season), difficulty.contractAsk(market))
        }
    }

    func testDraftPreviewSummaryAndProspectBoardFilters() throws {
        let roster = try Roster.bundled()
        let season = try Season(roster: roster, userTeamID: 1, seed: 2027)

        let board = season.draftProspectBoard()
        XCTAssertGreaterThanOrEqual(board.count, 60)
        XCTAssertEqual(board.first?.mockRank, 1)
        XCTAssertEqual(board.last?.mockRank, board.count)

        let summary = season.draftPreviewSummary(watchlist: Set(board.prefix(3).map(\.id)))
        XCTAssertEqual(summary.draftYear, season.leagueCalendar.startYear + 1)
        XCTAssertEqual(summary.prospectCount, board.count)
        XCTAssertEqual(summary.watchedCount, 3)
        XCTAssertFalse(summary.userPicks.isEmpty)

        // Position filter
        let pgOnly = season.draftProspectBoard(filter: DraftProspectFilter(position: .pointGuard))
        XCTAssertFalse(pgOnly.isEmpty)
        XCTAssertTrue(pgOnly.allSatisfy { $0.player.position == .pointGuard || $0.player.secondaryPosition == .pointGuard })

        // Potential filter
        let highPot = season.draftProspectBoard(filter: DraftProspectFilter(potential: .aOrBetter))
        XCTAssertTrue(highPot.allSatisfy { $0.player.potential >= 8 })

        // Rating sort descending
        let byRating = season.draftProspectBoard(sort: .rating, ascending: false)
        for pair in zip(byRating, byRating.dropFirst()) {
            XCTAssertGreaterThanOrEqual(pair.0.player.rating, pair.1.player.rating)
        }

        // Search by name
        let sample = try XCTUnwrap(board.first)
        let searched = season.draftProspectBoard(filter: DraftProspectFilter(query: sample.player.name))
        XCTAssertTrue(searched.contains(where: { $0.id == sample.id }))
    }

    func testMockDraftFirstRoundCovers30SlotsWithLotteryOdds() throws {
        let roster = try Roster.bundled()
        let season = try Season(roster: roster, userTeamID: 1, seed: 2027)

        let slots = season.mockDraftFirstRound()
        XCTAssertEqual(slots.count, 30)
        XCTAssertEqual(slots.first?.pickNumber, 1)
        XCTAssertEqual(slots.last?.pickNumber, 30)
        XCTAssertEqual(slots[0].top1OddsPercent, 14.0)
        XCTAssertEqual(slots[13].top1OddsPercent, 0.5)
        XCTAssertNil(slots[14].top1OddsPercent)

        // Each slot gets a unique projected prospect
        let projectedIDs = slots.compactMap { $0.projectedProspect?.id }
        XCTAssertEqual(projectedIDs.count, 30)
        XCTAssertEqual(Set(projectedIDs).count, 30)
    }
}
