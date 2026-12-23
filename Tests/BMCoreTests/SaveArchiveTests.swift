import Foundation
import XCTest
@testable import BMCore

final class SaveArchiveTests: XCTestCase {
    func testFirstLaunchMatchesDefaultScenarioAndDraftYear() async throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let season = try await store.load()
        let scenario = EraScenarioCatalog.scenario(id: EraScenarioCatalog.defaultScenarioID)
        let roster = try EraScenarioCatalog.roster(for: scenario.id)
        XCTAssertEqual(season.leagueCalendar.startYear, scenario.startYear)
        XCTAssertEqual(season.salaryCap, NewLeagueOptions.defaultSalaryCap)
        let pending = season.pendingProspectIDs
        XCTAssertEqual(season.players.filter { !pending.contains($0.id) }.map(\.id), roster.players.map(\.id))
        XCTAssertTrue(season.draftProspects.contains { $0.name == "卡梅伦·布泽尔" })
    }

    func testSlotsPreserveLegacySaveAndSeparateJournalsAndBackups() async throws {
        let (original, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("season-v1.json")
        let old = try await original.load()
        let snapshot = try await original.createSnapshot(title: "旧档")
        let custom = LibraryPlayer.fromPlayer(try XCTUnwrap(old.players.first))
        try await original.saveCustomLibraryPlayer(custom)
        _ = try await original.simulateNextDay()
        let second = GameStore(url: url, slot: .second)
        let third = GameStore(url: url, slot: .third)
        let empty = await second.slotInfo()
        XCTAssertEqual(empty.state, .empty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: SaveSlot.second.file(relativeTo: url).path))
        _ = try await second.writeSlot(.newLeague(.init(userTeamID: 2)), replacing: empty)
        _ = try await second.simulateNextDay()
        _ = try await second.simulateNextDay()
        let library = try await second.loadCustomLibrary()
        XCTAssertEqual(library.map(\.id), [custom.id])
        let copy = try await second.exportSaveData()
        _ = try await third.writeSlot(.imported(copy), replacing: third.slotInfo())
        try await third.rememberSlot()
        XCTAssertEqual(GameStore.lastSlot(at: url), .third)
        _ = try await third.switchUserTeam(to: 3)
        let previews = try await third.listSnapshots()
        XCTAssertTrue(previews.isEmpty)
        for (slot, expectedTeam, day) in [(SaveSlot.first, old.userTeamID, 1), (.second, 2, 2), (.third, 3, 2)] {
            let restarted = GameStore(url: url, slot: slot)
            let current = try await restarted.loadLeague(createIfMissing: false)
            XCTAssertEqual(current.season.userTeamID, expectedTeam)
            XCTAssertEqual(current.season.day, day)
        }
        let first = GameStore(url: url)
        let backups = try await first.listSnapshots()
        XCTAssertEqual(backups.map(\.id), [snapshot.id])
        let prior = await third.slotInfo()
        _ = try await third.writeSlot(.newLeague(.init(userTeamID: 4)), replacing: prior)
        let thirdBackups = try await third.listSnapshots()
        XCTAssertEqual(thirdBackups.map(\.preview.teamID), [3])
        let restored = try await third.loadSnapshot(id: XCTUnwrap(thirdBackups.first).id)
        XCTAssertEqual(restored.season.userTeamID, 3)
    }

    func testSlotRejectsStaleSelectionUnreadableFileAndFailedBackup() async throws {
        let (_, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("season-v1.json")
        let target = GameStore(url: url, slot: .second)
        let empty = await target.slotInfo()
        _ = try await target.writeSlot(.newLeague(.init(userTeamID: 2)), replacing: empty)
        do {
            _ = try await target.writeSlot(.newLeague(.init(userTeamID: 3)), replacing: empty)
            XCTFail("Must not replace a slot shown as empty")
        } catch {}
        try Data("invalid".utf8).write(to: dir.appendingPathComponent("snapshots-2"))
        do {
            _ = try await target.writeSlot(.newLeague(.init(userTeamID: 3)), replacing: target.slotInfo())
            XCTFail("Backup failure must prevent replacement")
        } catch {}
        let restored = try await GameStore(url: url, slot: .second).load()
        XCTAssertEqual(restored.userTeamID, 2)
        let damaged = Data("broken".utf8)
        try damaged.write(to: url)
        let first = GameStore(url: url)
        let info = await first.slotInfo()
        XCTAssertEqual(info.state, .unreadable)
        do {
            _ = try await first.writeSlot(.newLeague(.init()), replacing: info)
            XCTFail("Do not overwrite unreadable data")
        } catch {}
        XCTAssertEqual(try Data(contentsOf: url), damaged)
    }

    private func makeStore() -> (GameStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = dir.appendingPathComponent("season-v1.json")
        return (GameStore(url: url), dir)
    }

    func testLegacyInterruptedAdvanceUsesOriginalPossessionRules() async throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("season-v1.json")
        let journal = url.appendingPathExtension("advance")
        var legacy = try await store.startNewLeague(options: .init(seed: 9)).season
        for _ in 0..<3 {
            _ = try await store.simulateNextDay()
            _ = try legacy.simulateNextDay(possessionRule: .alternating)
        }
        let current = try await store.load()
        XCTAssertNotEqual(current.results, legacy.results)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: journal)) as? [String: Any])
        object.removeValue(forKey: "possessionRule")
        try JSONSerialization.data(withJSONObject: object).write(to: journal)
        let restored = try await GameStore(url: url).load()
        XCTAssertEqual(restored.results, legacy.results)
        XCTAssertEqual(restored.random.state, legacy.random.state)
    }

    func testInterruptedAdvanceAndStaleJournal() async throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("season-v1.json")
        let journal = url.appendingPathExtension("advance")
        for _ in 0..<12 { _ = try await store.simulateNextDay() }
        let interrupted = try await store.load()
        let oldJournal = try Data(contentsOf: journal)
        let restarted = GameStore(url: url)
        let restored = try await restarted.load()
        XCTAssertEqual(restored.day, 12)
        XCTAssertEqual(restored.results, interrupted.results)
        XCTAssertEqual(restored.avatarNamespace, interrupted.avatarNamespace)
        let new = try await restarted.startNewLeague(options: .init(seed: 17))
        XCTAssertNotEqual(new.season.avatarNamespace, restored.avatarNamespace)
        try oldJournal.write(to: journal)
        let fresh = try await GameStore(url: url).load()
        XCTAssertEqual(fresh.day, 0)
        XCTAssertEqual(fresh.avatarNamespace, new.season.avatarNamespace)
    }

    func testFailedWriteAfterBackupKeepsOriginalLeague() async throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("season-v1.json")
        let source = try await store.exportSaveData()
        _ = try await store.switchUserTeam(to: 2)
        try FileManager.default.removeItem(at: url)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        do {
            _ = try await store.importSaveData(source, backupTitle: "导入前")
            XCTFail("Expected directory to reject atomic file replacement")
        } catch {}
        let retained = try await store.load()
        XCTAssertEqual(retained.userTeamID, 2)
        let backups = try await store.listSnapshots()
        let backup = try XCTUnwrap(backups.first)
        XCTAssertEqual(backup.preview.teamID, 2)
        try FileManager.default.removeItem(at: url)
        let restored = try await GameStore(url: url).loadSnapshot(id: backup.id)
        XCTAssertEqual(restored.season.userTeamID, 2)
    }

    func testLocalReplayStorageAndPortableJSON() async throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        for _ in 0..<35 { _ = try await store.simulateNextDay() }
        let saved = try await store.save()
        let exported = try await store.exportSaveData()
        XCTAssertEqual(exported.first, UInt8(ascii: "{"))
        let snap = try await store.createSnapshot(title: "回放")
        #if canImport(Compression)
        XCTAssertLessThan(snap.preview.byteCount, exported.count / 2)
        #endif
        let cold = GameStore(url: dir.appendingPathComponent("season-v1.json"))
        let loaded = try await cold.load()
        XCTAssertEqual(loaded.results, saved.results)
        let restored = try await cold.loadSnapshot(id: snap.id)
        XCTAssertEqual(restored.season.results, saved.results)
    }

    func testExportInspectAndImportRoundTrip() async throws {
        let (storeA, dirA) = makeStore()
        let (storeB, dirB) = makeStore()
        defer {
            try? FileManager.default.removeItem(at: dirA)
            try? FileManager.default.removeItem(at: dirB)
        }

        _ = try await storeA.startNewLeague(
            options: NewLeagueOptions(userTeamID: 24, difficulty: .manager, initialSalaryCap: 168_000_000, seed: 777)
        )
        let exported = try await storeA.exportSaveData()
        let preview = try await storeB.inspectSaveData(exported)

        XCTAssertEqual(preview.version, 5)
        XCTAssertEqual(preview.teamID, 24)
        XCTAssertEqual(preview.difficulty, .manager)
        XCTAssertEqual(preview.salaryCap, 168_000_000, accuracy: 2_000)
        XCTAssertGreaterThan(preview.byteCount, 1024)

        // Start a different league in storeB, then import A with automatic backup
        _ = try await storeB.startNewLeague(options: NewLeagueOptions(userTeamID: 1, difficulty: .casual, seed: 111))
        let imported = try await storeB.importSaveData(exported, backupTitle: "导入前备份")
        XCTAssertEqual(imported.season.userTeamID, 24)
        XCTAssertEqual(imported.season.difficulty, .manager)

        let snaps = try await storeB.listSnapshots()
        XCTAssertEqual(snaps.count, 1)
        XCTAssertEqual(snaps[0].title, "导入前备份")
        XCTAssertEqual(snaps[0].preview.teamID, 1)
    }

    func testInspectRejectsCorruptOrUnsupportedData() async throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let badJSON = Data("not json".utf8)
        do {
            _ = try await store.inspectSaveData(badJSON)
            XCTFail("Expected corrupt data to throw")
        } catch {}

        let futureVersion = Data("{\"version\":99}".utf8)
        do {
            _ = try await store.inspectSaveData(futureVersion)
            XCTFail("Expected unsupported version to throw")
        } catch let err as GameError {
            XCTAssertEqual(err, .unsupportedSave)
        }
    }

    func testSnapshotsCapAtFiveLoadAndDelete() async throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        _ = try await store.startNewLeague(options: NewLeagueOptions(userTeamID: 1, difficulty: .standard, seed: 2027))
        let snap1 = try await store.createSnapshot(title: "快照 1")
        _ = try await store.switchUserTeam(to: 2)
        for i in 2...6 {
            _ = try await store.createSnapshot(title: "快照 \(i)")
        }

        let listed = try await store.listSnapshots()
        XCTAssertEqual(listed.count, GameStore.maxSnapshots)
        XCTAssertFalse(listed.contains(where: { $0.id == snap1.id }))

        let target = try XCTUnwrap(listed.last)
        let loaded = try await store.loadSnapshot(id: target.id)
        XCTAssertEqual(loaded.season.userTeamID, target.preview.teamID)

        try await store.deleteSnapshot(id: target.id)
        let afterDelete = try await store.listSnapshots()
        XCTAssertEqual(afterDelete.count, GameStore.maxSnapshots - 1)
    }
}
