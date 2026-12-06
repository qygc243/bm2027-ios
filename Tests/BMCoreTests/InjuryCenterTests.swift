import Foundation
import XCTest
@testable import BMCore

final class InjuryCenterTests: XCTestCase {
    func testSeverityBoundaries() {
        XCTAssertEqual(InjurySeverity(days: 8), .minor)
        XCTAssertEqual(InjurySeverity(days: 9), .moderate)
        XCTAssertEqual(InjurySeverity(days: 50), .moderate)
        XCTAssertEqual(InjurySeverity(days: 51), .severe)
    }

    func testCurrentInjuriesSortByRemainingDaysRatingAndID() throws {
        var season = try Season(roster: .bundled())
        let roster = season.roster(season.userTeamID)
        let tiedGroup = try XCTUnwrap(Dictionary(grouping: roster, by: \.rating).values.first { $0.count >= 2 })
        let tiedPlayers = tiedGroup.sorted { $0.id < $1.id }
        let otherPlayer = try XCTUnwrap(roster.first { $0.rating != tiedPlayers[0].rating })
        let players = [tiedPlayers[0], tiedPlayers[1], otherPlayer]

        for player in players {
            try setInjury(12, for: player.id, in: &season)
        }
        let longestPlayer = try XCTUnwrap(roster.first { !players.map(\.id).contains($0.id) })
        try setInjury(24, for: longestPlayer.id, in: &season)

        let daysByPlayerID = Dictionary(uniqueKeysWithValues: [(longestPlayer.id, 24)] + players.map { ($0.id, 12) })
        let expectedIDs = [longestPlayer, players[0], players[1], players[2]]
            .sorted {
                if daysByPlayerID[$0.id] != daysByPlayerID[$1.id] {
                    return daysByPlayerID[$0.id, default: 0] > daysByPlayerID[$1.id, default: 0]
                }
                if $0.rating != $1.rating { return $0.rating > $1.rating }
                return $0.id < $1.id
            }
            .map(\.id)
        let targetedIDs = Set(expectedIDs)
        let actualIDs = season.currentInjuries().map(\.player.id).filter { targetedIDs.contains($0) }
        XCTAssertEqual(actualIDs, expectedIDs)
    }

    func testCurrentInjuryUsesLatestRecordAndAddsExpectedReturnInUTC() throws {
        var season = try Season(roster: .bundled(), startYear: 2026)
        let player = try XCTUnwrap(season.roster(season.userTeamID).first)
        try setInjury(20, for: player.id, in: &season)
        let older = InjuryRecord(playerID: player.id, teamID: season.userTeamID,
                                 date: utcDate(year: 2026, month: 10, day: 21), days: 50)
        let latest = InjuryRecord(playerID: player.id, teamID: season.userTeamID,
                                  date: utcDate(year: 2026, month: 10, day: 22), days: 8)
        season.injuryLog = [latest, older]

        let injury = try XCTUnwrap(season.currentInjuries().first { $0.player.id == player.id })
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let expectedReturn = try XCTUnwrap(utc.date(byAdding: .day, value: 20, to: season.currentDate))

        XCTAssertEqual(injury.teamID, season.userTeamID)
        XCTAssertEqual(injury.remainingDays, 20)
        XCTAssertEqual(injury.totalDays, 8)
        XCTAssertEqual(injury.injuryDate, latest.date)
        XCTAssertEqual(injury.expectedReturn, expectedReturn)
        XCTAssertEqual(injury.severity, .minor)
    }

    func testCurrentInjuryWithoutRecordUsesRemainingDaysForSeverity() throws {
        var season = try Season(roster: .bundled())
        let rotationIDs = Set(season.rotation(season.userTeamID).map(\.playerID))
        let player = try XCTUnwrap(season.roster(season.userTeamID).first { !rotationIDs.contains($0.id) })
        try setInjury(51, for: player.id, in: &season)

        let injury = try XCTUnwrap(season.currentInjuries().first { $0.player.id == player.id })

        XCTAssertNil(injury.totalDays)
        XCTAssertNil(injury.injuryDate)
        XCTAssertEqual(injury.severity, .severe)
        XCTAssertEqual(injury.role, .outOfRotation)
    }

