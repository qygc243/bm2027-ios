import Foundation

public struct TeamCoachPlan: Codable, Equatable, Sendable {
    public var starPlayerIDs: [Int]
    public var playmakerID: Int?
    public var futureStarID: Int?
    public var futureCoachID: Int?
    /// 0.0 = 侧重进攻, 0.5 = 均衡, 1.0 = 侧重防守
    public var overallStyle: Double
    /// 0.0 = 低位强攻, 0.5 = 均衡, 1.0 = 高位空间
    public var attackZone: Double
    /// 0.0 = 中距离, 0.5 = 均衡, 1.0 = 三分球
    public var shotPreference: Double
    /// 0.0 = 内线护框, 0.5 = 均衡, 1.0 = 外线压迫
    public var defenseStrategy: Double

    public init(
        starPlayerIDs: [Int] = [],
        playmakerID: Int? = nil,
        futureStarID: Int? = nil,
        futureCoachID: Int? = nil,
        overallStyle: Double = 0.5,
        attackZone: Double = 0.5,
        shotPreference: Double = 0.5,
        defenseStrategy: Double = 0.5
    ) {
        self.starPlayerIDs = Array(starPlayerIDs.prefix(2))
        self.playmakerID = playmakerID
        self.futureStarID = futureStarID
        self.futureCoachID = futureCoachID
        self.overallStyle = min(1, max(0, overallStyle))
        self.attackZone = min(1, max(0, attackZone))
        self.shotPreference = min(1, max(0, shotPreference))
        self.defenseStrategy = min(1, max(0, defenseStrategy))
    }

    public static func defaultPlan(for coach: Coach?, roster: [Player]) -> TeamCoachPlan {
        let sortedStars = roster.sorted {
            if $0.rating != $1.rating { return $0.rating > $1.rating }
            return $0.id < $1.id
        }
        let stars = Array(sortedStars.prefix(2).map(\.id))
        let playmaker = roster.max {
            if $0.passing != $1.passing { return $0.passing < $1.passing }
            return $0.rating < $1.rating
        }?.id
        let youngStar = roster
            .filter { $0.age < 25 }
            .max {
                if $0.potential != $1.potential { return $0.potential < $1.potential }
                return $0.rating < $1.rating
            }?.id

        let overallStyle: Double
        let attackZone: Double
        let shotPreference: Double
        let defenseStrategy: Double
        if let coach {
            let diff = Double(coach.defenseBase - coach.offenseBase)
            overallStyle = min(1, max(0, 0.5 + diff / 16.0))
            attackZone = min(1, max(0, 0.5 + Double(40 - coach.shotInsideBase) / 10.0))
            shotPreference = min(1, max(0, 0.5 + Double(coach.shotThreeBase - 40) / 10.0))
            defenseStrategy = min(1, max(0, 0.5 + Double(coach.defenseBase - 40) / 10.0))
        } else {
            overallStyle = 0.5
            attackZone = 0.5
            shotPreference = 0.5
            defenseStrategy = 0.5
        }

        return TeamCoachPlan(
            starPlayerIDs: stars,
            playmakerID: playmaker,
            futureStarID: youngStar,
            futureCoachID: nil,
            overallStyle: overallStyle,
            attackZone: attackZone,
            shotPreference: shotPreference,
            defenseStrategy: defenseStrategy
        )
    }

    public func sanitized(roster: [Player]) -> TeamCoachPlan {
        let byID = Dictionary(uniqueKeysWithValues: roster.map { ($0.id, $0) })
        var uniqueStars: [Int] = []
        for id in starPlayerIDs where byID[id] != nil && !uniqueStars.contains(id) {
            uniqueStars.append(id)
            if uniqueStars.count == 2 { break }
        }
        let validPlaymaker: Int? = playmakerID.flatMap { byID[$0] != nil ? $0 : nil }
        let validFutureStar: Int? = futureStarID.flatMap { id -> Int? in
            guard let player = byID[id], player.age < 25 else { return nil }
            return id
        }
        let validFutureCoach: Int? = futureCoachID.flatMap { id -> Int? in
            guard let player = byID[id], player.age >= 30 else { return nil }
            return id
        }
        return TeamCoachPlan(
            starPlayerIDs: uniqueStars,
            playmakerID: validPlaymaker,
            futureStarID: validFutureStar,
            futureCoachID: validFutureCoach,
            overallStyle: overallStyle,
            attackZone: attackZone,
            shotPreference: shotPreference,
            defenseStrategy: defenseStrategy
        )
    }
}

