import Foundation
import XCTest
@testable import BMCore

final class MatchEngineTests: XCTestCase {
    func testSecondChancesAndPossessionChangesMatchSilentGames() throws {
        let season = try Season(roster: .bundled())
        let fixture = try XCTUnwrap(season.nextFixture)
        func lineup(_ id: Int) -> [Participant] {
            let players = season.roster(id)
            return season.rotation(id).compactMap { slot in
                players.first { $0.id == slot.playerID }.map { Participant(player: $0, slot: slot) }
            }
        }
        let home = lineup(fixture.homeID), away = lineup(fixture.awayID)
        var retained = 0, repeated = 0, afterFreeThrow = 0
        for seed in 1...60 {
            var rng = GameRandom(state: UInt64(seed))
            var silent = rng
            let game = MatchEngine.play(fixture, home: home, away: away, recordPlayByPlay: true, random: &rng)
            let quick = MatchEngine.play(fixture, home: home, away: away, random: &silent)
            XCTAssertEqual(quick.home, game.home)
            XCTAssertEqual(quick.away, game.away)
            XCTAssertEqual(rng.state, silent.state)
            var previousWasOffensive = false
            for (index, event) in game.playByPlay.enumerated() where event.kind != .periodEnd {
                let next = game.playByPlay[index + 1]
                guard event.clockSeconds != next.clockSeconds, next.kind != .periodEnd else { continue }
                let attack = next.kind == .steal || next.kind == .foul ? fixture.opponent(of: next.teamID) : next.teamID
                switch event.kind {
                case .periodStart:
                    if event.period <= 4 {
                        XCTAssertEqual(attack, [1, 4].contains(event.period) ? fixture.homeID : fixture.awayID)
                    }
                case .offensiveRebound:
                    retained += 1
                    if previousWasOffensive { repeated += 1 }
                    if game.playByPlay[index - 1].kind == .freeThrowMissed { afterFreeThrow += 1 }
                    XCTAssertEqual(attack, event.teamID)
                case .steal, .defensiveRebound:
                    XCTAssertEqual(attack, event.teamID)
                default:
                    XCTAssertEqual(attack, fixture.opponent(of: event.teamID))
                }
                previousWasOffensive = event.kind == .offensiveRebound
            }
        }
        XCTAssertGreaterThan(retained, 0)
        XCTAssertGreaterThan(repeated, 0)
        XCTAssertGreaterThan(afterFreeThrow, 0)
    }

    private struct PlayerTotals {
        var games = 0
        var points = 0
        var rebounds = 0
        var assists = 0
        var steals = 0
        var blocks = 0
        var threeMade = 0
    }

    private struct SeasonMetrics {
        let seed: UInt64
        let points: Double
        let fieldGoalPercentage: Double
        let threePointAttempts: Double
        let threePointPercentage: Double
        let freeThrowAttempts: Double
        let freeThrowPercentage: Double
        let rebounds: Double
        let assists: Double
        let steals: Double
        let blocks: Double
        let turnovers: Double
        let minimumTeamPoints: Double
        let maximumTeamPoints: Double
        let pointsInRangePercentage: Double
        let pointStandardDeviation: Double
        let leadingPointsPerGame: Double
        let leadingReboundsPerGame: Double
        let leadingAssistsPerGame: Double
        let leadingStealsPerGame: Double
        let leadingBlocksPerGame: Double
        let leadingThreesPerGame: Double
        let fiftyPointGames: Int
        let sixtyPointGames: Int
        let maximumThrees: Int
        let maximumRebounds: Int
        let maximumAssists: Int
        let gamesOver13Threes: Int
        let gamesOver27Rebounds: Int
        let gamesOver22Assists: Int
        let maximumPlayerPoints: Int
        let belowRangeGames: Int
        let aboveRangeGames: Int
        let teamReboundSpread: Double
        let teamAssistSpread: Double
        let bestWins: Int
        let bestLosses: Int
        let worstWins: Int
        let worstLosses: Int
        let strengthWinSpearman: Double

