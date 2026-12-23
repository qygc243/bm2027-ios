import Foundation
import XCTest
@testable import BMCore

final class CareerRegressionTests: XCTestCase {
    func testManagerAchievementsRespectTeamsAndSeasonGaps() throws {
        let current = try Season(roster: .bundled(), userTeamID: 1, startYear: 2026)
        func archive(_ year: Int, _ team: Int, _ wins: Int) -> SeasonArchive {
            var record = TeamRecord(teamID: team)
            record.wins = wins
            record.losses = 82 - wins
            return SeasonArchive(startYear: year, userTeamID: team, records: [record], salaryCap: 0,
                                 injuryLog: [], champion: team, playerLines: [])
        }
        let first = archive(2021, 1, 41)
        let second = archive(2022, 1, 61)
        let third = archive(2023, 2, 76)
        let fourth = archive(2025, 2, 42)
        let career = ManagerCareer(season: current, archives: [second, first, third, fourth])
        XCTAssertEqual(career.wins, 220)
        XCTAssertEqual(career.losses, 108)
        XCTAssertEqual(career.titles, 4)
        let goals = Dictionary(uniqueKeysWithValues: career.achievements.map { ($0.id, $0) })
        XCTAssertEqual(goals["turnaround"]?.unlockedYear, 2022)
        XCTAssertEqual(goals["repeat"]?.unlockedYear, 2022)
        XCTAssertEqual(goals["legend"]?.unlockedYear, 2023)
        XCTAssertEqual(goals["dynasty"]?.progress, 2)
        XCTAssertNil(goals["dynasty"]?.unlockedYear)
        XCTAssertEqual(ManagerCareer(season: current, archives: []).unlocked, 0)
        let dynasty = ManagerCareer(season: current, archives: [first, second, archive(2023, 1, 54)])
        XCTAssertEqual(dynasty.achievements.first { $0.id == "dynasty" }?.unlockedYear, 2023)
    }

    func testRolloverAndReload() throws {
        let years = ProcessInfo.processInfo.environment["BM_STRESS"] == "1" ? 30 : 1
        var league = League(season: try Season(roster: .bundled(), seed: 2027))
        let first = league.season.leagueCalendar.startYear
        for year in 1...years {
            var season = league.season
            if years > 1 {
                // Isolate rollover from AI trade searches (covered separately).
                season.aiTradingEnabled = false
                // A passive manager never renews anyone. Refill only the test user's team.
                let user = season.userTeamID
                let rookies = Set(season.draftProspects.map(\.id))
                let pool = season.freeAgents.filter { !rookies.contains($0.id) }
                for player in pool.prefix(max(0, 15 - season.roster(user).count)) {
                    try season.godMovePlayer(player.id, toTeamID: user)
                }
            }
            var steps = 0
            while season.phase != .complete {
                steps += 1
                guard steps < 450 else { return XCTFail("Stalled year \(year), day \(season.day)") }
                if season.awaitingUserDraftPick {
                    guard season.autoResolveUserDraftPick() else { return XCTFail("Draft stalled") }
                } else {
                    if season.day == season.yearLastDay {
                        XCTAssertTrue(season.shouldPauseAdvance(from: season.day - 1, startingNextSeason: false))
                        XCTAssertFalse(season.shouldPauseAdvance(from: season.day - 1, startingNextSeason: true))
                    }
                    _ = try season.simulateNextDay()
                }
            }
            league.season = season
            try league.startNextSeason()
            XCTAssertEqual(league.history.count, year)
            XCTAssertEqual(league.season.day, 0)
            XCTAssertEqual(league.season.leagueCalendar.startYear, first + year)
            XCTAssertEqual(Set(league.season.players.map(\.id)).count, league.season.players.count)
            if year == 1 || year % 5 == 0 {
                league = try JSONDecoder().decode(League.self, from: JSONEncoder().encode(league))
                XCTAssertEqual(league.history.count, year)
            }
            print("Career regression completed year \(year)")
        }
    }

    func testRookieIDsNeverCollideWithExistingRoster() {
        let prospects = DraftRules.generateProspects(startingID: 3360, startYear: 2026, seed: 42)
        XCTAssertTrue(prospects.allSatisfy { $0.id >= 3360 })
        XCTAssertEqual(Set(prospects.map(\.id)).count, 75)
    }

    func testRegenerationPreservesRealAndCustomRookies() throws {
        var season = try Season(roster: .bundled(), startYear: 2025)
        let originals = season.draftProspects.filter { (3356...3362).contains($0.id) }
        XCTAssertEqual(originals.count, 7)
        var custom = LibraryPlayer.preset(.superRookie)
        custom.name = "自建新秀"
        let added = try season.addLibraryPlayer(custom, to: .draftClass)
        for _ in 0..<2 {
            season.regenerateDraftClassKeepingCustom()
            season = try JSONDecoder().decode(Season.self, from: JSONEncoder().encode(season))
            XCTAssertEqual(Set(season.players.map(\.id)).count, season.players.count)
            XCTAssertEqual(season.draftProspects.count, 76)
            for player in originals + [added] {
                XCTAssertEqual(season.draftProspects.filter { $0.name == player.name }.map(\.id), [player.id])
            }
        }
    }