public struct TeamPlayerStatRow: Identifiable, Equatable, Sendable {
    public let id: Int
    public let name: String
    public let position: Position
    public let rating: Int
    public let games: Int
    public let minutes: Int
    public let points: Int
    public let rebounds: Int
    public let assists: Int
    public let steals: Int
    public let blocks: Int
    public let turnovers: Int
    public let fouls: Int
    public let fgm: Int
    public let fga: Int
    public let tpm: Int
    public let tpa: Int
    public let ftm: Int
    public let fta: Int

    public var minutesPerGame: Double { games > 0 ? Double(minutes) / Double(games) : 0 }
    public var pointsPerGame: Double { games > 0 ? Double(points) / Double(games) : 0 }
    public var reboundsPerGame: Double { games > 0 ? Double(rebounds) / Double(games) : 0 }
    public var assistsPerGame: Double { games > 0 ? Double(assists) / Double(games) : 0 }
    public var stealsPerGame: Double { games > 0 ? Double(steals) / Double(games) : 0 }
    public var blocksPerGame: Double { games > 0 ? Double(blocks) / Double(games) : 0 }
    public var turnoversPerGame: Double { games > 0 ? Double(turnovers) / Double(games) : 0 }
    public var fieldGoalPct: Double { fga > 0 ? Double(fgm) / Double(fga) : 0 }
    public var threePointPct: Double { tpa > 0 ? Double(tpm) / Double(tpa) : 0 }
    public var freeThrowPct: Double { fta > 0 ? Double(ftm) / Double(fta) : 0 }
    public var efficiencyPerGame: Double {
        guard games > 0 else { return 0 }
        let missedFG = max(0, fga - fgm)
        let missedFT = max(0, fta - ftm)
        let total = points + rebounds + assists + steals + blocks - missedFG - missedFT - turnovers
        return Double(total) / Double(games)
    }
}

public struct TeamStatsSummary: Equatable, Sendable {
    public let games: Int
    public let pointsForPerGame: Double
    public let pointsAgainstPerGame: Double
    public let reboundsPerGame: Double
    public let assistsPerGame: Double
    public let stealsPerGame: Double
    public let blocksPerGame: Double
    public let turnoversPerGame: Double
    public let fieldGoalPct: Double
    public let threePointPct: Double
    public let freeThrowPct: Double
    public let rows: [TeamPlayerStatRow]
}

public struct TeamSalaryRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let playerID: Int?
    public let coachID: Int?
    public let name: String
    public let subtitle: String
    public let isExpiring: Bool
    public let isRenewed: Bool
    /// 未来 4 年薪资（nil 表示该年无合同）
    public let yearlySalaries: [Int?]

    public var currentSalary: Int { yearlySalaries.first.flatMap { $0 } ?? 0 }
}

public struct TeamFinancesSnapshot: Equatable, Sendable {
    public let currentPayroll: Int
    public let salaryCap: Int
    public let hardCap: Int
    public let capSpace: Int
    public let deadMoney: Int
    public let midLevelExceptionAmount: Int
    public let midLevelExceptionAvailable: Bool
    public let rosterCount: Int
    public let rosterMax: Int
    public let yearlyTotals: [Int]
    public let coachRow: TeamSalaryRow?
    public let playerRows: [TeamSalaryRow]
}

