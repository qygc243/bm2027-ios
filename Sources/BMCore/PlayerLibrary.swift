import Foundation

public enum PlayerLibraryPack: String, Codable, CaseIterable, Identifiable, Sendable {
    case custom
    case hof
    case slamDunk
    case kuroko
    case fireball

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .custom: return "我的球员"
        case .hof: return "名人堂"
        case .slamDunk: return "灌篮高手"
        case .kuroko: return "黑子的篮球"
        case .fireball: return "篮球火"
        }
    }

    public static var builtInPacks: [PlayerLibraryPack] {
        [.hof, .slamDunk, .kuroko, .fireball]
    }
}

public enum LibraryDestination: Equatable, Sendable {
    case team(Int)
    case freeAgency
    case draftClass
}

public struct LibraryPlayer: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var pack: PlayerLibraryPack
    public var name: String
    public var englishName: String
    public var position: Position
    public var secondaryPosition: Position?
    public var age: Int
    public var potential: Int
    public var loyalty: Int
    public var heightCm: Int
    public var weightKg: Int
    public var imageID: Int?
    public var skills: PlayerSkills

    public init(
        id: UUID = UUID(),
        pack: PlayerLibraryPack = .custom,
        name: String,
        englishName: String = "",
        position: Position = .pointGuard,
        secondaryPosition: Position? = nil,
        age: Int = 20,
        potential: Int = 8,
        loyalty: Int = 4,
        heightCm: Int = 198,
        weightKg: Int = 94,
        imageID: Int? = nil,
        skills: PlayerSkills
    ) {
        self.id = id
        self.pack = pack
        self.name = name
        self.englishName = englishName.isEmpty ? name : englishName
        self.position = position
        self.secondaryPosition = secondaryPosition
        self.age = min(45, max(17, age))
        self.potential = min(11, max(1, potential))
        self.loyalty = min(6, max(1, loyalty))
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.imageID = imageID
        self.skills = skills
    }

    public var rating: Int {
        PlayerRatings.overall(position: position, skills: skills)
    }

    public var offense: Int {
        PlayerRatings.offense(position: position, skills: skills)
    }

    public var defense: Int {
        PlayerRatings.defense(position: position, skills: skills)
    }

    public static func fromPlayer(_ player: Player, pack: PlayerLibraryPack = .custom) -> LibraryPlayer {
        LibraryPlayer(
            pack: pack,
            name: player.name,
            englishName: player.englishName,
            position: player.position,
            secondaryPosition: player.secondaryPosition,
            age: player.age,
            potential: player.potential,
            loyalty: player.loyalty,
            heightCm: player.height,
            weightKg: player.weight,
            imageID: player.imageID,
            skills: player.skills
        )
    }

    public static func preset(_ kind: PresetKind) -> LibraryPlayer {
        switch kind {
        case .superRookie:
            return LibraryPlayer(
                name: "新星球员",
                position: .pointGuard,
                age: 19,
                potential: 10,
                loyalty: 4,
                heightCm: 193,
                weightKg: 88,
                skills: PlayerSkills(passing: 82, rebounding: 62, perimeter: 84, interior: 78, midRange: 80, physique: 80, block: 55, steal: 78, insideTendency: 78, outsideTendency: 84, midRangeTendency: 80)
            )
        case .allStar:
            return LibraryPlayer(
                name: "核心巨星",
                position: .smallForward,
                age: 24,
                potential: 11,
                loyalty: 4,
                heightCm: 201,
                weightKg: 100,
                skills: PlayerSkills(passing: 80, rebounding: 82, perimeter: 86, interior: 88, midRange: 87, physique: 88, block: 74, steal: 82, insideTendency: 88, outsideTendency: 86, midRangeTendency: 87)
            )
        case .threeAndD:
            return LibraryPlayer(
                name: "3D 锋线",
                position: .shootingGuard,
                age: 23,
                potential: 8,
                loyalty: 5,
                heightCm: 198,
                weightKg: 94,
                skills: PlayerSkills(passing: 68, rebounding: 68, perimeter: 86, interior: 70, midRange: 76, physique: 80, block: 68, steal: 84, insideTendency: 70, outsideTendency: 86, midRangeTendency: 76)
            )
        }
    }

    public enum PresetKind: String, CaseIterable, Identifiable {
        case superRookie = "超级新星"
        case allStar = "全明星"
        case threeAndD = "3D 角色"
        public var id: String { rawValue }
    }
}

