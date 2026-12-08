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
        let energyPenalties: [Double]
        let rebounding: [Double]
        let passing: [Double]
        let stealing: [Double]
        let blocking: [Double]
        let offenseStrength: Double
        let ratingStrength: Double
        let defenseStrength: Double
        let reboundingStrength: Double
        let blockStrength: Double
        let passingStrength: Double
        let assistRate: Double
        let paceRating: Double
        let isHome: Bool
        let playerForms: [Double]
        let shootingForm: Double
        let coachPlan: TeamCoachPlan?
        var box: BoxScore
        var score = 0
        var fieldGoalsAttempted = 0

        init(teamID: Int, roster: [Participant], isHome: Bool, coachPlan: TeamCoachPlan? = nil, random: inout GameRandom) {
            self.roster = roster
            self.isHome = isHome
            self.coachPlan = coachPlan
            let totalMinutes = Double(max(1, roster.reduce(0) { $0 + $1.slot.minutes }))
            let playerEnergyPenalties = roster.map { Double(99 - $0.player.energy) / 4 }
            energyPenalties = playerEnergyPenalties
            let starSet = Set(coachPlan?.starPlayerIDs ?? [])
            let playmakerID = coachPlan?.playmakerID
            let styleDelta = coachPlan.map { (0.5 - $0.overallStyle) * 2.0 } ?? 0.0
            let defensePerimeterBias = coachPlan.map { ($0.defenseStrategy - 0.5) * 2.0 } ?? 0.0
            usage = roster.map { participant in
                let player = participant.player
                let ratingContribution: Double = 0.45 * Double(player.rating)
                let offenseContribution: Double = 0.35 * Double(player.offense)
                let insideContribution: Double = 0.1 * Double(player.insideTendency)
                let outsideContribution: Double = 0.1 * Double(player.outsideTendency)
                let ratingAndOffense: Double = ratingContribution + offenseContribution
                let skillBeforeOutside: Double = ratingAndOffense + insideContribution + outsideContribution
                let skill: Double = skillBeforeOutside / 75
                let usageExponent: Double = 4.15
                let baseWeight = Double(participant.slot.minutes) * pow(max(0.1, skill), usageExponent)
                return starSet.contains(player.id) ? baseWeight * 1.15 : baseWeight
            }
            rebounding = Self.selectionWeights(roster, stat: .rebounding, exponent: 2.5)
            let basePassing = Self.selectionWeights(roster, stat: .passing, exponent: 4.5)
            passing = zip(roster, basePassing).map { participant, weight in
                participant.player.id == playmakerID ? weight * 1.20 : weight
            }
            stealing = Self.selectionWeights(roster, stat: .stealing, exponent: 3).map {
                $0 * (1.0 + defensePerimeterBias * 0.08)
            }
            blocking = Self.selectionWeights(roster, stat: .blocking, exponent: 8).map {
                $0 * (1.0 - defensePerimeterBias * 0.08)
            }
            let rawOffenseStrength = roster.indices.reduce(0.0) { total, index in
                let participant = roster[index]
                let penalty = playerEnergyPenalties[index]
                let effectiveOffense = Double(participant.player.offense) - penalty
                let effectiveRating = Double(participant.player.rating) - penalty
                return total + Double(participant.slot.minutes) * (0.65 * effectiveOffense + 0.35 * effectiveRating)
            } / totalMinutes
            offenseStrength = rawOffenseStrength + styleDelta * 2.5
            ratingStrength = roster.indices.reduce(0.0) { total, index in
                let participant = roster[index]
                let effectiveRating = Double(participant.player.rating) - playerEnergyPenalties[index]
                return total + Double(participant.slot.minutes) * effectiveRating
            } / totalMinutes
            let rawDefenseStrength = roster.indices.reduce(0.0) { total, index in
                let participant = roster[index]
                let effectiveDefense = Double(participant.player.defense) - playerEnergyPenalties[index]
                return total + Double(participant.slot.minutes) * effectiveDefense
            } / totalMinutes
            defenseStrength = rawDefenseStrength - styleDelta * 2.5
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
            assistRate = min(0.72, max(0.52, 0.65 + (teamPassing - 75) * 0.018))
            paceRating = roster.reduce(0) {
                $0 + Double($1.slot.minutes) * (0.6 * Double($1.player.offense) + 0.4 * Double($1.player.rating))
            } / totalMinutes
            var forms: [Double] = []
            for _ in roster {
                forms.append(Self.drawForm(random: &random, standardDeviation: 0.0325))
            }
            playerForms = forms
            shootingForm = Self.drawForm(random: &random, standardDeviation: 0.015)
            box = BoxScore(teamID: teamID, players: roster.map {
                PlayerLine(
                    playerID: $0.player.id,
                    name: $0.player.name,
                    minutes: $0.slot.minutes,
                    starter: $0.slot.starter
                )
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

        private static func drawForm(random: inout GameRandom, standardDeviation: Double) -> Double {
            let radius = sqrt(-2 * log(max(1e-12, random.unit())))
            let angle = 2 * Double.pi * random.unit()
            return radius * cos(angle) * standardDeviation
        }
    }

    static func play(
        _ fixture: Fixture,
        home: [Participant],
        away: [Participant],
        homeCoachPlan: TeamCoachPlan? = nil,
        awayCoachPlan: TeamCoachPlan? = nil,
        random: inout GameRandom
    ) -> GameResult {
        var local = Side(teamID: fixture.homeID, roster: home, isHome: true, coachPlan: homeCoachPlan, random: &random)
        var visitor = Side(teamID: fixture.awayID, roster: away, isHome: false, coachPlan: awayCoachPlan, random: &random)
        let averagePace = (local.paceRating + visitor.paceRating) / 2
        let skillPace = Int(((averagePace - 75) * 0.12).rounded())
        let paceFactor = Int(random.next() % 11) - 5
        let possessions = min(104, max(94, 102 + skillPace + paceFactor))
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
        if random.unit() < 0.13 {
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
        let zone = shotZone(for: player, coachPlan: offense.coachPlan, random: &random)
        let shootingFoulChance = min(0.19, max(0.08, 0.085 + Double(player.insideTendency) * 0.00065))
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
        for index in weights.indices {
            weights[index] *= max(0.5, 1 + 0.5 * offense.playerForms[index])
        }
        if offense.fieldGoalsAttempted >= 20 {
            for index in weights.indices {
                let playerAttempts = offense.box.players[index].attempted
                let teamAttempts = offense.fieldGoalsAttempted
                let shareOfTeamAttempts: Double = Double(playerAttempts) / Double(teamAttempts)
                let softCapThreshold: Double = 0.35
                let softCapMultiplier: Double = 0.25
                if shareOfTeamAttempts > softCapThreshold {
                    weights[index] *= softCapMultiplier
                }
            }
        }
        return offense.choose(weights, random: &random)
    }

    private static func shotZone(for player: Player, coachPlan: TeamCoachPlan?, random: inout GameRandom) -> ShotZone {
        let attackBias = coachPlan.map { ($0.attackZone - 0.5) * 2.0 } ?? 0.0
        let shotBias = coachPlan.map { ($0.shotPreference - 0.5) * 2.0 } ?? 0.0
        let insideBase = min(0.55, max(0.35, 0.45 + Double(player.insideTendency - 75) * 0.0008))
        let threeBase = min(0.50, max(0.30, 0.375 + Double(player.outsideTendency - 72) * 0.006))
        let midBase = max(0.05, 1 - insideBase - threeBase)
        let inside = insideBase * (1.0 - attackBias * 0.08)
        let three = threeBase * (1.0 + attackBias * 0.04 + shotBias * 0.08)
        let midWeight = midBase * min(1.5, max(0.5, Double(player.midRangeTendency) / 70.5)) * (1.0 - shotBias * 0.08)
        let draw = random.unit() * (inside + three + midWeight)
        if draw < inside { return .inside }
        if draw < inside + three { return .three }
        return .midrange
    }

    private static func shotProbability(zone: ShotZone, shooter: Int, offense: Side, defense: Side) -> Double {
        let player = offense.roster[shooter].player
        let energyPenalty = offense.energyPenalties[shooter]
        let base: Double
        let skill: Double
        let bounds: ClosedRange<Double>
        switch zone {
        case .inside:
            base = 0.5695
            skill = Double(player.interior) - energyPenalty
            bounds = 0.40...0.80
        case .midrange:
            base = 0.4295
            skill = Double(player.midRange) - energyPenalty
            bounds = 0.32...0.60
        case .three:
            base = 0.3515
            skill = Double(player.perimeter) - energyPenalty
            bounds = 0.22...0.48
        }
        let matchup = (offense.offenseStrength - defense.defenseStrength) * 0.0012
            + (offense.ratingStrength - defense.ratingStrength) * 0.0036
        let homeEdge = offense.isHome ? 0.006 : 0
        let form = 0.75 * offense.playerForms[shooter] + offense.shootingForm
        return min(bounds.upperBound, max(bounds.lowerBound, base + (skill - 75) * 0.0032
            + matchup + homeEdge + form))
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
        let ftSkill = (6 * Double(player.perimeter) + 5 * Double(player.midRange)) / 11
            - Double(player.position.rawValue - 3)
        let effectiveFreeThrow = ftSkill - offense.energyPenalties[shooter]
        let chance = min(0.95, max(0.40, 0.78 + (effectiveFreeThrow - 75) * 0.0025
            + offense.playerForms[shooter] * 0.3 + offense.shootingForm * 0.15))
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

}
