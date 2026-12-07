import Foundation
import XCTest
@testable import BMCore

final class AwardsTests: XCTestCase {
    func testAwardFormulasAndProratedGamesThreshold() {
        var line = PlayerLine(playerID: 1, name: "Synthetic", minutes: 30)
        line.threeMade = 2
        line.threeAttempted = 4
        line.insideMade = 3
        line.insideAttempted = 5
        line.midMade = 1
        line.midAttempted = 2
        line.freeThrowsMade = 2
        line.freeThrowsAttempted = 3
        line.offensiveRebounds = 2
        line.defensiveRebounds = 3
        line.assists = 4
        line.steals = 1
        line.blocks = 1
        line.fouls = 2
        let totals = PlayerSeasonTotals(lines: [line])

        XCTAssertEqual(AwardCalculations.efficiency(totals: totals, wins: 1), 18.52, accuracy: 0.0001)
        XCTAssertEqual(AwardCalculations.defense(totals: totals, wins: 1, slot: 1), 17, accuracy: 0.0001)
        XCTAssertEqual(AwardCalculations.defense(totals: totals, wins: 1, slot: 14), 10.5, accuracy: 0.0001)
        XCTAssertEqual(AwardCalculations.defense(totals: totals, wins: 1, slot: 99), 10.5, accuracy: 0.0001)
        XCTAssertEqual(AwardCalculations.gamesThreshold(gamesPlayed: 0), 0)
        XCTAssertEqual(AwardCalculations.gamesThreshold(gamesPlayed: 1), 1)
        XCTAssertEqual(AwardCalculations.gamesThreshold(gamesPlayed: 41), 30)
        XCTAssertEqual(AwardCalculations.gamesThreshold(gamesPlayed: 82), 60)
        XCTAssertEqual(AwardCalculations.coachExpectedWins(rank: 1), 65.6, accuracy: 0.0001)
        XCTAssertEqual(AwardCalculations.coachExpectedWins(rank: 30), 16.4, accuracy: 0.0001)
    }

    func testSeasonAwardsRacesSummaryHonorsAndArchiveRoundTrip() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        let honorsBeforeSeason = Dictionary(uniqueKeysWithValues: season.players.map { ($0.id, $0.honors) })
        _ = try season.simulate(through: season.lastDay)

        let mvpRace = season.awardRace(for: .mvp)
        XCTAssertEqual(mvpRace.requiredGames, 60)
        XCTAssertTrue(mvpRace.players.filter { $0.exclusionReason == nil }.allSatisfy { $0.seed <= 4 })
        let defenseRace = season.awardRace(for: .defense)
        XCTAssertTrue(defenseRace.players.filter { $0.exclusionReason == nil }.allSatisfy { $0.seed <= 8 })
        let rookieRace = season.awardRace(for: .rookie)
        let playersByID = Dictionary(uniqueKeysWithValues: season.players.map { ($0.id, $0) })
        XCTAssertTrue(rookieRace.players.allSatisfy { playersByID[$0.playerID]?.yearsLeague == 0 })
        let sixthRace = season.awardRace(for: .sixthMan)
        XCTAssertTrue(sixthRace.players.allSatisfy {
            Double($0.totals.starts) * 100 / Double($0.totals.games) <= 30
        })
        XCTAssertFalse(season.awardRace(for: .coach).coaches.isEmpty)

        while season.summary == nil {
            _ = try season.simulateNextDay()
        }
        let awards = try XCTUnwrap(season.awards)
        let summary = try XCTUnwrap(season.summary)
        XCTAssertEqual(summary.awards, awards)
        XCTAssertEqual(summary.allTeams.count, 30)
        XCTAssertEqual(awards.leaders.count, 6)
        XCTAssertNotNil(awards.mvp)
        XCTAssertNotNil(awards.defense)
        XCTAssertNotNil(awards.coach)
        XCTAssertNotNil(awards.fmvp)
        XCTAssertLessThanOrEqual(try XCTUnwrap(awards.mvp).seed ?? 30, 4)
        XCTAssertLessThanOrEqual(try XCTUnwrap(awards.defense).seed ?? 30, 8)

        for family in [awards.allLeagueTeams, awards.allDefenseTeams] {
            let allPlayers = family.flatMap { $0 }
            XCTAssertEqual(Set(allPlayers.map(\.playerID)).count, allPlayers.count)
            for team in family {
                XCTAssertEqual(team.count, AwardSelectionGroup.rosterOrder.count)
                XCTAssertEqual(team.compactMap(\.selectionGroup), AwardSelectionGroup.rosterOrder)
                XCTAssertEqual(team.map { selectionGroup(for: $0.position) }, AwardSelectionGroup.rosterOrder)
            }
        }
        XCTAssertEqual(Set(awards.leaders.map(\.category.rawValue)).count, 6)
        if let rookie = awards.rookie {
            XCTAssertEqual(playersByID[rookie.playerID]?.yearsLeague, 0)
        }
        XCTAssertTrue(awards.allLeagueTeams.flatMap { $0 }.allSatisfy { $0.totals.games >= 60 })

        let championID = try XCTUnwrap(season.postseason?.championID)
        let finals = try XCTUnwrap(season.allPostseasonSeries().first { $0.series.round == .finals })
        let finalsLines = finals.games.compactMap(\.result).flatMap { [$0.home, $0.away] }
            .flatMap(\.players).filter { $0.playerID == awards.fmvp?.playerID && $0.minutes > 0 }
        XCTAssertEqual(awards.fmvp?.totals.games, finalsLines.count)
        XCTAssertEqual(awards.fmvp?.totals.points, finalsLines.reduce(0) { $0 + $1.points })
        let coachRace = season.awardRace(for: .coach)
        let winningCoach = try XCTUnwrap(awards.coach)
        XCTAssertEqual(
            winningCoach.score,
            Double(winningCoach.wins) - winningCoach.expectedWins,
            accuracy: 0.0001
        )
        XCTAssertEqual(coachRace.coaches.first?.coachID, winningCoach.coachID)

