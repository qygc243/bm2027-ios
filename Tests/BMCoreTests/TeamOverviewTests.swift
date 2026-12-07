import Foundation
import XCTest
@testable import BMCore

final class TeamOverviewTests: XCTestCase {
    func testFreshSeasonOverviewQueriesAreEmpty() throws {
        let season = try Season(roster: .bundled())
        let teamID = season.userTeamID

        XCTAssertTrue(season.playerAverages(teamID: teamID).isEmpty)
        XCTAssertTrue(season.recentResults(for: teamID).isEmpty)
        XCTAssertNil(season.offenseRank(of: teamID))
        XCTAssertNil(season.defenseRank(of: teamID))
        XCTAssertNil(season.streak(of: teamID))
        XCTAssertTrue(season.userNews().isEmpty)
    }

    func testOverviewMetricsMatchPlayedResults() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        _ = try season.simulate(through: 30)
        let teamID = season.userTeamID
        let results = season.userResults

        var totals: [Int: (name: String, games: Int, points: Int, rebounds: Int, assists: Int)] = [:]
        for result in results {
            let box = result.home.teamID == teamID ? result.home : result.away
            for line in box.players where line.minutes > 0 {
                var total = totals[line.playerID] ?? (line.name, 0, 0, 0, 0)
                total.games += 1
                total.points += line.points
                total.rebounds += line.rebounds
                total.assists += line.assists
                totals[line.playerID] = total
            }
        }

        let averages = season.playerAverages(teamID: teamID)
        XCTAssertEqual(averages.map(\.playerID), totals.keys.sorted())
        for average in averages {
            let total = try XCTUnwrap(totals[average.playerID])
            XCTAssertEqual(average.name, total.name)
            XCTAssertEqual(average.games, total.games)
            XCTAssertEqual(average.points, Double(total.points) / Double(total.games), accuracy: 0.000_001)
            XCTAssertEqual(average.rebounds, Double(total.rebounds) / Double(total.games), accuracy: 0.000_001)
            XCTAssertEqual(average.assists, Double(total.assists) / Double(total.games), accuracy: 0.000_001)
        }

        let recent = season.recentResults(for: teamID, limit: 10)
        XCTAssertLessThanOrEqual(recent.count, 10)
        XCTAssertEqual(recent, Array(results.suffix(10)))
        XCTAssertEqual(recent.map(\.fixture.day), recent.map(\.fixture.day).sorted())
        XCTAssertTrue(recent.allSatisfy { $0.fixture.includes(teamID) })

        let offense = season.teams.sorted { lhs, rhs in
            let left = season.records[lhs.id]!
            let right = season.records[rhs.id]!
            let leftPPG = Double(left.pointsFor) / Double(left.wins + left.losses)
            let rightPPG = Double(right.pointsFor) / Double(right.wins + right.losses)
            if leftPPG != rightPPG { return leftPPG > rightPPG }
            return lhs.id < rhs.id
        }
        let defense = season.teams.sorted { lhs, rhs in
            let left = season.records[lhs.id]!
            let right = season.records[rhs.id]!
            let leftPPG = Double(left.pointsAgainst) / Double(left.wins + left.losses)
            let rightPPG = Double(right.pointsAgainst) / Double(right.wins + right.losses)
            if leftPPG != rightPPG { return leftPPG < rightPPG }
            return lhs.id < rhs.id
        }
        XCTAssertEqual(Set(season.teams.compactMap { season.offenseRank(of: $0.id) }), Set(1...30))
        XCTAssertEqual(Set(season.teams.compactMap { season.defenseRank(of: $0.id) }), Set(1...30))
        for (index, team) in offense.enumerated() {
            XCTAssertEqual(season.offenseRank(of: team.id), index + 1)
        }
        for (index, team) in defense.enumerated() {
            XCTAssertEqual(season.defenseRank(of: team.id), index + 1)
        }

        let finalResult = try XCTUnwrap(results.last)
        let expectedWin = finalResult.winnerID == teamID
        let expectedCount = results.reversed().prefix {
            ($0.winnerID == teamID) == expectedWin
        }.count
        XCTAssertEqual(season.streak(of: teamID)?.win, expectedWin)
        XCTAssertEqual(season.streak(of: teamID)?.count, expectedCount)
    }

    func testUserNewsIncludesGamesAndInjuriesInNewestFirstOrder() throws {
        var season = try Season(roster: .bundled(), seed: 7)
        _ = try season.simulate(through: 30)
        let news = season.userNews()
        let userInjuries = season.injuryLog.filter { $0.teamID == season.userTeamID }

        XCTAssertEqual(
            news.filter { isGame($0.kind) || isInjury($0.kind) }.count,
            season.userResults.count + userInjuries.count
        )
        for index in 1..<news.count {
            let previous = news[index - 1]
            let current = news[index]
            XCTAssertGreaterThanOrEqual(previous.date, current.date)
            if previous.date == current.date {
                XCTAssertFalse(isInjury(previous.kind) && isGame(current.kind))
            }
        }
    }

    private func isGame(_ kind: NewsItem.Kind) -> Bool {
        if case .game = kind { return true }
        return false
    }

    private func isInjury(_ kind: NewsItem.Kind) -> Bool {
        if case .injury = kind { return true }
        return false
    }
}
