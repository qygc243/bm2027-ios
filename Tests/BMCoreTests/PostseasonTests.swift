import Foundation
import XCTest
@testable import BMCore

final class PostseasonTests: XCTestCase {
    func testFullPostseasonBracketPreservesRegularSeasonAndArchivesChampion() throws {
        var season = try makeSeason()
        _ = try season.simulate(through: season.lastDay)
        let regularResults = season.results
        let regularRecords = season.records
        let postseason = try XCTUnwrap(season.postseason)
        let calendar = season.leagueCalendar

        for conference: Conference in [.east, .west] {
            let seeds = postseason.rankings(in: conference)
            XCTAssertEqual(seeds.count, 15)
            let initial = postseason.playInFixtures.filter { $0.conference == conference }
            XCTAssertEqual(initial.count, 2)
            let firstDay = conference == .east ? calendar.playIn.lowerBound : calendar.playIn.lowerBound + 1
            XCTAssertTrue(initial.allSatisfy { $0.fixture.day == firstDay })
            let sevenEight = try XCTUnwrap(initial.first { $0.matchup == .seventhEighth })
            let nineTen = try XCTUnwrap(initial.first { $0.matchup == .ninthTenth })
            XCTAssertEqual(sevenEight.fixture.homeID, seeds[6])
            XCTAssertEqual(sevenEight.fixture.awayID, seeds[7])
            XCTAssertEqual(nineTen.fixture.homeID, seeds[8])
            XCTAssertEqual(nineTen.fixture.awayID, seeds[9])
        }

        var deterministicCopy = season
        _ = try season.simulate(through: calendar.playIn.upperBound)
        _ = try deterministicCopy.simulate(through: calendar.playIn.upperBound)
        XCTAssertEqual(season.postseasonResults, deterministicCopy.postseasonResults)
        XCTAssertEqual(season.postseason?.playInFixtures, deterministicCopy.postseason?.playInFixtures)
        XCTAssertEqual(season.day, calendar.playoffsStartDay)
        if season.userPostseasonStatus.isAliveInPlayoffs {
            XCTAssertTrue(season.keyDates.contains { $0.kind == .secondRound })
        } else {
            XCTAssertFalse(season.keyDates.contains { $0.kind == .secondRound })
        }

        let firstRoundStart = calendar.playoffsStartDay
        if season.userPostseasonStatus.isAliveInPlayoffs {
            XCTAssertEqual(season.nextGameDay(for: season.userTeamID), firstRoundStart)
            XCTAssertEqual(season.nextFixture?.day, firstRoundStart)
            XCTAssertEqual(season.upcoming(limit: 1).first?.day, firstRoundStart)
        } else {
            XCTAssertNil(season.nextGameDay(for: season.userTeamID))
            XCTAssertNil(season.nextFixture)
        }
        let beforePostseasonResults = season.results
        let beforePostseasonRecords = season.records
        let beforePostseasonResultCount = season.postseasonResults.count
        let firstReport = try season.simulateNextDay()
        _ = try deterministicCopy.simulateNextDay()
        XCTAssertFalse(firstReport.results.isEmpty)
        XCTAssertEqual(season.postseasonResults, deterministicCopy.postseasonResults)
        XCTAssertEqual(
            season.allPostseasonSeries().map { $0.games.map(\.fixture.id) },
            deterministicCopy.allPostseasonSeries().map { $0.games.map(\.fixture.id) }
        )
        XCTAssertEqual(season.results, beforePostseasonResults)
        XCTAssertEqual(season.records, beforePostseasonRecords)
        XCTAssertEqual(
            season.postseasonResults.count,
            beforePostseasonResultCount + firstReport.results.count
        )

        try finishYear(&season)
        XCTAssertEqual(season.results, regularResults)
        XCTAssertEqual(season.records, regularRecords)
        XCTAssertEqual(season.postseasonResults.count, try XCTUnwrap(season.postseason).results.count)
        XCTAssertTrue(season.postseasonResults.allSatisfy { $0.id >= 1_000_000 })

        let allSeries = season.allPostseasonSeries()
        XCTAssertEqual(allSeries.count, 15)
        let fixtureIDs = season.playInGames.map(\.id) + allSeries.flatMap { $0.games.map(\.id) }
        XCTAssertEqual(Set(fixtureIDs).count, fixtureIDs.count)
        XCTAssertTrue(fixtureIDs.allSatisfy { $0 >= 1_000_000 })
        let firstRound = season.series(round: .firstRound)
        XCTAssertEqual(firstRound.count, 8)
        XCTAssertEqual(Set(firstRound.flatMap {
            [$0.series.higherSeedTeamID, $0.series.lowerSeedTeamID]
        }).count, 16)
        let expectedFirstRoundPairs: Set<String> = ["1-8", "4-5", "3-6", "2-7"]
        XCTAssertEqual(
            Set(firstRound.map { "\($0.series.higherSeed)-\($0.series.lowerSeed)" }),
            expectedFirstRoundPairs
        )
        for conference: Conference in [.east, .west] {
            let first = season.series(round: .firstRound, conference: conference)
            let second = season.series(round: .secondRound, conference: conference)
            XCTAssertEqual(second.count, 2)
            for series in second {
                let feederSlots = series.series.slot == 0 ? [0, 1] : [2, 3]
                let feederWinners = first.filter { feederSlots.contains($0.series.slot) }.compactMap(\.winnerID)
                XCTAssertEqual(
                    Set([series.series.higherSeedTeamID, series.series.lowerSeedTeamID]),
                    Set(feederWinners)
                )
            }
            let conferenceFinal = try XCTUnwrap(season.series(round: .conferenceFinals, conference: conference).first)
            XCTAssertEqual(conferenceFinal.series.slot, 0)
            XCTAssertEqual(
                Set([conferenceFinal.series.higherSeedTeamID, conferenceFinal.series.lowerSeedTeamID]),
                Set(second.compactMap(\.winnerID))
            )
        }
        for series in allSeries {
            let played = series.games.filter { $0.result != nil }
            XCTAssertTrue(series.isComplete)
            XCTAssertGreaterThanOrEqual(played.count, 4)
            XCTAssertLessThanOrEqual(played.count, 7)
            XCTAssertEqual(max(series.higherSeedWins, series.lowerSeedWins), 4)
            for game in played {
                let expectedHigherHome = [1, 2, 5, 7].contains(game.gameNumber)
                XCTAssertEqual(game.fixture.homeID == series.series.higherSeedTeamID, expectedHigherHome)
                XCTAssertEqual(
                    game.fixture.day,
                    calendar.playoffsStartDay + series.series.round.dayOffset + 2 * (game.gameNumber - 1)
                )
            }
        }

        for conference: Conference in [.east, .west] {
            let initialSeed = try XCTUnwrap(season.postseason?.rankings(in: conference))
            let sevenEight = try XCTUnwrap(season.postseason?.playInFixtures.first {
                $0.conference == conference && $0.matchup == .seventhEighth
            })
            let nineTen = try XCTUnwrap(season.postseason?.playInFixtures.first {
                $0.conference == conference && $0.matchup == .ninthTenth
            })
            let challenge = try XCTUnwrap(season.postseason?.playInFixtures.first {
                $0.conference == conference && $0.matchup == .eighthSeed
            })
            let sevenResult = try XCTUnwrap(season.postseasonResults.first { $0.id == sevenEight.id })
            let nineResult = try XCTUnwrap(season.postseasonResults.first { $0.id == nineTen.id })
            let challengeResult = try XCTUnwrap(season.postseasonResults.first { $0.id == challenge.id })
            let sevenLoser = sevenResult.winnerID == sevenEight.fixture.homeID
                ? sevenEight.fixture.awayID : sevenEight.fixture.homeID
            XCTAssertEqual(challenge.fixture.homeID, sevenLoser)
            XCTAssertEqual(challenge.fixture.awayID, nineResult.winnerID)
            XCTAssertEqual(season.postseason?.playoffSeed(of: sevenResult.winnerID), 7)
            XCTAssertEqual(season.postseason?.playoffSeed(of: challengeResult.winnerID), 8)
            XCTAssertEqual(challengeResult.fixture.day, calendar.playIn.upperBound)
            XCTAssertTrue(initialSeed.count >= 10)
            XCTAssertTrue(nineResult.winnerID == initialSeed[8] || nineResult.winnerID == initialSeed[9])
        }

        let finals = try XCTUnwrap(season.series(round: .finals).first)
        let eastChampion = try XCTUnwrap(season.series(round: .conferenceFinals, conference: .east).first?.winnerID)
        let westChampion = try XCTUnwrap(season.series(round: .conferenceFinals, conference: .west).first?.winnerID)
        XCTAssertEqual(
            Set([finals.series.higherSeedTeamID, finals.series.lowerSeedTeamID]),
            Set([eastChampion, westChampion])
        )
        XCTAssertEqual(finals.winnerID, season.postseason?.championID)
        XCTAssertEqual(
            finals.series.higherSeedTeamID,
            preferredFinalsHost(finals.series.higherSeedTeamID, finals.series.lowerSeedTeamID, season: season)
        )
        XCTAssertNotNil(season.postseason?.championID)
        XCTAssertFalse(season.keyDates.contains { [.secondRound, .conferenceFinals, .finalsStart].contains($0.kind) })
        var league = League(season: season)
        try league.startNextSeason()
        XCTAssertEqual(league.history.first?.champion, finals.winnerID)
        XCTAssertEqual(league.history.first?.records.count, 30)
    }

