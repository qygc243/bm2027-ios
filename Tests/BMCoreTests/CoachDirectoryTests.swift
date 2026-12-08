import XCTest
@testable import BMCore

final class CoachDirectoryTests: XCTestCase {
    func testLetterGradeMappingsMatchOriginalSpec() {
        XCTAssertEqual(CoachSkillGrade.label(for: 3), "S+")
        XCTAssertEqual(CoachSkillGrade.label(for: 2), "S")
        XCTAssertEqual(CoachSkillGrade.label(for: 1), "A")
        XCTAssertEqual(CoachSkillGrade.label(for: 0), "B")
        XCTAssertEqual(CoachSkillGrade.label(for: -1), "C")
        XCTAssertEqual(CoachSkillGrade.label(for: -2), "D")
        XCTAssertEqual(CoachSkillGrade.label(for: -3), "E")

        XCTAssertEqual(PotentialGrade.label(for: 11), "S+")
        XCTAssertEqual(PotentialGrade.label(for: 10), "S")
        XCTAssertEqual(PotentialGrade.label(for: 9), "A")
        XCTAssertEqual(PotentialGrade.label(for: 8), "A")
        XCTAssertEqual(PotentialGrade.label(for: 7), "B")
        XCTAssertEqual(PotentialGrade.label(for: 6), "C")
        XCTAssertEqual(PotentialGrade.label(for: 5), "D")
        XCTAssertEqual(PotentialGrade.label(for: 4), "E")

        XCTAssertEqual(LoyaltyGrade.label(for: 6), "S+")
        XCTAssertEqual(LoyaltyGrade.label(for: 5), "S")
        XCTAssertEqual(LoyaltyGrade.label(for: 4), "A")
        XCTAssertEqual(LoyaltyGrade.label(for: 3), "B")
        XCTAssertEqual(LoyaltyGrade.label(for: 2), "C")
        XCTAssertEqual(LoyaltyGrade.label(for: 1), "D")
        XCTAssertEqual(LoyaltyGrade.label(for: 0), "E")
    }

    func testCoachDirectoryFiltersSortsAndHonors() throws {
        let roster = try Roster.bundled()
        var season = try Season(roster: roster, userTeamID: 1, seed: 42)
        for _ in 0..<6 {
            _ = try season.simulateNextDay()
        }

        let summary = season.coachDirectorySummary()
        XCTAssertEqual(summary.activeCount, 30)
        XCTAssertGreaterThan(summary.freeAgentCount, 0)
        XCTAssertEqual(summary.totalCount, summary.activeCount + summary.freeAgentCount)

        let all = season.coachDirectory()
        XCTAssertEqual(all.count, summary.totalCount)
        for i in 1..<all.count {
            XCTAssertGreaterThanOrEqual(all[i - 1].coach.techLevel, all[i].coach.techLevel)
        }

        let activeOnly = season.coachDirectory(filter: CoachDirectoryFilter(scope: .active))
        XCTAssertEqual(activeOnly.count, 30)
        XCTAssertTrue(activeOnly.allSatisfy { !$0.isFreeAgent })

        let freeOnly = season.coachDirectory(filter: CoachDirectoryFilter(scope: .freeAgent))
        XCTAssertEqual(freeOnly.count, summary.freeAgentCount)
        XCTAssertTrue(freeOnly.allSatisfy(\.isFreeAgent))

        let sOrAbove = season.coachDirectory(filter: CoachDirectoryFilter(minSkill: .sOrAbove))
        XCTAssertTrue(sOrAbove.allSatisfy { $0.coach.techLevel >= 2 })

        let threeBias = season.coachDirectory(filter: CoachDirectoryFilter(style: .threePoint))
        XCTAssertTrue(threeBias.allSatisfy { CoachStyleBias.threePoint.matches($0.coach) })

        let byAgeAsc = season.coachDirectory(sort: .age, ascending: true)
        for i in 1..<byAgeAsc.count {
            XCTAssertLessThanOrEqual(byAgeAsc[i - 1].coach.age, byAgeAsc[i].coach.age)
        }

        if let sample = activeOnly.first {
            let searched = season.coachDirectory(filter: CoachDirectoryFilter(query: sample.coach.name))
            XCTAssertTrue(searched.contains(where: { $0.id == sample.id }))

            let fakeAward = SeasonAwardCoach(
                coachID: sample.coach.id,
                name: sample.coach.name,
                teamID: sample.coach.teamID,
                teamName: sample.teamName,
                wins: 60,
                expectedWins: 48,
                score: 12
            )
            let fakeAwards = SeasonAwards(
                mvp: nil,
                defense: nil,
                rookie: nil,
                sixthMan: nil,
                coach: fakeAward,
                fmvp: nil,
                allLeagueTeams: [],
                allDefenseTeams: [],
                leaders: [],
                bestRecordTeamID: sample.coach.teamID
            )
            let archive = SeasonArchive(
                startYear: 2025,
                userTeamID: 1,
                records: [],
                salaryCap: season.salaryCap,
                injuryLog: [],
                champion: sample.coach.teamID,
                championCoachID: sample.coach.id,
                playerLines: [],
                awards: fakeAwards
            )
            let withHonors = season.coachDirectory(archives: [archive])
            let matched = try XCTUnwrap(withHonors.first(where: { $0.id == sample.id }))
            XCTAssertEqual(matched.championships, 1)
            XCTAssertEqual(matched.coyAwards, 1)
        }
    }
}
