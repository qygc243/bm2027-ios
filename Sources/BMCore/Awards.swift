import Foundation

public enum SeasonAwardCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case mvp
    case defense
    case rookie
    case sixthMan
    case coach

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .mvp: return "MVP"
        case .defense: return "最佳防守"
        case .rookie: return "最佳新秀"
        case .sixthMan: return "最佳第六人"
        case .coach: return "最佳教练"
        }
    }

    public var seedLimit: Int? {
        switch self {
        case .mvp: return 4
        case .defense: return 8
        case .rookie, .sixthMan, .coach: return nil
        }
    }

    public var valueLabel: String {
        switch self {
        case .defense: return "防守值"
        case .coach: return "胜场差"
        default: return "效率"
        }
    }
}

public enum SeasonLeaderCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case points, rebounds, assists, steals, blocks, threePointers

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .points: return "得分"
        case .rebounds: return "篮板"
        case .assists: return "助攻"
        case .steals: return "抢断"
        case .blocks: return "盖帽"
        case .threePointers: return "三分"
        }
    }

    public var honorTitle: String {
        switch self {
        case .points: return "得分王"
        case .rebounds: return "篮板王"
        case .assists: return "助攻王"
        case .steals: return "抢断王"
        case .blocks: return "盖帽王"
        case .threePointers: return "三分王"
        }
    }
}

public enum AwardCalculations {
    public static func gamesThreshold(gamesPlayed: Int) -> Int {
        Int(ceil(60 * Double(max(0, gamesPlayed)) / 82))
    }

    public static func efficiency(totals: PlayerSeasonTotals, wins: Int) -> Double {
        guard totals.games > 0 else { return 0 }
        let positive = 3 * totals.threeMade
            + 2 * (totals.insideMade + totals.midMade)
            + totals.freeThrowsMade
            + totals.steals
            + totals.assists
            + totals.blocks
            + totals.rebounds
            + 5 * wins
        let missed = (totals.attempted - totals.made)
            + (totals.freeThrowsAttempted - totals.freeThrowsMade)
            + totals.fouls
        return (Double(positive - missed) * 0.98 / Double(totals.games)) - 5
    }

    public static func defense(totals: PlayerSeasonTotals, wins: Int, slot: Int) -> Double {
        guard totals.games > 0 else { return 0 }
        let boundedSlot = min(14, max(1, slot))
        let numerator = Double(totals.rebounds) * Double(15 - boundedSlot) * 0.1
            + 4 * Double(totals.blocks)
            + 5 * Double(totals.steals)
            + Double(wins)
        return numerator / Double(totals.games)
    }

    public static func coachExpectedWins(rank: Int) -> Double {
        let boundedRank = min(30, max(1, rank))
        return 82 * (0.2 + 0.6 * (1 - Double(boundedRank - 1) / 29))
    }

    public static func preseasonStrength(teams: [Team], players: [Player]) -> [Int: Double] {
        Dictionary(uniqueKeysWithValues: teams.map { team in
        let topPlayers = players.filter { $0.teamID == team.id && !$0.retired }
                .sorted {
                    if $0.rating != $1.rating { return $0.rating > $1.rating }
                    return $0.id < $1.id
                }
                .prefix(8)
            let strength = topPlayers.isEmpty
                ? 0
                : Double(topPlayers.reduce(0) { $0 + $1.rating }) / Double(topPlayers.count)
            return (team.id, strength)
        })
    }
}

public struct AwardRaceEntry: Equatable, Identifiable, Sendable {
    public let playerID: Int
    public let teamID: Int
    public let seed: Int
    public let value: Double
    public let totals: PlayerSeasonTotals
    public let exclusionReason: String?

    public var id: Int { playerID }
}

public struct AwardCoachRaceEntry: Equatable, Identifiable, Sendable {
    public let coachID: Int
    public let teamID: Int
    public let coachName: String
    public let teamName: String
    public let wins: Int
    public let expectedWins: Double
    public let score: Double

    public var id: Int { coachID }
}

public struct AwardRace: Sendable {
    public let category: SeasonAwardCategory
    public let gamesPlayed: Int
    public let requiredGames: Int
    public let players: [AwardRaceEntry]
    public let coaches: [AwardCoachRaceEntry]
}

