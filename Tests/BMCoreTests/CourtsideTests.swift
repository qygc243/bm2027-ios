import Foundation
import XCTest
@testable import BMCore

final class CourtsideTests: XCTestCase {
    func testRotationIsLocalToOnePeriodAndSurvivesResume() throws {
        var season = try Season(roster: .bundled(), seed: 135)
        let fixture = try XCTUnwrap(season.nextFixture)
        while season.day < fixture.day { _ = try season.simulateNextDay() }
        let user = season.userTeamID
        let slots = season.effectiveRotation(for: user)
        let pair = try XCTUnwrap(season.courtsidePairs.first)
        for bad in [[pair.starterID: -1], [pair.starterID: 13], [pair.reserveID: 5], [pair.starterID: pair.baseline]] {
            XCTAssertThrowsError(try season.coachPeriod(fixture: fixture, period: 1,
                plan: .init(starterMinutes: bad), finish: false))
            XCTAssertNil(season.courtside)
        }
        let plan = PeriodPlan(starterMinutes: [pair.starterID: 3])
        var auto = season
        let expected = try XCTUnwrap(auto.coachPeriod(fixture: fixture, period: 1, plan: plan, finish: true)?.userResult)
        _ = try season.coachPeriod(fixture: fixture, period: 1, plan: plan, finish: false)
        season = try JSONDecoder().decode(Season.self, from: JSONEncoder().encode(season))
        let stop = try XCTUnwrap(season.courtside)
        XCTAssertEqual(stop.plans, [plan])
        XCTAssertNil(stop.currentPlan.starterMinutes)
        XCTAssertTrue(stop.result.playByPlay.first?.text.contains(" 3分钟") == true)
        let result = try XCTUnwrap(season.simulateNextDay().userResult)
        XCTAssertEqual(result, expected)
        XCTAssertEqual(season.rotation(user), slots)
        let box = result.home.teamID == user ? result.home : result.away
        let overtime = box.periods.count - 4
        XCTAssertEqual(box.minutes, 240 + overtime * 25)
        for slot in slots {
            let delta = slot.id == pair.id ? 3 - pair.baseline : slot.id == pair.reserveID ? pair.baseline - 3 : 0
            XCTAssertEqual(box.players.first { $0.id == slot.id }?.minutes,
                           slot.minutes + delta + (slot.starter ? overtime * 5 : 0))
        }
    }

    func testMinuteSplitsAndUsageOnBothSides() throws {
        let season = try Season(roster: .bundled())
        let fixture = try XCTUnwrap(season.nextFixture)
        func roster(_ team: Int) -> [Participant] {
            let players = season.roster(team)
            return season.effectiveRotation(for: team).compactMap { slot in
                players.first { $0.id == slot.id }.map { Participant(player: $0, slot: slot) }
            }
        }
        let home = roster(fixture.homeID), away = roster(fixture.awayID)
        for team in [fixture.homeID, fixture.awayID] {
            let slots = season.effectiveRotation(for: team)
            let split = (1...4).flatMap { PeriodRotation.pairs(slots, period: $0) }
            for slot in slots where slot.starter && slot.minutes < 48 {
                XCTAssertEqual(split.filter { $0.id == slot.id }.map(\.baseline).reduce(0, +), slot.minutes)
            }
            let pair = try XCTUnwrap(PeriodRotation.pairs(slots, period: 1).first)
            func attempts(_ minutes: Int) -> Int {
                let plan = PeriodPlan(starterMinutes: [pair.id: minutes])
                let coaching = GameCoaching(teamID: team, plans: [plan], stopAtBreak: true)
                var total = 0
                for seed in 1...200 {
                    var rng = GameRandom(state: UInt64(seed))
                    let result = MatchEngine.play(fixture, home: home, away: away, coaching: coaching, random: &rng)
                    let box = result.home.teamID == team ? result.home : result.away
                    total += box.players.first { $0.id == pair.reserveID }?.attempted ?? 0
                }
                return total
            }
            let limited = attempts(11), featured = attempts(2)
            print("team \(team) reserve attempts in 200 quarters: 1 minute \(limited), 10 minutes \(featured)")
            XCTAssertGreaterThan(featured, limited * 3)
        }
    }

