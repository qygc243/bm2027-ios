import Foundation

public struct GameFlow: Sendable {
    public struct Moment: Sendable {
        public let event: PlayByPlayEvent
        public let progress: Double
        public let runPoints: Int?
    }

    public struct Segment: Sendable {
        public let start: Int
        public let end: Int
        public let lead: Int
    }

    public private(set) var homePeak = 0
    public private(set) var awayPeak = 0
    public private(set) var changes = 0
    public private(set) var segments: [Segment] = []
    public let moments: [Moment]
    public let duration: Int

    public init?(_ game: GameResult) {
        let events = game.playByPlay
        guard let last = events.last, last.kind == .periodEnd, last.period >= 4,
              last.period == game.home.periods.count, last.period == game.away.periods.count,
              last.homeScore == game.home.points, last.awayScore == game.away.points,
              last.homeScore != last.awayScore else { return nil }
        duration = 2880 + (last.period - 4) * 300
        var home = 0, away = 0, previousTime = 0
        var previousLeader: Int?
        var runTeam: Int?
        var run = 0
        var best: [Int: Moment] = [:]
        var finalLead: Moment?
        for (index, event) in events.enumerated() where event.pointsScored > 0 {
            guard (1...last.period).contains(event.period), game.fixture.includes(event.teamID),
                  (1...3).contains(event.pointsScored),
                  (0...(event.period > 4 ? 300 : 720)).contains(event.clockSeconds) else { return nil }
            let end = event.period > 4 ? 2880 + (event.period - 4) * 300 : event.period * 720
            let time = end - event.clockSeconds
            guard time >= previousTime else { return nil }
            if time > previousTime {
                segments.append(Segment(start: previousTime, end: time, lead: home - away))
            }
            previousTime = time
            let before = home - away
            if event.teamID == game.home.teamID { home += event.pointsScored }
            else { away += event.pointsScored }
            guard home == event.homeScore, away == event.awayScore else { return nil }
            let progress = Double(index + 1) / Double(events.count)
            run = (runTeam == event.teamID ? run : 0) + event.pointsScored
            runTeam = event.teamID
            if run > (best[event.teamID]?.runPoints ?? 0) {
                best[event.teamID] = Moment(event: event, progress: progress, runPoints: run)
            }
            homePeak = max(homePeak, home - away)
            awayPeak = max(awayPeak, away - home)
            guard home != away else { continue }
            let leader = home > away ? game.home.teamID : game.away.teamID
            if let previousLeader, previousLeader != leader { changes += 1 }
            previousLeader = leader
            if before.signum() != (home - away).signum() {
                finalLead = Moment(event: event, progress: progress, runPoints: nil)
            }
        }
        guard home == last.homeScore, away == last.awayScore, let finalLead else { return nil }
        segments.append(Segment(start: previousTime, end: duration, lead: home - away))
        moments = [best[game.home.teamID], best[game.away.teamID], finalLead].compactMap { $0 }
    }
}
