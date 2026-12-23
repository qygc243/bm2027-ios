import Foundation

public struct DraftPick: Codable, Equatable, Identifiable, Sendable {
    public let round: Int
    public let position: Int
    public var teamID: Int
    public var originalTeamID: Int?
    public var playerID: Int?
    public var passed: Bool

    public var overallPosition: Int { (round - 1) * 30 + position }
    public var id: Int { overallPosition }

    public func asset(year: Int) -> TradePick {
        TradePick(draftYear: year, round: round, originalTeamID: originalTeamID ?? teamID)
    }
}

public struct DraftState: Codable, Equatable, Sendable {
    public internal(set) var prospectIDs: [Int]
    public var order: [Int]
    public var picks: [DraftPick]
    public var orderAnnounced: Bool
    public var finished: Bool
    public var completedRounds: [Int] = []

    public var nextPick: DraftPick? { picks.first { $0.playerID == nil && !$0.passed } }

    private enum CodingKeys: String, CodingKey {
        case prospectIDs, order, picks, orderAnnounced, finished, completedRounds
    }

    public init(prospectIDs: [Int], order: [Int], secondRoundOrder: [Int]? = nil) {
        self.prospectIDs = prospectIDs
        self.order = order
        picks = Self.makePicks(firstRoundOrder: order, secondRoundOrder: secondRoundOrder ?? order)
        orderAnnounced = false
        finished = false
    }

    mutating func createPicks(order: [Int], secondRoundOrder: [Int]? = nil) {
        self.order = order
        picks = Self.makePicks(firstRoundOrder: order, secondRoundOrder: secondRoundOrder ?? order)
    }

    private static func makePicks(firstRoundOrder: [Int], secondRoundOrder: [Int]) -> [DraftPick] {
        [firstRoundOrder, secondRoundOrder].enumerated().flatMap { roundIndex, teamOrder in
            teamOrder.enumerated().map { index, teamID in
                DraftPick(
                    round: roundIndex + 1,
                    position: index + 1,
                    teamID: teamID,
                    playerID: nil,
                    passed: false
                )
            }
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        prospectIDs = try container.decodeIfPresent([Int].self, forKey: .prospectIDs) ?? []
        let decodedOrder = try container.decodeIfPresent([Int].self, forKey: .order) ?? []
        order = decodedOrder
        let decodedPicks = try container.decodeIfPresent([DraftPick].self, forKey: .picks) ?? []
        picks = decodedPicks.isEmpty && !decodedOrder.isEmpty
            ? (1...2).flatMap { round in
                decodedOrder.enumerated().map {
                    DraftPick(round: round, position: $0.offset + 1, teamID: $0.element, playerID: nil, passed: false)
                }
            }
            : decodedPicks
        orderAnnounced = try container.decodeIfPresent(Bool.self, forKey: .orderAnnounced) ?? !order.isEmpty
        finished = try container.decodeIfPresent(Bool.self, forKey: .finished) ?? false
        completedRounds = try container.decodeIfPresent([Int].self, forKey: .completedRounds) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(prospectIDs, forKey: .prospectIDs)
        try container.encode(order, forKey: .order)
        try container.encode(picks, forKey: .picks)
        try container.encode(orderAnnounced, forKey: .orderAnnounced)
        try container.encode(finished, forKey: .finished)
        try container.encode(completedRounds, forKey: .completedRounds)
    }
}

public enum DraftRules {
    public static func salary(round: Int, position: Int, salaryIndex: Double) -> Int {
        guard round == 1 else { return 0 }
        let base: Int
        let scale = [
            12_000_000, 11_500_000, 11_000_000, 10_500_000, 10_000_000,
            9_500_000, 9_000_000, 8_500_000, 8_000_000, 7_500_000,
            7_250_000, 7_000_000, 6_750_000, 6_500_000, 6_250_000,
            6_000_000, 5_750_000, 5_500_000, 5_250_000, 5_000_000,
            4_750_000, 4_500_000, 4_250_000, 4_000_000, 3_750_000,
            3_500_000, 3_250_000, 3_000_000, 2_750_000, 2_500_000
        ]
        base = scale[min(30, max(1, position)) - 1]
        return SalaryRules.scaled(base, index: salaryIndex)
    }

    static func contractYears(round: Int) -> Int {
        round == 1 ? 4 : 0
    }

