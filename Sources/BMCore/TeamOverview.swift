import Foundation

public struct PlayerAverages: Equatable, Sendable {
    public let playerID: Int
    public let name: String
    public let games: Int
    public let points: Double
    public let rebounds: Double
    public let assists: Double
}

public struct NewsItem: Identifiable, Sendable {
    public enum Kind: Sendable {
        case game(GameResult)
        case injury(InjuryRecord)
    }

    public let id: String
    public let date: Date
    public let kind: Kind
}

public extension Season {
    func playerAverages(teamID: Int) -> [PlayerAverages] {
        var totals: [Int: (name: String, games: Int, points: Int, rebounds: Int, assists: Int)] = [:]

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
                var total = totals[line.playerID] ?? (line.name, 0, 0, 0, 0)
                total.games += 1
                total.points += line.points
                total.rebounds += line.rebounds
                total.assists += line.assists
                totals[line.playerID] = total
            }
        }

        return totals.keys.sorted().compactMap { playerID in
            guard let total = totals[playerID], total.games > 0 else { return nil }
            let games = Double(total.games)
            return PlayerAverages(
                playerID: playerID,
                name: total.name,
                games: total.games,
                points: Double(total.points) / games,
                rebounds: Double(total.rebounds) / games,
                assists: Double(total.assists) / games
            )
        }
    }

    func recentResults(for teamID: Int, limit: Int = 10) -> [GameResult] {
        guard limit > 0 else { return [] }
        return Array(results.filter { $0.fixture.includes(teamID) }.suffix(limit))
    }

    func offenseRank(of teamID: Int) -> Int? {
        guard let target = records[teamID], target.wins + target.losses > 0 else { return nil }
        let ranked = teams.filter { team in
            guard let record = records[team.id] else { return false }
            return record.wins + record.losses > 0
        }.sorted { lhs, rhs in
            let leftRecord = records[lhs.id]!
            let rightRecord = records[rhs.id]!
            let leftGames = leftRecord.wins + leftRecord.losses
            let rightGames = rightRecord.wins + rightRecord.losses
            let leftPoints = Double(leftRecord.pointsFor) / Double(leftGames)
            let rightPoints = Double(rightRecord.pointsFor) / Double(rightGames)
            if leftPoints != rightPoints { return leftPoints > rightPoints }
            return lhs.id < rhs.id
        }
        return ranked.firstIndex { $0.id == teamID }.map { $0 + 1 }
    }

    func defenseRank(of teamID: Int) -> Int? {
        guard let target = records[teamID], target.wins + target.losses > 0 else { return nil }
        let ranked = teams.filter { team in
            guard let record = records[team.id] else { return false }
            return record.wins + record.losses > 0
        }.sorted { lhs, rhs in
            let leftRecord = records[lhs.id]!
            let rightRecord = records[rhs.id]!
            let leftGames = leftRecord.wins + leftRecord.losses
            let rightGames = rightRecord.wins + rightRecord.losses
            let leftPoints = Double(leftRecord.pointsAgainst) / Double(leftGames)
            let rightPoints = Double(rightRecord.pointsAgainst) / Double(rightGames)
            if leftPoints != rightPoints { return leftPoints < rightPoints }
            return lhs.id < rhs.id
        }
        return ranked.firstIndex { $0.id == teamID }.map { $0 + 1 }
    }

    func streak(of teamID: Int) -> (win: Bool, count: Int)? {
        let played = userResultsForTeam(teamID)
        guard let last = played.last else { return nil }
        let isWin = last.winnerID == teamID
        var count = 0
        for result in played.reversed() {
            guard (result.winnerID == teamID) == isWin else { break }
            count += 1
        }
        return (win: isWin, count: count)
    }

    func userNews() -> [NewsItem] {
        var items = userResults.map { result in
            NewsItem(id: "game-\(result.id)", date: result.fixture.date, kind: .game(result))
        }
        items.append(contentsOf: injuryLog.filter { $0.teamID == userTeamID }.map { injury in
            let day = leagueCalendar.day(of: injury.date)
            return NewsItem(
                id: "injury-\(injury.teamID)-\(injury.playerID)-\(day)",
                date: injury.date,
                kind: .injury(injury)
            )
        })
        return items.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            let leftPriority = newsPriority(lhs.kind)
            let rightPriority = newsPriority(rhs.kind)
            if leftPriority != rightPriority { return leftPriority < rightPriority }
            return lhs.id < rhs.id
        }
    }

    private func userResultsForTeam(_ teamID: Int) -> [GameResult] {
        results.filter { $0.fixture.includes(teamID) }
    }

    private func newsPriority(_ kind: NewsItem.Kind) -> Int {
        switch kind {
        case .game: return 0
        case .injury: return 1
        }
    }
}