public struct TeamStarSummary: Identifiable, Equatable, Sendable {
    public let id: Int
    public let name: String
    public let position: Position
    public let rating: Int
    public let pointsPerGame: Double
    public let reboundsPerGame: Double
    public let assistsPerGame: Double
}

public struct TeamInfoSnapshot: Sendable {
    public let strategyLabel: String
    public let wins: Int
    public let losses: Int
    public let homeWins: Int
    public let homeLosses: Int
    public let awayWins: Int
    public let awayLosses: Int
    public let conferenceRank: Int
    public let offenseRank: Int?
    public let defenseRank: Int?
    public let playoffWins: Int
    public let coach: Coach?
    public let topStars: [TeamStarSummary]
    public let draftPicks: [TradePick]
    public let championships: Int
    public let conferenceTitles: Int
    public let regularSeasonFirsts: Int
}

public extension Season {
    func effectiveCoachPlan() -> TeamCoachPlan {
        let roster = roster(userTeamID)
        let coach = coaches.first { $0.teamID == userTeamID && !$0.retired }
        if let plan = teamCoachPlan {
            return plan.sanitized(roster: roster)
        }
        return TeamCoachPlan.defaultPlan(for: coach, roster: roster)
    }

    mutating func updateCoachPlan(_ plan: TeamCoachPlan) {
        let roster = roster(userTeamID)
        teamCoachPlan = plan.sanitized(roster: roster)
    }

