import Foundation

enum SeasonSchedule {
    private struct Pairing {
        let first: Int
        let second: Int
        let games: Int
        let firstHome: Int
    }

    private struct PairingMatrix {
        let games: [[Int]]
        let homeGames: [[Int]]
    }

    private struct RoundPlan {
        let dates: [Int]
        let gameCounts: [Int]
    }

    private enum ScheduleGenerationError: LocalizedError {
        case attemptsExhausted(year: Int, seed: UInt64, attempts: Int, failures: [String])

        var errorDescription: String? {
            switch self {
            case let .attemptsExhausted(year, seed, attempts, failures):
                let details = failures.suffix(4).joined(separator: "; ")
                return "Unable to build the \(year) schedule for seed \(seed) after \(attempts) attempts: \(details)"
            }
        }
    }

    private static let scheduleBuildAttemptLimit = 512

    static func makeCalendar(
        teams: [Team],
        leagueCalendar: LeagueCalendar,
        seed: UInt64
    ) throws -> [[Fixture]] {
        let orderedTeams = teams.sorted { $0.id < $1.id }
        guard orderedTeams.map(\.id) == Array(1...30) else { throw GameError.rosterUnavailable }
        let east = orderedTeams.indices.filter { orderedTeams[$0].conference == .east }
        let west = orderedTeams.indices.filter { orderedTeams[$0].conference == .west }
        // Twelve extra home-and-away opponents require at least 13 scheduling slots.
        // For more extreme splits, borrow slots only for scheduling, never for standings.
        let split = min(17, max(13, east.count))
        let slots = east + west
        let groups = [Array(slots.prefix(split)), Array(slots.dropFirst(split))]
        let pairings: [Pairing]
        let standardAlignment = orderedTeams.allSatisfy { team in
            team.division == (team.id - 1) / 5 + 1 && team.conference == (team.id <= 15 ? .east : .west)
        }
        if standardAlignment {
            let teamIndex = Dictionary(uniqueKeysWithValues: orderedTeams.enumerated().map { ($1.id, $0) })
            pairings = makePairings(teams: orderedTeams, teamIndex: teamIndex)
        } else {
            pairings = realignedPairings(groups: groups)
        }

        var failures: [String] = []
        for attempt in 0..<scheduleBuildAttemptLimit {
            var random = GameRandom(state: scheduleSeed(seed, attempt: attempt))
            var failureReason: String?
            if let result = buildRoundSchedule(
                groups: groups,
                pairings: pairings,
                leagueCalendar: leagueCalendar,
                random: &random,
                failureReason: &failureReason
            ) {
                return result
            }
            failures.append("attempt \(attempt + 1): \(failureReason ?? "unknown failure")")
        }
        throw ScheduleGenerationError.attemptsExhausted(
            year: leagueCalendar.startYear,
            seed: seed,
            attempts: scheduleBuildAttemptLimit,
            failures: Array(failures.suffix(4))
        )
    }

    private static func realignedPairings(groups: [[Int]]) -> [Pairing] {
        var pairings: [Pairing] = []
        for east in groups[0] {
            for west in groups[1] {
                pairings.append(Pairing(first: east, second: west, games: 2, firstHome: 1))
            }
        }
        for group in groups {
            // Start with four per opponent. Each ring offset removes one home
            // and one away game per team, avoiding the four nearest division peers.
            let offsets = 5..<(5 + (group.count - 13))
            for i in group.indices {
                for j in group.indices where j > i {
                    let home = offsets.contains(j - i) ? 1 : 2
                    let away = offsets.contains(group.count - (j - i)) ? 1 : 2
                    pairings.append(Pairing(
                        first: group[i], second: group[j], games: home + away, firstHome: home
                    ))
                }
            }
        }
        return pairings
    }

    private static func scheduleSeed(_ seed: UInt64, attempt: Int) -> UInt64 {
        if attempt < 8 {
            return seed &+ UInt64(attempt) &* 0x9E3779B97F4A7C15
        }
        var value = seed &+ UInt64(attempt)
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return value ^ (value >> 31)
    }

