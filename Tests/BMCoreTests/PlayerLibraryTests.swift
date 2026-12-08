import XCTest
@testable import BMCore

final class PlayerLibraryTests: XCTestCase {
    func testBuiltInPacksAndHistoricalDraftsLoad() {
        XCTAssertEqual(BuiltInPlayerPacks.players(in: .hof).count, 83)
        XCTAssertEqual(BuiltInPlayerPacks.players(in: .slamDunk).count, 74)
        XCTAssertEqual(BuiltInPlayerPacks.players(in: .kuroko).count, 44)
        XCTAssertEqual(BuiltInPlayerPacks.players(in: .fireball).count, 25)
        XCTAssertEqual(HistoricalDraftCatalog.allClasses.count, 80)

        let class1984 = HistoricalDraftCatalog.draftClass(for: 1984)
        XCTAssertNotNil(class1984)
        XCTAssertTrue(class1984?.players.contains(where: { $0.name.contains("乔丹") }) == true)
    }

    func testCustomLibraryPersistsAcrossNewLeagueSaves() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bm-lib-test-\(UUID().uuidString)")
        let store = GameStore(url: dir.appendingPathComponent("season-v1.json"))
        _ = try await store.startNewLeague(options: NewLeagueOptions(userTeamID: 1))

        let custom = LibraryPlayer(
            name: "测试自建控卫",
            position: .pointGuard,
            age: 19,
            potential: 11,
            skills: PlayerSkills(passing: 88, rebounding: 65, perimeter: 86, interior: 80, midRange: 84, physique: 82, block: 55, steal: 85, insideTendency: 80, outsideTendency: 86, midRangeTendency: 84)
        )
        let saved = try await store.saveCustomLibraryPlayer(custom)
        XCTAssertEqual(saved.count, 1)

        // Start a completely new save with another team — custom library MUST remain intact
        _ = try await store.startNewLeague(options: NewLeagueOptions(userTeamID: 14))
        let loaded = await store.loadCustomLibrary()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.name, "测试自建控卫")
    }

    func testGodMoveAndDeduplicationAndHistoricalDraftImport() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bm-god-test-\(UUID().uuidString)")
        let store = GameStore(url: dir.appendingPathComponent("season-v1.json"))
        var season = try await store.startNewLeague(options: NewLeagueOptions(userTeamID: 1)).season

        // 1. Add Sakuragi from Slam Dunk pack to team 1
        let sakuragi = try XCTUnwrap(BuiltInPlayerPacks.players(in: .slamDunk).first(where: { $0.name.contains("樱木") }))
        XCTAssertNotNil(sakuragi.imageID)
        season = try await store.addLibraryPlayer(sakuragi, to: .team(1))
        XCTAssertTrue(season.roster(1).contains(where: { $0.name == sakuragi.name }))

        // Adding same player again MUST fail with duplicatePlayerName
        do {
            _ = try await store.addLibraryPlayer(sakuragi, to: .team(2))
            XCTFail("Expected duplicatePlayerName error")
        } catch let err as GameError {
            XCTAssertEqual(err, .duplicatePlayerName(sakuragi.name))
        }

        // 2. God-move Sakuragi from team 1 -> team 2: MUST be removed from team 1 with zero duplicates
        let sakuragiID = try XCTUnwrap(season.roster(1).first(where: { $0.name == sakuragi.name })?.id)
        season = try await store.godMovePlayer(sakuragiID, toTeamID: 2)
        XCTAssertFalse(season.roster(1).contains(where: { $0.id == sakuragiID }))
        XCTAssertTrue(season.roster(2).contains(where: { $0.id == sakuragiID }))
        XCTAssertEqual(season.players.filter { $0.name == sakuragi.name && !$0.retired }.count, 1)

        // 3. Waive to free agency -> teamID == 0
        season = try await store.godMovePlayer(sakuragiID, toTeamID: 0)
        XCTAssertFalse(season.roster(2).contains(where: { $0.id == sakuragiID }))
        XCTAssertEqual(season.players.first(where: { $0.id == sakuragiID })?.teamID, 0)

        // 4. Import 1984 historical draft class replacing random prospects
        let preExistingNames = Set(season.players.filter { !$0.retired && !season.draftProspects.map(\.id).contains($0.id) }.map(\.name))
        let (afterImport, addedCount) = try await store.importHistoricalDraftClass(year: 1984, replaceExistingRandom: true)
        XCTAssertGreaterThan(addedCount, 20)
        XCTAssertTrue(afterImport.draftProspects.contains(where: { $0.name.contains("乔丹") }))
        // Zero duplicate names among imported prospects and zero overlap with existing roster/FA players
        let prospectNames = afterImport.draftProspects.map(\.name)
        XCTAssertEqual(prospectNames.count, Set(prospectNames).count)
        XCTAssertTrue(Set(prospectNames).isDisjoint(with: preExistingNames))
    }
}
