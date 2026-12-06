import Foundation
import XCTest
@testable import BMCore

final class OpponentScoutingTests: XCTestCase {
    func testSeasonAveragesMatchTotalsAndRanksUseLeagueHelpers() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        _ = try season.simulate(through: 30)
        let fixtureDay = season.day
        let userID = season.userTeamID
        let fixture = try XCTUnwrap(nextFixture(for: userID, in: season))
        let scouting = try XCTUnwrap(OpponentScouting.make(season: season, userTeamID: userID, fixture: fixture))
        let userStats = try XCTUnwrap(scouting.userTeam.stats)
        let userResults = season.results.filter { $0.fixture.includes(userID) && $0.fixture.day < fixtureDay }
        let userWins = userResults.filter { $0.winnerID == userID }.count
        let userPoints = userResults.reduce(0) { $0 + boxScore(for: userID, in: $1).points }
        let userPointsAgainst = userResults.reduce(0) { $0 + opponentBoxScore(for: userID, in: $1).points }

        XCTAssertEqual(userStats.winRate, Double(userWins) / Double(userResults.count), accuracy: 0.000_001)
        XCTAssertEqual(userStats.pointsPerGame, Double(userPoints) / Double(userResults.count), accuracy: 0.000_001)
        XCTAssertEqual(userStats.pointsAgainstPerGame, Double(userPointsAgainst) / Double(userResults.count), accuracy: 0.000_001)

        let topScoring = try XCTUnwrap(season.teams.first { season.offenseRank(of: $0.id) == 1 })
        let lowestAllowed = try XCTUnwrap(season.teams.first { season.defenseRank(of: $0.id) == 1 })
        let offense = try XCTUnwrap(OpponentScouting.make(
            season: season,
            userTeamID: topScoring.id,
            fixture: try XCTUnwrap(nextFixture(for: topScoring.id, in: season))
        ))
        let defense = try XCTUnwrap(OpponentScouting.make(
            season: season,
            userTeamID: lowestAllowed.id,
            fixture: try XCTUnwrap(nextFixture(for: lowestAllowed.id, in: season))
        ))
        XCTAssertEqual(offense.userTeam.stats?.offenseRank, 1)
        XCTAssertEqual(defense.userTeam.stats?.defenseRank, 1)
    }

    func testRestDaysAndBackToBackUseSchedulePair() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        let teamID = season.userTeamID
        let fixtures = season.calendar.flatMap { $0 }
            .filter { $0.includes(teamID) }
            .sorted { $0.day < $1.day }
        let pair = try XCTUnwrap(zip(fixtures, fixtures.dropFirst()).first { $0.1.day == $0.0.day + 1 })

        _ = try season.simulate(through: pair.0.day)
        let scouting = try XCTUnwrap(OpponentScouting.make(season: season, userTeamID: teamID, fixture: pair.1))
        XCTAssertEqual(scouting.userTeam.restDays, 0)
        XCTAssertTrue(scouting.userTeam.isBackToBack)

        var spacedSeason = try Season(roster: .bundled(), seed: 2027)
        let spacedFixtures = spacedSeason.calendar.flatMap { $0 }
            .filter { $0.includes(teamID) }
            .sorted { $0.day < $1.day }
        let spaced = try XCTUnwrap(zip(spacedFixtures, spacedFixtures.dropFirst()).first {
            $0.1.day > $0.0.day + 1
        })
        _ = try spacedSeason.simulate(through: spaced.0.day)
        let restScouting = try XCTUnwrap(OpponentScouting.make(
            season: spacedSeason,
            userTeamID: teamID,
            fixture: spaced.1
        ))
        XCTAssertEqual(restScouting.userTeam.restDays, spaced.1.day - spaced.0.day - 1)
        XCTAssertFalse(restScouting.userTeam.isBackToBack)
    }

    func testHeadToHeadIncludesEveryScheduledMeetingAndPlayedResults() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        let firstFixture = try XCTUnwrap(season.nextFixture)
        let opponentID = firstFixture.opponent(of: season.userTeamID)
        let meetings = season.calendar.flatMap { $0 }
            .filter { $0.includes(season.userTeamID) && $0.includes(opponentID) }
            .sorted { $0.day < $1.day }
        let nextMeeting = try XCTUnwrap(meetings.dropFirst().first)

        _ = try season.simulate(through: firstFixture.day)
        let scouting = try XCTUnwrap(OpponentScouting.make(
            season: season,
            userTeamID: season.userTeamID,
            fixture: nextMeeting
        ))
        XCTAssertEqual(scouting.headToHead.count, meetings.count)
        XCTAssertEqual(scouting.headToHead.filter { $0.result != nil }.count, 1)
        XCTAssertEqual(scouting.headToHeadWins + scouting.headToHeadLosses, 1)
        XCTAssertTrue(scouting.headToHead.contains { $0.fixture.id == nextMeeting.id && $0.isCurrent })
    }

    func testTopThreeScorersAreSortedAndCurrentRosterMembers() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        _ = try season.simulate(through: 30)
        let userID = season.userTeamID
        let fixture = try XCTUnwrap(nextFixture(for: userID, in: season))
        let scouting = try XCTUnwrap(OpponentScouting.make(season: season, userTeamID: userID, fixture: fixture))
        let scorers = scouting.userTeam.topScorers
        let currentRosterIDs = Set(season.roster(userID).map(\.id))

        XCTAssertLessThanOrEqual(scorers.count, 3)
        XCTAssertTrue(scorers.allSatisfy { currentRosterIDs.contains($0.playerID) })
        XCTAssertEqual(scorers.map(\.points), scorers.map(\.points).sorted(by: >))
    }

    func testFreshSeasonHasNoAveragesAndStillBuildsSchedule() throws {
        let season = try Season(roster: .bundled())
        let fixture = try XCTUnwrap(season.nextFixture)
        let scouting = try XCTUnwrap(OpponentScouting.make(
            season: season,
            userTeamID: season.userTeamID,
            fixture: fixture
        ))

        XCTAssertNil(scouting.userTeam.stats)
        XCTAssertNil(scouting.opponent.stats)
        XCTAssertTrue(scouting.userTeam.lastFive.isEmpty)
        XCTAssertTrue(scouting.userTeam.topScorers.isEmpty)
        XCTAssertEqual(scouting.headToHead.count, season.calendar.flatMap { $0 }.filter {
            $0.includes(season.userTeamID) && $0.includes(fixture.opponent(of: season.userTeamID))
        }.count)
    }

    private func nextFixture(for teamID: Int, in season: Season) -> Fixture? {
        guard season.day <= season.lastDay else { return nil }
        return season.calendar[season.day...]
            .flatMap { $0 }
            .first { $0.includes(teamID) }
    }

    private func boxScore(for teamID: Int, in result: GameResult) -> BoxScore {
        result.home.teamID == teamID ? result.home : result.away
    }

    private func opponentBoxScore(for teamID: Int, in result: GameResult) -> BoxScore {
        result.home.teamID == teamID ? result.away : result.home
    }
}