    private static func makePairings(teams: [Team], teamIndex: [Int: Int]) -> [Pairing] {
        var pairings: [Pairing] = []

        func add(_ firstID: Int, _ secondID: Int, games: Int, firstHome: Int) {
            pairings.append(Pairing(
                first: teamIndex[firstID]!,
                second: teamIndex[secondID]!,
                games: games,
                firstHome: firstHome
            ))
        }

        let divisions = Dictionary(grouping: teams, by: \.division).mapValues { $0.sorted { $0.id < $1.id } }
        for division in divisions.keys.sorted() {
            let divisionTeams = divisions[division]!
            for first in divisionTeams.indices {
                for second in divisionTeams.indices where second > first {
                    add(divisionTeams[first].id, divisionTeams[second].id, games: 4, firstHome: 2)
                }
            }
        }

        let conferenceDivisions: [[Int]] = [[1, 2, 3], [4, 5, 6]]
        for divisionSet in conferenceDivisions {
            for firstDivisionIndex in 0..<divisionSet.count {
                for secondDivisionIndex in (firstDivisionIndex + 1)..<divisionSet.count {
                    let firstDivision = divisions[divisionSet[firstDivisionIndex]]!
                    let secondDivision = divisions[divisionSet[secondDivisionIndex]]!
                    let offset = firstDivisionIndex == 0 && secondDivisionIndex == 1 ? 0
                        : firstDivisionIndex == 0 && secondDivisionIndex == 2 ? 2 : 4
                    var threeGameOpponents = Set<Int>()
                    for index in 0..<5 {
                        let first = firstDivision[index].id
                        let secondIndex = (index + offset) % 5
                        let firstOpponent = secondDivision[secondIndex].id
                        let secondOpponent = secondDivision[(secondIndex + 1) % 5].id
                        threeGameOpponents.insert(first * 100 + firstOpponent)
                        threeGameOpponents.insert(first * 100 + secondOpponent)
                        add(first, firstOpponent, games: 3, firstHome: 2)
                        add(first, secondOpponent, games: 3, firstHome: 1)
                    }
                    for first in firstDivision {
                        for second in secondDivision where !threeGameOpponents.contains(first.id * 100 + second.id) {
                            add(first.id, second.id, games: 4, firstHome: 2)
                        }
                    }
                }
            }
        }

        let eastern = teams.filter { $0.conference == .east }
        let western = teams.filter { $0.conference == .west }
        for east in eastern {
            for west in western {
                add(east.id, west.id, games: 2, firstHome: 1)
            }
        }
        return pairings
    }

    private static func matrix(for pairings: [Pairing], teamCount: Int) -> PairingMatrix {
        var games = Array(repeating: Array(repeating: 0, count: teamCount), count: teamCount)
        var homeGames = Array(repeating: Array(repeating: 0, count: teamCount), count: teamCount)
        for pairing in pairings {
            games[pairing.first][pairing.second] = pairing.games
            games[pairing.second][pairing.first] = pairing.games
            homeGames[pairing.first][pairing.second] = pairing.firstHome
            homeGames[pairing.second][pairing.first] = pairing.games - pairing.firstHome
        }
        return PairingMatrix(games: games, homeGames: homeGames)
    }

