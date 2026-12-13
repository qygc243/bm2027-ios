import Foundation
import XCTest
@testable import BMCore

final class SaveArchiveTests: XCTestCase {
    private func makeStore() -> (GameStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = dir.appendingPathComponent("season-v1.json")
        return (GameStore(url: url), dir)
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