public enum BuiltInPlayerPacks {
    private struct RawEntry: Decodable {
        let pack: String
        let name: String
        let englishName: String
        let position: Int
        let secondaryPosition: Int?
        let age: Int
        let potential: Int
        let loyalty: Int
        let heightCm: Int
        let weightKg: Int
        let imageID: Int
        let skills: RawSkills
    }

    private struct RawSkills: Decodable {
        let interior: Int
        let midRange: Int
        let perimeter: Int
        let passing: Int
        let rebounding: Int
        let steal: Int
        let block: Int
        let physique: Int
    }

    public static let all: [LibraryPlayer] = {
        guard let url = Bundle.module.url(forResource: "player_packs", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode([RawEntry].self, from: data) else {
            return []
        }
        return raw.compactMap { entry -> LibraryPlayer? in
            guard let pack = PlayerLibraryPack(rawValue: entry.pack) else { return nil }
            let pos = Position(rawValue: entry.position) ?? .smallForward
            let sec = entry.secondaryPosition.flatMap { Position(rawValue: $0) }
            let skills = PlayerSkills(
                passing: entry.skills.passing,
                rebounding: entry.skills.rebounding,
                perimeter: entry.skills.perimeter,
                interior: entry.skills.interior,
                midRange: entry.skills.midRange,
                physique: entry.skills.physique,
                block: entry.skills.block,
                steal: entry.skills.steal,
                insideTendency: entry.skills.interior,
                outsideTendency: entry.skills.perimeter,
                midRangeTendency: entry.skills.midRange
            )
            return LibraryPlayer(
                id: deterministicUUID(seed: "\(entry.pack)::\(entry.name)"),
                pack: pack,
                name: entry.name,
                englishName: entry.englishName,
                position: pos,
                secondaryPosition: sec,
                age: entry.age,
                potential: entry.potential,
                loyalty: entry.loyalty,
                heightCm: entry.heightCm,
                weightKg: entry.weightKg,
                imageID: entry.imageID > 0 ? entry.imageID : nil,
                skills: skills
            )
        }
    }()

    public static func players(in pack: PlayerLibraryPack) -> [LibraryPlayer] {
        all.filter { $0.pack == pack }
    }

    static func deterministicUUID(seed: String) -> UUID {
        var bytes = [UInt8](repeating: 0, count: 16)
        let utf8 = Array(seed.utf8)
        for (i, b) in utf8.enumerated() {
            bytes[i % 16] = bytes[i % 16] &+ b &* UInt8((i % 7) + 1)
        }
        bytes[6] = (bytes[6] & 0x0F) | 0x40
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }
}

public struct HistoricalDraftClass: Identifiable, Sendable {
    public let year: Int
    public let players: [LibraryPlayer]
    public var id: Int { year }

    public var headline: String {
        let topNames = players.prefix(3).map(\.name).joined(separator: " / ")
        return topNames.isEmpty ? "\(year) 届选秀" : topNames
    }
}

public enum HistoricalDraftCatalog {
    private struct RawYear: Decodable {
        let y: Int
        let p: [[JSONValue]]
    }

    private enum JSONValue: Decodable {
        case string(String)
        case int(Int)

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let i = try? c.decode(Int.self) {
                self = .int(i)
            } else {
                self = .string(try c.decode(String.self))
            }
        }

        var str: String {
            if case .string(let s) = self { return s }
            if case .int(let i) = self { return String(i) }
            return ""
        }

        var num: Int {
            if case .int(let i) = self { return i }
            if case .string(let s) = self { return Int(s) ?? 0 }
            return 0
        }
    }