    private static func buildRoundSchedule(
        groups: [[Int]],
        pairings: [Pairing],
        leagueCalendar: LeagueCalendar,
        random: inout GameRandom,
        failureReason: inout String?
    ) -> [[Fixture]]? {
        let teamCount = groups[0].count + groups[1].count
        let pairingMatrix = matrix(for: pairings, teamCount: teamCount)
        guard pairingMatrix.games.allSatisfy({ row in row.filter { $0 > 0 }.allSatisfy { $0 >= 2 } }) else {
            failureReason = "opponent pairing counts"
            return nil
        }

        var firstPass: [[(Int, Int)]] = []
        var rotation = Array(0..<teamCount)
        for _ in 0..<(teamCount - 1) {
            var round: [(Int, Int)] = []
            for index in 0..<(teamCount / 2) {
                round.append((rotation[index], rotation[teamCount - 1 - index]))
            }
            firstPass.append(round)
            let last = rotation.removeLast()
            rotation.insert(last, at: 1)
        }
        for index in firstPass.indices.reversed() where index > 0 {
            let swapIndex = Int(random.next() % UInt64(index + 1))
            firstPass.swapAt(index, swapIndex)
        }
        var baseRounds: [[(home: Int, away: Int)]] = []
        var firstHomeByPair: [Int: Int] = [:]
        func pairKey(_ first: Int, _ second: Int) -> Int {
            min(first, second) * teamCount + max(first, second)
        }
        for round in firstPass {
            baseRounds.append(round.map { first, second in
                let home = random.next().isMultiple(of: 2) ? first : second
                firstHomeByPair[pairKey(first, second)] = home
                return (home, home == first ? second : first)
            })
        }
        var secondPass = firstPass
        for index in secondPass.indices.reversed() where index > 0 {
            let swapIndex = Int(random.next() % UInt64(index + 1))
            secondPass.swapAt(index, swapIndex)
        }
        for round in secondPass {
            baseRounds.append(round.map { first, second in
                let firstHome = firstHomeByPair[pairKey(first, second)]!
                let home = firstHome == first ? second : first
                return (home, home == first ? second : first)
            })
        }

        var extraGames = pairingMatrix.games
        var extraHome = pairingMatrix.homeGames
        for first in 0..<teamCount {
            for second in (first + 1)..<teamCount {
                extraGames[first][second] -= 2
                extraGames[second][first] -= 2
                extraHome[first][second] -= 1
                extraHome[second][first] -= 1
                guard extraGames[first][second] >= 0,
                      extraHome[first][second] >= 0,
                      extraHome[second][first] >= 0 else {
                    failureReason = "base-round home/away split for pair \(first + 1)-\(second + 1)"
                    return nil
                }
            }
        }
        guard (0..<teamCount).allSatisfy({ extraGames[$0].reduce(0, +) == 24 }) else {
            failureReason = "remaining opponent-game totals"
            return nil
        }

        let preBreakDates = (0..<leagueCalendar.allStarBreak.lowerBound)
            .filter { !leagueCalendar.isBlackout($0) }
        let postBreakDates = ((leagueCalendar.allStarBreak.upperBound + 1)...leagueCalendar.regularSeasonLastDay)
            .filter { !leagueCalendar.isBlackout($0) }
        let compressedExtraRounds = compressedRoundIndices(roundCount: 28, dateCount: postBreakDates.count)
            .filter { $0 >= 2 }
            .map { $0 - 2 }
        var reducedExtraRounds = Array(compressedExtraRounds.prefix(2))
        if reducedExtraRounds.count < 2 {
            let first = compressedExtraRounds.first ?? 0
            reducedExtraRounds.append(first + 1 < 26 ? first + 1 : first - 1)
        }
        reducedExtraRounds.sort()
        let gamesByGroup = groups.map { group in
            (0..<26).map { round -> Int in
                if group.count == 15 { return reducedExtraRounds.contains(round) ? 6 : 7 }
                // Distribute 24 games per team over 26 rounds without rounding loss.
                let games = group.count * 12
                return (round + 1) * games / 26 - round * games / 26
            }
        }
        let postGameCounts = [15, 15] + (0..<26).map { gamesByGroup[0][$0] + gamesByGroup[1][$0] }
        guard let prePlans = makeRoundPlans(
            on: preBreakDates,
            gamesPerRound: Array(repeating: 15, count: 56),
            leagueCalendar: leagueCalendar,
            random: &random
        ) else {
            failureReason = "pre-All-Star date layout"
            return nil
        }
        guard let postPlans = makeRoundPlans(
            on: postBreakDates,
            gamesPerRound: postGameCounts,
            leagueCalendar: leagueCalendar,
            random: &random
        ) else {
            failureReason = "post-All-Star date layout"
            return nil
        }

        var calendar = Array(repeating: [Fixture](), count: leagueCalendar.regularSeasonLastDay + 1)
        var gameDays = Array(repeating: [Int](), count: teamCount)
        var backToBacks = Array(repeating: 0, count: teamCount)
        var fixtureID = 0
        let baseScheduleRounds = Array(baseRounds.prefix(56)) + Array(baseRounds.suffix(2))
        for roundIndex in baseScheduleRounds.indices {
            let plan = roundIndex < prePlans.count
                ? prePlans[roundIndex]
                : postPlans[roundIndex - prePlans.count]
            guard assignRound(
                baseScheduleRounds[roundIndex],
                to: plan,
                leagueCalendar: leagueCalendar,
                gameDays: &gameDays,
                backToBacks: &backToBacks,
                calendar: &calendar,
                fixtureID: &fixtureID,
                backToBackLimit: 12,
                random: &random,
                failureReason: &failureReason
            ) else {
                failureReason = "base round \(roundIndex + 1): \(failureReason ?? "date/rest constraints")"
                return nil
            }
        }

        var byeCounts = Array(repeating: 0, count: teamCount)
        for roundIndex in 0..<26 {
            let roundsLeft = 26 - roundIndex
            let plan = postPlans[roundIndex + 2]
            let nextPlan = roundIndex + 3 < postPlans.count ? postPlans[roundIndex + 3] : nil
            var scheduledRound: [(home: Int, away: Int)]?
            var scheduledTeams = Set<Int>()
            var lastAttemptFailure = "no feasible candidate round"
            for _ in 0..<32 {
                var availableGames = extraGames
                var edgePreference = Array(
                    repeating: Array(repeating: 0, count: teamCount),
                    count: teamCount
                )
                var round: [(home: Int, away: Int)] = []
                var playedTeams = Set<Int>()
                var failed = false
                var attemptFailure = "conference matching failed"
                for (index, group) in groups.enumerated() {
                    let conferenceName = index == 0 ? "East" : "West"
                    let gamesPerConference = gamesByGroup[index][roundIndex]
                    var candidates: [(team: Int, score: Double)] = []
                    var mustPlay = Set<Int>()
                    for team in group {
                        let degree = extraGames[team].reduce(0, +)
                        guard degree > 0 else { continue }
                        guard degree <= roundsLeft else {
                            failureReason = "extra round \(roundIndex + 1): team \(team + 1) has \(degree) games over \(roundsLeft) rounds"
                            return nil
                        }
                        let playableDates = plan.dates.filter {
                            canPlay(
                                team: team,
                                day: $0,
                                gameDays: gameDays,
                                backToBacks: backToBacks,
                                allStarBreak: leagueCalendar.allStarBreak,
                                backToBackLimit: 16
                            )
                        }
                        guard !playableDates.isEmpty else {
                            if degree == roundsLeft || byeCounts[team] >= 2 {
                                failed = true
                                let restrictions = plan.dates.compactMap { day in
                                    restConstraintFailure(
                                        team: team,
                                        day: day,
                                        gameDays: gameDays,
                                        backToBacks: backToBacks,
                                        allStarBreak: leagueCalendar.allStarBreak,
                                        backToBackLimit: 16
                                    ).map { "\(day): \($0)" }
                                }
                                attemptFailure = "extra round \(roundIndex + 1): team \(team + 1) has no playable date (\(restrictions.joined(separator: ", ")))"
                                break
                            }
                            continue
                        }
                        let mustPlayNext = nextPlan.map { next in
                            !next.dates.contains {
                                canPlay(
                                    team: team,
                                    day: $0,
                                    gameDays: gameDays,
                                    backToBacks: backToBacks,
                                    allStarBreak: leagueCalendar.allStarBreak,
                                    backToBackLimit: 16
                                )
                            }
                        } ?? false
                        let priority = Double(byeCounts[team]) * 100
                            + Double(plan.dates.count - playableDates.count) * 50
                        candidates.append((team, Double(degree) + priority))
                        if degree == roundsLeft || byeCounts[team] >= 2 || mustPlayNext {
                            mustPlay.insert(team)
                        }
                    }
                    guard !failed else { break }
                    let teamsToPlay = gamesPerConference * 2
                    guard candidates.count >= teamsToPlay,
                          mustPlay.count <= teamsToPlay else {
                        failed = true
                        attemptFailure = "extra round \(roundIndex + 1) \(conferenceName): \(candidates.count) candidates, \(mustPlay.count) mandatory, need \(teamsToPlay)"
                        break
                    }
                    let mandatory = mustPlay
                    for first in group {
                        for second in group where second > first {
                            let sharedDates = plan.dates.filter { date in
                                canPlay(team: first, day: date, gameDays: gameDays, backToBacks: backToBacks, allStarBreak: leagueCalendar.allStarBreak, backToBackLimit: 16)
                                    && canPlay(team: second, day: date, gameDays: gameDays, backToBacks: backToBacks, allStarBreak: leagueCalendar.allStarBreak, backToBackLimit: 16)
                            }
                            edgePreference[first][second] = sharedDates.count
                            edgePreference[second][first] = sharedDates.count
                            if sharedDates.isEmpty {
                                availableGames[first][second] = 0
                                availableGames[second][first] = 0
                            }
                        }
                    }
                    guard let matching = selectMatching(
                        candidates: candidates,
                        mandatory: mandatory,
                        gamesNeeded: gamesPerConference,
                        remainingGames: availableGames,
                        edgePreference: edgePreference,
                        random: &random
                    ) else {
                        failed = true
                        attemptFailure = "extra round \(roundIndex + 1) \(conferenceName): no opponent matching"
                        break
                    }
                    guard matching.count == gamesPerConference else {
                        failed = true
                        attemptFailure = "extra round \(roundIndex + 1) \(conferenceName): matching has \(matching.count) games, need \(gamesPerConference)"
                        break
                    }
                    for (first, second) in matching {
                        let gamesLeft = extraGames[first][second]
                        let firstHomeGames = extraHome[first][second]
                        let firstIsHome = firstHomeGames == gamesLeft
                            || (firstHomeGames > 0 && random.unit() < Double(firstHomeGames) / Double(gamesLeft))
                        let home = firstIsHome ? first : second
                        let away = firstIsHome ? second : first
                        round.append((home, away))
                        playedTeams.insert(first)
                        playedTeams.insert(second)
                    }
                }
                guard !failed else {
                    lastAttemptFailure = attemptFailure
                    continue
                }
                var assignmentFailure: String?
                guard assignRound(
                    round,
                    to: plan,
                    leagueCalendar: leagueCalendar,
                    gameDays: &gameDays,
                    backToBacks: &backToBacks,
                    calendar: &calendar,
                    fixtureID: &fixtureID,
                    backToBackLimit: 16,
                    random: &random,
                    failureReason: &assignmentFailure
                ) else {
                    lastAttemptFailure = "extra round \(roundIndex + 1): \(assignmentFailure ?? "date assignment failed")"
                    continue
                }
                scheduledRound = round
                scheduledTeams = playedTeams
                break
            }
            guard let scheduledRound else {
                failureReason = "extra round \(roundIndex + 1) exhausted 32 attempts: \(lastAttemptFailure)"
                return nil
            }
            for (home, away) in scheduledRound {
                extraGames[home][away] -= 1
                extraGames[away][home] -= 1
                extraHome[home][away] -= 1
            }
            for team in 0..<teamCount where extraGames[team].reduce(0, +) > 0 && !scheduledTeams.contains(team) {
                byeCounts[team] += 1
                if byeCounts[team] > 2 {
                    failureReason = "extra round \(roundIndex + 1): team \(team + 1) exceeded two byes"
                    return nil
                }
            }
        }
        guard extraGames.allSatisfy({ $0.allSatisfy { $0 == 0 } }),
              extraHome.allSatisfy({ $0.allSatisfy { $0 == 0 } }) else {
            failureReason = "unmatched extra opponent games or home/away split"
            return nil
        }

        let preBreakGames = gameDays.map { $0.filter { $0 < leagueCalendar.allStarBreak.lowerBound }.count }
        guard fixtureID == 1_230 else {
            failureReason = "final fixture count \(fixtureID), expected 1230"
            return nil
        }
        guard gameDays.allSatisfy({ $0.count == 82 }) else {
            failureReason = "final team game counts"
            return nil
        }
        guard preBreakGames.allSatisfy({ (52...60).contains($0) }) else {
            failureReason = "final All-Star game distribution"
            return nil
        }
        guard backToBacks.allSatisfy({ $0 <= 16 }) else {
            failureReason = "final back-to-back limit"
            return nil
        }
        return calendar
    }

