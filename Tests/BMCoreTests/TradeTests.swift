import Foundation
import XCTest
@testable import BMCore

final class TradeTests: XCTestCase {
    func testPlayerValuationUsesAgePotentialContractAndInjuryFactors() throws {
        let season = try makeSeason()
        var player = try XCTUnwrap(season.roster(season.userTeamID).first)
        player.rating = 85
        player.age = 21
        player.potential = 7
        player.contractYears = 2
        player.salary = 0
        player.injuryState = 0

        let fair = RenewalRules.scaledSalaryBase(for: player, salaryIndex: season.salaryIndex)
        player.salary = fair / 2
        let base = 100.0 * exp(Double(85 - 78) * 0.16)
        let expectedByYears: [(Int, Double, Double)] = [
            (1, 1.04, 0.88),
            (2, 1.08, 0.96),
            (3, 1.12, 1.0)
        ]
        for (years, contractMultiplier, yearsMultiplier) in expectedByYears {
            player.contractYears = years
            let expected = base * 1.18 * 1.05 * contractMultiplier * yearsMultiplier
            XCTAssertEqual(season.neutralValue(of: player), expected, accuracy: 1e-9)
            XCTAssertEqual(TradeValuation.playerValue(of: player, in: season), expected, accuracy: 1e-9)
        }

        player.contractYears = 2
        let expected = base * 1.18 * 1.05 * 1.08 * 0.96
        player.injuryState = 5
        XCTAssertEqual(season.neutralValue(of: player), expected * 0.97, accuracy: 1e-8)
        player.injuryState = 30
        XCTAssertEqual(season.neutralValue(of: player), expected * 0.8, accuracy: 1e-8)
    }

    func testSuperstarCannotBeBoughtWithBenchRolePlayers() throws {
        let season = try makeSeason()
        let jokic = try XCTUnwrap(season.players.first { $0.rating >= 94 })
        let bench = season.players.filter { $0.teamID > 0 && $0.rating >= 76 && $0.rating <= 79 }.prefix(3)
        XCTAssertEqual(bench.count, 3)
        let benchBundle = season.bundleValue(players: Array(bench), picks: [])
        XCTAssertLessThan(benchBundle * 2.5, season.neutralValue(of: jokic))
    }

    func testCorePremiumUsesTopThreeAndDoesNotStack() throws {
        var season = try makeSeason()
        let teamID = season.userTeamID
        let playerIDs = season.roster(teamID).map(\.id)
        for index in season.players.indices where playerIDs.contains(season.players[index].id) {
            season.players[index].rating = 60
            season.players[index].age = 25
            season.players[index].potential = 6
        }
        let ratings = [90, 86, 83, 80, 79, 75]
        for (playerID, rating) in zip(playerIDs, ratings) {
            let index = try XCTUnwrap(season.players.firstIndex { $0.id == playerID })
            season.players[index].rating = rating
        }
        let ratedPlayers = ratings.enumerated().map { index, _ in
            season.players.first { $0.id == playerIDs[index] }!
        }
        XCTAssertEqual(TradeValuation.corePremium(for: ratedPlayers[0], teamID: teamID, in: season), 0.30, accuracy: 1e-9)
        XCTAssertEqual(TradeValuation.corePremium(for: ratedPlayers[1], teamID: teamID, in: season), 0.20, accuracy: 1e-9)
        XCTAssertEqual(TradeValuation.corePremium(for: ratedPlayers[2], teamID: teamID, in: season), 0.12, accuracy: 1e-9)
        XCTAssertEqual(TradeValuation.corePremium(for: ratedPlayers[3], teamID: teamID, in: season), 0, accuracy: 1e-9)
        XCTAssertEqual(TradeValuation.corePremium(for: ratedPlayers[4], teamID: teamID, in: season), 0, accuracy: 1e-9)

        let youngIndex = try XCTUnwrap(season.players.firstIndex { $0.id == playerIDs[5] })
        season.players[youngIndex].age = 22
        season.players[youngIndex].potential = 8
        let young = season.players[youngIndex]
        XCTAssertEqual(TradeValuation.corePremium(for: young, teamID: teamID, in: season), 0.12, accuracy: 1e-9)

        let topIndex = try XCTUnwrap(season.players.firstIndex { $0.id == playerIDs[0] })
        season.players[topIndex].age = 22
        season.players[topIndex].potential = 8
        XCTAssertEqual(TradeValuation.corePremium(for: season.players[topIndex], teamID: teamID, in: season), 0.30, accuracy: 1e-9)
    }

    func testFourthRatedPlayerDoesNotReceiveCorePremium() throws {
        var season = try makeSeason()
        let teamID = season.userTeamID
        let playerIDs = season.roster(teamID).map(\.id)
        for index in season.players.indices where playerIDs.contains(season.players[index].id) {
            season.players[index].rating = 60
            season.players[index].age = 25
            season.players[index].potential = 6
        }
        for (playerID, rating) in zip(playerIDs, [90, 89, 88, 85]) {
            let index = try XCTUnwrap(season.players.firstIndex { $0.id == playerID })
            season.players[index].rating = rating
        }
        let fourth = try XCTUnwrap(season.players.first { $0.id == playerIDs[3] })
        XCTAssertEqual(TradeValuation.corePremium(for: fourth, teamID: teamID, in: season), 0, accuracy: 1e-9)
    }

    func testStrategyUsesConferenceStrengthBeforeStandingsExist() throws {
        var season = try makeSeason()
        let conference = try XCTUnwrap(season.team(season.userTeamID)?.conference)
        let conferenceTeams = season.teams.filter { $0.conference == conference }
        let weakTeam = try XCTUnwrap(conferenceTeams.first { $0.id != season.userTeamID })
        let strongTeam = try XCTUnwrap(conferenceTeams.last { $0.id != season.userTeamID && $0.id != weakTeam.id })
        for index in season.players.indices {
            if season.players[index].teamID == weakTeam.id {
                season.players[index].rating = 50
            } else if season.players[index].teamID == strongTeam.id {
                season.players[index].rating = 99
            }
        }
        XCTAssertEqual(season.tradeStrategy(for: weakTeam.id), "重建")
        XCTAssertEqual(season.tradeStrategy(for: strongTeam.id), "争冠")
        var youngPlayer = try XCTUnwrap(season.roster(weakTeam.id).first)
        youngPlayer.age = 22
        XCTAssertEqual(
            TradeValuation.strategyFactor(for: youngPlayer, teamID: weakTeam.id, in: season),
            1.15,
            accuracy: 1e-9
        )
        XCTAssertEqual(
            TradeValuation.strategyFactor(for: youngPlayer, teamID: strongTeam.id, in: season),
            0.90,
            accuracy: 1e-9
        )
        let pick = TradePick(
            draftYear: season.leagueCalendar.startYear + 1,
            round: 1,
            originalTeamID: weakTeam.id
        )
        XCTAssertEqual(TradeValuation.strategyFactor(for: pick, teamID: weakTeam.id, in: season), 1.15, accuracy: 1e-9)
        XCTAssertEqual(TradeValuation.strategyFactor(for: pick, teamID: strongTeam.id, in: season), 0.80, accuracy: 1e-9)
    }

