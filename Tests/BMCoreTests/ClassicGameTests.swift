import XCTest
@testable import BMCore

final class ClassicGameTests: XCTestCase {
    func testLateLeadRequiresOvertakingAndStayingAhead() throws {
        let season = try Season(roster: .bundled(), seed: 11)
        let user = season.userTeamID
        let rival = try XCTUnwrap(season.teams.first { $0.id != user }?.id)
        let fixture = Fixture(id: 1, day: 1, homeID: rival, awayID: user, date: Date())
        func play(_ clock: Int, _ home: Int, _ away: Int, _ points: Int, period: Int = 4) -> PlayByPlayEvent {
            PlayByPlayEvent(id: home + away, period: period, clockSeconds: clock,
                            teamID: points > 0 ? user : rival, primaryPlayerName: "后卫",
                            kind: abs(points) == 1 ? .freeThrowMade : (points == 3 ? .andOne : .madeTwo), pointsScored: abs(points),
                            homeScore: home, awayScore: away, text: "")
        }
        func game(_ events: [PlayByPlayEvent], high: Int = 38) -> GameResult {
            let final = events.last!
            let periods = Array(repeating: 20, count: final.period - 1)
            let scorer = PlayerLine(playerID: 7, name: "后卫", minutes: 32, points: high)
            let home = BoxScore(teamID: rival, periods: periods + [final.homeScore - periods.reduce(0,+)], players: [])
            let away = BoxScore(teamID: user, periods: periods + [final.awayScore - periods.reduce(0,+)], players: [scorer])
            return GameResult(fixture: fixture, home: home, away: away, playByPlay: events)
        }
        let comeback = game([play(300, 88, 66, -2), play(45, 98, 99, 2)])
        let freeThrows = game([play(8, 102, 101, -2, period: 5), play(0, 102, 102, 1, period: 5),
                               play(0, 102, 103, 1, period: 5)])
        let loss = game([play(0, 128, 99, -2)], high: 48)
        let best = season.classicGames(in: [comeback, freeThrows, loss])
        XCTAssertEqual(best.map(\.category), [.comeback, .lateLead, .scoring])
        XCTAssertEqual(best.map(\.value), [22, 0, 48])
        XCTAssertEqual(best.first?.points, 99)
        XCTAssertEqual(best.first?.allowed, 98)
        XCTAssertTrue(best[1].detail.contains("罚球反超"))
        XCTAssertEqual(best[1].ownPeriods.count, 5)
        let andOne = game([play(9, 99, 97, -2), play(4, 99, 100, 3), play(4, 99, 101, 1)])
        let lead = season.classicGames(in: [andOne]).first { $0.category == .lateLead }
        XCTAssertTrue(try XCTUnwrap(lead).detail.contains("三分反超"))
        let noReplay = GameResult(fixture: fixture, home: andOne.home, away: andOne.away, playByPlay: [])
        XCTAssertEqual(season.classicGames(in: [noReplay]).map(\.category), [.scoring])
        let tiedAgain = game([play(28, 99, 100, 2), play(20, 100, 100, -1), play(5, 100, 102, 2)])
        let tooEarly = game([play(121, 98, 99, 2)])
        let forcedOvertime = game([play(4, 98, 99, 2), play(100, 102, 104, 2, period: 5)])
        XCTAssertFalse(season.classicGames(in: [tiedAgain, tooEarly, forcedOvertime]).contains { $0.category == .lateLead })
    }

    func testArchiveStoresSummariesOnlyAndReadsOldHistory() throws {
        var season = try Season(roster: .bundled(), seed: 61)
        XCTAssertTrue(season.classicGames.isEmpty)
        _ = try season.simulate(through: 30)
        let games = season.classicGames
        let points = season.userResults.flatMap { game in
            (game.home.teamID == season.userTeamID ? game.home : game.away).players
        }.map(\.points).max()
        XCTAssertNotNil(points)
        XCTAssertEqual(games.first { $0.category == .scoring }?.value, points)
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        XCTAssertLessThan(try encoder.encode(games).count, 4096)
        let data = try encoder.encode(SeasonArchive(season: season))
        XCTAssertEqual(try decoder.decode(SeasonArchive.self, from: data).classicGames, games)
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        old.removeValue(forKey: "classicGames")
        XCTAssertNil(try decoder.decode(SeasonArchive.self, from: JSONSerialization.data(withJSONObject: old)).classicGames)
    }
}