public enum AwardSelectionGroup: String, Codable, CaseIterable, Equatable, Sendable {
    case guardPosition = "G"
    case forward = "F"
    case center = "C"

    public var title: String {
        switch self {
        case .guardPosition: return "后卫"
        case .forward: return "前锋"
        case .center: return "中锋"
        }
    }

    public var positions: [Position] {
        switch self {
        case .guardPosition: return [.pointGuard, .shootingGuard]
        case .forward: return [.smallForward, .powerForward]
        case .center: return [.center]
        }
    }

    public static let rosterOrder: [Self] = [
        .guardPosition, .guardPosition, .forward, .forward, .center
    ]
}

public struct SeasonAwardPlayer: Codable, Equatable, Identifiable, Sendable {
    public let playerID: Int
    public let name: String
    public let teamID: Int
    public let teamName: String
    public let position: Position
    public internal(set) var selectionGroup: AwardSelectionGroup? = nil
    public let seed: Int?
    public let value: Double
    public let totals: PlayerSeasonTotals

    public var id: Int { playerID }
}

public struct SeasonAwardCoach: Codable, Equatable, Identifiable, Sendable {
    public let coachID: Int
    public let name: String
    public let teamID: Int
    public let teamName: String
    public let wins: Int
    public let expectedWins: Double
    public let score: Double

    public var id: Int { coachID }
}

public struct SeasonLeader: Codable, Equatable, Identifiable, Sendable {
    public let category: SeasonLeaderCategory
    public let player: SeasonAwardPlayer
    public let perGame: Double

    public var id: String { category.rawValue }
}

public struct SeasonAwards: Codable, Equatable, Sendable {
    public let mvp: SeasonAwardPlayer?
    public let defense: SeasonAwardPlayer?
    public let rookie: SeasonAwardPlayer?
    public let sixthMan: SeasonAwardPlayer?
    public let coach: SeasonAwardCoach?
    public let fmvp: SeasonAwardPlayer?
    public let allLeagueTeams: [[SeasonAwardPlayer]]
    public let allDefenseTeams: [[SeasonAwardPlayer]]
    public let leaders: [SeasonLeader]
    public let bestRecordTeamID: Int?
}

public struct SeasonTeamSummary: Codable, Equatable, Identifiable, Sendable {
    public let teamID: Int
    public let teamCode: String
    public let teamName: String
    public let conference: Conference
    public let seed: Int
    public let wins: Int
    public let losses: Int
    public let playoffResult: String

    public var id: Int { teamID }
}

public struct SeasonAwardRecognition: Codable, Equatable, Identifiable, Sendable {
    public let title: String
    public let player: SeasonAwardPlayer?
    public let coach: SeasonAwardCoach?

    public var id: String { title + (player.map { "-\($0.playerID)" } ?? coach.map { "-\($0.coachID)" } ?? "") }
}

public struct SeasonExpiringPlayer: Codable, Equatable, Identifiable, Sendable {
    public let playerID: Int
    public let name: String
    public let position: Position
    public let age: Int
    public let rating: Int
    public let salary: Int

    public var id: Int { playerID }
}

public struct SeasonSummary: Codable, Equatable, Sendable {
    public let startYear: Int
    public let championID: Int
    public let runnerUpID: Int
    public let championWins: Int
    public let runnerUpWins: Int
    public let awards: SeasonAwards
    public let allTeams: [SeasonTeamSummary]
    public let leaders: [SeasonLeader]
    public let userTeamID: Int
    public let userTeam: SeasonTeamSummary?
    public let userTeamLeaders: [SeasonLeader]
    public let userTeamAwards: [SeasonAwardRecognition]
    public let expiringPlayers: [SeasonExpiringPlayer]
}

private struct PlayerAwardAggregate {
    var lines: [PlayerLine] = []
    var wins = 0
}

private struct TeamPlayerAggregate {
    var lines: [PlayerLine] = []
    var wins = 0
}

