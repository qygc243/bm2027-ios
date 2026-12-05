import Foundation
import XCTest
@testable import BMCore

final class ConditionTests: XCTestCase {
    func testFullSeasonWithConditionsIsDeterministic() throws {
        let first = try simulateFullSeason(seed: 2027)
        let second = try simulateFullSeason(seed: 2027)

        XCTAssertEqual(first.results, second.results)
        XCTAssertEqual(first.injuryLog, second.injuryLog)
        XCTAssertEqual(first.players.map(\.injuryState), second.players.map(\.injuryState))
        XCTAssertEqual(first.players.map(\.energy), second.players.map(\.energy))
    }

    func testDailyInjuriesNeverPlayAndEnergyStaysInRange() throws {
        var season = try Season(roster: .bundled(), seed: 7)
        XCTAssertTrue(season.players.allSatisfy { $0.energy == 99 })

        while season.day <= season.lastDay {
            let day = season.day
            let injuredBeforeDay = Set(season.players.filter {
                $0.teamID > 0 && $0.injuryState > 0
            }.map(\.id))
            let previousResultCount = season.results.count
            _ = try season.simulate(through: day)
            let newResults = season.results.dropFirst(previousResultCount)
            for result in newResults {
                for side in [result.home, result.away] {
                    for line in side.players where line.minutes > 0 {
                        XCTAssertFalse(injuredBeforeDay.contains(line.playerID))
                    }
                }
            }
            XCTAssertTrue(season.players.allSatisfy { (10...99).contains($0.energy) })
        }
    }