    public static func needs(_ player: Player, roster: [Player]) -> Bool {
        Position.allCases.contains { position in
            let count = roster.reduce(0.0) { total, current in
                if current.position == position { return total + 1 }
                if current.secondaryPosition == position { return total + 0.75 }
                return total
            }
            return count < 2 && (player.position == position || player.secondaryPosition == position)
        }
    }

    static func bestAvailable(
        _ players: [Player],
        roster: [Player],
        random: inout GameRandom
    ) -> Player? {
        let sorted = players.filter { !$0.retired }.sorted {
            let lhs = marketValue($0)
            let rhs = marketValue($1)
            if lhs != rhs { return lhs > rhs }
            return $0.id < $1.id
        }
        guard sorted.count >= 4 else { return nil }
        let top = Array(sorted.prefix(3))
        return top.first { needs($0, roster: roster) }
            ?? top[Season.randomInt(0...2, random: &random)]
    }

    private static func marketValue(_ player: Player) -> Double {
        let ageDivisor = player.age / 3 == 10 ? 9 : player.age / 3
        let raw = max(player.rating, 60) + player.potential - ageDivisor - 40
        var value = Double(abs(raw) * raw) / 12 - 10
        let salaryBase = RenewalRules.salaryBase(for: player)
        if salaryBase != 0 {
            let salaryFactor = player.contractYears * (salaryBase - player.salary) / salaryBase
            value += Double(Int(value * Double(salaryFactor) / 10))
        }
        if player.age > 30 { value += value / 10 }
        if player.interior > 85 {
            value += 20
        } else if player.interior > 76 {
            value += 10
        }
        if player.perimeter > 85 {
            value += 20
        } else if player.perimeter > 76 {
            value += 10
        }
        return value
    }

    private struct ChineseNamePools: Decodable {
        let internationalGivenNames: [String]
        let internationalSurnames: [String]
        let chinaGivenNames: [String]
        let chinaSurnames: [String]
        let japanGivenNames: [String]
        let japanSurnames: [String]
        let koreaGivenNames: [String]
        let koreaSurnames: [String]
        let virtualNationalities: [String]
    }