public extension Season {
    func awardRace(for category: SeasonAwardCategory) -> AwardRace {
        let gamesPlayed = records.values.map { $0.wins + $0.losses }.max() ?? 0
        let requiredGames = AwardCalculations.gamesThreshold(gamesPlayed: gamesPlayed)
        if category == .coach {
            return AwardRace(
                category: category,
                gamesPlayed: gamesPlayed,
                requiredGames: requiredGames,
                players: [],
                coaches: Array(coachRaceEntries().prefix(10))
            )
        }

        let seeds = seasonSeeds()
        let slots = defensiveSlots()
        let stats = playerAggregates(in: results)
        let candidates = players.compactMap { player -> AwardRaceEntry? in
            guard !player.retired, team(player.teamID) != nil,
                  let aggregate = stats[player.id] else { return nil }
            let totals = PlayerSeasonTotals(lines: aggregate.lines)
            guard totals.games > 0, totals.games >= requiredGames else { return nil }
            if category == .rookie && player.yearsLeague != 0 { return nil }
            if category == .sixthMan
                && Double(totals.starts) * 100 / Double(totals.games) > 30 { return nil }
            let value: Double
            switch category {
            case .mvp, .rookie, .sixthMan:
                value = AwardCalculations.efficiency(totals: totals, wins: aggregate.wins)
            case .defense:
                value = AwardCalculations.defense(
                    totals: totals,
                    wins: aggregate.wins,
                    slot: slots[player.id] ?? 14
                )
            case .coach:
                return nil
            }
            let seed = seeds[player.teamID] ?? 30
            let reason: String?
            if let limit = category.seedLimit, seed > limit {
                let conference = team(player.teamID)?.conference == .east ? "东部" : "西部"
                reason = "\(team(player.teamID)?.name ?? "球队") \(conference)第 \(seed)，球队需进分区前 \(limit)"
            } else {
                reason = nil
            }
            return AwardRaceEntry(
                playerID: player.id,
                teamID: player.teamID,
                seed: seed,
                value: value,
                totals: totals,
                exclusionReason: reason
            )
        }
        .sorted(by: raceOrder)

        let included = candidates.filter { $0.exclusionReason == nil }
        var rows = Array(included.prefix(10))
        if included.count >= 10 {
            let threshold = included[9].value
            let excluded = candidates.filter {
                $0.exclusionReason != nil && $0.value > threshold
            }
            rows.append(contentsOf: excluded.prefix(3))
        }
        return AwardRace(
            category: category,
            gamesPlayed: gamesPlayed,
            requiredGames: requiredGames,
            players: rows,
            coaches: []
        )
    }

    mutating func finalizeAwardsIfNeeded() {
        guard let championID = postseason?.championID else { return }
        if awards == nil {
            awards = calculateSeasonAwards(championID: championID)
        }
        if !awardsHonorsApplied, let awards {
            applyHonors(awards, championID: championID)
            awardsHonorsApplied = true
        }
        if summary == nil, let awards {
            summary = makeSeasonSummary(awards, championID: championID)
        }
        processSeasonEndTransitions()
    }

    private func calculateSeasonAwards(championID: Int) -> SeasonAwards {
        let threshold = AwardCalculations.gamesThreshold(
            gamesPlayed: records.values.map { $0.wins + $0.losses }.max() ?? 0
        )
        let seeds = seasonSeeds()
        let slots = defensiveSlots()
        let playerStats = playerAggregates(in: results)
        let entries = players.compactMap { player -> (Player, PlayerSeasonTotals, Int)? in
            guard !player.retired, team(player.teamID) != nil,
                  let aggregate = playerStats[player.id] else { return nil }
            let totals = PlayerSeasonTotals(lines: aggregate.lines)
            guard totals.games >= max(1, threshold) else { return nil }
            return (player, totals, aggregate.wins)
        }

        func value(for category: SeasonAwardCategory, player: Player, totals: PlayerSeasonTotals, wins: Int) -> Double {
            switch category {
            case .defense:
                AwardCalculations.defense(totals: totals, wins: wins, slot: slots[player.id] ?? 14)
            case .mvp, .rookie, .sixthMan:
                AwardCalculations.efficiency(totals: totals, wins: wins)
            case .coach:
                0
            }
        }

        func winner(_ category: SeasonAwardCategory) -> SeasonAwardPlayer? {
            entries.filter { player, totals, _ in
                if category == .rookie && player.yearsLeague != 0 { return false }
                if category == .sixthMan
                    && Double(totals.starts) * 100 / Double(totals.games) > 30 { return false }
                if let limit = category.seedLimit, (seeds[player.teamID] ?? 30) > limit { return false }
                return true
            }
            .map { player, totals, wins in
                makeAwardPlayer(
                    player: player,
                    totals: totals,
                    value: value(for: category, player: player, totals: totals, wins: wins),
                    teamID: player.teamID,
                    seed: seeds[player.teamID]
                )
            }
            .sorted(by: awardPlayerOrder)
            .first
        }

        let coachWinner = coachRaceEntries().first.map {
            SeasonAwardCoach(
                coachID: $0.coachID,
                name: $0.coachName,
                teamID: $0.teamID,
                teamName: $0.teamName,
                wins: $0.wins,
                expectedWins: $0.expectedWins,
                score: $0.score
            )
        }
        let allLeague = makeAllTeams(entries: entries, category: .mvp, seeds: seeds, slots: slots)
        let allDefense = makeAllTeams(entries: entries, category: .defense, seeds: seeds, slots: slots)
        let leaders = makeLeaders(entries: entries, seeds: seeds)
        let bestRecord = teams.compactMap { team -> TeamRecord? in records[team.id] }
            .sorted {
                if $0.winRate != $1.winRate { return $0.winRate > $1.winRate }
                if $0.wins != $1.wins { return $0.wins > $1.wins }
                return $0.teamID < $1.teamID
            }
            .first?.teamID
        let fmvp = finalsMVP(championID: championID, seeds: seeds)

        return SeasonAwards(
            mvp: winner(.mvp),
            defense: winner(.defense),
            rookie: winner(.rookie),
            sixthMan: winner(.sixthMan),
            coach: coachWinner,
            fmvp: fmvp,
            allLeagueTeams: allLeague,
            allDefenseTeams: allDefense,
            leaders: leaders,
            bestRecordTeamID: bestRecord
        )
    }