    private static func makeRoundPlans(
        on dates: [Int],
        gamesPerRound: [Int],
        leagueCalendar: LeagueCalendar,
        random: inout GameRandom
    ) -> [RoundPlan]? {
        let roundCount = gamesPerRound.count
        let difference = dates.count - roundCount * 2
        guard abs(difference) <= roundCount else { return nil }
        var widths = Array(repeating: 2, count: roundCount)
        if difference > 0 {
            for index in (roundCount - difference)..<roundCount {
                widths[index] = 3
            }
        } else if difference < 0 {
            for index in compressedRoundIndices(roundCount: roundCount, dateCount: dates.count) {
                widths[index] = 1
            }
        }

        var cursor = 0
        var plans: [RoundPlan] = []
        for (roundIndex, width) in widths.enumerated() {
            let roundDates = Array(dates[cursor..<(cursor + width)])
            cursor += width
            let gamesInRound = gamesPerRound[roundIndex]
            var gameCounts: [Int]
            switch width {
            case 1:
                gameCounts = [gamesInRound]
            case 2:
                let firstCount = gamesInRound / 2
                let secondCount = gamesInRound - firstCount
                gameCounts = random.next().isMultiple(of: 2)
                    ? [firstCount, secondCount] : [secondCount, firstCount]
                if let openingIndex = roundDates.firstIndex(of: leagueCalendar.openingDay) {
                    gameCounts[openingIndex] = 2
                    gameCounts[1 - openingIndex] = gamesInRound - 2
                }
                if let christmasIndex = roundDates.firstIndex(of: leagueCalendar.christmasDay) {
                    gameCounts[christmasIndex] = 5
                    gameCounts[1 - christmasIndex] = gamesInRound - 5
                }
            case 3:
                gameCounts = Array(repeating: gamesInRound / 3, count: 3)
                for index in 0..<(gamesInRound % 3) {
                    gameCounts[index] += 1
                }
                if let openingIndex = roundDates.firstIndex(of: leagueCalendar.openingDay) {
                    gameCounts[openingIndex] = 2
                    let others = (0..<3).filter { $0 != openingIndex }
                    let remainder = gamesInRound - 2
                    gameCounts[others[0]] = remainder / 2
                    gameCounts[others[1]] = remainder - gameCounts[others[0]]
                }
                if let christmasIndex = roundDates.firstIndex(of: leagueCalendar.christmasDay) {
                    gameCounts[christmasIndex] = 5
                    let others = (0..<3).filter { $0 != christmasIndex }
                    for index in (0..<3).filter({ $0 != christmasIndex }) {
                        gameCounts[index] = (gamesInRound - 5) / 2
                    }
                    gameCounts[others[1]] += gamesInRound - 5 - gameCounts[others[0]] - gameCounts[others[1]]
                }
            default:
                return nil
            }
            guard gameCounts.reduce(0, +) == gamesInRound,
                  gameCounts.allSatisfy({ (2...15).contains($0) }),
                  !roundDates.contains(where: {
                      $0 == leagueCalendar.openingDay && gameCounts[roundDates.firstIndex(of: $0)!] != 2
                          || $0 == leagueCalendar.christmasDay && gameCounts[roundDates.firstIndex(of: $0)!] != 5
                  }) else {
                return nil
            }
            plans.append(RoundPlan(dates: roundDates, gameCounts: gameCounts))
        }
        guard cursor == dates.count else { return nil }
        return plans
    }