    public static let allClasses: [HistoricalDraftClass] = {
        guard let url = Bundle.module.url(forResource: "historical_drafts", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode([RawYear].self, from: data) else {
            return []
        }
        return raw.map { entry in
            let list: [LibraryPlayer] = entry.p.compactMap { row -> LibraryPlayer? in
                guard row.count >= 15 else { return nil }
                let nm = row[0].str
                let eng = row[1].str
                let pos = Position(rawValue: row[2].num) ?? .smallForward
                let secRaw = row[3].num
                let sec = secRaw > 0 ? Position(rawValue: secRaw) : nil
                let age = row[4].num
                let pot = row[5].num
                let img = row[6].num
                let skills = PlayerSkills(
                    passing: row[10].num,
                    rebounding: row[11].num,
                    perimeter: row[9].num,
                    interior: row[7].num,
                    midRange: row[8].num,
                    physique: row[14].num,
                    block: row[13].num,
                    steal: row[12].num,
                    insideTendency: row[7].num,
                    outsideTendency: row[9].num,
                    midRangeTendency: row[8].num
                )
                return LibraryPlayer(
                    id: BuiltInPlayerPacks.deterministicUUID(seed: "hist:\(entry.y)::\(nm)"),
                    pack: .hof,
                    name: nm,
                    englishName: eng,
                    position: pos,
                    secondaryPosition: sec,
                    age: age,
                    potential: pot,
                    loyalty: 4,
                    heightCm: 198,
                    weightKg: 95,
                    imageID: img > 0 && img != 5001 ? img : nil,
                    skills: skills
                )
            }
            .sorted { ($0.rating, $0.potential) > ($1.rating, $1.potential) }
            return HistoricalDraftClass(year: entry.y, players: list)
        }
    }()

    public static func draftClass(for year: Int) -> HistoricalDraftClass? {
        allClasses.first { $0.year == year }
    }
}

enum PlayerIdentity {
    static func keys(_ name: String, _ englishName: String) -> Set<String> {
        Set([name, englishName].map {
            $0.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
                .lowercased().filter { $0.isLetter || $0.isNumber }
        }.filter { !$0.isEmpty })
    }
}

extension Player {
    var identityKeys: Set<String> { PlayerIdentity.keys(name, englishName) }
}

public extension LibraryPlayer {
    var identityKeys: Set<String> { PlayerIdentity.keys(name, englishName) }
}

public enum DraftClassSource: Sendable {
    case historical(Int)
    case library([LibraryPlayer])

    fileprivate var players: [LibraryPlayer] {
        switch self {
        case .historical(let year): return HistoricalDraftCatalog.draftClass(for: year)?.players ?? []
        case .library(let items): return items
        }
    }
}

public struct DraftImportPreview: Equatable, Sendable {
    public let removed: Int
    public let added: Int
    public let skipped: Int
    public let filler: Int
}

public extension Season {
    /// All non-retired player names currently present in this save (rostered, free agents, and draft prospects).
    var activePlayerNames: Set<String> {
        Set(players.filter { !$0.retired }.map(\.name))
    }

    var activePlayerKeys: Set<String> {
        Set(players.lazy.filter { !$0.retired }.flatMap(\.identityKeys))
    }

    var canEditDraftClass: Bool {
        day <= leagueCalendar.draftRound1Day && draftState?.finished != true && draftState?.order.isEmpty != false
    }

    private func makePlayer(
        from item: LibraryPlayer,
        id: Int,
        destination: LibraryDestination
    ) -> Player {
        Self.makeLibraryPlayer(
            from: item,
            id: id,
            destination: destination,
            salaryIndex: salaryIndex,
            salaryCap: salaryCap,
            draftYear: previewDraftYear
        )
    }