    private func makeSeasonSummary(_ awards: SeasonAwards, championID: Int) -> SeasonSummary {
        let finals = allPostseasonSeries().first { $0.series.round == .finals }
        let runnerUpID = finals.map {
            $0.series.higherSeedTeamID == championID
                ? $0.series.lowerSeedTeamID : $0.series.higherSeedTeamID
        } ?? 0
        let championWins = finals?.wins(for: championID) ?? 0
        let runnerUpWins = finals?.wins(for: runnerUpID) ?? 0
        let seeds = seasonSeeds()
        let teamSummaries = teams.map { team in
            let record = records[team.id] ?? TeamRecord(teamID: team.id)
            return SeasonTeamSummary(
                teamID: team.id,
                teamCode: team.code,
                teamName: team.name,
                conference: team.conference,
                seed: seeds[team.id] ?? 0,
                wins: record.wins,
                losses: record.losses,
                playoffResult: playoffResultText(for: team.id)
            )
        }
        let userTeam = teamSummaries.first { $0.teamID == userTeamID }
        let userAwards = recognitions(for: userTeamID, awards: awards)
        let userTeamLeaders = teamLeaders(userTeamID, seeds: seeds)
        let expiring = roster(userTeamID).filter { $0.contractYears <= 1 }
            .sorted {
                if $0.position != $1.position { return $0.position.rawValue < $1.position.rawValue }
                if $0.salary != $1.salary { return $0.salary > $1.salary }
                return $0.id < $1.id
            }
            .map {
                SeasonExpiringPlayer(
                    playerID: $0.id,
                    name: $0.name,
                    position: $0.position,
                    age: $0.age,
                    rating: $0.rating,
                    salary: $0.salary
                )
            }

        return SeasonSummary(
            startYear: leagueCalendar.startYear,
            championID: championID,
            runnerUpID: runnerUpID,
            championWins: championWins,
            runnerUpWins: runnerUpWins,
            awards: awards,
            allTeams: teamSummaries.sorted { $0.teamID < $1.teamID },
            leaders: awards.leaders,
            userTeamID: userTeamID,
            userTeam: userTeam,
            userTeamLeaders: userTeamLeaders,
            userTeamAwards: userAwards,
            expiringPlayers: expiring
        )
    }

