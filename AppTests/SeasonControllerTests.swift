import XCTest
import UIKit
import BMCore
@testable import BM2027

final class SeasonControllerTests: XCTestCase {
    func testTradePagesPreserveOrderValuesAndAssets() async throws {
        var season = try Season(roster: .bundled(), userTeamID: 1, seed: 2027)
        let star = try XCTUnwrap(season.roster(1).max { $0.rating < $1.rating })
        let proposals = try season.seekOffers(outgoingIDs: [star.id], outgoingPicks: [])
        let pages = await TradeProposalPage.prepare(proposals, in: season)
        XCTAssertGreaterThan(pages.count, 2)
        XCTAssertEqual(pages.map(\.proposal.id), proposals.map(\.id))
        for page in pages {
            let result = page.evaluation
            XCTAssertNil(result.counterProposal)
            XCTAssertEqual(result.userReceivedValue - result.userGivenValue, page.proposal.userGain, accuracy: 0.001)
            XCTAssertEqual(result.outgoing.map(\.id), [star.id])
            XCTAssertEqual(page.partner.id, page.proposal.partnerID)
            XCTAssertEqual(page.partner.conferenceRank, season.conferenceRank(of: page.partner.id))
            XCTAssertEqual(page.partner.strategyTitle, season.tradeStrategy(for: page.partner.id))
            for pick in result.incomingPicks {
                XCTAssertEqual(page.pickRanges[pick.key], season.tradeValueRange(for: pick))
            }
        }
        XCTAssertTrue(try season.accept(pages[1].proposal))
        XCTAssertTrue(season.roster(pages[1].partner.id).contains { $0.id == star.id })
        XCTAssertThrowsError(try season.accept(pages[0].proposal))
        let stale = await TradeProposalPage.prepare(proposals, in: season)
        XCTAssertTrue(stale.isEmpty)
    }

