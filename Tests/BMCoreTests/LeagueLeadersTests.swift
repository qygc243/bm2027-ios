import BMCore
import XCTest

final class LeagueLeadersTests: XCTestCase {
    func testPlayerLeadersSortingAndPositionFilter() throws {
        let roster = try Roster.bundled()
        var season = try Season(roster: roster, userTeamID: 1, seed: 42)
        for _ in 0..<15 {
            _ = try season.simulateNextDay()
        }

        let scoring = season.playerLeaders(metric: .points, postseason: false, perGame: true, position: nil, limit: 30)
        XCTAssertFalse(scoring.isEmpty)
        XCTAssertEqual(scoring.first?.rank, 1)
        for idx in 1..<scoring.count {
            XCTAssertGreaterThanOrEqual(scoring[idx - 1].primaryValue, scoring[idx].primaryValue - 0.0001)
            XCTAssertEqual(scoring[idx].rank, idx + 1)
        }

        let guards = season.playerLeaders(metric: .assists, postseason: false, perGame: true, position: .pointGuard, limit: 20)
        XCTAssertFalse(guards.isEmpty)
        XCTAssertTrue(guards.allSatisfy { $0.position == .pointGuard })

        let totals = season.playerLeaders(metric: .points, postseason: false, perGame: false, position: nil, limit: 20)
        XCTAssertFalse(totals.isEmpty)
        XCTAssertGreaterThanOrEqual(totals.first?.primaryValue ?? 0, scoring.first?.primaryValue ?? 0)
    }

    func testPercentageQualificationAndTeamLeaders() throws {
        let roster = try Roster.bundled()
        var season = try Season(roster: roster, userTeamID: 1, seed: 77)
        for _ in 0..<20 {
            _ = try season.simulateNextDay()
        }

        let threePct = season.playerLeaders(metric: .threePointPct, postseason: false, perGame: true, position: nil, limit: 20)
        XCTAssertFalse(threePct.isEmpty)
        XCTAssertTrue(threePct.allSatisfy { $0.primaryValue >= 0 && $0.primaryValue <= 100 })

        let teamOff = season.teamLeaders(metric: .pointsFor, postseason: false)
        let teamDef = season.teamLeaders(metric: .pointsAgainst, postseason: false)
        XCTAssertEqual(teamOff.count, 30)
        XCTAssertEqual(teamDef.count, 30)
        for idx in 1..<teamOff.count {
            XCTAssertGreaterThanOrEqual(teamOff[idx - 1].primaryValue, teamOff[idx].primaryValue - 0.0001)
            XCTAssertLessThanOrEqual(teamDef[idx - 1].primaryValue, teamDef[idx].primaryValue + 0.0001)
        }
    }

    func testEmptyPostseasonReturnsEmpty() throws {
        let roster = try Roster.bundled()
        let season = try Season(roster: roster, userTeamID: 1, seed: 9)
        XCTAssertTrue(season.playerLeaders(metric: .points, postseason: true).isEmpty)
        XCTAssertTrue(season.teamLeaders(metric: .pointsFor, postseason: true).isEmpty)
    }
}
