import XCTest
@testable import BMCore

final class PlayByPlayTests: XCTestCase {
    func testSeekPausesAtNextTipIncludingOvertime() throws {
        var season = try Season(roster: .bundled(), seed: 123)
        for _ in 0..<82 {
            guard let day = season.nextFixture?.day else { break }
            let result = try XCTUnwrap(season.simulate(through: day))
            let plays = result.playByPlay
            var count = 1
            for period in 2...result.home.periods.count {
                let start = try XCTUnwrap(result.nextPeriodVisibleCount(after: count))
                let tip = plays[start - 1]
                XCTAssertEqual(result.nextPeriodVisibleCount(after: start - 1), start)
                XCTAssertEqual(tip.kind, .periodStart)
                XCTAssertEqual(tip.period, period)
                XCTAssertEqual(tip.homeScore, result.home.periods.prefix(period - 1).reduce(0, +))
                XCTAssertEqual(tip.awayScore, result.away.periods.prefix(period - 1).reduce(0, +))
                count = start
            }
            XCTAssertNil(result.nextPeriodVisibleCount(after: count))
            XCTAssertNil(result.nextPeriodVisibleCount(after: plays.count))
            if result.home.periods.count > 4 {
                for cursor in 0...plays.count {
                    let scores = result.livePeriodScores(upTo: cursor)
                    let snapshot = result.liveStats(upTo: cursor)
                    XCTAssertEqual(scores.home, snapshot.homePeriods)
                    XCTAssertEqual(scores.away, snapshot.awayPeriods)
                }
                return
            }
        }
        XCTFail("Expected overtime in the seeded schedule")
    }

    func testPlayByPlayStrictlyMatchesBoxScoreAndPeriods() throws {
        let roster = try Roster.bundled()
        var season = try Season(roster: roster, userTeamID: 1, seed: 20261208)
        let next = try XCTUnwrap(season.nextFixture)
        let userResult = try season.simulate(through: next.day)
        let result = try XCTUnwrap(userResult)
        XCTAssertFalse(result.playByPlay.isEmpty, "User game should record true play-by-play")

        // Final event scores match box scores
        let last = try XCTUnwrap(result.playByPlay.last)
        XCTAssertEqual(last.homeScore, result.home.points)
        XCTAssertEqual(last.awayScore, result.away.points)

        // Full liveStats snapshot strictly matches BoxScore across all team & player stats
        let full = result.liveStats(upTo: result.playByPlay.count)
        XCTAssertEqual(full.homeTeam.score, result.home.points)
        XCTAssertEqual(full.awayTeam.score, result.away.points)
        XCTAssertEqual(full.homeTeam.fgMade, result.home.made)
        XCTAssertEqual(full.homeTeam.fgAttempted, result.home.attempted)
        XCTAssertEqual(full.homeTeam.threeMade, result.home.threeMade)
        XCTAssertEqual(full.homeTeam.threeAttempted, result.home.threeAttempted)
        XCTAssertEqual(full.homeTeam.ftMade, result.home.freeThrowsMade)
        XCTAssertEqual(full.homeTeam.ftAttempted, result.home.freeThrowsAttempted)
        XCTAssertEqual(full.homeTeam.rebounds, result.home.rebounds)
        XCTAssertEqual(full.homeTeam.offensiveRebounds, result.home.offensiveRebounds)
        XCTAssertEqual(full.homeTeam.assists, result.home.assists)
        XCTAssertEqual(full.homeTeam.steals, result.home.steals)
        XCTAssertEqual(full.homeTeam.blocks, result.home.blocks)
        XCTAssertEqual(full.homeTeam.turnovers, result.home.turnovers)
        XCTAssertEqual(full.homeTeam.fouls, result.home.fouls)

        XCTAssertEqual(full.awayTeam.fgMade, result.away.made)
        XCTAssertEqual(full.awayTeam.fgAttempted, result.away.attempted)
        XCTAssertEqual(full.awayTeam.threeMade, result.away.threeMade)
        XCTAssertEqual(full.awayTeam.threeAttempted, result.away.threeAttempted)
        XCTAssertEqual(full.awayTeam.ftMade, result.away.freeThrowsMade)
        XCTAssertEqual(full.awayTeam.ftAttempted, result.away.freeThrowsAttempted)
        XCTAssertEqual(full.awayTeam.rebounds, result.away.rebounds)
        XCTAssertEqual(full.awayTeam.assists, result.away.assists)
        XCTAssertEqual(full.awayTeam.steals, result.away.steals)
        XCTAssertEqual(full.awayTeam.blocks, result.away.blocks)
        XCTAssertEqual(full.awayTeam.turnovers, result.away.turnovers)
        XCTAssertEqual(full.awayTeam.fouls, result.away.fouls)

        XCTAssertEqual(full.homePeriods, result.home.periods)
        XCTAssertEqual(full.awayPeriods, result.away.periods)

        let liveHomeByID = Dictionary(uniqueKeysWithValues: full.homePlayers.map { ($0.playerID, $0) })
        for line in result.home.players {
            let live = try XCTUnwrap(liveHomeByID[line.playerID])
            XCTAssertEqual(live.points, line.points)
            XCTAssertEqual(live.rebounds, line.rebounds)
            XCTAssertEqual(live.assists, line.assists)
            XCTAssertEqual(live.steals, line.steals)
            XCTAssertEqual(live.blocks, line.blocks)
            XCTAssertEqual(live.turnovers, line.turnovers)
            XCTAssertEqual(live.fouls, line.fouls)
        }

        // Mid-game snapshot is strictly <= final score
        let mid = result.liveStats(upTo: result.playByPlay.count / 2)
        XCTAssertLessThanOrEqual(mid.homeTeam.score, result.home.points)
        XCTAssertLessThanOrEqual(mid.awayTeam.score, result.away.points)

        // Background AI regular-season games stay compact
        let aiGame = season.results.first { !$0.fixture.includes(season.userTeamID) }
        if let aiGame {
            XCTAssertTrue(aiGame.playByPlay.isEmpty)
        }
    }

    func testBackwardCompatibleGameResultDecodeWithoutPlayByPlay() throws {
        let now = Date(timeIntervalSince1970: 1_792_454_400)
        let fixture = Fixture(id: 99, day: 1, homeID: 1, awayID: 2, date: now)
        let box1 = BoxScore(teamID: 1, periods: [25, 25, 25, 25], players: [])
        let box2 = BoxScore(teamID: 2, periods: [20, 20, 20, 20], players: [])
        let encodedFixture = String(data: try JSONEncoder().encode(fixture), encoding: .utf8)!
        let legacyJSON = """
        {"fixture":\(encodedFixture),"home":{"teamID":1,"players":[],"periods":[25,25,25,25]},"away":{"teamID":2,"players":[],"periods":[20,20,20,20]}}
        """
        let decoded = try JSONDecoder().decode(GameResult.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.fixture, fixture)
        XCTAssertEqual(decoded.home.periods, box1.periods)
        XCTAssertEqual(decoded.away.periods, box2.periods)
        XCTAssertTrue(decoded.playByPlay.isEmpty)
    }
}
