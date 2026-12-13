import Foundation
import XCTest
@testable import BMCore

final class LeagueTests: XCTestCase {
    func testPhaseBoundariesKeyDatesAndOffseasonAdvancement() throws {
        var season = try Season(roster: .bundled(), seed: 2027)
        XCTAssertEqual(season.phase, .regularSeason)
        XCTAssertEqual(season.lastDay, season.calendar.count - 1)
        XCTAssertEqual(season.yearLastDay, season.leagueCalendar.offseasonEndDay)
        XCTAssertEqual(season.keyDates.map(\.kind), [
            .playIn, .playoffs, .lottery, .renewals, .draftRound1, .draftRound2, .freeAgency, .newSeason
        ])
        XCTAssertEqual(season.keyDates.map(\.day), [
            season.leagueCalendar.regularSeasonLastDay + 1,
            season.leagueCalendar.playoffsStartDay,
            season.leagueCalendar.lotteryDay,
            season.leagueCalendar.renewalsDay,
            season.leagueCalendar.draftRound1Day,
            season.leagueCalendar.draftRound2Day,
            season.leagueCalendar.freeAgencyDay,
            season.leagueCalendar.offseasonEndDay
        ])
        XCTAssertEqual(season.keyDates.map(\.title), [
            "附加赛", "季后赛", "选秀抽签", "续约", "选秀首轮", "选秀次轮", "自由市场", "新赛季"
        ])
        XCTAssertEqual(season.milestones.count, 3)

        var checkedOffseasonRecovery = false
        while season.phase != .complete {
            let startingDay = season.day
            let nextKeyDate = try XCTUnwrap(season.keyDates.first { $0.day > startingDay })
            let resultsBefore = season.results.count

            if startingDay == season.lastDay + 1 {
                let player = try XCTUnwrap(season.roster(season.userTeamID).first)
                var edit = PlayerEdit(player)
                edit.injuryState = 10
                try season.editPlayer(player.id, edit)
                let completeRotation = season.rotation(season.userTeamID)
                let incompleteRotation = season.rotation(season.userTeamID)
                    .filter { $0.position != .pointGuard }
                try season.setRotation(incompleteRotation, for: season.userTeamID)
                XCTAssertFalse(season.lineupComplete(season.userTeamID))

                let report = try season.simulateNextDay()
                XCTAssertTrue(report.results.isEmpty)
                XCTAssertEqual(
                    season.players.first { $0.id == player.id }?.injuryState,
                    9
                )
                try season.setRotation(completeRotation, for: season.userTeamID)
                checkedOffseasonRecovery = true
            }

            while season.day < nextKeyDate.day {
                if season.awaitingUserDraftPick {
                    XCTAssertTrue(season.autoResolveUserDraftPick())
                } else {
                    _ = try season.simulate(through: season.yearLastDay)
                }
            }
            if nextKeyDate.kind == .newSeason {
                XCTAssertEqual(season.day, nextKeyDate.day)
                XCTAssertEqual(season.phase, .freeAgency)
                _ = try season.simulateNextDay()
            }
            if startingDay > season.lastDay {
                XCTAssertEqual(season.results.count, resultsBefore)
            }

            let expectedPhase: SeasonPhase
            switch nextKeyDate.kind {
            case .lottery: expectedPhase = .lottery
            case .playIn: expectedPhase = .playIn
            case .playoffs: expectedPhase = .playoffs
            case .renewals: expectedPhase = .renewals
            case .secondRound, .conferenceFinals, .finalsStart: expectedPhase = .playoffs
            case .draftRound1, .draftRound2: expectedPhase = .draft
            case .freeAgency: expectedPhase = .freeAgency
            case .newSeason: expectedPhase = .complete
            }
            let conditionalRoundStart = [
                SeasonKeyDate.Kind.secondRound,
                .conferenceFinals,
                .finalsStart
            ].contains(nextKeyDate.kind)
            if conditionalRoundStart && !season.userAliveInPlayoffs {
                XCTAssertGreaterThan(season.day, nextKeyDate.day)
                XCTAssertTrue([SeasonPhase.lottery, .renewals].contains(season.phase))
            } else if nextKeyDate.kind == .newSeason {
                XCTAssertEqual(season.day, nextKeyDate.day + 1)
                XCTAssertEqual(season.phase, expectedPhase)
            } else {
                XCTAssertEqual(season.day, nextKeyDate.day)
                XCTAssertEqual(season.phase, expectedPhase)
            }
        }

        XCTAssertTrue(checkedOffseasonRecovery)
        XCTAssertEqual(season.draftState?.picks.filter { $0.playerID != nil }.count, 60)
        let pickedProspectIDs = Set(season.draftState?.picks.compactMap(\.playerID) ?? [])
        XCTAssertEqual(season.draftProspects.filter { !pickedProspectIDs.contains($0.id) }.count, 15)
        let undrafted = Set(season.draftProspects.map(\.id)).subtracting(pickedProspectIDs)
        XCTAssertTrue(undrafted.isSubset(of: season.playerDirectory().filter(\.isFreeAgent).map(\.id)))
        XCTAssertGreaterThan(season.freeAgents.count, 694)
        XCTAssertEqual(season.results.count, 1_230)
        XCTAssertNil(season.targetDay(for: .day))
        XCTAssertThrowsError(try season.simulateNextDay()) {
            XCTAssertEqual($0 as? GameError, .seasonFinished)
        }
        XCTAssertThrowsError(try season.simulate(through: season.yearLastDay + 1)) {
            XCTAssertEqual($0 as? GameError, .seasonFinished)
        }
    }