    static func makeLibraryPlayer(
        from item: LibraryPlayer,
        id: Int,
        destination: LibraryDestination,
        salaryIndex: Double,
        salaryCap: Int,
        draftYear previewDraftYear: Int
    ) -> Player {
        let skills = item.skills
        let rating = PlayerRatings.overall(position: item.position, skills: skills)
        let offense = PlayerRatings.offense(position: item.position, skills: skills)
        let defense = PlayerRatings.defense(position: item.position, skills: skills)
        let isDraft = destination == .draftClass
        let assignedTeamID: Int
        let salary: Int
        let contractYears: Int
        let assignedAge: Int

        switch destination {
        case .team(let tid):
            assignedTeamID = tid
            let rawSalary = SalaryRules.scaled(max(SalaryRules.minSalary, (rating - 60) * 1_100_000), index: salaryIndex)
            salary = min(rawSalary, Int(Double(salaryCap) * 0.30))
            contractYears = 3
            assignedAge = item.age
        case .freeAgency:
            assignedTeamID = 0
            salary = 0
            contractYears = 0
            assignedAge = item.age
        case .draftClass:
            assignedTeamID = 0
            salary = 0
            contractYears = 0
            assignedAge = min(22, max(19, item.age))
        }

        return Player(
            id: id,
            teamID: assignedTeamID,
            name: item.name,
            englishName: item.englishName,
            position: item.position,
            secondaryPosition: item.secondaryPosition,
            rating: rating,
            age: assignedAge,
            salary: salary,
            contractYears: contractYears,
            passing: skills.passing,
            rebounding: skills.rebounding,
            perimeter: skills.perimeter,
            interior: skills.interior,
            outsideTendency: skills.outsideTendency,
            potential: item.potential,
            midRange: skills.midRange,
            physique: skills.physique,
            block: skills.block,
            steal: skills.steal,
            insideTendency: skills.insideTendency,
            midRangeTendency: skills.midRangeTendency,
            offense: offense,
            defense: defense,
            yearsLeague: isDraft ? 0 : max(0, assignedAge - 19),
            loyalty: item.loyalty,
            draft: isDraft ? previewDraftYear * 100 : 0,
            height: item.heightCm,
            weight: item.weightKg,
            nationality: "国际",
            injuryState: 0,
            energy: 99,
            honors: PlayerHonors(
                allStars: 0, allStarsMvps: 0, allTeam1: 0, allTeam2: 0, allTeam3: 0,
                best3ptsers: 0, bestBlockers: 0, bestPassers: 0, bestRebounders: 0,
                bestRookie: 0, bestScorers: 0, bestStealers: 0,
                defTeam1: 0, defTeam2: 0, defTeam3: 0, dpoy: 0, fmvps: 0, mvps: 0, rings: 0, sixmans: 0
            ),
            pendingContract: nil,
            retired: false,
            retiredYear: nil,
            hallOfFameYear: nil,
            hallOfFameScore: nil,
            experience: 0,
            imageID: item.imageID
        )
    }

    @discardableResult
    mutating func addLibraryPlayer(_ item: LibraryPlayer, to destination: LibraryDestination) throws -> Player {
        let trimmed = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw GameError.playerNotFound }
        guard destination != .draftClass || canEditDraftClass else { throw GameError.draftLocked }
        if !activePlayerKeys.isDisjoint(with: item.identityKeys) {
            throw GameError.duplicatePlayerName(trimmed)
        }
        if case .team(let tid) = destination, team(tid) == nil {
            throw GameError.playerNotFound
        }
        let nextID = nextPlayerID
        var normalized = item
        normalized.name = trimmed
        let player = makePlayer(from: normalized, id: nextID, destination: destination)
        players.append(player)
        openingRatings[player.id] = player.rating
        openingSkills[player.id] = player.skills

        switch destination {
        case .team(let tid):
            rebuildRotation(for: tid)
        case .freeAgency:
            break
        case .draftClass:
            if var state = draftState {
                if !state.prospectIDs.contains(player.id) {
                    state.prospectIDs.append(player.id)
                }
                draftState = state
            } else {
                draftState = DraftState(prospectIDs: [player.id], order: [])
            }
            customProspectIDs.insert(player.id)
        }
        return player
    }