    func testNewSeasonFieldsDecodeWithDefaults() throws {
        let season = try Season(roster: .bundled())
        let encoded = try JSONEncoder().encode(season)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "injuriesEnabled")
        object.removeValue(forKey: "staminaEnabled")
        object.removeValue(forKey: "injuryLog")
        let data = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(Season.self, from: data)
        XCTAssertTrue(decoded.injuriesEnabled)
        XCTAssertTrue(decoded.staminaEnabled)
        XCTAssertTrue(decoded.injuryLog.isEmpty)
    }

    func testSeasonConditionMetricsAcrossSeeds() throws {
        print("M1.5 condition metrics")
        print("seed | new injuries | long injuries | mean starter energy")
        for seed: UInt64 in [1, 7, 2027] {
            var season = try Season(roster: .bundled(), seed: seed)
            _ = try season.simulate(through: season.lastDay)
            let injuryCount = season.injuryLog.count
            let longInjuryCount = season.injuryLog.filter { $0.days >= 50 }.count
            let meanEnergy = meanStarterEnergy(in: season)
            print("\(seed) | \(injuryCount) | \(longInjuryCount) | \(String(format: "%.2f", meanEnergy))")
            XCTAssertTrue((30...150).contains(injuryCount), "Seed \(seed): \(injuryCount) injuries")
            XCTAssertTrue((0...10).contains(longInjuryCount), "Seed \(seed): \(longInjuryCount) long injuries")
            XCTAssertTrue(season.players.allSatisfy { (10...99).contains($0.energy) })
        }
    }

    func testDisablingInjuriesAndStaminaAppliesRequestedResets() throws {
        var noInjuries = try Season(roster: .bundled(), seed: 1)
        noInjuries.setInjuriesEnabled(false)
        _ = try noInjuries.simulate(through: noInjuries.lastDay)
        XCTAssertTrue(noInjuries.players.allSatisfy { $0.injuryState == 0 })
        XCTAssertTrue(noInjuries.injuryLog.isEmpty)

        var noStamina = try Season(roster: .bundled(), seed: 7)
        noStamina.setStaminaEnabled(false)
        _ = try noStamina.simulate(through: noStamina.lastDay)
        XCTAssertTrue(noStamina.players.allSatisfy { $0.energy == 99 })
    }

    func testLongInjuryReducesTheSpecifiedNumberOfSkillPoints() throws {
        let roster = try Roster.bundled()
        var longInjuryPlayer = try XCTUnwrap(roster.players.first { $0.teamID == 1 })
        let longInjurySkills = affectedSkillTotal(longInjuryPlayer)
        let longInjuryPotential = longInjuryPlayer.potential
        var longRandom = GameRandom(state: 160)
        Season.applyLongInjury(days: 160, to: &longInjuryPlayer, random: &longRandom)
        XCTAssertEqual(longInjurySkills - affectedSkillTotal(longInjuryPlayer), 3)
        XCTAssertEqual(longInjuryPlayer.potential, max(1, longInjuryPotential - 1))

        var shortInjuryPlayer = try XCTUnwrap(roster.players.first { $0.teamID == 1 })
        let shortInjurySkills = affectedSkillTotal(shortInjuryPlayer)
        let shortInjuryPotential = shortInjuryPlayer.potential
        var shortRandom = GameRandom(state: 60)
        Season.applyLongInjury(days: 60, to: &shortInjuryPlayer, random: &shortRandom)
        XCTAssertEqual(shortInjurySkills - affectedSkillTotal(shortInjuryPlayer), 1)
        XCTAssertEqual(shortInjuryPlayer.potential, shortInjuryPotential)
    }

    func testLowEnergyReducesWinRateOverThreeHundredGames() throws {
        let roster = try Roster.bundled()
        var restedPlayers = roster.players.filter { $0.teamID == 1 }
        var tiredPlayers = restedPlayers
        var opponentPlayers = roster.players.filter { $0.teamID == 2 }
        for index in restedPlayers.indices {
            restedPlayers[index].energy = 99
            tiredPlayers[index].energy = 40
        }
        for index in opponentPlayers.indices {
            opponentPlayers[index].energy = 99
        }
        let restedTeam = participants(restedPlayers, teamID: 1)
        let tiredTeam = participants(tiredPlayers, teamID: 1)
        let opponent = participants(opponentPlayers, teamID: 2)

        var restedWins = 0
        var tiredWins = 0
        for index in 0..<300 {
            let teamOneIsHome = index.isMultiple(of: 2)
            let homeID = teamOneIsHome ? 1 : 2
            let awayID = teamOneIsHome ? 2 : 1
            let fixture = Fixture(
                id: index,
                day: index,
                homeID: homeID,
                awayID: awayID,
                date: Date(timeIntervalSince1970: TimeInterval(index))
            )
            let restedHome = teamOneIsHome ? restedTeam : opponent
            let restedAway = teamOneIsHome ? opponent : restedTeam
            var restedRandom = GameRandom(state: UInt64(index + 1))
            let restedResult = MatchEngine.play(fixture, home: restedHome, away: restedAway, random: &restedRandom)
            if restedResult.winnerID == 1 { restedWins += 1 }

            let tiredHome = teamOneIsHome ? tiredTeam : opponent
            let tiredAway = teamOneIsHome ? opponent : tiredTeam
            var tiredRandom = GameRandom(state: UInt64(index + 1))
            let tiredResult = MatchEngine.play(fixture, home: tiredHome, away: tiredAway, random: &tiredRandom)
            if tiredResult.winnerID == 1 { tiredWins += 1 }
        }
        let winRateDrop = Double(restedWins - tiredWins) / 300
        XCTAssertGreaterThanOrEqual(winRateDrop, 0.10, "Rested wins: \(restedWins), tired wins: \(tiredWins)")
    }

    func testUserInjuredStarterIsReplacedWithoutChangingStoredRotation() throws {
        let roster = try Roster.bundled()
        let originalSeason = try Season(roster: roster)
        let originalRotation = originalSeason.rotation(1)
        let originalIDs = Set(originalRotation.map(\.playerID))
        let samePositionSpares = Set(roster.players.filter {
            $0.teamID == 1 && $0.injuryState == 0 && !originalIDs.contains($0.id)
        }.map(\.position))
        let injuredSlot = try XCTUnwrap(originalRotation.first {
            $0.starter && samePositionSpares.contains($0.position)
        })

        var injuredPlayers = roster.players
        let injuredIndex = try XCTUnwrap(injuredPlayers.firstIndex { $0.id == injuredSlot.playerID })
        injuredPlayers[injuredIndex].injuryState = 30
        let injuredRoster = Roster(teams: roster.teams, players: injuredPlayers, coaches: roster.coaches)
        var season = try Season(roster: injuredRoster)
        try season.setRotation(originalRotation, for: 1)
        let storedRotation = season.rotation(1)
        let gameDay = try XCTUnwrap(season.nextGameDay(for: 1))
        let result = try XCTUnwrap(season.simulate(through: gameDay))
        let userBox = result.home.teamID == 1 ? result.home : result.away

        XCTAssertEqual(season.rotation(1), storedRotation)
        XCTAssertFalse(userBox.players.contains {
            $0.playerID == injuredSlot.playerID && $0.minutes > 0
        })
        let replacementLine = try XCTUnwrap(userBox.players.first {
            $0.minutes == injuredSlot.minutes && !originalIDs.contains($0.playerID)
        })
        let replacement = try XCTUnwrap(season.players.first { $0.id == replacementLine.playerID })
        XCTAssertEqual(replacement.position, injuredSlot.position)
        XCTAssertEqual(replacementLine.minutes, injuredSlot.minutes)
    }

    private func simulateFullSeason(seed: UInt64) throws -> Season {
        var season = try Season(roster: .bundled(), seed: seed)
        _ = try season.simulate(through: season.lastDay)
        return season
    }

    private func meanStarterEnergy(in season: Season) -> Double {
        let playersByID = Dictionary(uniqueKeysWithValues: season.players.map { ($0.id, $0) })
        var energyTotal = 0
        var starterCount = 0
        for team in season.teams {
            for slot in season.rotation(team.id) where slot.starter {
                guard let player = playersByID[slot.playerID] else { continue }
                energyTotal += player.energy
                starterCount += 1
            }
        }
        return Double(energyTotal) / Double(max(1, starterCount))
    }

    private func affectedSkillTotal(_ player: Player) -> Int {
        player.physique + player.block + player.passing + player.rebounding + player.perimeter
            + player.freeThrow + player.interior + player.steal + player.insideTendency
            + player.outsideTendency + player.freeThrowTendency
    }

    private func participants(_ players: [Player], teamID: Int) -> [Participant] {
        let healthyPlayers = players.filter { $0.teamID == teamID && $0.injuryState == 0 }
        let slots = Season.autoRotation(for: healthyPlayers)
        return slots.compactMap { slot in
            guard let player = healthyPlayers.first(where: { $0.id == slot.playerID }) else { return nil }
            return Participant(player: player, slot: slot)
        }
    }
}
