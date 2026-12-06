import Foundation
import XCTest
@testable import BMCore

final class SeasonTests: XCTestCase {
    private func season(seed: UInt64 = 2027) throws -> Season {
        try Season(roster: .bundled(), seed: seed)
    }

    func testBundledRosterAndBalancedSchedule() throws {
        let league = try season()
        XCTAssertEqual(league.teams.count, 30)
        XCTAssertEqual(league.players.count, 1266)
        XCTAssertEqual(league.roster(1).first { $0.englishName == "Jaylen Brown" }?.rating, 90)
        XCTAssertEqual(league.calendar.count, league.leagueCalendar.regularSeasonLastDay + 1)
        XCTAssertEqual(league.calendar.count, league.lastDay + 1)
        let all = league.calendar.flatMap { $0 }
        XCTAssertEqual(Set(all.map(\.id)).count, 1_230)
        for team in league.teams {
            XCTAssertEqual(all.filter { $0.includes(team.id) }.count, 82)
            XCTAssertEqual(all.filter { $0.homeID == team.id }.count, 41)
            XCTAssertEqual(all.filter { $0.awayID == team.id }.count, 41)
            XCTAssertTrue(league.calendar.allSatisfy { $0.filter { $0.includes(team.id) }.count <= 1 })
            XCTAssertTrue(league.validRotation(league.rotation(team.id), for: team.id))
        }
    }

    func testRotationValidationAndSubstitution() throws {
        var league = try season()
        let original = league.rotation(1)
        var invalid = original
        invalid[0].minutes += 1
        XCTAssertThrowsError(try league.setRotation(invalid, for: 1)) {
            XCTAssertEqual($0 as? GameError, .invalidRotation)
        }
        let rotationIDs = Set(original.map(\.id))
        let extra = try XCTUnwrap(league.roster(1).first {
            $0.injuryState == 0 && !rotationIDs.contains($0.id)
        })
        var rotation = original
        rotation[5] = RotationSlot(playerID: extra.id, position: rotation[5].position,
                                   minutes: rotation[5].minutes, starter: false)
        try league.setRotation(rotation, for: 1)
        let gameDay = try XCTUnwrap(league.nextGameDay(for: 1))
        let match = try XCTUnwrap(league.simulate(through: gameDay))
        let user = match.home.teamID == 1 ? match.home : match.away
        XCTAssertTrue(user.players.contains { $0.playerID == extra.id })
    }

    func testDeterministicResultsAndCorrectAccounting() throws {
        var first = try season()
        var second = try season()
        _ = try first.simulate(through: 3)
        _ = try second.simulate(through: 3)
        XCTAssertEqual(first.results, second.results)
        XCTAssertEqual(first.day, 4)
        let gamesThroughDayThree = first.calendar.prefix(4).reduce(0) { $0 + $1.count }
        XCTAssertEqual(first.results.count, gamesThroughDayThree)
        XCTAssertEqual(first.records.values.reduce(0) { $0 + $1.wins }, gamesThroughDayThree)
        XCTAssertEqual(first.records.values.reduce(0) { $0 + $1.losses }, gamesThroughDayThree)
        for result in first.results {
            XCTAssertNotEqual(result.home.points, result.away.points)
            for side in [result.home, result.away] {
                XCTAssertEqual(side.points, side.players.reduce(0) { $0 + $1.points })
                XCTAssertEqual(side.minutes, 240 + (side.periods.count - 4) * 25)
                XCTAssertLessThanOrEqual(side.made, side.attempted)
            }
        }
    }

    func testDayReportConferenceRankMatchesLiveStandings() throws {
        var league = try season()
        for _ in 0..<8 {
            let report = try league.simulateNextDay()
            XCTAssertEqual(report.conferenceRank, league.conferenceRank(of: league.userTeamID))
        }
    }

    func testSimulateSeasonAndStandings() throws {
        var league = try season()
        let lastDay = league.lastDay
        let result = try league.simulate(through: lastDay)
        XCTAssertEqual(league.results.count, 1_230)
        let nextKnownPostseasonFixture = league.upcomingPostseasonGames(limit: 512)
            .filter { $0.fixture.includes(league.userTeamID) }
            .min {
                $0.fixture.day == $1.fixture.day
                    ? $0.fixture.id < $1.fixture.id
                    : $0.fixture.day < $1.fixture.day
            }?.fixture
        XCTAssertEqual(league.nextFixture?.id, nextKnownPostseasonFixture?.id)
        XCTAssertEqual(league.userResults.count, 82)
        XCTAssertEqual(result, league.userResults.last)
        XCTAssertTrue(league.records.values.allSatisfy { $0.wins + $0.losses == 82 })
        XCTAssertEqual(league.records.values.reduce(0) { $0 + $1.wins }, 1_230)
        for conference: Conference in [.east, .west] {
            let rates = league.standings(conference).map(\.winRate)
            XCTAssertEqual(rates.count, 15)
            XCTAssertEqual(rates, rates.sorted(by: >))
        }
        XCTAssertEqual(league.day, lastDay + 1)
        XCTAssertThrowsError(try league.simulate(through: league.yearLastDay + 1)) {
            XCTAssertEqual($0 as? GameError, .seasonFinished)
        }
    }

