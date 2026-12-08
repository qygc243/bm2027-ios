import Foundation

public enum PlayerLeaderMetric: String, CaseIterable, Identifiable, Sendable {
    case points
    case rebounds
    case assists
    case steals
    case blocks
    case fieldGoalPct
    case threePointPct
    case freeThrowPct
    case efficiency
    case minutes

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .points: return "得分"
        case .rebounds: return "篮板"
        case .assists: return "助攻"
        case .steals: return "抢断"
        case .blocks: return "盖帽"
        case .fieldGoalPct: return "投篮%"
        case .threePointPct: return "三分%"
        case .freeThrowPct: return "罚球%"
        case .efficiency: return "效率"
        case .minutes: return "时间"
        }
    }

    public var isPercentage: Bool {
        switch self {
        case .fieldGoalPct, .threePointPct, .freeThrowPct:
            return true
        default:
            return false
        }
    }

    public func columnTitle(perGame: Bool) -> String {
        switch self {
        case .points: return perGame ? "场均得分" : "总得分"
        case .rebounds: return perGame ? "场均篮板" : "总篮板"
        case .assists: return perGame ? "场均助攻" : "总助攻"
        case .steals: return perGame ? "场均抢断" : "总抢断"
        case .blocks: return perGame ? "场均盖帽" : "总盖帽"
        case .fieldGoalPct: return "投篮命中率"
        case .threePointPct: return "三分命中率"
        case .freeThrowPct: return "罚球命中率"
        case .efficiency: return perGame ? "场均效率" : "总效率"
        case .minutes: return perGame ? "场均时间" : "总时间"
        }
    }

    public func footerNote(perGame: Bool) -> String {
        switch self {
        case .fieldGoalPct:
            return perGame
                ? "投篮命中率达标：出场 ≥ 50% 球队场次且场均出手 ≥ 5.0 次"
                : "点击或长按球员查看详情 · 至少有 1 次投篮出手"
        case .threePointPct:
            return perGame
                ? "三分命中率达标：出场 ≥ 50% 球队场次且场均三分出手 ≥ 2.0 次"
                : "点击或长按球员查看详情 · 至少有 1 次三分出手"
        case .freeThrowPct:
            return perGame
                ? "罚球命中率达标：出场 ≥ 50% 球队场次且场均罚球 ≥ 1.5 次"
                : "点击或长按球员查看详情 · 至少有 1 次罚球出手"
        case .efficiency:
            return "效率值 = 得分+篮板+助攻+抢断+盖帽-打铁-失误"
        default:
            return perGame
                ? "点击或长按球员查看详情 · 达标门槛：出场 ≥ 50% 球队场次"
                : "点击或长按球员查看详情 · 按赛季累计总数排序"
        }
    }
}

public enum TeamLeaderMetric: String, CaseIterable, Identifiable, Sendable {
    case pointsFor
    case pointsAgainst
    case pointDiff
    case rebounds
    case assists
    case steals
    case blocks
    case fieldGoalPct
    case threePointPct

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .pointsFor: return "场均得分"
        case .pointsAgainst: return "场均失分"
        case .pointDiff: return "净胜分"
        case .rebounds: return "篮板"
        case .assists: return "助攻"
        case .steals: return "抢断"
        case .blocks: return "盖帽"
        case .fieldGoalPct: return "投篮%"
        case .threePointPct: return "三分%"
        }
    }

    public var columnTitle: String {
        switch self {
        case .pointsFor: return "场均得分"
        case .pointsAgainst: return "场均失分"
        case .pointDiff: return "场均净胜"
        case .rebounds: return "场均篮板"
        case .assists: return "场均助攻"
        case .steals: return "场均抢断"
        case .blocks: return "场均盖帽"
        case .fieldGoalPct: return "投篮命中率"
        case .threePointPct: return "三分命中率"
        }
    }

    public var lowerIsBetter: Bool {
        self == .pointsAgainst
    }
}

public struct PlayerLeaderEntry: Identifiable, Equatable, Sendable {
    public let id: Int
    public let rank: Int
    public let playerID: Int
    public let name: String
    public let teamID: Int
    public let teamName: String
    public let teamCode: String
    public let position: Position
    public let rating: Int
    public let games: Int
    public let primaryValue: Double
    public let formattedValue: String
    public let secondaryText: String
}

public struct TeamLeaderEntry: Identifiable, Equatable, Sendable {
    public let id: Int
    public let rank: Int
    public let teamID: Int
    public let teamName: String
    public let teamCode: String
    public let conference: Conference
    public let conferenceRank: Int
    public let wins: Int
    public let losses: Int
    public let games: Int
    public let primaryValue: Double
    public let formattedValue: String
    public let secondaryText: String
}