        var row: String {
            [
                "\(seed)",
                formatted(points), formatted(fieldGoalPercentage), formatted(threePointAttempts),
                formatted(threePointPercentage), formatted(freeThrowAttempts), formatted(freeThrowPercentage),
                formatted(rebounds), formatted(assists), formatted(steals), formatted(blocks), formatted(turnovers),
                "\(formatted(minimumTeamPoints))–\(formatted(maximumTeamPoints))",
                formatted(pointsInRangePercentage), formatted(pointStandardDeviation),
                "\(formatted(leadingPointsPerGame))/\(formatted(leadingReboundsPerGame))/\(formatted(leadingAssistsPerGame))"
                    + "/\(formatted(leadingStealsPerGame))/\(formatted(leadingBlocksPerGame))/\(formatted(leadingThreesPerGame))",
                "\(fiftyPointGames)/\(sixtyPointGames)",
                "\(maximumPlayerPoints)/\(maximumThrees)/\(maximumRebounds)/\(maximumAssists)",
                "\(belowRangeGames)/\(aboveRangeGames)",
                "\(formatted(teamReboundSpread))/\(formatted(teamAssistSpread))",
                "\(bestWins)-\(bestLosses)/\(worstWins)-\(worstLosses)",
                formatted(strengthWinSpearman)
            ].joined(separator: " | ")
        }

        private func formatted(_ value: Double) -> String { String(format: "%.2f", value) }
    }

    func testFullSeasonIsDeterministic() throws {
        let first = try simulateSeason(seed: 2027)
        let second = try simulateSeason(seed: 2027)
        XCTAssertEqual(first.results, second.results)
    }

    func testSeasonCalibrationAndAccounting() throws {
        let seeds: [UInt64] = [42, 2_024, 2_025, 2_026, 2_028, 1_337, 12_345, 65_537, 8_675_309, 1_000_003]
        let started = Date()
        var metrics: [SeasonMetrics] = []
        var violations: [String: Int] = [:]
        var order: [String] = []
        print("M1.4 calibration metrics")
        print("seed | PTS FG% 3PA 3P% FTA FT% REB AST STL BLK TOV | team PPG min–max | 85–145% SD | leaders P/R/A/S/B/3PM | 50+/60+ | max PTS/3PM/REB/AST | low/high | team RPG/APG spread | best/worst W-L | strength/wins Spearman")

        for seed in seeds {
            let season = try simulateSeason(seed: seed)
            XCTAssertEqual(season.results.count, 1_230)
            for (gameIndex, result) in season.results.enumerated() {
                assertAccounting(result, gameIndex: gameIndex)
            }
            let measured = measure(seed: seed, season: season)
            metrics.append(measured)
            print(measured.row)
            for (item, count) in calibrationViolations(measured) {
                if violations[item] == nil { order.append(item) }
                violations[item, default: 0] += count
            }
        }

        print("Calibration violations across \(seeds.count) seasons (allowed <= 3 per item)")
        for item in order where violations[item, default: 0] > 0 {
            print("\(item): \(violations[item, default: 0])")
        }
        for item in order {
            XCTAssertLessThanOrEqual(violations[item, default: 0], 3,
                "\(item): \(violations[item, default: 0]) violations across \(seeds.count) seasons")
        }

        XCTAssertGreaterThanOrEqual(metrics.reduce(0) { $0 + $1.sixtyPointGames }, 1)
        print(String(format: "Calibration runtime: %.3f seconds", Date().timeIntervalSince(started)))
    }

    private func simulateSeason(seed: UInt64) throws -> Season {
        var season = try Season(roster: .bundled(), seed: seed)
        season.trainingEnabled = false
        season.aiTradingEnabled = false
        _ = try season.simulate(through: season.lastDay)
        return season
    }

