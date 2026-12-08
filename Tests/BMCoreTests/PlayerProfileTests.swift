import Foundation
import XCTest
@testable import BMCore

final class PlayerProfileTests: XCTestCase {
    func testFreshSeasonHasEmptyProfileTotalsAndLog() throws {
        let season = try Season(roster: .bundled(), seed: 2027)
        let playerID = try XCTUnwrap(season.roster(season.userTeamID).first?.id)
        let profile = try XCTUnwrap(season.playerProfile(playerID))

        XCTAssertEqual(profile.totals.games, 0)
        XCTAssertEqual(profile.totals.starts, 0)
        XCTAssertEqual(profile.totals.minutes, 0)
        XCTAssertNil(profile.totals.trueShooting)
        XCTAssertTrue(profile.gameLog.isEmpty)
        XCTAssertTrue(profile.injuries.isEmpty)
    }

    func testPlayedTotalsAndGameLogMatchResults() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        _ = try season.simulate(through: 30)
        let playerID = try XCTUnwrap(season.rotation(season.userTeamID).first(where: \.starter)?.playerID)
        let profile = try XCTUnwrap(season.playerProfile(playerID))
        let lines = season.results.flatMap { result in
            [result.home, result.away].flatMap { box in
                box.players.filter { $0.playerID == playerID && $0.minutes > 0 }
            }
        }
        func total(_ keyPath: KeyPath<PlayerLine, Int>) -> Int {
            lines.reduce(0) { $0 + $1[keyPath: keyPath] }
        }

        XCTAssertEqual(profile.totals.games, lines.count)
        XCTAssertEqual(profile.totals.starts, lines.filter { $0.starter == true }.count)
        XCTAssertEqual(profile.totals.minutes, total(\.minutes))
        XCTAssertEqual(profile.totals.points, total(\.points))
        XCTAssertEqual(profile.totals.insideMade, total(\.insideMade))
        XCTAssertEqual(profile.totals.insideAttempted, total(\.insideAttempted))
        XCTAssertEqual(profile.totals.midMade, total(\.midMade))
        XCTAssertEqual(profile.totals.midAttempted, total(\.midAttempted))
        XCTAssertEqual(profile.totals.threeMade, total(\.threeMade))
        XCTAssertEqual(profile.totals.threeAttempted, total(\.threeAttempted))
        XCTAssertEqual(profile.totals.freeThrowsMade, total(\.freeThrowsMade))
        XCTAssertEqual(profile.totals.freeThrowsAttempted, total(\.freeThrowsAttempted))
        XCTAssertEqual(profile.totals.offensiveRebounds, total(\.offensiveRebounds))
        XCTAssertEqual(profile.totals.defensiveRebounds, total(\.defensiveRebounds))
        XCTAssertEqual(profile.totals.assists, total(\.assists))
        XCTAssertEqual(profile.totals.steals, total(\.steals))
        XCTAssertEqual(profile.totals.blocks, total(\.blocks))
        XCTAssertEqual(profile.totals.turnovers, total(\.turnovers))
        XCTAssertEqual(profile.totals.fouls, total(\.fouls))
        XCTAssertEqual(profile.totals.rebounds, total(\.rebounds))
        XCTAssertEqual(profile.totals.made, total(\.made))
        XCTAssertEqual(profile.totals.attempted, total(\.attempted))
        XCTAssertEqual(profile.gameLog.filter { $0.line != nil }.count, lines.count)
        XCTAssertGreaterThan(profile.totals.starts, 0)
        XCTAssertLessThanOrEqual(profile.totals.starts, profile.totals.games)
        XCTAssertEqual(profile.gameLog.map { $0.result.fixture.date },
                       profile.gameLog.map { $0.result.fixture.date }.sorted(by: >))
    }

    func testInjuryGamesAppearAsDNPLogEntries() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        var matchingDNP: (InjuryRecord, GameResult)?

        while season.day <= season.lastDay, matchingDNP == nil {
            _ = try season.simulateNextDay()
            matchingDNP = injuryDNP(in: season)
        }

        let (injury, result) = try XCTUnwrap(matchingDNP)
        let profile = try XCTUnwrap(season.playerProfile(injury.playerID))
        let entry = try XCTUnwrap(profile.gameLog.first { $0.id == result.id })

        XCTAssertEqual(entry.teamID, injury.teamID)
        XCTAssertNil(entry.line)
        XCTAssertTrue(entry.result.fixture.includes(injury.teamID))
    }

    func testPotentialDraftAndHonorsLabels() throws {
        XCTAssertEqual(PotentialGrade.label(for: 11), "S+")
        XCTAssertEqual(PotentialGrade.label(for: 10), "S")
        XCTAssertEqual(PotentialGrade.label(for: 9), "A")
        XCTAssertEqual(PotentialGrade.label(for: 8), "A")
        XCTAssertEqual(PotentialGrade.label(for: 7), "B")
        XCTAssertEqual(PotentialGrade.label(for: 6), "C")
        XCTAssertEqual(PotentialGrade.label(for: 5), "D")
        XCTAssertEqual(PotentialGrade.label(for: 4), "E")
        XCTAssertEqual(PlayerDraft.label(for: 200301), "2003 · 第 1 顺位")
        XCTAssertEqual(PlayerDraft.label(for: 202200), "2022 · 落选")
        XCTAssertEqual(PlayerDraft.label(for: 0), "—")

        let season = try Season(roster: .bundled())
        let lebron = try XCTUnwrap(season.players.first { $0.id == 462 })
        let entries = lebron.honors.entries
        XCTAssertEqual(Array(entries.prefix(3).map { $0.title }), ["总冠军", "MVP", "FMVP"])
        XCTAssertEqual(entries.filter { $0.major }.map { $0.title }, ["总冠军", "MVP", "FMVP"])
        XCTAssertTrue(entries.allSatisfy { $0.count > 0 })
    }

    func testPlayerLineWithoutStarterDecodesAsUnknown() throws {
        let line = PlayerLine(playerID: 1, name: "测试球员", minutes: 24, starter: true)
        let encoded = try JSONEncoder().encode(line)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        json.removeValue(forKey: "starter")
        let olderSave = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(PlayerLine.self, from: olderSave)

        XCTAssertNil(decoded.starter)
    }

    private func injuryDNP(in season: Season) -> (InjuryRecord, GameResult)? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        for injury in season.injuryLog {
            guard let endDate = calendar.date(byAdding: .day, value: injury.days, to: injury.date) else {
                continue
            }
            for result in season.results where result.fixture.includes(injury.teamID)
                && result.fixture.date >= injury.date
                && result.fixture.date < endDate {
                let played = [result.home, result.away].contains { box in
                    box.players.contains { $0.playerID == injury.playerID && $0.minutes > 0 }
                }
                if !played { return (injury, result) }
            }
        }
        return nil
    }
}
