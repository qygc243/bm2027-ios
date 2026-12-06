import XCTest
@testable import BMCore

final class LineupTests: XCTestCase {
    func testAutoRotationPairsMinutesAndHandlesSmallRosters() throws {
        let season = try Season(roster: .bundled())
        let fullRoster = season.roster(1)
        let full = Season.autoRotation(for: fullRoster)
        XCTAssertEqual(full.filter(\.starter).count, 5)
        XCTAssertEqual(full.filter { !$0.starter }.count, 5)
        XCTAssertEqual(full.reduce(0) { $0 + $1.minutes }, 240)
        XCTAssertEqual(Position.allCases.map { position in
            full.first { $0.position == position && $0.starter }?.minutes
        }, [36, 36, 37, 36, 32])
        XCTAssertEqual(full.filter(\.starter).reduce(0) { $0 + $1.minutes }, 177)
        XCTAssertTrue(season.validRotation(full, for: 1))
        for position in Position.allCases {
            let atPosition = full.filter { $0.position == position }
            XCTAssertEqual(atPosition.count, 2)
            XCTAssertEqual(atPosition.reduce(0) { $0 + $1.minutes }, 48)
        }

        let smallPlayers = Array(fullRoster.prefix(7))
        let small = Season.autoRotation(for: smallPlayers)
        XCTAssertEqual(small.filter(\.starter).count, 5)
        XCTAssertEqual(small.filter { !$0.starter }.count, 2)
        for position in Position.allCases {
            XCTAssertEqual(small.filter { $0.position == position }.reduce(0) { $0 + $1.minutes }, 48)
        }
        XCTAssertEqual(Season.autoRotation(for: Array(fullRoster.prefix(4))), [])
    }

    func testPartialLineupCanBeStoredButCannotSimulate() throws {
        var season = try Season(roster: .bundled())
        let partial = season.rotation(1).filter(\.starter).prefix(4).map {
            RotationSlot(playerID: $0.playerID, position: $0.position, minutes: 48, starter: true)
        }
        XCTAssertTrue(season.validRotation(partial, for: 1))
        try season.setRotation(partial, for: 1)
        XCTAssertFalse(season.lineupComplete(1))
        let gameDay = try XCTUnwrap(season.nextGameDay(for: 1))
        if season.day < gameDay {
            _ = try season.simulate(through: gameDay - 1)
        }
        let before = season
        XCTAssertThrowsError(try season.simulateNextDay()) {
            XCTAssertEqual($0 as? GameError, .incompleteLineup)
        }
        XCTAssertEqual(season.day, before.day)
        XCTAssertEqual(season.results, before.results)
        XCTAssertEqual(season.rotation(1), before.rotation(1))
        XCTAssertThrowsError(try season.simulate(through: gameDay)) {
            XCTAssertEqual($0 as? GameError, .incompleteLineup)
        }
        XCTAssertEqual(season.day, before.day)
    }

    func testRotationRejectsBrokenPairsDuplicatesAndNonRosterPlayers() throws {
        let season = try Season(roster: .bundled())
        let original = season.rotation(1)

        var badMinutes = original
        badMinutes[0].minutes += 1
        XCTAssertFalse(season.validRotation(badMinutes, for: 1))

        var duplicate = original
        duplicate[5] = RotationSlot(playerID: duplicate[0].playerID, position: duplicate[5].position,
                                    minutes: duplicate[5].minutes, starter: false)
        XCTAssertFalse(season.validRotation(duplicate, for: 1))

        var nonRoster = original
        nonRoster[0] = RotationSlot(playerID: 999_999, position: nonRoster[0].position,
                                    minutes: nonRoster[0].minutes, starter: true)
        XCTAssertFalse(season.validRotation(nonRoster, for: 1))

        let selectedIDs = Set(original.map(\.playerID))
        let player = try XCTUnwrap(season.roster(1).first { !selectedIDs.contains($0.id) })
        var duplicateBench = original
        duplicateBench.append(RotationSlot(playerID: player.id, position: original[5].position,
                                           minutes: 1, starter: false))
        XCTAssertFalse(season.validRotation(duplicateBench, for: 1))
    }

    func testLegacyRotationIsNormalizedWhenDecoded() throws {
        let season = try Season(roster: .bundled())
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(season)) as? [String: Any])
        var rotations = try XCTUnwrap(object["rotations"] as? [String: Any])
        var oldSlots = season.rotation(1).map { slot in
            RotationSlot(playerID: slot.playerID, position: slot.position,
                         minutes: slot.starter ? 34 : 23, starter: slot.starter)
        }
        oldSlots[6] = RotationSlot(playerID: oldSlots[6].playerID, position: oldSlots[6].position,
                                   minutes: 19, starter: false)
        oldSlots[7] = RotationSlot(playerID: oldSlots[7].playerID, position: oldSlots[7].position,
                                   minutes: 16, starter: false)
        oldSlots[8] = RotationSlot(playerID: oldSlots[8].playerID, position: oldSlots[8].position,
                                   minutes: 12, starter: false)
        rotations["1"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(oldSlots))
        object["rotations"] = rotations
        let data = try JSONSerialization.data(withJSONObject: object)
        let loaded = try JSONDecoder().decode(Season.self, from: data)
        XCTAssertTrue(loaded.validRotation(loaded.rotation(1), for: 1))
        XCTAssertEqual(loaded.rotation(1), Season.autoRotation(for: loaded.roster(1)))
    }
}