    func testRolloverArchivesSeasonAndIsDeterministic() throws {
        var unfinished = try Season(roster: .bundled(), seed: 7)
        var unfinishedLeague = League(season: unfinished)
        XCTAssertThrowsError(try unfinishedLeague.startNextSeason()) {
            XCTAssertEqual($0 as? GameError, .seasonNotFinished)
            XCTAssertEqual(($0 as? GameError)?.errorDescription, "本赛季还没结束。")
        }

        try finishYear(&unfinished)
        let lastSide = try XCTUnwrap(unfinished.results.last?.home)
        let playedID = try XCTUnwrap(lastSide.players.first { $0.minutes > 0 }?.playerID)
        var moved = unfinished
        try moved.godMovePlayer(playedID, toTeamID: 0)
        XCTAssertEqual(SeasonArchive(season: moved).playerLines.first { $0.playerID == playedID }?.teamID, lastSide.teamID)
        let previous = unfinished
        var league = League(season: previous)
        var deterministicLeague = League(season: previous)
        try league.startNextSeason()
        try deterministicLeague.startNextSeason()

        let next = league.season
        XCTAssertEqual(next.avatarNamespace, previous.avatarNamespace)
        XCTAssertEqual(next.leagueCalendar.startYear, previous.leagueCalendar.startYear + 1)
        XCTAssertEqual(next.day, 0)
        XCTAssertTrue(next.results.isEmpty)
        XCTAssertTrue(next.injuryLog.isEmpty)
        XCTAssertEqual(next.injuriesEnabled, previous.injuriesEnabled)
        XCTAssertEqual(next.staminaEnabled, previous.staminaEnabled)
        XCTAssertTrue(next.validRotation(next.rotation(next.userTeamID), for: next.userTeamID))
        XCTAssertEqual(next.calendar, deterministicLeague.season.calendar)
        XCTAssertEqual(next.salaryIndex, deterministicLeague.season.salaryIndex)
        XCTAssertEqual(next.salaryCap, SalaryRules.scaled(SalaryRules.baseCap, index: next.salaryIndex))
        XCTAssertGreaterThanOrEqual(next.salaryIndex, 1.03)
        XCTAssertLessThanOrEqual(next.salaryIndex, 1.08)

        let skippedOffseasonDays = max(
            0,
            previous.leagueCalendar.nextOpeningDay - previous.leagueCalendar.offseasonEndDay
        )
        let entering = Set(previous.draftProspects.map(\.id))
        XCTAssertEqual(previous.draftState?.picks.compactMap(\.playerID).count, 60)
        for oldPlayer in previous.players {
            let player = try XCTUnwrap(next.players.first { $0.id == oldPlayer.id })
            XCTAssertEqual(player.teamID, oldPlayer.teamID)
            XCTAssertEqual(player.age, oldPlayer.age + 1)
            if entering.contains(oldPlayer.id) {
                XCTAssertEqual(player.yearsLeague, 0)
                XCTAssertEqual(player.draft / 100, next.leagueCalendar.startYear)
            } else {
                XCTAssertEqual(player.yearsLeague, oldPlayer.yearsLeague + 1)
            }
            XCTAssertEqual(player.contractYears, oldPlayer.pendingContract?.years ?? max(0, oldPlayer.contractYears - 1))
            XCTAssertEqual(player.salary, oldPlayer.pendingContract?.salary ?? oldPlayer.salary)
            XCTAssertNil(player.pendingContract)
            XCTAssertEqual(player.energy, 99)
            let expectedInjury = previous.injuriesEnabled
                && oldPlayer.teamID > 0
                && !oldPlayer.retired
                ? max(0, oldPlayer.injuryState - skippedOffseasonDays)
                : oldPlayer.injuryState
            XCTAssertEqual(player.injuryState, expectedInjury)
        }
        for oldCoach in previous.coaches {
            let coach = try XCTUnwrap(next.coaches.first { $0.id == oldCoach.id })
            XCTAssertEqual(coach.age, oldCoach.age + 1)
            XCTAssertEqual(coach.contractYears, oldCoach.pendingContract?.years ?? max(0, oldCoach.contractYears - 1))
        }
        XCTAssertEqual(next.records.count, 30)
        XCTAssertTrue(next.records.values.allSatisfy {
            $0.wins == 0 && $0.losses == 0 && $0.pointsFor == 0 && $0.pointsAgainst == 0
        })
        XCTAssertEqual(
            next.rotation(26),
            Season.autoRotation(for: next.roster(26).filter { $0.injuryState == 0 })
        )

        let archive = try XCTUnwrap(league.history.first)
        XCTAssertEqual(archive.startYear, previous.leagueCalendar.startYear)
        XCTAssertEqual(archive.userTeamID, previous.userTeamID)
        XCTAssertEqual(archive.records.count, 30)
        XCTAssertEqual(archive.records.reduce(0) { $0 + $1.wins }, 1_230)
        XCTAssertEqual(archive.salaryCap, previous.salaryCap)
        XCTAssertEqual(archive.injuryLog, previous.injuryLog)
        XCTAssertNotNil(archive.champion)
        XCTAssertEqual(archive.playerLines.count, previous.players.count)
        let pointsInResults = previous.results.reduce(0) { $0 + $1.home.points + $1.away.points }
        let archivedPoints = archive.playerLines.reduce(0) { $0 + $1.totals.points }
        XCTAssertEqual(archivedPoints, pointsInResults)

        let payrolls = next.teams.map { next.payroll($0.id) }
        print(
            "M1.2 rollover: index \(previous.salaryIndex) -> \(next.salaryIndex), "
                + "cap \(previous.salaryCap) -> \(next.salaryCap), "
                + "next-season payroll \(payrolls.min() ?? 0)-\(payrolls.max() ?? 0)"
        )

        var secondSeason = league.season
        try finishYear(&secondSeason)
        XCTAssertNotNil(secondSeason.awards?.rookie)
        league.season = secondSeason
        try league.startNextSeason()
        XCTAssertEqual(league.history.count, 2)
        XCTAssertEqual(league.history.map(\.startYear), [2026, 2027])
    }