    private static func compressedRoundIndices(roundCount: Int, dateCount: Int) -> [Int] {
        let singleDateRounds = max(0, roundCount * 2 - dateCount)
        guard singleDateRounds > 0 else { return [] }
        let firstEligibleRound = singleDateRounds >= 5 ? 0 : min(2, roundCount - singleDateRounds)
        let eligibleRoundCount = min(roundCount - firstEligibleRound, singleDateRounds * 2)
        return (0..<singleDateRounds).map {
            firstEligibleRound
                + Int((Double($0) + 0.5) * Double(eligibleRoundCount) / Double(singleDateRounds))
        }
    }

    private static func assignRound(
        _ games: [(home: Int, away: Int)],
        to plan: RoundPlan,
        leagueCalendar: LeagueCalendar,
        gameDays: inout [[Int]],
        backToBacks: inout [Int],
        calendar: inout [[Fixture]],
        fixtureID: inout Int,
        backToBackLimit: Int,
        random: inout GameRandom,
        failureReason: inout String?
    ) -> Bool {
        guard games.count == plan.gameCounts.reduce(0, +),
              plan.dates.count == plan.gameCounts.count,
              plan.gameCounts.reduce(0, +) == games.count else {
            failureReason = "round game count does not match its date plan"
            return false
        }
        var assignments = Array(repeating: -1, count: games.count)
        if plan.dates.count == 1 {
            for (index, game) in games.enumerated() {
                let day = plan.dates[0]
                if let reason = restConstraintFailure(
                    team: game.home,
                    day: day,
                    gameDays: gameDays,
                    backToBacks: backToBacks,
                    allStarBreak: leagueCalendar.allStarBreak,
                    backToBackLimit: backToBackLimit
                ) {
                    failureReason = "team \(game.home + 1) unavailable on \(day): \(reason)"
                    return false
                }
                if let reason = restConstraintFailure(
                    team: game.away,
                    day: day,
                    gameDays: gameDays,
                    backToBacks: backToBacks,
                    allStarBreak: leagueCalendar.allStarBreak,
                    backToBackLimit: backToBackLimit
                ) {
                    failureReason = "team \(game.away + 1) unavailable on \(day): \(reason)"
                    return false
                }
                assignments[index] = 0
            }
        } else if plan.dates.count == 2 {
            var forcedEarly: [Int] = []
            var forcedLate: [Int] = []
            var optional: [(index: Int, cost: Double, tie: UInt64)] = []
            for (index, game) in games.enumerated() {
                let canEarly = canPlay(team: game.home, day: plan.dates[0], gameDays: gameDays, backToBacks: backToBacks, allStarBreak: leagueCalendar.allStarBreak, backToBackLimit: backToBackLimit)
                    && canPlay(team: game.away, day: plan.dates[0], gameDays: gameDays, backToBacks: backToBacks, allStarBreak: leagueCalendar.allStarBreak, backToBackLimit: backToBackLimit)
                let canLate = canPlay(team: game.home, day: plan.dates[1], gameDays: gameDays, backToBacks: backToBacks, allStarBreak: leagueCalendar.allStarBreak, backToBackLimit: backToBackLimit)
                    && canPlay(team: game.away, day: plan.dates[1], gameDays: gameDays, backToBacks: backToBacks, allStarBreak: leagueCalendar.allStarBreak, backToBackLimit: backToBackLimit)
                guard canEarly || canLate else {
                    failureReason = "game \(index + 1) unavailable on either date \(plan.dates)"
                    return false
                }
                if canEarly && !canLate {
                    forcedEarly.append(index)
                } else if !canEarly && canLate {
                    forcedLate.append(index)
                } else if canEarly && canLate {
                    let earlyCost = (gameDays[game.home].last == plan.dates[0] - 1 ? 100.0 : 0)
                        + (gameDays[game.away].last == plan.dates[0] - 1 ? 100.0 : 0)
                    let lateCost = (gameDays[game.home].last == plan.dates[1] - 1 ? 100.0 : 0)
                        + (gameDays[game.away].last == plan.dates[1] - 1 ? 100.0 : 0)
                    optional.append((index, earlyCost - lateCost, random.next()))
                }
            }
            let minimumEarly = max(2, max(forcedEarly.count, games.count - 15))
            let maximumEarly = min(15, min(forcedEarly.count + optional.count, games.count - 2))
            guard minimumEarly <= maximumEarly else {
                failureReason = "two-date plan has no feasible game split: \(forcedEarly.count) forced early, \(forcedLate.count) forced late, \(optional.count) flexible, feasible \(minimumEarly)...\(maximumEarly)"
                return false
            }
            var requestedEarly = plan.gameCounts[0]
            if let openingIndex = plan.dates.firstIndex(of: leagueCalendar.openingDay) {
                requestedEarly = openingIndex == 0 ? 2 : games.count - 2
            } else if let christmasIndex = plan.dates.firstIndex(of: leagueCalendar.christmasDay) {
                requestedEarly = christmasIndex == 0 ? 5 : games.count - 5
            } else {
                requestedEarly = min(max(requestedEarly, minimumEarly), maximumEarly)
            }
            guard requestedEarly >= minimumEarly,
                  requestedEarly <= maximumEarly,
                  games.count - requestedEarly >= forcedLate.count else {
                failureReason = "two-date plan cannot fit requested game counts"
                return false
            }
            let earlyNeeded = requestedEarly - forcedEarly.count
            optional.sort {
                $0.cost == $1.cost ? $0.tie < $1.tie : $0.cost < $1.cost
            }
            let earlyGames = Set(forcedEarly + optional.prefix(earlyNeeded).map(\.index))
            for index in assignments.indices {
                assignments[index] = earlyGames.contains(index) ? 0 : 1
            }
        } else {
            let allowedDates = games.map { game in
                plan.dates.indices.filter { dateIndex in
                    let day = plan.dates[dateIndex]
                    return canPlay(team: game.home, day: day, gameDays: gameDays, backToBacks: backToBacks, allStarBreak: leagueCalendar.allStarBreak, backToBackLimit: backToBackLimit)
                        && canPlay(team: game.away, day: day, gameDays: gameDays, backToBacks: backToBacks, allStarBreak: leagueCalendar.allStarBreak, backToBackLimit: backToBackLimit)
                }
            }
            guard allowedDates.allSatisfy({ !$0.isEmpty }) else {
                let gameIndex = allowedDates.firstIndex(where: \.isEmpty) ?? 0
                failureReason = "game \(gameIndex + 1) has no date under rest, back-to-back, or All-Star constraints"
                return false
            }
            let order = games.indices.sorted {
                if allowedDates[$0].count != allowedDates[$1].count {
                    return allowedDates[$0].count < allowedDates[$1].count
                }
                return $0 < $1
            }
            var remainingSlots = plan.gameCounts
            func search(_ position: Int) -> Bool {
                guard position < order.count else { return remainingSlots.allSatisfy { $0 == 0 } }
                let gameIndex = order[position]
                let game = games[gameIndex]
                let options = allowedDates[gameIndex].filter { remainingSlots[$0] > 0 }.sorted {
                    let firstDay = plan.dates[$0]
                    let secondDay = plan.dates[$1]
                    let firstCost = (gameDays[game.home].last == firstDay - 1 ? 100 : 0)
                        + (gameDays[game.away].last == firstDay - 1 ? 100 : 0)
                    let secondCost = (gameDays[game.home].last == secondDay - 1 ? 100 : 0)
                        + (gameDays[game.away].last == secondDay - 1 ? 100 : 0)
                    return firstCost == secondCost ? $0 < $1 : firstCost < secondCost
                }
                for dateIndex in options {
                    remainingSlots[dateIndex] -= 1
                    assignments[gameIndex] = dateIndex
                    let feasible = plan.dates.indices.allSatisfy { slot in
                        let available = order.dropFirst(position + 1).filter { allowedDates[$0].contains(slot) }.count
                        return available >= remainingSlots[slot]
                    }
                    if feasible && search(position + 1) { return true }
                    assignments[gameIndex] = -1
                    remainingSlots[dateIndex] += 1
                }
                return false
            }
            guard search(0) else {
                failureReason = "game-to-date matching could not fill the round plan"
                return false
            }
        }

        var projectedBackToBacks = backToBacks
        for (index, game) in games.enumerated() {
            let day = plan.dates[assignments[index]]
            if gameDays[game.home].last == day - 1 {
                projectedBackToBacks[game.home] += 1
            }
            if gameDays[game.away].last == day - 1 {
                projectedBackToBacks[game.away] += 1
            }
            guard projectedBackToBacks[game.home] <= backToBackLimit,
                  projectedBackToBacks[game.away] <= backToBackLimit else {
                failureReason = "back-to-back limit \(backToBackLimit) exceeded"
                return false
            }
        }
        for (index, game) in games.enumerated() {
            let day = plan.dates[assignments[index]]
            if gameDays[game.home].last == day - 1 {
                backToBacks[game.home] += 1
            }
            if gameDays[game.away].last == day - 1 {
                backToBacks[game.away] += 1
            }
            gameDays[game.home].append(day)
            gameDays[game.away].append(day)
            calendar[day].append(Fixture(
                id: fixtureID,
                day: day,
                homeID: game.home + 1,
                awayID: game.away + 1,
                date: leagueCalendar.date(of: day)
            ))
            fixtureID += 1
        }
        return true
    }

