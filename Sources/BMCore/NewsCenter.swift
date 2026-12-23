import Foundation

public enum NewsCenterFilter: String, CaseIterable, Equatable, Sendable {
    case all = "全部"
    case team = "本队"
    case market = "交易签约"
    case injury = "伤病"
    case league = "联盟大事"
}

public enum NewsBadgeTone: String, Equatable, Sendable {
    case neutral
    case mint
    case gold
    case blue
    case red
}

public struct NewsHighlightLine: Equatable, Sendable {
    public let playerID: Int
    public let playerName: String
    public let teamID: Int
    public let points: Int
    public let rebounds: Int
    public let assists: Int
    public let isTripleDouble: Bool
    public let isOvertime: Bool
}

public struct NewsCenterEntry: Identifiable, Sendable {
    public enum Payload: Sendable {
        case game(GameResult, opponentTeamID: Int)
        case highlight(GameResult, NewsHighlightLine)
        case injury(InjuryRecord, rating: Int)
        case trade(TradeRecord)
        case tradeSummary(count: Int)
        case freeAgency(text: String, playerID: Int?, teamID: Int?, isSummary: Bool)
        case renewal(text: String)
        case draft(text: String)
        case postseasonSeries(
            winnerID: Int,
            loserID: Int,
            winnerWins: Int,
            loserWins: Int,
            roundLabel: String,
            isFinals: Bool
        )
        case award(playerID: Int?, title: String)
        case retirement(retiree: RetireeEntry)
        case retirementSummary(total: Int, becameCoach: Int, hallOfFameCount: Int)
    }

    public let id: String
    public let date: Date
    public let involvesUser: Bool
    public let headline: String
    public let detail: String?
    public let tag: String
    public let tagTone: NewsBadgeTone
    public let scoreLabel: String?
    public let resultBadge: String?
    public let resultBadgeTone: NewsBadgeTone?
    public let priority: Int
    public let isBlockbuster: Bool
    public let payload: Payload
}

public extension Season {
    func newsCenterEntries(filter: NewsCenterFilter = .all) -> [NewsCenterEntry] {
        let all = buildNewsCenterEntries()
        switch filter {
        case .all:
            return all.filter { entry in
                if case .highlight(let result, _) = entry.payload, result.fixture.includes(userTeamID) {
                    return false
                }
                return true
            }
        case .team:
            return all.filter { entry in
                if case .highlight = entry.payload { return false }
                return entry.involvesUser
            }
        case .market:
            return all.filter { entry in
                switch entry.payload {
                case .trade, .tradeSummary, .freeAgency, .renewal:
                    return true
                default:
                    return false
                }
            }
        case .injury:
            return all.filter { entry in
                if case .injury = entry.payload { return true }
                return false
            }
        case .league:
            return all.filter { entry in
                switch entry.payload {
                case .highlight, .draft, .postseasonSeries, .award, .retirement, .retirementSummary:
                    return true
                default:
                    return false
                }
            }
        }
    }

    func featuredNewsHeadline() -> NewsCenterEntry? {
        newsCenterEntries(filter: .all).first(where: \.isBlockbuster)
    }

