import Foundation

public struct LotterySeed: Codable, Equatable, Identifiable, Sendable {
    public let teamID: Int
    public let seed: Int
    public let combinations: Int
    public let firstPickOdds: Double
    public let topFourOdds: Double

    public var id: Int { teamID }
}

public struct LotteryResult: Codable, Equatable, Sendable {
    public let seeds: [LotterySeed]
    public let lotteryPicks: [Int]
    public let firstRoundOrder: [Int]
    public let secondRoundOrder: [Int]

    public var firstFour: [Int] { Array(lotteryPicks.prefix(4)) }
}

struct LotteryOdds: Equatable, Sendable {
    let firstPick: Double
    let topFour: Double
}

enum LotteryRules {
    private static let ticketsBySeed = [140, 140, 140, 125, 105, 90, 75, 60, 45, 30, 20, 15, 10, 5]

    static func draw(
        teams: [Team],
        records: [Int: TeamRecord],
        playoffTeamIDs: Set<Int>,
        random: inout GameRandom
    ) -> LotteryResult? {
        let teamIDs = teams.map(\.id)
        guard teamIDs.count == 30, Set(teamIDs).count == 30,
              playoffTeamIDs.count == 16, playoffTeamIDs.isSubset(of: Set(teamIDs)) else { return nil }
        guard let seeds = preview(teams: teams, records: records, playoffTeamIDs: playoffTeamIDs,
                                  random: &random) else { return nil }
        let preLotteryOrder = seeds.map(\.teamID)
        let combinations = Dictionary(uniqueKeysWithValues: seeds.map { ($0.teamID, $0.combinations) })

        var remaining = preLotteryOrder
        var firstFour: [Int] = []
        for _ in 0..<4 {
            let total = remaining.reduce(0) { $0 + combinations[$1, default: 0] }
            var ticket = Season.randomInt(1...total, random: &random)
            let selected = remaining.first { teamID in
                ticket -= combinations[teamID, default: 0]
                return ticket <= 0
            }!
            firstFour.append(selected)
            remaining.removeAll { $0 == selected }
        }
        let lotteryPicks = firstFour + preLotteryOrder.filter { !firstFour.contains($0) }
        let playoffOrder = recordOrder(Array(playoffTeamIDs), records: records, random: &random)
        let firstRoundOrder = lotteryPicks + playoffOrder
        let secondRoundOrder = recordOrder(teamIDs, records: records, random: &random)
        guard firstRoundOrder.count == 30, secondRoundOrder.count == 30 else { return nil }
        return LotteryResult(
            seeds: seeds,
            lotteryPicks: lotteryPicks,
            firstRoundOrder: firstRoundOrder,
            secondRoundOrder: secondRoundOrder
        )
    }

    static func odds(for combinations: [Int]) -> [LotteryOdds] {
        guard !combinations.isEmpty else { return [] }
        let total = combinations.reduce(0, +)
        guard total > 0 else { return Array(repeating: LotteryOdds(firstPick: 0, topFour: 0), count: combinations.count) }
        let firstPick = combinations.map { Double($0) / Double(total) * 100 }
        var topFour = Array(repeating: 0.0, count: combinations.count)
        var states: [UInt16: Double] = [0: 1]

        for depth in 0..<min(4, combinations.count) {
            var nextStates: [UInt16: Double] = [:]
            for mask in states.keys.sorted() {
                guard let probability = states[mask] else { continue }
                let remainingTotal = combinations.indices.reduce(0) { sum, index in
                    mask & (UInt16(1) << index) == 0 ? sum + combinations[index] : sum
                }
                guard remainingTotal > 0 else { continue }
                for index in combinations.indices where mask & (UInt16(1) << index) == 0 {
                    let nextProbability = probability * Double(combinations[index]) / Double(remainingTotal)
                    topFour[index] += nextProbability
                    if depth == min(4, combinations.count) - 1 {
                        continue
                    } else {
                        let nextMask = mask | (UInt16(1) << index)
                        nextStates[nextMask, default: 0] += nextProbability
                    }
                }
            }
            states = nextStates
        }
        return combinations.indices.map {
            LotteryOdds(firstPick: firstPick[$0].isFinite ? firstPick[$0] : 0, topFour: topFour[$0] * 100)
        }
    }

    static func preview(
        teams: [Team],
        records: [Int: TeamRecord],
        playoffTeamIDs: Set<Int>,
        random: inout GameRandom
    ) -> [LotterySeed]? {
        let teamIDs = teams.map(\.id)
        let lotteryTeamIDs = teamIDs.filter { !playoffTeamIDs.contains($0) }
        guard teamIDs.count == 30, Set(teamIDs).count == 30,
              lotteryTeamIDs.count == 14, playoffTeamIDs.count == 16,
              playoffTeamIDs.isSubset(of: Set(teamIDs)) else { return nil }
        let order = recordOrder(lotteryTeamIDs, records: records, random: &random)
        let combinations = pooledCombinations(for: order, records: records, random: &random)
        let odds = self.odds(for: order.map { combinations[$0, default: 0] })
        return order.enumerated().map { index, teamID in
            LotterySeed(
                teamID: teamID,
                seed: index + 1,
                combinations: combinations[teamID, default: 0],
                firstPickOdds: odds[index].firstPick,
                topFourOdds: odds[index].topFour
            )
        }
    }

    private static func pooledCombinations(
        for order: [Int],
        records: [Int: TeamRecord],
        random: inout GameRandom
    ) -> [Int: Int] {
        var combinations: [Int: Int] = [:]
        var start = 0
        while start < order.count {
            var end = start + 1
            while end < order.count, tied(order[start], order[end], records: records) {
                end += 1
            }
            var tiedTeams = Array(order[start..<end])
            shuffle(&tiedTeams, random: &random)
            let pooled = ticketsBySeed[start..<end].reduce(0, +)
            let each = pooled / tiedTeams.count
            let remainder = pooled % tiedTeams.count
            for (index, teamID) in tiedTeams.enumerated() {
                combinations[teamID] = each + (index < remainder ? 1 : 0)
            }
            start = end
        }
        return combinations
    }

    private static func recordOrder(
        _ teamIDs: [Int],
        records: [Int: TeamRecord],
        random: inout GameRandom
    ) -> [Int] {
        let sorted = teamIDs.sorted { lhs, rhs in
            let left = records[lhs] ?? TeamRecord(teamID: lhs)
            let right = records[rhs] ?? TeamRecord(teamID: rhs)
            if left.winRate != right.winRate { return left.winRate < right.winRate }
            if left.wins != right.wins { return left.wins < right.wins }
            if left.losses != right.losses { return left.losses > right.losses }
            return lhs < rhs
        }
        var result: [Int] = []
        var start = 0
        while start < sorted.count {
            var end = start + 1
            while end < sorted.count, tied(sorted[start], sorted[end], records: records) {
                end += 1
            }
            var group = Array(sorted[start..<end])
            shuffle(&group, random: &random)
            result.append(contentsOf: group)
            start = end
        }
        return result
    }

    private static func tied(_ lhs: Int, _ rhs: Int, records: [Int: TeamRecord]) -> Bool {
        let left = records[lhs] ?? TeamRecord(teamID: lhs)
        let right = records[rhs] ?? TeamRecord(teamID: rhs)
        return left.wins == right.wins && left.losses == right.losses
    }

    private static func shuffle(_ values: inout [Int], random: inout GameRandom) {
        guard values.count > 1 else { return }
        for index in stride(from: values.count - 1, through: 1, by: -1) {
            values.swapAt(index, Season.randomInt(0...index, random: &random))
        }
    }
}
