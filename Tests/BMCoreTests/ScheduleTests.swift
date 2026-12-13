import Foundation
import XCTest
@testable import BMCore

final class ScheduleTests: XCTestCase {
    private let years = [2026, 2027, 2028]
    private let seeds: [UInt64] = [2027, 1, 7, 99]

    func testEditedConferencesSurviveReloadAndRollover() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        let original = season.calendar
        var edit = TeamEditDraft(team: try XCTUnwrap(season.team(1)))
        edit.conference = .west
        try season.updateTeam(edit)
        let restored = try JSONDecoder().decode(Season.self, from: JSONEncoder().encode(season))
        XCTAssertEqual(restored.calendar, original)
        let next = try Season(rollingOver: restored)
        XCTAssertEqual(next.team(1)?.conference, .west)
        XCTAssertEqual(next.standings(.west).count, 16)
        validate(next.calendar, teams: next.teams, leagueCalendar: next.leagueCalendar)
    }

    func testRealignedSchedulesUseCurrentMembershipNotIDs() throws {
        let roster = try Roster.bundled()
        for count in 13...17 {
            var teams = roster.teams
            for i in teams.indices {
                teams[i].conference = (i * 7) % 30 < count ? .east : .west
            }
            let dates = LeagueCalendar(startYear: 2026)
            let calendar = try SeasonSchedule.makeCalendar(teams: teams, leagueCalendar: dates, seed: 2027)
            validate(calendar, teams: teams, leagueCalendar: dates)
            XCTAssertEqual(calendar, try SeasonSchedule.makeCalendar(
                teams: teams.reversed(), leagueCalendar: dates, seed: 2027
            ))
        }
    }

    func testMinimumPlayInSizeAndExtremeRollover() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        for id in [16, 1, 2, 3, 4, 5, 6] {
            var draft = TeamEditDraft(team: try XCTUnwrap(season.team(id)))
            draft.conference = id == 16 ? .east : .west
            try season.updateTeam(draft)
        }
        var invalid = TeamEditDraft(team: try XCTUnwrap(season.team(7)))
        invalid.name = "不可保存"
        invalid.conference = .west
        XCTAssertThrowsError(try season.updateTeam(invalid)) {
            XCTAssertEqual($0 as? GameError, .conferenceMinimum)
        }
        XCTAssertNotEqual(season.team(7)?.name, invalid.name)
        XCTAssertThrowsError(try season.resetTeamToDefault(16))
        let next = try Season(rollingOver: season)
        XCTAssertEqual(next.standings(.east).count, 10)
        XCTAssertEqual(next.standings(.west).count, 20)
        let games = next.calendar.flatMap { $0 }
        for team in next.teams {
            XCTAssertEqual(games.filter { $0.homeID == team.id }.count, 41)
            XCTAssertEqual(games.filter { $0.awayID == team.id }.count, 41)
        }
    }

    func testNBAOpponentCountsHomeBalanceAndDailyConstraints() throws {
        let teams = try Roster.bundled().teams
        let lookup = teamLookup(teams)
        var schedules: [String: [[Fixture]]] = [:]
        var slowestGeneration = 0.0
        var minimumBackToBacks = Int.max
        var maximumBackToBacks = 0
        var minimumOrdinaryGamesPerDay = Int.max
        var maximumOrdinaryGamesPerDay = 0

        for year in years {
            for seed in seeds {
                let leagueCalendar = LeagueCalendar(startYear: year)
                let started = ProcessInfo.processInfo.systemUptime
                let calendar = try SeasonSchedule.makeCalendar(
                    teams: teams,
                    leagueCalendar: leagueCalendar,
                    seed: seed
                )
                let generationTime = ProcessInfo.processInfo.systemUptime - started
                slowestGeneration = max(slowestGeneration, generationTime)
                XCTAssertLessThan(generationTime, 2.0, "\(year), seed \(seed): \(generationTime)s")
                validate(calendar, teams: teams, leagueCalendar: leagueCalendar)
                schedules["\(year)-\(seed)"] = calendar

                let all = calendar.flatMap { $0 }
                for team in teams {
                    let days = calendar.enumerated().compactMap { day, fixtures in
                        fixtures.contains { $0.includes(team.id) } ? day : nil
                    }
                    let backToBacks = zip(days, days.dropFirst()).filter { $0.1 - $0.0 == 1 }.count
                    minimumBackToBacks = min(minimumBackToBacks, backToBacks)
                    maximumBackToBacks = max(maximumBackToBacks, backToBacks)
                    let opponentGames = Dictionary(grouping: all.filter { $0.includes(team.id) }) {
                        $0.opponent(of: team.id)
                    }
                    XCTAssertEqual(opponentGames.values.reduce(0) { $0 + $1.count }, 82)
                    XCTAssertEqual(opponentGames.values.filter { $0.count == 4 }.count, 10)
                    let byDivision = opponentGames.filter { lookup[$0.key]?.division == team.division }
                    let sameConferenceNonDivision = opponentGames.filter {
                        guard let opponent = lookup[$0.key] else { return false }
                        return opponent.conference == team.conference && opponent.division != team.division
                    }
                    let otherConference = opponentGames.filter {
                        lookup[$0.key]?.conference != team.conference
                    }
                    XCTAssertEqual(byDivision.count, 4)
                    XCTAssertEqual(sameConferenceNonDivision.values.filter { $0.count == 4 }.count, 6)
                    XCTAssertEqual(sameConferenceNonDivision.values.filter { $0.count == 3 }.count, 4)
                    XCTAssertEqual(otherConference.count, 15)
                }

                for day in calendar.indices where !leagueCalendar.isBlackout(day)
                    && day != leagueCalendar.openingDay && day != leagueCalendar.christmasDay {
                    minimumOrdinaryGamesPerDay = min(minimumOrdinaryGamesPerDay, calendar[day].count)
                    maximumOrdinaryGamesPerDay = max(maximumOrdinaryGamesPerDay, calendar[day].count)
                }
            }
        }

        XCTAssertNotEqual(schedules["2026-2027"], schedules["2026-7"])
        let repeated = try SeasonSchedule.makeCalendar(
            teams: teams,
            leagueCalendar: LeagueCalendar(startYear: 2026),
            seed: 2027
        )
        XCTAssertEqual(schedules["2026-2027"], repeated)
        print(
            "Schedule generation max \(Int(slowestGeneration * 1_000_000))µs; "
                + "back-to-backs \(minimumBackToBacks)...\(maximumBackToBacks); "
                + "ordinary daily games \(minimumOrdinaryGamesPerDay)...\(maximumOrdinaryGamesPerDay)"
        )
    }

    func testRolloverSeedAndYearSeedSweepGenerateSchedules() throws {
        let teams = try Roster.bundled().teams
        let sweepStarted = ProcessInfo.processInfo.systemUptime
        let rolloverSchedule = try SeasonSchedule.makeCalendar(
            teams: teams,
            leagueCalendar: LeagueCalendar(startYear: 2028),
            seed: 9_646_298_338_427_956_326
        )
        XCTAssertEqual(rolloverSchedule.reduce(0) { $0 + $1.count }, 1_230)

        for year in 2026...2030 {
            let leagueCalendar = LeagueCalendar(startYear: year)
            for rawSeed in 0..<10 {
                let schedule = try SeasonSchedule.makeCalendar(
                    teams: teams,
                    leagueCalendar: leagueCalendar,
                    seed: UInt64(rawSeed)
                )
                XCTAssertEqual(
                    schedule.reduce(0) { $0 + $1.count },
                    1_230,
                    "Expected 1230 games for \(year), seed \(rawSeed)"
                )
            }
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - sweepStarted
        print("Schedule seed sweep generated 1,001 schedules in \(elapsed)s")
    }

    private func validate(_ calendar: [[Fixture]], teams: [Team], leagueCalendar: LeagueCalendar) {
        let teamsByID = teamLookup(teams)
        let all = calendar.flatMap { $0 }
        XCTAssertEqual(calendar.count, leagueCalendar.regularSeasonLastDay + 1)
        XCTAssertEqual(all.count, 1_230)
        XCTAssertEqual(Set(all.map(\.id)).count, 1_230)

        for day in calendar.indices {
            let fixtures = calendar[day]
            XCTAssertTrue(leagueCalendar.isBlackout(day) ? fixtures.isEmpty : true)
            if day == leagueCalendar.openingDay {
                XCTAssertEqual(fixtures.count, 2)
            } else if day == leagueCalendar.christmasDay {
                XCTAssertEqual(fixtures.count, 5)
            } else if !leagueCalendar.isBlackout(day) {
                XCTAssertTrue((2...15).contains(fixtures.count))
            }
            XCTAssertEqual(Set(fixtures.flatMap { [$0.homeID, $0.awayID] }).count, fixtures.count * 2)
            XCTAssertTrue(fixtures.allSatisfy { $0.day == day && $0.date == leagueCalendar.date(of: day) })
        }

        for team in teams {
            let games = all.filter { $0.includes(team.id) }
            XCTAssertEqual(games.count, 82)
            XCTAssertEqual(games.filter { $0.homeID == team.id }.count, 41)
            XCTAssertEqual(games.filter { $0.awayID == team.id }.count, 41)
            let gameDays = games.map(\.day).sorted()
            XCTAssertTrue(gameDays.indices.dropLast(2).allSatisfy {
                gameDays[$0 + 2] - gameDays[$0] > 2
            })
            let backToBacks = zip(gameDays, gameDays.dropFirst()).filter { $0.1 - $0.0 == 1 }.count
            XCTAssertLessThanOrEqual(backToBacks, 16)
            for (first, second) in zip(gameDays, gameDays.dropFirst()) where second - first > 5 {
                XCTAssertTrue(
                    first < leagueCalendar.allStarBreak.lowerBound && second > leagueCalendar.allStarBreak.upperBound,
                    "Team \(team.id) has a \(second - first)-day gap at \(first)...\(second)"
                )
            }
            let beforeAllStar = gameDays.filter { $0 < leagueCalendar.allStarBreak.lowerBound }.count
            XCTAssertTrue((52...60).contains(beforeAllStar))

            let opponentGames = Dictionary(grouping: games) { $0.opponent(of: team.id) }
            XCTAssertEqual(opponentGames.count, 29)
            for (opponentID, pairGames) in opponentGames {
                guard let opponent = teamsByID[opponentID] else {
                    XCTFail("Missing opponent team \(opponentID)")
                    continue
                }
                let homeGames = pairGames.filter { $0.homeID == team.id }.count
                let awayGames = pairGames.count - homeGames
                if opponent.conference != team.conference {
                    XCTAssertEqual(pairGames.count, 2)
                    XCTAssertEqual(homeGames, 1)
                    XCTAssertEqual(awayGames, 1)
                } else if opponent.division == team.division {
                    XCTAssertEqual(pairGames.count, 4)
                    XCTAssertEqual(homeGames, 2)
                    XCTAssertEqual(awayGames, 2)
                } else {
                    XCTAssertTrue(pairGames.count == 3 || pairGames.count == 4)
                    if pairGames.count == 4 {
                        XCTAssertEqual(homeGames, 2)
                        XCTAssertEqual(awayGames, 2)
                    } else {
                        XCTAssertTrue(homeGames == 1 || homeGames == 2)
                        XCTAssertEqual(homeGames + awayGames, 3)
                    }
                }
            }
            let conferenceSize = teams.filter { $0.conference == team.conference }.count
            XCTAssertEqual(opponentGames.values.filter { $0.count == 4 }.count, 25 - conferenceSize)
            XCTAssertEqual(opponentGames.values.filter { $0.count == 3 }.count, 2 * (conferenceSize - 13))
            XCTAssertEqual(opponentGames.values.filter { $0.count == 2 }.count, 30 - conferenceSize)
        }
    }

    private func teamLookup(_ teams: [Team]) -> [Int: Team] {
        Dictionary(uniqueKeysWithValues: teams.map { ($0.id, $0) })
    }
}
