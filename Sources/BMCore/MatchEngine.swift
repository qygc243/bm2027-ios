import Foundation

struct GameRandom: Codable, Sendable, RandomNumberGenerator {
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

enum PossessionRule: String, Codable, Sendable {
    case alternating, liveRebounds

    func homeStarts(period: Int) -> Bool {
        self == .alternating || period == 1 || period == 4 || (period > 4 && !period.isMultiple(of: 2))
    }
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
        var instructions = PeriodPlan()
        var box: BoxScore
        var score = 0
        var fieldGoalsAttempted = 0

        init(teamID: Int, roster: [Participant], isHome: Bool, coachPlan: TeamCoachPlan? = nil,
             continuing previous: Side? = nil, random: inout GameRandom) {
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
                let usageExponent: Double = 3.7
                let baseWeight = Double(participant.slot.minutes) * pow(max(0.1, skill), usageExponent)
                return starSet.contains(player.id) ? baseWeight * 1.15 : baseWeight
            }
            rebounding = Self.selectionWeights(roster, stat: .rebounding, exponent: 2.5)
            let basePassing = Self.selectionWeights(roster, stat: .passing, exponent: 4.2)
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
            if let previous {
                playerForms = previous.playerForms
                shootingForm = previous.shootingForm
                box = previous.box
                score = previous.score
                fieldGoalsAttempted = previous.fieldGoalsAttempted
                return
            }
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