    func testPayrollIncludesCoachAndPenalties() throws {
        var season = try Season(roster: .bundled())
        let teamID = season.userTeamID
        let playerSalaries = season.roster(teamID).reduce(0) { $0 + $1.salary }
        let coachSalary = try XCTUnwrap(season.coach(of: teamID)).salary
        season.salaryPenalties[teamID] = 123_456

        XCTAssertEqual(season.payroll(teamID), playerSalaries + coachSalary + 123_456)
        XCTAssertEqual(season.capRoom(teamID), season.salaryCap - season.payroll(teamID))
        XCTAssertEqual(season.salaryCap, 140_588_000)
    }

    func testSalaryRulesAndRounding() {
        XCTAssertEqual(SalaryRules.baseCap, 140_588_000)
        XCTAssertEqual(SalaryRules.minSalary, 1_500_000)
        XCTAssertEqual(SalaryRules.minContractExceptionLimit, 2_548_576)
        XCTAssertEqual(SalaryRules.rosterMin, 13)
        XCTAssertEqual(SalaryRules.rosterMax, 18)
        XCTAssertEqual(SalaryRules.tradeOverCapRatio, 1.10)
        XCTAssertEqual(SalaryRules.renewalCeiling(cap: 100), 133)
        XCTAssertEqual(SalaryRules.scaled(1_234_499, index: 1), 1_234_000)
        XCTAssertEqual(SalaryRules.scaled(1_234_500, index: 1), 1_235_000)
    }

