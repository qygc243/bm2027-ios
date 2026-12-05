import Foundation

struct GameRandom: Codable, Sendable {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return value ^ (value >> 31)
    }

    mutating func unit() -> Double { Double(next() >> 11) / 9_007_199_254_740_992 }
}

struct Participant {
    let player: Player
    let slot: RotationSlot
}

enum MatchEngine {
    private enum ShotZone: Equatable {
        case inside, midrange, three
    }

    private struct Side {
        private enum SelectionStat {
            case rebounding, passing, stealing, blocking
        }

        let roster: [Participant]
        let usage: [Double]
        let rebounding: [Double]
        let passing: [Double]
        let stealing: [Double]
        let blocking: [Double]
        let offenseStrength: Double
        let defenseStrength: Double
        let reboundingStrength: Double
        let blockStrength: Double
        let passingStrength: Double
        let assistRate: Double
        let paceRating: Double
        let isHome: Bool
        let playerForms: [Double]
        let shootingForm: Double
        var box: BoxScore
        var score = 0
        var fieldGoalsAttempted = 0
        var possessionsPlayed = 0
        var plannedPossessions = 0

        init(teamID: Int, roster: [Participant], isHome: Bool, random: inout GameRandom) {
            self.roster = roster
            self.isHome = isHome
            let totalMinutes = Double(max(1, roster.reduce(0) { $0 + $1.slot.minutes }))
            usage = roster.map { participant in
                let player = participant.player
                let skill = (0.45 * Double(player.rating) + 0.35 * Double(player.offense)
                    + 0.1 * Double(player.insideTendency) + 0.1 * Double(player.outsideTendency)) / 75
                return Double(participant.slot.minutes) * pow(max(0.1, skill), 4.35)
            }
            rebounding = Self.selectionWeights(roster, stat: .rebounding, exponent: 2.5)
            passing = Self.selectionWeights(roster, stat: .passing, exponent: 4.5)
            stealing = Self.selectionWeights(roster, stat: .stealing, exponent: 3)
            blocking = Self.selectionWeights(roster, stat: .blocking, exponent: 8)
            offenseStrength = roster.reduce(0) {
                $0 + Double($1.slot.minutes) * (0.65 * Double($1.player.offense) + 0.35 * Double($1.player.rating))
            } / totalMinutes
            defenseStrength = roster.reduce(0) {
                $0 + Double($1.slot.minutes * $1.player.defense)
            } / totalMinutes
            reboundingStrength = roster.reduce(0) {
                $0 + Double($1.slot.minutes * $1.player.rebounding)
            } / totalMinutes
            blockStrength = roster.reduce(0) {
                $0 + Double($1.slot.minutes * $1.player.block)
            } / totalMinutes
            let teamPassing = roster.reduce(0) {
                $0 + Double($1.slot.minutes * $1.player.passing)
            } / totalMinutes
            passingStrength = teamPassing
            assistRate = min(0.72, max(0.52, 0.625 + (teamPassing - 75) * 0.018))
            paceRating = roster.reduce(0) {
                $0 + Double($1.slot.minutes) * (0.6 * Double($1.player.offense) + 0.4 * Double($1.player.rating))
            } / totalMinutes
            var forms: [Double] = []
            for participant in roster {
                forms.append(Self.drawPlayerForm(random: &random, width: 0.02, rating: participant.player.rating))
            }
            playerForms = forms
            shootingForm = Self.drawForm(random: &random, width: 0.001)
            box = BoxScore(teamID: teamID, players: roster.map {
                PlayerLine(playerID: $0.player.id, name: $0.player.name, minutes: $0.slot.minutes)
            })
        }

        private static func selectionWeights(_ roster: [Participant], stat: SelectionStat, exponent: Double) -> [Double] {
            roster.map { participant in
                let player = participant.player
                let rating: Int
                let positionFactor: Double
                switch stat {
                case .rebounding:
                    rating = player.rebounding
                    positionFactor = bigPositionFactor(player.position)
                case .passing:
                    rating = player.passing
                    positionFactor = switch player.position {
                    case .pointGuard: 1.6
                    case .shootingGuard: 1.1
                    case .smallForward: 1.0
                    case .powerForward: 0.8
                    case .center: 0.7
                    }
                case .stealing:
                    rating = player.steal
                    positionFactor = switch player.position {
                    case .pointGuard: 1.2
                    case .shootingGuard: 1.1
                    case .smallForward: 1.0
                    case .powerForward: 0.9
                    case .center: 0.85
                    }
                case .blocking:
                    rating = player.block
                    positionFactor = bigPositionFactor(player.position)
                }
                return Double(participant.slot.minutes) * positionFactor * pow(max(0.1, Double(rating) / 70), exponent)
            }
        }

        private static func bigPositionFactor(_ position: Position) -> Double {
            switch position {
            case .center: 1.5
            case .powerForward: 1.3
            case .smallForward: 1.0
            case .shootingGuard: 0.75
            case .pointGuard: 0.6
            }
        }

