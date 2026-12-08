import Foundation

public enum EraScenarioCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case modern
    case retro
    case alltime

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .modern: return "现代 NBA"
        case .retro: return "复古传奇"
        case .alltime: return "历史巅峰"
        }
    }

    public var shortBadge: String {
        switch self {
        case .modern: return "现代"
        case .retro: return "复古"
        case .alltime: return "传奇"
        }
    }
}

public struct EraScenario: Identifiable, Hashable, Sendable {
    public let id: String
    public let category: EraScenarioCategory
    public let startYear: Int
    public let badge: String
    public let title: String
    public let subtitle: String
    public let tag: String
    public let playerCount: Int
    public let starsSummary: String

    public var defaultAutoHistoricalDrafts: Bool {
        category != .alltime && startYear < 2025
    }
}

public enum EraScenarioCatalog {
    public static let defaultScenarioID = "2025"

    private struct RawScenario: Decodable {
        let id: String
        let category: EraScenarioCategory
        let startYear: Int
        let badge: String
        let title: String
        let subtitle: String
        let tag: String
        let playerCount: Int
        let starsSummary: String
        let players: [[AnyCodableValue]]
    }

    private enum AnyCodableValue: Decodable {
        case int(Int)
        case string(String)
        case intArray([Int])

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let v = try? c.decode(Int.self) {
                self = .int(v)
            } else if let v = try? c.decode(String.self) {
                self = .string(v)
            } else if let v = try? c.decode([Int].self) {
                self = .intArray(v)
            } else {
                self = .int(0)
            }
        }

        var intValue: Int {
            if case .int(let v) = self { return v }
            return 0
        }

        var stringValue: String {
            if case .string(let v) = self { return v }
            return ""
        }