    func testTradeSalaryCapAnd110PercentBoundariesForBothTeams() throws {
        var season = try Season(roster: .bundled())
        let outgoing = try XCTUnwrap(season.roster(1).first)
        let incoming = try XCTUnwrap(season.roster(26).first)
        try setTeamSalaries(&season, teamID: 1, to: 0)
        try setTeamSalaries(&season, teamID: 26, to: 0)
        try setSalary(&season, playerID: outgoing.id, to: 1_000_000)
        try setSalary(&season, playerID: incoming.id, to: 10_000_000)

        let underCap = try season.evaluate(
            TradeOffer(partnerID: 26, outgoingIDs: [outgoing.id], incomingIDs: [incoming.id])
        )
        XCTAssertTrue(underCap.salaryMatches)
        XCTAssertNil(underCap.problem)
        XCTAssertGreaterThan(underCap.acceptance, 0)

        try setSalary(&season, playerID: outgoing.id, to: 10_000_000)
        try setSalary(&season, playerID: incoming.id, to: 11_000_000)
        season.salaryPenalties[1] = season.salaryCap
        let exactRatio = try season.evaluate(
            TradeOffer(partnerID: 26, outgoingIDs: [outgoing.id], incomingIDs: [incoming.id])
        )
        XCTAssertTrue(exactRatio.salaryMatches)
        XCTAssertNil(exactRatio.problem)

        try setSalary(&season, playerID: incoming.id, to: 11_001_000)
        let overRatio = try season.evaluate(
            TradeOffer(partnerID: 26, outgoingIDs: [outgoing.id], incomingIDs: [incoming.id])
        )
        XCTAssertFalse(overRatio.salaryMatches)
        XCTAssertEqual(
            overRatio.problem,
            "\(try XCTUnwrap(season.team(1)).name) 交易后超帽，收进薪金不能超过送出的 110%"
        )
        XCTAssertEqual(overRatio.acceptance, 0)
        XCTAssertThrowsError(try season.submit(
            TradeOffer(partnerID: 26, outgoingIDs: [outgoing.id], incomingIDs: [incoming.id])
        )) {
            XCTAssertEqual($0 as? GameError, .salaryMismatch)
        }

        var partnerOverCap = try Season(roster: .bundled())
        let userAsset = try XCTUnwrap(partnerOverCap.roster(1).first)
        let partnerAsset = try XCTUnwrap(partnerOverCap.roster(26).first)
        try setTeamSalaries(&partnerOverCap, teamID: 1, to: 0)
        try setTeamSalaries(&partnerOverCap, teamID: 26, to: 0)
        try setSalary(&partnerOverCap, playerID: userAsset.id, to: 12_000_000)
        try setSalary(&partnerOverCap, playerID: partnerAsset.id, to: 10_000_000)
        partnerOverCap.salaryPenalties[26] = partnerOverCap.salaryCap
        let partnerFailure = try partnerOverCap.evaluate(
            TradeOffer(partnerID: 26, outgoingIDs: [userAsset.id], incomingIDs: [partnerAsset.id])
        )
        XCTAssertFalse(partnerFailure.salaryMatches)
        XCTAssertEqual(
            partnerFailure.problem,
            "\(try XCTUnwrap(partnerOverCap.team(26)).name) 交易后超帽，收进薪金不能超过送出的 110%"
        )
    }

    func testTradeRosterLimitsAt18And13Players() throws {
        var fullLeague = try Season(
            roster: rosterWithCounts([1: SalaryRules.rosterMax, 26: SalaryRules.rosterMax])
        )
        try setTeamSalaries(&fullLeague, teamID: 1, to: 0)
        try setTeamSalaries(&fullLeague, teamID: 26, to: 0)
        let fullOutgoing = try XCTUnwrap(fullLeague.roster(1).first)
        let fullIncoming = Array(fullLeague.roster(26).prefix(2))
        XCTAssertEqual(fullIncoming.count, 2)
        XCTAssertNil(try fullLeague.evaluate(
            TradeOffer(partnerID: 26, outgoingIDs: [fullOutgoing.id], incomingIDs: [fullIncoming[0].id])
        ).problem)
        let tooMany = try fullLeague.evaluate(
            TradeOffer(
                partnerID: 26,
                outgoingIDs: [fullOutgoing.id],
                incomingIDs: Set(fullIncoming.map(\.id))
            )
        )
        XCTAssertTrue(tooMany.salaryMatches)
        XCTAssertEqual(tooMany.problem, "\(try XCTUnwrap(fullLeague.team(1)).name) 交易后超过 18 人")
        XCTAssertThrowsError(try fullLeague.submit(
            TradeOffer(
                partnerID: 26,
                outgoingIDs: [fullOutgoing.id],
                incomingIDs: Set(fullIncoming.map(\.id))
            )
        )) {
            XCTAssertEqual($0 as? GameError, .rosterLimit)
        }

        var minimumLeague = try Season(
            roster: rosterWithCounts([1: SalaryRules.rosterMin, 26: SalaryRules.rosterMin])
        )
        try setTeamSalaries(&minimumLeague, teamID: 1, to: 0)
        try setTeamSalaries(&minimumLeague, teamID: 26, to: 0)
        let minimumOutgoing = Array(minimumLeague.roster(1).prefix(2))
        let minimumIncoming = try XCTUnwrap(minimumLeague.roster(26).first)
        XCTAssertNil(try minimumLeague.evaluate(
            TradeOffer(
                partnerID: 26,
                outgoingIDs: [minimumOutgoing[0].id],
                incomingIDs: [minimumIncoming.id]
            )
        ).problem)
        let tooFew = try minimumLeague.evaluate(
            TradeOffer(
                partnerID: 26,
                outgoingIDs: Set(minimumOutgoing.map(\.id)),
                incomingIDs: [minimumIncoming.id]
            )
        )
        XCTAssertTrue(tooFew.salaryMatches)
        XCTAssertEqual(tooFew.problem, "\(try XCTUnwrap(minimumLeague.team(1)).name) 交易后不足 13 人")
        XCTAssertThrowsError(try minimumLeague.submit(
            TradeOffer(
                partnerID: 26,
                outgoingIDs: Set(minimumOutgoing.map(\.id)),
                incomingIDs: [minimumIncoming.id]
            )
        )) {
            XCTAssertEqual($0 as? GameError, .rosterLimit)
        }
    }