    private static let chineseNamePools: ChineseNamePools = {
        guard let url = Bundle.module.url(forResource: "draft_names_zh", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let pools = try? JSONDecoder().decode(ChineseNamePools.self, from: data) else {
            fatalError("Missing Chinese-language draft name pools")
        }
        return pools
    }()

    private static let realProspects2026: [Player] = {
        guard let url = Bundle.module.url(forResource: "real_rookies_2026", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let prospects = try? JSONDecoder().decode([Player].self, from: data) else {
            fatalError("Missing 2026 real draft prospects")
        }
        return prospects
    }()

    private static func randomElement(from values: [String], random: inout GameRandom) -> String {
        values[Season.randomInt(0...(values.count - 1), random: &random)]
    }

    static func internationalNameAndNationality(random: inout GameRandom) -> (name: String, nationality: String) {
        let nameType = Season.randomInt(0...199, random: &random)
        if nameType <= 1 {
            let surnameLimit = Season.randomInt(0...10, random: &random) == 0
                ? chineseNamePools.chinaSurnames.count - 1
                : 0x197
            let surname = chineseNamePools.chinaSurnames[
                Season.randomInt(0...surnameLimit, random: &random)
            ]
            let givenName = randomElement(from: chineseNamePools.chinaGivenNames, random: &random)
            return ("\(givenName)·\(surname)", "中国")
        }
        if nameType == 2 {
            let givenName = randomElement(from: chineseNamePools.japanGivenNames, random: &random)
            let surname = randomElement(from: chineseNamePools.japanSurnames, random: &random)
            return ("\(givenName)·\(surname)", "日本")
        }
        if nameType == 3 {
            let givenName = randomElement(from: chineseNamePools.koreaGivenNames, random: &random)
            let surname = randomElement(from: chineseNamePools.koreaSurnames, random: &random)
            return ("\(givenName)·\(surname)", "韩国")
        }
        let givenName = randomElement(from: chineseNamePools.internationalGivenNames, random: &random)
        let surname = randomElement(from: chineseNamePools.internationalSurnames, random: &random)
        let nationality = chineseNamePools.virtualNationalities[
            Season.randomInt(0...(chineseNamePools.virtualNationalities.count - 1), random: &random)
        ]
        return ("\(givenName)·\(surname)", nationality)
    }

    static func generateProspects(after roster: [Player], startYear: Int, seed: UInt64) -> [Player] {
        let nextID = (roster.map(\.id).max() ?? 0) + 1
        return generateProspects(startingID: nextID, startYear: startYear, seed: seed, roster: roster)
    }

    static func generateProspects(
        startingID: Int, startYear: Int, seed: UInt64, roster: [Player]? = nil
    ) -> [Player] {
        let occupied = roster.map { Set($0.map(\.id)) }
        var keys = Set((roster ?? []).lazy.filter { !$0.retired }.flatMap(\.identityKeys))
        guard startYear == 2026 else {
            return randomProspects(startingID: startingID, startYear: startYear, seed: seed, excluding: keys)
        }
        var nextID = max(startingID, (realProspects2026.map(\.id).max() ?? 0) + 1)
        var rookies: [Player] = []
        for rookie in realProspects2026 {
            guard keys.isDisjoint(with: rookie.identityKeys) else { continue }
            keys.formUnion(rookie.identityKeys)
            // A high custom ID does not mean every lower ID is taken.
            if occupied?.contains(rookie.id) ?? (rookie.id < startingID) {
                rookies.append(rookie.assigningDraftID(nextID))
                nextID += 1
            } else {
                rookies.append(rookie)
            }
        }
        return randomProspects(startingID: nextID, startYear: startYear, seed: seed, including: rookies, excluding: keys)
    }

    static func randomProspects(
        startingID: Int, startYear: Int, seed: UInt64, including rookies: [Player] = [],
        excluding keys: Set<String> = []
    ) -> [Player] {
        var random = GameRandom(state: seed ^ UInt64(startYear))
        var players = rookies
        var used = keys
        var nextGeneratedID = startingID
        let rookieWeights = [
            [11, 7, 14, 10, 17, 9, 14, 11],
            [11, 5, 13, 10, 15, 10, 15, 12],
            [13, 11, 12, 12, 14, 12, 13, 13],
            [15, 14, 9, 13, 12, 15, 12, 11],
            [14, 15, 7, 14, 11, 16, 11, 10]
        ]
        for position in Position.allCases {
            let importedCount = players.filter { $0.position == position }.count
            for _ in 0..<max(0, 15 - importedCount) {
                let age = (0..<8).map { _ in Season.randomInt(18...26, random: &random) }.sorted()[2]
                var potential = (0..<8).map { _ in Season.randomInt(1...10, random: &random) }.sorted()[3]
                if (8...9).contains(potential), Season.randomInt(0...2, random: &random) == 0 {
                    potential += 1
                }
                var identity = internationalNameAndNationality(random: &random)
                while !used.insert(PlayerIdentity.keys(identity.name, "").first ?? "").inserted {
                    identity = internationalNameAndNationality(random: &random)
                }
                let secondaryDraw = Season.randomInt(1...5, random: &random)
                let adjustedSecondaryDraw = potential >= 5 ? secondaryDraw - 1 : secondaryDraw
                let secondary: Position? = {
                    guard adjustedSecondaryDraw < 3 else { return nil }
                    if position == .pointGuard { return .shootingGuard }
                    if position == .center { return .powerForward }
                    return Season.randomInt(1...2, random: &random) == 2
                        ? Position(rawValue: position.rawValue - 1)
                        : Position(rawValue: position.rawValue + 1)
                }()
                var baseSkill = potential * 2
                    + Season.randomInt((8 + age - 20)...(38 + age - 20), random: &random)
                var attributes = [Int](repeating: 25, count: 8)
                var tendencies = [Int](repeating: 25, count: 3)
                for skillIndex in 1...8 {
                    var weight = rookieWeights[position.rawValue - 1][skillIndex - 1]
                    if skillIndex == 5 && weight > 12 { baseSkill -= 2 }
                    weight = min(15, weight)
                    let unbounded = baseSkill + 2 * weight + Season.randomInt(0...weight, random: &random)
                    attributes[skillIndex - 1] = min(95, max(25, unbounded))
                    if skillIndex > 5 {
                        tendencies[skillIndex - 6] = min(
                            85,
                            max(25, unbounded + Season.randomInt(-10...10, random: &random))
                        )
                    }
                }
                if attributes[0] <= 60 {
                    attributes[0] = Season.randomInt(60...70, random: &random)
                }
                var skills = makeSkills(attributes: attributes, tendencies: tendencies)
                let maximumOverall = potential < 9 ? 78 : 81
                while true {
                    let overall = PlayerRatings.overall(position: position, skills: skills)
                    if overall > maximumOverall {
                        let skillIndex = Season.randomInt(2...11, random: &random)
                        let change = Season.randomInt(-3 ... -1, random: &random)
                        updateGeneratedSkill(skillIndex, by: change, attributes: &attributes, tendencies: &tendencies)
                    } else if overall < 56 {
                        let skillIndex = Season.randomInt(1...11, random: &random)
                        let change = Season.randomInt(1...3, random: &random)
                        updateGeneratedSkill(skillIndex, by: change, attributes: &attributes, tendencies: &tendencies)
                    } else {
                        break
                    }
                    skills = makeSkills(attributes: attributes, tendencies: tendencies)
                }
                let bodyRange: (height: ClosedRange<Int>, weight: ClosedRange<Int>)
                switch position {
                case .pointGuard: bodyRange = (185...196, 80...92)
                case .shootingGuard: bodyRange = (190...198, 85...98)
                case .smallForward: bodyRange = (198...206, 90...105)
                case .powerForward: bodyRange = (203...211, 100...115)
                case .center: bodyRange = (208...221, 105...125)
                }
                let id = nextGeneratedID
                nextGeneratedID += 1
                players.append(Player(
                    id: id,
                    teamID: 0,
                    name: identity.name,
                    englishName: identity.name,
                    position: position,
                    secondaryPosition: secondary,
                    rating: PlayerRatings.overall(position: position, skills: skills),
                    age: age,
                    salary: 0,
                    contractYears: 0,
                    passing: skills.passing,
                    rebounding: skills.rebounding,
                    perimeter: skills.perimeter,
                    interior: skills.interior,
                    outsideTendency: skills.outsideTendency,
                    potential: potential,
                    midRange: skills.midRange,
                    physique: skills.physique,
                    block: skills.block,
                    steal: skills.steal,
                    insideTendency: skills.insideTendency,
                    midRangeTendency: skills.midRangeTendency,
                    offense: PlayerRatings.offense(position: position, skills: skills),
                    defense: PlayerRatings.defense(position: position, skills: skills),
                    yearsLeague: 0,
                    loyalty: Player.defaultLoyalty(id: id),
                    draft: startYear * 100,
                    height: Season.randomInt(bodyRange.height, random: &random),
                    weight: Season.randomInt(bodyRange.weight, random: &random),
                    nationality: identity.nationality,
                    injuryState: 0,
                    energy: 99,
                    honors: PlayerHonors(
                        allStars: 0, allStarsMvps: 0, allTeam1: 0, allTeam2: 0, allTeam3: 0,
                        best3ptsers: 0, bestBlockers: 0, bestPassers: 0, bestRebounders: 0,
                        bestRookie: 0, bestScorers: 0, bestStealers: 0,
                        defTeam1: 0, defTeam2: 0, defTeam3: 0, dpoy: 0, fmvps: 0,
                        mvps: 0, rings: 0, sixmans: 0
                    ),
                    pendingContract: nil
                ))
            }
        }
        return players
    }

    private static func makeSkills(attributes: [Int], tendencies: [Int]) -> PlayerSkills {
        PlayerSkills(
            passing: attributes[4],
            rebounding: attributes[3],
            perimeter: attributes[6],
            interior: attributes[5],
            midRange: attributes[7],
            physique: attributes[0],
            block: attributes[1],
            steal: attributes[2],
            insideTendency: tendencies[0],
            outsideTendency: tendencies[1],
            midRangeTendency: tendencies[2]
        )
    }

    private static func updateGeneratedSkill(
        _ index: Int,
        by change: Int,
        attributes: inout [Int],
        tendencies: inout [Int]
    ) {
        if index <= 8 {
            attributes[index - 1] = min(99, max(25, attributes[index - 1] + change))
        } else {
            tendencies[index - 9] = min(99, max(25, tendencies[index - 9] + change))
        }
    }
}