    func testEvaluationNotesExposeStrategyCoreAndInjuryDeltas() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        for index in season.players.indices {
            season.players[index].salary = 0
            season.players[index].rating = 70
            season.players[index].age = 25
            season.players[index].potential = 6
        }
        for index in season.players.indices where season.players[index].teamID == partnerID {
            season.players[index].rating = 50
        }
        for index in season.coaches.indices where
            season.coaches[index].teamID == userID || season.coaches[index].teamID == partnerID {
            season.coaches[index].salary = 0
        }
        season.salaryPenalties[userID] = 0
        season.salaryPenalties[partnerID] = 0
        let userAsset = try XCTUnwrap(season.roster(userID).first)
        let userIndex = try XCTUnwrap(season.players.firstIndex { $0.id == userAsset.id })
        season.players[userIndex].rating = 80
        season.players[userIndex].age = 22
        let partnerAsset = try XCTUnwrap(season.roster(partnerID).first)
        let partnerIndex = try XCTUnwrap(season.players.firstIndex { $0.id == partnerAsset.id })
        season.players[partnerIndex].rating = 88
        season.players[partnerIndex].age = 31
        season.players[partnerIndex].injuryState = 5
        season.players[partnerIndex].contractYears = 3

        let evaluation = try season.evaluate(TradeOffer(
            partnerID: partnerID,
            outgoingIDs: [userAsset.id],
            incomingIDs: [partnerAsset.id]
        ))
        XCTAssertTrue(evaluation.assetNotes.contains("\(userAsset.name)：对方重视 +15%"))
        XCTAssertTrue(evaluation.assetNotes.contains("\(partnerAsset.name)：对方看低 −15%"))
        XCTAssertTrue(evaluation.assetNotes.contains("\(partnerAsset.name)：核心 +20%"))
        XCTAssertTrue(evaluation.assetNotes.contains("\(partnerAsset.name)：伤病 −3%"))
    }

    func testBundleDiminishingReturnsAndPickOwnershipDefaults() throws {
        let season = try makeSeason()
        let userID = season.userTeamID
        let first = TradePick(draftYear: season.leagueCalendar.startYear + 1, round: 1, originalTeamID: userID)
        let second = TradePick(draftYear: season.leagueCalendar.startYear + 1, round: 2, originalTeamID: userID)
        XCTAssertEqual(season.owner(of: first), userID)
        XCTAssertEqual(season.owner(of: second), userID)
        XCTAssertEqual(
            first.key,
            "\(season.leagueCalendar.startYear + 1)-1-\(userID)"
        )

        let player = try XCTUnwrap(season.roster(userID).first)
        let single = season.bundleValue(players: [player], picks: [])
        let double = season.bundleValue(players: [player, player], picks: [])
        XCTAssertEqual(double, single * 1.62, accuracy: 1e-9)
    }

    func testAIRejectsOneStarForThreeLowRatedPlayers() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let smallestPartner = season.teams
            .filter { $0.id != userID }
            .min { season.roster($0.id).count < season.roster($1.id).count }
        let partnerID = try XCTUnwrap(smallestPartner?.id)
        let donorTeams = season.teams.filter { $0.id != userID && $0.id != partnerID }.prefix(2)
        for donor in donorTeams {
            let playerIndex = try XCTUnwrap(season.players.firstIndex { $0.teamID == donor.id })
            season.players[playerIndex].teamID = userID
        }
        for index in season.players.indices {
            season.players[index].salary = 0
            if season.players[index].teamID == userID {
                season.players[index].rating = 70
                season.players[index].age = 25
                season.players[index].potential = 6
                season.players[index].contractYears = 3
            } else if season.players[index].teamID == partnerID {
                season.players[index].salary = 0
            }
        }
        for index in season.coaches.indices { season.coaches[index].salary = 0 }
        season.salaryPenalties = Dictionary(uniqueKeysWithValues: season.teams.map { ($0.id, 0) })
        let lowRatedPlayers = Array(season.roster(userID).prefix(3))
        let star = try XCTUnwrap(season.roster(partnerID).first)
        let starIndex = try XCTUnwrap(season.players.firstIndex { $0.id == star.id })
        season.players[starIndex].rating = 88
        season.players[starIndex].age = 25
        season.players[starIndex].potential = 6
        season.players[starIndex].contractYears = 3
        let offer = TradeOffer(
            partnerID: partnerID,
            outgoingIDs: Set(lowRatedPlayers.map(\.id)),
            incomingIDs: [star.id]
        )

        let evaluation = try season.evaluate(offer)
        XCTAssertNil(evaluation.failure)
        XCTAssertEqual(evaluation.verdict, .reject)
    }

    func testTradeWindowsAndPickYearsMoveAfterDraftDay() throws {
        var season = try makeSeason()
        let calendar = season.leagueCalendar
        season = try settingDay(season, day: calendar.openingDay)
        XCTAssertTrue(season.tradeWindowOpen)
        season = try settingDay(season, day: calendar.tradeDeadlineDay)
        XCTAssertTrue(season.tradeWindowOpen)
        XCTAssertEqual(season.tradeWindowStatus, "交易截止日")

        season = try settingDay(season, day: calendar.tradeDeadlineDay + 1)
        season.postseason = nil
        XCTAssertFalse(season.tradeWindowOpen)
        XCTAssertEqual(season.tradeWindowStatus, "交易已截止，总决赛结束后重新开放")
        XCTAssertTrue(season.processDailyTrades(on: season.day).isEmpty)
        XCTAssertFalse(season.tradeHistory.contains { $0.kind == .ai })

        let championed = try postseasonWithChampion(in: season)
        season.postseason = championed
        season = try settingDay(season, day: calendar.freeAgencyDay)
        XCTAssertTrue(season.tradeWindowOpen)
        XCTAssertEqual(season.tradeWindowStatus, "休赛期交易窗口，7 月 7 日关闭")
        season = try settingDay(season, day: calendar.freeAgencyLastDay)
        XCTAssertTrue(season.tradeWindowOpen)
        season = try settingDay(season, day: season.day + 1)
        XCTAssertFalse(season.tradeWindowOpen)

        season = try settingDay(season, day: calendar.draftRound1Day - 1)
        let beforeDraft = season.tradablePicks(of: season.userTeamID)
        XCTAssertEqual(Set(beforeDraft.map(\.draftYear)), Set((calendar.startYear + 1)...(calendar.startYear + 5)))
        season = try settingDay(season, day: calendar.draftRound1Day)
        let afterDraft = season.tradablePicks(of: season.userTeamID)
        XCTAssertEqual(Set(afterDraft.map(\.draftYear)), Set((calendar.startYear + 2)...(calendar.startYear + 6)))
        XCTAssertEqual(beforeDraft.count, 10)
        XCTAssertEqual(afterDraft.count, 10)
        for pick in Set(beforeDraft + afterDraft) {
            XCTAssertEqual(season.isTradable(pick, from: season.userTeamID), afterDraft.contains(pick))
        }
        let year = calendar.startYear + 2
        let invalidRound = TradePick(draftYear: year, round: 3, originalTeamID: season.userTeamID)
        let invalidTeam = TradePick(draftYear: year, round: 1, originalTeamID: -1)
        XCTAssertFalse(season.isTradable(invalidRound, from: season.userTeamID))
        XCTAssertFalse(season.isTradable(invalidTeam, from: -1))
    }

    func testOffseasonValuationUsesPendingSalaryAndYears() throws {
        var season = try makeSeason()
        season.postseason = try postseasonWithChampion(in: season)
        season = try settingDay(season, day: season.leagueCalendar.freeAgencyDay)
        var player = try XCTUnwrap(season.roster(season.userTeamID).first)
        player.rating = 85
        player.age = 25
        player.potential = 6
        player.contractYears = 1
        player.salary = RenewalRules.scaledSalaryBase(for: player, salaryIndex: season.salaryIndex)
        player.injuryState = 0
        player.pendingContract = PendingContract(salary: player.salary / 2, years: 2)

        let expected = 100.0 * exp(Double(85 - 78) * 0.16) * 1.08 * 1.08 * 0.96
        XCTAssertEqual(TradeValuation.playerValue(of: player, in: season), expected, accuracy: 1e-8)
    }

    func testOffseasonTradeMatchingUsesNextSeasonSalary() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        season.postseason = try postseasonWithChampion(in: season)
        season = try settingDay(season, day: season.leagueCalendar.freeAgencyDay)
        for index in season.players.indices where
            season.players[index].teamID == userID || season.players[index].teamID == partnerID {
            season.players[index].salary = 0
            season.players[index].contractYears = 1
            season.players[index].pendingContract = nil
        }
        for index in season.coaches.indices where
            season.coaches[index].teamID == userID || season.coaches[index].teamID == partnerID {
            season.coaches[index].salary = 0
        }
        let outgoing = try XCTUnwrap(season.roster(userID).first)
        let incoming = try XCTUnwrap(season.roster(partnerID).first)
        let outgoingIndex = try XCTUnwrap(season.players.firstIndex { $0.id == outgoing.id })
        let incomingIndex = try XCTUnwrap(season.players.firstIndex { $0.id == incoming.id })
        season.players[outgoingIndex].pendingContract = PendingContract(salary: 10_000_000, years: 2)
        season.players[incomingIndex].pendingContract = PendingContract(salary: 11_500_000, years: 2)
        season.nextSeasonSalaryPenalties[userID] = season.salaryCap + 50_000_000
        season.nextSeasonSalaryPenalties[partnerID] = season.salaryCap + 50_000_000

        let evaluation = try season.evaluate(TradeOffer(
            partnerID: partnerID,
            outgoingIDs: [outgoing.id],
            incomingIDs: [incoming.id]
        ))
        XCTAssertEqual(evaluation.outgoingSalary, 10_000_000)
        XCTAssertEqual(evaluation.incomingSalary, 11_500_000)
        XCTAssertEqual(evaluation.failure, .salaryMismatch)
    }

    func testDraftPickValuationUsesStrengthBeforePublishedOrder() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let weakestTeamID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        for index in season.players.indices {
            season.players[index].rating = season.players[index].teamID == weakestTeamID ? 40 : 60
        }
        let currentYear = season.leagueCalendar.startYear + 1
        let currentPick = TradePick(draftYear: currentYear, round: 1, originalTeamID: weakestTeamID)
        XCTAssertEqual(TradeValuation.strengthRank(of: weakestTeamID, in: season), 1)
        XCTAssertEqual(TradeValuation.pickValue(of: currentPick, in: season), 520, accuracy: 1e-9)

        let oneYearAhead = TradePick(draftYear: currentYear + 1, round: 1, originalTeamID: weakestTeamID)
        let expectedOneYear = (25.0 + 495.0 * pow(0.88, 8.25 - 1)) * 0.95
        XCTAssertEqual(TradeValuation.pickValue(of: oneYearAhead, in: season), expectedOneYear, accuracy: 1e-9)
        let distantPick = TradePick(draftYear: currentYear + 2, round: 1, originalTeamID: weakestTeamID)
        XCTAssertEqual(TradeValuation.pickRange(of: distantPick, in: season), 14...18)

        var order = season.teams.map(\.id).filter { $0 != weakestTeamID }
        order.insert(weakestTeamID, at: 4)
        season.draftState = DraftState(prospectIDs: [], order: order)
        season = try settingDay(season, day: season.leagueCalendar.draftRound1Day)
        XCTAssertEqual(TradeValuation.pickValue(of: currentPick, in: season), 25.0 + 495.0 * pow(0.88, 4), accuracy: 1e-9)
        XCTAssertEqual(TradeValuation.pickRange(of: currentPick, in: season), 5...5)
    }

    func testForceTradeIsOneShotAndPersistsAfterNegotiationsStop() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("trade.json")
        let store = GameStore(url: url)
        let season = try await store.startNewLeague(options: .init(userTeamID: 1, seed: 2027)).season
        let year = season.leagueCalendar.startYear + 1
        let outgoing = TradePick(draftYear: year, round: 2, originalTeamID: 1)
        let incoming = TradePick(draftYear: year, round: 1, originalTeamID: 2)
        let offer = TradeOffer(partnerID: 2, outgoingIDs: [], incomingIDs: [],
                               outgoingPicks: [outgoing], incomingPicks: [incoming])
        for _ in 0..<5 {
            let result = try await store.submit(offer)
            XCTAssertFalse(result.accepted)
        }
        let forced = try await store.submit(offer, force: true)
        XCTAssertEqual(forced.evaluation.verdict, .reject)
        XCTAssertTrue(forced.accepted)
        var saved = try await GameStore(url: url).load()
        XCTAssertEqual(saved.owner(of: incoming), 1)
        XCTAssertEqual(saved.owner(of: outgoing), 2)
        XCTAssertEqual(saved.tradePatience(for: 2), 0)
        XCTAssertThrowsError(try saved.submit(offer, force: true)) {
            XCTAssertEqual($0 as? GameError, .invalidTrade)
        }
        let reverse = TradeOffer(partnerID: 2, outgoingIDs: [], incomingIDs: [],
                                 outgoingPicks: [incoming], incomingPicks: [outgoing])
        XCTAssertThrowsError(try saved.submit(reverse)) {
            XCTAssertEqual($0 as? GameError, .tradePartnerUnavailable)
        }
        XCTAssertEqual(saved.tradeHistory.count, 1)
    }

    func testPickOnlyForceTradeTransfersPicksAndRecordsHistory() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        let outgoing = TradePick(
            draftYear: season.leagueCalendar.startYear + 1,
            round: 2,
            originalTeamID: userID
        )
        let incoming = TradePick(
            draftYear: season.leagueCalendar.startYear + 1,
            round: 1,
            originalTeamID: partnerID
        )
        let offer = TradeOffer(
            partnerID: partnerID,
            outgoingIDs: [],
            incomingIDs: [],
            outgoingPicks: [outgoing],
            incomingPicks: [incoming]
        )

        XCTAssertTrue(try season.submit(offer, force: true))
        XCTAssertEqual(season.owner(of: outgoing), partnerID)
        XCTAssertEqual(season.owner(of: incoming), userID)
        XCTAssertEqual(season.tradeHistory.last?.kind, .user)
        XCTAssertTrue(season.tradeHistory.last?.teamAReceived.contains(.pick(incoming)) == true)
        XCTAssertTrue(season.tradeHistory.last?.teamBReceived.contains(.pick(outgoing)) == true)
        let audit = try XCTUnwrap(season.tradeRosterAudits.last)
        XCTAssertEqual(audit.kind, .user)
        XCTAssertTrue(rosterAfterTradeIsAllowed(before: audit.teamABefore, after: audit.teamAAfter))
        XCTAssertTrue(rosterAfterTradeIsAllowed(before: audit.teamBBefore, after: audit.teamBAfter))
    }

    private func draftNight() throws -> Season {
        var season = try makeSeason()
        season.postseason = try postseasonWithChampion(in: season)
        season = try settingDay(season, day: season.leagueCalendar.draftRound1Day)
        XCTAssertTrue(season.drawLottery())
        let order = try XCTUnwrap(season.lotteryResult?.firstRoundOrder)
        for (index, original) in order.enumerated() {
            let pick = TradePick(draftYear: season.previewDraftYear, round: 1, originalTeamID: original)
            season.pickOwners[pick.key] = index == 0 ? 1 : (original == 1 ? 2 : original)
        }
        return season
    }

    func testDraftNightMoveDownSavesNewClockAndRejectsSpentPicks() async throws {
        struct Save: Encodable {
            let version = 5
            let league: League
        }
        var season = try draftNight()
        let year = season.previewDraftYear
        let board = season.remainingDraftPicks
        XCTAssertEqual(board.count, 60)
        let first = try XCTUnwrap(board.first).asset(year: year)
        let fifth = try XCTUnwrap(board.first { $0.id == 5 })
        let target = fifth.asset(year: year)
        XCTAssertTrue(season.tradablePicks(of: 1).contains(first))
        XCTAssertTrue(season.tradablePicks(of: fifth.teamID).contains(target))
        XCTAssertEqual(season.tradeValueRange(for: target), 5...5)
        XCTAssertGreaterThan(season.neutralValue(of: first), season.neutralValue(of: target))
        season.prepareDraft()
        XCTAssertEqual(season.currentDraftPick?.id, 1)
        let offer = TradeOffer(partnerID: fifth.teamID, outgoingIDs: [], incomingIDs: [],
                               outgoingPicks: [first], incomingPicks: [target])
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("draft.json")
        let store = GameStore(url: url)
        _ = try await store.importSaveData(JSONEncoder().encode(Save(league: League(season: season))))
        let accepted = try await store.submit(offer)
        XCTAssertTrue(accepted.accepted)
        var saved = try await GameStore(url: url).load()
        XCTAssertEqual(saved.draftState, accepted.season.draftState)
        XCTAssertEqual(saved.currentDraftPick?.id, 5)
        XCTAssertTrue(saved.awaitingUserDraftPick)
        XCTAssertEqual(saved.owner(of: first), fifth.teamID)
        XCTAssertEqual(saved.owner(of: target), 1)
        XCTAssertEqual(saved.tradeHistory.last?.teamAReceived, [.pick(target)])
        XCTAssertEqual(saved.draftState?.picks.first?.teamID, fifth.teamID)
        XCTAssertFalse(saved.isTradable(first, from: fifth.teamID))
        XCTAssertFalse(saved.tradablePicks(of: fifth.teamID).contains(first))
        let reverse = TradeOffer(partnerID: fifth.teamID, outgoingIDs: [], incomingIDs: [],
                                 outgoingPicks: [target], incomingPicks: [first])
        XCTAssertThrowsError(try saved.submit(reverse, force: true))
        XCTAssertEqual(saved.currentDraftPick?.id, 5)
        XCTAssertTrue(saved.autoResolveUserDraftPick())
        XCTAssertFalse(saved.isTradable(target, from: 1))
        XCTAssertEqual(saved.remainingDraftPicks.map(\.id), Array(31...60))
        let rookies = try XCTUnwrap(saved.draftState?.picks.compactMap(\.playerID))
        XCTAssertEqual(rookies.count, 30)
        XCTAssertEqual(Set(rookies).count, 30)
        XCTAssertEqual(saved.players.first { $0.id == rookies[4] }?.teamID, 1)
    }

    func testBuyingAnotherPickKeepsCurrentTurnAndClearsCompetingOffer() throws {
        var season = try draftNight()
        season.prepareDraft()
        let first = try XCTUnwrap(season.currentDraftPick)
        let next = try XCTUnwrap(season.remainingDraftPicks.first { $0.id == 3 })
        let target = next.asset(year: season.previewDraftYear)
        let future = TradePick(draftYear: season.previewDraftYear + 1, round: 1, originalTeamID: 1)
        season.tradeOffers = [IncomingTradeOffer(id: 7, teamID: next.teamID, createdDay: season.day,
            expiresDay: season.day + 2, userOutgoingIDs: [], userIncomingIDs: [],
            userOutgoingPicks: [future], userIncomingPicks: [target])]
        XCTAssertTrue(try season.submit(TradeOffer(partnerID: next.teamID, outgoingIDs: [], incomingIDs: [],
            outgoingPicks: [future], incomingPicks: [target]), force: true))
        XCTAssertEqual(season.currentDraftPick, first)
        XCTAssertTrue(season.tradeOffers.isEmpty)
        XCTAssertThrowsError(try season.acceptIncomingTradeOffer(id: 7))
        XCTAssertTrue(season.passDraftPick())
        XCTAssertTrue(season.awaitingUserDraftPick)
        XCTAssertEqual(season.currentDraftPick?.id, next.id)
    }

    func testSecondRoundTradesPassAndExpiredOffers() throws {
        var season = try draftNight()
        season.prepareDraft()
        let year = season.previewDraftYear
        let first = try XCTUnwrap(season.currentDraftPick).asset(year: year)
        let last = try XCTUnwrap(season.remainingDraftPicks.last { $0.teamID != 1 })
        let target = last.asset(year: year)
        let future = TradePick(draftYear: year + 1, round: 1, originalTeamID: 1)
        season.tradeOffers = [IncomingTradeOffer(id: 1, teamID: last.teamID, createdDay: season.day,
            expiresDay: season.day + 3, userOutgoingIDs: [], userIncomingIDs: [],
            userOutgoingPicks: [first], userIncomingPicks: [target])]
        XCTAssertTrue(season.passDraftPick())
        XCTAssertTrue(season.tradeOffers.isEmpty)
        XCTAssertFalse(season.isTradable(first, from: 1))
        XCTAssertTrue(season.isTradable(target, from: last.teamID))
        season = try settingDay(season, day: season.leagueCalendar.draftRound2Day)
        XCTAssertTrue(try season.submit(TradeOffer(partnerID: last.teamID, outgoingIDs: [], incomingIDs: [],
            outgoingPicks: [future], incomingPicks: [target]), force: true))
        XCTAssertEqual(season.tradeValueRange(for: target), last.id...last.id)
        season.prepareDraft()
        var stops: [Int] = []
        while season.awaitingUserDraftPick {
            let slot = try XCTUnwrap(season.currentDraftPick)
            stops.append(slot.id)
            guard season.passDraftPick() else { return XCTFail("次轮未推进") }
            XCTAssertFalse(season.isTradable(slot.asset(year: year), from: 1))
        }
        XCTAssertEqual(stops.count, 2)
        XCTAssertTrue(stops.contains(last.id))
        XCTAssertTrue(season.remainingDraftPicks.isEmpty)
        XCTAssertEqual(season.draftState?.completedRounds, [1, 2])
        XCTAssertTrue(season.isTradable(future, from: last.teamID))
    }

    func testTradingAnnouncedCurrentDraftPickUpdatesDraftOrderOwner() throws {
        var season = try makeSeason()
        season = try settingDay(season, day: season.leagueCalendar.lotteryDay)
        season.postseason = try postseasonWithChampion(in: season)
        XCTAssertTrue(season.drawLottery())
        let result = try XCTUnwrap(season.lotteryResult)
        var state = try XCTUnwrap(season.draftState)
        state.createPicks(
            order: result.firstRoundOrder,
            secondRoundOrder: result.secondRoundOrder
        )
        for index in state.picks.indices {
            let originalTeamID = state.picks[index].teamID
            state.picks[index].originalTeamID = originalTeamID
            let pick = TradePick(
                draftYear: season.leagueCalendar.startYear + 1,
                round: state.picks[index].round,
                originalTeamID: originalTeamID
            )
            state.picks[index].teamID = season.owner(of: pick)
        }
        state.orderAnnounced = true
        season.draftState = state

        let userID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        let userPick = TradePick(
            draftYear: season.leagueCalendar.startYear + 1,
            round: 1,
            originalTeamID: userID
        )
        let partnerPick = TradePick(
            draftYear: season.leagueCalendar.startYear + 1,
            round: 1,
            originalTeamID: partnerID
        )
        let pickBefore = try XCTUnwrap(season.draftState?.picks.first {
            $0.round == 1 && $0.originalTeamID == userID
        })
        XCTAssertEqual(pickBefore.teamID, userID)

        XCTAssertTrue(try season.submit(TradeOffer(
            partnerID: partnerID,
            outgoingIDs: [],
            incomingIDs: [],
            outgoingPicks: [userPick],
            incomingPicks: [partnerPick]
        ), force: true))

        let pickAfter = try XCTUnwrap(season.draftState?.picks.first {
            $0.round == 1 && $0.originalTeamID == userID
        })
        XCTAssertEqual(pickAfter.teamID, partnerID)
        XCTAssertEqual(pickAfter.originalTeamID, userID)
    }

    func testTradingAwayUserPlayerRemovesItsTrainingPlan() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        for index in season.players.indices where
            season.players[index].teamID == userID || season.players[index].teamID == partnerID {
            season.players[index].salary = 0
        }
        for index in season.coaches.indices where
            season.coaches[index].teamID == userID || season.coaches[index].teamID == partnerID {
            season.coaches[index].salary = 0
        }
        season.salaryPenalties[userID] = 0
        season.salaryPenalties[partnerID] = 0
        let outgoing = try XCTUnwrap(season.roster(userID).first)
        let incoming = try XCTUnwrap(season.roster(partnerID).first)
        try season.setTrainingPlan(playerID: outgoing.id, plan: .role(.playmaker))
        XCTAssertNotNil(season.trainingPlans[outgoing.id])

        XCTAssertTrue(try season.submit(TradeOffer(
            partnerID: partnerID,
            outgoingIDs: [outgoing.id],
            incomingIDs: [incoming.id]
        ), force: true))
        XCTAssertNil(season.trainingPlans[outgoing.id])
    }

    func testForceTradeBypassesIntentButNotHardCapRules() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        for index in season.players.indices where
            season.players[index].teamID == userID || season.players[index].teamID == partnerID {
            season.players[index].salary = 0
        }
        for index in season.coaches.indices where
            season.coaches[index].teamID == userID || season.coaches[index].teamID == partnerID {
            season.coaches[index].salary = 0
        }
        season.salaryPenalties[userID] = 0
        season.salaryPenalties[partnerID] = 0

        let outgoing = try XCTUnwrap(season.roster(userID).first)
        let remaining = try XCTUnwrap(season.roster(userID).first { $0.id != outgoing.id })
        let incoming = try XCTUnwrap(season.roster(partnerID).first)
        season.players[season.players.firstIndex { $0.id == outgoing.id }!].salary = 10_000_000
        season.players[season.players.firstIndex { $0.id == remaining.id }!].salary =
            season.hardCap - 250_000 - 10_000_000
        season.players[season.players.firstIndex { $0.id == incoming.id }!].salary = 10_500_000
        let offer = TradeOffer(
            partnerID: partnerID,
            outgoingIDs: [outgoing.id],
            incomingIDs: [incoming.id]
        )
        let evaluation = try season.evaluate(offer)
        XCTAssertFalse(evaluation.salaryMatches)
        XCTAssertTrue(evaluation.problem?.contains("硬工资帽") == true)
        XCTAssertThrowsError(try season.submit(offer, force: true)) {
            XCTAssertEqual($0 as? GameError, .salaryMismatch)
        }
    }

    func testAssetLimitsWindowAndPartnerPatienceErrors() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        let userPlayerIDs = Set(season.roster(userID).prefix(6).map(\.id))
        let partnerPick = TradePick(
            draftYear: season.leagueCalendar.startYear + 1,
            round: 2,
            originalTeamID: partnerID
        )
        XCTAssertThrowsError(try season.evaluate(TradeOffer(
            partnerID: partnerID,
            outgoingIDs: userPlayerIDs,
            incomingIDs: [],
            incomingPicks: [partnerPick]
        ))) {
            XCTAssertEqual($0 as? GameError, .tradeAssetLimit)
        }

        season.tradePatience[partnerID] = 0
        XCTAssertNoThrow(try season.evaluate(TradeOffer(
            partnerID: partnerID,
            outgoingIDs: [],
            incomingIDs: [],
            outgoingPicks: [TradePick(
                draftYear: season.leagueCalendar.startYear + 1,
                round: 2,
                originalTeamID: userID
            )],
            incomingPicks: [partnerPick]
        )))
        XCTAssertThrowsError(try season.askPartner(
            partnerID: partnerID,
            outgoingIDs: [],
            outgoingPicks: [TradePick(
                draftYear: season.leagueCalendar.startYear + 1,
                round: 2,
                originalTeamID: userID
            )],
            incomingIDs: [],
            incomingPicks: []
        )) {
            XCTAssertEqual($0 as? GameError, .tradePartnerUnavailable)
        }
        XCTAssertThrowsError(try season.submit(
            TradeOffer(
                partnerID: partnerID,
                outgoingIDs: [],
                incomingIDs: [],
                outgoingPicks: [TradePick(
                    draftYear: season.leagueCalendar.startYear + 1,
                    round: 2,
                    originalTeamID: userID
                )],
                incomingPicks: [partnerPick]
            )
        )) {
            XCTAssertEqual($0 as? GameError, .tradePartnerUnavailable)
        }

        season = try settingDay(season, day: season.leagueCalendar.tradeDeadlineDay + 1)
        season.postseason = nil
        XCTAssertThrowsError(try season.evaluate(TradeOffer(
            partnerID: partnerID,
            outgoingIDs: [],
            incomingIDs: [],
            outgoingPicks: [TradePick(
                draftYear: season.leagueCalendar.startYear + 1,
                round: 2,
                originalTeamID: userID
            )],
            incomingPicks: [partnerPick]
        ))) {
            XCTAssertEqual($0 as? GameError, .tradeWindowClosed)
        }
    }

    func testRejectedTradeReducesPatienceAndDailyRestorationRecoversIt() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        let userPick = TradePick(
            draftYear: season.leagueCalendar.startYear + 1,
            round: 2,
            originalTeamID: userID
        )
        let partner = try XCTUnwrap(season.roster(partnerID).max { $0.rating < $1.rating })
        let partnerIndex = try XCTUnwrap(season.players.firstIndex { $0.id == partner.id })
        season.players[partnerIndex].salary = 0
        let offer = TradeOffer(
            partnerID: partnerID,
            outgoingIDs: [],
            incomingIDs: [partner.id],
            outgoingPicks: [userPick]
        )
        let evaluation = try season.evaluate(offer)
        XCTAssertEqual(evaluation.verdict, .reject)
        XCTAssertEqual(evaluation.acceptance, Int(evaluation.interest * 100))
        XCTAssertFalse(try season.submit(offer))
        XCTAssertEqual(season.tradePatience(for: partnerID), 4)

        season.tradePatienceRestoredDay = season.day
        season = try settingDay(season, day: season.day + 5)
        _ = season.processDailyTrades(on: season.day)
        XCTAssertEqual(season.tradePatience(for: partnerID), 5)
    }

    func testIncomingOfferExpirationAndAcceptanceRevalidateAssets() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        let userPick = TradePick(
            draftYear: season.leagueCalendar.startYear + 1,
            round: 2,
            originalTeamID: userID
        )
        let partnerPick = TradePick(
            draftYear: season.leagueCalendar.startYear + 1,
            round: 2,
            originalTeamID: partnerID
        )
        season.tradeOffers = [
            IncomingTradeOffer(
                id: 1,
                teamID: partnerID,
                createdDay: 0,
                expiresDay: 0,
                userOutgoingIDs: [],
                userIncomingIDs: [],
                userOutgoingPicks: [userPick],
                userIncomingPicks: [partnerPick]
            )
        ]
        season = try settingDay(season, day: 1)
        XCTAssertThrowsError(try season.acceptIncomingTradeOffer(id: 1))
        XCTAssertEqual(season.owner(of: userPick), userID)
        _ = season.processDailyTrades(on: season.day)
        XCTAssertFalse(season.tradeOffers.contains { $0.id == 1 })
        XCTAssertEqual(season.expiredTradeOfferCount, 1)

        season = try settingDay(season, day: season.leagueCalendar.openingDay)
        season.tradeOffers = [
            IncomingTradeOffer(
                id: 2,
                teamID: partnerID,
                createdDay: season.day,
                expiresDay: season.day + 5,
                userOutgoingIDs: [],
                userIncomingIDs: [],
                userOutgoingPicks: [userPick],
                userIncomingPicks: [partnerPick]
            )
        ]
        XCTAssertTrue(try season.acceptIncomingTradeOffer(id: 2))
        XCTAssertEqual(season.owner(of: userPick), partnerID)
        XCTAssertEqual(season.owner(of: partnerPick), userID)
        XCTAssertFalse(season.tradeOffers.contains { $0.id == 2 })
        let audit = try XCTUnwrap(season.tradeRosterAudits.last)
        XCTAssertEqual(audit.kind, .aiOffer)
        XCTAssertTrue(rosterAfterTradeIsAllowed(before: audit.teamABefore, after: audit.teamAAfter))
        XCTAssertTrue(rosterAfterTradeIsAllowed(before: audit.teamBBefore, after: audit.teamBAfter))
    }

    func testTradeHistoryNewsUsesRecordedDayAndGroupsSmallAITrades() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let teamIDs = season.teams.map(\.id).filter { $0 != userID }
        let day = season.leagueCalendar.freeAgencyDay + 2
        let important = TradePlayerSnapshot(id: 90_001, name: "高评分球员", position: .center, rating: 82)
        let ordinary = TradePlayerSnapshot(id: 90_002, name: "普通球员", position: .pointGuard, rating: 72)
        season.tradeHistory = [
            TradeRecord(
                id: 1,
                seasonStartYear: season.leagueCalendar.startYear,
                day: day,
                teamA: userID,
                teamB: teamIDs[0],
                teamAReceived: [.player(ordinary)],
                teamBReceived: [.player(important)],
                kind: .user
            ),
            TradeRecord(
                id: 2,
                seasonStartYear: season.leagueCalendar.startYear,
                day: day,
                teamA: teamIDs[0],
                teamB: teamIDs[1],
                teamAReceived: [.player(ordinary)],
                teamBReceived: [.player(ordinary)],
                kind: .ai
            ),
            TradeRecord(
                id: 3,
                seasonStartYear: season.leagueCalendar.startYear,
                day: day,
                teamA: teamIDs[1],
                teamB: teamIDs[2],
                teamAReceived: [.pick(TradePick(
                    draftYear: season.leagueCalendar.startYear + 1,
                    round: 1,
                    originalTeamID: teamIDs[1]
                ))],
                teamBReceived: [.player(ordinary)],
                kind: .ai
            )
        ]

        let news = season.userNews()
        let userStory = try XCTUnwrap(news.first { $0.id == "trade-1" })
        XCTAssertEqual(userStory.date, season.leagueCalendar.date(of: day))
        guard case .story(let userText) = userStory.kind else {
            return XCTFail("Expected a user trade story")
        }
        XCTAssertTrue(userText.contains("高评分球员"))

        let importantStory = try XCTUnwrap(news.first { $0.id == "trade-3" })
        XCTAssertEqual(importantStory.date, season.leagueCalendar.date(of: day))
        let summary = try XCTUnwrap(news.first { $0.id == "trade-summary-\(season.leagueCalendar.startYear)-\(day)" })
        guard case .story(let summaryText) = summary.kind else {
            return XCTFail("Expected a daily AI trade summary")
        }
        XCTAssertEqual(summaryText, "其他球队完成 1 笔交易")
    }

    func testTradeStateCodableRoundTripAndLegacyDefaults() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        let pick = TradePick(
            draftYear: season.leagueCalendar.startYear + 1,
            round: 1,
            originalTeamID: userID
        )
        season.pickOwners[pick.key] = partnerID
        season.tradePatience[partnerID] = 3
        season.recentlyTradedDay[season.roster(userID)[0].id] = season.day
        season.tradeHistory = [
            TradeRecord(
                id: 44,
                seasonStartYear: season.leagueCalendar.startYear,
                day: season.day,
                teamA: userID,
                teamB: partnerID,
                teamAReceived: [.pick(pick)],
                teamBReceived: [],
                kind: .user
            )
        ]
        let encoded = try JSONEncoder().encode(season)
        let roundTrip = try JSONDecoder().decode(Season.self, from: encoded)
        XCTAssertEqual(roundTrip.pickOwners, season.pickOwners)
        XCTAssertEqual(roundTrip.tradePatience, season.tradePatience)
        XCTAssertEqual(roundTrip.tradeHistory, season.tradeHistory)
        XCTAssertEqual(roundTrip.recentlyTradedDay, season.recentlyTradedDay)

        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        for key in [
            "pickOwners", "tradeOffers", "tradeHistory", "tradePatience",
            "tradePatienceRestoredDay", "recentlyTradedDay"
        ] {
            object.removeValue(forKey: key)
        }
        let oldSave = try JSONSerialization.data(withJSONObject: object)
        let migrated = try JSONDecoder().decode(Season.self, from: oldSave)
        XCTAssertTrue(migrated.pickOwners.isEmpty)
        XCTAssertTrue(migrated.tradeOffers.isEmpty)
        XCTAssertTrue(migrated.tradeHistory.isEmpty)
        XCTAssertTrue(migrated.tradePatience.isEmpty)
        XCTAssertEqual(migrated.tradePatienceRestoredDay, 0)
        XCTAssertTrue(migrated.recentlyTradedDay.isEmpty)
    }

    func testRolloverKeepsFuturePickOwnersAndHistoryButClearsActiveTradeState() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        let currentPick = TradePick(draftYear: season.leagueCalendar.startYear + 1, round: 1, originalTeamID: userID)
        let futurePick = TradePick(draftYear: season.leagueCalendar.startYear + 2, round: 1, originalTeamID: userID)
        season.pickOwners[currentPick.key] = partnerID
        season.pickOwners[futurePick.key] = partnerID
        season.tradeHistory = [
            TradeRecord(
                id: 7,
                seasonStartYear: season.leagueCalendar.startYear,
                day: 10,
                teamA: userID,
                teamB: partnerID,
                teamAReceived: [.pick(currentPick)],
                teamBReceived: [],
                kind: .user
            )
        ]
        season.tradeOffers = [
            IncomingTradeOffer(
                id: 7,
                teamID: partnerID,
                createdDay: 1,
                expiresDay: 6,
                userOutgoingIDs: [],
                userIncomingIDs: [],
                userOutgoingPicks: [currentPick],
                userIncomingPicks: [futurePick]
            )
        ]
        season.tradePatience[partnerID] = 2
        season.recentlyTradedDay[season.roster(userID)[0].id] = 10

        let next = try Season(rollingOver: season)
        XCTAssertNil(next.pickOwners[currentPick.key])
        XCTAssertEqual(next.pickOwners[futurePick.key], partnerID)
        XCTAssertEqual(next.tradeHistory, season.tradeHistory)
        XCTAssertTrue(next.tradeOffers.isEmpty)
        XCTAssertTrue(next.tradePatience.isEmpty)
        XCTAssertTrue(next.recentlyTradedDay.isEmpty)
    }

    func testSeekOffersAreDeterministicAndMeetPerformanceBudget() throws {
        let season = try makeSeason()
        let player = try XCTUnwrap(season.roster(season.userTeamID).max { $0.rating < $1.rating })
        let startedAt = Date()
        let offers = try season.seekOffers(outgoingIDs: [player.id], outgoingPicks: [])
        let elapsed = Date().timeIntervalSince(startedAt)
        let repeated = try season.seekOffers(outgoingIDs: [player.id], outgoingPicks: [])
        XCTAssertLessThan(elapsed, 3)
        XCTAssertEqual(offers.map(\.id), repeated.map(\.id))
        XCTAssertLessThanOrEqual(offers.count, 10)
        XCTAssertTrue(offers.allSatisfy(\.rulesCheck.isValid))
        XCTAssertEqual(offers.map(\.userGain), offers.map(\.userGain).sorted(by: >))
        for proposal in offers {
            let evaluation = try season.evaluate(TradeOffer(
                partnerID: proposal.partnerID,
                outgoingIDs: proposal.outgoingIDs,
                incomingIDs: proposal.incomingIDs,
                outgoingPicks: proposal.outgoingPicks,
                incomingPicks: proposal.incomingPicks
            ))
            XCTAssertEqual(evaluation.verdict, .accept)
            XCTAssertNil(evaluation.failure)
            XCTAssertEqual(evaluation.userReceivedValue - evaluation.userGivenValue, proposal.userGain, accuracy: 0.001)
            XCTAssertEqual(evaluation.partnerReceiveValue / evaluation.partnerRequiredValue, proposal.partnerQ, accuracy: 0.001)
        }
    }

    func testAskPartnerReturnsDistinctAcceptedPackages() throws {
        var season = try makeSeason()
        let userID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        for index in season.players.indices where
            season.players[index].teamID == userID || season.players[index].teamID == partnerID {
            season.players[index].salary = 0
            season.players[index].rating = 60
            season.players[index].age = 25
            season.players[index].potential = 6
            season.players[index].contractYears = 3
        }
        for index in season.coaches.indices where
            season.coaches[index].teamID == userID || season.coaches[index].teamID == partnerID {
            season.coaches[index].salary = 0
        }
        season.salaryPenalties[userID] = 0
        season.salaryPenalties[partnerID] = 0
        let userAsset = try XCTUnwrap(season.roster(userID).first)
        let userIndex = try XCTUnwrap(season.players.firstIndex { $0.id == userAsset.id })
        season.players[userIndex].rating = 90
        let partnerAsset = try XCTUnwrap(season.roster(partnerID).first)
        let proposals = try season.askPartner(
            partnerID: partnerID,
            outgoingIDs: [userAsset.id],
            outgoingPicks: [],
            incomingIDs: [partnerAsset.id],
            incomingPicks: []
        )

        XCTAssertFalse(proposals.isEmpty)
        XCTAssertLessThanOrEqual(proposals.count, 3)
        XCTAssertTrue(proposals.allSatisfy { $0.outgoingIDs.contains(userAsset.id) })
        let packageKeys = proposals.map {
            "\($0.outgoingIDs.sorted())|\($0.outgoingPicks.map(\.key).sorted())|\($0.incomingIDs.sorted())|\($0.incomingPicks.map(\.key).sorted())"
        }
        XCTAssertEqual(Set(packageKeys).count, proposals.count)
        for proposal in proposals {
            let evaluation = try season.evaluate(TradeOffer(
                partnerID: proposal.partnerID,
                outgoingIDs: proposal.outgoingIDs,
                incomingIDs: proposal.incomingIDs,
                outgoingPicks: proposal.outgoingPicks,
                incomingPicks: proposal.incomingPicks
            ))
            XCTAssertEqual(evaluation.verdict, .accept)
            XCTAssertNil(evaluation.failure)
        }
    }

    func testCandidatePoolUsesNeutralRankingAndSalaryFillersForUserValuation() throws {
        var season = try makeSeason()
        season = try settingDay(season, day: season.leagueCalendar.openingDay)
        let userID = season.userTeamID
        let partnerID = try XCTUnwrap(season.teams.first { $0.id != userID }?.id)
        let partnerIndices = season.players.indices.filter { season.players[$0].teamID == partnerID }

        for index in season.players.indices where season.players[index].teamID == userID {
            season.players[index].rating = 40
        }
        for (offset, index) in partnerIndices.enumerated() {
            season.players[index].rating = offset < 8 ? 89 : (offset < 12 ? 87 : 70)
            season.players[index].age = offset < 8 ? 30 : (offset < 12 ? 23 : 26)
            season.players[index].potential = 6
            season.players[index].contractYears = 3
            season.players[index].salary = offset < 12 ? 10_000_000 : 20_000_000 + offset * 100_000
        }

        let strategy = TradeValuation.strategy(for: userID, in: season)
        XCTAssertEqual(strategy, .rebuilding)
        let tradablePlayers = season.roster(partnerID)
        let primary = Array(tradablePlayers.sorted {
            let left = season.neutralValue(of: $0)
            let right = season.neutralValue(of: $1)
            if left != right { return left > right }
            return $0.id < $1.id
        }.prefix(8))
        let primaryIDs = Set(primary.map(\.id))
        let fillers = tradablePlayers
            .filter { !primaryIDs.contains($0.id) }
            .sorted {
                if $0.salary != $1.salary { return $0.salary > $1.salary }
                return $0.id < $1.id
            }
            .prefix(2)
            .map(\.id)
        let expected = primary.map(\.id) + fillers

        let stanceRanked = tradablePlayers.sorted {
            let left = season.neutralValue(of: $0)
                * TradeValuation.strategyFactor(for: $0, strategy: strategy)
            let right = season.neutralValue(of: $1)
                * TradeValuation.strategyFactor(for: $1, strategy: strategy)
            if left != right { return left > right }
            return $0.id < $1.id
        }
        let stancePrimary = Array(stanceRanked.prefix(8))
        let stancePrimaryIDs = Set(stancePrimary.map(\.id))
        let stanceFillers = tradablePlayers
            .filter { !stancePrimaryIDs.contains($0.id) }
            .sorted {
                if $0.salary != $1.salary { return $0.salary > $1.salary }
                return $0.id < $1.id
            }
            .prefix(2)
            .map(\.id)
        let stanceExpected = stancePrimary.map(\.id) + stanceFillers

        XCTAssertNotEqual(expected, stanceExpected)
        XCTAssertEqual(season.tradeCandidatePlayerIDs(from: partnerID, valuedFor: userID), expected)
    }

    func testM4DeterministicMetrics() throws {
        guard ProcessInfo.processInfo.environment["RUN_M4_SIM"] == "1" else {
            throw XCTSkip("Set RUN_M4_SIM=1 to run the M4 full-window metrics.")
        }
        var season = try makeSeason(seed: 2027)
        XCTAssertEqual(season.team(1)?.code, "BOS")
        let samplePlayer = try XCTUnwrap(season.roster(season.userTeamID).max { $0.rating < $1.rating })
        let seekStarted = Date()
        let sampleOffers = try season.seekOffers(outgoingIDs: [samplePlayer.id], outgoingPicks: [])
        let seekSeconds = Date().timeIntervalSince(seekStarted)
        let firstSixtyDaysEnd = season.leagueCalendar.openingDay + 59
        let regularWindowLastDay = season.leagueCalendar.tradeDeadlineDay
        let offseasonWindowFirstDay = season.leagueCalendar.tradeDeadlineDay + 1
        let regularWindow = season.leagueCalendar.openingDay...regularWindowLastDay
        var userOffersCreated = 0
        var userOffersInFirstSixtyDays = 0
        var fullSeasonRosterMinimum = season.teams.map { season.roster($0.id).count }.min() ?? 0
        var fullSeasonRosterMaximum = season.teams.map { season.roster($0.id).count }.max() ?? 0
        var regularRosterMinimum = Int.max
        var regularRosterMaximum = 0
        var regularRosterBoundsValid = true
        var tradeRosterBoundsValid = true
        var championDay: Int?

        while season.day <= season.leagueCalendar.freeAgencyLastDay {
            if season.awaitingUserDraftPick {
                XCTAssertTrue(season.autoResolveUserDraftPick())
                continue
            }
            let simulatedDay = season.day
            let auditsBeforeDay = season.tradeRosterAudits.count
            if regularWindow.contains(simulatedDay) {
                let counts = season.teams.map { season.roster($0.id).count }
                regularRosterMinimum = min(regularRosterMinimum, counts.min() ?? regularRosterMinimum)
                regularRosterMaximum = max(regularRosterMaximum, counts.max() ?? regularRosterMaximum)
                regularRosterBoundsValid = regularRosterBoundsValid
                    && counts.allSatisfy { (13...18).contains($0) }
            }
            let report = try season.simulateNextDay()
            userOffersCreated += report.newTradeOffers.count
            if simulatedDay <= firstSixtyDaysEnd {
                userOffersInFirstSixtyDays += report.newTradeOffers.count
            }
            XCTAssertLessThanOrEqual(season.tradeOffers.count, 3)
            if championDay == nil, season.postseason?.championID != nil {
                championDay = simulatedDay
            }
            let counts = season.teams.map { season.roster($0.id).count }
            fullSeasonRosterMinimum = min(fullSeasonRosterMinimum, counts.min() ?? fullSeasonRosterMinimum)
            fullSeasonRosterMaximum = max(fullSeasonRosterMaximum, counts.max() ?? fullSeasonRosterMaximum)
            if regularWindow.contains(simulatedDay) {
                regularRosterMinimum = min(regularRosterMinimum, counts.min() ?? regularRosterMinimum)
                regularRosterMaximum = max(regularRosterMaximum, counts.max() ?? regularRosterMaximum)
                regularRosterBoundsValid = regularRosterBoundsValid
                    && counts.allSatisfy { (13...18).contains($0) }
            }
            for audit in season.tradeRosterAudits.dropFirst(auditsBeforeDay) {
                tradeRosterBoundsValid = tradeRosterBoundsValid
                    && rosterAfterTradeIsAllowed(before: audit.teamABefore, after: audit.teamAAfter)
                    && rosterAfterTradeIsAllowed(before: audit.teamBBefore, after: audit.teamBAfter)
            }
        }
        let aiTrades = season.tradeHistory.filter { $0.kind == .ai }
        for trade in aiTrades {
            XCTAssertTrue(
                (trade.teamAReceived + trade.teamBReceived).contains {
                    if case .player = $0 { return true }
                    return false
                },
                "AI-AI trade \(trade.id) must include at least one player."
            )
        }
        let regularTrades = aiTrades.filter { regularWindow.contains($0.day) }.count
        let offseasonTrades = aiTrades.filter {
            $0.day >= offseasonWindowFirstDay && $0.day <= season.leagueCalendar.freeAgencyLastDay
        }.count
        XCTAssertGreaterThan(userOffersInFirstSixtyDays, 0)
        XCTAssertTrue((15...30).contains(aiTrades.count), "Expected 15–30 AI trades, got \(aiTrades.count)")
        XCTAssertTrue(regularRosterBoundsValid, "Regular-season rosters must remain within 13–18.")
        XCTAssertTrue(tradeRosterBoundsValid, "Every executed trade must keep or move both rosters toward 13–18.")
        XCTAssertTrue(season.tradeRosterAudits.allSatisfy { $0.kind == .ai })
        if let championDay {
            XCTAssertFalse(aiTrades.contains {
                $0.day > regularWindowLastDay && $0.day < championDay
            })
        }
        let samples = aiTrades.prefix(5).map { record in
            let firstTeam = season.team(record.teamA)?.code ?? "?"
            let secondTeam = season.team(record.teamB)?.code ?? "?"
            return "\(firstTeam)-\(secondTeam) A<-{\(describe(record.teamAReceived))} B<-{\(describe(record.teamBReceived))}"
        }.joined(separator: "; ")
        print(
            "M4 regularAI=\(regularTrades) offseasonAI=\(offseasonTrades) "
                + "p=\(TradeRules.aiAIDailyProbability) userOffers=\(userOffersCreated) "
                + "expired=\(season.expiredTradeOfferCount) samples=[\(samples)] "
                + "seekSeconds=\(String(format: "%.3f", seekSeconds)) seekCards=\(sampleOffers.count) "
                + "regularRosterMin/Max=\(regularRosterMinimum)/\(regularRosterMaximum) "
                + "regularRosterBounds=\(regularRosterBoundsValid) tradeAuditCount=\(season.tradeRosterAudits.count) "
                + "tradeRosterBounds=\(tradeRosterBoundsValid) "
                + "fullSeasonRosterMin/Max=\(fullSeasonRosterMinimum)/\(fullSeasonRosterMaximum) "
                + "attemptFailures=[noGapCandidate:\(season.aiTradeAttemptFailures.noGapCandidate),"
                + "noPackageFound:\(season.aiTradeAttemptFailures.noPackageFound),"
                + "rules:\(season.aiTradeAttemptFailures.rules)]"
        )
    }

    private func rosterAfterTradeIsAllowed(before: Int, after: Int) -> Bool {
        if (13...18).contains(after) { return true }
        if before < 13 { return after >= before }
        if before > 18 { return after <= before }
        return false
    }

    private func makeSeason(seed: UInt64 = 2027) throws -> Season {
        try Season(roster: .bundled(), userTeamID: 1, seed: seed)
    }

    private func settingDay(_ season: Season, day: Int) throws -> Season {
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(season)) as? [String: Any]
        )
        object["day"] = day
        return try JSONDecoder().decode(Season.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private func postseasonWithChampion(in season: Season) throws -> Postseason {
        let postseason = Postseason(
            leagueCalendar: season.leagueCalendar,
            eastStandings: season.teams.filter { $0.conference == .east }.map {
                season.records[$0.id] ?? TeamRecord(teamID: $0.id)
            },
            westStandings: season.teams.filter { $0.conference == .west }.map {
                season.records[$0.id] ?? TeamRecord(teamID: $0.id)
            }
        )
        let encoded = try JSONEncoder().encode(postseason)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object["championID"] = season.userTeamID
        return try JSONDecoder().decode(Postseason.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private func describe(_ assets: [TradeAssetSnapshot]) -> String {
        assets.map { asset in
            switch asset {
            case .player(let player): return "\(player.name)(\(player.rating))"
            case .pick(let pick): return "\(pick.draftYear)R\(pick.round):\(pick.originalTeamID)"
            }
        }.joined(separator: ",")
    }
}
