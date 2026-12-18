import Foundation
import XCTest
@testable import BMCore

final class SummerLeagueTests: XCTestCase {
    private func summer() throws -> Season {
        var season = try Season(roster: .bundled(), seed: 2027)
        season.aiTradingEnabled = false
        while season.phase != .complete {
            if season.awaitingUserDraftPick {
                guard season.autoResolveUserDraftPick() else { throw GameError.draftLocked }
            } else {
                _ = try season.simulateNextDay()
            }
        }
        return season
    }

    func testThreeExhibitionsKeepStandingsAndRolloverSeedUnchanged() throws {
        var season = try summer()
        let original = season
        let team = season.userTeamID
        let player = try XCTUnwrap(season.summerCandidates.first)
        let first = try XCTUnwrap(season.nextSummerFixture)
        var opponents = Set<Int>()
        for (index, goal) in [SummerGoal.finishing, .creating, .shooting].enumerated() {
            let fixture = try XCTUnwrap(season.nextSummerFixture)
            XCTAssertEqual(fixture.day, season.leagueCalendar.summerLeagueDay + 2 * index)
            XCTAssertTrue(opponents.insert(fixture.opponent(of: team)).inserted)
            try season.playSummerGame(fixture: fixture, playerID: player.id, goal: goal)
            let game = try XCTUnwrap(season.summerLeague?.games.last)
            let line = try XCTUnwrap(game.line)
            XCTAssertEqual(game.playerID, player.id)
            XCTAssertTrue(line.starter == true)
            XCTAssertGreaterThanOrEqual(line.minutes, 36)
            XCTAssertEqual(game.after - game.before, goal.progress(line) >= goal.target ? 1 : 0)
            XCTAssertFalse(game.result.playByPlay.isEmpty)
            XCTAssertEqual(game.result.home.minutes, 240 + 25 * (game.result.home.periods.count - 4))
            XCTAssertEqual(game.result.away.minutes, game.result.home.minutes)
            XCTAssertEqual(season.gameRoundLabel(for: fixture), "夏季联赛")
            XCTAssertThrowsError(try season.playSummerGame(fixture: fixture, playerID: player.id, goal: goal))
        }
        XCTAssertNil(season.nextSummerFixture)
        XCTAssertEqual(season.summerLeague?.games.count, 3)
        XCTAssertEqual(season.random.state, original.random.state)
        XCTAssertEqual(season.results, original.results)
        XCTAssertEqual(season.records, original.records)
        XCTAssertEqual(season.rotation(team), original.rotation(team))
        XCTAssertEqual(season.players.map(\.energy), original.players.map(\.energy))
        XCTAssertEqual(season.players.map(\.injuryState), original.players.map(\.injuryState))
        let unplayed = try Season(rollingOver: original)
        var league = League(season: season)
        try league.startNextSeason()
        XCTAssertEqual(league.season.calendar, unplayed.calendar)
        XCTAssertEqual(league.season.draftProspects.map(\.name), unplayed.draftProspects.map(\.name))
        XCTAssertEqual(league.season.summerLeague, season.summerLeague)
        XCTAssertTrue(league.season.upcomingSummer.games.isEmpty)
        XCTAssertEqual(league.season.gameRoundLabel(for: first), "夏季联赛")
        XCTAssertNil(league.season.nextSummerFixture)
        XCTAssertEqual(league.season.players.first { $0.id == player.id }?.skills,
                       season.players.first { $0.id == player.id }?.skills)
    }

    func testRejectInjuredVeteranOpponentAndShortLineups() throws {
        var season = try summer()
        let fixture = try XCTUnwrap(season.nextSummerFixture)
        let opponent = try XCTUnwrap(season.roster(fixture.opponent(of: season.userTeamID)).first)
        XCTAssertThrowsError(try season.playSummerGame(fixture: fixture, playerID: opponent.id, goal: .shooting))
        let player = try XCTUnwrap(season.summerCandidates.first)
        let index = try XCTUnwrap(season.players.firstIndex { $0.id == player.id })
        season.players[index].injuryState = 3
        XCTAssertThrowsError(try season.playSummerGame(fixture: fixture, playerID: player.id, goal: .shooting))
        let veteran = try XCTUnwrap(season.roster(season.userTeamID).first { $0.age > 24 && $0.yearsLeague > 1 })
        XCTAssertThrowsError(try season.playSummerGame(fixture: fixture, playerID: veteran.id, goal: .creating))
        for i in season.players.indices where season.players[i].teamID == season.userTeamID {
            season.players[i].injuryState = 10
        }
        XCTAssertNil(season.nextSummerFixture)
        XCTAssertNil(season.summerLeague)
    }

    func testGameStoreResumeAndIndependentSlots() async throws {
        struct Save: Encodable {
            let version = 5
            let league: League
        }
        let season = try summer()
        let fixture = try XCTUnwrap(season.nextSummerFixture)
        let player = try XCTUnwrap(season.summerCandidates.first)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("summer.json")
        let store = GameStore(url: url)
        let other = GameStore(url: url, slot: .second)
        let data = try JSONEncoder().encode(Save(league: League(season: season)))
        _ = try await store.importSaveData(data)
        _ = try await other.importSaveData(data)
        let saved = try await store.playSummerGame(fixture: fixture, playerID: player.id, goal: .shooting)
        let reopened = try await GameStore(url: url).load()
        let untouched = try await other.load()
        XCTAssertEqual(reopened.summerLeague, saved.summerLeague)
        XCTAssertEqual(reopened.nextSummerFixture, saved.nextSummerFixture)
        XCTAssertNotEqual(reopened.nextSummerFixture, fixture)
        XCTAssertEqual(untouched.nextSummerFixture, fixture)
        XCTAssertNil(untouched.summerLeague)
    }

    func testTargetChangesShotsAndImprovesOnlyTheChosenSkillOnce() throws {
        let season = try summer()
        let player = try XCTUnwrap(season.summerCandidates.first)
        var attempts = [SummerGoal: Int]()
        var gains = 0
        for seed in 1...40 {
            for goal in [SummerGoal.shooting, .finishing] {
                var sample = season
                sample.random = GameRandom(state: UInt64(seed))
                let fixture = try XCTUnwrap(sample.nextSummerFixture)
                try sample.playSummerGame(fixture: fixture, playerID: player.id, goal: goal)
                let game = try XCTUnwrap(sample.summerLeague?.games.first)
                let line = try XCTUnwrap(game.line)
                attempts[goal, default: 0] += line.threeAttempted
                let updated = try XCTUnwrap(sample.players.first { $0.id == player.id })
                var expected = player.skills
                if goal.progress(line) >= goal.target {
                    gains += 1
                    if goal == .shooting { expected.perimeter += 1 } else { expected.interior += 1 }
                    let next = try XCTUnwrap(sample.nextSummerFixture)
                    XCTAssertThrowsError(try sample.playSummerGame(fixture: next, playerID: player.id, goal: goal))
                }
                XCTAssertEqual(updated.skills, expected)
            }
        }
        XCTAssertGreaterThan(gains, 0)
        XCTAssertGreaterThan(attempts[.shooting, default: 0], attempts[.finishing, default: 0])
    }
}