        func choose(_ weights: [Double], random: inout GameRandom) -> Int {
            let total = weights.reduce(0, +)
            guard total > 0 else { return 0 }
            let threshold = random.unit() * total
            var running = 0.0
            for (index, weight) in weights.enumerated() {
                running += weight
                if threshold < running { return index }
            }
            return weights.count - 1
        }

        private static func drawPlayerForm(random: inout GameRandom, width: Double, rating: Int) -> Double {
            let draw = random.unit()
            if draw < 0.002 && rating >= 90 { return 0.35 }
            return (draw * 2 - 1) * width
        }

        private static func drawForm(random: inout GameRandom, width: Double) -> Double {
            (random.unit() * 2 - 1) * width
        }
    }

    static func play(_ fixture: Fixture, home: [Participant], away: [Participant], random: inout GameRandom) -> GameResult {
        var local = Side(teamID: fixture.homeID, roster: home, isHome: true, random: &random)
        var visitor = Side(teamID: fixture.awayID, roster: away, isHome: false, random: &random)
        let averagePace = (local.paceRating + visitor.paceRating) / 2
        let skillPace = Int(((averagePace - 75) * 0.12).rounded())
        let paceFactor = Int(random.next() % 2)
        let possessions = min(102, max(96, 100 + skillPace + paceFactor))
        local.plannedPossessions = possessions
        visitor.plannedPossessions = possessions
        let basePerPeriod = possessions / 4
        let extraPeriods = possessions % 4
        for periodNumber in 0..<4 {
            let count = basePerPeriod + (periodNumber < extraPeriods ? 1 : 0)
            period(count: count, home: &local, away: &visitor, random: &random)
        }
        while local.score == visitor.score {
            for i in local.roster.indices where local.roster[i].slot.starter { local.box.players[i].minutes += 5 }
            for i in visitor.roster.indices where visitor.roster[i].slot.starter { visitor.box.players[i].minutes += 5 }
            let overtimePossessions = 9 + Int(random.next() % 3)
            local.plannedPossessions += overtimePossessions
            visitor.plannedPossessions += overtimePossessions
            period(count: overtimePossessions, home: &local, away: &visitor, random: &random)
        }
        return GameResult(fixture: fixture, home: local.box, away: visitor.box)
    }

    private static func period(count: Int, home: inout Side, away: inout Side, random: inout GameRandom) {
        let previous = (home.score, away.score)
        for _ in 0..<count {
            possession(offense: &home, defense: &away, random: &random)
            possession(offense: &away, defense: &home, random: &random)
        }
        home.box.periods.append(home.score - previous.0)
        away.box.periods.append(away.score - previous.1)
    }

    private static func possession(offense: inout Side, defense: inout Side, random: inout GameRandom) {
        offense.possessionsPlayed += 1
        if random.unit() < 0.135 {
            let offender = offense.choose(offense.usage, random: &random)
            offense.box.players[offender].turnovers += 1
            if random.unit() < 0.55 {
                let defender = defense.choose(defense.stealing, random: &random)
                defense.box.players[defender].steals += 1
            }
            return
        }

        if random.unit() < 0.10 {
            creditFoul(to: &defense, random: &random)
        }

        let shooter = chooseShooter(offense: offense, random: &random)
        let player = offense.roster[shooter].player
        let zone = shotZone(for: player, random: &random)
        let shootingFoulChance = min(0.19, max(0.08, 0.085 + Double(player.freeThrowTendency) * 0.00065))
        let shootingFoul = random.unit() < shootingFoulChance
        recordAttempt(zone, player: shooter, for: &offense)
        offense.fieldGoalsAttempted += 1

        let makeChance = shotProbability(zone: zone, shooter: shooter, offense: offense, defense: defense)
        let made = random.unit() < makeChance
        if made {
            let points = zone == .three ? 3 : 2
            recordMake(zone, player: shooter, points: points, for: &offense)
            if random.unit() < offense.assistRate {
                var weights = offense.passing
                weights[shooter] = 0
                let passer = offense.choose(weights, random: &random)
                if passer != shooter { offense.box.players[passer].assists += 1 }
            }
        }

        if shootingFoul {
            creditFoul(to: &defense, random: &random)
            let attempts = made ? 1 : (zone == .three ? 3 : 2)
            freeThrows(attempts, shooter: shooter, offense: &offense, defense: &defense, random: &random)
        } else if !made {
            if zone == .inside, random.unit() < blockProbability(for: defense) {
                let blocker = defense.choose(defense.blocking, random: &random)
                defense.box.players[blocker].blocks += 1
            }
            rebound(offense: &offense, defense: &defense, random: &random)
        }
    }

    private static func chooseShooter(offense: Side, random: inout GameRandom) -> Int {
        var weights = offense.usage
        for index in weights.indices where offense.playerForms[index] > 0.3 {
            weights[index] *= 2.0
        }
        if offense.fieldGoalsAttempted >= 20 {
            for index in weights.indices where
                Double(offense.box.players[index].attempted) / Double(offense.fieldGoalsAttempted) > 0.35 {
                weights[index] *= 0.25
            }
        }
        return offense.choose(weights, random: &random)
    }

