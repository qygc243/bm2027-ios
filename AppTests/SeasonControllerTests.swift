import XCTest
@testable import BM2027

final class SeasonControllerTests: XCTestCase {
    @MainActor
    func testAvatarMigrationAndIsolationAcrossSaves() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let first = GameController(saveURL: dir.appendingPathComponent("first.json"))
        let second = GameController(saveURL: dir.appendingPathComponent("second.json"))
        await first.load()
        await second.load()
        let id = try XCTUnwrap(first.season?.players.first?.id)
        let manifest = dir.appendingPathComponent("avatars.json")
        try JSONEncoder().encode([String(id): AvatarReference.card(42)]).write(to: manifest)
        let avatars = AvatarStore(root: dir)
        avatars.bindSeason(first.season)
        XCTAssertEqual(avatars.reference(for: id), .card(42))
        avatars.bindSeason(second.season)
        XCTAssertNil(avatars.reference(for: id))
        try avatars.set(.custom("second.png"), for: id)
        let restored = AvatarStore(root: dir)
        restored.bindSeason(first.season)
        XCTAssertEqual(restored.reference(for: id), .card(42))
        restored.bindSeason(second.season)
        XCTAssertEqual(restored.reference(for: id), .custom("second.png"))
    }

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
