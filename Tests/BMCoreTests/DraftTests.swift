import Foundation
import XCTest
@testable import BMCore

final class DraftTests: XCTestCase {
    func testLotteryOrdersBothRoundsAndUsesSeasonRecords() throws {
        let season = try Season(roster: .bundled(), seed: 42)
        let records = lotteryRecords()
        var random = GameRandom(state: 42)
        let result = try XCTUnwrap(LotteryRules.draw(
            teams: season.teams,
            records: records,
            playoffTeamIDs: Set(15...30),
            random: &random
        ))

        XCTAssertEqual(Set(result.firstRoundOrder), Set(1...30))
        XCTAssertEqual(result.firstRoundOrder.count, 30)
        XCTAssertEqual(Array(result.firstRoundOrder.dropFirst(14)), Array(15...30))
        XCTAssertEqual(Array(result.firstRoundOrder[4..<14]), Array(1...14).filter { !result.firstFour.contains($0) })
        XCTAssertEqual(result.secondRoundOrder, Array(1...30))
    }

    func testWorstLotterySeedWinsAboutFourteenPercentAcrossSeeds() throws {
        let season = try Season(roster: .bundled(), seed: 42)
        let records = lotteryRecords()
        var firstPickCount = 0
        for seed in 1...2_000 {
            var random = GameRandom(state: UInt64(seed))
            let result = try XCTUnwrap(LotteryRules.draw(
                teams: season.teams,
                records: records,
                playoffTeamIDs: Set(15...30),
                random: &random
            ))
            if result.lotteryPicks[0] == 1 { firstPickCount += 1 }
        }
        let frequency = Double(firstPickCount) / 2_000
        XCTAssertEqual(frequency, 0.14, accuracy: 0.02)
    }

    func testLotteryOddsUseEnumerationForUntiedSeeds() {
        let combinations = [140, 140, 140, 125, 105, 90, 75, 60, 45, 30, 20, 15, 10, 5]
        let odds = LotteryRules.odds(for: combinations)

        XCTAssertEqual(odds[0].firstPick, 14.0, accuracy: 0.001)
        XCTAssertEqual(odds[0].topFour, 52.1, accuracy: 0.05)
        XCTAssertEqual(odds[6].topFour, 32.0, accuracy: 0.05)
        XCTAssertEqual(odds[13].firstPick, 0.5, accuracy: 0.001)
        XCTAssertEqual(odds[13].topFour, 2.4, accuracy: 0.05)
    }

    func testTiedLotteryTopFourOddsCountAllFourDrawPositions() {
        let odds = LotteryRules.odds(for: [1, 1, 1, 1, 1])

        for value in odds {
            XCTAssertEqual(value.topFour, 80, accuracy: 0.000_001)
        }
    }

    func testTiedLotterySeedsPoolTicketsAndRandomizeRemainder() throws {
        let season = try Season(roster: .bundled(), seed: 42)
        var records = lotteryRecords()
        records[4]?.wins = 3
        records[4]?.losses = 79
        var random = GameRandom(state: 99)
        let result = try XCTUnwrap(LotteryRules.draw(
            teams: season.teams,
            records: records,
            playoffTeamIDs: Set(15...30),
            random: &random
        ))
        let tied = result.seeds.filter { $0.teamID == 3 || $0.teamID == 4 }

        XCTAssertEqual(tied.map(\.combinations).sorted(), [132, 133])
        XCTAssertEqual(tied.reduce(0) { $0 + $1.combinations }, 265)
    }

