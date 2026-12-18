import Foundation

public enum PlayEventKind: String, Codable, Hashable, Sendable {
    case periodStart
    case periodEnd
    case madeTwo
    case madeThree
    case missedShot
    case freeThrowMade
    case freeThrowMissed
    case andOne
    case offensiveRebound
    case defensiveRebound
    case turnover
    case steal
    case block
    case foul

    public var shortTag: String? {
        switch self {
        case .madeTwo: return "+2"
        case .madeThree: return "+3"
        case .andOne: return "2+1"
        case .freeThrowMade: return "+1"
        case .steal: return "抢断"
        case .block: return "盖帽"
        case .offensiveRebound: return "前板"
        case .turnover: return "失误"
        case .foul: return "犯规"
        default: return nil
        }
    }
}

public struct PlayByPlayEvent: Codable, Hashable, Identifiable, Sendable {
    public let id: Int
    public let period: Int
    public let clockSeconds: Int
    public let teamID: Int
    public let primaryPlayerID: Int?
    public let primaryPlayerName: String?
    public let secondaryPlayerID: Int?
    public let secondaryPlayerName: String?
    public let kind: PlayEventKind
    public let pointsScored: Int
    public let homeScore: Int
    public let awayScore: Int
    public let text: String
    public let isHighlight: Bool
    public let isLeadChange: Bool

    public init(
        id: Int,
        period: Int,
        clockSeconds: Int,
        teamID: Int,
        primaryPlayerID: Int? = nil,
        primaryPlayerName: String? = nil,
        secondaryPlayerID: Int? = nil,
        secondaryPlayerName: String? = nil,
        kind: PlayEventKind,
        pointsScored: Int = 0,
        homeScore: Int,
        awayScore: Int,
        text: String,
        isHighlight: Bool = false,
        isLeadChange: Bool = false
    ) {
        self.id = id
        self.period = period
        self.clockSeconds = clockSeconds
        self.teamID = teamID
        self.primaryPlayerID = primaryPlayerID
        self.primaryPlayerName = primaryPlayerName
        self.secondaryPlayerID = secondaryPlayerID
        self.secondaryPlayerName = secondaryPlayerName
        self.kind = kind
        self.pointsScored = pointsScored
        self.homeScore = homeScore
        self.awayScore = awayScore
        self.text = text
        self.isHighlight = isHighlight
        self.isLeadChange = isLeadChange
    }

    public var clockText: String {
        let clamped = max(0, clockSeconds)
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    public var periodLabel: String {
        period <= 4 ? "Q\(period)" : "OT\(period - 4)"
    }

    public var periodChineseLabel: String {
        period <= 4 ? "第 \(period) 节" : "第 \(period - 4) 加时"
    }

    public var scoreDiff: Int {
        homeScore - awayScore
    }
}

public struct LivePlayerStat: Identifiable, Hashable, Sendable {
    public let playerID: Int
    public let name: String
    public let teamID: Int
    public var points: Int = 0
    public var rebounds: Int = 0
    public var offensiveRebounds: Int = 0
    public var assists: Int = 0
    public var steals: Int = 0
    public var blocks: Int = 0
    public var turnovers: Int = 0
    public var fouls: Int = 0
    public var fgMade: Int = 0
    public var fgAttempted: Int = 0
    public var threeMade: Int = 0
    public var threeAttempted: Int = 0
    public var ftMade: Int = 0
    public var ftAttempted: Int = 0

    public var id: Int { playerID }
}

public struct LiveTeamStat: Hashable, Sendable {
    public let teamID: Int
    public var score: Int = 0
    public var fgMade: Int = 0
    public var fgAttempted: Int = 0
    public var threeMade: Int = 0
    public var threeAttempted: Int = 0
    public var ftMade: Int = 0
    public var ftAttempted: Int = 0
    public var rebounds: Int = 0
    public var offensiveRebounds: Int = 0
    public var assists: Int = 0
    public var steals: Int = 0
    public var blocks: Int = 0
    public var turnovers: Int = 0
    public var fouls: Int = 0

    public var fgPercent: Double {
        fgAttempted > 0 ? Double(fgMade) / Double(fgAttempted) * 100 : 0
    }

    public var threePercent: Double {
        threeAttempted > 0 ? Double(threeMade) / Double(threeAttempted) * 100 : 0
    }
}

public struct LiveStatsSnapshot: Sendable {
    public let homeTeam: LiveTeamStat
    public let awayTeam: LiveTeamStat
    public let homePlayers: [LivePlayerStat]
    public let awayPlayers: [LivePlayerStat]
    public let homePeriods: [Int]
    public let awayPeriods: [Int]
}

public extension GameResult {
    func nextPeriodVisibleCount(after count: Int) -> Int? {
        guard count > 0, count < playByPlay.count else { return nil }
        let period = playByPlay[count - 1].period
        return playByPlay[count...].firstIndex { $0.period > period }.map { $0 + 1 }
    }

