import XCTest
@testable import BMCore

final class EraScenarioTests: XCTestCase {
    func testAllTwentyScenariosLoadCleanlyWithThirtyValidTeams() throws {
        XCTAssertEqual(EraScenarioCatalog.all.count, 20)
        XCTAssertEqual(EraScenarioCatalog.all.filter { $0.category == .modern }.count, 12)
        XCTAssertEqual(EraScenarioCatalog.all.filter { $0.category == .retro }.count, 7)
        XCTAssertEqual(EraScenarioCatalog.all.filter { $0.category == .alltime }.count, 1)

        for scenario in EraScenarioCatalog.all {
            let roster = try EraScenarioCatalog.roster(for: scenario.id)
            XCTAssertEqual(roster.teams.count, 30, "Scenario \(scenario.id) should have 30 teams")
            let byTeam = Dictionary(grouping: roster.players.filter { $0.teamID > 0 }, by: \.teamID)
            for tid in 1...30 {
                XCTAssertGreaterThanOrEqual(
                    byTeam[tid]?.count ?? 0,
                    5,
                    "Scenario \(scenario.id) team \(tid) should have >= 5 players"
                )
            }
        }
    }

    func testHistorical1996CareerStartsIn1996WithJordanAndAuto1997Draft() throws {
        let roster = try EraScenarioCatalog.roster(for: "1996")
        let bullsID = roster.teams.first(where: { $0.code == "CHI" })?.id ?? 1
        let opts = NewLeagueOptions(
            userTeamID: bullsID,
            scenarioID: "1996",
            autoHistoricalDrafts: true,
            seed: 1996
        )
        let season = try Season(roster: roster, options: opts)
        XCTAssertEqual(season.leagueCalendar.startYear, 1996)
        XCTAssertEqual(season.scenarioID, "1996")
        XCTAssertTrue(season.autoHistoricalDrafts)

        let bullsNames = Set(season.roster(bullsID).map(\.name))
        XCTAssertTrue(bullsNames.contains("迈克尔-乔丹"))

        // 1996-97 season should automatically load 1997 NBA draft class (Tim Duncan, Tracy McGrady, etc.)
        let prospectIDs = Set(season.draftState?.prospectIDs ?? [])
        XCTAssertGreaterThanOrEqual(prospectIDs.count, 60)
        let prospectNames = Set(season.players.filter { prospectIDs.contains($0.id) }.map(\.name))
        XCTAssertTrue(prospectNames.contains("蒂姆-邓肯"))
    }

    func test1983CareerAutoLoads1984DiamondDraftClass() throws {
        let roster = try EraScenarioCatalog.roster(for: "1983")
        let opts = NewLeagueOptions(
            userTeamID: 1,
            scenarioID: "1983",
            autoHistoricalDrafts: true,
            seed: 1983
        )
        let season = try Season(roster: roster, options: opts)
        XCTAssertEqual(season.leagueCalendar.startYear, 1983)
        let prospectIDs = Set(season.draftState?.prospectIDs ?? [])
        let prospectNames = Set(season.players.filter { prospectIDs.contains($0.id) }.map(\.name))
        XCTAssertTrue(prospectNames.contains("迈克尔-乔丹"))
        XCTAssertTrue(prospectNames.contains("哈基姆-奥拉朱旺"))
    }
}
