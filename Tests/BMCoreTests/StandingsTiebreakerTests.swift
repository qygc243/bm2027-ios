import XCTest
@testable import BMCore

final class StandingsTiebreakerTests: XCTestCase {
    func testHeadToHeadBreaksTwoTeamTie() {
        let teams = [team(1, division: 1), team(2, division: 2)]
        let rows = records((1, 5, 5), (2, 5, 5))
        let games = [game(2, over: 1)]

        XCTAssertEqual(rank(teams, rows, games), [2, 1])
    }

    func testDivisionWinnerLeadsThreeTeamTieAndRemainingTeamsRestart() throws {
        let teams = [
            team(1, division: 1), team(2, division: 2), team(3, division: 2),
            team(4, division: 2), team(5, division: 3)
        ]
        let rows = records((1, 5, 5), (2, 5, 5), (3, 5, 5), (4, 8, 2), (5, 8, 2))
        let games = [
            game(1, over: 2), game(3, over: 1), game(2, over: 3),
            game(5, over: 2), game(5, over: 2), game(3, over: 5), game(3, over: 5)
        ]

        let ranked = rank(teams, rows, games)
        let divisionWinnerRank = try XCTUnwrap(ranked.firstIndex(of: 1))
        let headToHeadLeaderRank = try XCTUnwrap(ranked.firstIndex(of: 2))
        let otherDivisionRank = try XCTUnwrap(ranked.firstIndex(of: 3))
        XCTAssertLessThan(divisionWinnerRank, otherDivisionRank)
        XCTAssertLessThan(headToHeadLeaderRank, otherDivisionRank)
    }

    func testDivisionRecordAppliesOnlyWithinSharedDivision() {
        let sameDivision = [
            team(1, division: 1), team(2, division: 1), team(3, division: 1)
        ]
        let rows = records((1, 5, 5), (2, 5, 5), (3, 8, 2))
        let sharedDivisionGames = [
            game(1, over: 2), game(2, over: 1),
            game(1, over: 3), game(1, over: 3),
            game(3, over: 2), game(3, over: 2)
        ]
        let sameDivisionRanks = rank(sameDivision, rows, sharedDivisionGames)
        XCTAssertLessThan(
            try XCTUnwrap(sameDivisionRanks.firstIndex(of: 1)),
            try XCTUnwrap(sameDivisionRanks.firstIndex(of: 2))
        )

        let separateDivisions = [
            team(1, division: 1), team(2, division: 2),
            team(3, division: 1), team(4, division: 2)
        ]
        let separateRows = records((1, 5, 5), (2, 5, 5), (3, 4, 6), (4, 4, 6))
        let separateGames = [
            game(1, over: 2), game(2, over: 1),
            game(1, over: 3), game(1, over: 3),
            game(4, over: 2), game(4, over: 2),
            game(2, over: 3), game(2, over: 3), game(2, over: 3),
            game(3, over: 1), game(3, over: 1), game(3, over: 1)
        ]
        XCTAssertEqual(Array(rank(separateDivisions, separateRows, separateGames).prefix(2)), [2, 1])
    }

    func testConferenceRecordBreaksTieAfterHeadToHead() {
        let teams = [
            team(1, division: 1), team(2, division: 2),
            team(3, division: 3), team(4, division: 4)
        ]
        let rows = records((1, 5, 5), (2, 5, 5), (3, 4, 6), (4, 4, 6))
        let games = [
            game(1, over: 2), game(2, over: 1),
            game(3, over: 1), game(3, over: 1),
            game(2, over: 4), game(2, over: 4)
        ]

        XCTAssertEqual(Array(rank(teams, rows, games).prefix(2)), [2, 1])
    }

    func testPointDifferentialIsFinalTiebreaker() {
        let teams = [team(1, division: 1), team(2, division: 2)]
        let rows = records((1, 5, 5, 12), (2, 5, 5, -12))
        let games = [game(1, over: 2), game(2, over: 1)]

        XCTAssertEqual(rank(teams, rows, games), [1, 2])
    }

    private func team(_ id: Int, division: Int) -> Team {
        Team(
            id: id,
            code: "T\(id)",
            city: "City \(id)",
            name: "Team \(id)",
            conference: .east,
            division: division
        )
    }

    private func records(_ values: (Int, Int, Int, Int)...) -> [Int: TeamRecord] {
        makeRecords(values.map { (id: $0.0, wins: $0.1, losses: $0.2, differential: $0.3) })
    }

    private func records(_ values: (Int, Int, Int)...) -> [Int: TeamRecord] {
        makeRecords(values.map { (id: $0.0, wins: $0.1, losses: $0.2, differential: 0) })
    }

    private func makeRecords(
        _ values: [(id: Int, wins: Int, losses: Int, differential: Int)]
    ) -> [Int: TeamRecord] {
        Dictionary(uniqueKeysWithValues: values.map { value in
            var record = TeamRecord(teamID: value.id)
            record.wins = value.wins
            record.losses = value.losses
            record.pointsFor = max(0, 1_000 + value.differential)
            record.pointsAgainst = 1_000
            return (value.id, record)
        })
    }

    private func game(_ winnerID: Int, over loserID: Int) -> StandingsGameOutcome {
        StandingsGameOutcome(
            homeTeamID: winnerID,
            awayTeamID: loserID,
            homePoints: 110,
            awayPoints: 100
        )
    }

    private func rank(
        _ teams: [Team],
        _ records: [Int: TeamRecord],
        _ games: [StandingsGameOutcome]
    ) -> [Int] {
        Season.standingsOrder(teams: teams, records: records, outcomes: games, conference: .east).map(\.teamID)
    }
}
