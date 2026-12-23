import XCTest
@testable import BMCore

final class FantasyDraftTests: XCTestCase {
    func testSnakeEdgesInvalidPicksAndCheckpoint() throws {
        let options = NewLeagueOptions(userTeamID: 7, scenarioID: "1996", seed: 89)
        XCTAssertThrowsError(try FantasyDraft(options: options, firstPick: 31))
        for slot in [1, 14, 30] {
            var draft = try FantasyDraft(options: options, firstPick: slot)
            XCTAssertEqual(draft.picks.count, slot - 1)
            XCTAssertEqual(draft.nextUserPick, 61 - slot)
            XCTAssertThrowsError(try draft.makeLeague())
            let player = try XCTUnwrap(draft.available.first)
            draft.toggleFavorite(player.id)
            XCTAssertTrue(draft.select(player.id))
            XCTAssertFalse(draft.select(player.id))
            XCTAssertEqual(draft.userPicks.first?.playerID, player.id)
            XCTAssertEqual(draft.picks.count, 60 - slot)
            XCTAssertEqual(draft.nextUserPick, 60 + slot)
            var restored = try FantasyDraft(resuming: draft.checkpoint())
            XCTAssertEqual(restored.picks, draft.picks)
            XCTAssertEqual(restored.favorites, [player.id])
            XCTAssertEqual(restored.available.map(\.id), draft.available.map(\.id))
            draft.finish()
            restored.finish()
            XCTAssertEqual(restored.picks, draft.picks)
            XCTAssertNil(draft.recommendation())
            XCTAssertFalse(draft.select(player.id))
            XCTAssertEqual(try FantasyDraft(resuming: draft.checkpoint()).picks, draft.picks)
        }
    }

    func testAllErasStartWithUniquePlayableTeamsAndNormalRookieClass() throws {
        for era in EraScenarioCatalog.all {
            let options = NewLeagueOptions(scenarioID: era.id, initialSalaryCap: 120_000_000, seed: 22)
            var draft = try FantasyDraft(options: options)
            let pool = Set(draft.available.map(\.id) + draft.picks.map(\.playerID))
            draft.finish()
            var season = try draft.makeLeague().season
            XCTAssertEqual(season.fantasyPicks, draft.picks)
            XCTAssertEqual(season.leagueCalendar.startYear, era.startYear)
            XCTAssertEqual(season.autoHistoricalDrafts, era.defaultAutoHistoricalDrafts)
            XCTAssertEqual(Set(draft.picks.map(\.playerID)).count, draft.rounds * 30)
            XCTAssertTrue(season.pendingProspectIDs.isDisjoint(with: pool))
            XCTAssertEqual(Set(season.players.map(\.id)).count, season.players.count)
            XCTAssertEqual(season.players.count, pool.count + season.draftProspects.count)
            XCTAssertTrue(season.freeAgents.allSatisfy { $0.salary == 0 && $0.contractYears == 0 })
            for team in season.teams {
                let roster = season.roster(team.id)
                XCTAssertEqual(roster.count, draft.rounds)
                XCTAssertTrue(season.validRotation(season.rotation(team.id), for: team.id))
                XCTAssertEqual(season.rotation(team.id).count, 10)
                XCTAssertLessThanOrEqual(season.payroll(team.id), season.hardCap)
                XCTAssertTrue(roster.allSatisfy { $0.contractYears > 0 && $0.salary >= SalaryRules.minSalary })
            }
            print("Fantasy \(era.id): \(pool.count) players, \(draft.rounds) rounds, \(season.freeAgents.count) undrafted")
            _ = try season.simulateNextDay()
        }
    }

    func testDraftDoesNotWriteUntilCompleteAndOnlyToSelectedSlot() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("season.json")
        let original = try await GameStore(url: url).load()
        let store = GameStore(url: url, slot: .second)
        var draft = try FantasyDraft(options: .init(userTeamID: 11, scenarioID: "1996", seed: 96), firstPick: 1)
        let empty = await store.slotInfo()
        do {
            _ = try await store.writeSlot(.fantasy(draft), replacing: empty)
            XCTFail("Unfinished draft saved")
        } catch GameError.incompleteLineup {}
        let jordan = try XCTUnwrap(draft.available.first { $0.englishName == "Michael Jordan" })
        XCTAssertTrue(draft.select(jordan.id))
        draft.finish()
        _ = try await store.writeSlot(.fantasy(draft), replacing: empty)
        let saved = try await GameStore(url: url, slot: .second).load()
        XCTAssertEqual(saved.fantasyPicks, draft.picks)
        XCTAssertTrue(saved.roster(11).contains { $0.id == jordan.id })
        XCTAssertTrue(saved.draftProspects.contains { $0.englishName == "Tim Duncan" })
        let first = try await GameStore(url: url).load()
        XCTAssertNil(first.fantasyPicks)
        XCTAssertEqual(first.players.map(\.teamID), original.players.map(\.teamID))
        let normal = try await store.startNewLeague(options: draft.options)
        XCTAssertNil(normal.season.fantasyPicks)
        XCTAssertEqual(normal.season.players.first { $0.id == jordan.id }?.teamID, jordan.teamID)
    }

    func testFantasyCareerAndRollover() throws {
        let scenarios = ProcessInfo.processInfo.environment["BM_STRESS"] == "1"
            ? EraScenarioCatalog.all.map(\.id) : ["1996"]
        for id in scenarios {
            var draft = try FantasyDraft(options: .init(scenarioID: id, seed: 64))
            draft.finish()
            var league = try draft.makeLeague()
            for _ in 0..<500 where league.season.phase != .complete {
                if league.season.awaitingUserDraftPick {
                    XCTAssertTrue(league.season.autoResolveUserDraftPick())
                } else {
                    _ = try league.season.simulateNextDay()
                }
            }
            XCTAssertEqual(league.season.phase, .complete, id)
            XCTAssertNotNil(league.season.postseason?.championID, id)
            let highlights = league.season.classicGames
            XCTAssertFalse(highlights.isEmpty)
            try league.startNextSeason()
            let career = ManagerCareer(season: league.season, archives: league.history)
            XCTAssertTrue(league.season.classicGames.isEmpty)
            XCTAssertEqual(career.highlights.first?.games, highlights)
            XCTAssertEqual(career.highlights.first?.id, league.season.leagueCalendar.startYear - 1)
            XCTAssertEqual(league.season.fantasyPicks, draft.picks)
            XCTAssertEqual(league.history.count, 1)
            print("Fantasy rollover \(id): \(league.season.leagueCalendar.startYear)")
        }
    }
}