    func testOnlyOccupiedRookieIDMovesAndCardFollowsPlayer() throws {
        let roster = try Roster.bundled()
        let occupied = try XCTUnwrap(roster.players.first).assigningDraftID(3360)
        let prospects = DraftRules.generateProspects(after: [occupied], startYear: 2026, seed: 42)
        let boozer = try XCTUnwrap(prospects.first { $0.name == "卡梅伦·布泽尔" })
        XCTAssertGreaterThan(boozer.id, 3362)
        XCTAssertEqual(boozer.imageID, 3389)
        XCTAssertEqual(prospects.first { $0.name == "赵维伦" }?.id, 3356)
        XCTAssertEqual(Set((prospects + [occupied]).map(\.id)).count, 76)
        let next = DraftRules.generateProspects(after: [boozer], startYear: 2026, seed: 42)
        XCTAssertFalse(next.contains { $0.name == boozer.name })
        XCTAssertEqual(next.count, 75)
    }

    func testDraftRoundBoundary() throws {
        var s = try Season(roster: .bundled())
        var state = DraftState(prospectIDs: s.draftProspects.map(\.id), order: Array(1...30))
        for i in 0..<30 { state.picks[i].passed = true }
        s.draftState = state
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as? [String: Any])
        for day in [s.leagueCalendar.draftRound1Day, s.leagueCalendar.draftRound2Day] {
            object["day"] = day
            var copy = try JSONDecoder().decode(Season.self, from: JSONSerialization.data(withJSONObject: object))
            let ready = day == s.leagueCalendar.draftRound2Day
            XCTAssertEqual(copy.awaitingUserDraftPick, ready)
            if !ready {
                XCTAssertFalse(copy.autoResolveUserDraftPick())
                XCTAssertFalse(copy.selectDraftProspect(try XCTUnwrap(state.prospectIDs.first)))
            }
            XCTAssertEqual(copy.passDraftPick(), ready)
        }
    }

    func testShortOpponentDoesNotRecordPartialDay() throws {
        var s = try Season(roster: .bundled())
        while s.calendar[s.day].isEmpty { _ = try s.simulateNextDay() }
        let fixture = try XCTUnwrap(s.calendar[s.day].last)
        let id = fixture.homeID == s.userTeamID ? fixture.awayID : fixture.homeID
        for p in s.roster(id).dropFirst(4) { try s.godMovePlayer(p.id, toTeamID: 0) }
        let day = s.day
        XCTAssertThrowsError(try s.simulateNextDay()) { error in
            XCTAssertEqual(error as? GameError, .shortRoster(s.team(id)?.name ?? ""))
        }
        XCTAssertEqual(s.day, day)
        XCTAssertTrue(s.results.isEmpty)
    }

    func testFailedBackupPreservesOriginal() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("league.json")
        let store = GameStore(url: url)
        _ = try await store.startNewLeague(options: NewLeagueOptions(userTeamID: 2))
        let data = try await store.exportSaveData()
        _ = try await store.startNewLeague(options: NewLeagueOptions(userTeamID: 1))
        _ = try await store.createSnapshot(title: "A")
        let index = dir.appendingPathComponent("snapshots/index.json")
        let bad = Data("broken".utf8)
        try bad.write(to: index)
        do {
            _ = try await store.importSaveData(data, backupTitle: "B")
            XCTFail("Import must fail if the requested snapshot failed")
        } catch is DecodingError {}
        XCTAssertEqual(try Data(contentsOf: index), bad)
        let current = try await store.load()
        let restarted = try await GameStore(url: url).load()
        XCTAssertEqual(current.userTeamID, 1)
        XCTAssertEqual(restarted.userTeamID, 1)
        let library = dir.appendingPathComponent("player-library.json")
        try bad.write(to: library)
        do {
            _ = try await store.loadCustomLibrary()
            XCTFail("A damaged library should not look empty")
        } catch is DecodingError {}
        do {
            _ = try await store.deleteCustomLibraryPlayer(UUID())
            XCTFail("Unreadable library overwritten")
        } catch is DecodingError {}
        XCTAssertEqual(try Data(contentsOf: library), bad)
    }

    func testDuplicatePlayerRejected() throws {
        var s = try Season(roster: .bundled())
        s.players.append(s.players[0])
        let data = try JSONEncoder().encode(s)
        XCTAssertThrowsError(try JSONDecoder().decode(Season.self, from: data))
    }

    func testTradesPreserveIdentities() throws {
        var s = try Season(roster: .bundled())
        let ids = s.players.map(\.id).sorted()
        var rng = GameRandom(state: 17)
        var trades = 0
        for _ in 0..<200 {
            let other = 2 + Int(rng.next() % 29)
            let a = s.roster(1), b = s.roster(other)
            let outgoing = a[Int(rng.next() % UInt64(a.count))].id
            let incoming = b[Int(rng.next() % UInt64(b.count))].id
            let offer = TradeOffer(partnerID: other, outgoingIDs: [outgoing], incomingIDs: [incoming])
            if try s.evaluate(offer).failure != nil { continue }
            XCTAssertTrue(try s.submit(offer, force: true))
            XCTAssertTrue(s.roster(1).contains { $0.id == incoming })
            XCTAssertTrue(s.roster(other).contains { $0.id == outgoing })
            XCTAssertEqual(s.players.map(\.id).sorted(), ids)
            trades += 1
        }
        XCTAssertGreaterThan(trades, 0)
    }
}
