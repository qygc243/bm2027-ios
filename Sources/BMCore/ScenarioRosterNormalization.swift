import Foundation

enum RosterNormalization {
    static let rosterFloor = 12

    static func normalized(_ roster: Roster, scenarioID: String) -> Roster {
        let teamIDs = roster.teams.map(\.id)
        var players = uniquePlayers(roster.players)
        trimOversizedRosters(&players, teamIDs: teamIDs, exempt: nil)
        fillShortRosters(&players, teamIDs: teamIDs, allowLegends: scenarioID == "alltime")
        assignMissingContracts(&players)
        if scenarioID != EraScenarioCatalog.defaultScenarioID {
            scalePayrolls(&players, teamCount: teamIDs.count)
        }
        return Roster(teams: roster.teams, players: players, coaches: roster.coaches)
    }

    static func uniquePlayers(_ players: [Player]) -> [Player] {
        var parent = Array(players.indices)
        func root(_ index: Int) -> Int {
            var current = index
            while parent[current] != current {
                parent[current] = parent[parent[current]]
                current = parent[current]
            }
            return current
        }
        var owner: [String: Int] = [:]
        for (index, player) in players.enumerated() where !player.retired {
            for key in player.identityKeys {
                if let other = owner[key] {
                    parent[root(index)] = root(other)
                } else {
                    owner[key] = index
                }
            }
        }
        let groups = Dictionary(grouping: players.indices.filter { !players[$0].retired }, by: root)
        var counts: [Int: Int] = [:]
        var kept = Set<Int>()
        for members in groups.values where members.count == 1 {
            kept.insert(members[0])
            counts[players[members[0]].teamID, default: 0] += 1
        }
        let duplicates = groups.values.filter { $0.count > 1 }.sorted {
            let lhs = $0.map { players[$0].rating }.max() ?? 0
            let rhs = $1.map { players[$0].rating }.max() ?? 0
            return lhs != rhs ? lhs > rhs : ($0.min() ?? 0) < ($1.min() ?? 0)
        }
        for members in duplicates {
            let rostered = members.filter { players[$0].teamID != 0 }
            let candidates = rostered.isEmpty ? members : rostered
            let choice = candidates.min { lhs, rhs in
                let a = players[lhs], b = players[rhs]
                let countA = a.teamID == 0 ? Int.max : counts[a.teamID, default: 0]
                let countB = b.teamID == 0 ? Int.max : counts[b.teamID, default: 0]
                if countA != countB { return countA < countB }
                if a.rating != b.rating { return a.rating > b.rating }
                if (a.imageID != nil) != (b.imageID != nil) { return a.imageID != nil }
                return a.id < b.id
            }!
            kept.insert(choice)
            counts[players[choice].teamID, default: 0] += 1
        }
        return players.indices.filter { players[$0].retired || kept.contains($0) }.map { players[$0] }
    }

    static func trimOversizedRosters(_ players: inout [Player], teamIDs: [Int], exempt: Int?) {
        for teamID in teamIDs where teamID != exempt {
            let squad = players.indices.filter { players[$0].teamID == teamID && !players[$0].retired }
            guard squad.count > SalaryRules.rosterMax else { continue }
            let released = squad.sorted {
                let a = players[$0], b = players[$1]
                if a.rating != b.rating { return a.rating < b.rating }
                if a.salary != b.salary { return a.salary < b.salary }
                return a.id > b.id
            }.prefix(squad.count - SalaryRules.rosterMax)
            for index in released {
                players[index].teamID = 0
                players[index].salary = 0
                players[index].contractYears = 0
                players[index].pendingContract = nil
            }
        }
    }

    static func fillShortRosters(_ players: inout [Player], teamIDs: [Int], allowLegends: Bool) {
        func count(_ teamID: Int) -> Int {
            players.reduce(0) { $0 + ($1.teamID == teamID && !$1.retired ? 1 : 0) }
        }
        var freeAgents = players.indices.filter { players[$0].teamID == 0 && !players[$0].retired }
            .sorted { players[$0].rating != players[$1].rating ? players[$0].rating > players[$1].rating : players[$0].id < players[$1].id }
        var legends: [LibraryPlayer] = []
        if allowLegends {
            let keys = Set(players.filter { !$0.retired }.flatMap(\.identityKeys))
            legends = BuiltInPlayerPacks.all
                .filter { $0.pack.rawValue == "hof" && keys.isDisjoint(with: $0.identityKeys) }
                .sorted { PlayerRatings.overall(position: $0.position, skills: $0.skills) > PlayerRatings.overall(position: $1.position, skills: $1.skills) }
        }
        var nextID = (players.map(\.id).max() ?? 0) + 1
        while let teamID = teamIDs.filter({ count($0) < rosterFloor }).min(by: { count($0) < count($1) }) {
            if !freeAgents.isEmpty {
                players[freeAgents.removeFirst()].teamID = teamID
            } else if !legends.isEmpty {
                players.append(Season.makeLibraryPlayer(
                    from: legends.removeFirst(),
                    id: nextID,
                    destination: .team(teamID),
                    salaryIndex: 1,
                    salaryCap: SalaryRules.baseCap,
                    draftYear: 0
                ))
                nextID += 1
            } else {
                break
            }
        }
    }

    static func assignMissingContracts(_ players: inout [Player]) {
        for index in players.indices where players[index].teamID != 0 && !players[index].retired {
            if players[index].salary <= 0 {
                players[index].salary = max(
                    SalaryRules.minSalary,
                    RenewalRules.scaledSalaryBase(for: players[index], salaryIndex: 1)
                )
            }
            if players[index].contractYears <= 0 {
                switch players[index].age {
                case ...25: players[index].contractYears = 3
                case 26...30: players[index].contractYears = 2
                default: players[index].contractYears = 1
                }
            }
        }
    }

    static let maxPlayerSalary = Int(Double(SalaryRules.baseCap) * 0.35) / 1_000 * 1_000

    static let targetAveragePayroll: Int = {
        guard let roster = try? Roster.bundled(), !roster.teams.isEmpty else { return 170_000_000 }
        let total = roster.players.filter { $0.teamID != 0 && !$0.retired }.reduce(0) { $0 + $1.salary }
        return total / roster.teams.count
    }()

    static func scalePayrolls(_ players: inout [Player], teamCount: Int) {
        let rostered = players.indices.filter { players[$0].teamID != 0 && !players[$0].retired }
        let total = rostered.reduce(0) { $0 + players[$1].salary }
        guard teamCount > 0, total > 0 else { return }
        let factor = Double(targetAveragePayroll) / (Double(total) / Double(teamCount))
        guard abs(factor - 1) > 0.1 else { return }
        for index in rostered {
            let scaled = Int((Double(players[index].salary) * factor / 1_000).rounded()) * 1_000
            players[index].salary = min(maxPlayerSalary, max(SalaryRules.minSalary, scaled))
        }
    }
}