        for player in season.players {
            let before = try XCTUnwrap(honorsBeforeSeason[player.id])
            let current = player.honors
            func has(_ id: Int?, _ playerID: Int) -> Int { id == playerID ? 1 : 0 }
            XCTAssertEqual(current.mvps, before.mvps + has(awards.mvp?.playerID, player.id))
            XCTAssertEqual(current.fmvps, before.fmvps + has(awards.fmvp?.playerID, player.id))
            XCTAssertEqual(current.dpoy, before.dpoy + has(awards.defense?.playerID, player.id))
            XCTAssertEqual(current.bestRookie, before.bestRookie + has(awards.rookie?.playerID, player.id))
            XCTAssertEqual(current.sixmans, before.sixmans + has(awards.sixthMan?.playerID, player.id))
            for index in 0..<3 {
                let allTeamCount = awards.allLeagueTeams[index].filter { $0.playerID == player.id }.count
                let defenseCount = awards.allDefenseTeams[index].filter { $0.playerID == player.id }.count
                let previousAllTeam = [before.allTeam1, before.allTeam2, before.allTeam3][index]
                let previousDefense = [before.defTeam1, before.defTeam2, before.defTeam3][index]
                XCTAssertEqual([current.allTeam1, current.allTeam2, current.allTeam3][index], previousAllTeam + allTeamCount)
                XCTAssertEqual([current.defTeam1, current.defTeam2, current.defTeam3][index], previousDefense + defenseCount)
            }
            for leader in awards.leaders where leader.player.playerID == player.id {
                switch leader.category {
                case .points: XCTAssertEqual(current.bestScorers, before.bestScorers + 1)
                case .rebounds: XCTAssertEqual(current.bestRebounders, before.bestRebounders + 1)
                case .assists: XCTAssertEqual(current.bestPassers, before.bestPassers + 1)
                case .steals: XCTAssertEqual(current.bestStealers, before.bestStealers + 1)
                case .blocks: XCTAssertEqual(current.bestBlockers, before.bestBlockers + 1)
                case .threePointers: XCTAssertEqual(current.best3ptsers, before.best3ptsers + 1)
                }
            }
            XCTAssertEqual(current.rings, before.rings + (player.teamID == championID ? 1 : 0))
        }

        let encoded = try JSONEncoder().encode(season)
        var loaded = try JSONDecoder().decode(Season.self, from: encoded)
        XCTAssertEqual(loaded.awards, awards)
        XCTAssertEqual(loaded.summary, summary)
        let savedHonors = Dictionary(uniqueKeysWithValues: loaded.players.map { ($0.id, honorValues($0.honors)) })
        loaded.finalizeAwardsIfNeeded()
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: loaded.players.map { ($0.id, honorValues($0.honors)) }), savedHonors)

        while season.day <= season.yearLastDay {
            if season.awaitingUserDraftPick {
                XCTAssertTrue(season.autoResolveUserDraftPick())
                continue
            }
            _ = try season.simulateNextDay()
        }
        let honorsAtSeasonEnd = Dictionary(uniqueKeysWithValues: season.players.map { ($0.id, honorValues($0.honors)) })
        var league = League(season: season, history: [])
        try league.startNextSeason()
        let archive = try XCTUnwrap(league.history.first)
        XCTAssertEqual(archive.champion, championID)
        XCTAssertEqual(archive.awards, awards)
        XCTAssertEqual(archive.summary, summary)
        for player in league.season.players {
            if let expected = honorsAtSeasonEnd[player.id] {
                XCTAssertEqual(honorValues(player.honors), expected)
            } else {
                XCTAssertTrue(honorValues(player.honors).allSatisfy { $0 == 0 })
            }
        }
    }

    func testOldSeasonSaveDecodesWithoutAwardsFields() throws {
        let season = try Season(roster: .bundled(), seed: 91)
        let encoded = try JSONEncoder().encode(season)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        for key in ["awards", "summary", "awardsHonorsApplied", "summaryPromptDismissed", "preseasonStrength"] {
            object.removeValue(forKey: key)
        }
        let oldSave = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(Season.self, from: oldSave)
        XCTAssertNil(decoded.awards)
        XCTAssertNil(decoded.summary)
        XCTAssertFalse(decoded.summaryPromptDismissed)
        XCTAssertEqual(decoded.preseasonStrength.count, 30)
    }

    private func honorValues(_ honors: PlayerHonors) -> [Int] {
        [
            honors.allStars, honors.allStarsMvps, honors.allTeam1, honors.allTeam2, honors.allTeam3,
            honors.best3ptsers, honors.bestBlockers, honors.bestPassers, honors.bestRebounders,
            honors.bestRookie, honors.bestScorers, honors.bestStealers,
            honors.defTeam1, honors.defTeam2, honors.defTeam3, honors.dpoy, honors.fmvps, honors.rings,
            honors.mvps, honors.sixmans
        ]
    }

    private func selectionGroup(for position: Position) -> AwardSelectionGroup {
        switch position {
        case .pointGuard, .shootingGuard: return .guardPosition
        case .smallForward, .powerForward: return .forward
        case .center: return .center
        }
    }
}
