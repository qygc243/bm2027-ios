import Foundation

public actor GameStore {
    private struct Save: Codable {
        let version: Int
        let league: League
        var revision: UUID? = nil
    }

    private struct AdvanceJournal: Codable {
        let revision: UUID
        let steps: Int
        let possessionRule: PossessionRule?
    }

    private struct LegacySave: Decodable {
        let version: Int
        let season: Season
    }

    private struct SaveHeader: Decodable {
        let version: Int
    }

    private let originalURL: URL
    public nonisolated let slot: SaveSlot
    private var url: URL { slot.file(relativeTo: originalURL) }
    private var current: League?
    private var revision = UUID()
    private var unsavedSteps = 0
    private var journalURL: URL { url.appendingPathExtension("advance") }

    public init(url: URL, slot: SaveSlot = .first) {
        self.originalURL = url
        self.slot = slot
    }

    public static func lastSlot(at url: URL) -> SaveSlot {
        guard let data = try? Data(contentsOf: url.appendingPathExtension("active")),
              let number = try? JSONDecoder().decode(Int.self, from: data),
              let slot = SaveSlot(rawValue: number),
              FileManager.default.fileExists(atPath: slot.file(relativeTo: url).path)
        else { return .first }
        return slot
    }

    public func rememberSlot() throws {
        try JSONEncoder().encode(slot.rawValue).write(to: originalURL.appendingPathExtension("active"), options: .atomic)
    }

    public func slotInfo() -> SaveSlotInfo {
        do {
            let preview = try currentSavePreview(createIfMissing: false)
            return SaveSlotInfo(id: slot, state: .occupied(preview))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile
            && !FileManager.default.fileExists(atPath: url.path) {
            return SaveSlotInfo(id: slot, state: .empty)
        } catch {
            return SaveSlotInfo(id: slot, state: .unreadable)
        }
    }

    public enum SlotWrite: Sendable {
        case newLeague(NewLeagueOptions)
        case fantasy(FantasyDraft)
        case imported(Data)
    }

    public func writeSlot(_ action: SlotWrite, replacing expected: SaveSlotInfo) throws -> League {
        guard expected.id == slot, expected.state != .unreadable, slotInfo() == expected else {
            throw GameError.unsupportedSave
        }
        let league: League
        switch action {
        case .newLeague(let options):
            league = try Self.newLeague(options: options)
        case .fantasy(let draft):
            league = try draft.makeLeague()
        case .imported(let data):
            league = try Self.decodeSave(from: data).league
        }
        if let previous = expected.preview {
            try createSnapshot(title: "覆盖前备份 · \(previous.teamName) \(previous.seasonLabel)")
        }
        try persist(league)
        return league
    }

    public func load() throws -> Season {
        try loadLeague().season
    }

    public func loadLeague(createIfMissing: Bool = true) throws -> League {
        if let current { return current }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile && createIfMissing {
            // A random seed so a first launch is not the same league on every device.
            let league = try Self.newLeague(options: .init(seed: UInt64.random(in: 1...UInt64.max)))
            try persist(league)
            return league
        }
        let save = try Self.decodeSave(from: Self.unpack(data))
        var league = save.league
        guard let savedRevision = save.revision else {
            try persist(league)
            return league
        }
        revision = savedRevision
        // Between full saves only the deterministic daily advance can change state.
        if FileManager.default.fileExists(atPath: journalURL.path),
           let journal = try? JSONDecoder().decode(AdvanceJournal.self, from: Data(contentsOf: journalURL)),
           journal.revision == savedRevision, (1...league.season.yearLastDay + 2).contains(journal.steps) {
            for _ in 0..<journal.steps {
                _ = try league.season.simulateNextDay(possessionRule: journal.possessionRule ?? .alternating)
            }
            try persist(league)
        }
        current = league
        return league
    }

    public func simulateNextDay() throws -> DayReport {
        var league = try loadLeague()
        var season = league.season
        let report = try season.simulateNextDay()
        league.season = season
        let journal = AdvanceJournal(revision: revision, steps: unsavedSteps + 1, possessionRule: .liveRebounds)
        try JSONEncoder().encode(journal).write(to: journalURL, options: .atomic)
        unsavedSteps = journal.steps
        current = league
        return report
    }

    public func save() throws -> Season {
        let league = try loadLeague()
        try persist(league)
        return league.season
    }

    public func simulate(through day: Int) throws -> (season: Season, result: GameResult?) {
        var league = try loadLeague()
        var season = league.season
        let result = try season.simulate(through: day)
        league.season = season
        try persist(league)
        return (season, result)
    }

    public func coachPeriod(fixture: Fixture, period: Int, plan: PeriodPlan,
                            finish: Bool = false, pauseAtTwoMinutes: Bool = false,
                            possession: Int? = nil) throws -> (season: Season, result: GameResult?) {
        var league = try loadLeague()
        guard league.season.nextFixture == fixture else { throw GameError.unsupportedSave }
        var selected = plan
        let pregameTarget = plan.pressureID.map { id in
            league.season.day < fixture.day && league.season.courtsideOpponents.contains { $0.id == id }
        } ?? false
        while league.season.day < fixture.day {
            let day = league.season.day
            _ = try league.season.simulateNextDay()
            guard league.season.day > day else { throw GameError.seasonNotFinished }
        }
        if pregameTarget, !league.season.courtsideOpponents.contains(where: { $0.id == selected.pressureID }) {
            selected.pressureID = nil
        }
        let report = try league.season.coachPeriod(fixture: fixture, period: period, plan: selected, finish: finish,
                                                  pauseAtTwoMinutes: pauseAtTwoMinutes, possession: possession)
        try persist(league)
        return (league.season, report?.userResult)
    }

    public func setRotation(_ slots: [RotationSlot]) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        try season.setRotation(slots, for: season.userTeamID)
        league.season = season
        try persist(league)
        return season
    }

    public func setTrainingPlan(playerID: Int, plan: TrainingPlan) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        try season.setTrainingPlan(playerID: playerID, plan: plan)
        league.season = season
        try persist(league)
        return season
    }

    public func assignTrainingByPosition() throws -> Season {
        var league = try loadLeague()
        var season = league.season
        season.assignTrainingByPosition()
        league.season = season
        try persist(league)
        return season
    }

    public func updateCoachPlan(_ plan: TeamCoachPlan) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        season.updateCoachPlan(plan)
        league.season = season
        try persist(league)
        return season
    }

    public func toggleWatchlist(_ playerID: Int) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        _ = season.toggleWatchlist(playerID)
        league.season = season
        try persist(league)
        return season
    }

    public func editPlayer(_ id: Int, _ edit: PlayerEdit) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        try season.editPlayer(id, edit)
        league.season = season
        try persist(league)
        return season
    }

    public func submit(_ offer: TradeOffer, force: Bool = false) throws -> (
        season: Season,
        accepted: Bool,
        evaluation: TradeEvaluation
    ) {
        var league = try loadLeague()
        var season = league.season
        let evaluation = try season.evaluate(offer, includeCounter: !force)
        let accepted = try season.submit(offer, force: force)
        league.season = season
        try persist(league)
        return (season, accepted, evaluation)
    }

    public func seekTradeOffers(
        outgoingIDs: Set<Int>,
        outgoingPicks: Set<TradePick>
    ) throws -> [TradeProposal] {
        try loadLeague().season.seekOffers(outgoingIDs: outgoingIDs, outgoingPicks: outgoingPicks)
    }

    public func askPartnerForTrade(
        partnerID: Int,
        outgoingIDs: Set<Int>,
        outgoingPicks: Set<TradePick>,
        incomingIDs: Set<Int>,
        incomingPicks: Set<TradePick>
    ) throws -> [TradeProposal] {
        try loadLeague().season.askPartner(
            partnerID: partnerID,
            outgoingIDs: outgoingIDs,
            outgoingPicks: outgoingPicks,
            incomingIDs: incomingIDs,
            incomingPicks: incomingPicks
        )
    }

    public func acceptTradeProposal(_ proposal: TradeProposal) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        _ = try season.accept(proposal)
        league.season = season
        try persist(league)
        return season
    }

    public func acceptIncomingTradeOffer(id: Int) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        _ = try season.acceptIncomingTradeOffer(id: id)
        league.season = season
        try persist(league)
        return season
    }

    public func rejectIncomingTradeOffer(id: Int) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        season.rejectIncomingTradeOffer(id: id)
        league.season = season
        try persist(league)
        return season
    }

    public func playSummerGame(fixture: Fixture, playerID: Int, goal: SummerGoal) throws -> Season {
        var league = try loadLeague()
        try league.season.playSummerGame(fixture: fixture, playerID: playerID, goal: goal)
        try persist(league)
        return league.season
    }

    public func startNextSeason() throws -> Season {
        var league = try loadLeague()
        try league.startNextSeason()
        try persist(league)
        return league.season
    }

    public func dismissSeasonSummaryPrompt() throws -> Season {
        var league = try loadLeague()
        var season = league.season
        season.markSeasonSummaryPromptDismissed()
        league.season = season
        try persist(league)
        return season
    }

    public func prepareRenewals() throws -> Season {
        var league = try loadLeague()
        var season = league.season
        season.prepareRenewals()
        league.season = season
        try persist(league)
        return season
    }

    public func submitRenewal(
        _ asset: RenewalAsset,
        years: Int,
        step: Int
    ) throws -> (season: Season, outcome: RenewalOfferOutcome) {
        var league = try loadLeague()
        var season = league.season
        let outcome = season.submitRenewal(asset, years: years, step: step)
        league.season = season
        try persist(league)
        return (season, outcome)
    }

    public func acceptRenewalCounter(
        _ asset: RenewalAsset
    ) throws -> (season: Season, outcome: RenewalOfferOutcome) {
        var league = try loadLeague()
        var season = league.season
        let outcome = season.acceptRenewalCounter(asset)
        league.season = season
        try persist(league)
        return (season, outcome)
    }

    public func prepareFreeAgency() throws -> Season {
        var league = try loadLeague()
        var season = league.season
        guard season.day >= season.leagueCalendar.freeAgencyDay, season.freeAgencyMarket == nil else { return season }
        season.prepareFreeAgency()
        league.season = season
        try persist(league)
        return season
    }

    public func submitFreeAgencyBid(
        _ asset: RenewalAsset,
        years: Int,
        step: Int
    ) throws -> (season: Season, result: FreeAgencyBidSubmission) {
        var league = try loadLeague()
        var season = league.season
        let result = season.submitFreeAgencyBid(asset, years: years, step: step)
        league.season = season
        try persist(league)
        return (season, result)
    }

    public func withdrawFreeAgencyBid(_ asset: RenewalAsset) throws -> (season: Season, withdrawn: Bool) {
        var league = try loadLeague()
        var season = league.season
        let withdrawn = season.withdrawFreeAgencyBid(asset)
        league.season = season
        try persist(league)
        return (season, withdrawn)
    }

    public func prepareFreeAgencyNegotiation(for asset: RenewalAsset) throws -> (season: Season, negotiation: RenewalNegotiation?) {
        var league = try loadLeague()
        var season = league.season
        let negotiation = season.prepareFreeAgencyNegotiation(for: asset)
        league.season = season
        try persist(league)
        return (season, negotiation)
    }

    public func submitFreeAgencyOffer(
        _ asset: RenewalAsset,
        years: Int,
        step: Int
    ) throws -> (season: Season, outcome: RenewalOfferOutcome) {
        var league = try loadLeague()
        var season = league.season
        let outcome = season.submitFreeAgencyOffer(asset, years: years, step: step)
        league.season = season
        try persist(league)
        return (season, outcome)
    }

    public func acceptFreeAgencyCounter(
        _ asset: RenewalAsset
    ) throws -> (season: Season, outcome: RenewalOfferOutcome) {
        var league = try loadLeague()
        var season = league.season
        let outcome = season.acceptFreeAgencyCounter(asset)
        league.season = season
        try persist(league)
        return (season, outcome)
    }

    public func releasePlayer(_ playerID: Int) throws -> (season: Season, penalty: Int) {
        var league = try loadLeague()
        var season = league.season
        let penalty = try season.releasePlayer(playerID)
        league.season = season
        try persist(league)
        return (season, penalty)
    }

    public func markFreeAgencyReportPresented() throws -> Season {
        var league = try loadLeague()
        var season = league.season
        season.markFreeAgencyReportPresented()
        league.season = season
        try persist(league)
        return season
    }

    public func selectDraftProspect(_ playerID: Int) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        guard season.selectDraftProspect(playerID) else { throw GameError.invalidTrade }
        league.season = season
        try persist(league)
        return season
    }

    public func passDraftPick() throws -> Season {
        var league = try loadLeague()
        var season = league.season
        guard season.passDraftPick() else { throw GameError.invalidTrade }
        league.season = season
        try persist(league)
        return season
    }

    public func autoResolveDraftPick(pass: Bool) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        guard season.autoResolveUserDraftPick(pass: pass) else { throw GameError.invalidTrade }
        league.season = season
        try persist(league)
        return season
    }

    public func prepareDraft() throws -> Season {
        var league = try loadLeague()
        var season = league.season
        season.prepareDraft()
        league.season = season
        try persist(league)
        return season
    }

    public func drawLottery() throws -> Season {
        var league = try loadLeague()
        var season = league.season
        if season.drawLottery() {
            league.season = season
            try persist(league)
        }
        return season
    }

    public func signSecondRoundPick(_ playerID: Int) throws -> (season: Season, signed: Bool) {
        var league = try loadLeague()
        var season = league.season
        let signed = season.signSecondRoundPick(playerID)
        if signed {
            league.season = season
            try persist(league)
        }
        return (season, signed)
    }

    public func releaseSecondRoundPick(_ playerID: Int) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        guard season.releaseSecondRoundPick(playerID) else { throw GameError.invalidTrade }
        league.season = season
        try persist(league)
        return season
    }

    public func releaseUndecidedSecondRoundPicks() throws -> Season {
        var league = try loadLeague()
        var season = league.season
        if season.releaseUndecidedSecondRoundPicks() > 0 {
            league.season = season
            try persist(league)
        }
        return season
    }

    public func startNewLeague(options: NewLeagueOptions) throws -> League {
        let league = try Self.newLeague(options: options)
        try persist(league)
        return league
    }

    private static func newLeague(options: NewLeagueOptions) throws -> League {
        let roster = try EraScenarioCatalog.roster(for: options.scenarioID)
        let season = try Season(roster: roster, options: options)
        return League(season: season)
    }

    public func updateLeagueRules(difficulty: LeagueDifficulty, salaryCap: Int? = nil) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        season.setDifficulty(difficulty)
        if let salaryCap, salaryCap != season.salaryCap { season.setSalaryCap(salaryCap) }
        league.season = season
        try persist(league)
        return season
    }

    public func updateTeam(_ draft: TeamEditDraft) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        try season.updateTeam(draft)
        league.season = season
        try persist(league)
        return season
    }

    public func resetTeamToDefault(_ teamID: Int) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        try season.resetTeamToDefault(teamID)
        league.season = season
        try persist(league)
        return season
    }

    public func switchUserTeam(to teamID: Int) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        try season.switchUserTeam(to: teamID)
        league.season = season
        try persist(league)
        return season
    }

    public func setInjuriesEnabled(_ enabled: Bool) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        season.setInjuriesEnabled(enabled)
        league.season = season
        try persist(league)
        return season
    }

    public func setStaminaEnabled(_ enabled: Bool) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        season.setStaminaEnabled(enabled)
        league.season = season
        try persist(league)
        return season
    }

    public static let maxSnapshots = 5

    public func exportSaveData() throws -> Data {
        let league = try loadLeague()
        return try JSONEncoder().encode(Save(version: 5, league: league))
    }

    public func currentSavePreview(createIfMissing: Bool = true) throws -> SavePreview {
        let league = try loadLeague(createIfMissing: createIfMissing)
        let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int)
            ?? (try? JSONEncoder().encode(Save(version: 5, league: league)).count)
            ?? 0
        return SavePreview(version: 5, league: league, byteCount: bytes)
    }

    public func inspectSaveData(_ data: Data) throws -> SavePreview {
        let save = try Self.decodeSave(from: data)
        return SavePreview(version: save.version, league: save.league, byteCount: data.count)
    }

    public func importSaveData(_ data: Data, backupTitle: String? = nil) throws -> League {
        let imported = try Self.decodeSave(from: data).league
        if let backupTitle, !backupTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            _ = try createSnapshot(title: backupTitle)
        }
        try persist(imported)
        return imported
    }

    public func listSnapshots() throws -> [SaveSnapshot] {
        let indexURL = snapshotsDirectory.appendingPathComponent("index.json")
        guard FileManager.default.fileExists(atPath: indexURL.path) else { return [] }
        let data = try Data(contentsOf: indexURL)
        let list = try JSONDecoder().decode([SaveSnapshot].self, from: data)
        return list.sorted { $0.createdAt > $1.createdAt }
    }

    @discardableResult
    public func createSnapshot(title: String) throws -> SaveSnapshot {
        let league = try loadLeague()
        let data = try Self.localData(Save(version: 5, league: league))
        let preview = SavePreview(version: 5, league: league, byteCount: data.count)
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = trimmed.isEmpty ? "\(preview.teamName) · \(preview.wins)胜\(preview.losses)负" : trimmed

        let dir = snapshotsDirectory
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var list = try listSnapshots()
        let id = UUID().uuidString
        let fileName = "\(id).bm2027"
        try data.write(to: dir.appendingPathComponent(fileName), options: .atomic)

        let snap = SaveSnapshot(
            id: id,
            title: finalTitle,
            createdAt: Date(),
            preview: preview,
            fileName: fileName
        )

        list.insert(snap, at: 0)
        do {
            try persistSnapshotIndex(Array(list.prefix(Self.maxSnapshots)))
        } catch {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(fileName))
            throw error
        }
        for old in list.dropFirst(Self.maxSnapshots) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(old.fileName))
        }
        return snap
    }

    public func loadSnapshot(id: String) throws -> League {
        let list = try listSnapshots()
        guard let snap = list.first(where: { $0.id == id }) else {
            throw GameError.unsupportedSave
        }
        let fileURL = snapshotsDirectory.appendingPathComponent(snap.fileName)
        let data = try Data(contentsOf: fileURL)
        let league = try Self.decodeSave(from: Self.unpack(data)).league
        try persist(league)
        return league
    }

    public func deleteSnapshot(id: String) throws {
        var list = try listSnapshots()
        if let idx = list.firstIndex(where: { $0.id == id }) {
            let removed = list.remove(at: idx)
            try persistSnapshotIndex(list)
            try? FileManager.default.removeItem(at: snapshotsDirectory.appendingPathComponent(removed.fileName))
        }
    }

    private var snapshotsDirectory: URL {
        let folder = slot == .first ? "snapshots" : "snapshots-\(slot.rawValue)"
        return originalURL.deletingLastPathComponent().appendingPathComponent(folder, isDirectory: true)
    }

    private var playerLibraryURL: URL {
        url.deletingLastPathComponent().appendingPathComponent("player-library.json")
    }

    // MARK: - Permanent Cross-Save Custom Player Library

    public func loadCustomLibrary() throws -> [LibraryPlayer] {
        do {
            return try JSONDecoder().decode([LibraryPlayer].self, from: Data(contentsOf: playerLibraryURL))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
    }

    @discardableResult
    public func saveCustomLibraryPlayer(_ player: LibraryPlayer) throws -> [LibraryPlayer] {
        var list = try loadCustomLibrary()
        var normalized = player
        normalized.pack = .custom
        if let idx = list.firstIndex(where: { $0.id == normalized.id }) {
            list[idx] = normalized
        } else {
            list.insert(normalized, at: 0)
        }
        try FileManager.default.createDirectory(at: playerLibraryURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(list)
        try data.write(to: playerLibraryURL, options: .atomic)
        return list
    }

    @discardableResult
    public func deleteCustomLibraryPlayer(_ id: UUID) throws -> [LibraryPlayer] {
        var list = try loadCustomLibrary()
        list.removeAll { $0.id == id }
        try FileManager.default.createDirectory(at: playerLibraryURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(list)
        try data.write(to: playerLibraryURL, options: .atomic)
        return list
    }

    // MARK: - God Mode Roster & Draft Class Operations

    public func addLibraryPlayer(_ item: LibraryPlayer, to destination: LibraryDestination) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        _ = try season.addLibraryPlayer(item, to: destination)
        league.season = season
        try persist(league)
        return season
    }

    public func replaceDraftClass(with source: DraftClassSource) throws -> (Season, DraftImportPreview) {
        var league = try loadLeague()
        let result = try league.season.replaceDraftClass(with: source)
        if result.added > 0 { try persist(league) }
        return (league.season, result)
    }

    public func godMovePlayer(_ playerID: Int, toTeamID targetTeamID: Int) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        try season.godMovePlayer(playerID, toTeamID: targetTeamID)
        league.season = season
        try persist(league)
        return season
    }

    public func removeDraftProspect(_ playerID: Int) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        guard season.canEditDraftClass else { throw GameError.draftLocked }
        guard season.removeDraftProspect(playerID) else { throw GameError.playerNotFound }
        league.season = season
        try persist(league)
        return season
    }

    public func regenerateDraftClassKeepingCustom() throws -> (Season, Int) {
        var league = try loadLeague()
        var season = league.season
        guard season.canEditDraftClass else { throw GameError.draftLocked }
        let added = season.regenerateDraftClassKeepingCustom()
        league.season = season
        try persist(league)
        return (season, added)
    }

    private func persistSnapshotIndex(_ list: [SaveSnapshot]) throws {
        let dir = snapshotsDirectory
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(list)
        try data.write(to: dir.appendingPathComponent("index.json"), options: .atomic)
    }

    private static func decodeSave(from data: Data) throws -> Save {
        let header = try JSONDecoder().decode(SaveHeader.self, from: data)
        switch header.version {
        case 5:
            return try JSONDecoder().decode(Save.self, from: data)
        case 4:
            let legacy = try JSONDecoder().decode(LegacySave.self, from: data)
            return Save(version: 4, league: League(season: legacy.season))
        default:
            throw GameError.unsupportedSave
        }
    }

    private static let compressedHeader = Data("BM-LZFSE\n".utf8)

    private static func localData(_ save: Save) throws -> Data {
        let data = try JSONEncoder().encode(save)
        #if canImport(Compression)
        if data.count >= 4 * 1024 * 1024 {
            return compressedHeader + (try (data as NSData).compressed(using: .lzfse) as Data)
        }
        #endif
        return data
    }

    private static func unpack(_ data: Data) throws -> Data {
        #if canImport(Compression)
        if data.starts(with: compressedHeader) {
            return try (data.dropFirst(compressedHeader.count) as NSData).decompressed(using: .lzfse) as Data
        }
        #endif
        return data
    }

    private func persist(_ league: League) throws {
        let nextRevision = UUID()
        let data = try Self.localData(Save(version: 5, league: league, revision: nextRevision))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        revision = nextRevision
        unsavedSteps = 0
        try? FileManager.default.removeItem(at: journalURL)
        current = league
    }
}