    func testGameStoreMigratesVersionFourToFiveAndReloads() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("save.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let season = try Season(roster: .bundled(), seed: 17)
        var seasonObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(season)) as? [String: Any]
        )
        seasonObject.removeValue(forKey: "salaryIndex")
        seasonObject.removeValue(forKey: "salaryPenalties")
        let legacyData = try JSONSerialization.data(withJSONObject: ["version": 4, "season": seasonObject])
        try legacyData.write(to: url)

        let migrated = try await GameStore(url: url).loadLeague()
        XCTAssertTrue(migrated.history.isEmpty)
        XCTAssertEqual(migrated.season.day, season.day)
        XCTAssertEqual(migrated.season.salaryIndex, 1.0)
        XCTAssertTrue(migrated.season.salaryPenalties.isEmpty)
        do {
            _ = try await GameStore(url: url).startNextSeason()
            XCTFail("The store must not roll over an unfinished season")
        } catch {
            XCTAssertEqual(error as? GameError, .seasonNotFinished)
        }

        let savedObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        )
        XCTAssertEqual(savedObject["version"] as? Int, 5)
        XCTAssertNotNil(savedObject["league"])
        XCTAssertNil(savedObject["season"])

        let reloaded = try await GameStore(url: url).loadLeague()
        XCTAssertEqual(reloaded.season.day, season.day)
        XCTAssertEqual(reloaded.season.salaryIndex, 1.0)
        XCTAssertTrue(reloaded.history.isEmpty)
    }

    func testGameStoreRejectsUnsupportedVersion() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(#"{"version":6}"#.utf8).write(to: url)
        do {
            _ = try await GameStore(url: url).loadLeague()
            XCTFail("Unknown save versions must be rejected")
        } catch {
            XCTAssertEqual(error as? GameError, .unsupportedSave)
        }
    }

    private func finishYear(_ season: inout Season) throws {
        while season.phase != .complete {
            if season.awaitingUserDraftPick {
                XCTAssertTrue(season.autoResolveUserDraftPick())
                continue
            }
            _ = try season.simulate(through: season.yearLastDay)
        }
    }

    private func setSalary(_ season: inout Season, playerID: Int, to salary: Int) throws {
        let player = try XCTUnwrap(season.players.first { $0.id == playerID })
        var edit = PlayerEdit(player)
        edit.salary = salary
        try season.editPlayer(playerID, edit)
    }

    private func setTeamSalaries(_ season: inout Season, teamID: Int, to salary: Int) throws {
        for player in season.roster(teamID) {
            try setSalary(&season, playerID: player.id, to: salary)
        }
    }

    private func rosterWithCounts(_ counts: [Int: Int]) throws -> Roster {
        let base = try Roster.bundled()
        var players = base.players
        var freeAgents = players.indices.filter { players[$0].teamID == 0 }
        for (teamID, desiredCount) in counts.sorted(by: { $0.key < $1.key }) {
            let teamIndices = players.indices.filter { players[$0].teamID == teamID }
            if teamIndices.count > desiredCount {
                for index in teamIndices.dropFirst(desiredCount) {
                    players[index].teamID = 0
                }
            } else if teamIndices.count < desiredCount {
                let needed = desiredCount - teamIndices.count
                guard freeAgents.count >= needed else { throw GameError.rosterUnavailable }
                for index in freeAgents.prefix(needed) {
                    players[index].teamID = teamID
                }
                freeAgents.removeFirst(needed)
            }
        }
        return Roster(teams: base.teams, players: players, coaches: base.coaches)
    }
}
