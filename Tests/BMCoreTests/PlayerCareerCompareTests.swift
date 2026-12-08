import Foundation
import XCTest
@testable import BMCore

final class PlayerCareerCompareTests: XCTestCase {
    func testCareerSummaryAggregatesArchivesAndCurrentSeason() throws {
        let roster = try Roster.bundled()
        var season = try Season(roster: roster, userTeamID: 1, seed: 20261208)
        let targetID = season.roster(1).first!.id

        // Simulate 5 days so current season has games played
        for _ in 0..<5 {
            if let next = season.nextFixture {
                _ = try season.simulate(through: next.day)
            }
        }
        let currentProfile = try XCTUnwrap(season.playerProfile(targetID))

        // Create two synthetic past archives for the same player
        let past1Totals = PlayerSeasonTotals(
            games: 80, starts: 80, minutes: 2720, points: 2144,
            insideMade: 420, insideAttempted: 760,
            midMade: 180, midAttempted: 410,
            threeMade: 176, threeAttempted: 460,
            freeThrowsMade: 416, freeThrowsAttempted: 500,
            offensiveRebounds: 96, defensiveRebounds: 392,
            assists: 352, steals: 96, blocks: 48, turnovers: 200, fouls: 180
        )
        let past1Highs = PlayerSingleGameHighs(points: 52, rebounds: 15, assists: 12, steals: 5, blocks: 4, threeMade: 7)
        let archive1 = SeasonArchive(
            startYear: season.leagueCalendar.startYear - 2,
            userTeamID: 1,
            records: [],
            salaryCap: season.salaryCap,
            injuryLog: [],
            champion: 1,
            playerLines: [SeasonPlayerLine(playerID: targetID, teamID: 1, totals: past1Totals, highs: past1Highs)]
        )

        let past2Totals = PlayerSeasonTotals(
            games: 75, starts: 75, minutes: 2550, points: 2100,
            insideMade: 400, insideAttempted: 720,
            midMade: 170, midAttempted: 380,
            threeMade: 180, threeAttempted: 450,
            freeThrowsMade: 420, freeThrowsAttempted: 500,
            offensiveRebounds: 90, defensiveRebounds: 405,
            assists: 375, steals: 90, blocks: 45, turnovers: 180, fouls: 170
        )
        let past2Highs = PlayerSingleGameHighs(points: 47, rebounds: 16, assists: 10, steals: 4, blocks: 3, threeMade: 8)
        let archive2 = SeasonArchive(
            startYear: season.leagueCalendar.startYear - 1,
            userTeamID: 1,
            records: [],
            salaryCap: season.salaryCap,
            injuryLog: [],
            champion: nil,
            playerLines: [SeasonPlayerLine(playerID: targetID, teamID: 1, totals: past2Totals, highs: past2Highs)]
        )

        let career = season.careerSummary(for: targetID, archives: [archive1, archive2])
        XCTAssertEqual(career.seasonCount, 3)
        XCTAssertEqual(career.seasons.first?.isCurrent, true)
        XCTAssertEqual(career.chronological.map { $0.startYear }, [
            season.leagueCalendar.startYear - 2,
            season.leagueCalendar.startYear - 1,
            season.leagueCalendar.startYear
        ])
        XCTAssertEqual(career.totals.games, 80 + 75 + currentProfile.totals.games)
        XCTAssertEqual(career.totals.points, 2144 + 2100 + currentProfile.totals.points)
        XCTAssertGreaterThanOrEqual(career.highs.points, 52)
        XCTAssertGreaterThanOrEqual(career.highs.rebounds, 16)
        XCTAssertGreaterThanOrEqual(career.highs.threeMade, 8)
        // Champion badge on archive1
        let y1 = career.seasons.first { $0.startYear == season.leagueCalendar.startYear - 2 }
        XCTAssertTrue(y1?.badges.contains(where: { $0.title == "冠" && $0.gold }) == true)
    }

    func testLegacySeasonPlayerLineDecodesWithoutHighs() throws {
        let totals = PlayerSeasonTotals(games: 10, points: 200)
        let totalsData = try JSONEncoder().encode(totals)
        let totalsJSON = String(decoding: totalsData, as: UTF8.self)
        let legacyJSON = "{\"playerID\":1,\"teamID\":1,\"totals\":\(totalsJSON)}"
        let decoded = try JSONDecoder().decode(SeasonPlayerLine.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.playerID, 1)
        XCTAssertEqual(decoded.totals.points, 200)
        XCTAssertNil(decoded.highs)
    }

    func testComparePlayersBuildsRadarAbilitiesStatsAndVerdict() throws {
        let roster = try Roster.bundled()
        var season = try Season(roster: roster, userTeamID: 1, seed: 20261209)
        for _ in 0..<4 {
            if let next = season.nextFixture {
                _ = try season.simulate(through: next.day)
            }
        }
        let left = try XCTUnwrap(season.roster(1).first)
        let right = try XCTUnwrap(season.players.first { $0.teamID >= 0 && $0.teamID != 1 && $0.rating >= 88 })

        let report = try XCTUnwrap(season.comparePlayers(leftID: left.id, rightID: right.id, archives: []))
        XCTAssertEqual(report.radarAxes.count, 6)
        XCTAssertEqual(report.abilityRows.count, 9)
        let statRows = report.statRows(career: false)
        XCTAssertEqual(statRows.count, 9)
        let tovRow: CompareMetricRow = try XCTUnwrap(statRows.first(where: { $0.id == "tov" }))
        XCTAssertTrue(tovRow.lowerIsBetter)
        XCTAssertFalse(report.verdictLines(career: false).isEmpty)
    }
}