    func testLotteryResultRoundTripsAndOldSaveDefaultsToNil() throws {
        var season = try Season(roster: .bundled(), seed: 42)
        XCTAssertTrue(season.drawLottery())
        let encoded = try JSONEncoder().encode(season)
        let decoded = try JSONDecoder().decode(Season.self, from: encoded)
        XCTAssertEqual(decoded.lotteryResult, season.lotteryResult)

        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "lotteryResult")
        let oldSave = try JSONSerialization.data(withJSONObject: object)
        XCTAssertNil(try JSONDecoder().decode(Season.self, from: oldSave).lotteryResult)
    }

    func testSkippingPastLotteryDayDrawsAutomatically() throws {
        var season = try season(onDay: try Season(roster: .bundled(), seed: 42).leagueCalendar.lotteryDay)
        XCTAssertNil(season.lotteryResult)
        _ = try season.simulateNextDay()
        XCTAssertNotNil(season.lotteryResult)
    }

    func testUserSecondRoundPickCanSignReleaseAndAutoReleaseAtJulyFirst() throws {
        var signed = try seasonWithSecondRoundUserPick()
        let playerID = try XCTUnwrap(signed.pendingSecondRoundPlayers.first?.id)
        XCTAssertTrue(signed.signSecondRoundPick(playerID))
        let signedPlayer = try XCTUnwrap(signed.players.first { $0.id == playerID })
        XCTAssertEqual(signedPlayer.pendingContract?.salary, SalaryRules.scaled(SalaryRules.minSalary, index: signed.salaryIndex))
        XCTAssertEqual(signedPlayer.pendingContract?.years, 2)
        XCTAssertTrue(signed.pendingSecondRoundPlayers.isEmpty)

        var released = try seasonWithSecondRoundUserPick()
        let releasedID = try XCTUnwrap(released.pendingSecondRoundPlayers.first?.id)
        XCTAssertTrue(released.releaseSecondRoundPick(releasedID))
        XCTAssertEqual(released.players.first { $0.id == releasedID }?.teamID, 0)

        let template = try Season(roster: .bundled(), seed: 42)
        var atJune30 = try seasonWithSecondRoundUserPick(day: template.leagueCalendar.freeAgencyDay - 1)
        let gateReleasedID = try XCTUnwrap(atJune30.pendingSecondRoundPlayers.first?.id)
        _ = try atJune30.simulateNextDay()
        XCTAssertEqual(atJune30.day, template.leagueCalendar.freeAgencyDay)
        XCTAssertEqual(atJune30.players.first { $0.id == gateReleasedID }?.teamID, 0)

        var full = try seasonWithSecondRoundUserPick()
        let overflow = max(0, 19 - full.roster(full.userTeamID).count)
        for player in full.players.filter({ $0.teamID == 0 }).prefix(overflow) {
            let index = try XCTUnwrap(full.players.firstIndex { $0.id == player.id })
            full.players[index].teamID = full.userTeamID
        }
        let fullPickID = try XCTUnwrap(full.pendingSecondRoundPlayers.first?.id)
        XCTAssertFalse(full.signSecondRoundPick(fullPickID))
    }

    func testAIRoundTwoPicksSignOnlyBelowFifteenCommittedPlayers() throws {
        var season = try Season(roster: .bundled(), seed: 42)
        let prospects = season.draftProspects
        for index in season.players.indices where season.players[index].teamID == 2 {
            season.players[index].contractYears = 2
        }
        let committedTeamTwo = season.roster(2).count
        if committedTeamTwo < 15 {
            for player in prospects.filter({ $0.teamID == 0 }).prefix(15 - committedTeamTwo) {
                let index = try XCTUnwrap(season.players.firstIndex { $0.id == player.id })
                season.players[index].teamID = 2
                season.players[index].contractYears = 2
            }
        }
        for index in season.players.indices where season.players[index].teamID == 3 {
            season.players[index].contractYears = 0
            season.players[index].pendingContract = nil
        }

        let secondOrder = Array(2...30) + [1]
        var state = DraftState(prospectIDs: prospects.map(\.id), order: Array(1...30), secondRoundOrder: secondOrder)
        state.orderAnnounced = true
        state.completedRounds = [1]
        state.picks = state.picks.map { pick in
            var pick = pick
            if pick.round == 1 { pick.passed = true }
            return pick
        }
        season.draftState = state
        season = try self.season(onDay: season.leagueCalendar.draftRound2Day, from: season)
        XCTAssertTrue(season.continueDraftToUserPick())
        let firstAIRoundTwo = try XCTUnwrap(season.draftState?.picks.first { $0.round == 2 && $0.teamID == 2 }?.playerID)
        let secondAIRoundTwo = try XCTUnwrap(season.draftState?.picks.first { $0.round == 2 && $0.teamID == 3 }?.playerID)
        XCTAssertTrue(season.passDraftPick())
        XCTAssertEqual(season.players.first { $0.id == firstAIRoundTwo }?.teamID, 0)
        XCTAssertEqual(season.players.first { $0.id == secondAIRoundTwo }?.teamID, 3)
        XCTAssertEqual(season.players.first { $0.id == secondAIRoundTwo }?.pendingContract?.salary,
                       SalaryRules.scaled(SalaryRules.minSalary, index: season.salaryIndex))
        XCTAssertEqual(season.players.first { $0.id == secondAIRoundTwo }?.pendingContract?.years, 2)
    }

    func testRookieClassCountAndGenerationAreDeterministic() {
        let first = DraftRules.generateProspects(startingID: 10_000, startYear: 2027, seed: 42)
        let second = DraftRules.generateProspects(startingID: 10_000, startYear: 2027, seed: 42)

        XCTAssertEqual(first.count, 75)
        XCTAssertEqual(first.map(\.position), Position.allCases.flatMap { Array(repeating: $0, count: 15) })
        XCTAssertEqual(first.map { "\($0.name)|\($0.rating)|\($0.age)|\($0.potential)|\($0.passing)|\($0.interior)" },
                       second.map { "\($0.name)|\($0.rating)|\($0.age)|\($0.potential)|\($0.passing)|\($0.interior)" })
        XCTAssertTrue(first.allSatisfy { (18...26).contains($0.age) && (1...10).contains($0.potential) })
        XCTAssertTrue(first.allSatisfy {
            (56...81).contains($0.rating) && ($0.potential >= 9 || $0.rating <= 78)
        })
        XCTAssertTrue(first.allSatisfy {
            (25...99).contains($0.physique)
                && (25...99).contains($0.block)
                && (25...99).contains($0.steal)
                && (25...99).contains($0.rebounding)
                && (25...99).contains($0.passing)
                && (25...99).contains($0.interior)
                && (25...99).contains($0.perimeter)
                && (25...99).contains($0.midRange)
                && (25...99).contains($0.insideTendency)
                && (25...99).contains($0.outsideTendency)
                && (25...99).contains($0.midRangeTendency)
        })
        XCTAssertTrue(first.allSatisfy { player in
            let body: ClosedRange<Int>
            switch player.position {
            case .pointGuard: body = 185...196
            case .shootingGuard: body = 190...198
            case .smallForward: body = 198...206
            case .powerForward: body = 203...211
            case .center: body = 208...221
            }
            return body.contains(player.height)
        })
    }

    func testFirstDraftIncludesRealRookiesAndLaterClassesDoNot() {
        let first = DraftRules.generateProspects(startingID: 1_192, startYear: 2026, seed: 42)
        let later = DraftRules.generateProspects(startingID: 4_000, startYear: 2027, seed: 42)
        let realIDs = Set(3_356...3_362)
        let realNames: Set<String> = [
            "赵维伦", "淡厚然", "王俊杰", "张博源", "卡梅伦·布泽尔", "达林·彼得森", "AJ·迪班察"
        ]
        let realNationalities = [
            3_356: "中国", 3_357: "中国", 3_358: "中国", 3_359: "中国",
            3_360: "美国", 3_361: "美国", 3_362: "美国"
        ]
        let realProspects = first.filter { realIDs.contains($0.id) }

        XCTAssertEqual(first.count, 75)
        XCTAssertEqual(realProspects.count, 7)
        XCTAssertEqual(Set(realProspects.map(\.name)), realNames)
        XCTAssertTrue(realProspects.allSatisfy { realNationalities[$0.id] == $0.nationality })
        XCTAssertEqual(realProspects.first(where: { $0.id == 3_356 })?.age, 21)
        XCTAssertEqual(realProspects.first(where: { $0.id == 3_356 })?.passing, 82)
        XCTAssertEqual(realProspects.first(where: { $0.id == 3_356 })?.rating, 72)
        XCTAssertTrue(realProspects.allSatisfy { $0.yearsLeague == 0 })
        XCTAssertTrue(Position.allCases.allSatisfy { position in
            first.filter { $0.position == position }.count == 15
        })
        XCTAssertEqual(later.count, 75)
        XCTAssertTrue(later.allSatisfy { !realIDs.contains($0.id) && !realNames.contains($0.name) })
    }

    func testProspectNamesAndNationalitiesUseChineseLocaleData() {
        let prospects = DraftRules.generateProspects(startingID: 10_000, startYear: 2027, seed: 42)
        let nationalities: Set<String> = [
            "中国", "日本", "韩国", "美国", "加拿大", "法国", "澳大利亚", "德国", "塞尔维亚",
            "尼日利亚", "希腊", "西班牙", "意大利", "巴西", "阿根廷", "斯洛文尼亚", "立陶宛",
            "土耳其", "波黑", "波兰", "克罗地亚", "拉脱维亚", "捷克", "以色列"
        ]
        let asciiLetters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")

        XCTAssertTrue(prospects.allSatisfy { player in
            let parts = player.name.split(separator: "·", omittingEmptySubsequences: false)
            return parts.count == 2
                && parts.allSatisfy { !$0.isEmpty && !$0.contains(where: \.isWhitespace) }
                && player.name.rangeOfCharacter(from: asciiLetters) == nil
                && nationalities.contains(player.nationality)
        })
    }

    func testRookieScaleAndContractYears() {
        XCTAssertEqual(DraftRules.salary(round: 1, position: 1, salaryIndex: 1.25), 15_000_000)
        XCTAssertEqual(DraftRules.salary(round: 1, position: 21, salaryIndex: 1.25), 5_938_000)
        XCTAssertEqual(DraftRules.salary(round: 2, position: 1, salaryIndex: 1.25), 0)
        XCTAssertEqual(DraftRules.salary(round: 2, position: 30, salaryIndex: 1.25), 0)
        XCTAssertEqual(DraftRules.contractYears(round: 1), 4)
        XCTAssertEqual(DraftRules.contractYears(round: 2), 0)
    }

    func testBothRoundsUseTheSameTeamOrder() {
        let order = Array(1...30)
        let state = DraftState(prospectIDs: [], order: order)

        XCTAssertEqual(state.picks.filter { $0.round == 1 }.map(\.teamID), order)
        XCTAssertEqual(state.picks.filter { $0.round == 2 }.map(\.teamID), order)
    }

    func testBestAvailableIsDeterministic() throws {
        let season = try Season(roster: .bundled(), seed: 2027)
        let prospects = season.draftProspects
        var firstRandom = GameRandom(state: 99)
        var secondRandom = GameRandom(state: 99)

        let first = DraftRules.bestAvailable(prospects, roster: season.roster(1), random: &firstRandom)
        let second = DraftRules.bestAvailable(prospects, roster: season.roster(1), random: &secondRandom)

        XCTAssertEqual(first?.id, second?.id)
        XCTAssertEqual(firstRandom.state, secondRandom.state)
    }

    func testPassAndDraftSaveRoundTrip() throws {
        var season = try seasonAtFirstUserPick()
        XCTAssertTrue(season.requiresDraftAdvanceGate(whenAdvancingTo: season.day + 1))
        XCTAssertTrue(season.requiresDraftAdvanceGate(
            whenAdvancingTo: season.day,
            completingRound: true
        ))
        XCTAssertFalse(season.requiresDraftAdvanceGate(whenAdvancingTo: season.day))
        let pick = try XCTUnwrap(season.currentDraftPick)
        XCTAssertEqual(pick.teamID, season.userTeamID)
        XCTAssertTrue(season.passDraftPick())
        XCTAssertTrue(try XCTUnwrap(season.draftState?.picks.first { $0.id == pick.id }).passed)
        XCTAssertNil(season.draftState?.picks.first { $0.id == pick.id }?.playerID)

        let data = try JSONEncoder().encode(season)
        let decoded = try JSONDecoder().decode(Season.self, from: data)
        XCTAssertEqual(decoded.draftState, season.draftState)
        XCTAssertEqual(decoded.draftNews, season.draftNews)
    }

    func testSelectingRookieAddsRosterEntryAndPendingContract() throws {
        var season = try seasonAtFirstUserPick()
        let pick = try XCTUnwrap(season.currentDraftPick)
        let prospect = try XCTUnwrap(season.draftProspects.first { $0.teamID == 0 })
        XCTAssertTrue(season.selectDraftProspect(prospect.id))

        let drafted = try XCTUnwrap(season.players.first { $0.id == prospect.id })
        XCTAssertEqual(drafted.teamID, season.userTeamID)
        XCTAssertEqual(drafted.yearsLeague, 0)
        XCTAssertEqual(drafted.pendingContract?.salary, DraftRules.salary(
            round: pick.round, position: pick.position, salaryIndex: season.salaryIndex
        ))
        XCTAssertTrue(season.roster(season.userTeamID).contains { $0.id == prospect.id })
        XCTAssertTrue(season.rotation(season.userTeamID).count >= 5)
        XCTAssertTrue(season.validRotation(season.rotation(season.userTeamID), for: season.userTeamID))
    }

    func testOldDraftStateFieldsDecodeWithDefaults() throws {
        let data = Data(#"{"prospectIDs":[1],"order":[2],"orderAnnounced":true,"finished":false}"#.utf8)
        let state = try JSONDecoder().decode(DraftState.self, from: data)

        XCTAssertEqual(state.completedRounds, [])
        XCTAssertEqual(state.picks.count, 2)
        XCTAssertTrue(state.orderAnnounced)
    }

    func testOldSeasonWithoutDraftFieldsDecodes() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        let encoded = try JSONEncoder().encode(season)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        let prospectIDs = Set(season.draftState?.prospectIDs ?? [])
        let players = try XCTUnwrap(object["players"] as? [[String: Any]])
        object["players"] = players.filter { player in
            guard let id = player["id"] as? Int else { return true }
            return !prospectIDs.contains(id)
        }
        object.removeValue(forKey: "draftState")
        object.removeValue(forKey: "draftNews")
        let oldSave = try JSONSerialization.data(withJSONObject: object)

        season = try JSONDecoder().decode(Season.self, from: oldSave)
        XCTAssertEqual(season.draftProspects.count, 75)
        XCTAssertEqual(season.draftState?.prospectIDs.count, 75)
        XCTAssertTrue(season.draftNews.isEmpty)

        object["day"] = season.leagueCalendar.draftRound1Day + 1
        let oldSavePastDraft = try JSONSerialization.data(withJSONObject: object)
        let skippedSeason = try JSONDecoder().decode(Season.self, from: oldSavePastDraft)
        XCTAssertNil(skippedSeason.draftState)
        XCTAssertTrue(skippedSeason.draftProspects.isEmpty)
    }

    private func seasonAtFirstUserPick() throws -> Season {
        var season = try Season(roster: .bundled(), seed: 2027)
        var state = DraftState(
            prospectIDs: season.draftProspects.map(\.id),
            order: [season.userTeamID] + season.teams.map(\.id).filter { $0 != season.userTeamID }
        )
        state.orderAnnounced = true
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(season)) as? [String: Any])
        object["day"] = season.leagueCalendar.draftRound1Day
        object["draftState"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(state))
        let data = try JSONSerialization.data(withJSONObject: object)
        season = try JSONDecoder().decode(Season.self, from: data)
        return season
    }

    private func season(onDay day: Int) throws -> Season {
        let season = try Season(roster: .bundled(), seed: 42)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(season)) as? [String: Any])
        object["day"] = day
        return try JSONDecoder().decode(Season.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private func season(onDay day: Int, from source: Season) throws -> Season {
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(source)) as? [String: Any])
        object["day"] = day
        return try JSONDecoder().decode(Season.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private func seasonWithSecondRoundUserPick(day: Int? = nil) throws -> Season {
        var season = try Season(roster: .bundled(), seed: 42)
        let prospect = try XCTUnwrap(season.draftProspects.first)
        var state = DraftState(prospectIDs: season.draftProspects.map(\.id), order: Array(1...30))
        state.orderAnnounced = true
        state.picks = state.picks.map { pick in
            var pick = pick
            if pick.round == 1 { pick.passed = true }
            if pick.round == 2 && pick.teamID == season.userTeamID {
                pick.playerID = prospect.id
            }
            return pick
        }
        season.draftState = state
        let index = try XCTUnwrap(season.players.firstIndex { $0.id == prospect.id })
        season.players[index].teamID = season.userTeamID
        if let day { season = try self.season(onDay: day, from: season) }
        return season
    }

    private func lotteryRecords() -> [Int: TeamRecord] {
        Dictionary(uniqueKeysWithValues: (1...30).map { id in
            var record = TeamRecord(teamID: id)
            record.wins = id
            record.losses = 82 - id
            return (id, record)
        })
    }
}