    func testFoulToGiveResetsInOvertime() {
        func foul(_ period: Int, _ clock: Int, _ team: Int = 1) -> PlayByPlayEvent {
            PlayByPlayEvent(id: clock, period: period, clockSeconds: clock, teamID: team,
                            kind: .foul, homeScore: 98, awayScore: 99, text: "")
        }
        let early = [foul(4, 470), foul(4, 280), foul(4, 121)]
        XCTAssertEqual(TacticalFoul.outcome(events: early + [foul(4, 60, 2)], period: 4, defending: 1), .inbound)
        XCTAssertEqual(TacticalFoul.outcome(events: early + [foul(4, 121)], period: 4, defending: 1), .bonus)
        XCTAssertEqual(TacticalFoul.outcome(events: [foul(4, 120)], period: 4, defending: 1), .bonus)
        let ot = early + [foul(4, 60), foul(5, 250), foul(5, 190)]
        XCTAssertEqual(TacticalFoul.outcome(events: ot, period: 5, defending: 1), .inbound)
        XCTAssertEqual(TacticalFoul.outcome(events: ot + [foul(5, 130)], period: 5, defending: 1), .bonus)
    }

    func testTacticalFoulPossessionClockReplayAndResume() throws {
        var start = try Season(roster: .bundled())
        let fixture = try XCTUnwrap(start.nextFixture)
        while start.day < fixture.day { _ = try start.simulateNextDay() }
        let user = start.userTeamID
        let rival = fixture.opponent(of: user)
        let call = PeriodPlan(tacticalFoul: true)
        XCTAssertThrowsError(try start.coachPeriod(fixture: fixture, period: 1, plan: call, finish: false))
        var sawInbound = false, sawBoard = false, sawOffense = false
        for seed in 1...150 {
            var season = start
            season.random = GameRandom(state: UInt64(seed))
            for period in 1...4 {
                _ = try season.coachPeriod(fixture: fixture, period: period, plan: .init(),
                                           finish: false, pauseAtTwoMinutes: period == 4)
            }
            for _ in 0..<6 {
                let stop = try XCTUnwrap(season.courtside)
                XCTAssertNil(stop.currentPlan.tacticalFoul)
                let possession = stop.nextPossession
                if stop.attackingTeamID == user {
                    sawOffense = true
                    XCTAssertNil(stop.foulOutcome(for: user))
                    XCTAssertThrowsError(try season.coachPeriod(fixture: fixture, period: 4, plan: call,
                                                               finish: false, possession: possession))
                    _ = try season.coachPeriod(fixture: fixture, period: 4, plan: .init(),
                                               finish: false, possession: possession)
                    continue
                }
                let outcome = try XCTUnwrap(stop.foulOutcome(for: user))
                XCTAssertThrowsError(try season.coachPeriod(fixture: fixture, period: 4, plan: call,
                                                           finish: true, possession: possession))
                _ = try season.coachPeriod(fixture: fixture, period: 4, plan: call, finish: false, possession: possession)
                let after = try XCTUnwrap(season.courtside)
                XCTAssertNil(after.currentPlan.tacticalFoul)
                XCTAssertEqual(after.secondsLeft, stop.secondsLeft - 2)
                XCTAssertTrue(after.result.playByPlay.starts(with: stop.result.playByPlay))
                let added = after.result.playByPlay.dropFirst(stop.result.playByPlay.count)
                XCTAssertEqual(added.first?.kind, .foul)
                XCTAssertEqual(added.first?.teamID, user)
                XCTAssertTrue(added.allSatisfy { $0.clockSeconds == after.secondsLeft })
                let live = after.result.liveStats(upTo: after.result.playByPlay.count)
                let stats = [live.homeTeam, live.awayTeam]
                for (box, stat) in zip([after.result.home, after.result.away], stats) {
                    XCTAssertEqual(stat.fouls, box.fouls)
                    XCTAssertEqual(stat.ftAttempted, box.freeThrowsAttempted)
                    XCTAssertEqual(stat.score, box.points)
                }
                if outcome == .inbound {
                    XCTAssertEqual(added.count, 1)
                    XCTAssertEqual(after.attackingTeamID, rival)
                    XCTAssertEqual(after.foulOutcome(for: user), .bonus)
                    if !sawInbound {
                        season = try JSONDecoder().decode(Season.self, from: JSONEncoder().encode(season))
                    }
                    sawInbound = true
                    continue
                }
                let shots = added.filter { $0.kind == .freeThrowMade || $0.kind == .freeThrowMissed }
                XCTAssertEqual(shots.count, 2)
                XCTAssertTrue(shots.allSatisfy { $0.teamID == rival && $0.primaryPlayerID == added.first?.secondaryPlayerID })
                let retained = added.last?.kind == .offensiveRebound
                XCTAssertEqual(after.attackingTeamID, retained ? rival : user)
                sawBoard = sawBoard || retained
                if sawInbound && sawBoard && sawOffense {
                    var restored = try JSONDecoder().decode(Season.self, from: JSONEncoder().encode(season))
                    let report = try restored.simulateNextDay()
                    XCTAssertEqual(report.results, try season.simulateNextDay().results)
                    let result = try XCTUnwrap(report.userResult)
                    XCTAssertTrue(result.playByPlay.starts(with: after.result.playByPlay))
                    XCTAssertFalse(result.playByPlay.dropFirst(after.result.playByPlay.count).contains { $0.text.hasPrefix("战术犯规") })
                    return
                }
                break
            }
        }
        XCTFail("Expected a foul to give, free throws and an offensive rebound")
    }