        mutating func prepare(_ plan: PeriodPlan, period: Int, base: [Participant], random: inout GameRandom) {
            defer { instructions = plan }
            guard plan.starterMinutes != nil || roster.map(\.slot) != base.map(\.slot) else { return }
            var adjusted = base
            if let minutes = plan.starterMinutes {
                for pair in PeriodRotation.pairs(base.map(\.slot), period: period) {
                    guard let starter = minutes[pair.starterID], pair.range.contains(starter),
                          starter != pair.baseline else { continue }
                    for i in base.indices where base[i].slot.position == pair.position {
                        var slot = base[i].slot
                        let target = slot.starter ? starter : pair.duration - starter
                        let baseline = slot.starter ? pair.baseline : pair.duration - pair.baseline
                        box.players[i].minutes += target - baseline
                        // All selection and strength weights use a 48-minute scale.
                        slot.minutes = Int((Double(target * 48) / Double(pair.duration)).rounded())
                        adjusted[i] = Participant(player: base[i].player, slot: slot)
                    }
                }
            }
            self = Side(teamID: box.teamID, roster: adjusted, isHome: isHome, coachPlan: coachPlan,
                        continuing: self, random: &random)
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

    private struct PlayRecorder {
        let enabled: Bool
        let homeTeamID: Int
        let awayTeamID: Int
        var period: Int = 1
        var clockSeconds: Int = 720
        var lastLeaderSign: Int = 0
        var events: [PlayByPlayEvent] = []
        var retainedBall = false
        var timingLabel: String?
        var rushedShot = false

        mutating func emit(
            teamID: Int,
            primary: Player? = nil,
            secondary: Player? = nil,
            kind: PlayEventKind,
            pointsScored: Int = 0,
            homeScore: Int,
            awayScore: Int,
            text: String,
            highlight: Bool = false
        ) {
            retainedBall = kind == .offensiveRebound
            guard enabled else { return }
            let label = timingLabel
            timingLabel = nil
            let diff = homeScore - awayScore
            let leaderSign = diff > 0 ? 1 : (diff < 0 ? -1 : 0)
            let isLeadChange = pointsScored > 0 && leaderSign != 0 && lastLeaderSign != 0 && leaderSign != lastLeaderSign
            if leaderSign != 0 {
                lastLeaderSign = leaderSign
            }
            let isClutchScore = pointsScored > 0 && period >= 4 && clockSeconds <= 120 && abs(diff) <= 5
            let isHighlight = highlight || isLeadChange || isClutchScore
            events.append(PlayByPlayEvent(
                id: events.count,
                period: period,
                clockSeconds: clockSeconds,
                teamID: teamID,
                primaryPlayerID: primary?.id,
                primaryPlayerName: primary?.name,
                secondaryPlayerID: secondary?.id,
                secondaryPlayerName: secondary?.name,
                kind: kind,
                pointsScored: pointsScored,
                homeScore: homeScore,
                awayScore: awayScore,
                text: label.map { "\($0) · \(text)" } ?? text,
                isHighlight: isHighlight,
                isLeadChange: isLeadChange
            ))
        }
    }

    static func play(
        _ fixture: Fixture,
        home: [Participant],
        away: [Participant],
        homeCoachPlan: TeamCoachPlan? = nil,
        awayCoachPlan: TeamCoachPlan? = nil,
        recordPlayByPlay: Bool = false,
        coaching: GameCoaching? = nil,
        possessionRule: PossessionRule = .liveRebounds,
        random: inout GameRandom
    ) -> GameResult {
        var local = Side(teamID: fixture.homeID, roster: home, isHome: true, coachPlan: homeCoachPlan, random: &random)
        var visitor = Side(teamID: fixture.awayID, roster: away, isHome: false, coachPlan: awayCoachPlan, random: &random)
        var recorder = PlayRecorder(enabled: recordPlayByPlay, homeTeamID: fixture.homeID, awayTeamID: fixture.awayID)
        let averagePace = (local.paceRating + visitor.paceRating) / 2
        let skillPace = Int(((averagePace - 75) * 0.12).rounded())
        let paceFactor = Int(random.next() % 11) - 5
        let possessions = min(104, max(94, 102 + skillPace + paceFactor))
        let basePerPeriod = possessions / 4
        let extraPeriods = possessions % 4
        var number = 1
        while number <= 4 || local.score == visitor.score {
            if let coaching, coaching.stopAtBreak && number > coaching.plans.count { break }
            let overtime = number > 4
            var count = basePerPeriod + (number <= extraPeriods ? 1 : 0)
            if overtime {
                for i in local.roster.indices where local.roster[i].slot.starter { local.box.players[i].minutes += 5 }
                for i in visitor.roster.indices where visitor.roster[i].slot.starter { visitor.box.players[i].minutes += 5 }
                count = 9 + Int(random.next() % 3)
            }
            if let coaching {
                var plan = coaching.plan(for: number)
                if let target = plan.pressureID {
                    let opponents = fixture.homeID == coaching.teamID ? away : home
                    if !opponents.contains(where: { $0.player.id == target }) { plan.pressureID = nil }
                }
                if fixture.homeID == coaching.teamID {
                    local.prepare(plan, period: number, base: home, random: &random)
                } else {
                    visitor.prepare(plan, period: number, base: away, random: &random)
                }
                let swing = overtime ? 1 : 3
                switch plan.pace {
                case .normal: break
                case .fast: count += swing
                case .slow: count -= swing
                }
            }
            let completed = period(number: number, durationSeconds: overtime ? 300 : 720, count: count,
                                   coaching: coaching, rule: possessionRule, home: &local, away: &visitor,
                                   recorder: &recorder, random: &random)
            if !completed { break }
            number += 1
        }
        return GameResult(fixture: fixture, home: local.box, away: visitor.box, playByPlay: recorder.events)
    }

    private static func period(
        number: Int,
        durationSeconds: Int,
        count: Int,
        coaching: GameCoaching?,
        rule: PossessionRule,
        home: inout Side,
        away: inout Side,
        recorder: inout PlayRecorder,
        random: inout GameRandom
    ) -> Bool {
        let previous = (home.score, away.score)
        recorder.period = number
        recorder.rushedShot = false
        recorder.clockSeconds = durationSeconds
        let periodName = number <= 4 ? "第 \(number) 节" : "第 \(number - 4) 加时"
        var opening = "\(periodName)开始"
        if recorder.enabled {
            for side in [home, away] where side.instructions != PeriodPlan() {
                let plan = side.instructions
                opening += " · \(plan.attack.rawValue)进攻 / \(plan.defense.rawValue)防守 / \(plan.pace.rawValue)"
                if let id = plan.scorerID, let scorer = side.roster.first(where: { $0.player.id == id }) {
                    opening += " · \(scorer.player.name)主攻"
                }
                if let id = plan.pressureID {
                    let opponents = side.isHome ? away.roster : home.roster
                    if let target = opponents.first(where: { $0.player.id == id }) {
                        opening += " · 重点盯防\(target.player.name)"
                    }
                }
                if let minutes = plan.starterMinutes {
                    for member in side.roster {
                        if let value = minutes[member.player.id] {
                            opening += " · \(member.slot.position.code) \(member.player.name) \(value)分钟"
                        }
                    }
                }
            }
        }
        recorder.emit(
            teamID: home.box.teamID,
            kind: .periodStart,
            homeScore: home.score,
            awayScore: away.score,
            text: opening
        )
        let totalSteps = count * 2
        let decisions = coaching?.latePlans[number]
        var decisionIndex = 0
        var paused = false
        var homeAttacks = rule.homeStarts(period: number)
        // Preserve the original timeline (including saved play prefixes) until the first clock call.
        var liveClock: Int?
        var step = 0
        while liveClock.map({ $0 > 0 }) ?? (step < totalSteps) {
            step += 1
            var foul: TacticalFoul?
            let elapsed = Double(durationSeconds) * Double(step) / Double(totalSteps + 1)
            let start = decisionIndex == 0 ? 120 : recorder.clockSeconds
            recorder.clockSeconds = liveClock ?? (durationSeconds - Int(elapsed.rounded()))
            if recorder.clockSeconds <= 120, let decisions, let coaching {
                let decision: PeriodPlan
                if decisionIndex < decisions.count {
                    decision = decisions[decisionIndex]
                } else if let finish = coaching.finishPlan {
                    decision = finish
                } else {
                    paused = true
                    break
                }
                if home.box.teamID == coaching.teamID { home.instructions = decision }
                else { away.instructions = decision }
                let userAttacks = homeAttacks == (home.box.teamID == coaching.teamID)
                let timing = userAttacks ? decision.timing ?? .normal : .normal
                if !userAttacks && decision.tacticalFoul == true {
                    foul = TacticalFoul.outcome(events: recorder.events, period: number, defending: coaching.teamID)
                    recorder.clockSeconds = max(0, start - TacticalFoul.seconds)
                    liveClock = recorder.clockSeconds
                } else if liveClock != nil || timing != .normal {
                    let normal = Int((Double(durationSeconds) / Double(totalSteps + 1)).rounded())
                    let cost = timing.seconds(normal: normal, secondChance: recorder.retainedBall)
                    recorder.clockSeconds = max(0, start - cost)
                    liveClock = recorder.clockSeconds
                    recorder.rushedShot = start - recorder.clockSeconds <= 5
                    if timing != .normal { recorder.timingLabel = timing.rawValue }
                }
                decisionIndex += 1
            }
            if homeAttacks {
                possession(offense: &home, defense: &away, foul: foul, recorder: &recorder, random: &random)
            } else {
                possession(offense: &away, defense: &home, foul: foul, recorder: &recorder, random: &random)
            }
            if rule == .alternating || !recorder.retainedBall { homeAttacks.toggle() }
        }
        home.box.periods.append(home.score - previous.0)
        away.box.periods.append(away.score - previous.1)
        if paused { return false }
        recorder.clockSeconds = 0
        recorder.emit(
            teamID: home.box.teamID,
            kind: .periodEnd,
            homeScore: home.score,
            awayScore: away.score,
            text: "\(periodName)结束（单节 \(home.score - previous.0) : \(away.score - previous.1)）"
        )
        return true
    }

    private static func scores(offense: Side, defense: Side) -> (home: Int, away: Int) {
        offense.isHome ? (offense.score, defense.score) : (defense.score, offense.score)
    }

    private static func possession(
        offense: inout Side,
        defense: inout Side,
        foul: TacticalFoul?,
        recorder: inout PlayRecorder,
        random: inout GameRandom
    ) {
        if let foul, let fouler = creditFoul(to: &defense, random: &random) {
            let sc = scores(offense: offense, defense: defense)
            let shooter = offense.choose(offense.usage, random: &random)
            let handler = offense.roster[shooter].player
            let call = foul == .bonus ? "送 \(handler.name) 上罚球线，两次罚球" : "对方边线发球"
            recorder.emit(teamID: defense.box.teamID, primary: fouler, secondary: handler, kind: .foul,
                          homeScore: sc.home, awayScore: sc.away, text: "战术犯规，\(call)", highlight: true)
            if foul == .bonus {
                freeThrows(2, shooter: shooter, offense: &offense, defense: &defense,
                           recorder: &recorder, random: &random)
            } else {
                recorder.retainedBall = true
            }
            return
        }
        if random.unit() < 0.13 {
            let offender = offense.choose(offense.usage, random: &random)
            offense.box.players[offender].turnovers += 1
            let offenderPlayer = offense.roster[offender].player
            if random.unit() < 0.55 {
                let defender = defense.choose(defense.stealing, random: &random)
                defense.box.players[defender].steals += 1
                let defenderPlayer = defense.roster[defender].player
                let sc = scores(offense: offense, defense: defense)
                let phrases = [
                    "抢断 \(offenderPlayer.name)，推动反击",
                    "精准预判抄截 \(offenderPlayer.name) 传球",
                    "下手切掉 \(offenderPlayer.name) 运球完成抢断"
                ]
                let phrase = phrases[(recorder.events.count + defenderPlayer.id) % phrases.count]
                recorder.emit(
                    teamID: defense.box.teamID,
                    primary: defenderPlayer,
                    secondary: offenderPlayer,
                    kind: .steal,
                    homeScore: sc.home,
                    awayScore: sc.away,
                    text: phrase,
                    highlight: true
                )
            } else {
                let sc = scores(offense: offense, defense: defense)
                let phrases = [
                    "传球失误出界，交出球权",
                    "运球失误被逼出底线",
                    "进攻犯规或传球配合失误"
                ]
                let phrase = phrases[(recorder.events.count + offenderPlayer.id) % phrases.count]
                recorder.emit(
                    teamID: offense.box.teamID,
                    primary: offenderPlayer,
                    kind: .turnover,
                    homeScore: sc.home,
                    awayScore: sc.away,
                    text: phrase
                )
            }
            return
        }

        if random.unit() < 0.10 {
            if let fouler = creditFoul(to: &defense, random: &random) {
                let sc = scores(offense: offense, defense: defense)
                recorder.emit(
                    teamID: defense.box.teamID,
                    primary: fouler,
                    kind: .foul,
                    homeScore: sc.home,
                    awayScore: sc.away,
                    text: "防守动作过大，被吹犯规"
                )
            }
        }

        let shooter = chooseShooter(offense: offense, random: &random)
        let player = offense.roster[shooter].player
        let zone = shotZone(for: player, coachPlan: offense.coachPlan, attack: offense.instructions.attack, random: &random)
        let shootingFoulChance = min(0.19, max(0.08, 0.085 + Double(player.insideTendency) * 0.00065))
        let shootingFoul = random.unit() < shootingFoulChance
        recordAttempt(zone, player: shooter, for: &offense)
        offense.fieldGoalsAttempted += 1

        let makeChance = shotProbability(zone: zone, shooter: shooter, offense: offense, defense: defense,
                                         rushed: recorder.rushedShot)
        let made = random.unit() < makeChance
        var assisterPlayer: Player?
        if made {
            let points = zone == .three ? 3 : 2
            recordMake(zone, player: shooter, points: points, for: &offense)
            if random.unit() < offense.assistRate {
                var weights = offense.passing
                weights[shooter] = 0
                let passer = offense.choose(weights, random: &random)
                if passer != shooter {
                    offense.box.players[passer].assists += 1
                    assisterPlayer = offense.roster[passer].player
                }
            }
            let sc = scores(offense: offense, defense: defense)
            let assistSuffix = assisterPlayer.map { "（\($0.name) 助攻）" } ?? ""
            let baseText: String
            switch zone {
            case .inside:
                let phrases = ["突破上篮稳稳打进", "篮下强起挑篮命中", "切入禁区双手暴扣", "低位转身勾手打进"]
                baseText = phrases[(recorder.events.count + player.id) % phrases.count]
            case .midrange:
                let phrases = ["急停中距离跳投命中", "罚球线附近干拔命中", "翻身后仰中投稳稳落袋"]
                baseText = phrases[(recorder.events.count + player.id) % phrases.count]
            case .three:
                let phrases = ["弧顶干拔三分命中", "右侧 45° 接球三分空心入网", "底角冷血三分命中", "借掩护外线三分出手命中"]
                baseText = phrases[(recorder.events.count + player.id) % phrases.count]
            }
            let text = shootingFoul
                ? "\(baseText)并造犯规，\(zone == .three ? "3+1" : "2+1")！\(assistSuffix)"
                : "\(baseText)\(assistSuffix)"
            let kind: PlayEventKind = shootingFoul ? .andOne : (zone == .three ? .madeThree : .madeTwo)
            recorder.emit(
                teamID: offense.box.teamID,
                primary: player,
                secondary: assisterPlayer,
                kind: kind,
                pointsScored: points,
                homeScore: sc.home,
                awayScore: sc.away,
                text: text,
                highlight: shootingFoul || zone == .three
            )
        }

        if shootingFoul {
            let fouler = creditFoul(to: &defense, random: &random)
            if !made {
                let sc = scores(offense: offense, defense: defense)
                let missText = zone == .three ? "外线三分出手造犯规，获得 3 次罚球" : "强攻造犯规，走上罚球线"
                recorder.emit(
                    teamID: offense.box.teamID,
                    primary: player,
                    secondary: fouler,
                    kind: .missedShot,
                    homeScore: sc.home,
                    awayScore: sc.away,
                    text: missText
                )
            }
            if let fouler {
                let sc = scores(offense: offense, defense: defense)
                recorder.emit(
                    teamID: defense.box.teamID,
                    primary: fouler,
                    secondary: player,
                    kind: .foul,
                    homeScore: sc.home,
                    awayScore: sc.away,
                    text: "投篮犯规，送 \(player.name) 上罚球线"
                )
            }
            let attempts = made ? 1 : (zone == .three ? 3 : 2)
            freeThrows(attempts, shooter: shooter, offense: &offense, defense: &defense, recorder: &recorder, random: &random)
        } else if !made {
            if zone == .inside, random.unit() < blockProbability(for: defense) {
                let blocker = defense.choose(defense.blocking, random: &random)
                defense.box.players[blocker].blocks += 1
                let blockerPlayer = defense.roster[blocker].player
                let sc = scores(offense: offense, defense: defense)
                recorder.emit(
                    teamID: offense.box.teamID,
                    primary: player,
                    secondary: blockerPlayer,
                    kind: .block,
                    homeScore: sc.home,
                    awayScore: sc.away,
                    text: "突破上篮遭 \(blockerPlayer.name) 大帽封盖",
                    highlight: true
                )
            } else {
                let sc = scores(offense: offense, defense: defense)
                let missText: String = switch zone {
                case .inside: "篮下强攻偏出，弹框而出"
                case .midrange: "中距离跳投打铁不中"
                case .three: "外线三分出手偏出"
                }
                recorder.emit(
                    teamID: offense.box.teamID,
                    primary: player,
                    kind: .missedShot,
                    homeScore: sc.home,
                    awayScore: sc.away,
                    text: missText
                )
            }
            rebound(offense: &offense, defense: &defense, recorder: &recorder, random: &random)
        }
    }

    private static func chooseShooter(offense: Side, random: inout GameRandom) -> Int {
        var weights = offense.usage
        for index in weights.indices {
            weights[index] *= max(0.5, 1 + 0.5 * offense.playerForms[index])
            if offense.roster[index].player.id == offense.instructions.scorerID {
                weights[index] *= 1.85
            }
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

    private static func shotZone(for player: Player, coachPlan: TeamCoachPlan?, attack: PeriodPlan.Attack, random: inout GameRandom) -> ShotZone {
        let attackBias = coachPlan.map { ($0.attackZone - 0.5) * 2.0 } ?? 0.0
        let shotBias = coachPlan.map { ($0.shotPreference - 0.5) * 2.0 } ?? 0.0
        let insideBase = min(0.55, max(0.35, 0.45 + Double(player.insideTendency - 75) * 0.0008))
        let threeBase = min(0.50, max(0.30, 0.375 + Double(player.outsideTendency - 72) * 0.006))
        let midBase = max(0.05, 1 - insideBase - threeBase)
        let inside = insideBase * (1.0 - attackBias * 0.08) * (attack == .paint ? 1.85 : 1)
        let three = threeBase * (1.0 + attackBias * 0.04 + shotBias * 0.08) * (attack == .perimeter ? 1.85 : 1)
        let midWeight = midBase * min(1.5, max(0.5, Double(player.midRangeTendency) / 70.5)) * (1.0 - shotBias * 0.08)
        let draw = random.unit() * (inside + three + midWeight)
        if draw < inside { return .inside }
        if draw < inside + three { return .three }
        return .midrange
    }

    private static func shotProbability(zone: ShotZone, shooter: Int, offense: Side, defense: Side, rushed: Bool) -> Double {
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
        let coverage: Double
        switch (defense.instructions.defense, zone) {
        case (.protectRim, .inside), (.closeOut, .three): coverage = -0.035
        case (.protectRim, .three), (.closeOut, .inside): coverage = 0.035
        default: coverage = 0
        }
        var chance = base + (skill - 75) * 0.0032 + matchup + homeEdge + form + coverage
        if rushed { chance -= 0.05 }
        if let target = defense.instructions.pressureID {
            chance += player.id == target ? -0.055 : 0.014
        }
        return min(bounds.upperBound, max(bounds.lowerBound, chance))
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
        recorder: inout PlayRecorder,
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
                let sc = scores(offense: offense, defense: defense)
                let label = attempts == 1 ? "加罚命中" : "第 \(attempt + 1)/\(attempts) 罚命中"
                recorder.emit(
                    teamID: offense.box.teamID,
                    primary: player,
                    kind: .freeThrowMade,
                    pointsScored: 1,
                    homeScore: sc.home,
                    awayScore: sc.away,
                    text: label
                )
            } else {
                let sc = scores(offense: offense, defense: defense)
                let label = attempts == 1 ? "加罚偏出" : "第 \(attempt + 1)/\(attempts) 罚不中"
                recorder.emit(
                    teamID: offense.box.teamID,
                    primary: player,
                    kind: .freeThrowMissed,
                    homeScore: sc.home,
                    awayScore: sc.away,
                    text: label
                )
                if attempt == attempts - 1 {
                    rebound(offense: &offense, defense: &defense, recorder: &recorder, random: &random)
                }
            }
        }
    }

    private static func rebound(
        offense: inout Side,
        defense: inout Side,
        recorder: inout PlayRecorder,
        random: inout GameRandom
    ) {
        let offensiveRate = min(0.34, max(0.14, 0.24
            + (offense.reboundingStrength - defense.reboundingStrength) * 0.011))
        if random.unit() < offensiveRate {
            let rebounder = offense.choose(offense.rebounding, random: &random)
            offense.box.players[rebounder].offensiveRebounds += 1
            let player = offense.roster[rebounder].player
            let sc = scores(offense: offense, defense: defense)
            recorder.emit(
                teamID: offense.box.teamID,
                primary: player,
                kind: .offensiveRebound,
                homeScore: sc.home,
                awayScore: sc.away,
                text: "拼下前场篮板，赢得二次进攻机会"
            )
        } else {
            let rebounder = defense.choose(defense.rebounding, random: &random)
            defense.box.players[rebounder].defensiveRebounds += 1
            let player = defense.roster[rebounder].player
            let sc = scores(offense: offense, defense: defense)
            recorder.emit(
                teamID: defense.box.teamID,
                primary: player,
                kind: .defensiveRebound,
                homeScore: sc.home,
                awayScore: sc.away,
                text: "保护下后场篮板"
            )
        }
    }

    @discardableResult
    private static func creditFoul(to defense: inout Side, random: inout GameRandom) -> Player? {
        let weights = defense.roster.indices.map { index -> Double in
            guard defense.box.players[index].fouls < 6 else { return 0 }
            return Double(defense.roster[index].slot.minutes * max(1, defense.roster[index].player.defense))
        }
        guard weights.contains(where: { $0 > 0 }) else { return nil }
        let player = defense.choose(weights, random: &random)
        defense.box.players[player].fouls += 1
        return defense.roster[player].player
    }

}