    func testMidPlayoffsSaveLoadAndLegacySeasonWithoutPostseason() throws {
        var season = try makeSeason(seed: 17)
        _ = try season.simulate(through: season.lastDay)
        _ = try season.simulate(through: season.leagueCalendar.playIn.upperBound)
        let firstRoundDay = season.leagueCalendar.playoffsStartDay
        _ = try season.simulateNextDay()
        XCTAssertEqual(season.day, firstRoundDay + 1)

        let encoded = try JSONEncoder().encode(season)
        let decoded = try JSONDecoder().decode(Season.self, from: encoded)
        XCTAssertEqual(decoded.postseason, season.postseason)
        XCTAssertEqual(decoded.postseasonResults, season.postseasonResults)
        XCTAssertEqual(decoded.results, season.results)
        XCTAssertEqual(decoded.day, season.day)

        var oldObject = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(season)) as? [String: Any])
        oldObject.removeValue(forKey: "postseason")
        let oldSeason = try JSONDecoder().decode(
            Season.self,
            from: JSONSerialization.data(withJSONObject: oldObject)
        )
        XCTAssertNil(oldSeason.postseason)
    }

    func testRoundStartKeyDatesOnlyRemainWhileUserIsAlive() throws {
        var rankingSeason = try makeSeason(seed: 2027)
        rankingSeason.aiTradingEnabled = false
        rankingSeason.setInjuriesEnabled(false)
        rankingSeason.setStaminaEnabled(false)
        _ = try rankingSeason.simulate(through: rankingSeason.lastDay)
        let userTeamID = try XCTUnwrap(rankingSeason.standings(.east).first?.teamID)
        var season = try Season(roster: .bundled(), userTeamID: userTeamID, seed: 2027)
        season.aiTradingEnabled = false
        season.setInjuriesEnabled(false)
        season.setStaminaEnabled(false)
        _ = try season.simulate(through: season.lastDay)
        XCTAssertTrue(season.userPostseasonStatus.isAliveInPlayoffs)
        if season.userPostseasonStatus.isAliveInPlayoffs {
            XCTAssertTrue(season.keyDates.contains { $0.kind == .secondRound })
        } else {
            XCTAssertFalse(season.keyDates.contains { $0.kind == .secondRound })
        }

        var sawAlive = false
        var sawInactive = false
        while season.day < season.leagueCalendar.renewalsDay {
            let status = season.userPostseasonStatus
            let conditionalDates = season.keyDates.filter {
                [.secondRound, .conferenceFinals, .finalsStart].contains($0.kind) && $0.day >= season.day
            }
            if status.isAliveInPlayoffs {
                sawAlive = true
                XCTAssertFalse(conditionalDates.isEmpty)
            } else if status == .eliminated || status == .missedPlayoffs || status == .champion {
                sawInactive = true
                XCTAssertTrue(conditionalDates.isEmpty)
            }
            let currentDay = season.day
            _ = try season.simulate(through: season.yearLastDay)
            XCTAssertGreaterThan(season.day, currentDay)
        }
        if season.userPostseasonStatus == .eliminated || season.userPostseasonStatus == .champion {
            XCTAssertFalse(season.keyDates.contains {
                [.secondRound, .conferenceFinals, .finalsStart].contains($0.kind)
            })
            sawInactive = true
        }
        XCTAssertTrue(sawAlive)
        XCTAssertTrue(sawInactive)
    }

    private func makeSeason(seed: UInt64 = 2027) throws -> Season {
        try Season(roster: .bundled(), seed: seed)
    }

    private func finishYear(_ season: inout Season) throws {
        while season.phase != .complete {
            if season.awaitingUserDraftPick {
                XCTAssertTrue(season.autoResolveUserDraftPick())
                continue
            }
            let currentDay = season.day
            _ = try season.simulate(through: season.yearLastDay)
            XCTAssertGreaterThanOrEqual(season.day, currentDay)
        }
    }

    private func preferredFinalsHost(_ firstID: Int, _ secondID: Int, season: Season) -> Int {
        let firstRecord = season.records[firstID]!
        let secondRecord = season.records[secondID]!
        if firstRecord.winRate != secondRecord.winRate {
            return firstRecord.winRate > secondRecord.winRate ? firstID : secondID
        }
        let meetings = season.results.filter {
            $0.fixture.includes(firstID) && $0.fixture.includes(secondID)
        }
        let firstWins = meetings.filter { $0.winnerID == firstID }.count
        let secondWins = meetings.filter { $0.winnerID == secondID }.count
        if firstWins != secondWins { return firstWins > secondWins ? firstID : secondID }
        if firstRecord.differential != secondRecord.differential {
            return firstRecord.differential > secondRecord.differential ? firstID : secondID
        }
        return min(firstID, secondID)
    }
}