    private func assertAccounting(_ result: GameResult, gameIndex: Int) {
        XCTAssertNotEqual(result.home.points, result.away.points, "Game \(gameIndex) ended tied")
        for side in [result.home, result.away] {
            let overtimePeriods = side.periods.count - 4
            XCTAssertEqual(side.minutes, 240 + 25 * overtimePeriods, "Team \(side.teamID), game \(gameIndex)")
            let calculatedPoints = 2 * (side.insideMade + side.midMade) + 3 * side.threeMade + side.freeThrowsMade
            XCTAssertEqual(side.points, calculatedPoints, "Team \(side.teamID), game \(gameIndex)")
            XCTAssertLessThanOrEqual(side.insideMade, side.insideAttempted, "Team \(side.teamID), game \(gameIndex)")
            XCTAssertLessThanOrEqual(side.midMade, side.midAttempted, "Team \(side.teamID), game \(gameIndex)")
            XCTAssertLessThanOrEqual(side.threeMade, side.threeAttempted, "Team \(side.teamID), game \(gameIndex)")
            XCTAssertEqual(side.points, side.periods.reduce(0, +), "Team \(side.teamID), game \(gameIndex)")
            for player in side.players {
                let playerPoints = 2 * (player.insideMade + player.midMade) + 3 * player.threeMade + player.freeThrowsMade
                XCTAssertEqual(player.points, playerPoints, "\(player.name), game \(gameIndex)")
                XCTAssertLessThanOrEqual(player.insideMade, player.insideAttempted, "\(player.name), game \(gameIndex)")
                XCTAssertLessThanOrEqual(player.midMade, player.midAttempted, "\(player.name), game \(gameIndex)")
                XCTAssertLessThanOrEqual(player.threeMade, player.threeAttempted, "\(player.name), game \(gameIndex)")
                XCTAssertLessThanOrEqual(player.fouls, 6, "\(player.name), game \(gameIndex)")
            }
        }
    }

