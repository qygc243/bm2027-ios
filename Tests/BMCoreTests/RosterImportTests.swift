import XCTest
import BMCore

final class RosterImportTests: XCTestCase {
    func testCompleteRosterAndCoaches() throws {
        let season = try Season(roster: .bundled())

        XCTAssertEqual(season.players.count, 1266)
        XCTAssertEqual(season.players.filter { (1...30).contains($0.teamID) }.count, 512)
        XCTAssertEqual(season.freeAgents.count, 679)
        XCTAssertEqual(season.draftProspects.count, 75)
        XCTAssertTrue(Set(season.freeAgents.map(\.id)).isDisjoint(with: season.draftProspects.map(\.id)))
        XCTAssertEqual(season.coaches.count, 69)
        XCTAssertEqual(season.coaches.filter { (1...30).contains($0.teamID) }.count, 30)
        for team in season.teams {
            XCTAssertEqual(season.coaches.filter { $0.teamID == team.id }.count, 1)
        }
        XCTAssertEqual(season.coach(of: 1)?.englishName, "Joe Mazzulla")
    }

    func testDivisionsMatchConferences() throws {
        let teams = try Roster.bundled().teams

        for division in 1...6 {
            let members = teams.filter { $0.division == division }
            XCTAssertEqual(members.count, 5)
            let expectedConference: Conference = division <= 3 ? .east : .west
            XCTAssertTrue(members.allSatisfy { $0.conference == expectedConference })
        }
    }

    func testPlayerFieldsAndFreeAgentData() throws {
        let season = try Season(roster: .bundled())
        let jaylen = try XCTUnwrap(season.players.first { $0.englishName == "Jaylen Brown" })

        XCTAssertEqual(jaylen.potential, 9)
        XCTAssertEqual(jaylen.midRange, 94)
        XCTAssertEqual(jaylen.physique, 93)
        XCTAssertEqual(jaylen.block, 68)
        XCTAssertEqual(jaylen.steal, 79)
        XCTAssertEqual(jaylen.insideTendency, 95)
        XCTAssertEqual(jaylen.midRangeTendency, 91)
        XCTAssertEqual(jaylen.offense, 94)
        XCTAssertEqual(jaylen.defense, 83)
        XCTAssertEqual(jaylen.height, 198)
        XCTAssertEqual(jaylen.weight, 101)
        XCTAssertEqual(jaylen.nationality, "美国")
        XCTAssertEqual(jaylen.draft, 201603)
        XCTAssertEqual(jaylen.yearsLeague, 9)
        XCTAssertEqual(jaylen.honors.allStars, 4)
        XCTAssertEqual(jaylen.honors.fmvps, 1)
        XCTAssertEqual(jaylen.honors.rings, 1)
        XCTAssertEqual(season.players.filter { $0.injuryState > 0 }.count, 35)

        let mikeConley = try XCTUnwrap(season.freeAgents.first { $0.englishName == "Mike Conley" })
        XCTAssertEqual(mikeConley.teamID, 0)
        XCTAssertEqual(mikeConley.salary, 0)
    }

    func testSeasonCodablePreservesCoachesAndFreeAgents() throws {
        let season = try Season(roster: .bundled())
        let data = try JSONEncoder().encode(season)
        let decoded = try JSONDecoder().decode(Season.self, from: data)

        XCTAssertEqual(decoded.coaches.count, 69)
        XCTAssertEqual(decoded.coach(of: 1)?.englishName, "Joe Mazzulla")
        XCTAssertEqual(decoded.freeAgents.count, 679)
        XCTAssertEqual(decoded.draftProspects.map(\.id), season.draftProspects.map(\.id))
        XCTAssertEqual(decoded.freeAgents.map(\.id), season.freeAgents.map(\.id))
    }
}