    private func buildNewsCenterEntries() -> [NewsCenterEntry] {
        var entries: [NewsCenterEntry] = []
        let playerByID = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0) })
        let userTeamName = team(userTeamID)?.name ?? "球队"
        let seriesViews = allPostseasonSeries()
        let finalsDate = seriesViews
            .first(where: { $0.series.round == .finals })?
            .games.compactMap(\.result).last?.fixture.date

        // 1. User regular-season & postseason games
        for result in userResults + userPostseasonResults {
            let userBox = result.home.teamID == userTeamID ? result.home : result.away
            let opponentBox = result.home.teamID == userTeamID ? result.away : result.home
            let opponentName = team(opponentBox.teamID)?.name ?? "对手"
            let won = result.winnerID == userTeamID
            let roundLabel = postseasonRoundLabel(for: result.fixture) ?? "常规赛"
            let bestLine = result.playerOfGame
            let bestText = bestLine.map { "\($0.name) \($0.points) 分 \($0.rebounds) 板" } ?? "比赛结束"
            let overtimeSuffix = userBox.periods.count > 4 ? "（加时）" : ""
            entries.append(NewsCenterEntry(
                id: "nc-game-\(result.id)",
                date: result.fixture.date,
                involvesUser: true,
                headline: "\(userTeamName) \(userBox.points) : \(opponentBox.points) \(opponentName)\(overtimeSuffix)",
                detail: "\(bestText) · \(roundLabel)",
                tag: roundLabel,
                tagTone: .neutral,
                scoreLabel: "\(userBox.points):\(opponentBox.points)",
                resultBadge: won ? "胜" : "负",
                resultBadgeTone: won ? .mint : .red,
                priority: 30,
                isBlockbuster: false,
                payload: .game(result, opponentTeamID: opponentBox.teamID)
            ))
        }

        // 2. League single-game highlights (45+ pts or triple-double)
        for result in results + postseasonResults {
            guard let highlight = bestHighlight(in: result) else { continue }
            let homeName = team(result.home.teamID)?.name ?? "主队"
            let awayName = team(result.away.teamID)?.name ?? "客队"
            let overtimeSuffix = highlight.isOvertime ? "（加时）" : ""
            let lineSummary = "\(highlight.points) 分 \(highlight.rebounds) 板 \(highlight.assists) 助"
            let headline = highlight.points >= 45
                ? "单场高光：\(highlight.playerName)狂砍 \(lineSummary)"
                : "三双表现：\(highlight.playerName)砍下 \(lineSummary)"
            let badge = highlight.points >= 45 ? "\(highlight.points)分" : "三双"
            entries.append(NewsCenterEntry(
                id: "nc-highlight-\(result.id)-\(highlight.playerID)",
                date: result.fixture.date,
                involvesUser: result.fixture.includes(userTeamID),
                headline: headline,
                detail: "\(homeName) \(result.home.points) : \(result.away.points) \(awayName)\(overtimeSuffix)",
                tag: "联盟高光",
                tagTone: .red,
                scoreLabel: "\(result.home.points):\(result.away.points)",
                resultBadge: badge,
                resultBadgeTone: .gold,
                priority: highlight.points >= 50 ? 15 : 25,
                isBlockbuster: highlight.points >= 50,
                payload: .highlight(result, highlight)
            ))
        }

        // 3. Injuries (all user-team injuries + rating >= 80 league injuries)
        for injury in injuryLog {
            let player = playerByID[injury.playerID]
            let rating = player?.rating ?? 0
            let isUser = injury.teamID == userTeamID
            guard isUser || rating >= 80 else { continue }
            let day = leagueCalendar.day(of: injury.date)
            let teamName = team(injury.teamID)?.name ?? "球队"
            let positionCode = player?.position.code ?? ""
            let detailParts = [
                teamName,
                positionCode.isEmpty ? nil : positionCode,
                rating > 0 ? "综评 \(rating)" : nil
            ].compactMap { $0 }
            entries.append(NewsCenterEntry(
                id: "nc-injury-\(injury.teamID)-\(injury.playerID)-\(day)",
                date: injury.date,
                involvesUser: isUser,
                headline: "\(player?.name ?? "球员")受伤，预计伤停 \(injury.days) 天",
                detail: detailParts.joined(separator: " · "),
                tag: isUser ? "本队伤病" : "联盟伤病",
                tagTone: .gold,
                scoreLabel: nil,
                resultBadge: nil,
                resultBadgeTone: nil,
                priority: isUser ? 28 : 35,
                isBlockbuster: false,
                payload: .injury(injury, rating: rating)
            ))
        }

        // 4. Trades (current season)
        var groupedAITrades: [Int: [TradeRecord]] = [:]
        for record in tradeHistory where record.seasonStartYear == leagueCalendar.startYear {
            let assets = record.teamAReceived + record.teamBReceived
            let maxPlayerRating = assets.compactMap { asset -> Int? in
                if case .player(let player) = asset { return player.rating }
                return nil
            }.max() ?? 0
            let hasFirstRoundPick = assets.contains { asset in
                if case .pick(let pick) = asset { return pick.round == 1 }
                return false
            }
            let involvesUser = record.teamA == userTeamID || record.teamB == userTeamID
            let isImportant = maxPlayerRating >= 80 || hasFirstRoundPick
            let eventDate = leagueCalendar.date(of: record.day)
            if involvesUser || isImportant {
                let teamAName = team(record.teamA)?.name ?? "球队"
                let teamBName = team(record.teamB)?.name ?? "球队"
                let receivedA = compactTradeAssets(record.teamAReceived)
                let receivedB = compactTradeAssets(record.teamBReceived)
                let isBlockbuster = maxPlayerRating >= 85
                entries.append(NewsCenterEntry(
                    id: "nc-trade-\(record.id)",
                    date: eventDate,
                    involvesUser: involvesUser,
                    headline: "\(teamAName)与\(teamBName)完成交易",
                    detail: "\(teamAName)得\(receivedA)；\(teamBName)得\(receivedB)",
                    tag: involvesUser ? "本队交易" : (isBlockbuster ? "重磅交易" : "联盟交易"),
                    tagTone: .mint,
                    scoreLabel: nil,
                    resultBadge: nil,
                    resultBadgeTone: nil,
                    priority: isBlockbuster ? 10 : (involvesUser ? 18 : 26),
                    isBlockbuster: isBlockbuster,
                    payload: .trade(record)
                ))
            } else {
                groupedAITrades[record.day, default: []].append(record)
            }
        }
        for day in groupedAITrades.keys.sorted() {
            guard let trades = groupedAITrades[day], !trades.isEmpty else { continue }
            entries.append(NewsCenterEntry(
                id: "nc-trade-summary-\(leagueCalendar.startYear)-\(day)",
                date: leagueCalendar.date(of: day),
                involvesUser: false,
                headline: "其他球队完成 \(trades.count) 笔角色球员交易",
                detail: "可在「交易 → 交易记录」查看完整明细",
                tag: "交易汇总",
                tagTone: .mint,
                scoreLabel: nil,
                resultBadge: nil,
                resultBadgeTone: nil,
                priority: 45,
                isBlockbuster: false,
                payload: .tradeSummary(count: trades.count)
            ))
        }

        // 5. Renewals & Free agency
        if let renewalNews {
            entries.append(NewsCenterEntry(
                id: "nc-renewals-\(leagueCalendar.startYear)",
                date: leagueCalendar.date(of: leagueCalendar.renewalsDay),
                involvesUser: true,
                headline: "休赛期续约动态",
                detail: renewalNews,
                tag: "续约",
                tagTone: .blue,
                scoreLabel: nil,
                resultBadge: nil,
                resultBadgeTone: nil,
                priority: 32,
                isBlockbuster: false,
                payload: .renewal(text: renewalNews)
            ))
        }
        if let freeAgencyReport {
            let topSignings = freeAgencyReport.signings
                .sorted { $0.salary > $1.salary }
                .prefix(3)
                .map { signing in
                    let name = signing.asset.kind == .player
                        ? playerByID[signing.asset.assetID]?.name
                        : coaches.first(where: { $0.id == signing.asset.assetID })?.name
                    let salary = String(format: "%.0f 万", Double(signing.salary) / 10_000)
                    return "\(name ?? "自由球员") \(salary)"
                }
                .joined(separator: "、")
            let userWins = freeAgencyReport.userBidResults.filter(\.won).count
            let userLosses = freeAgencyReport.userBidResults.count - userWins
            let details = [
                topSignings.isEmpty ? nil : "高薪签约：\(topSignings)",
                userWins + userLosses == 0 ? nil : "你的报价 \(userWins) 中、\(userLosses) 落选"
            ].compactMap { $0 }
            entries.append(NewsCenterEntry(
                id: "nc-fa-report-\(leagueCalendar.startYear)",
                date: leagueCalendar.date(of: leagueCalendar.freeAgencyDay),
                involvesUser: true,
                headline: "自由市场首日竞价完成",
                detail: details.isEmpty ? "各队完成休赛期首日签约" : details.joined(separator: "；"),
                tag: "自由市场",
                tagTone: .blue,
                scoreLabel: nil,
                resultBadge: nil,
                resultBadgeTone: nil,
                priority: 22,
                isBlockbuster: false,
                payload: .freeAgency(text: details.joined(separator: "；"), playerID: nil, teamID: nil, isSummary: true)
            ))
        }

        var faDailyCounts: [Int: (signings: Int, releases: Int)] = [:]
        var namesByInitial: [Character: [Int]] = [:]
        if !freeAgencyNews.isEmpty {
            for index in players.indices where players[index].name.count >= 2 {
                if let initial = players[index].name.first {
                    namesByInitial[initial, default: []].append(index)
                }
            }
        }
        for (index, entry) in freeAgencyNews.enumerated() {
            let text = entry.text
            let isSigning = text.contains("签下")
            let isRelease = text.contains("裁掉")
            let isUserAction = text.hasPrefix("\(userTeamName)签下") || text.hasPrefix("\(userTeamName)裁掉")
            let overall = parseNewsOverall(in: text)
            let isMLE = text.contains("中产例外")
            let isGuaranteed = text.contains("保障签约")
            let individual = (isSigning && ((overall ?? 0) >= 75 || isMLE || isGuaranteed || isUserAction))
                || (isRelease && (isUserAction || (overall ?? 0) >= 75))
                || (!isSigning && !isRelease)
            if individual {
                let matchedPlayer = matchPlayer(in: text, namesByInitial: namesByInitial)
                let matchedTeam = teams.first { text.hasPrefix($0.name) }
                let tag: String
                if isMLE {
                    tag = "中产例外"
                } else if isRelease {
                    tag = isUserAction ? "本队裁人" : "裁人"
                } else {
                    tag = isUserAction ? "本队签约" : "自由签约"
                }
                entries.append(NewsCenterEntry(
                    id: "nc-fa-\(leagueCalendar.startYear)-\(index)",
                    date: leagueCalendar.date(of: entry.day),
                    involvesUser: isUserAction,
                    headline: text,
                    detail: matchedPlayer.map { "\($0.position.code) · 综评 \($0.rating) · \($0.age) 岁" },
                    tag: tag,
                    tagTone: .blue,
                    scoreLabel: nil,
                    resultBadge: nil,
                    resultBadgeTone: nil,
                    priority: isUserAction ? 24 : 34,
                    isBlockbuster: false,
                    payload: .freeAgency(
                        text: text,
                        playerID: matchedPlayer?.id,
                        teamID: matchedTeam?.id,
                        isSummary: false
                    )
                ))
            } else {
                var counts = faDailyCounts[entry.day, default: (0, 0)]
                if isSigning { counts.signings += 1 }
                if isRelease { counts.releases += 1 }
                faDailyCounts[entry.day] = counts
            }
        }
        for day in faDailyCounts.keys.sorted() {
            guard let counts = faDailyCounts[day], counts.signings > 0 || counts.releases > 0 else { continue }
            let parts = [
                counts.signings > 0 ? "完成 \(counts.signings) 笔底薪签约" : nil,
                counts.releases > 0 ? "裁掉 \(counts.releases) 人" : nil
            ].compactMap { $0 }
            let headline = "其他球队\(parts.joined(separator: "、"))"
            entries.append(NewsCenterEntry(
                id: "nc-fa-summary-\(leagueCalendar.startYear)-\(day)",
                date: leagueCalendar.date(of: day),
                involvesUser: false,
                headline: headline,
                detail: "每日非核心底薪变动自动合并",
                tag: "市场汇总",
                tagTone: .blue,
                scoreLabel: nil,
                resultBadge: nil,
                resultBadgeTone: nil,
                priority: 46,
                isBlockbuster: false,
                payload: .freeAgency(text: headline, playerID: nil, teamID: nil, isSummary: true)
            ))
        }

        // 6. Draft news
        for (index, text) in draftNews.enumerated() {
            let eventDay = text.contains("第 2 轮") || text.contains("次轮")
                ? leagueCalendar.draftRound2Day
                : leagueCalendar.draftRound1Day
            let involvesUser = text.contains(userTeamName)
            entries.append(NewsCenterEntry(
                id: "nc-draft-\(leagueCalendar.startYear)-\(index)",
                date: leagueCalendar.date(of: eventDay),
                involvesUser: involvesUser,
                headline: text,
                detail: "点开查看选秀大会",
                tag: "选秀",
                tagTone: .mint,
                scoreLabel: nil,
                resultBadge: nil,
                resultBadgeTone: nil,
                priority: 27,
                isBlockbuster: false,
                payload: .draft(text: text)
            ))
        }

        // 7. Postseason series (ALL teams, plus Finals champion blockbuster)
        for series in seriesViews where series.isComplete {
            guard let winnerID = series.winnerID,
                  let resultDate = series.games.compactMap(\.result).last?.fixture.date else { continue }
            let loserID = winnerID == series.series.higherSeedTeamID
                ? series.series.lowerSeedTeamID
                : series.series.higherSeedTeamID
            let winnerName = team(winnerID)?.name ?? "球队"
            let loserName = team(loserID)?.name ?? "球队"
            let winnerWins = series.wins(for: winnerID)
            let loserWins = series.wins(for: loserID)
            let isFinals = series.series.round == .finals
            let involvesUser = winnerID == userTeamID || loserID == userTeamID
            let roundLabel: String
            switch series.series.round {
            case .firstRound:
                roundLabel = (series.series.conference == .east ? "东部" : "西部") + "首轮"
            case .secondRound:
                roundLabel = (series.series.conference == .east ? "东部" : "西部") + "半决赛"
            case .conferenceFinals:
                roundLabel = (series.series.conference == .east ? "东部" : "西部") + "决赛"
            case .finals:
                roundLabel = "总决赛"
            }
            let headline = isFinals
                ? "总冠军：\(winnerName) \(winnerWins)–\(loserWins) 击败\(loserName)夺冠"
                : "\(winnerName) \(winnerWins)–\(loserWins) 淘汰\(loserName)"
            let detail: String?
            if isFinals, let fmvp = awards?.fmvp {
                detail = "\(fmvp.name)荣膺总决赛 MVP"
            } else {
                detail = "\(roundLabel)系列赛结束"
            }
            entries.append(NewsCenterEntry(
                id: "nc-series-\(series.id)",
                date: resultDate,
                involvesUser: involvesUser,
                headline: headline,
                detail: detail,
                tag: isFinals ? "总冠军" : roundLabel,
                tagTone: isFinals ? .gold : .mint,
                scoreLabel: "\(winnerWins)–\(loserWins)",
                resultBadge: nil,
                resultBadgeTone: nil,
                priority: isFinals ? 1 : (involvesUser ? 16 : 29),
                isBlockbuster: isFinals,
                payload: .postseasonSeries(
                    winnerID: winnerID,
                    loserID: loserID,
                    winnerWins: winnerWins,
                    loserWins: loserWins,
                    roundLabel: roundLabel,
                    isFinals: isFinals
                )
            ))
        }

        // 8. Awards (6 major awards + user-team All-League / All-Defense / Stat Leaders)
        if let awards, let finalsDate {
            let majorPlayers: [(String, SeasonAwardPlayer?)] = [
                ("常规赛 MVP", awards.mvp),
                ("总决赛 MVP", awards.fmvp),
                ("最佳防守球员", awards.defense),
                ("最佳新秀", awards.rookie),
                ("最佳第六人", awards.sixthMan)
            ]
            for (index, item) in majorPlayers.enumerated() {
                guard let winner = item.1 else { continue }
                let games = max(1, winner.totals.games)
                let ppg = String(format: "%.1f", Double(winner.totals.points) / Double(games))
                let rpg = String(format: "%.1f", Double(winner.totals.rebounds) / Double(games))
                let apg = String(format: "%.1f", Double(winner.totals.assists) / Double(games))
                entries.append(NewsCenterEntry(
                    id: "nc-award-\(leagueCalendar.startYear)-\(index)",
                    date: finalsDate,
                    involvesUser: winner.teamID == userTeamID,
                    headline: "\(winner.name)荣膺\(item.0)",
                    detail: "\(winner.teamName) · 场均 \(ppg) 分 \(rpg) 板 \(apg) 助",
                    tag: "奖项",
                    tagTone: .gold,
                    scoreLabel: nil,
                    resultBadge: nil,
                    resultBadgeTone: nil,
                    priority: 12 + index,
                    isBlockbuster: false,
                    payload: .award(playerID: winner.playerID, title: item.0)
                ))
            }
            if let coach = awards.coach {
                entries.append(NewsCenterEntry(
                    id: "nc-award-\(leagueCalendar.startYear)-coach",
                    date: finalsDate,
                    involvesUser: coach.teamID == userTeamID,
                    headline: "\(coach.name)当选年度最佳教练",
                    detail: "\(coach.teamName) · 常规赛 \(coach.wins) 胜",
                    tag: "奖项",
                    tagTone: .gold,
                    scoreLabel: nil,
                    resultBadge: nil,
                    resultBadgeTone: nil,
                    priority: 18,
                    isBlockbuster: false,
                    payload: .award(playerID: nil, title: "最佳教练")
                ))
            }
            let tierNames = ["一阵", "二阵", "三阵"]
            for (index, squad) in awards.allLeagueTeams.enumerated() {
                let tier = tierNames.indices.contains(index) ? tierNames[index] : "\(index + 1) 阵"
                for winner in squad where winner.teamID == userTeamID {
                    entries.append(NewsCenterEntry(
                        id: "nc-award-all-league-\(leagueCalendar.startYear)-\(index)-\(winner.playerID)",
                        date: finalsDate,
                        involvesUser: true,
                        headline: "\(winner.name)入选最佳阵容\(tier)",
                        detail: winner.teamName,
                        tag: "本队荣誉",
                        tagTone: .gold,
                        scoreLabel: nil,
                        resultBadge: nil,
                        resultBadgeTone: nil,
                        priority: 36,
                        isBlockbuster: false,
                        payload: .award(playerID: winner.playerID, title: "最佳阵容\(tier)")
                    ))
                }
            }
            for (index, squad) in awards.allDefenseTeams.enumerated() {
                let tier = tierNames.indices.contains(index) ? tierNames[index] : "\(index + 1) 阵"
                for winner in squad where winner.teamID == userTeamID {
                    entries.append(NewsCenterEntry(
                        id: "nc-award-all-defense-\(leagueCalendar.startYear)-\(index)-\(winner.playerID)",
                        date: finalsDate,
                        involvesUser: true,
                        headline: "\(winner.name)入选最佳防守阵容\(tier)",
                        detail: winner.teamName,
                        tag: "本队荣誉",
                        tagTone: .gold,
                        scoreLabel: nil,
                        resultBadge: nil,
                        resultBadgeTone: nil,
                        priority: 37,
                        isBlockbuster: false,
                        payload: .award(playerID: winner.playerID, title: "最佳防守阵容\(tier)")
                    ))
                }
            }
            for leader in awards.leaders where leader.player.teamID == userTeamID {
                entries.append(NewsCenterEntry(
                    id: "nc-award-leader-\(leagueCalendar.startYear)-\(leader.category.rawValue)",
                    date: finalsDate,
                    involvesUser: true,
                    headline: "\(leader.player.name)荣膺\(leader.category.honorTitle)",
                    detail: leader.player.teamName,
                    tag: "本队荣誉",
                    tagTone: .gold,
                    scoreLabel: nil,
                    resultBadge: nil,
                    resultBadgeTone: nil,
                    priority: 38,
                    isBlockbuster: false,
                    payload: .award(playerID: leader.player.playerID, title: leader.category.honorTitle)
                ))
            }
        }

        // 9. Retirements & Hall of Fame
        if let report = seasonTransitionReport, !report.retirees.isEmpty {
            let retirementDate = finalsDate ?? leagueCalendar.date(of: max(leagueCalendar.openingDay, leagueCalendar.renewalsDay - 1))
            let hofRetirees = report.retirees.filter(\.hallOfFame)
            for retiree in hofRetirees {
                entries.append(NewsCenterEntry(
                    id: "nc-hof-\(leagueCalendar.startYear)-\(retiree.playerID)",
                    date: retirementDate,
                    involvesUser: retiree.lastTeamID == userTeamID,
                    headline: "\(retiree.name)正式退役并入选名人堂",
                    detail: "\(retiree.age) 岁 · \(retiree.yearsLeague) 个赛季 · 综评 \(retiree.rating)",
                    tag: "退役 · 名人堂",
                    tagTone: .gold,
                    scoreLabel: nil,
                    resultBadge: nil,
                    resultBadgeTone: nil,
                    priority: 11,
                    isBlockbuster: true,
                    payload: .retirement(retiree: retiree)
                ))
            }
            let coachCount = report.retirees.filter(\.becameCoach).count
            let coachNote = coachCount > 0 ? "，其中 \(coachCount) 人转任教练" : ""
            let involvesUser = report.retirees.contains { $0.lastTeamID == userTeamID }
            entries.append(NewsCenterEntry(
                id: "nc-retire-summary-\(leagueCalendar.startYear)",
                date: retirementDate,
                involvesUser: involvesUser,
                headline: "本季共 \(report.retirees.count) 名球员退役\(coachNote)",
                detail: "点开前往「退役与成长」查看完整名单",
                tag: "退役汇总",
                tagTone: .gold,
                scoreLabel: nil,
                resultBadge: nil,
                resultBadgeTone: nil,
                priority: 39,
                isBlockbuster: false,
                payload: .retirementSummary(
                    total: report.retirees.count,
                    becameCoach: coachCount,
                    hallOfFameCount: hofRetirees.count
                )
            ))
        }

        return entries.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            if lhs.priority != rhs.priority { return lhs.priority < rhs.priority }
            return lhs.id < rhs.id
        }
    }

    private func bestHighlight(in result: GameResult) -> NewsHighlightLine? {
        let isOvertime = result.home.periods.count > 4 || result.away.periods.count > 4
        let candidates: [(Int, PlayerLine)] = result.home.players.map { (result.home.teamID, $0) }
            + result.away.players.map { (result.away.teamID, $0) }
        var best: NewsHighlightLine?
        for (teamID, line) in candidates {
            let isTripleDouble = line.points >= 10 && line.rebounds >= 10 && line.assists >= 10
            guard line.points >= 45 || isTripleDouble else { continue }
            let candidate = NewsHighlightLine(
                playerID: line.playerID,
                playerName: line.name,
                teamID: teamID,
                points: line.points,
                rebounds: line.rebounds,
                assists: line.assists,
                isTripleDouble: isTripleDouble,
                isOvertime: isOvertime
            )
            if let current = best {
                let currentScore = current.points * 2 + current.rebounds + current.assists
                let candidateScore = candidate.points * 2 + candidate.rebounds + candidate.assists
                if candidateScore > currentScore || (candidateScore == currentScore && candidate.playerID < current.playerID) {
                    best = candidate
                }
            } else {
                best = candidate
            }
        }
        return best
    }

    private func compactTradeAssets(_ assets: [TradeAssetSnapshot]) -> String {
        guard !assets.isEmpty else { return "选秀权" }
        return assets.map { asset in
            switch asset {
            case .player(let player):
                return "\(player.name)（\(player.rating)）"
            case .pick(let pick):
                return "\(pick.draftYear) \(pick.round == 1 ? "首轮" : "次轮")"
            }
        }.joined(separator: "、")
    }

    private func parseNewsOverall(in text: String) -> Int? {
        guard let opening = text.range(of: "（"),
              let closing = text[opening.upperBound...].firstIndex(of: "）") else { return nil }
        return Int(text[opening.upperBound..<closing])
    }

    private func matchPlayer(in text: String, namesByInitial: [Character: [Int]]) -> Player? {
        let candidates = Set(text).flatMap { namesByInitial[$0] ?? [] }
        let best = candidates.filter { text.contains(players[$0].name) }.max { left, right in
            let lhs = players[left], rhs = players[right]
            if lhs.name.count != rhs.name.count { return lhs.name.count < rhs.name.count }
            if lhs.rating != rhs.rating { return lhs.rating < rhs.rating }
            return left > right
        }
        return best.map { players[$0] }
    }
}
