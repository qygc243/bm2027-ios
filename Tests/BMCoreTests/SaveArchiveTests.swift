import Foundation
import XCTest
@testable import BMCore

final class SaveArchiveTests: XCTestCase {
    private func makeStore() -> (GameStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = dir.appendingPathComponent("season-v1.json")
        return (GameStore(url: url), dir)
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
