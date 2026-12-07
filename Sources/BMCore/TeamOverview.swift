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
        case story(String)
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
        var items = (userResults + userPostseasonResults).map { result in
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
        if let renewalNews {
            items.append(NewsItem(
                id: "renewals-\(leagueCalendar.startYear)",
                date: leagueCalendar.date(of: leagueCalendar.renewalsDay),
                kind: .story(renewalNews)
            ))
        }
        if let freeAgencyReport {
            let topSignings = freeAgencyReport.signings
                .sorted { $0.salary > $1.salary }
                .prefix(3)
                .map { signing in
                    let name = signing.asset.kind == .player
                        ? players.first(where: { $0.id == signing.asset.assetID })?.name
                        : coaches.first(where: { $0.id == signing.asset.assetID })?.name
                    let salary = String(format: "%.0f 万", Double(signing.salary) / 10_000)
                    return "\(name ?? "自由球员") \(salary)"
                }
                .joined(separator: "、")
            let userWins = freeAgencyReport.userBidResults.filter(\.won).count
            let userLosses = freeAgencyReport.userBidResults.count - userWins
            let userReleaseCount = freeAgencyReport.releasedPlayers.count
            let coachChangeCount = freeAgencyReport.coachChanges.count
            let details = [
                topSignings.isEmpty ? nil : "高薪签约：\(topSignings)",
                userWins + userLosses == 0 ? nil : "你的报价 \(userWins) 中、\(userLosses) 落选",
                userReleaseCount == 0 ? nil : "裁掉 \(userReleaseCount) 名球员",
                coachChangeCount == 0 ? nil : "更换 \(coachChangeCount) 名教练"
            ].compactMap { $0 }
            items.append(NewsItem(
                id: "free-agency-\(leagueCalendar.startYear)",
                date: leagueCalendar.date(of: leagueCalendar.freeAgencyDay),
                kind: .story("自由市场完成。\(details.joined(separator: "；"))")
            ))
        }
        let userTeamName = team(userTeamID)?.name ?? "球队"
        var freeAgencyDailyCounts: [Int: (signings: Int, releases: Int)] = [:]
        for (index, entry) in freeAgencyNews.enumerated() {
            let text = entry.text
            let isSigning = text.contains("签下")
            let isRelease = text.contains("裁掉")
            let isUserAction = text.hasPrefix("\(userTeamName)签下")
                || text.hasPrefix("\(userTeamName)裁掉")
            let overall = freeAgencyNewsOverall(in: text)
            let individual = (isSigning
                && ((overall ?? 0) >= 75
                    || text.contains("中产例外")
                    || text.contains("保障签约")
                    || isUserAction))
                || (isRelease && (isUserAction || (overall ?? 0) >= 75))
                || (!isSigning && !isRelease)
            if individual {
                items.append(NewsItem(
                    id: "free-agency-news-\(leagueCalendar.startYear)-\(index)",
                    date: leagueCalendar.date(of: entry.day),
                    kind: .story(text)
                ))
            } else {
                var counts = freeAgencyDailyCounts[entry.day, default: (0, 0)]
                if isSigning { counts.signings += 1 }
                if isRelease { counts.releases += 1 }
                freeAgencyDailyCounts[entry.day] = counts
            }
        }
        for day in freeAgencyDailyCounts.keys.sorted() {
            guard let counts = freeAgencyDailyCounts[day],
                  counts.signings > 0 || counts.releases > 0 else { continue }
            let signingSummary = counts.signings > 0
                ? "完成 \(counts.signings) 笔底薪签约"
                : ""
            let releaseSummary = counts.releases > 0
                ? "裁掉 \(counts.releases) 人"
                : ""
            let separator = counts.signings > 0 && counts.releases > 0 ? "、" : ""
            items.append(NewsItem(
                id: "free-agency-summary-\(leagueCalendar.startYear)-\(day)",
                date: leagueCalendar.date(of: day),
                kind: .story("其他球队\(signingSummary)\(separator)\(releaseSummary)")
            ))
        }
        for (index, text) in draftNews.enumerated() {
            let eventDay = text.contains("第 2 轮") || text.contains("次轮")
                ? leagueCalendar.draftRound2Day : leagueCalendar.draftRound1Day
            items.append(NewsItem(
                id: "draft-\(leagueCalendar.startYear)-\(index)",
                date: leagueCalendar.date(of: eventDay),
                kind: .story(text)
            ))
        }
        var groupedAITrades: [String: [TradeRecord]] = [:]
        for record in tradeHistory {
            let assets = record.teamAReceived + record.teamBReceived
            let isImportant = assets.contains { asset in
                switch asset {
                case .player(let player): return player.rating >= 80
                case .pick(let pick): return pick.round == 1
                }
            }
            let involvesUser = record.teamA == userTeamID || record.teamB == userTeamID
            let eventDate = tradeNewsDate(for: record)
            if involvesUser || isImportant {
                let teamA = team(record.teamA)?.name ?? "球队"
                let teamB = team(record.teamB)?.name ?? "球队"
                let sentByA = tradeNewsAssets(record.teamAReceived)
                let sentByB = tradeNewsAssets(record.teamBReceived)
                let text = "\(teamA) 与 \(teamB) 完成交易：\(sentByA) 换取 \(sentByB)"
                items.append(NewsItem(
                    id: "trade-\(record.id)",
                    date: eventDate,
                    kind: .story(text)
                ))
            } else {
                let key = "\(record.seasonStartYear)-\(record.day)"
                groupedAITrades[key, default: []].append(record)
            }
        }
        for (key, trades) in groupedAITrades {
            guard let first = trades.first else { continue }
            items.append(NewsItem(
                id: "trade-summary-\(key)",
                date: tradeNewsDate(for: first),
                kind: .story("其他球队完成 \(trades.count) 笔交易")
            ))
        }
        for series in allPostseasonSeries() where series.isComplete
            && (series.series.higherSeedTeamID == userTeamID || series.series.lowerSeedTeamID == userTeamID) {
            guard let winnerID = series.winnerID,
                  let resultDate = series.games.compactMap(\.result).last?.fixture.date else { continue }
            let loserID = winnerID == series.series.higherSeedTeamID
                ? series.series.lowerSeedTeamID : series.series.higherSeedTeamID
            let winnerWins = series.wins(for: winnerID)
            let loserWins = series.wins(for: loserID)
            let text = "\(team(winnerID)?.name ?? "球队") \(winnerWins)–\(loserWins) 淘汰 \(team(loserID)?.name ?? "球队")"
            items.append(NewsItem(id: "series-\(series.id)", date: resultDate, kind: .story(text)))
        }
        if let championID = postseason?.championID,
           let finalsDate = allPostseasonSeries().first(where: { $0.series.round == .finals })?
            .games.compactMap(\.result).last?.fixture.date {
            let champion = team(championID)?.name ?? "球队"
            let finals = allPostseasonSeries().first { $0.series.round == .finals }
            let runnerUpID = finals.map {
                $0.series.higherSeedTeamID == championID
                    ? $0.series.lowerSeedTeamID : $0.series.higherSeedTeamID
            } ?? championID
            let championWins = finals?.wins(for: championID) ?? 0
            let runnerUpWins = finals?.wins(for: runnerUpID) ?? 0
            items.append(NewsItem(
                id: "champion-\(championID)",
                date: finalsDate,
                kind: .story("总冠军：\(champion) \(championWins)–\(runnerUpWins) \(team(runnerUpID)?.name ?? "球队")")
            ))
            if let awards {
                let majorPlayers: [(String, SeasonAwardPlayer?)] = [
                    ("MVP", awards.mvp),
                    ("最佳防守球员", awards.defense),
                    ("最佳新秀", awards.rookie),
                    ("最佳第六人", awards.sixthMan),
                    ("FMVP", awards.fmvp)
                ]
                for (title, player) in majorPlayers {
                    guard let player else { continue }
                    items.append(NewsItem(
                        id: "award-\(summary?.startYear ?? leagueCalendar.startYear)-\(title)",
                        date: finalsDate,
                        kind: .story("\(title)：\(player.name)（\(player.teamName)）")
                    ))
                }
                if let coach = awards.coach {
                    items.append(NewsItem(
                        id: "award-\(leagueCalendar.startYear)-coach",
                        date: finalsDate,
                        kind: .story("最佳教练：\(coach.name)（\(coach.teamName)）")
                    ))
                }
                for (index, team) in awards.allLeagueTeams.enumerated() {
                    let tier = ["一阵", "二阵", "三阵"].indices.contains(index) ? ["一阵", "二阵", "三阵"][index] : "\(index + 1) 阵"
                    for player in team {
                        items.append(NewsItem(
                            id: "award-\(leagueCalendar.startYear)-all-league-\(index)-\(player.playerID)",
                            date: finalsDate,
                            kind: .story("\(player.name) 入选最佳阵容\(tier)（\(player.teamName)）")
                        ))
                    }
                }
                for (index, team) in awards.allDefenseTeams.enumerated() {
                    let tier = ["一阵", "二阵", "三阵"].indices.contains(index) ? ["一阵", "二阵", "三阵"][index] : "\(index + 1) 阵"
                    for player in team {
                        items.append(NewsItem(
                            id: "award-\(leagueCalendar.startYear)-all-defense-\(index)-\(player.playerID)",
                            date: finalsDate,
                            kind: .story("\(player.name) 入选最佳防守阵容\(tier)（\(player.teamName)）")
                        ))
                    }
                }
                for leader in awards.leaders {
                    items.append(NewsItem(
                        id: "leader-\(leagueCalendar.startYear)-\(leader.category.rawValue)",
                        date: finalsDate,
                        kind: .story("\(leader.category.honorTitle)：\(leader.player.name)（\(leader.player.teamName)）")
                    ))
                }
            }
        }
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

    private func freeAgencyNewsOverall(in text: String) -> Int? {
        guard let opening = text.range(of: "（"),
              let closing = text[opening.upperBound...].firstIndex(of: "）") else { return nil }
        return Int(text[opening.upperBound..<closing])
    }

    private func tradeNewsDate(for record: TradeRecord) -> Date {
        let base = leagueCalendar.date(of: record.day)
        let yearOffset = record.seasonStartYear - leagueCalendar.startYear
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.date(byAdding: .year, value: yearOffset, to: base) ?? base
    }

    private func tradeNewsAssets(_ assets: [TradeAssetSnapshot]) -> String {
        guard !assets.isEmpty else { return "选秀权" }
        return assets.map { asset in
            switch asset {
            case .player(let player):
                return "\(player.name)（\(player.rating)）"
            case .pick(let pick):
                return "\(pick.draftYear) 年第 \(pick.round) 轮"
            }
        }.joined(separator: "、")
    }

    private func newsPriority(_ kind: NewsItem.Kind) -> Int {
        switch kind {
        case .game: return 0
        case .injury: return 1
        case .story: return 0
        }
    }
}
