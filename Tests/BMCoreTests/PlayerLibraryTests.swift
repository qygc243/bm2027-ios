import XCTest
@testable import BMCore

final class PlayerLibraryTests: XCTestCase {
    func testLockedDraftCannotBeBypassedByRosterMove() throws {
        var season = try Season(roster: .bundled())
        let prospect = try XCTUnwrap(season.draftProspects.first)
        let order = season.teams.map(\.id)
        season.draftState?.createPicks(order: order)
        XCTAssertNil(season.draftImportPreview(.historical(1984)))
        XCTAssertThrowsError(try season.replaceDraftClass(with: .historical(1984))) {
            XCTAssertEqual($0 as? GameError, .draftLocked)
        }
        XCTAssertThrowsError(try season.godMovePlayer(prospect.id, toTeamID: 1))
        XCTAssertTrue(season.pendingProspectIDs.contains(prospect.id))
        season.draftState?.finished = true
        try season.godMovePlayer(prospect.id, toTeamID: 1)
        XCTAssertTrue(season.roster(1).contains { $0.id == prospect.id })
        XCTAssertTrue(season.draftProspects.contains { $0.id == prospect.id })
    }

    func testLegacyProspectAliasRepairDoesNotRemoveRosteredPlayer() throws {
        var season = try Season(roster: .bundled(), startYear: 2026)
        let player = try XCTUnwrap(season.roster(1).first)
        let duplicate = try XCTUnwrap(season.draftProspects.first)
        let index = try XCTUnwrap(season.players.firstIndex { $0.id == duplicate.id })
        season.players[index].englishName = player.englishName.uppercased().replacingOccurrences(of: " ", with: " ")
        season.players[index].draft = 202600
        season.toggleWatchlist(duplicate.id)
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(season)) as? [String: Any])
        legacy.removeValue(forKey: "historicalProspectIDs")
        let repaired = try JSONDecoder().decode(Season.self, from: JSONSerialization.data(withJSONObject: legacy))
        XCTAssertEqual(repaired.draftProspects.count, 75)
        XCTAssertFalse(repaired.watchlist.contains(duplicate.id))
        XCTAssertFalse(repaired.players.contains { $0.id == duplicate.id })
        XCTAssertTrue(repaired.roster(1).contains { $0.id == player.id })
        XCTAssertTrue(repaired.draftProspects.allSatisfy { $0.draft == 202700 })
    }

    func testRegenerationKeepsHistoricalPlayersButNotRandomReferences() throws {
        var season = try Season(roster: EraScenarioCatalog.roster(for: "1996"),
                                options: .init(scenarioID: "1996", autoHistoricalDrafts: true))
        let duncan = try XCTUnwrap(season.draftProspects.first { $0.name.contains("邓肯") })
        let random = try XCTUnwrap(season.draftProspects.first { !season.historicalProspectIDs.contains($0.id) })
        XCTAssertNil(LibraryPlayer.fromPlayer(random).imageID)
        season.toggleWatchlist(duncan.id)
        season.toggleWatchlist(random.id)
        season = try JSONDecoder().decode(Season.self, from: JSONEncoder().encode(season))
        season.regenerateDraftClassKeepingCustom()
        XCTAssertEqual(season.watchlist, [duncan.id])
        XCTAssertTrue(season.draftProspects.contains { $0.id == duncan.id })
        XCTAssertFalse(season.players.contains { $0.id == random.id })
        XCTAssertNil(season.openingSkills[random.id])
        XCTAssertGreaterThanOrEqual(season.draftProspects.count, 75)
    }

    func testPreviewRepeatImportAndDeduplication() throws {
        var season = try Season(roster: EraScenarioCatalog.roster(for: "2026"), options: .init(scenarioID: "2026"))
        let original = season.draftProspects
        XCTAssertTrue(original.allSatisfy { $0.draft == 202700 })
        let plan = try XCTUnwrap(season.draftImportPreview(.historical(2026)))
        XCTAssertGreaterThanOrEqual(plan.skipped, 3)
        XCTAssertEqual(plan.filler + plan.added, 75)
        XCTAssertEqual(try season.replaceDraftClass(with: .historical(2026)), plan)
        XCTAssertEqual(try season.replaceDraftClass(with: .historical(2026)), plan)
        XCTAssertEqual(season.historicalProspectIDs.count, plan.added)
        XCTAssertEqual(season.draftProspects.count, 75)
        season.regenerateDraftClassKeepingCustom()
        XCTAssertEqual(season.draftProspects.count, 75)
        let ids = Set(season.draftProspects.map(\.id))
        let rosterKeys = Set(season.players.filter { !ids.contains($0.id) }.flatMap(\.identityKeys))
        XCTAssertTrue(season.draftProspects.allSatisfy { rosterKeys.isDisjoint(with: $0.identityKeys) })
        XCTAssertEqual(Set(season.players.map(\.id)).count, season.players.count)
    }

    func testBatchReplacementOnlyChangesThisSlotAndDraft() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("season.json")
        let store = GameStore(url: url)
        let options = NewLeagueOptions(scenarioID: "1996", autoHistoricalDrafts: true, seed: 1996)
        let original = try await store.startNewLeague(options: options).season
        let second = GameStore(url: url, slot: .second)
        _ = try await second.startNewLeague(options: options)
        let duncan = try XCTUnwrap(original.draftProspects.first { $0.name.contains("邓肯") })
        var custom = LibraryPlayer.preset(.superRookie)
        custom.name = "自建测试新秀"
        let library = try await store.saveCustomLibraryPlayer(custom)
        let before = try await store.addLibraryPlayer(custom, to: .draftClass)
        XCTAssertEqual(before.draftProspects.count, original.draftProspects.count + 1)
        XCTAssertTrue(before.draftReplacementConflicts.isDisjoint(with: custom.identityKeys))
        let (replaced, result) = try await store.replaceDraftClass(with: .historical(2003))
        XCTAssertEqual(result.removed, before.draftProspects.count)
        XCTAssertEqual(replaced.draftProspects.count, result.added + result.filler)
        XCTAssertTrue(replaced.draftProspects.contains { $0.name.contains("詹姆斯") })
        XCTAssertFalse(replaced.players.contains { $0.id == duncan.id || $0.name == custom.name })
        XCTAssertTrue(before.pendingProspectIDs.isDisjoint(with: replaced.pendingProspectIDs))
        XCTAssertEqual(before.freeAgents.map(\.id), replaced.freeAgents.map(\.id))
        let reloaded = try await GameStore(url: url).load()
        XCTAssertEqual(reloaded.draftProspects.map(\.name), replaced.draftProspects.map(\.name))
        let other = try await GameStore(url: url, slot: .second).load()
        XCTAssertEqual(other.draftProspects.map(\.name), original.draftProspects.map(\.name))
        let next = try Season(rollingOver: reloaded)
        XCTAssertTrue(next.autoHistoricalDrafts)
        XCTAssertTrue(next.draftProspects.contains { $0.englishName == "Dirk Nowitzki" })
        XCTAssertTrue(next.customProspectIDs.isEmpty)
        let fresh = try await store.startNewLeague(options: options).season
        XCTAssertEqual(fresh.draftProspects.map(\.name), original.draftProspects.map(\.name))
        let savedLibrary = try await store.loadCustomLibrary()
        XCTAssertEqual(savedLibrary, library)
    }

    func testMultiPickCanReselectProspectsAndNeverClearsOnEmptyImport() throws {
        var season = try Season(roster: .bundled())
        var item = LibraryPlayer.preset(.superRookie)
        item.name = "重选新秀"
        let old = try season.addLibraryPlayer(item, to: .draftClass)
        season.toggleWatchlist(old.id)
        let rostered = LibraryPlayer.fromPlayer(try XCTUnwrap(season.roster(1).first))
        let original = season.draftProspects
        for source in [DraftClassSource.library([]), .library([rostered]), .historical(0)] {
            XCTAssertEqual(try season.replaceDraftClass(with: source).added, 0)
            XCTAssertEqual(season.draftProspects.map(\.id), original.map(\.id))
        }
        let source = DraftClassSource.library([item, item, rostered])
        let preview = try XCTUnwrap(season.draftImportPreview(source))
        XCTAssertEqual(preview.skipped, 2)
        XCTAssertEqual(preview.added, 1)
        XCTAssertEqual(season.draftProspects.map(\.id), original.map(\.id))
        XCTAssertEqual(try season.replaceDraftClass(with: source), preview)
        XCTAssertEqual(season.draftProspects.count, 75)
        XCTAssertEqual(season.draftProspects.filter { $0.name == item.name }.count, 1)
        XCTAssertTrue(season.historicalProspectIDs.isEmpty)
        XCTAssertEqual(season.customProspectIDs.count, 1)
        XCTAssertFalse(season.watchlist.contains(old.id))
        XCTAssertNil(season.openingSkills[old.id])
        XCTAssertNil(season.openingRatings[old.id])
        XCTAssertTrue(Set(original.map(\.id)).isDisjoint(with: season.players.map(\.id)))
    }

    func testRenameAndImportUseAliasesAndKeepTendencies() throws {
        var season = try Season(roster: .bundled())
        var custom = LibraryPlayer.preset(.superRookie)
        custom.name = "测试·球员"
        custom.englishName = "Test-Player"
        custom.skills.insideTendency = 27
        custom.skills.outsideTendency = 31
        custom.skills.midRangeTendency = 33
        let added = try season.addLibraryPlayer(custom, to: .team(1))
        XCTAssertEqual([added.insideTendency, added.outsideTendency, added.midRangeTendency], [27, 31, 33])
        custom.name = "其他名字"
        custom.englishName = "TEST Player"
        XCTAssertThrowsError(try season.addLibraryPlayer(custom, to: .draftClass))
        let other = try XCTUnwrap(season.roster(2).first)
        var edit = PlayerEdit(other)
        edit.name = "测试-球员"
        XCTAssertThrowsError(try season.editPlayer(other.id, edit))
        XCTAssertEqual(season.players.first { $0.id == other.id }?.name, other.name)
    }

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
        let loaded = try await store.loadCustomLibrary()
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

        // 4. Import 1984 historical draft class replacing the entire current class
        let preExistingNames = Set(season.players.filter { !$0.retired && !season.draftProspects.map(\.id).contains($0.id) }.map(\.name))
        let (afterImport, result) = try await store.replaceDraftClass(with: .historical(1984))
        XCTAssertGreaterThan(result.added, 20)
        XCTAssertTrue(afterImport.draftProspects.contains(where: { $0.name.contains("乔丹") }))
        // Zero duplicate names among imported prospects and zero overlap with existing roster/FA players
        let prospectNames = afterImport.draftProspects.map(\.name)
        XCTAssertEqual(prospectNames.count, Set(prospectNames).count)
        XCTAssertTrue(Set(prospectNames).isDisjoint(with: preExistingNames))
    }
}