    private func measure(seed: UInt64, season: Season) -> SeasonMetrics {
        let results = season.results
        let teamGameCount = results.count * 2
        let teamGames = results.flatMap { [$0.home, $0.away] }
        let pointsByGame = teamGames.map(\.points)
        let meanPoints = Double(pointsByGame.reduce(0, +)) / Double(teamGameCount)
        let pointStandardDeviation = sqrt(pointsByGame.reduce(0.0) {
            $0 + pow(Double($1) - meanPoints, 2)
        } / Double(teamGameCount))
        let pointsInRange = pointsByGame.filter { (85...145).contains($0) }.count
        let belowRangeGames = pointsByGame.filter { $0 < 85 }.count
        let aboveRangeGames = pointsByGame.filter { $0 > 145 }.count

        var totalPoints = 0
        var totalMakes = 0
        var totalAttempts = 0
        var totalThreeMade = 0
        var totalThreeAttempts = 0
        var totalFreeThrowsMade = 0
        var totalFreeThrowsAttempted = 0
        var totalRebounds = 0
        var totalAssists = 0
        var totalSteals = 0
        var totalBlocks = 0
        var totalTurnovers = 0
        var teamPoints: [Int: Int] = [:]
        var teamRebounds: [Int: Int] = [:]
        var teamAssists: [Int: Int] = [:]
        var teamGamesPlayed: [Int: Int] = [:]
        var playerTotals: [Int: PlayerTotals] = [:]
        var fiftyPointGames = 0
        var sixtyPointGames = 0
        var maximumThrees = 0
        var maximumRebounds = 0
        var maximumAssists = 0
        var gamesOver13Threes = 0
        var gamesOver27Rebounds = 0
        var gamesOver22Assists = 0
        var maximumPlayerPoints = 0

        for result in results {
            for side in [result.home, result.away] {
                totalPoints += side.points
                totalMakes += side.made
                totalAttempts += side.attempted
                totalThreeMade += side.threeMade
                totalThreeAttempts += side.threeAttempted
                totalFreeThrowsMade += side.freeThrowsMade
                totalFreeThrowsAttempted += side.freeThrowsAttempted
                totalRebounds += side.rebounds
                totalAssists += side.assists
                totalSteals += side.steals
                totalBlocks += side.blocks
                totalTurnovers += side.turnovers
                teamPoints[side.teamID, default: 0] += side.points
                teamRebounds[side.teamID, default: 0] += side.rebounds
                teamAssists[side.teamID, default: 0] += side.assists
                teamGamesPlayed[side.teamID, default: 0] += 1

                for player in side.players where player.minutes > 0 {
                    var totals = playerTotals[player.playerID, default: PlayerTotals()]
                    totals.games += 1
                    totals.points += player.points
                    totals.rebounds += player.rebounds
                    totals.assists += player.assists
                    totals.steals += player.steals
                    totals.blocks += player.blocks
                    totals.threeMade += player.threeMade
                    playerTotals[player.playerID] = totals
                    if player.points >= 50 { fiftyPointGames += 1 }
                    if player.points >= 60 { sixtyPointGames += 1 }
                    maximumPlayerPoints = max(maximumPlayerPoints, player.points)
                    maximumThrees = max(maximumThrees, player.threeMade)
                    maximumRebounds = max(maximumRebounds, player.rebounds)
                    maximumAssists = max(maximumAssists, player.assists)
                    if player.threeMade > 13 { gamesOver13Threes += 1 }
                    if player.rebounds > 27 { gamesOver27Rebounds += 1 }
                    if player.assists > 22 { gamesOver22Assists += 1 }
                }
            }
        }

        let eligiblePlayers = playerTotals.values.filter { $0.games >= 58 }
        func leader(_ value: KeyPath<PlayerTotals, Int>) -> Double {
            eligiblePlayers.map { Double($0[keyPath: value]) / Double($0.games) }.max() ?? 0
        }
        let teamPointAverages = teamPoints.map { Double($0.value) / Double(teamGamesPlayed[$0.key, default: 1]) }
        let teamReboundAverages = teamRebounds.map { Double($0.value) / Double(teamGamesPlayed[$0.key, default: 1]) }
        let teamAssistAverages = teamAssists.map { Double($0.value) / Double(teamGamesPlayed[$0.key, default: 1]) }
        let playersByID = Dictionary(uniqueKeysWithValues: season.players.map { ($0.id, $0) })
        let teamStrengths = season.teams.map { team in
            let rotation = season.rotation(team.id)
            let minutes = max(1, rotation.reduce(0) { $0 + $1.minutes })
            return rotation.reduce(0.0) {
                $0 + Double($1.minutes * (playersByID[$1.playerID]?.rating ?? 0))
            } / Double(minutes)
        }
        let teamRecords = season.teams.compactMap { season.records[$0.id] }
        let bestRecord = teamRecords.max { $0.wins < $1.wins }
        let worstRecord = teamRecords.min { $0.wins < $1.wins }

        return SeasonMetrics(
            seed: seed,
            points: Double(totalPoints) / Double(teamGameCount),
            fieldGoalPercentage: 100 * Double(totalMakes) / Double(totalAttempts),
            threePointAttempts: Double(totalThreeAttempts) / Double(teamGameCount),
            threePointPercentage: 100 * Double(totalThreeMade) / Double(totalThreeAttempts),
            freeThrowAttempts: Double(totalFreeThrowsAttempted) / Double(teamGameCount),
            freeThrowPercentage: 100 * Double(totalFreeThrowsMade) / Double(totalFreeThrowsAttempted),
            rebounds: Double(totalRebounds) / Double(teamGameCount),
            assists: Double(totalAssists) / Double(teamGameCount),
            steals: Double(totalSteals) / Double(teamGameCount),
            blocks: Double(totalBlocks) / Double(teamGameCount),
            turnovers: Double(totalTurnovers) / Double(teamGameCount),
            minimumTeamPoints: teamPointAverages.min() ?? 0,
            maximumTeamPoints: teamPointAverages.max() ?? 0,
            pointsInRangePercentage: 100 * Double(pointsInRange) / Double(teamGameCount),
            pointStandardDeviation: pointStandardDeviation,
            leadingPointsPerGame: leader(\.points),
            leadingReboundsPerGame: leader(\.rebounds),
            leadingAssistsPerGame: leader(\.assists),
            leadingStealsPerGame: leader(\.steals),
            leadingBlocksPerGame: leader(\.blocks),
            leadingThreesPerGame: leader(\.threeMade),
            fiftyPointGames: fiftyPointGames,
            sixtyPointGames: sixtyPointGames,
            maximumThrees: maximumThrees,
            maximumRebounds: maximumRebounds,
            maximumAssists: maximumAssists,
            gamesOver13Threes: gamesOver13Threes,
            gamesOver27Rebounds: gamesOver27Rebounds,
            gamesOver22Assists: gamesOver22Assists,
            maximumPlayerPoints: maximumPlayerPoints,
            belowRangeGames: belowRangeGames,
            aboveRangeGames: aboveRangeGames,
            teamReboundSpread: (teamReboundAverages.max() ?? 0) - (teamReboundAverages.min() ?? 0),
            teamAssistSpread: (teamAssistAverages.max() ?? 0) - (teamAssistAverages.min() ?? 0),
            bestWins: bestRecord?.wins ?? 0,
            bestLosses: bestRecord?.losses ?? 0,
            worstWins: worstRecord?.wins ?? 0,
            worstLosses: worstRecord?.losses ?? 0,
            strengthWinSpearman: spearmanRankCorrelation(teamStrengths, teamRecords.map { Double($0.wins) })
        )
    }