    private static func shotZone(for player: Player, random: inout GameRandom) -> ShotZone {
        let inside = min(0.55, max(0.35, 0.45 + Double(player.insideTendency - 75) * 0.0008))
        let three = min(0.50, max(0.30, 0.375 + Double(player.outsideTendency - 72) * 0.006))
        let draw = random.unit()
        if draw < inside { return .inside }
        if draw < inside + three { return .three }
        return .midrange
    }

    private static func shotProbability(zone: ShotZone, shooter: Int, offense: Side, defense: Side) -> Double {
        let player = offense.roster[shooter].player
        let base: Double
        let skill: Double
        let bounds: ClosedRange<Double>
        switch zone {
        case .inside:
            base = 0.555
            skill = Double(player.interior)
            bounds = 0.40...0.80
        case .midrange:
            base = 0.415
            skill = Double(player.interior)
            bounds = 0.32...0.60
        case .three:
            base = 0.34
            skill = Double(player.perimeter)
            bounds = 0.22...0.48
        }
        let matchup = (offense.offenseStrength - defense.defenseStrength) * 0.0012
        let homeEdge = offense.isHome ? 0.006 : 0
        let form = offense.playerForms[shooter] + offense.shootingForm
        let scorePace = scorePaceAdjustment(for: offense)
        return min(bounds.upperBound, max(bounds.lowerBound, base + (skill - 75) * 0.0032
            + matchup + homeEdge + form + scorePace))
    }

    private static func blockProbability(for defense: Side) -> Double {
        min(0.42, max(0.16, 0.30 + (defense.blockStrength - 65) * 0.0012))
    }

    private static func recordAttempt(_ zone: ShotZone, player: Int, for side: inout Side) {
        switch zone {
        case .inside: side.box.players[player].insideAttempted += 1
        case .midrange: side.box.players[player].midAttempted += 1
        case .three: side.box.players[player].threeAttempted += 1
        }
    }

    private static func recordMake(_ zone: ShotZone, player: Int, points: Int, for side: inout Side) {
        switch zone {
        case .inside:
            side.box.players[player].insideMade += 1
        case .midrange:
            side.box.players[player].midMade += 1
        case .three:
            side.box.players[player].threeMade += 1
        }
        side.box.players[player].points += points
        side.score += points
    }

    private static func freeThrows(
        _ attempts: Int,
        shooter: Int,
        offense: inout Side,
        defense: inout Side,
        random: inout GameRandom
    ) {
        let player = offense.roster[shooter].player
        let chance = min(0.95, max(0.40, 0.78 + Double(player.freeThrow - 75) * 0.0025
            + offense.playerForms[shooter] * 0.3 + offense.shootingForm * 0.15
            + scorePaceAdjustment(for: offense) * 0.25))
        for attempt in 0..<attempts {
            offense.box.players[shooter].freeThrowsAttempted += 1
            if random.unit() < chance {
                offense.box.players[shooter].freeThrowsMade += 1
                offense.box.players[shooter].points += 1
                offense.score += 1
            } else if attempt == attempts - 1 {
                rebound(offense: &offense, defense: &defense, random: &random)
            }
        }
    }

    private static func rebound(offense: inout Side, defense: inout Side, random: inout GameRandom) {
        let offensiveRate = min(0.34, max(0.14, 0.24
            + (offense.reboundingStrength - defense.reboundingStrength) * 0.011))
        if random.unit() < offensiveRate {
            let rebounder = offense.choose(offense.rebounding, random: &random)
            offense.box.players[rebounder].offensiveRebounds += 1
        } else {
            let rebounder = defense.choose(defense.rebounding, random: &random)
            defense.box.players[rebounder].defensiveRebounds += 1
        }
    }

    private static func creditFoul(to defense: inout Side, random: inout GameRandom) {
        let weights = defense.roster.indices.map { index -> Double in
            guard defense.box.players[index].fouls < 6 else { return 0 }
            return Double(defense.roster[index].slot.minutes * max(1, defense.roster[index].player.defense))
        }
        guard weights.contains(where: { $0 > 0 }) else { return }
        let player = defense.choose(weights, random: &random)
        defense.box.players[player].fouls += 1
    }

    private static func scorePaceAdjustment(for side: Side) -> Double {
        let remaining = max(1, side.plannedPossessions - side.possessionsPlayed)
        let expectedScore = 1.14 * Double(side.possessionsPlayed)
        let difference = expectedScore - Double(side.score)
        var adjustment = difference * 0.05 / (Double(remaining) * 2.4)
        if side.possessionsPlayed * 2 >= side.plannedPossessions {
            let projectedPoints = Double(side.score) * Double(side.plannedPossessions)
                / Double(max(1, side.possessionsPlayed))
            if projectedPoints > 145 {
                adjustment -= (projectedPoints - 145) * 0.18 / (Double(remaining) * 2.4)
            } else if projectedPoints < 85 {
                adjustment += (85 - projectedPoints) * 0.18 / (Double(remaining) * 2.4)
            }
        }
        return min(0.08, max(-0.08, adjustment))
    }
}
