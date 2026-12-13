import Foundation
import XCTest
@testable import BMCore

final class LeagueEditorTests: XCTestCase {
    func testDifficultyChangePreservesGrownCap() async throws {
        var season = try Season(roster: .bundled())
        season.salaryIndex = 2
        XCTAssertGreaterThan(season.salaryCap, NewLeagueOptions.maxSalaryCap)
        struct Save: Encodable {
            let version = 5
            let league: League
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = GameStore(url: dir.appendingPathComponent("league.json"))
        _ = try await store.importSaveData(JSONEncoder().encode(Save(league: League(season: season))))
        let updated = try await store.updateLeagueRules(difficulty: .manager)
        XCTAssertEqual(updated.salaryCap, season.salaryCap)
        XCTAssertEqual(updated.difficulty, .manager)
    }

    func testNewLeagueOptionsAppliesTeamDifficultyCapAndToggles() throws {
        let roster = try Roster.bundled()
        let options = NewLeagueOptions(
            userTeamID: 24,
            difficulty: .manager,
            initialSalaryCap: 180_000_000,
            injuriesEnabled: false,
            staminaEnabled: false,
            seed: 4242
        )
        let season = try Season(roster: roster, options: options)
        XCTAssertEqual(season.userTeamID, 24)
        XCTAssertEqual(season.difficulty, .manager)
        XCTAssertFalse(season.injuriesEnabled)
        XCTAssertFalse(season.staminaEnabled)
        XCTAssertEqual(season.salaryCap, 180_000_000, accuracy: 2_000)
        XCTAssertEqual(season.hardCap, SalaryRules.hardCap(for: season.salaryCap))
    }

    func testTeamEditResetAndTakeover() throws {
        var season = try Season(roster: .bundled(), userTeamID: 1, seed: 2027)
        let original = try XCTUnwrap(season.team(24))
        try season.updateTeam(
            TeamEditDraft(
                teamID: 24,
                city: "西雅图",
                name: "超音速",
                code: "sea",
                conference: .east
            )
        )
        let edited = try XCTUnwrap(season.team(24))
        XCTAssertEqual(edited.city, "西雅图")
        XCTAssertEqual(edited.name, "超音速")
        XCTAssertEqual(edited.code, "SEA")
        XCTAssertEqual(edited.conference, .east)

        try season.resetTeamToDefault(24)
        let restored = try XCTUnwrap(season.team(24))
        XCTAssertEqual(restored.city, original.city)
        XCTAssertEqual(restored.name, original.name)
        XCTAssertEqual(restored.code, original.code)
        XCTAssertEqual(restored.conference, original.conference)

        try season.switchUserTeam(to: 24)
        XCTAssertEqual(season.userTeamID, 24)
        XCTAssertTrue(season.validRotation(season.rotation(24), for: 24))
    }

    func testPayrollOverviewSortingAndCapAdjustment() throws {
        var season = try Season(roster: .bundled(), userTeamID: 1, seed: 2027)
        season.setSalaryCap(155_000_000)
        let byPayroll = season.leaguePayrollOverview(sort: .payroll, ascending: false)
        XCTAssertEqual(byPayroll.rows.count, 30)
        XCTAssertEqual(byPayroll.salaryCap, season.salaryCap)
        XCTAssertGreaterThanOrEqual(byPayroll.rows[0].payroll, byPayroll.rows[29].payroll)
        XCTAssertEqual(byPayroll.rows.filter(\.isUserTeam).count, 1)

        let byRoom = season.leaguePayrollOverview(sort: .capRoom, ascending: false)
        XCTAssertGreaterThanOrEqual(byRoom.rows[0].capRoom, byRoom.rows[29].capRoom)
    }

    func testLegacySeasonDecodesDefaultDifficulty() throws {
        let season = try Season(roster: .bundled(), userTeamID: 1, seed: 2027)
        let data = try JSONEncoder().encode(season)
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        obj.removeValue(forKey: "difficulty")
        let legacyData = try JSONSerialization.data(withJSONObject: obj)
        let decoded = try JSONDecoder().decode(Season.self, from: legacyData)
        XCTAssertEqual(decoded.difficulty, .standard)
    }

    func testGameStorePersistsNewLeagueAndTeamEdits() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = dir.appendingPathComponent("save.json")
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = GameStore(url: url)
        let league = try await store.startNewLeague(
            options: NewLeagueOptions(userTeamID: 2, difficulty: .casual, initialSalaryCap: 165_000_000, seed: 99)
        )
        XCTAssertEqual(league.season.userTeamID, 2)
        XCTAssertEqual(league.season.difficulty, .casual)

        _ = try await store.updateLeagueRules(difficulty: .manager, salaryCap: 170_000_000)
        _ = try await store.switchUserTeam(to: 3)

        let reloadedStore = GameStore(url: url)
        let reloaded = try await reloadedStore.load()
        XCTAssertEqual(reloaded.userTeamID, 3)
        XCTAssertEqual(reloaded.difficulty, .manager)
        XCTAssertEqual(reloaded.salaryCap, 170_000_000, accuracy: 2_000)
    }
}