    func testUserRoleComesFromStoredRotationAndReplacementMatchesEffectiveSlot() throws {
        var season = try Season(roster: .bundled())
        let starter = try XCTUnwrap(season.rotation(season.userTeamID).first(where: \.starter))
        try setInjury(12, for: starter.playerID, in: &season)

        let injury = try XCTUnwrap(season.currentInjuries().first { $0.player.id == starter.playerID })
        let effectiveSlot = try XCTUnwrap(season.effectiveRotation(for: season.userTeamID).first {
            $0.position == starter.position && $0.starter == starter.starter && $0.playerID != starter.playerID
        })

        XCTAssertEqual(injury.role, .starter(starter.position))
        XCTAssertEqual(injury.replacement?.id, effectiveSlot.playerID)
    }

    func testAIRoleUsesFullRosterEvenWhenInjuredPlayerIsExcludedFromStoredRotation() throws {
        let bundled = try Roster.bundled()
        let teamID = 2
        let fullRoster = bundled.players.filter { $0.teamID == teamID }
        let expectedSlot = try XCTUnwrap(Season.autoRotation(for: fullRoster).first(where: \.starter))
        var players = bundled.players
        let playerIndex = try XCTUnwrap(players.firstIndex { $0.id == expectedSlot.playerID })
        players[playerIndex].injuryState = 18
        let injuredRoster = Roster(teams: bundled.teams, players: players, coaches: bundled.coaches)
        let season = try Season(roster: injuredRoster, userTeamID: 1)

        XCTAssertFalse(season.rotation(teamID).contains { $0.playerID == expectedSlot.playerID })
        let injury = try XCTUnwrap(season.currentInjuries().first { $0.player.id == expectedSlot.playerID })
        XCTAssertEqual(injury.role, .starter(expectedSlot.position))
    }

    func testHistorySortsFiltersAndMarksOlderRecordsHealed() throws {
        var season = try Season(roster: .bundled())
        let injured = try XCTUnwrap(season.roster(season.userTeamID).first)
        let healthy = try XCTUnwrap(season.roster(2).first)
        try setInjury(18, for: injured.id, in: &season)
        let older = InjuryRecord(playerID: injured.id, teamID: season.userTeamID,
                                 date: utcDate(year: 2026, month: 10, day: 25), days: 7)
        let otherTeam = InjuryRecord(playerID: healthy.id, teamID: 2,
                                     date: utcDate(year: 2026, month: 10, day: 29), days: 9)
        let ongoing = InjuryRecord(playerID: injured.id, teamID: season.userTeamID,
                                   date: utcDate(year: 2026, month: 11, day: 2), days: 30)
        season.injuryLog = [older, otherTeam, ongoing]

        let leagueHistory = season.injuryHistory()
        let userHistory = season.injuryHistory(teamID: season.userTeamID)

        XCTAssertEqual(leagueHistory.map(\.record), [ongoing, otherTeam, older])
        XCTAssertEqual(userHistory.map(\.record), [ongoing, older])
        XCTAssertTrue(userHistory[0].healed == false)
        XCTAssertTrue(userHistory[1].healed)
        XCTAssertEqual(userHistory[0].returnDate, utcDate(year: 2026, month: 12, day: 2))
        XCTAssertEqual(userHistory[0].severity, .moderate)
    }

    func testInjuryTotalsCountAndSumDaysPerPlayer() throws {
        var season = try Season(roster: .bundled())
        let userPlayers = season.roster(season.userTeamID)
        let first = userPlayers[0]
        let second = userPlayers[1]
        season.injuryLog = [
            InjuryRecord(playerID: first.id, teamID: season.userTeamID,
                         date: utcDate(year: 2026, month: 10, day: 20), days: 10),
            InjuryRecord(playerID: second.id, teamID: season.userTeamID,
                         date: utcDate(year: 2026, month: 10, day: 21), days: 20),
            InjuryRecord(playerID: first.id, teamID: season.userTeamID,
                         date: utcDate(year: 2026, month: 11, day: 1), days: 7),
            InjuryRecord(playerID: first.id, teamID: 2,
                         date: utcDate(year: 2026, month: 11, day: 2), days: 100)
        ]

        let totals = season.injuryTotals(teamID: season.userTeamID)

        XCTAssertEqual(totals.map(\.playerID), [second.id, first.id])
        XCTAssertEqual(totals.map(\.count), [1, 2])
        XCTAssertEqual(totals.map(\.days), [20, 17])
    }

    private func setInjury(_ days: Int, for playerID: Int, in season: inout Season) throws {
        let player = try XCTUnwrap(season.players.first { $0.id == playerID })
        var edit = PlayerEdit(player)
        edit.injuryState = days
        try season.editPlayer(playerID, edit)
    }

    private func utcDate(year: Int, month: Int, day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }
}
