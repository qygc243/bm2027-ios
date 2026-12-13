import XCTest
@testable import BMCore

final class PlayerDirectoryTests: XCTestCase {
    func testDirectoryFiltersSortingAndSearch() throws {
        let roster = try Roster.bundled()
        var season = try Season(roster: roster, userTeamID: 1, seed: 2027)
        for _ in 0..<8 {
            _ = try season.simulateNextDay()
        }

        let all = season.playerDirectory()
        XCTAssertGreaterThan(all.count, 400)
        for i in 1..<min(all.count, 30) {
            XCTAssertGreaterThanOrEqual(all[i - 1].player.rating, all[i].player.rating)
        }

        // User team filter
        let mine = season.playerDirectory(filter: PlayerDirectoryFilter(scope: .userTeam))
        XCTAssertFalse(mine.isEmpty)
        XCTAssertTrue(mine.allSatisfy { $0.isUserTeam })

        // Free agents filter
        let fas = season.playerDirectory(filter: PlayerDirectoryFilter(scope: .freeAgents))
        XCTAssertFalse(fas.isEmpty)
        XCTAssertTrue(fas.allSatisfy { $0.isFreeAgent })

        // Expiring contracts filter
        let expiring = season.playerDirectory(filter: PlayerDirectoryFilter(scope: .expiring))
        XCTAssertFalse(expiring.isEmpty)
        XCTAssertTrue(expiring.allSatisfy { !$0.isFreeAgent && $0.isExpiring })

        // Position + age band + min overall
        let youngGuards = season.playerDirectory(
            filter: PlayerDirectoryFilter(position: .pointGuard, ageBand: .under25, minOverall: 75)
        )
        XCTAssertTrue(youngGuards.allSatisfy {
            ($0.player.position == .pointGuard || $0.player.secondaryPosition == .pointGuard)
                && $0.player.age <= 24
                && $0.player.rating >= 75
        })

        // Ascending age sort
        let byAgeAsc = season.playerDirectory(sort: .age, ascending: true)
        for i in 1..<min(byAgeAsc.count, 20) {
            XCTAssertLessThanOrEqual(byAgeAsc[i - 1].player.age, byAgeAsc[i].player.age)
        }

        // Search by player name
        let target = all[0]
        let hits = season.playerDirectory(filter: PlayerDirectoryFilter(query: target.player.name))
        XCTAssertTrue(hits.contains(where: { $0.id == target.id }))
        XCTAssertTrue(season.watchlistEntries().isEmpty)
        for entry in all.prefix(4).reversed() {
            XCTAssertTrue(season.toggleWatchlist(entry.id))
        }
        let watched = season.watchlistEntries()
        XCTAssertEqual(watched.map(\.id), all.prefix(4).reversed().map(\.id))
        XCTAssertEqual(watched.map(\.seasonStatLine), all.prefix(4).reversed().map(\.seasonStatLine))
    }

    func testWatchlistToggleSummaryAndPersistence() throws {
        let roster = try Roster.bundled()
        var season = try Season(roster: roster, userTeamID: 1, seed: 42)
        let activePlayers = season.players.filter { !$0.retired && $0.teamID != 0 }
        let freeAgent = try XCTUnwrap(season.players.first { !$0.retired && $0.teamID == 0 })
        let expiringPlayer = try XCTUnwrap(activePlayers.first { $0.contractYears <= 1 })

        XCTAssertFalse(season.isWatched(expiringPlayer.id))
        XCTAssertTrue(season.toggleWatchlist(expiringPlayer.id))
        XCTAssertTrue(season.isWatched(expiringPlayer.id))
        XCTAssertTrue(season.toggleWatchlist(freeAgent.id))

        let summary = season.watchlistSummary()
        XCTAssertEqual(summary.total, 2)
        XCTAssertEqual(summary.expiring, 1)
        XCTAssertEqual(summary.freeAgents, 1)

        let watchedOnly = season.playerDirectory(filter: PlayerDirectoryFilter(scope: .watched))
        XCTAssertEqual(Set(watchedOnly.map(\.id)), Set([expiringPlayer.id, freeAgent.id]))

        // Codable persistence round-trip
        let data = try JSONEncoder().encode(season)
        let decoded = try JSONDecoder().decode(Season.self, from: data)
        XCTAssertEqual(decoded.watchlist, [expiringPlayer.id, freeAgent.id])

        // Toggle off
        XCTAssertFalse(season.toggleWatchlist(expiringPlayer.id))
        XCTAssertEqual(season.watchlist, [freeAgent.id])
    }
}