    func teamStats(teamID: Int, postseason: Bool = false) -> TeamStatsSummary {
        let source = postseason ? postseasonResults : results
        let teamGames = source.filter { $0.fixture.includes(teamID) }
        let playerByID = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0) })

        struct Acc {
            var name: String
            var games = 0
            var minutes = 0
            var points = 0
            var rebounds = 0
            var assists = 0
            var steals = 0
            var blocks = 0
            var turnovers = 0
            var fouls = 0
            var fgm = 0
            var fga = 0
            var tpm = 0
            var tpa = 0
            var ftm = 0
            var fta = 0
        }

        var map: [Int: Acc] = [:]
        var pointsFor = 0
        var pointsAgainst = 0
        var totalReb = 0
        var totalAst = 0
        var totalStl = 0
        var totalBlk = 0
        var totalTov = 0
        var totalFGM = 0
        var totalFGA = 0
        var totalTPM = 0
        var totalTPA = 0
        var totalFTM = 0
        var totalFTA = 0

        for result in teamGames {
            let own = result.home.teamID == teamID ? result.home : result.away
            let opp = result.home.teamID == teamID ? result.away : result.home
            pointsFor += own.points
            pointsAgainst += opp.points
            for line in own.players where line.minutes > 0 {
                var acc = map[line.playerID] ?? Acc(name: line.name)
                acc.games += 1
                acc.minutes += line.minutes
                acc.points += line.points
                acc.rebounds += line.rebounds
                acc.assists += line.assists
                acc.steals += line.steals
                acc.blocks += line.blocks
                acc.turnovers += line.turnovers
                acc.fouls += line.fouls
                acc.fgm += line.made
                acc.fga += line.attempted
                acc.tpm += line.threeMade
                acc.tpa += line.threeAttempted
                acc.ftm += line.freeThrowsMade
                acc.fta += line.freeThrowsAttempted
                map[line.playerID] = acc

                totalReb += line.rebounds
                totalAst += line.assists
                totalStl += line.steals
                totalBlk += line.blocks
                totalTov += line.turnovers
                totalFGM += line.made
                totalFGA += line.attempted
                totalTPM += line.threeMade
                totalTPA += line.threeAttempted
                totalFTM += line.freeThrowsMade
                totalFTA += line.freeThrowsAttempted
            }
        }

        let rows: [TeamPlayerStatRow] = map.compactMap { playerID, acc in
            let player = playerByID[playerID]
            return TeamPlayerStatRow(
                id: playerID,
                name: player?.name ?? acc.name,
                position: player?.position ?? .smallForward,
                rating: player?.rating ?? 0,
                games: acc.games,
                minutes: acc.minutes,
                points: acc.points,
                rebounds: acc.rebounds,
                assists: acc.assists,
                steals: acc.steals,
                blocks: acc.blocks,
                turnovers: acc.turnovers,
                fouls: acc.fouls,
                fgm: acc.fgm,
                fga: acc.fga,
                tpm: acc.tpm,
                tpa: acc.tpa,
                ftm: acc.ftm,
                fta: acc.fta
            )
        }.sorted { lhs, rhs in
            if lhs.pointsPerGame != rhs.pointsPerGame { return lhs.pointsPerGame > rhs.pointsPerGame }
            return lhs.id < rhs.id
        }

        let g = teamGames.count
        return TeamStatsSummary(
            games: g,
            pointsForPerGame: g > 0 ? Double(pointsFor) / Double(g) : 0,
            pointsAgainstPerGame: g > 0 ? Double(pointsAgainst) / Double(g) : 0,
            reboundsPerGame: g > 0 ? Double(totalReb) / Double(g) : 0,
            assistsPerGame: g > 0 ? Double(totalAst) / Double(g) : 0,
            stealsPerGame: g > 0 ? Double(totalStl) / Double(g) : 0,
            blocksPerGame: g > 0 ? Double(totalBlk) / Double(g) : 0,
            turnoversPerGame: g > 0 ? Double(totalTov) / Double(g) : 0,
            fieldGoalPct: totalFGA > 0 ? Double(totalFGM) / Double(totalFGA) : 0,
            threePointPct: totalTPA > 0 ? Double(totalTPM) / Double(totalTPA) : 0,
            freeThrowPct: totalFTA > 0 ? Double(totalFTM) / Double(totalFTA) : 0,
            rows: rows
        )
    }

    func teamFinances(teamID: Int) -> TeamFinancesSnapshot {
        let roster = roster(teamID).sorted {
            if $0.salary != $1.salary { return $0.salary > $1.salary }
            return $0.rating > $1.rating
        }
        let coach = coaches.first { $0.teamID == teamID && !$0.retired }
        let cap = salaryCap
        let hard = hardCap
        let payroll = payroll(teamID)
        let penalty = salaryPenalties[teamID] ?? 0
        let mleUsed = midLevelExceptionUsedTeamIDs.contains(teamID)

        func yearly(salary: Int, years: Int, pending: PendingContract?) -> [Int?] {
            var result: [Int?] = Array(repeating: nil, count: 4)
            let activeYears = max(0, years)
            for idx in 0..<min(4, activeYears) {
                result[idx] = salary
            }
            if let pending, activeYears < 4 {
                for offset in 0..<pending.years {
                    let slot = activeYears + offset
                    if slot < 4 {
                        result[slot] = pending.salary
                    }
                }
            }
            return result
        }

        let coachRow: TeamSalaryRow? = coach.map { coach in
            let years = yearly(salary: coach.salary, years: coach.contractYears, pending: coach.pendingContract)
            return TeamSalaryRow(
                id: "coach-\(coach.id)",
                playerID: nil,
                coachID: coach.id,
                name: coach.name,
                subtitle: "主教练 · 剩 \(coach.contractYears) 年",
                isExpiring: coach.contractYears <= 1 && coach.pendingContract == nil,
                isRenewed: coach.pendingContract != nil,
                yearlySalaries: years
            )
        }

        let playerRows: [TeamSalaryRow] = roster.map { player in
            let years = yearly(salary: player.salary, years: player.contractYears, pending: player.pendingContract)
            let isRenewed = player.pendingContract != nil
            let isExpiring = player.contractYears <= 1 && !isRenewed
            var parts = [player.position.code, "综评 \(player.rating)"]
            if isRenewed {
                parts.append("已续约")
            } else if isExpiring {
                parts.append("到期")
            }
            return TeamSalaryRow(
                id: "player-\(player.id)",
                playerID: player.id,
                coachID: nil,
                name: player.name,
                subtitle: parts.joined(separator: " · "),
                isExpiring: isExpiring,
                isRenewed: isRenewed,
                yearlySalaries: years
            )
        }

        var totals = [penalty, 0, 0, 0]
        if let coachRow {
            for idx in 0..<4 {
                totals[idx] += coachRow.yearlySalaries[idx] ?? 0
            }
        }
        for row in playerRows {
            for idx in 0..<4 {
                totals[idx] += row.yearlySalaries[idx] ?? 0
            }
        }

        return TeamFinancesSnapshot(
            currentPayroll: payroll,
            salaryCap: cap,
            hardCap: hard,
            capSpace: cap - payroll,
            deadMoney: penalty,
            midLevelExceptionAmount: midLevelExceptionAmount,
            midLevelExceptionAvailable: !mleUsed,
            rosterCount: roster.count,
            rosterMax: SalaryRules.rosterMax,
            yearlyTotals: totals,
            coachRow: coachRow,
            playerRows: playerRows
        )
    }

    func teamInfo(teamID: Int, archives: [SeasonSummary] = []) -> TeamInfoSnapshot {
        let record = records[teamID]
        var homeW = 0, homeL = 0, awayW = 0, awayL = 0
        for result in results where result.fixture.includes(teamID) {
            let won = result.winnerID == teamID
            if result.fixture.homeID == teamID {
                if won { homeW += 1 } else { homeL += 1 }
            } else {
                if won { awayW += 1 } else { awayL += 1 }
            }
        }
        let playoffW = postseasonResults.filter { $0.winnerID == teamID }.count
        let confRank = conferenceRank(of: teamID)
        let strategyLabel: String
        if confRank <= 4 {
            strategyLabel = "争冠球队"
        } else if confRank >= 11 {
            strategyLabel = "重建球队"
        } else {
            strategyLabel = "观望球队"
        }

        let avgByID = Dictionary(uniqueKeysWithValues: playerAverages(teamID: teamID).map { ($0.playerID, $0) })
        let topStars = roster(teamID)
            .sorted { lhs, rhs in
                if lhs.rating != rhs.rating { return lhs.rating > rhs.rating }
                return lhs.id < rhs.id
            }
            .prefix(3)
            .map { player in
                let avg = avgByID[player.id]
                return TeamStarSummary(
                    id: player.id,
                    name: player.name,
                    position: player.position,
                    rating: player.rating,
                    pointsPerGame: avg?.points ?? 0,
                    reboundsPerGame: avg?.rebounds ?? 0,
                    assistsPerGame: avg?.assists ?? 0
                )
            }

        let ownedPicks = tradablePicks(of: teamID)

        var allSummaries = archives
        if let currentSummary = summary, !allSummaries.contains(where: { $0.startYear == currentSummary.startYear }) {
            allSummaries.append(currentSummary)
        }
        let championships = allSummaries.filter { $0.championID == teamID }.count
        let conferenceTitles = allSummaries.filter { $0.championID == teamID || $0.runnerUpID == teamID }.count
        var regularSeasonFirsts = 0
        for item in allSummaries {
            if item.allTeams.contains(where: { $0.teamID == teamID && $0.seed == 1 }) {
                regularSeasonFirsts += 1
            }
        }

        return TeamInfoSnapshot(
            strategyLabel: strategyLabel,
            wins: record?.wins ?? 0,
            losses: record?.losses ?? 0,
            homeWins: homeW,
            homeLosses: homeL,
            awayWins: awayW,
            awayLosses: awayL,
            conferenceRank: confRank,
            offenseRank: offenseRank(of: teamID),
            defenseRank: defenseRank(of: teamID),
            playoffWins: playoffW,
            coach: coaches.first { $0.teamID == teamID && !$0.retired },
            topStars: topStars,
            draftPicks: ownedPicks,
            championships: championships,
            conferenceTitles: conferenceTitles,
            regularSeasonFirsts: regularSeasonFirsts
        )
    }
}
