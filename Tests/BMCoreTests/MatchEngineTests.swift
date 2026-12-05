import Foundation
import XCTest
@testable import BMCore

final class MatchEngineTests: XCTestCase {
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
        let seeds: [UInt64] = [1, 7, 2027]
        let started = Date()
        var metrics: [SeasonMetrics] = []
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
            assertCalibration(measured)
        }

        XCTAssertGreaterThanOrEqual(metrics.reduce(0) { $0 + $1.sixtyPointGames }, 1)
        print(String(format: "Calibration runtime: %.3f seconds", Date().timeIntervalSince(started)))
    }

    private func simulateSeason(seed: UInt64) throws -> Season {
        var season = try Season(roster: .bundled(), seed: seed)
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

    private func assertCalibration(_ metrics: SeasonMetrics) {
        XCTAssertTrue((110.0...118.0).contains(metrics.points), "Seed \(metrics.seed): PTS \(metrics.points)")
        XCTAssertTrue((46.0...48.0).contains(metrics.fieldGoalPercentage), "Seed \(metrics.seed): FG% \(metrics.fieldGoalPercentage)")
        XCTAssertTrue((35.0...40.0).contains(metrics.threePointAttempts), "Seed \(metrics.seed): 3PA \(metrics.threePointAttempts)")
        XCTAssertTrue((35.0...37.0).contains(metrics.threePointPercentage), "Seed \(metrics.seed): 3P% \(metrics.threePointPercentage)")
        XCTAssertTrue((20.0...25.0).contains(metrics.freeThrowAttempts), "Seed \(metrics.seed): FTA \(metrics.freeThrowAttempts)")
        XCTAssertTrue((76.0...80.0).contains(metrics.freeThrowPercentage), "Seed \(metrics.seed): FT% \(metrics.freeThrowPercentage)")
        XCTAssertTrue((42.0...46.0).contains(metrics.rebounds), "Seed \(metrics.seed): REB \(metrics.rebounds)")
        XCTAssertTrue((24.0...28.0).contains(metrics.assists), "Seed \(metrics.seed): AST \(metrics.assists)")
        XCTAssertTrue((7.0...9.0).contains(metrics.steals), "Seed \(metrics.seed): STL \(metrics.steals)")
        XCTAssertTrue((4.0...6.0).contains(metrics.blocks), "Seed \(metrics.seed): BLK \(metrics.blocks)")
        XCTAssertTrue((12.0...15.0).contains(metrics.turnovers), "Seed \(metrics.seed): TOV \(metrics.turnovers)")
        XCTAssertGreaterThanOrEqual(metrics.minimumTeamPoints, 104, "Seed \(metrics.seed): minimum team PPG")
        XCTAssertLessThanOrEqual(metrics.maximumTeamPoints, 123, "Seed \(metrics.seed): maximum team PPG")
        XCTAssertGreaterThanOrEqual(metrics.pointsInRangePercentage, 96, "Seed \(metrics.seed): points in range")
        XCTAssertTrue((11.0...15.0).contains(metrics.pointStandardDeviation),
            "Seed \(metrics.seed): point standard deviation \(metrics.pointStandardDeviation)")
        XCTAssertTrue((29.5...35.0).contains(metrics.leadingPointsPerGame), "Seed \(metrics.seed): leading PPG \(metrics.leadingPointsPerGame)")
        XCTAssertTrue((12.0...15.0).contains(metrics.leadingReboundsPerGame), "Seed \(metrics.seed): leading RPG \(metrics.leadingReboundsPerGame)")
        XCTAssertTrue((9.0...12.0).contains(metrics.leadingAssistsPerGame), "Seed \(metrics.seed): leading APG \(metrics.leadingAssistsPerGame)")
        XCTAssertTrue((1.8...2.5).contains(metrics.leadingStealsPerGame), "Seed \(metrics.seed): leading SPG \(metrics.leadingStealsPerGame)")
        XCTAssertTrue((2.5...3.8).contains(metrics.leadingBlocksPerGame), "Seed \(metrics.seed): leading BPG \(metrics.leadingBlocksPerGame)")
        XCTAssertTrue((4.0...5.0).contains(metrics.leadingThreesPerGame), "Seed \(metrics.seed): leading 3PM/G \(metrics.leadingThreesPerGame)")
        XCTAssertTrue((3...18).contains(metrics.fiftyPointGames), "Seed \(metrics.seed): 50+ games \(metrics.fiftyPointGames)")
        XCTAssertTrue((0...3).contains(metrics.sixtyPointGames), "Seed \(metrics.seed): 60+ games \(metrics.sixtyPointGames)")
        XCTAssertLessThanOrEqual(metrics.maximumThrees, 13, "Seed \(metrics.seed): maximum 3PM \(metrics.maximumThrees)")
        XCTAssertLessThanOrEqual(metrics.maximumRebounds, 27, "Seed \(metrics.seed): maximum REB \(metrics.maximumRebounds)")
        XCTAssertLessThanOrEqual(metrics.maximumAssists, 22, "Seed \(metrics.seed): maximum AST \(metrics.maximumAssists)")
        XCTAssertTrue((5.0...10.0).contains(metrics.teamReboundSpread), "Seed \(metrics.seed): team RPG spread \(metrics.teamReboundSpread)")
        XCTAssertTrue((5.0...10.0).contains(metrics.teamAssistSpread), "Seed \(metrics.seed): team APG spread \(metrics.teamAssistSpread)")
        XCTAssertGreaterThanOrEqual(metrics.bestWins, 54, "Seed \(metrics.seed): best record \(metrics.bestWins)-\(metrics.bestLosses)")
        XCTAssertLessThanOrEqual(metrics.worstWins, 27, "Seed \(metrics.seed): worst record \(metrics.worstWins)-\(metrics.worstLosses)")
        XCTAssertGreaterThanOrEqual(metrics.strengthWinSpearman, 0.6, "Seed \(metrics.seed): strength/wins Spearman \(metrics.strengthWinSpearman)")
    }
}