    /// God Mode move: moves a player cleanly from their current team / free agency / draft pool to `targetTeamID` (0 = free agency), removing from old location with zero duplicates.
    mutating func godMovePlayer(_ playerID: Int, toTeamID targetTeamID: Int) throws {
        guard let index = players.firstIndex(where: { $0.id == playerID && !$0.retired }) else {
            throw GameError.playerNotFound
        }
        if targetTeamID != 0, team(targetTeamID) == nil {
            throw GameError.playerNotFound
        }

        let oldTeamID = players[index].teamID
        if var state = draftState, pendingProspectIDs.contains(playerID) {
            guard canEditDraftClass else { throw GameError.draftLocked }
            state.prospectIDs.removeAll { $0 == playerID }
            draftState = state
            customProspectIDs.remove(playerID)
            historicalProspectIDs.remove(playerID)
        }

        // Remove from old team's rotation
        if oldTeamID != 0 {
            rotations[oldTeamID]?.removeAll { $0.playerID == playerID }
        }

        // Assign new team
        players[index].teamID = targetTeamID
        if targetTeamID == 0 {
            players[index].salary = 0
            players[index].contractYears = 0
            players[index].pendingContract = nil
        } else if players[index].salary <= 0 || players[index].contractYears <= 0 {
            players[index].salary = SalaryRules.scaled(SalaryRules.minSalary, index: salaryIndex)
            players[index].contractYears = 2
        }

        if oldTeamID != 0 {
            rebuildRotation(for: oldTeamID)
        }
        if targetTeamID != 0 {
            rebuildRotation(for: targetTeamID)
        }
    }

    internal var nextPlayerID: Int {
        max(lastRemovedProspectID, players.map(\.id).max() ?? 0) + 1
    }

    private mutating func discardProspects(_ ids: Set<Int>) {
        guard !ids.isEmpty else { return }
        lastRemovedProspectID = max(lastRemovedProspectID, ids.max() ?? 0)
        draftState?.prospectIDs.removeAll { ids.contains($0) }
        players.removeAll { ids.contains($0.id) && $0.teamID == 0 }
        watchlist.removeAll { ids.contains($0) }
        customProspectIDs.subtract(ids)
        historicalProspectIDs.subtract(ids)
        for id in ids {
            openingRatings[id] = nil
            openingSkills[id] = nil
        }
    }

    @discardableResult
    mutating func removeDraftProspect(_ playerID: Int) -> Bool {
        guard canEditDraftClass, draftState?.prospectIDs.contains(playerID) == true else { return false }
        discardProspects([playerID])
        return true
    }

    private var randomProspectIDs: Set<Int> {
        Set(draftState?.prospectIDs ?? []).subtracting(customProspectIDs).subtracting(historicalProspectIDs)
    }

    private mutating func appendProspects(_ prospects: [Player]) {
        if draftState == nil { draftState = DraftState(prospectIDs: [], order: []) }
        players.append(contentsOf: prospects)
        draftState?.prospectIDs.append(contentsOf: prospects.map(\.id))
        for player in prospects {
            openingRatings[player.id] = player.rating
            openingSkills[player.id] = player.skills
        }
    }

    @discardableResult
    private mutating func fillDraftClass(to target: Int, seed: UInt64) -> Int {
        let needed = target - (draftState?.prospectIDs.count ?? 0)
        guard needed > 0 else { return 0 }
        var filler = DraftRules.randomProspects(startingID: nextPlayerID, startYear: previewDraftYear,
                                               seed: seed, excluding: activePlayerKeys)
        var rng = GameRandom(state: seed)
        filler.shuffle(using: &rng)
        appendProspects(Array(filler.prefix(needed)))
        return min(needed, filler.count)
    }

    var draftReplacementConflicts: Set<String> {
        activeKeys(excludingProspects: pendingProspectIDs)
    }

    private func activeKeys(excludingProspects ids: Set<Int>) -> Set<String> {
        Set(players.lazy.filter { !$0.retired && ($0.teamID != 0 || !ids.contains($0.id)) }.flatMap(\.identityKeys))
    }