    private static func canPlay(
        team: Int,
        day: Int,
        gameDays: [[Int]],
        backToBacks: [Int],
        allStarBreak: ClosedRange<Int>,
        backToBackLimit: Int = 16
    ) -> Bool {
        canPlay(
            playedDays: gameDays[team],
            day: day,
            backToBacks: backToBacks[team],
            allStarBreak: allStarBreak,
            backToBackLimit: backToBackLimit
        )
    }

    private static func restConstraintFailure(
        team: Int,
        day: Int,
        gameDays: [[Int]],
        backToBacks: [Int],
        allStarBreak: ClosedRange<Int>,
        backToBackLimit: Int
    ) -> String? {
        let playedDays = gameDays[team]
        if playedDays.suffix(2).first == day - 2 && playedDays.suffix(2).last == day - 1 {
            return "third consecutive game"
        }
        if playedDays.last == day - 1 && backToBacks[team] >= backToBackLimit {
            return "back-to-back limit \(backToBackLimit)"
        }
        if let lastGame = playedDays.last,
           day - lastGame > 5,
           !spansAllStarBreak(from: lastGame, to: day, breakRange: allStarBreak) {
            return "maximum game gap outside All-Star break"
        }
        return nil
    }

    private static func canPlay(
        playedDays played: [Int],
        day: Int,
        backToBacks: Int,
        allStarBreak: ClosedRange<Int>,
        backToBackLimit: Int = 16
    ) -> Bool {
        guard played.suffix(2).last != day - 1 || played.suffix(2).first != day - 2 else { return false }
        if played.last == day - 1 && backToBacks >= backToBackLimit { return false }
        if let lastGame = played.last,
           day - lastGame > 5,
           !spansAllStarBreak(from: lastGame, to: day, breakRange: allStarBreak) {
            return false
        }
        return true
    }

