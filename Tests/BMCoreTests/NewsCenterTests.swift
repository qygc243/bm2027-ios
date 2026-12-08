import XCTest
@testable import BMCore

final class NewsCenterTests: XCTestCase {
    private func makeSeason(seed: UInt64 = 2027) throws -> Season {
        try Season(roster: .bundled(), seed: seed)
    }

    func testFiltersPartitionNewsCleanlyAndSortByDateDescending() throws {
        var season = try makeSeason(seed: 2027)
        for _ in 0..<25 {
            _ = try season.simulateNextDay()
        }

        let all = season.newsCenterEntries(filter: .all)
        let team = season.newsCenterEntries(filter: .team)
        let market = season.newsCenterEntries(filter: .market)
        let injury = season.newsCenterEntries(filter: .injury)
        let league = season.newsCenterEntries(filter: .league)

        XCTAssertFalse(all.isEmpty)
        XCTAssertTrue(team.allSatisfy(\.involvesUser))
        XCTAssertTrue(market.allSatisfy { entry in
            switch entry.payload {
            case .trade, .tradeSummary, .freeAgency, .renewal: return true
            default: return false
            }
        })
        XCTAssertTrue(injury.allSatisfy { entry in
            if case .injury = entry.payload { return true }
            return false
        })
        XCTAssertTrue(league.allSatisfy { entry in
            switch entry.payload {
            case .highlight, .draft, .postseasonSeries, .award, .retirement, .retirementSummary: return true
            default: return false
            }
        })

        for index in 1..<all.count {
            XCTAssertGreaterThanOrEqual(all[index - 1].date, all[index].date)
        }
    }

    func testLeagueInjuryThresholdExcludesLowRatedOtherTeamPlayers() throws {
        var season = try makeSeason(seed: 2027)
        let userLow = try XCTUnwrap(season.roster(season.userTeamID).min { $0.rating < $1.rating })
        let otherHigh = try XCTUnwrap(season.players.first { $0.teamID != 0 && $0.teamID != season.userTeamID && $0.rating >= 85 })
        let otherLow = try XCTUnwrap(season.players.first { $0.teamID != 0 && $0.teamID != season.userTeamID && $0.rating < 75 })

        let date = season.leagueCalendar.date(of: 10)
        season.injuryLog = [
            InjuryRecord(playerID: userLow.id, teamID: season.userTeamID, date: date, days: 6),
            InjuryRecord(playerID: otherHigh.id, teamID: otherHigh.teamID, date: date, days: 12),
            InjuryRecord(playerID: otherLow.id, teamID: otherLow.teamID, date: date, days: 10)
        ]

        let injuries = season.newsCenterEntries(filter: .injury)
        let ids = Set(injuries.compactMap { entry -> Int? in
            if case .injury(let record, _) = entry.payload { return record.playerID }
            return nil
        })

        XCTAssertTrue(ids.contains(userLow.id))
        XCTAssertTrue(ids.contains(otherHigh.id))
        XCTAssertFalse(ids.contains(otherLow.id))
    }

    func testBlockbusterTradeAndRetirementAppearInNewsCenterAndFeaturedHeadline() throws {
        var season = try makeSeason(seed: 2027)
        let star = try XCTUnwrap(season.players.first { $0.teamID != 0 && $0.teamID != season.userTeamID && $0.rating >= 88 })
        let otherTeamID = try XCTUnwrap(season.teams.first { $0.id != season.userTeamID && $0.id != star.teamID }?.id)
        let otherPlayer = try XCTUnwrap(season.roster(otherTeamID).first)

        let trade = TradeRecord(
            id: 9001,
            seasonStartYear: season.leagueCalendar.startYear,
            day: 20,
            teamA: otherTeamID,
            teamB: star.teamID,
            teamAReceived: [.player(TradePlayerSnapshot(id: star.id, name: star.name, position: star.position, rating: star.rating))],
            teamBReceived: [.player(TradePlayerSnapshot(id: otherPlayer.id, name: otherPlayer.name, position: otherPlayer.position, rating: otherPlayer.rating))],
            kind: .ai
        )
        season.tradeHistory = [trade]
        season.seasonTransitionReport = SeasonTransitionReport(
            retirees: [
                RetireeEntry(
                    playerID: star.id,
                    name: star.name,
                    position: star.position,
                    age: 41,
                    rating: 78,
                    yearsLeague: 20,
                    lastTeamID: star.teamID,
                    becameCoach: true,
                    hallOfFame: true
                ),
                RetireeEntry(
                    playerID: otherPlayer.id,
                    name: otherPlayer.name,
                    position: otherPlayer.position,
                    age: 38,
                    rating: 70,
                    yearsLeague: 15,
                    lastTeamID: otherTeamID,
                    becameCoach: false,
                    hallOfFame: false
                )
            ],
            hallOfFame: [star.id],
            newCoachesFromPlayers: [star.id]
        )

        let market = season.newsCenterEntries(filter: .market)
        XCTAssertTrue(market.contains { entry in
            if case .trade(let rec) = entry.payload { return rec.id == 9001 }
            return false
        })

        let league = season.newsCenterEntries(filter: .league)
        XCTAssertTrue(league.contains { entry in
            if case .retirement(let retiree) = entry.payload { return retiree.playerID == star.id && retiree.hallOfFame }
            return false
        })
        XCTAssertTrue(league.contains { entry in
            if case .retirementSummary(let total, let coaches, let hof) = entry.payload {
                return total == 2 && coaches == 1 && hof == 1
            }
            return false
        })

        let featured = try XCTUnwrap(season.featuredNewsHeadline())
        XCTAssertTrue(featured.isBlockbuster)
    }

    func testUserGameWithHighlightIsNotDuplicatedInAllFeed() throws {
        var season = try makeSeason(seed: 2027)
        for _ in 0..<40 {
            _ = try season.simulateNextDay()
        }

        let all = season.newsCenterEntries(filter: .all)
        let userGameIDs = Set(all.compactMap { entry -> Int? in
            if case .game(let result, _) = entry.payload { return result.id }
            return nil
        })
        let highlightGameIDsInAll = Set(all.compactMap { entry -> Int? in
            if case .highlight(let result, _) = entry.payload { return result.id }
            return nil
        })

        XCTAssertTrue(userGameIDs.isDisjoint(with: highlightGameIDsInAll))
    }
}