    func testUserScheduleSkipsEmptyDaysAndSimulationReturnsNil() throws {
        var league = try season()
        let teamDays = league.calendar.enumerated().compactMap { day, games in
            games.contains { $0.includes(league.userTeamID) } ? day : nil
        }
        let gap = try XCTUnwrap(zip(teamDays, teamDays.dropFirst()).first { $0.1 - $0.0 > 1 })
        XCTAssertEqual(league.nextGameDay(for: league.userTeamID), teamDays.first)
        XCTAssertEqual(league.gameDay(ofNext: 1, for: league.userTeamID), teamDays.first)
        XCTAssertNil(league.gameDay(ofNext: 0, for: league.userTeamID))
        XCTAssertEqual(league.upcoming(limit: 1).first?.day, teamDays.first)
        _ = try league.simulate(through: gap.0)
        let noGameResult = try league.simulate(through: gap.1 - 1)
        XCTAssertNil(noGameResult)
        XCTAssertEqual(league.day, gap.1)
        XCTAssertEqual(try league.simulate(through: gap.1)?.fixture.day, gap.1)
    }

    func testTradeChecksBothSidesAndAppliesAcceptedOffer() throws {
        var league = try season()
        let fair = TradeOffer(partnerID: 26, outgoingIDs: [3, 4], incomingIDs: [431, 435])
        let evaluation = try league.evaluate(fair)
        XCTAssertTrue(evaluation.salaryMatches)
        XCTAssertNil(evaluation.problem)
        XCTAssertEqual(evaluation.netSalary, 397_681)
        XCTAssertGreaterThan(evaluation.acceptance, 0)
        XCTAssertThrowsError(try league.evaluate(
            TradeOffer(partnerID: 26, outgoingIDs: [], incomingIDs: [])
        )) {
            XCTAssertEqual($0 as? GameError, .invalidTrade)
            XCTAssertEqual(($0 as? GameError)?.errorDescription, "请选择双方各至少一名球员。")
        }
        XCTAssertThrowsError(try league.evaluate(TradeOffer(partnerID: 26, outgoingIDs: [429], incomingIDs: [3])))
        var accepted = false
        for day in 0..<12 {
            accepted = try league.submit(fair)
            if accepted { break }
            try league.simulate(through: day)
        }
        XCTAssertTrue(accepted)
        XCTAssertTrue(league.roster(1).contains { $0.id == 431 })
        XCTAssertTrue(league.roster(26).contains { $0.id == 3 })
        XCTAssertTrue(league.validRotation(league.rotation(1), for: 1))
        XCTAssertTrue(league.validRotation(league.rotation(26), for: 26))
    }

    func testStoreReloadPreservesFutureSimulation() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("save.json")
        let firstStore = GameStore(url: url)
        let played = try await firstStore.simulate(through: 2)
        let newStore = GameStore(url: url)
        let loaded = try await newStore.load()
        XCTAssertEqual(loaded.day, 3)
        XCTAssertEqual(loaded.results, played.season.results)
        let continued = try await newStore.simulate(through: 3)
        var reference = try season()
        _ = try reference.simulate(through: 3)
        XCTAssertEqual(continued.season.results, reference.results)
    }

    func testBadSaveIsNotOverwritten() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let bytes = Data("corrupt".utf8)
        try bytes.write(to: url)
        do {
            _ = try await GameStore(url: url).load()
            XCTFail("A corrupt save must not open as a new season")
        } catch {
            XCTAssertEqual(try Data(contentsOf: url), bytes)
        }
    }

    func testVersionThreeSaveIsUnsupported() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(#"{"version":3}"#.utf8).write(to: url)
        do {
            _ = try await GameStore(url: url).load()
            XCTFail("Version 3 saves must be rejected")
        } catch {
            XCTAssertEqual(error as? GameError, .unsupportedSave)
        }
    }
}