    private func importPlan(_ source: DraftClassSource, removing ids: Set<Int>) -> (items: [LibraryPlayer], preview: DraftImportPreview) {
        var keys = activeKeys(excludingProspects: ids)
        let candidates = source.players
        let items = candidates.filter { item in
            let incoming = item.identityKeys
            guard !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !incoming.isEmpty, keys.isDisjoint(with: incoming) else { return false }
            keys.formUnion(incoming)
            return true
        }
        let remaining = (draftState?.prospectIDs.count ?? 0) - ids.count
        let preview = DraftImportPreview(removed: items.isEmpty ? 0 : ids.count, added: items.count,
                                         skipped: candidates.count - items.count,
                                         filler: items.isEmpty ? 0 : max(0, 75 - remaining - items.count))
        return (items, preview)
    }

    func draftImportPreview(_ source: DraftClassSource) -> DraftImportPreview? {
        guard canEditDraftClass else { return nil }
        return importPlan(source, removing: pendingProspectIDs).preview
    }

    mutating func replaceDraftClass(with source: DraftClassSource) throws -> DraftImportPreview {
        guard canEditDraftClass else { throw GameError.draftLocked }
        return importDraft(source, removing: pendingProspectIDs, autoSeed: nil)
    }

    mutating func applyAutoHistoricalDraftClass(for draftYear: Int, seed: UInt64) {
        guard canEditDraftClass, draftYear > 0 else { return }
        // Automatic era progression keeps the built-in prospects already generated for this year.
        _ = importDraft(.historical(draftYear), removing: randomProspectIDs, autoSeed: seed ^ UInt64(draftYear))
    }

    private mutating func importDraft(_ source: DraftClassSource, removing ids: Set<Int>, autoSeed: UInt64?) -> DraftImportPreview {
        let plan = importPlan(source, removing: ids)
        guard !plan.items.isEmpty else { return plan.preview }
        discardProspects(ids)
        let firstID = nextPlayerID
        let incoming = plan.items.enumerated().map {
            makePlayer(from: $0.element, id: firstID + $0.offset, destination: .draftClass)
        }
        appendProspects(incoming)
        if case .historical = source { historicalProspectIDs.formUnion(incoming.map(\.id)) }
        if autoSeed == nil { customProspectIDs.formUnion(incoming.map(\.id)) }
        if plan.preview.filler > 0 {
            fillDraftClass(to: 75, seed: autoSeed ?? random.next())
        }
        return plan.preview
    }

    @discardableResult
    mutating func regenerateDraftClassKeepingCustom() -> Int {
        guard canEditDraftClass else { return 0 }
        discardProspects(randomProspectIDs)
        let seed = random.next()
        return fillDraftClass(to: 75 + customProspectIDs.subtracting(historicalProspectIDs).count, seed: seed)
    }

    internal mutating func migrateDraftClass() {
        guard let draftState else { return }
        let ids = Set(draftState.prospectIDs)
        var keys = Set(players.lazy.filter { !$0.retired && !ids.contains($0.id) }.flatMap(\.identityKeys))
        var duplicates = Set<Int>()
        for i in players.indices where ids.contains(players[i].id) {
            let player = players[i]
            players[i].draft = previewDraftYear * 100 + player.draft % 100
            if !customProspectIDs.contains(player.id), player.englishName != player.name || player.imageID != nil {
                historicalProspectIDs.insert(player.id)
                if canEditDraftClass && player.teamID == 0 && !keys.isDisjoint(with: player.identityKeys) {
                    duplicates.insert(player.id)
                }
            }
            keys.formUnion(player.identityKeys)
        }
        discardProspects(duplicates)
        if canEditDraftClass, !duplicates.isEmpty || ids.count < 60 {
            fillDraftClass(to: 75, seed: random.state)
        }
    }

    private mutating func rebuildRotation(for teamID: Int) {
        let healthy = players.filter { $0.teamID == teamID && !$0.retired && $0.injuryState == 0 }
        rotations[teamID] = Self.autoRotation(for: healthy)
    }
}