    func testClockCallsSpendTimeOnceAndSurviveResume() throws {
        var start = try Season(roster: .bundled())
        let fixture = try XCTUnwrap(start.nextFixture)
        while start.day < fixture.day { _ = try start.simulateNextDay() }
        XCTAssertThrowsError(try start.coachPeriod(fixture: fixture, period: 1,
                                                   plan: .init(timing: .hold), finish: false))
        var reachedSecondChance = false, reachedOvertime = false, checkedResume = false
        for seed in 1...180 {
            var season = start
            season.random = GameRandom(state: UInt64(seed))
            for period in 1...4 {
                _ = try season.coachPeriod(fixture: fixture, period: period, plan: .init(),
                                           finish: false, pauseAtTwoMinutes: period == 4)
            }
            var trips = 0
            var usedQuick = false
            while let stop = season.courtside {
                trips += 1
                guard trips < 80 else { return XCTFail("Clock did not run out") }
                if !stop.inPossessionMode {
                    XCTAssertGreaterThan(stop.nextPeriod, 4)
                    reachedOvertime = true
                    _ = try season.coachPeriod(fixture: fixture, period: stop.nextPeriod, plan: .init(),
                                               finish: false, pauseAtTwoMinutes: true)
                    XCTAssertEqual(season.courtside?.secondsLeft, 120)
                    continue
                }
                XCTAssertNil(stop.currentPlan.timing)
                let attacking = stop.attackingTeamID == season.userTeamID
                let board = stop.result.playByPlay.last?.kind == .offensiveRebound
                let call: PeriodPlan.Timing = usedQuick || board ? .hold : .quick
                if !attacking {
                    XCTAssertThrowsError(try season.coachPeriod(fixture: fixture, period: stop.nextPeriod,
                        plan: .init(timing: call), finish: false, possession: stop.nextPossession))
                }
                let report = try season.coachPeriod(fixture: fixture, period: stop.nextPeriod,
                    plan: .init(timing: attacking ? call : nil), finish: false, possession: stop.nextPossession)
                let result = try XCTUnwrap(report?.userResult ?? season.courtside?.result)
                let prefix = stop.result.playByPlay
                XCTAssertTrue(result.playByPlay.starts(with: prefix))
                let event = try XCTUnwrap(result.playByPlay.dropFirst(prefix.count).first)
                XCTAssertLessThan(event.clockSeconds, stop.secondsLeft)
                if attacking {
                    let cost = call == .quick ? 5 : (board ? 14 : 24)
                    XCTAssertEqual(event.clockSeconds, max(0, stop.secondsLeft - cost))
                    XCTAssertTrue(event.text.hasPrefix(call.rawValue))
                    if call == .quick { usedQuick = true }
                    if board && stop.secondsLeft > 14 { reachedSecondChance = true }
                    if !checkedResume && event.clockSeconds > 0 {
                        var saved = try JSONDecoder().decode(Season.self, from: JSONEncoder().encode(season))
                        var uninterrupted = season
                        XCTAssertNil(saved.courtside?.currentPlan.timing)
                        XCTAssertEqual(saved.courtside?.secondsLeft, event.clockSeconds)
                        XCTAssertEqual(try saved.simulateNextDay().results, try uninterrupted.simulateNextDay().results)
                        XCTAssertEqual(saved.random.state, uninterrupted.random.state)
                        checkedResume = true
                    }
                }
            }
            XCTAssertEqual(season.day, fixture.day + 1)
            if reachedOvertime && reachedSecondChance && checkedResume { return }
        }
        XCTFail("Missing second chance, overtime or resume")
    }