public extension Season {
    func playerLeaders(
        metric: PlayerLeaderMetric,
        postseason: Bool = false,
        perGame: Bool = true,
        position: Position? = nil,
        limit: Int = 50
    ) -> [PlayerLeaderEntry] {
        let sourceGames = postseason ? postseasonResults : results
        guard !sourceGames.isEmpty else { return [] }

        struct Acc {
            var games = 0
            var minutes = 0
            var points = 0
            var rebounds = 0
            var assists = 0
            var steals = 0
            var blocks = 0
            var turnovers = 0
            var fgm = 0
            var fga = 0
            var tpm = 0
            var tpa = 0
            var ftm = 0
            var fta = 0
            var lastTeamID = 0
        }

        var teamGamesPlayed: [Int: Int] = [:]
        var statsByPlayer: [Int: Acc] = [:]

        for game in sourceGames {
            for side in [game.home, game.away] {
                teamGamesPlayed[side.teamID, default: 0] += 1
                for line in side.players where line.minutes > 0 {
                    var acc = statsByPlayer[line.playerID] ?? Acc()
                    acc.games += 1
                    acc.minutes += line.minutes
                    acc.points += line.points
                    acc.rebounds += line.rebounds
                    acc.assists += line.assists
                    acc.steals += line.steals
                    acc.blocks += line.blocks
                    acc.turnovers += line.turnovers
                    acc.fgm += line.made
                    acc.fga += line.attempted
                    acc.tpm += line.threeMade
                    acc.tpa += line.threeAttempted
                    acc.ftm += line.freeThrowsMade
                    acc.fta += line.freeThrowsAttempted
                    acc.lastTeamID = side.teamID
                    statsByPlayer[line.playerID] = acc
                }
            }
        }

        let playersByID = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0) })
        let teamsByID = Dictionary(uniqueKeysWithValues: teams.map { ($0.id, $0) })

        struct RawRow {
            let playerID: Int
            let name: String
            let teamID: Int
            let teamName: String
            let teamCode: String
            let position: Position
            let rating: Int
            let games: Int
            let primaryValue: Double
            let formattedValue: String
            let secondaryText: String
        }

        var raw: [RawRow] = []
        raw.reserveCapacity(statsByPlayer.count)

        for (pid, acc) in statsByPlayer {
            guard acc.games > 0, let player = playersByID[pid] else { continue }
            if let position, player.position != position { continue }

            let activeTeamID = player.teamID > 0 ? player.teamID : acc.lastTeamID
            let team = teamsByID[activeTeamID]
            let teamGames = max(1, teamGamesPlayed[activeTeamID] ?? acc.games)
            let g = Double(acc.games)

            if perGame {
                let minGames = max(1, Int((Double(teamGames) * 0.5).rounded(.down)))
                guard acc.games >= minGames else { continue }
            }

            let fgPct = acc.fga > 0 ? Double(acc.fgm) / Double(acc.fga) * 100 : 0
            let tpPct = acc.tpa > 0 ? Double(acc.tpm) / Double(acc.tpa) * 100 : 0
            let ftPct = acc.fta > 0 ? Double(acc.ftm) / Double(acc.fta) * 100 : 0
            let effTotal = acc.points + acc.rebounds + acc.assists + acc.steals + acc.blocks
                - (acc.fga - acc.fgm) - (acc.fta - acc.ftm) - acc.turnovers

            let primary: Double
            let formatted: String
            let secondary: String

            switch metric {
            case .points:
                primary = perGame ? Double(acc.points) / g : Double(acc.points)
                formatted = perGame ? String(format: "%.1f", primary) : "\(acc.points)"
                secondary = String(format: "%.1f%% 投篮", fgPct)
            case .rebounds:
                primary = perGame ? Double(acc.rebounds) / g : Double(acc.rebounds)
                formatted = perGame ? String(format: "%.1f", primary) : "\(acc.rebounds)"
                secondary = String(format: "%.1f分 %.1f助", Double(acc.points) / g, Double(acc.assists) / g)
            case .assists:
                primary = perGame ? Double(acc.assists) / g : Double(acc.assists)
                formatted = perGame ? String(format: "%.1f", primary) : "\(acc.assists)"
                secondary = String(format: "%.1f分 %.1f失误", Double(acc.points) / g, Double(acc.turnovers) / g)
            case .steals:
                primary = perGame ? Double(acc.steals) / g : Double(acc.steals)
                formatted = perGame ? String(format: "%.1f", primary) : "\(acc.steals)"
                secondary = String(format: "%.1f帽 %.1f分", Double(acc.blocks) / g, Double(acc.points) / g)
            case .blocks:
                primary = perGame ? Double(acc.blocks) / g : Double(acc.blocks)
                formatted = perGame ? String(format: "%.1f", primary) : "\(acc.blocks)"
                secondary = String(format: "%.1f板 %.1f断", Double(acc.rebounds) / g, Double(acc.steals) / g)
            case .fieldGoalPct:
                if perGame {
                    guard Double(acc.fga) / g >= 5.0 else { continue }
                } else {
                    guard acc.fga > 0 else { continue }
                }
                primary = fgPct
                formatted = String(format: "%.1f%%", fgPct)
                secondary = perGame
                    ? String(format: "%.1f / %.1f", Double(acc.fgm) / g, Double(acc.fga) / g)
                    : "\(acc.fgm) / \(acc.fga)"
            case .threePointPct:
                if perGame {
                    guard Double(acc.tpa) / g >= 2.0 else { continue }
                } else {
                    guard acc.tpa > 0 else { continue }
                }
                primary = tpPct
                formatted = String(format: "%.1f%%", tpPct)
                secondary = perGame
                    ? String(format: "%.1f / %.1f", Double(acc.tpm) / g, Double(acc.tpa) / g)
                    : "\(acc.tpm) / \(acc.tpa)"
            case .freeThrowPct:
                if perGame {
                    guard Double(acc.fta) / g >= 1.5 else { continue }
                } else {
                    guard acc.fta > 0 else { continue }
                }
                primary = ftPct
                formatted = String(format: "%.1f%%", ftPct)
                secondary = perGame
                    ? String(format: "%.1f / %.1f", Double(acc.ftm) / g, Double(acc.fta) / g)
                    : "\(acc.ftm) / \(acc.fta)"
            case .efficiency:
                primary = perGame ? Double(effTotal) / g : Double(effTotal)
                formatted = perGame ? String(format: "%.1f", primary) : "\(effTotal)"
                secondary = String(format: "%.1f分 %.1f板", Double(acc.points) / g, Double(acc.rebounds) / g)
            case .minutes:
                primary = perGame ? Double(acc.minutes) / g : Double(acc.minutes)
                formatted = perGame ? String(format: "%.1f", primary) : "\(acc.minutes)"
                secondary = String(format: "%.1f分 %.1f板", Double(acc.points) / g, Double(acc.rebounds) / g)
            }

            raw.append(RawRow(
                playerID: player.id,
                name: player.name,
                teamID: activeTeamID,
                teamName: team?.name ?? "自由球员",
                teamCode: team?.code ?? "FA",
                position: player.position,
                rating: player.rating,
                games: acc.games,
                primaryValue: primary,
                formattedValue: formatted,
                secondaryText: secondary
            ))
        }

        raw.sort {
            if abs($0.primaryValue - $1.primaryValue) > 0.0001 {
                return $0.primaryValue > $1.primaryValue
            }
            if $0.rating != $1.rating { return $0.rating > $1.rating }
            return $0.playerID < $1.playerID
        }

        return raw.prefix(limit).enumerated().map { idx, row in
            PlayerLeaderEntry(
                id: row.playerID,
                rank: idx + 1,
                playerID: row.playerID,
                name: row.name,
                teamID: row.teamID,
                teamName: row.teamName,
                teamCode: row.teamCode,
                position: row.position,
                rating: row.rating,
                games: row.games,
                primaryValue: row.primaryValue,
                formattedValue: row.formattedValue,
                secondaryText: row.secondaryText
            )
        }
    }

    func teamLeaders(
        metric: TeamLeaderMetric,
        postseason: Bool = false
    ) -> [TeamLeaderEntry] {
        let sourceGames = postseason ? postseasonResults : results
        guard !sourceGames.isEmpty else { return [] }

        struct TeamAcc {
            var games = 0
            var wins = 0
            var losses = 0
            var ptsFor = 0
            var ptsAgainst = 0
            var reb = 0
            var ast = 0
            var stl = 0
            var blk = 0
            var fgm = 0
            var fga = 0
            var tpm = 0
            var tpa = 0
        }

        var accByTeam: [Int: TeamAcc] = [:]

        for game in sourceGames {
            for (own, opp) in [(game.home, game.away), (game.away, game.home)] {
                var t = accByTeam[own.teamID] ?? TeamAcc()
                t.games += 1
                t.ptsFor += own.points
                t.ptsAgainst += opp.points
                if own.points > opp.points { t.wins += 1 } else { t.losses += 1 }
                for line in own.players {
                    t.reb += line.rebounds
                    t.ast += line.assists
                    t.stl += line.steals
                    t.blk += line.blocks
                    t.fgm += line.made
                    t.fga += line.attempted
                    t.tpm += line.threeMade
                    t.tpa += line.threeAttempted
                }
                accByTeam[own.teamID] = t
            }
        }

        let eastRank = Dictionary(uniqueKeysWithValues: standings(.east).enumerated().map { ($1.teamID, $0 + 1) })
        let westRank = Dictionary(uniqueKeysWithValues: standings(.west).enumerated().map { ($1.teamID, $0 + 1) })

        struct RawTeamRow {
            let team: Team
            let confRank: Int
            let wins: Int
            let losses: Int
            let games: Int
            let primaryValue: Double
            let formattedValue: String
            let secondaryText: String
        }

        var raw: [RawTeamRow] = []
        for team in teams {
            guard let acc = accByTeam[team.id], acc.games > 0 else { continue }
            let g = Double(acc.games)
            let pf = Double(acc.ptsFor) / g
            let pa = Double(acc.ptsAgainst) / g
            let diff = pf - pa
            let fgPct = acc.fga > 0 ? Double(acc.fgm) / Double(acc.fga) * 100 : 0
            let tpPct = acc.tpa > 0 ? Double(acc.tpm) / Double(acc.tpa) * 100 : 0

            let primary: Double
            let formatted: String
            let secondary: String

            switch metric {
            case .pointsFor:
                primary = pf
                formatted = String(format: "%.1f", pf)
                secondary = String(format: "失 %.1f · %.1f%%", pa, fgPct)
            case .pointsAgainst:
                primary = pa
                formatted = String(format: "%.1f", pa)
                secondary = String(format: "得 %.1f · %+.1f", pf, diff)
            case .pointDiff:
                primary = diff
                formatted = String(format: "%+.1f", diff)
                secondary = String(format: "%.1f / %.1f", pf, pa)
            case .rebounds:
                primary = Double(acc.reb) / g
                formatted = String(format: "%.1f", primary)
                secondary = String(format: "助 %.1f · 帽 %.1f", Double(acc.ast) / g, Double(acc.blk) / g)
            case .assists:
                primary = Double(acc.ast) / g
                formatted = String(format: "%.1f", primary)
                secondary = String(format: "得 %.1f · %.1f%%", pf, fgPct)
            case .steals:
                primary = Double(acc.stl) / g
                formatted = String(format: "%.1f", primary)
                secondary = String(format: "失分 %.1f", pa)
            case .blocks:
                primary = Double(acc.blk) / g
                formatted = String(format: "%.1f", primary)
                secondary = String(format: "篮板 %.1f", Double(acc.reb) / g)
            case .fieldGoalPct:
                primary = fgPct
                formatted = String(format: "%.1f%%", fgPct)
                secondary = String(format: "三分 %.1f%%", tpPct)
            case .threePointPct:
                primary = tpPct
                formatted = String(format: "%.1f%%", tpPct)
                secondary = String(format: "场均 %.1f 中", Double(acc.tpm) / g)
            }

            let rankMap = team.conference == .east ? eastRank : westRank
            raw.append(RawTeamRow(
                team: team,
                confRank: rankMap[team.id] ?? 0,
                wins: acc.wins,
                losses: acc.losses,
                games: acc.games,
                primaryValue: primary,
                formattedValue: formatted,
                secondaryText: secondary
            ))
        }

        raw.sort {
            if abs($0.primaryValue - $1.primaryValue) > 0.0001 {
                return metric.lowerIsBetter
                    ? $0.primaryValue < $1.primaryValue
                    : $0.primaryValue > $1.primaryValue
            }
            return $0.team.id < $1.team.id
        }

        return raw.enumerated().map { idx, row in
            TeamLeaderEntry(
                id: row.team.id,
                rank: idx + 1,
                teamID: row.team.id,
                teamName: row.team.name,
                teamCode: row.team.code,
                conference: row.team.conference,
                conferenceRank: row.confRank,
                wins: row.wins,
                losses: row.losses,
                games: row.games,
                primaryValue: row.primaryValue,
                formattedValue: row.formattedValue,
                secondaryText: row.secondaryText
            )
        }
    }
}
