import Foundation
import XCTest
@testable import BMCore

final class GameFlowTests: XCTestCase {
    func testRunThroughPeriodBreakAndDecisiveFreeThrowInOvertime() throws {
        let fixture = Fixture(id: 1, day: 1, homeID: 2, awayID: 3, date: Date())
        let home = BoxScore(teamID: 2, periods: [3, 0, 2, 1, 2], players: [])
        let away = BoxScore(teamID: 3, periods: [2, 4, 0, 0, 1], players: [])
        var events: [PlayByPlayEvent] = []
        var h = 0, a = 0
        func append(_ period: Int, _ clock: Int, _ team: Int, _ pts: Int, _ kind: PlayEventKind) {
            if team == 2 { h += pts } else { a += pts }
            events.append(.init(id: 100 + events.count, period: period, clockSeconds: clock, teamID: team,
                                kind: kind, pointsScored: pts, homeScore: h, awayScore: a, text: ""))
        }
        append(1, 555, 2, 3, .andOne)
        append(1, 3, 3, 2, .madeTwo)
        append(1, 0, 2, 0, .periodEnd)
        append(2, 700, 3, 2, .madeTwo)
        append(2, 560, 2, 0, .turnover)
        append(2, 546, 3, 2, .madeTwo)
        append(3, 500, 2, 2, .madeTwo)
        append(4, 0, 2, 1, .freeThrowMade)
        append(5, 42, 3, 1, .freeThrowMade)
        append(5, 3, 2, 1, .freeThrowMade)
        append(5, 3, 2, 1, .freeThrowMade)
        append(5, 0, 2, 0, .periodEnd)
        func flow(_ log: [PlayByPlayEvent]) -> GameFlow? {
            GameFlow(GameResult(fixture: fixture, home: home, away: away, playByPlay: log))
        }
        let summary = try XCTUnwrap(flow(events))
        XCTAssertEqual(summary.changes, 2)
        XCTAssertEqual(summary.homePeak, 3)
        XCTAssertEqual(summary.awayPeak, 3)
        XCTAssertEqual(summary.moments.map(\.runPoints), [3, 6, nil])
        XCTAssertEqual(summary.moments.last?.event.id, 110)
        XCTAssertEqual(summary.segments.last?.lead, 1)
        XCTAssertEqual(summary.segments.last?.start, 3177)
        XCTAssertEqual(summary.segments.reduce(0) { $0 + $1.end - $1.start }, 3180)
        for item in summary.moments {
            let count = Int((Double(events.count) * item.progress).rounded())
            XCTAssertEqual(events[count - 1], item.event)
        }
        XCTAssertNil(flow([]))
        XCTAssertNil(flow(Array(events.dropFirst())))
        XCTAssertNil(flow(Array(events.dropLast())))
    }

    func testActualGamesAgreeWithScoringEventsAndFinalLeadHolds() throws {
        var season = try Season(roster: .bundled(), seed: 45)
        var games = 0
        while games < 12 {
            guard let result = try season.simulateNextDay().userResult else { continue }
            games += 1
            let summary = try XCTUnwrap(GameFlow(result))
            XCTAssertEqual(summary.changes, result.playByPlay.filter(\.isLeadChange).count)
            let last = try XCTUnwrap(summary.moments.last)
            XCTAssertEqual(last.event.teamID, result.winnerID)
            let after = result.playByPlay.dropFirst(Int((Double(result.playByPlay.count) * last.progress).rounded()))
            XCTAssertTrue(after.allSatisfy { $0.scoreDiff.signum() == last.event.scoreDiff.signum() })
        }
    }
}
