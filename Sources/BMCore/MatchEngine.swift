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
    private struct Side {
        let roster: [Participant]
        let usage: [Double]
        let rebounding: [Double]
        let passing: [Double]
        let strength: Double
        var box: BoxScore
        var score = 0

        init(teamID: Int, roster: [Participant]) {
            self.roster = roster
            usage = Self.weights(roster) { Double(max(10, $0.rating - 23)) }
            rebounding = Self.weights(roster) { Double(max(1, $0.rebounding)) }
            passing = Self.weights(roster) { Double(max(1, $0.passing - 30)) }
            strength = roster.reduce(0) { $0 + Double($1.slot.minutes * $1.player.rating) } / 240
            box = BoxScore(teamID: teamID, players: roster.map {
                PlayerLine(playerID: $0.player.id, name: $0.player.name, minutes: $0.slot.minutes)
            })
        }

        private static func weights(_ roster: [Participant], metric: (Player) -> Double) -> [Double] {
            var total = 0.0
            return roster.map { p in
                total += Double(p.slot.minutes) * metric(p.player)
                return total
            }
        }

        func choose(_ weights: [Double], random: inout GameRandom) -> Int {
            let threshold = random.unit() * (weights.last ?? 0)
            return weights.firstIndex { $0 > threshold } ?? 0
        }
    }

    static func play(_ fixture: Fixture, home: [Participant], away: [Participant], random: inout GameRandom) -> GameResult {
        var local = Side(teamID: fixture.homeID, roster: home)
        var visitor = Side(teamID: fixture.awayID, roster: away)
        for _ in 0..<4 {
            period(count: 23 + Int(random.next() % 5), home: &local, away: &visitor, random: &random)
        }
        while local.score == visitor.score {
            for i in local.roster.indices where local.roster[i].slot.starter { local.box.players[i].minutes += 5 }
            for i in visitor.roster.indices where visitor.roster[i].slot.starter { visitor.box.players[i].minutes += 5 }
            period(count: 9 + Int(random.next() % 3), home: &local, away: &visitor, random: &random)
        }
        return GameResult(fixture: fixture, home: local.box, away: visitor.box)
    }

    private static func period(count: Int, home: inout Side, away: inout Side, random: inout GameRandom) {
        let previous = (home.score, away.score)
        for _ in 0..<count {
            possession(offense: &home, defense: &away, bonus: 0.015, random: &random)
            possession(offense: &away, defense: &home, bonus: 0, random: &random)
        }
        home.box.periods.append(home.score - previous.0)
        away.box.periods.append(away.score - previous.1)
    }

    private static func possession(offense: inout Side, defense: inout Side, bonus: Double, random: inout GameRandom) {
        guard random.unit() > 0.115 else { return }
        let shooter = offense.choose(offense.usage, random: &random)
        let player = offense.roster[shooter].player
        if random.unit() < 0.13 {
            let rate = 0.74 + Double(player.rating - 72) * 0.003
            let points = (random.unit() < rate ? 1 : 0) + (random.unit() < rate ? 1 : 0)
            offense.box.players[shooter].points += points
            offense.score += points
            return
        }
        let three = random.unit() < 0.33 + Double(player.outsideTendency - 65) * 0.007
        let shotSkill = Double(three ? player.perimeter : player.interior)
        let advantage = (offense.strength - defense.strength) * 0.0025
        let chance = (three ? 0.355 : 0.535) + (shotSkill - 75) * 0.004 + advantage + bonus
        offense.box.players[shooter].attempted += 1
        if random.unit() < chance {
            let points = three ? 3 : 2
            offense.box.players[shooter].points += points
            offense.box.players[shooter].made += 1
            offense.score += points
            let passer = offense.choose(offense.passing, random: &random)
            if passer != shooter && random.unit() < 0.78 { offense.box.players[passer].assists += 1 }
        } else if random.unit() < 0.24 {
            let rebounder = offense.choose(offense.rebounding, random: &random)
            offense.box.players[rebounder].rebounds += 1
        } else {
            let rebounder = defense.choose(defense.rebounding, random: &random)
            defense.box.players[rebounder].rebounds += 1
        }
    }
}