    private static func spansAllStarBreak(from lastGame: Int, to day: Int, breakRange: ClosedRange<Int>) -> Bool {
        lastGame < breakRange.lowerBound && day > breakRange.upperBound
    }

    private static func selectMatching(
        candidates: [(team: Int, score: Double)],
        mandatory: Set<Int>,
        gamesNeeded: Int,
        remainingGames: [[Int]],
        edgePreference: [[Int]]? = nil,
        random: inout GameRandom
    ) -> [(Int, Int)]? {
        let teams = candidates.map(\.team)
        let candidateSet = Set(teams)
        let scores = Dictionary(uniqueKeysWithValues: candidates.map { ($0.team, $0.score) })
        var edgeOrder = Array(repeating: Array(repeating: UInt64(0), count: remainingGames.count), count: remainingGames.count)
        for first in teams {
            for second in teams where second != first {
                edgeOrder[first][second] = random.next()
            }
        }

        var matching: [(Int, Int)] = []
        func neighbors(of team: Int, among remaining: [Int]) -> [Int] {
            remaining.filter { $0 != team && remainingGames[team][$0] > 0 }
        }
        func orderedNeighbors(_ values: [Int], for team: Int) -> [Int] {
            values.sorted {
                if let edgePreference,
                   edgePreference[team][$0] != edgePreference[team][$1] {
                    return edgePreference[team][$0] > edgePreference[team][$1]
                }
                let firstScore = scores[team, default: 0] + scores[$0, default: 0]
                let secondScore = scores[team, default: 0] + scores[$1, default: 0]
                if firstScore != secondScore { return firstScore > secondScore }
                if edgeOrder[team][$0] != edgeOrder[team][$1] {
                    return edgeOrder[team][$0] < edgeOrder[team][$1]
                }
                return $0 < $1
            }
        }
        func search(_ remaining: [Int], _ required: Set<Int>, _ gamesLeft: Int) -> Bool {
            guard gamesLeft > 0 else { return required.isEmpty }
            guard remaining.count >= gamesLeft * 2, required.count <= gamesLeft * 2 else { return false }

            if !required.isEmpty {
                guard let first = required.min(by: {
                    let firstDegree = neighbors(of: $0, among: remaining).count
                    let secondDegree = neighbors(of: $1, among: remaining).count
                    return firstDegree == secondDegree ? $0 < $1 : firstDegree < secondDegree
                }), remaining.contains(first) else {
                    return false
                }
                for second in orderedNeighbors(neighbors(of: first, among: remaining), for: first) {
                    matching.append((first, second))
                    let next = remaining.filter { $0 != first && $0 != second }
                    if search(next, required.subtracting([first, second]), gamesLeft - 1) { return true }
                    matching.removeLast()
                }
                return false
            }

            guard let first = remaining.min(by: {
                let firstDegree = neighbors(of: $0, among: remaining).count
                let secondDegree = neighbors(of: $1, among: remaining).count
                if firstDegree != secondDegree { return firstDegree < secondDegree }
                if scores[$0, default: 0] != scores[$1, default: 0] {
                    return scores[$0, default: 0] > scores[$1, default: 0]
                }
                return $0 < $1
            }) else {
                return false
            }
            for second in orderedNeighbors(neighbors(of: first, among: remaining), for: first) {
                matching.append((first, second))
                let next = remaining.filter { $0 != first && $0 != second }
                if search(next, required, gamesLeft - 1) { return true }
                matching.removeLast()
            }
            return search(remaining.filter { $0 != first }, required, gamesLeft)
        }

        guard mandatory.isSubset(of: candidateSet) else { return nil }
        return search(teams, mandatory, gamesNeeded) ? matching : nil
    }
}
