import Foundation
import XCTest
@testable import BMCore

final class AdvanceTests: XCTestCase {
    func testTargetDaySpansAndClamping() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        XCTAssertEqual(season.targetDay(for: .day), 0)
        XCTAssertEqual(season.targetDay(for: .week), 6)
        XCTAssertEqual(season.targetDay(for: .month), 30)

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let februaryFirst = utc.date(from: DateComponents(year: 2027, month: 2, day: 1, hour: 12))!
        let februaryDay = season.leagueCalendar.day(of: februaryFirst)
        _ = try season.simulate(through: februaryDay - 1)
        let februaryTarget = try XCTUnwrap(season.targetDay(for: .month))
        XCTAssertEqual(dateString(season.leagueCalendar.date(of: februaryTarget)), "2027-02-28")

        _ = try season.simulate(through: season.lastDay - 3)
        XCTAssertEqual(season.day, season.lastDay - 2)
        XCTAssertEqual(season.targetDay(for: .week), season.lastDay)
        XCTAssertEqual(season.targetDay(for: .month), season.lastDay)

        _ = try season.simulate(through: season.lastDay)
        XCTAssertEqual(season.targetDay(for: .day), season.day)
        XCTAssertEqual(season.targetDay(for: .week), min(season.day + 6, season.yearLastDay))
        XCTAssertNil(season.targetDay(for: .month))
        XCTAssertEqual(
            season.targetDay(for: .playoffRound),
            season.leagueCalendar.playoffsStartDay - 1
        )
        XCTAssertEqual(
            season.targetDay(for: .postseason),
            season.leagueCalendar.renewalsDay - 1
        )
        while season.phase != .complete {
            if season.awaitingUserDraftPick {
                XCTAssertTrue(season.autoResolveUserDraftPick())
                continue
            }
            _ = try season.simulate(through: season.yearLastDay)
        }
    }

    func testMilestoneDatesAndNextMilestone() throws {
        var season = try Season(roster: .bundled(), seed: 7)
        let milestones = season.milestones
        XCTAssertEqual(milestones.map(\.kind), [.tradeDeadline, .allStarBreak, .regularSeasonEnd])
        XCTAssertEqual(milestones.map { dateString(season.leagueCalendar.date(of: $0.day)) },
                       ["2027-02-04", "2027-02-11", "2027-04-11"])
        XCTAssertEqual(season.nextMilestone?.kind, .tradeDeadline)

        _ = try season.simulate(through: season.leagueCalendar.tradeDeadlineDay)
        XCTAssertEqual(season.nextMilestone?.kind, .allStarBreak)

        _ = try season.simulate(through: season.lastDay)
        XCTAssertNil(season.nextMilestone)
    }

    func testDailyAdvancementMatchesBulkAdvancement() throws {
        var daily = try Season(roster: .bundled(), seed: 2027)
        var bulk = try Season(roster: .bundled(), seed: 2027)
        for day in 0..<20 {
            let report = try daily.simulateNextDay()
            XCTAssertEqual(report.day, day)
            XCTAssertEqual(daily.day, day + 1)
        }

        _ = try bulk.simulate(through: 19)
        XCTAssertEqual(daily.results, bulk.results)
        XCTAssertEqual(daily.records, bulk.records)
        XCTAssertEqual(daily.day, bulk.day)
    }

    func testAdvancementIncrementsOnceAndFinishedSeasonThrows() throws {
        var season = try Season(roster: .bundled(), seed: 1)
        let report = try season.simulateNextDay()
        XCTAssertEqual(report.day, 0)
        XCTAssertEqual(season.day, 1)

        _ = try season.simulate(through: season.lastDay)
        while season.phase != .complete {
            if season.awaitingUserDraftPick {
                XCTAssertTrue(season.autoResolveUserDraftPick())
                continue
            }
            _ = try season.simulate(through: season.yearLastDay)
        }
        XCTAssertThrowsError(try season.simulateNextDay()) {
            XCTAssertEqual($0 as? GameError, .seasonFinished)
        }
    }

    func testDayReportIncludesNewUserTeamInjuries() throws {
        var foundReport = false
        for seed: UInt64 in [2027, 1, 7] where !foundReport {
            var season = try Season(roster: .bundled(), seed: seed)
            while season.day <= season.lastDay {
                let previousInjuryCount = season.injuryLog.count
                let report = try season.simulateNextDay()
                let addedUserInjuries = season.injuryLog.dropFirst(previousInjuryCount)
                    .filter { $0.teamID == season.userTeamID }
                XCTAssertEqual(report.userInjuries, Array(addedUserInjuries))
                XCTAssertTrue(report.userInjuries.allSatisfy { $0.teamID == season.userTeamID })
                if !report.userInjuries.isEmpty {
                    foundReport = true
                    break
                }
            }
        }
        XCTAssertTrue(foundReport, "Expected at least one deterministic user-team injury report")
    }

    func testGameStoreSavesAfterDailyAdvancement() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("save.json")
        let store = GameStore(url: url)

        for _ in 0..<3 {
            _ = try await store.simulateNextDay()
        }
        let saved = try await store.save()
        let loaded = try await GameStore(url: url).load()
        XCTAssertEqual(saved.day, 3)
        XCTAssertEqual(loaded.day, 3)
        XCTAssertEqual(loaded.results, saved.results)
    }

    private func dateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