    private func spearmanRankCorrelation(_ first: [Double], _ second: [Double]) -> Double {
        guard first.count == second.count, !first.isEmpty else { return 0 }

        func ranks(_ values: [Double]) -> [Double] {
            let orderedIndices = values.indices.sorted { values[$0] < values[$1] }
            var result = Array(repeating: 0.0, count: values.count)
            var start = 0
            while start < orderedIndices.count {
                var end = start + 1
                while end < orderedIndices.count && values[orderedIndices[start]] == values[orderedIndices[end]] {
                    end += 1
                }
                let rank = Double(start + 1 + end) / 2
                for position in start..<end {
                    result[orderedIndices[position]] = rank
                }
                start = end
            }
            return result
        }

        let firstRanks = ranks(first)
        let secondRanks = ranks(second)
        let meanRank = Double(first.count + 1) / 2
        let covariance = zip(firstRanks, secondRanks).reduce(0.0) {
            $0 + ($1.0 - meanRank) * ($1.1 - meanRank)
        }
        let firstVariance = firstRanks.reduce(0.0) { $0 + pow($1 - meanRank, 2) }
        let secondVariance = secondRanks.reduce(0.0) { $0 + pow($1 - meanRank, 2) }
        return covariance / sqrt(firstVariance * secondVariance)
    }

    private func calibrationViolations(_ m: SeasonMetrics) -> [(String, Int)] {
        func range<T: Comparable>(_ name: String, _ value: T, _ bounds: ClosedRange<T>) -> (String, Int) {
            (name, bounds.contains(value) ? 0 : 1)
        }
        func check(_ name: String, _ ok: Bool) -> (String, Int) { (name, ok ? 0 : 1) }
        return [
            range("PTS", m.points, 110.0...118.0),
            range("FG%", m.fieldGoalPercentage, 46.0...48.0),
            range("3PA", m.threePointAttempts, 35.0...40.0),
            range("3P%", m.threePointPercentage, 35.0...37.0),
            range("FTA", m.freeThrowAttempts, 20.0...25.0),
            range("FT%", m.freeThrowPercentage, 76.0...80.0),
            range("REB", m.rebounds, 42.0...46.0),
            range("AST", m.assists, 24.0...28.0),
            range("STL", m.steals, 7.0...9.0),
            range("BLK", m.blocks, 4.0...6.0),
            range("TOV", m.turnovers, 12.0...15.0),
            check("minimum team PPG >= 100", m.minimumTeamPoints >= 100),
            check("maximum team PPG <= 123", m.maximumTeamPoints <= 123),
            check("points in range >= 96%", m.pointsInRangePercentage >= 96),
            range("point SD", m.pointStandardDeviation, 11.0...15.0),
            range("leading PPG", m.leadingPointsPerGame, 29.5...35.0),
            range("leading RPG", m.leadingReboundsPerGame, 12.0...15.0),
            range("leading APG", m.leadingAssistsPerGame, 9.0...12.0),
            range("leading SPG", m.leadingStealsPerGame, 1.8...2.5),
            range("leading BPG", m.leadingBlocksPerGame, 2.5...3.8),
            range("leading 3PM/G", m.leadingThreesPerGame, 4.0...5.0),
            range("50+ games 3...18", m.fiftyPointGames, 3...18),
            range("60+ games 0...3", m.sixtyPointGames, 0...3),
            ("player games 3PM > 13", m.gamesOver13Threes),
            ("player games REB > 27", m.gamesOver27Rebounds),
            ("player games AST > 22", m.gamesOver22Assists),
            range("team RPG spread", m.teamReboundSpread, 5.0...10.0),
            range("team APG spread", m.teamAssistSpread, 5.0...10.0),
            check("best wins >= 54", m.bestWins >= 54),
            check("worst wins <= 27", m.worstWins <= 27),
            check("strength/wins Spearman >= 0.6", m.strengthWinSpearman >= 0.6),
        ]
    }
}
