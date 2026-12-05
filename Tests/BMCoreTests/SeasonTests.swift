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
        XCTAssertEqual(league.players.count, 1191)
        XCTAssertEqual(league.roster(1).first { $0.englishName == "Jaylen Brown" }?.rating, 90)
        XCTAssertEqual(league.calendar.count, 82)
        let all = league.calendar.flatMap { $0 }
        XCTAssertEqual(Set(all.map(\.id)).count, 1_230)
        for team in league.teams {
            XCTAssertEqual(all.filter { $0.homeID == team.id }.count, 41)
            XCTAssertEqual(all.filter { $0.awayID == team.id }.count, 41)
            XCTAssertTrue(league.calendar.allSatisfy { $0.filter { $0.includes(team.id) }.count == 1 })
            XCTAssertTrue(league.validRotation(league.rotation(team.id), for: team.id))
        }
    }

    func testRotationValidationAndSubstitution() throws {
        var league = try season()
        var rotation = league.rotation(1)
        rotation[0].minutes += 1
        XCTAssertThrowsError(try league.setRotation(rotation, for: 1)) {
            XCTAssertEqual($0 as? GameError, .invalidRotation)
        }
        rotation[1].minutes -= 1
        let extra = try XCTUnwrap(league.roster(1).first { !rotation.map(\.id).contains($0.id) })
        rotation[5] = RotationSlot(playerID: extra.id, position: extra.position,
                                   minutes: rotation[5].minutes, starter: false)
        try league.setRotation(rotation, for: 1)
        let match = try league.simulate(through: 0)
        let user = match.home.teamID == 1 ? match.home : match.away
        XCTAssertTrue(user.players.contains { $0.playerID == extra.id })
    }

    func testDeterministicResultsAndCorrectAccounting() throws {
        var first = try season()
        var second = try season()
        try first.simulate(through: 3)
        try second.simulate(through: 3)
        XCTAssertEqual(first.results, second.results)
        XCTAssertEqual(first.day, 4)
        XCTAssertEqual(first.results.count, 60)
        XCTAssertEqual(first.records.values.reduce(0) { $0 + $1.wins }, 60)
        XCTAssertEqual(first.records.values.reduce(0) { $0 + $1.losses }, 60)
        for result in first.results {
            XCTAssertNotEqual(result.home.points, result.away.points)
            for side in [result.home, result.away] {
                XCTAssertEqual(side.points, side.players.reduce(0) { $0 + $1.points })
                XCTAssertEqual(side.minutes, 240 + (side.periods.count - 4) * 25)
                XCTAssertLessThanOrEqual(side.made, side.attempted)
            }
        }
    }

    func testSimulateSeasonAndStandings() throws {
        var league = try season()
        let result = try league.simulate(through: 81)
        XCTAssertEqual(result.fixture.day, 81)
        XCTAssertEqual(league.results.count, 1_230)
        XCTAssertNil(league.nextFixture)
        XCTAssertEqual(league.userResults.count, 82)
        for conference: Conference in [.east, .west] {
            let rates = league.standings(conference).map(\.winRate)
            XCTAssertEqual(rates.count, 15)
            XCTAssertEqual(rates, rates.sorted(by: >))
        }
        XCTAssertThrowsError(try league.simulate(through: 82))
    }

    func testTradeChecksBothSidesAndAppliesAcceptedOffer() throws {
        var league = try season()
        let fair = TradeOffer(partnerID: 26, outgoingIDs: [3, 4], incomingIDs: [431, 435])
        let evaluation = try league.evaluate(fair)
        XCTAssertTrue(evaluation.salaryMatches)
        XCTAssertEqual(evaluation.netSalary, 397_681)
        XCTAssertGreaterThan(evaluation.acceptance, 0)
        let unmatched = TradeOffer(partnerID: 26, outgoingIDs: [8], incomingIDs: [429])
        XCTAssertEqual(try league.evaluate(unmatched).acceptance, 0)
        XCTAssertThrowsError(try league.submit(unmatched)) { XCTAssertEqual($0 as? GameError, .salaryMismatch) }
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
        XCTAssertEqual(loaded.results, played.results)
        let continued = try await newStore.simulate(through: 3)
        var reference = try season()
        try reference.simulate(through: 3)
        XCTAssertEqual(continued.results, reference.results)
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
}
