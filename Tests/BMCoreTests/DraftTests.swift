import Foundation
import XCTest
@testable import BMCore

final class DraftTests: XCTestCase {
    func testLotteryOnlyPermutesTheFirstThreeGroupsAndIsSeeded() {
        let standings = Array(1...30)
        let first = DraftRules.lotteryOrder(standingsWorstToBest: standings, seed: 42)
        let second = DraftRules.lotteryOrder(standingsWorstToBest: standings, seed: 42)

        XCTAssertEqual(first, second)
        for start in stride(from: 0, to: 9, by: 3) {
            XCTAssertEqual(Set(first[start..<(start + 3)]), Set(standings[start..<(start + 3)]))
        }
        XCTAssertEqual(Array(first.dropFirst(9)), Array(standings.dropFirst(9)))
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
            (25...95).contains($0.physique)
                && (25...95).contains($0.block)
                && (25...95).contains($0.steal)
                && (25...95).contains($0.rebounding)
                && (25...95).contains($0.passing)
                && (25...95).contains($0.interior)
                && (25...95).contains($0.perimeter)
                && (25...95).contains($0.midRange)
                && (25...85).contains($0.insideTendency)
                && (25...85).contains($0.outsideTendency)
                && (25...85).contains($0.midRangeTendency)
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
}