    func testUnversionedBreakKeepsOriginalPossessionOrderUntilFinalBuzzer() throws {
        var season = try Season(roster: .bundled(), seed: 9)
        let fixture = try XCTUnwrap(season.nextFixture)
        while season.day < fixture.day { _ = try season.simulateNextDay() }
        var direct = season
        let expected = try direct.simulateNextDay(possessionRule: .alternating)
        let final = try XCTUnwrap(expected.userResult)
        var home = final.home, away = final.away
        home.periods = Array(home.periods.prefix(1))
        away.periods = Array(away.periods.prefix(1))
        let prefix = GameResult(fixture: fixture, home: home, away: away,
                                playByPlay: final.playByPlay.filter { $0.period == 1 })
        let old = CourtsideBreak(result: prefix, plans: [.init()])
        let encoder = JSONEncoder()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoder.encode(season)) as? [String: Any])
        object["courtside"] = try JSONSerialization.jsonObject(with: encoder.encode(old))
        var loaded = try JSONDecoder().decode(Season.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNotNil(loaded.courtside)
        _ = try loaded.coachPeriod(fixture: fixture, period: 2, plan: .init(), finish: false)
        XCTAssertEqual(loaded.courtside?.possessionRule, .alternating)
        XCTAssertEqual(try loaded.simulateNextDay().results, expected.results)
        XCTAssertEqual(loaded.random.state, direct.random.state)
    }

    func testPressureRequiresOpponentAndSurvivesResume() throws {
        var season = try Season(roster: .bundled(), seed: 135)
        let fixture = try XCTUnwrap(season.nextFixture)
        while season.day < fixture.day { _ = try season.simulateNextDay() }
        let teammate = try XCTUnwrap(season.courtsideRotation.first)
        XCTAssertThrowsError(try season.coachPeriod(fixture: fixture, period: 1,
                                                   plan: .init(pressureID: teammate.id), finish: false))
        var original = season
        _ = try original.coachPeriod(fixture: fixture, period: 1, plan: .init(), finish: false)
        let active = Set(original.courtsideOpponents.map(\.id))
        if let reserve = season.courtsideOpponents.first(where: { !active.contains($0.id) }) {
            var bench = season
            _ = try bench.coachPeriod(fixture: fixture, period: 1, plan: .init(pressureID: reserve.id), finish: false)
            XCTAssertEqual(bench.courtside?.result, original.courtside?.result)
            XCTAssertNil(bench.courtside?.currentPlan.pressureID)
            XCTAssertNotNil(try bench.simulateNextDay().userResult)
        }
        let star = try XCTUnwrap(original.courtsideOpponents.first)
        let plan = PeriodPlan(pressureID: star.id)
        _ = try season.coachPeriod(fixture: fixture, period: 1, plan: plan, finish: false)
        let saved = try JSONEncoder().encode(season)
        var resumed = try JSONDecoder().decode(Season.self, from: saved)
        XCTAssertEqual(resumed.courtside?.currentPlan.pressureID, star.id)
        let final = try XCTUnwrap(resumed.coachPeriod(fixture: fixture, period: 2, plan: .init(), finish: true)?.userResult)
        let openings = final.playByPlay.filter { $0.kind == .periodStart && $0.text.contains("重点盯防") }
        XCTAssertEqual(openings.count, 1)
        XCTAssertTrue(openings.first?.text.contains(star.name) == true)
    }

    func testPressureCostsOpenLooksForOtherScorers() throws {
        let season = try Season(roster: .bundled())
        let fixture = try XCTUnwrap(season.nextFixture)
        func squad(_ id: Int) -> [Participant] {
            let players = season.roster(id)
            return season.rotation(id).compactMap { slot in
                players.first { $0.id == slot.playerID }.map { Participant(player: $0, slot: slot) }
            }
        }
        let home = squad(fixture.homeID), away = squad(fixture.awayID)
        for defendingID in [fixture.homeID, fixture.awayID] {
            let opponents = defendingID == fixture.homeID ? away : home
            let target = try XCTUnwrap(opponents.filter { $0.slot.starter }.max { $0.player.offense < $1.player.offense })
            func shooting(_ pressure: Int?) -> (star: Double, others: Double) {
                var made = 0, attempts = 0, othersMade = 0, othersAttempts = 0
                let coaching = GameCoaching(teamID: defendingID, plans: [.init(pressureID: pressure)], stopAtBreak: false)
                for seed in 1...500 {
                    var random = GameRandom(state: UInt64(seed))
                    let game = MatchEngine.play(fixture, home: home, away: away, coaching: coaching, random: &random)
                    let box = defendingID == fixture.homeID ? game.away : game.home
                    for player in box.players {
                        if player.id == target.player.id {
                            made += player.made
                            attempts += player.attempted
                        } else {
                            othersMade += player.made
                            othersAttempts += player.attempted
                        }
                    }
                }
                return (Double(made) / Double(attempts), Double(othersMade) / Double(othersAttempts))
            }
            let normal = shooting(nil), focused = shooting(target.player.id)
            print("Pressure \(target.player.name): \(normal) -> \(focused)")
            XCTAssertLessThan(focused.star, normal.star)
            XCTAssertGreaterThan(focused.others, normal.others)
        }
    }

    func testClutchTripsPreserveDirectPlayAndOvertime() throws {
        var start = try Season(roster: .bundled())
        let fixture = try XCTUnwrap(start.nextFixture)
        while start.day < fixture.day { _ = try start.simulateNextDay() }
        var sawOvertime = false
        for seed in 1...300 {
            var season = start
            season.random = GameRandom(state: UInt64(seed))
            var direct = season
            let expected = try direct.simulateNextDay()
            let result = try XCTUnwrap(expected.userResult)
            if seed > 3 && result.home.periods.count == 4 { continue }
            for period in 1...result.home.periods.count {
                var report = try season.coachPeriod(fixture: fixture, period: period, plan: .init(),
                                                     finish: false, pauseAtTwoMinutes: period >= 4)
                if period < 4 { continue }
                if period > 4 { sawOvertime = true }
                XCTAssertNil(report)
                XCTAssertEqual(season.courtside?.secondsLeft, 120)
                let clocks = Set(result.playByPlay.filter {
                    $0.period == period && $0.clockSeconds > 0 && $0.clockSeconds <= 120
                }.map(\.clockSeconds)).sorted(by: >)
                for (i, clock) in clocks.enumerated() {
                    let stop = try XCTUnwrap(season.courtside)
                    XCTAssertEqual(stop.nextPeriod, period)
                    XCTAssertEqual(stop.nextPossession, i)
                    let play = try XCTUnwrap(result.playByPlay.first {
                        $0.period == period && $0.clockSeconds == clock
                    })
                    let defenseEvent = play.kind == .steal || play.kind == .foul
                    XCTAssertEqual(stop.attackingTeamID, defenseEvent ? fixture.opponent(of: play.teamID) : play.teamID)
                    XCTAssertEqual(stop.result.playByPlay, result.playByPlay.filter {
                        $0.period < period || ($0.period == period && $0.clockSeconds > clock)
                    })
                    XCTAssertEqual(stop.result.home.points, stop.result.playByPlay.last?.homeScore)
                    XCTAssertEqual(stop.result.away.points, stop.result.playByPlay.last?.awayScore)
                    XCTAssertEqual(season.records, start.records)
                    XCTAssertEqual(season.day, fixture.day)
                    report = try season.coachPeriod(fixture: fixture, period: period, plan: .init(),
                                                    finish: false, possession: i)
                    XCTAssertThrowsError(try season.coachPeriod(fixture: fixture, period: period,
                                                               plan: .init(), finish: false, possession: i))
                }
                if period == result.home.periods.count {
                    XCTAssertEqual(report?.results, expected.results)
                    XCTAssertEqual(season.records, direct.records)
                    XCTAssertEqual(season.random.state, direct.random.state)
                    XCTAssertEqual(season.day, fixture.day + 1)
                    XCTAssertNil(season.courtside)
                } else {
                    XCTAssertNil(report)
                    XCTAssertEqual(season.courtside?.nextPeriod, period + 1)
                    XCTAssertNil(season.courtside?.nextPossession)
                }
            }
            if sawOvertime { return }
        }
        XCTFail("No overtime fixture")
    }

    func testClutchResumeAndCommitOnlyOnce() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("career.json")
        let store = GameStore(url: url)
        let league = try await store.startNewLeague(options: .init(userTeamID: 12, scenarioID: "1996", seed: 217))
        let fixture = try XCTUnwrap(league.season.nextFixture)
        for period in 1...3 {
            _ = try await store.coachPeriod(fixture: fixture, period: period, plan: .init())
        }
        let entry = try await store.coachPeriod(fixture: fixture, period: 4, plan: .init(), pauseAtTwoMinutes: true)
        let prefix = try XCTUnwrap(entry.season.courtside?.result.playByPlay)
        XCTAssertGreaterThan(try XCTUnwrap(prefix.last?.clockSeconds), 120)
        let plan = PeriodPlan(attack: .paint, defense: .closeOut)
        let step = try await store.coachPeriod(fixture: fixture, period: 4, plan: plan, possession: 0)
        let stop = try XCTUnwrap(step.season.courtside)
        XCTAssertTrue(stop.result.playByPlay.starts(with: prefix))
        XCTAssertGreaterThan(stop.result.playByPlay.count, prefix.count)
        let reopened = GameStore(url: url)
        let loaded = try await reopened.load()
        XCTAssertEqual(loaded.courtside?.currentPlan, plan)
        XCTAssertEqual(loaded.courtside?.nextPossession, 1)
        XCTAssertEqual(loaded.courtside?.result, stop.result)
        var simulated = loaded
        let expected = try simulated.simulateNextDay()
        let end = try await reopened.coachPeriod(fixture: fixture, period: 4, plan: plan, finish: true, possession: 1)
        XCTAssertEqual(end.result, expected.userResult)
        XCTAssertTrue(try XCTUnwrap(end.result).playByPlay.starts(with: stop.result.playByPlay))
        XCTAssertEqual(end.season.results.filter { $0.fixture == fixture }.count, 1)
        XCTAssertNil(end.season.courtside)
    }

    func testBalancedPeriodsMatchDirectSimulationIncludingOtherGames() throws {
        var season = try Season(roster: .bundled(), seed: 135)
        let fixture = try XCTUnwrap(season.nextFixture)
        while season.day < fixture.day { _ = try season.simulateNextDay() }
        var normal = season
        let expected = try normal.simulateNextDay()
        let record = season.records
        let state = season.random.state
        let count = try XCTUnwrap(expected.userResult).home.periods.count
        for number in 1...count {
            let report = try season.coachPeriod(fixture: fixture, period: number, plan: .init(), finish: false)
            if number < count {
                XCTAssertNil(report)
                XCTAssertEqual(season.day, fixture.day)
                XCTAssertEqual(season.records, record)
                XCTAssertEqual(season.random.state, state)
                let game = try XCTUnwrap(season.courtside?.result)
                XCTAssertEqual(game.home.periods.count, number)
                XCTAssertEqual(game.playByPlay, expected.userResult?.playByPlay.filter { $0.period <= number })
            } else {
                XCTAssertEqual(report?.results, expected.results)
                XCTAssertNil(season.courtside)
            }
        }
        XCTAssertEqual(season.records, normal.records)
        XCTAssertEqual(season.random.state, normal.random.state)
        XCTAssertEqual(season.day, fixture.day + 1)
        XCTAssertThrowsError(try season.coachPeriod(fixture: fixture, period: 1, plan: .init(), finish: true))
    }

    func testPersistResumeAndFinishWithoutChangingEarlierPossessions() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("career.json")
        let store = GameStore(url: url)
        let initial = try await store.startNewLeague(options: .init(userTeamID: 12, scenarioID: "1996", seed: 217))
        let fixture = try XCTUnwrap(initial.season.nextFixture)
        let first = PeriodPlan(attack: .perimeter, defense: .protectRim, pace: .fast)
        let opening = try await store.coachPeriod(fixture: fixture, period: 1, plan: first)
        XCTAssertNil(opening.result)
        let prefix = try XCTUnwrap(opening.season.courtside?.result.playByPlay)
        let fresh = GameStore(url: url)
        let resumed = try await fresh.load()
        XCTAssertEqual(resumed.courtside?.plans, [first])
        XCTAssertEqual(resumed.courtside?.result.playByPlay, prefix)
        var invalid = resumed
        XCTAssertThrowsError(try invalid.coachPeriod(fixture: fixture, period: 1, plan: first, finish: false))
        XCTAssertThrowsError(try invalid.coachPeriod(fixture: fixture, period: 2, plan: .init(scorerID: -1), finish: false))
        let star = try XCTUnwrap(resumed.courtsideRotation.first)
        let second = PeriodPlan(attack: .paint, defense: .closeOut, pace: .slow, scorerID: star.id)
        let halftime = try await fresh.coachPeriod(fixture: fixture, period: 2, plan: second)
        XCTAssertEqual(halftime.season.courtside?.plans, [first, second])
        let exported = try await fresh.exportSaveData()
        let copy = GameStore(url: url, slot: .second)
        let imported = try await copy.importSaveData(exported)
        XCTAssertEqual(imported.season.courtside?.result, halftime.season.courtside?.result)
        let end = try await fresh.coachPeriod(fixture: fixture, period: 3, plan: second, finish: true)
        let result = try XCTUnwrap(end.result)
        XCTAssertTrue(result.playByPlay.starts(with: prefix))
        XCTAssertTrue(result.playByPlay.contains { $0.period == 2 && $0.text.contains(star.name + "主攻") })
        XCTAssertEqual(result.playByPlay.last?.homeScore, result.home.points)
        XCTAssertEqual(result.playByPlay.last?.awayScore, result.away.points)
        let saved = try await GameStore(url: url).load()
        XCTAssertNil(saved.courtside)
        XCTAssertEqual(saved.day, fixture.day + 1)
        XCTAssertEqual(saved.results.filter { $0.fixture == fixture }, [result])
        XCTAssertEqual(saved.teamCoachPlan, initial.season.teamCoachPlan)
        let other = try await GameStore(url: url, slot: .second).load()
        XCTAssertEqual(other.courtside?.plans, [first, second])
        let replayed = try await copy.simulateNextDay()
        XCTAssertEqual(replayed.userResult, result)
    }

    func testTacticsChangeShotMixPaceScorerAndCoverageOnBothSides() throws {
        let s = try Season(roster: .bundled())
        let fixture = try XCTUnwrap(s.nextFixture)
        func lineup(_ id: Int) -> [Participant] {
            let squad = s.roster(id)
            return s.rotation(id).compactMap { slot in
                squad.first { $0.id == slot.playerID }.map { Participant(player: $0, slot: slot) }
            }
        }
        let home = lineup(fixture.homeID), away = lineup(fixture.awayID)
        for id in [fixture.homeID, fixture.awayID] {
            let star = try XCTUnwrap((id == fixture.homeID ? home : away).first?.player)
            func stats(_ plan: PeriodPlan) -> (shots: Int, threes: Int, inside: Int, star: Int, opponentThree: Double) {
                var shots = 0, threes = 0, inside = 0, starShots = 0, made = 0, taken = 0
                for seed in 1...150 {
                    var rng = GameRandom(state: UInt64(seed))
                    let coaching = GameCoaching(teamID: id, plans: [plan], stopAtBreak: false)
                    let result = MatchEngine.play(fixture, home: home, away: away, coaching: coaching, random: &rng)
                    let own = id == fixture.homeID ? result.home : result.away
                    let other = id == fixture.homeID ? result.away : result.home
                    shots += own.attempted
                    threes += own.threeAttempted
                    inside += own.insideAttempted
                    starShots += own.players.first { $0.id == star.id }?.attempted ?? 0
                    made += other.threeMade
                    taken += other.threeAttempted
                }
                return (shots, threes, inside, starShots, Double(made) / Double(taken))
            }
            let fast = stats(.init(attack: .perimeter, defense: .closeOut, pace: .fast, scorerID: star.id))
            let slow = stats(.init(attack: .paint, defense: .protectRim, pace: .slow))
            XCTAssertGreaterThan(fast.shots, slow.shots)
            XCTAssertGreaterThan(fast.threes, slow.threes)
            XCTAssertGreaterThan(slow.inside, fast.inside)
            XCTAssertGreaterThan(fast.star, slow.star)
            XCTAssertLessThan(fast.opponentThree, slow.opponentThree)
        }
    }

    func testTiedFourthQuarterDefersSettlementUntilOvertime() throws {
        var start = try Season(roster: .bundled())
        let fixture = try XCTUnwrap(start.nextFixture)
        while start.day < fixture.day { _ = try start.simulateNextDay() }
        for seed in 1...300 {
            var season = start
            season.random = GameRandom(state: UInt64(seed))
            var normal = season
            let expected = try XCTUnwrap(normal.simulateNextDay().userResult)
            guard expected.home.periods.count > 4 else { continue }
            for quarter in 1...4 {
                XCTAssertNil(try season.coachPeriod(fixture: fixture, period: quarter, plan: .init(), finish: false))
            }
            let tie = try XCTUnwrap(season.courtside?.result)
            var alternate = season
            let pair = try XCTUnwrap(alternate.courtsidePairs.first)
            XCTAssertEqual(pair.baseline, 5)
            let call = PeriodPlan(starterMinutes: [pair.id: 2])
            let ot = try XCTUnwrap(alternate.coachPeriod(fixture: fixture, period: 5, plan: call, finish: true)?.userResult)
            let own = ot.home.teamID == season.userTeamID ? ot.home : ot.away
            let initial = tie.home.teamID == season.userTeamID ? tie.home : tie.away
            XCTAssertEqual(own.minutes, 240 + (own.periods.count - 4) * 25)
            let prior = try XCTUnwrap(initial.players.first { $0.id == pair.reserveID })
            XCTAssertEqual(own.players.first { $0.id == pair.reserveID }?.minutes, prior.minutes + 3)
            XCTAssertTrue(ot.playByPlay.starts(with: tie.playByPlay))
            XCTAssertEqual(tie.home.points, tie.away.points)
            XCTAssertEqual(tie.home.periods.count, 4)
            let finished = try XCTUnwrap(season.simulateNextDay().userResult)
            XCTAssertEqual(finished, expected)
            XCTAssertEqual(finished.home.minutes, 240 + (finished.home.periods.count - 4) * 25)
            return
        }
        XCTFail("No overtime fixture")
    }

    func testPlayInAndPlayoffsOnlyUpdateBracketAtBuzzer() throws {
        var season = try Season(roster: .bundled())
        while season.day <= season.lastDay { _ = try season.simulateNextDay() }
        for target in [season.leagueCalendar.playIn.lowerBound, season.leagueCalendar.playoffsStartDay] {
            while season.day < target { _ = try season.simulateNextDay() }
            let fixture = try XCTUnwrap(season.postseasonFixtures(on: target).first?.fixture)
            try season.switchUserTeam(to: fixture.homeID)
            let records = season.records
            let previous = season.postseasonResults
            XCTAssertNil(try season.coachPeriod(fixture: fixture, period: 1, plan: .init(attack: .paint), finish: false))
            XCTAssertEqual(season.postseasonResults, previous)
            let report = try XCTUnwrap(season.coachPeriod(fixture: fixture, period: 2, plan: .init(), finish: true))
            XCTAssertEqual(season.postseasonResults.filter { $0.id == fixture.id }, [try XCTUnwrap(report.userResult)])
            XCTAssertEqual(season.records, records)
        }
    }
}