    private func recognitions(for teamID: Int, awards: SeasonAwards) -> [SeasonAwardRecognition] {
        var values: [SeasonAwardRecognition] = []
        let playerAwards: [(String, SeasonAwardPlayer?)] = [
            ("MVP", awards.mvp),
            ("最佳防守", awards.defense),
            ("最佳新秀", awards.rookie),
            ("最佳第六人", awards.sixthMan),
            ("FMVP", awards.fmvp)
        ]
        values.append(contentsOf: playerAwards.compactMap { title, player in
            guard let player, player.teamID == teamID else { return nil }
            return SeasonAwardRecognition(title: title, player: player, coach: nil)
        })
        if let coach = awards.coach, coach.teamID == teamID {
            values.append(SeasonAwardRecognition(title: "最佳教练", player: nil, coach: coach))
        }
        for (index, title) in ["一阵", "二阵", "三阵"].enumerated() {
            values.append(contentsOf: (awards.allLeagueTeams.indices.contains(index) ? awards.allLeagueTeams[index] : [])
                .filter { $0.teamID == teamID }
                .map { SeasonAwardRecognition(title: "最佳阵容\(title)", player: $0, coach: nil) })
            values.append(contentsOf: (awards.allDefenseTeams.indices.contains(index) ? awards.allDefenseTeams[index] : [])
                .filter { $0.teamID == teamID }
                .map { SeasonAwardRecognition(title: "最佳防守阵容\(title)", player: $0, coach: nil) })
        }
        values.append(contentsOf: awards.leaders.filter { $0.player.teamID == teamID }.map {
            SeasonAwardRecognition(title: $0.category.honorTitle, player: $0.player, coach: nil)
        })
        return values
    }

    private func playoffResultText(for teamID: Int) -> String {
        let series = allPostseasonSeries()
            .filter { $0.series.higherSeedTeamID == teamID || $0.series.lowerSeedTeamID == teamID }
            .sorted {
                if $0.series.round != $1.series.round {
                    return $0.series.round.dayOffset < $1.series.round.dayOffset
                }
                return $0.series.slot < $1.series.slot
            }
        if !series.isEmpty {
            let outcomes = series.map { view in
                let opponentID = view.series.higherSeedTeamID == teamID
                    ? view.series.lowerSeedTeamID : view.series.higherSeedTeamID
                let won = view.winnerID == teamID
                let score = "\(view.wins(for: teamID))–\(view.wins(for: opponentID))"
                return "\(view.series.round.title) \(score) \(won ? "胜" : "负") \(team(opponentID)?.name ?? "对手")"
            }
            if postseason?.championID == teamID { return outcomes.joined(separator: " · ") + " · 总冠军" }
            return outcomes.joined(separator: " · ")
        }
        let initialSeed = postseason?.initialSeed(of: teamID)
        guard let initialSeed else { return "未进季后赛" }
        return initialSeed > 6 ? "附加赛出局" : "未进季后赛"
    }

    private func teamLeaders(_ teamID: Int, seeds: [Int: Int]) -> [SeasonLeader] {
        var aggregates: [Int: TeamPlayerAggregate] = [:]
        for result in results {
            let box: BoxScore
            if result.home.teamID == teamID {
                box = result.home
            } else if result.away.teamID == teamID {
                box = result.away
            } else {
                continue
            }
            for line in box.players where line.minutes > 0 {
                aggregates[line.playerID, default: TeamPlayerAggregate()].lines.append(line)
                if result.winnerID == teamID { aggregates[line.playerID]?.wins += 1 }
            }
        }
        return SeasonLeaderCategory.allCases.compactMap { category in
            let leaders = aggregates.compactMap { playerID, aggregate -> SeasonLeader? in
                guard let player = players.first(where: { $0.id == playerID && !$0.retired }) else { return nil }
                let totals = PlayerSeasonTotals(lines: aggregate.lines)
                guard totals.games > 0 else { return nil }
                let value = leaderValue(category, totals: totals)
                let snapshot = makeAwardPlayer(
                    player: player,
                    totals: totals,
                    value: value,
                    teamID: teamID,
                    seed: seeds[teamID]
                )
                return SeasonLeader(category: category, player: snapshot, perGame: value)
            }
            return leaders.sorted {
                if $0.perGame != $1.perGame { return $0.perGame > $1.perGame }
                return $0.player.playerID < $1.player.playerID
            }.first
        }
    }

