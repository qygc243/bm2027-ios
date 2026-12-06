import XCTest
@testable import BMCore

final class PlayerRatingsTests: XCTestCase {
    func testBundledPlayersMatchStoredRatings() throws {
        let season = try Season(roster: .bundled())
        let mismatches = season.players.compactMap { player -> String? in
            let skills = player.skills
            let overall = PlayerRatings.overall(position: player.position, skills: skills)
            let offense = PlayerRatings.offense(position: player.position, skills: skills)
            let defense = PlayerRatings.defense(position: player.position, skills: skills)
            guard overall != player.rating || offense != player.offense || defense != player.defense else { return nil }
            return "\(player.id) \(player.name): \(overall)/\(offense)/\(defense), stored \(player.rating)/\(player.offense)/\(player.defense)"
        }
        XCTAssertTrue(mismatches.isEmpty, "\(mismatches.count) rating mismatches: \(mismatches.prefix(10).joined(separator: "; "))")
    }

    func testJaylenBrownTendency() throws {
        let player = try XCTUnwrap(Season(roster: .bundled()).players.first { $0.id == 1 })
        XCTAssertEqual(PlayerRatings.tendency(position: player.position, skills: player.skills), 102)
    }

    func testEditRecomputesRatingsClampsValuesAndLeavesOtherPlayersAlone() throws {
        var season = try Season(roster: .bundled())
        let player = try XCTUnwrap(season.players.first { $0.id == 1 })
        let other = try XCTUnwrap(season.players.first { $0.id == 2 })
        var edit = PlayerEdit(player)
        edit.age = 10
        edit.potential = 8
        edit.skills.midRange = 120
        edit.skills.perimeter -= 20
        try season.editPlayer(player.id, edit)

        let updated = try XCTUnwrap(season.players.first { $0.id == player.id })
        XCTAssertEqual(updated.age, 16)
        XCTAssertEqual(updated.potential, player.potential)
        XCTAssertEqual(updated.midRange, 99)
        XCTAssertNotEqual(updated.rating, player.rating)
        XCTAssertEqual(updated.rating, PlayerRatings.overall(position: updated.position, skills: updated.skills))
        XCTAssertEqual(PlayerEdit(try XCTUnwrap(season.players.first { $0.id == other.id })), PlayerEdit(other))
    }

    func testLoyaltyDefaultsAndSeasonRoundTrip() throws {
        let season = try Season(roster: .bundled())
        let encoded = try JSONEncoder().encode(season)
        let decoded = try JSONDecoder().decode(Season.self, from: encoded)
        XCTAssertEqual(decoded.players.map(\.loyalty), season.players.map(\.loyalty))

        let player = try XCTUnwrap(season.players.first { $0.id == 1 })
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(player)) as? [String: Any])
        XCTAssertEqual(object["loyalty"] as? Int, player.loyalty)
        object.removeValue(forKey: "loyalty")
        let legacy = try JSONDecoder().decode(Player.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(legacy.loyalty, Player.defaultLoyalty(id: player.id))
    }

    func testGameStorePersistsEditedPlayer() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("league-v4.json")
        let season = try Season(roster: .bundled())
        let player = try XCTUnwrap(season.players.first { $0.id == 1 })
        var edit = PlayerEdit(player)
        edit.name = "编辑后的球员"
        edit.loyalty = 6
        _ = try await GameStore(url: url).editPlayer(player.id, edit)
        let loaded = try await GameStore(url: url).load()
        XCTAssertEqual(loaded.players.first { $0.id == player.id }?.name, edit.name)
        XCTAssertEqual(loaded.players.first { $0.id == player.id }?.loyalty, 6)
    }

    func testEditedInjuryStateChangesAvailabilityWithoutAddingInjuryHistory() throws {
        var season = try Season(roster: .bundled())
        let player = try XCTUnwrap(season.players.first { $0.id == 1 })
        XCTAssertTrue(season.rotation(season.userTeamID).contains { $0.playerID == player.id })
        let originalInjuryCount = season.injuryLog.count
        var edit = PlayerEdit(player)
        edit.injuryState = 30
        try season.editPlayer(player.id, edit)
        XCTAssertEqual(season.injuryLog.count, originalInjuryCount)

        let gameDay = try XCTUnwrap(season.nextGameDay(for: season.userTeamID))
        let result = try XCTUnwrap(season.simulate(through: gameDay))
        let userBox = result.home.teamID == season.userTeamID ? result.home : result.away
        XCTAssertFalse(userBox.players.contains { $0.playerID == player.id })
        XCTAssertFalse(season.injuryLog.contains { $0.playerID == player.id })
    }

    func testEnergyBoundariesSimulateSafely() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        let starters = Array(season.rotation(season.userTeamID).filter(\.starter).prefix(2))
        XCTAssertEqual(starters.count, 2)
        let lowEnergyID = starters[0].playerID
        let highEnergyID = starters[1].playerID

        var lowEnergyEdit = PlayerEdit(try XCTUnwrap(season.players.first { $0.id == lowEnergyID }))
        lowEnergyEdit.energy = 0
        try season.editPlayer(lowEnergyID, lowEnergyEdit)
        var highEnergyEdit = PlayerEdit(try XCTUnwrap(season.players.first { $0.id == highEnergyID }))
        highEnergyEdit.energy = 100
        try season.editPlayer(highEnergyID, highEnergyEdit)

        XCTAssertEqual(season.players.first { $0.id == lowEnergyID }?.energy, 0)
        XCTAssertEqual(season.players.first { $0.id == highEnergyID }?.energy, 100)

        let gameDay = try XCTUnwrap(season.nextGameDay(for: season.userTeamID))
        let result = try XCTUnwrap(season.simulate(through: gameDay))
        let activePlayerIDs = Set((result.home.players + result.away.players).filter { $0.minutes > 0 }.map(\.playerID))
        XCTAssertTrue(activePlayerIDs.contains(lowEnergyID))
        XCTAssertTrue(activePlayerIDs.contains(highEnergyID))
        XCTAssertGreaterThanOrEqual(result.home.points, 0)
        XCTAssertGreaterThanOrEqual(result.away.points, 0)
        XCTAssertTrue(season.players.filter { $0.id == lowEnergyID || $0.id == highEnergyID }.allSatisfy { (10...99).contains($0.energy) })
    }
}