    func testAvatarDecodeLimitsLongEdgeAndRejectsInvalidImages() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 4320, height: 2160)
        let data = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) {
            $0.cgContext.fill(CGRect(origin: .zero, size: size))
        }
        let image = await AvatarPhoto.decode(data)
        XCTAssertEqual(image?.size, CGSize(width: 2160, height: 1080))
        let invalid = await AvatarPhoto.decode(Data("not a photo".utf8))
        XCTAssertNil(invalid)
    }

    @MainActor
    func testThreeIndependentCareersResumeLastSlotAndProtectFailedSwitch() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("league-v4.json")
        let game = GameController(saveURL: url)
        await game.load()
        let original = try XCTUnwrap(game.season)
        let before = await game.saveSlots()
        XCTAssertEqual(before.map(\.id), [.first, .second, .third])
        XCTAssertEqual(before.filter { $0.state == .empty }.count, 2)
        let missing = await game.switchSlot(to: .third)
        XCTAssertFalse(missing)
        XCTAssertEqual(game.activeSlot, .first)
        game.message = nil

        // Both scenarios need uninterrupted opening days, without injury or trade-offer stops.
        for index in 1...2 {
            let started = await game.writeSlot(before[index], action: .newLeague(
                .init(userTeamID: index + 1, scenarioID: index == 1 ? "1996" : "2003", seed: 2028)
            ))
            XCTAssertTrue(started)
            XCTAssertEqual(game.activeSlot, before[index].id)
            await game.advance(through: index, label: "推进")
            XCTAssertEqual(game.season?.day, index + 1)
        }
        let cold = GameController(saveURL: url)
        await cold.load()
        XCTAssertEqual(cold.activeSlot, .third)
        XCTAssertEqual(cold.season?.leagueCalendar.startYear, 2003)
        XCTAssertEqual(cold.season?.day, 3)
        let slots = await cold.saveSlots()
        XCTAssertEqual(slots.compactMap { $0.preview?.day }, [original.day, 2, 3])
        let switched = await cold.switchSlot(to: .second)
        XCTAssertTrue(switched)
        XCTAssertEqual(cold.season?.leagueCalendar.startYear, 1996)
        XCTAssertEqual(cold.season?.userTeamID, 2)
        XCTAssertEqual(cold.season?.day, 2)
        let restored = await cold.switchSlot(to: .first)
        XCTAssertTrue(restored)
        XCTAssertEqual(cold.season?.avatarNamespace, original.avatarNamespace)
        try Data("damaged".utf8).write(to: url)
        let recovered = GameController(saveURL: url)
        await recovered.load()
        XCTAssertEqual(recovered.activeSlot, .second)
        XCTAssertEqual(recovered.season?.day, 2)
        XCTAssertEqual(try Data(contentsOf: url), Data("damaged".utf8))
    }

    @MainActor
    private func beforeDraft(_ url: URL, noPicks: Bool = false, extraFirst: Bool = false) async throws -> GameController {
        let seed = GameController(saveURL: url)
        await seed.load()
        let initial = try XCTUnwrap(seed.season)
        var save = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var league = try XCTUnwrap(save["league"] as? [String: Any])
        var season = try XCTUnwrap(league["season"] as? [String: Any])
        season["day"] = initial.leagueCalendar.renewalsDay
        if noPicks || extraFirst {
            let year = initial.leagueCalendar.startYear + 1
            let id = initial.userTeamID
            let other = id == 1 ? 2 : 1
            season["pickOwners"] = noPicks
                ? ["\(year)-1-\(id)": other, "\(year)-2-\(id)": other]
                : ["\(year)-1-\(other)": id]
        }
        league["season"] = season
        save["league"] = league
        try JSONSerialization.data(withJSONObject: save).write(to: url)
        let game = GameController(saveURL: url)
        await game.load()
        return game
    }

    @MainActor
    func testAcquiredFirstRoundPickDoesNotRepeatOrSkipAnotherPick() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let game = try await beforeDraft(dir.appendingPathComponent("extra.json"), extraFirst: true)
        let calendar = try XCTUnwrap(game.season?.leagueCalendar)
        await game.advance(through: calendar.freeAgencyDay, label: "自由市场")
        if game.renewalGate != nil { await game.continueRenewalAdvance() }
        let first = try XCTUnwrap(game.draftGate?.overallPosition)
        await game.resolveDraftGate(pass: false)
        let next = try XCTUnwrap(game.draftGate?.overallPosition)
        XCTAssertGreaterThan(next, first)
        XCTAssertLessThanOrEqual(next, 30)
        await game.resolveDraftGate(pass: true)
        XCTAssertGreaterThan(try XCTUnwrap(game.draftGate?.overallPosition), 30)
        await game.resolveDraftGate(pass: true)
        XCTAssertEqual(game.season?.day, calendar.freeAgencyDay)
        XCTAssertNil(game.draftGate)
        XCTAssertNil(game.secondRoundGate)
        XCTAssertNil(game.summary)
    }

    @MainActor
    func testRegularSeasonGameStillShowsResults() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("regular.json")
        let store = GameStore(url: url)
        let opening = try await store.startNewLeague(options: .init(seed: 9))
        let day = try XCTUnwrap(opening.season.nextFixture?.day)
        // A trade offer on a rest day would correctly pause advance before tipoff.
        for _ in opening.season.day..<day { _ = try await store.simulateNextDay() }
        _ = try await store.save()
        let game = GameController(saveURL: url)
        await game.load()
        let initial = try XCTUnwrap(game.season)
        XCTAssertEqual(initial.day, day)
        XCTAssertEqual(initial.nextGameDay(for: initial.userTeamID), day)
        await game.advance(through: day, label: "下一场")
        let summary = try XCTUnwrap(game.summary)
        XCTAssertEqual(summary.wins + summary.losses, 1)
        XCTAssertEqual(summary.recent.first?.fixture.day, day)
    }

    @MainActor
    func testMarketAdvanceStopsOncePerOwnedPickAndProtectsSecondRoundDecision() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("career.json")
        let game = try await beforeDraft(url)
        let market = try XCTUnwrap(game.season?.leagueCalendar.freeAgencyDay)
        await game.advance(through: market, label: "自由市场")
        if game.renewalGate != nil { await game.continueRenewalAdvance() }
        let first = try XCTUnwrap(game.draftGate?.overallPosition)
        XCTAssertTrue((1...30).contains(first))
        XCTAssertNil(game.summary)
        await game.resolveDraftGate(pass: true)
        let second = try XCTUnwrap(game.draftGate?.overallPosition)
        XCTAssertTrue((31...60).contains(second))
        XCTAssertNil(game.renewalGate)
        XCTAssertNil(game.summary)
        await game.resolveDraftGate(pass: false)
        XCTAssertNil(game.draftGate)
        XCTAssertEqual(game.secondRoundGate?.count, 1)
        let rookie = try XCTUnwrap(game.season?.pendingSecondRoundPlayers.first)
        XCTAssertFalse(game.season!.userRenewalAssets.contains { $0.kind == .player && $0.assetID == rookie.id })
        await game.continueSecondRoundAdvance()
        XCTAssertNil(game.summary)
        XCTAssertNil(game.message)
        let restored = GameController(saveURL: url)
        await restored.load()
        XCTAssertEqual(restored.season?.day, market)
        XCTAssertTrue(restored.season!.freeAgents.contains { $0.id == rookie.id })
        XCTAssertEqual(restored.season?.draftState?.completedRounds, [1, 2])
        XCTAssertFalse(restored.season!.freeAgencyResolved)
    }

    @MainActor
    func testNoOwnedPicksAdvancesStraightToBidDayAndShowsOnlyMarketReport() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let game = try await beforeDraft(dir.appendingPathComponent("no-picks.json"), noPicks: true)
        let market = try XCTUnwrap(game.season?.leagueCalendar.freeAgencyDay)
        await game.advance(through: market, label: "自由市场")
        if game.renewalGate != nil { await game.continueRenewalAdvance() }
        XCTAssertEqual(game.season?.day, market)
        XCTAssertEqual(game.season?.draftState?.completedRounds, [1, 2])
        XCTAssertFalse(game.showDraft)
        XCTAssertNil(game.draftGate)
        XCTAssertNil(game.summary)
        await game.advance(through: market, label: "一天")
        XCTAssertTrue(game.showFreeAgencyReport)
        await game.dismissFreeAgencyReport()
        await game.advance(through: market + 1, label: "一天")
        XCTAssertEqual(game.season?.day, market + 2)
        XCTAssertNil(game.summary)
    }

    @MainActor
    func testManualDraftCanAdvanceToSecondRoundWithoutReopeningFirst() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let game = try await beforeDraft(dir.appendingPathComponent("manual.json"))
        let calendar = try XCTUnwrap(game.season?.leagueCalendar)
        await game.advance(through: calendar.draftRound1Day, label: "选秀")
        XCTAssertTrue(game.showDraft)
        XCTAssertNil(game.summary)
        let player = try XCTUnwrap(game.season?.draftProspects.first { $0.teamID == 0 })
        await game.selectDraftProspect(player.id)
        XCTAssertEqual(game.season?.draftState?.completedRounds, [1])
        await game.advance(through: calendar.draftRound1Day, label: "次轮")
        XCTAssertEqual(game.season?.day, calendar.draftRound2Day)
        XCTAssertTrue(game.season!.awaitingUserDraftPick)
        await game.passDraftPick()
        game.showDraft = false
        await game.advance(through: calendar.freeAgencyDay, label: "自由市场")
        if game.renewalGate != nil { await game.continueRenewalAdvance() }
        XCTAssertEqual(game.season?.day, calendar.freeAgencyDay)
        XCTAssertNil(game.summary)
        XCTAssertNil(game.draftGate)
    }

    @MainActor
    func testAvatarMigrationAndIsolationAcrossSaves() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let first = GameController(saveURL: dir.appendingPathComponent("first.json"))
        let second = GameController(saveURL: dir.appendingPathComponent("second.json"))
        await first.load()
        await second.load()
        let id = try XCTUnwrap(first.season?.players.first?.id)
        let manifest = dir.appendingPathComponent("avatars.json")
        try JSONEncoder().encode([String(id): AvatarReference.card(42)]).write(to: manifest)
        let avatars = AvatarStore(root: dir)
        avatars.bindSeason(first.season)
        XCTAssertEqual(avatars.reference(for: id), .card(42))
        avatars.bindSeason(second.season)
        XCTAssertNil(avatars.reference(for: id))
        try avatars.set(.custom("second.png"), for: id)
        let restored = AvatarStore(root: dir)
        restored.bindSeason(first.season)
        XCTAssertEqual(restored.reference(for: id), .card(42))
        restored.bindSeason(second.season)
        XCTAssertEqual(restored.reference(for: id), .custom("second.png"))
        restored.bindSeason(second.season, slot: .second)
        XCTAssertNil(restored.reference(for: id))
        try restored.set(.card(77), for: id)
        restored.bindSeason(second.season, slot: .first)
        XCTAssertEqual(restored.reference(for: id), .custom("second.png"))
        restored.bindSeason(second.season, slot: .second)
        XCTAssertEqual(restored.reference(for: id), .card(77))
    }

    @MainActor
    func testSummerStopsBeforeRolloverAndPersistsItsOwnGames() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("summer.json")
        let seed = GameController(saveURL: url)
        await seed.load()
        let initial = try XCTUnwrap(seed.season)
        var save = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var league = try XCTUnwrap(save["league"] as? [String: Any])
        var season = try XCTUnwrap(league["season"] as? [String: Any])
        season["day"] = initial.yearLastDay - 1
        season["renewalsFinished"] = true
        season["freeAgencyResolved"] = true
        season["freeAgencyReportPresented"] = true
        league["season"] = season
        save["league"] = league
        try JSONSerialization.data(withJSONObject: save).write(to: url)
        let game = GameController(saveURL: url)
        await game.load()
        await game.advanceToSummerLeague()
        if game.season?.day == initial.yearLastDay { await game.advanceToSummerLeague() }
        XCTAssertNil(game.message)
        XCTAssertEqual(game.season?.phase, .complete)
        XCTAssertTrue(game.archives.isEmpty)
        let fixture = try XCTUnwrap(game.season?.nextSummerFixture)
        let player = try XCTUnwrap(game.season?.summerCandidates.first)
        try await game.playSummerGame(fixture: fixture, playerID: player.id, goal: .shooting)
        let resumed = GameController(saveURL: url)
        await resumed.load()
        XCTAssertEqual(resumed.season?.summerLeague?.games.count, 1)
        XCTAssertNotEqual(resumed.season?.nextSummerFixture, fixture)
        await resumed.startNextSeason()
        if resumed.newSeasonGate { await resumed.confirmStartNextSeason() }
        XCTAssertEqual(resumed.season?.day, 0)
        XCTAssertEqual(resumed.season?.summerLeague?.games.count, 1)
        XCTAssertNil(resumed.season?.nextSummerFixture)
        XCTAssertEqual(resumed.archives.count, 1)
    }

    @MainActor
    func testSingleRolloverRequestSettlesFinalDayAndPersists() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("career.json")
        let seed = GameController(saveURL: url)
        await seed.load()
        let initial = try XCTUnwrap(seed.season)
        var save = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var league = try XCTUnwrap(save["league"] as? [String: Any])
        var season = try XCTUnwrap(league["season"] as? [String: Any])
        // Isolate the end-of-offseason control flow from roster negotiations.
        season["renewalsFinished"] = true
        season["freeAgencyResolved"] = true
        season["freeAgencyReportPresented"] = true
        for offset in [6, 1, 0] {
            season["day"] = initial.yearLastDay - offset
            league["season"] = season
            save["league"] = league
            try JSONSerialization.data(withJSONObject: save).write(to: url)
            let game = GameController(saveURL: url)
            await game.load()
            await game.startNextSeason()
            if game.newSeasonGate { await game.confirmStartNextSeason() }
            if game.renewalGate != nil { await game.continueRenewalAdvance() }
            XCTAssertNil(game.message)
            XCTAssertNil(game.summary)
            let restarted = GameController(saveURL: url)
            await restarted.load()
            XCTAssertEqual(restarted.season?.leagueCalendar.startYear, initial.leagueCalendar.startYear + 1)
            XCTAssertEqual(restarted.season?.day, 0)
            XCTAssertEqual(restarted.archives.count, 1)
        }
    }
}