    private func makeLeaders(
        entries: [(Player, PlayerSeasonTotals, Int)],
        seeds: [Int: Int]
    ) -> [SeasonLeader] {
        SeasonLeaderCategory.allCases.compactMap { category in
            entries.map { player, totals, _ in
                let value = leaderValue(category, totals: totals)
                return SeasonLeader(
                    category: category,
                    player: makeAwardPlayer(
                        player: player,
                        totals: totals,
                        value: value,
                        teamID: player.teamID,
                        seed: seeds[player.teamID]
                    ),
                    perGame: value
                )
            }
            .sorted {
                if $0.perGame != $1.perGame { return $0.perGame > $1.perGame }
                return $0.player.playerID < $1.player.playerID
            }
            .first
        }
    }

    private func leaderValue(_ category: SeasonLeaderCategory, totals: PlayerSeasonTotals) -> Double {
        guard totals.games > 0 else { return 0 }
        let total: Int
        switch category {
        case .points: total = totals.points
        case .rebounds: total = totals.rebounds
        case .assists: total = totals.assists
        case .steals: total = totals.steals
        case .blocks: total = totals.blocks
        case .threePointers: total = totals.threeMade
        }
        return Double(total) / Double(totals.games)
    }

    private func finalsMVP(championID: Int, seeds: [Int: Int]) -> SeasonAwardPlayer? {
        guard let finals = allPostseasonSeries().first(where: { $0.series.round == .finals }) else { return nil }
        let finalsResults = finals.games.compactMap(\.result)
        let aggregates = playerAggregates(in: finalsResults)
        return players.compactMap { player -> SeasonAwardPlayer? in
            guard !player.retired, player.teamID == championID,
                  let aggregate = aggregates[player.id] else { return nil }
            let totals = PlayerSeasonTotals(lines: aggregate.lines)
            guard totals.games > 0 else { return nil }
            return makeAwardPlayer(
                player: player,
                totals: totals,
                value: AwardCalculations.efficiency(totals: totals, wins: aggregate.wins),
                teamID: championID,
                seed: seeds[championID]
            )
        }
        .sorted(by: awardPlayerOrder)
        .first
    }

    private func makeAllTeams(
        entries: [(Player, PlayerSeasonTotals, Int)],
        category: SeasonAwardCategory,
        seeds: [Int: Int],
        slots: [Int: Int]
    ) -> [[SeasonAwardPlayer]] {
        let candidates = entries.map { player, totals, wins in
            makeAwardPlayer(
                player: player,
                totals: totals,
                value: category == .defense
                    ? AwardCalculations.defense(totals: totals, wins: wins, slot: slots[player.id] ?? 14)
                    : AwardCalculations.efficiency(totals: totals, wins: wins),
                teamID: player.teamID,
                seed: seeds[player.teamID]
            )
        }
        .sorted(by: awardPlayerOrder)

        var available = candidates
        var teams: [[SeasonAwardPlayer]] = []
        for _ in 0..<3 {
            var selected: [SeasonAwardPlayer] = []
            for (group, count) in [
                (AwardSelectionGroup.guardPosition, 2),
                (.forward, 2),
                (.center, 1)
            ] {
                for var player in available.filter({ group.positions.contains($0.position) }).prefix(count) {
                    player.selectionGroup = group
                    selected.append(player)
                }
            }
            let selectedIDs = Set(selected.map(\.playerID))
            teams.append(selected)
            available.removeAll { selectedIDs.contains($0.playerID) }
        }
        return teams
    }