    func livePeriodScores(upTo count: Int) -> (home: [Int], away: [Int]) {
        let event = playByPlay.prefix(max(0, count)).last
        let completed = max(0, (event?.period ?? 1) - 1)
        func periods(_ scores: [Int], total: Int) -> [Int] {
            var visible = Array(scores.prefix(completed))
            visible.append(total - visible.reduce(0, +))
            while visible.count < 4 { visible.append(0) }
            return visible
        }
        return (periods(home.periods, total: event?.homeScore ?? 0),
                periods(away.periods, total: event?.awayScore ?? 0))
    }

    func liveStats(upTo count: Int) -> LiveStatsSnapshot {
        let slice = playByPlay.prefix(max(0, min(count, playByPlay.count)))
        var homeStat = LiveTeamStat(teamID: home.teamID)
        var awayStat = LiveTeamStat(teamID: away.teamID)

        var homeMap: [Int: LivePlayerStat] = [:]
        for p in home.players {
            homeMap[p.playerID] = LivePlayerStat(playerID: p.playerID, name: p.name, teamID: home.teamID)
        }
        var awayMap: [Int: LivePlayerStat] = [:]
        for p in away.players {
            awayMap[p.playerID] = LivePlayerStat(playerID: p.playerID, name: p.name, teamID: away.teamID)
        }

        let maxPeriod = max(4, slice.last?.period ?? 1)
        var homePeriods = Array(repeating: 0, count: maxPeriod)
        var awayPeriods = Array(repeating: 0, count: maxPeriod)

        func mutatePlayer(_ id: Int?, isHome: Bool, _ body: (inout LivePlayerStat) -> Void) {
            guard let id else { return }
            if isHome, var p = homeMap[id] {
                body(&p)
                homeMap[id] = p
            } else if !isHome, var p = awayMap[id] {
                body(&p)
                awayMap[id] = p
            }
        }

        for ev in slice {
            let isHome = ev.teamID == home.teamID
            let periodIdx = max(0, ev.period - 1)
            if periodIdx >= homePeriods.count {
                homePeriods.append(contentsOf: Array(repeating: 0, count: periodIdx - homePeriods.count + 1))
                awayPeriods.append(contentsOf: Array(repeating: 0, count: periodIdx - awayPeriods.count + 1))
            }

            if ev.pointsScored > 0 {
                if isHome {
                    homeStat.score += ev.pointsScored
                    homePeriods[periodIdx] += ev.pointsScored
                } else {
                    awayStat.score += ev.pointsScored
                    awayPeriods[periodIdx] += ev.pointsScored
                }
            }

            switch ev.kind {
            case .madeTwo:
                if isHome {
                    homeStat.fgMade += 1; homeStat.fgAttempted += 1
                    if ev.secondaryPlayerID != nil { homeStat.assists += 1 }
                } else {
                    awayStat.fgMade += 1; awayStat.fgAttempted += 1
                    if ev.secondaryPlayerID != nil { awayStat.assists += 1 }
                }
                mutatePlayer(ev.primaryPlayerID, isHome: isHome) {
                    $0.points += ev.pointsScored; $0.fgMade += 1; $0.fgAttempted += 1
                }
                mutatePlayer(ev.secondaryPlayerID, isHome: isHome) { $0.assists += 1 }

            case .madeThree:
                if isHome {
                    homeStat.fgMade += 1; homeStat.fgAttempted += 1
                    homeStat.threeMade += 1; homeStat.threeAttempted += 1
                    if ev.secondaryPlayerID != nil { homeStat.assists += 1 }
                } else {
                    awayStat.fgMade += 1; awayStat.fgAttempted += 1
                    awayStat.threeMade += 1; awayStat.threeAttempted += 1
                    if ev.secondaryPlayerID != nil { awayStat.assists += 1 }
                }
                mutatePlayer(ev.primaryPlayerID, isHome: isHome) {
                    $0.points += ev.pointsScored
                    $0.fgMade += 1; $0.fgAttempted += 1
                    $0.threeMade += 1; $0.threeAttempted += 1
                }
                mutatePlayer(ev.secondaryPlayerID, isHome: isHome) { $0.assists += 1 }

            case .andOne:
                let isThree = ev.pointsScored == 3
                if isHome {
                    homeStat.fgMade += 1; homeStat.fgAttempted += 1
                    if isThree { homeStat.threeMade += 1; homeStat.threeAttempted += 1 }
                    if ev.secondaryPlayerID != nil { homeStat.assists += 1 }
                } else {
                    awayStat.fgMade += 1; awayStat.fgAttempted += 1
                    if isThree { awayStat.threeMade += 1; awayStat.threeAttempted += 1 }
                    if ev.secondaryPlayerID != nil { awayStat.assists += 1 }
                }
                mutatePlayer(ev.primaryPlayerID, isHome: isHome) {
                    $0.points += ev.pointsScored
                    $0.fgMade += 1; $0.fgAttempted += 1
                    if isThree { $0.threeMade += 1; $0.threeAttempted += 1 }
                }
                mutatePlayer(ev.secondaryPlayerID, isHome: isHome) { $0.assists += 1 }

            case .missedShot:
                let isThree = ev.text.contains("三分")
                if isHome {
                    homeStat.fgAttempted += 1
                    if isThree { homeStat.threeAttempted += 1 }
                } else {
                    awayStat.fgAttempted += 1
                    if isThree { awayStat.threeAttempted += 1 }
                }
                mutatePlayer(ev.primaryPlayerID, isHome: isHome) {
                    $0.fgAttempted += 1
                    if isThree { $0.threeAttempted += 1 }
                }

            case .block:
                // Offense missed inside shot; defense (secondaryPlayerID) blocked it
                if isHome {
                    homeStat.fgAttempted += 1
                    awayStat.blocks += 1
                } else {
                    awayStat.fgAttempted += 1
                    homeStat.blocks += 1
                }
                mutatePlayer(ev.primaryPlayerID, isHome: isHome) { $0.fgAttempted += 1 }
                mutatePlayer(ev.secondaryPlayerID, isHome: !isHome) { $0.blocks += 1 }

            case .freeThrowMade:
                if isHome { homeStat.ftMade += 1; homeStat.ftAttempted += 1 }
                else { awayStat.ftMade += 1; awayStat.ftAttempted += 1 }
                mutatePlayer(ev.primaryPlayerID, isHome: isHome) {
                    $0.points += 1; $0.ftMade += 1; $0.ftAttempted += 1
                }

            case .freeThrowMissed:
                if isHome { homeStat.ftAttempted += 1 }
                else { awayStat.ftAttempted += 1 }
                mutatePlayer(ev.primaryPlayerID, isHome: isHome) { $0.ftAttempted += 1 }

            case .offensiveRebound:
                if isHome { homeStat.rebounds += 1; homeStat.offensiveRebounds += 1 }
                else { awayStat.rebounds += 1; awayStat.offensiveRebounds += 1 }
                mutatePlayer(ev.primaryPlayerID, isHome: isHome) {
                    $0.rebounds += 1; $0.offensiveRebounds += 1
                }

            case .defensiveRebound:
                if isHome { homeStat.rebounds += 1 } else { awayStat.rebounds += 1 }
                mutatePlayer(ev.primaryPlayerID, isHome: isHome) { $0.rebounds += 1 }

            case .turnover:
                if isHome { homeStat.turnovers += 1 } else { awayStat.turnovers += 1 }
                mutatePlayer(ev.primaryPlayerID, isHome: isHome) { $0.turnovers += 1 }

            case .steal:
                // Offense committed turnover (secondaryPlayerID); defense (teamID / primaryPlayerID) stole it
                if isHome {
                    homeStat.steals += 1
                    awayStat.turnovers += 1
                } else {
                    awayStat.steals += 1
                    homeStat.turnovers += 1
                }
                mutatePlayer(ev.primaryPlayerID, isHome: isHome) { $0.steals += 1 }
                mutatePlayer(ev.secondaryPlayerID, isHome: !isHome) { $0.turnovers += 1 }

            case .foul:
                if isHome { homeStat.fouls += 1 } else { awayStat.fouls += 1 }
                mutatePlayer(ev.primaryPlayerID, isHome: isHome) { $0.fouls += 1 }

            case .periodStart, .periodEnd:
                break
            }
        }

        let sortRule: (LivePlayerStat, LivePlayerStat) -> Bool = { lhs, rhs in
            if lhs.points != rhs.points { return lhs.points > rhs.points }
            if lhs.rebounds != rhs.rebounds { return lhs.rebounds > rhs.rebounds }
            if lhs.assists != rhs.assists { return lhs.assists > rhs.assists }
            return lhs.playerID < rhs.playerID
        }

        return LiveStatsSnapshot(
            homeTeam: homeStat,
            awayTeam: awayStat,
            homePlayers: homeMap.values.sorted(by: sortRule),
            awayPlayers: awayMap.values.sorted(by: sortRule),
            homePeriods: homePeriods,
            awayPeriods: awayPeriods
        )
    }
}
