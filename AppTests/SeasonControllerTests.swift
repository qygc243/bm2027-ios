import XCTest
@testable import BM2027

final class SeasonControllerTests: XCTestCase {
    @MainActor
    func testSingleRolloverRequestSettlesFinalDayAndPersists() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("career.json")
        let seed = GameController(saveURL: url)
        await seed.load()
        let initial = try XCTUnwrap(seed.season)
        var save = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var league = try XCTUnwrap(save["league"] as? [String: Any])
        var season = try XCTUnwrap(league["season"] as? [String: Any])
        // Isolate the end-of-offseason control flow from roster negotiations.
        season["renewalsFinished"] = true
        season["freeAgencyResolved"] = true
        season["freeAgencyReportPresented"] = true
        for offset in [6, 1, 0] {
            season["day"] = initial.yearLastDay - offset
            league["season"] = season
            save["league"] = league
            try JSONSerialization.data(withJSONObject: save).write(to: url)
            let game = GameController(saveURL: url)
            await game.load()
            await game.startNextSeason()
            if game.newSeasonGate { await game.confirmStartNextSeason() }
            if game.renewalGate != nil { await game.continueRenewalAdvance() }
            XCTAssertNil(game.message)
            XCTAssertNil(game.summary)
            let restarted = GameController(saveURL: url)
            await restarted.load()
            XCTAssertEqual(restarted.season?.leagueCalendar.startYear, initial.leagueCalendar.startYear + 1)
            XCTAssertEqual(restarted.season?.day, 0)
            XCTAssertEqual(restarted.archives.count, 1)
        }
    }
}