    private func coachRaceEntries() -> [AwardCoachRaceEntry] {
        let ranked = teams.sorted {
            let left = preseasonStrength[$0.id] ?? 0
            let right = preseasonStrength[$1.id] ?? 0
            if left != right { return left > right }
            return $0.id < $1.id
        }
        let rankByTeam = Dictionary(uniqueKeysWithValues: ranked.enumerated().map { ($0.element.id, $0.offset + 1) })
        return teams.compactMap { team in
            guard let coach = coach(of: team.id), let record = records[team.id] else { return nil }
            let expected = AwardCalculations.coachExpectedWins(rank: rankByTeam[team.id] ?? 30)
            return AwardCoachRaceEntry(
                coachID: coach.id,
                teamID: team.id,
                coachName: coach.name,
                teamName: team.name,
                wins: record.wins,
                expectedWins: expected,
                score: Double(record.wins) - expected
            )
        }
        .sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            let leftRate = records[$0.teamID]?.winRate ?? 0
            let rightRate = records[$1.teamID]?.winRate ?? 0
            if leftRate != rightRate { return leftRate > rightRate }
            return $0.teamID < $1.teamID
        }
    }

    private func seasonSeeds() -> [Int: Int] {
        Dictionary(uniqueKeysWithValues: [Conference.east, .west].flatMap { conference in
            standings(conference).enumerated().map { ($0.element.teamID, $0.offset + 1) }
        })
    }

    private func defensiveSlots() -> [Int: Int] {
        var values: [Int: Int] = [:]
        for team in teams {
            let slots = rotation(team.id)
            let ids = Set(slots.map(\.playerID))
            for slot in slots {
                values[slot.playerID] = slot.starter
                    ? slot.position.rawValue
                    : 5 + slot.position.rawValue
            }
            var next = 11
            for player in roster(team.id) where !ids.contains(player.id) {
                values[player.id] = next
                next += 1
            }
        }
        return values.mapValues { min(14, $0) }
    }

    private func playerAggregates(in results: [GameResult]) -> [Int: PlayerAwardAggregate] {
        var values: [Int: PlayerAwardAggregate] = [:]
        for result in results {
            for box in [result.home, result.away] {
                for line in box.players where line.minutes > 0 {
                    values[line.playerID, default: PlayerAwardAggregate()].lines.append(line)
                    if result.winnerID == box.teamID { values[line.playerID]?.wins += 1 }
                }
            }
        }
        return values
    }

    private func makeAwardPlayer(
        player: Player,
        totals: PlayerSeasonTotals,
        value: Double,
        teamID: Int,
        seed: Int?
    ) -> SeasonAwardPlayer {
        SeasonAwardPlayer(
            playerID: player.id,
            name: player.name,
            teamID: teamID,
            teamName: team(teamID)?.name ?? "自由球员",
            position: player.position,
            seed: seed,
            value: value,
            totals: totals
        )
    }

    private mutating func applyHonors(_ awards: SeasonAwards, championID: Int) {
        func update(_ playerID: Int, _ body: (inout PlayerHonors) -> Void) {
            guard let index = players.firstIndex(where: { $0.id == playerID && !$0.retired }) else { return }
            var honors = players[index].honors
            body(&honors)
            players[index].honors = honors
        }

        if let player = awards.mvp { update(player.playerID) { $0.mvps += 1 } }
        if let player = awards.defense { update(player.playerID) { $0.dpoy += 1 } }
        if let player = awards.rookie { update(player.playerID) { $0.bestRookie += 1 } }
        if let player = awards.sixthMan { update(player.playerID) { $0.sixmans += 1 } }
        if let player = awards.fmvp { update(player.playerID) { $0.fmvps += 1 } }
        for player in players where player.teamID == championID && !player.retired {
            update(player.id) { $0.rings += 1 }
        }
        let allTeamKeys: [WritableKeyPath<PlayerHonors, Int>] = [
            \.allTeam1, \.allTeam2, \.allTeam3
        ]
        let defenseKeys: [WritableKeyPath<PlayerHonors, Int>] = [
            \.defTeam1, \.defTeam2, \.defTeam3
        ]
        for (index, team) in awards.allLeagueTeams.enumerated() where allTeamKeys.indices.contains(index) {
            for player in team { update(player.playerID) { $0[keyPath: allTeamKeys[index]] += 1 } }
        }
        for (index, team) in awards.allDefenseTeams.enumerated() where defenseKeys.indices.contains(index) {
            for player in team { update(player.playerID) { $0[keyPath: defenseKeys[index]] += 1 } }
        }
        for leader in awards.leaders {
            update(leader.player.playerID) {
                switch leader.category {
                case .points: $0.bestScorers += 1
                case .rebounds: $0.bestRebounders += 1
                case .assists: $0.bestPassers += 1
                case .steals: $0.bestStealers += 1
                case .blocks: $0.bestBlockers += 1
                case .threePointers: $0.best3ptsers += 1
                }
            }
        }
    }
}

private func raceOrder(_ lhs: AwardRaceEntry, _ rhs: AwardRaceEntry) -> Bool {
    if lhs.value != rhs.value { return lhs.value > rhs.value }
    return lhs.playerID < rhs.playerID
}

private func awardPlayerOrder(_ lhs: SeasonAwardPlayer, _ rhs: SeasonAwardPlayer) -> Bool {
    if lhs.value != rhs.value { return lhs.value > rhs.value }
    return lhs.playerID < rhs.playerID
}