        var intArrayValue: [Int] {
            if case .intArray(let v) = self { return v }
            return []
        }
    }

    private static let rawScenarios: [RawScenario] = {
        guard let url = Bundle.module.url(forResource: "era_scenarios", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let parsed = try? JSONDecoder().decode([RawScenario].self, from: data) else {
            return []
        }
        return parsed
    }()

    public static let all: [EraScenario] = {
        if rawScenarios.isEmpty {
            return [
                EraScenario(
                    id: defaultScenarioID,
                    category: .modern,
                    startYear: 2025,
                    badge: "2025",
                    title: "2025–26 赛季",
                    subtitle: "弗拉格菜鸟年 · 2026 届真新秀待选",
                    tag: "默认最全",
                    playerCount: 1191,
                    starsSummary: "尼古拉-约基奇95 / 亚历山大93 / 文班亚马92"
                )
            ]
        }
        return rawScenarios.map {
            EraScenario(
                id: $0.id,
                category: $0.category,
                startYear: $0.startYear,
                badge: $0.badge,
                title: $0.title,
                subtitle: $0.subtitle,
                tag: $0.tag,
                playerCount: $0.playerCount,
                starsSummary: $0.starsSummary
            )
        }
    }()

    public static func scenario(id: String) -> EraScenario {
        all.first(where: { $0.id == id }) ?? all[0]
    }

    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var rosters: [String: Roster] = [:]
    }

    private static let cache = CacheBox()

    public static func roster(for scenarioID: String) throws -> Roster {
        if scenarioID == defaultScenarioID {
            return try Roster.bundled()
        }
        cache.lock.lock()
        if let hit = cache.rosters[scenarioID] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let base = try Roster.bundled()
        guard let raw = rawScenarios.first(where: { $0.id == scenarioID }), !raw.players.isEmpty else {
            return base
        }

        let players: [Player] = raw.players.compactMap { row -> Player? in
            guard row.count >= 31 else { return nil }
            let pid = row[0].intValue
            let name = row[1].stringValue
            let eng = row[2].stringValue
            let teamID = row[3].intValue
            let pos = Position(rawValue: row[4].intValue) ?? .pointGuard
            let secRaw = row[5].intValue
            let sec = secRaw > 0 ? Position(rawValue: secRaw) : nil
            let age = row[6].intValue
            let yearsLeague = row[7].intValue
            let rating = row[8].intValue
            let offense = row[9].intValue
            let defense = row[10].intValue
            let potential = row[11].intValue
            let salary = row[12].intValue
            let contractYears = row[13].intValue
            let draft = row[14].stringValue
            let heightCm = row[15].intValue
            let weightKg = row[16].intValue
            let nationality = row[17].stringValue
            let imgRaw = row[18].intValue
            let imageID: Int? = (imgRaw > 0 && imgRaw != 5001) ? imgRaw : nil

            let skills = PlayerSkills(
                passing: row[22].intValue,
                rebounding: row[23].intValue,
                perimeter: row[21].intValue,
                interior: row[19].intValue,
                midRange: row[20].intValue,
                physique: row[26].intValue,
                block: row[25].intValue,
                steal: row[24].intValue,
                insideTendency: row[27].intValue,
                outsideTendency: row[28].intValue,
                midRangeTendency: row[29].intValue
            )

            let h = row[30].intArrayValue
            let honors = PlayerHonors(
                allStars: h.count > 4 ? h[4] : 0,
                allStarsMvps: 0,
                allTeam1: h.count > 5 ? h[5] : 0,
                allTeam2: 0,
                allTeam3: 0,
                best3ptsers: 0,
                bestBlockers: 0,
                bestPassers: 0,
                bestRebounders: 0,
                bestRookie: 0,
                bestScorers: 0,
                bestStealers: 0,
                defTeam1: 0,
                defTeam2: 0,
                defTeam3: 0,
                dpoy: h.count > 3 ? h[3] : 0,
                fmvps: h.count > 2 ? h[2] : 0,
                mvps: h.count > 1 ? h[1] : 0,
                rings: h.count > 0 ? h[0] : 0,
                sixmans: 0
            )

            return Player(
                id: pid,
                teamID: teamID,
                name: name,
                englishName: eng,
                position: pos,
                secondaryPosition: sec,
                rating: rating,
                age: age,
                salary: salary,
                contractYears: contractYears,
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
                offense: offense,
                defense: defense,
                yearsLeague: yearsLeague,
                loyalty: 3,
                draft: Int(draft) ?? 0,
                height: heightCm,
                weight: weightKg,
                nationality: nationality,
                injuryState: 0,
                energy: 99,
                honors: honors,
                pendingContract: nil,
                retired: false,
                retiredYear: nil,
                hallOfFameYear: nil,
                hallOfFameScore: nil,
                experience: 0,
                imageID: imageID
            )
        }

        let built = Roster(
            teams: base.teams,
            players: players,
            coaches: base.coaches
        )
        cache.lock.lock()
        cache.rosters[scenarioID] = built
        cache.lock.unlock()
        return built
    }
}

public extension Season {
    /// Replaces the season's random draft pool with the real historical NBA draft class
    /// for `draftYear` (1947–2026) when available, deduplicating against active players
    /// and topping up to at least 65 prospects so two 30-team rounds always complete cleanly.
    mutating func applyAutoHistoricalDraftClass(for draftYear: Int, seed: UInt64) {
        guard HistoricalDraftCatalog.draftClass(for: draftYear) != nil else { return }
        let added = importHistoricalDraftClass(year: draftYear, replaceExistingRandom: true)
        guard added > 0 else { return }
        // Auto-loaded historical rookies are the natural class for this era, not manual God Mode additions.
        customProspectIDs.removeAll()

        if var state = draftState, state.prospectIDs.count < 65 {
            let needed = 65 - state.prospectIDs.count
            let filler = DraftRules.generateProspects(
                startingID: (players.map(\.id).max() ?? 0) + 1,
                startYear: draftYear - 1,
                seed: seed ^ UInt64(draftYear)
            )
            var existingNames = activePlayerNames
            var appended = 0
            for prospect in filler where appended < needed {
                guard !existingNames.contains(prospect.name) else { continue }
                existingNames.insert(prospect.name)
                players.append(prospect)
                state.prospectIDs.append(prospect.id)
                appended += 1
            }
            draftState = state
        }
    }
}
