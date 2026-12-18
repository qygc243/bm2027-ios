import Foundation

public struct ClassicGame: Codable, Identifiable, Sendable, Equatable {
    public enum Category: String, Codable, Sendable, CaseIterable {
        case comeback, lateLead, scoring
    }

    public let category: Category
    public let value: Int
    public let date: Date
    public let stage: String
    public let team: String
    public let opponent: String
    public let ownPeriods: [Int]
    public let opponentPeriods: [Int]
    public let detail: String
    public var id: Category { category }
    public var points: Int { ownPeriods.reduce(0, +) }
    public var allowed: Int { opponentPeriods.reduce(0, +) }
}

extension Season {
    public var classicGames: [ClassicGame] {
        classicGames(in: userResults + userPostseasonResults)
    }

    func classicGames(in games: [GameResult]) -> [ClassicGame] {
        var best: [ClassicGame.Category: ClassicGame] = [:]
        guard let name = team(userTeamID)?.name else { return [] }
        for game in games where game.fixture.includes(userTeamID) {
            let home = game.home.teamID == userTeamID
            let own = home ? game.home : game.away
            let rival = home ? game.away : game.home
            guard let opponent = team(rival.teamID)?.name else { continue }
            func record(_ category: ClassicGame.Category, _ value: Int, _ detail: @autoclosure () -> String) {
                if let prior = best[category], category == .lateLead ? value >= prior.value : value <= prior.value {
                    return
                }
                let stage = game.fixture.day <= lastDay ? "常规赛" : postseasonRoundLabel(for: game.fixture) ?? "季后赛"
                best[category] = ClassicGame(category: category, value: value, date: game.fixture.date,
                    stage: stage, team: name, opponent: opponent,
                    ownPeriods: own.periods, opponentPeriods: rival.periods, detail: detail())
            }
            if let star = own.players.max(by: { $0.points < $1.points }), star.points > 0 {
                record(.scoring, star.points, "\(star.name) · \(star.rebounds) 篮板  \(star.assists) 助攻  \(star.threeMade) 三分")
            }
            guard own.points > rival.points else { continue }
            var deficit: PlayByPlayEvent?
            var lead: PlayByPlayEvent?
            var beforeTrip = 0
            var previous: PlayByPlayEvent?
            for event in game.playByPlay where event.pointsScored > 0 {
                let margin = home ? event.scoreDiff : -event.scoreDiff
                if margin < 0 && -margin > abs(deficit?.scoreDiff ?? 0) { deficit = event }
                // A basket and its free throw(s) can turn a deficit into a lead via a tie.
                if previous?.period != event.period || previous?.clockSeconds != event.clockSeconds {
                    beforeTrip = margin + (event.teamID == userTeamID ? -event.pointsScored : event.pointsScored)
                }
                if margin <= 0 {
                    lead = nil
                } else if lead == nil && beforeTrip < 0 && event.period == own.periods.count
                            && event.period >= 4 && event.clockSeconds <= 120 && event.teamID == userTeamID {
                    lead = event
                }
                previous = event
            }
            if let event = deficit {
                let score = home ? "\(event.homeScore) : \(event.awayScore)" : "\(event.awayScore) : \(event.homeScore)"
                record(.comeback, abs(event.scoreDiff), "\(event.periodChineseLabel)  \(event.clockText) · 一度 \(score) 落后")
            }
            if let event = lead {
                let shot = event.kind == .freeThrowMade ? "罚球" : (event.kind == .madeThree ? "三分" : "两分")
                record(.lateLead, event.clockSeconds, "\(event.periodChineseLabel) · \(event.primaryPlayerName ?? name)\(shot)反超，此后一直领先")
            }
        }
        return ClassicGame.Category.allCases.compactMap { best[$0] }
    }
}
