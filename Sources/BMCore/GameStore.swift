import Foundation

public actor GameStore {
    private struct Save: Codable {
        let version: Int
        let league: League
    }

    private struct LegacySave: Decodable {
        let version: Int
        let season: Season
    }

    private struct SaveHeader: Decodable {
        let version: Int
    }

    private let url: URL
    private var current: League?

    public init(url: URL) { self.url = url }

    public func load() throws -> Season {
        try loadLeague().season
    }

    public func loadLeague() throws -> League {
        if let current { return current }
        do {
            let data = try Data(contentsOf: url)
            let header = try JSONDecoder().decode(SaveHeader.self, from: data)
            let league: League
            switch header.version {
            case 5:
                league = try JSONDecoder().decode(Save.self, from: data).league
            case 4:
                let legacy = try JSONDecoder().decode(LegacySave.self, from: data)
                league = League(season: legacy.season)
                try persist(league)
            default:
                throw GameError.unsupportedSave
            }
            current = league
            return league
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            let league = League(season: try Season(roster: .bundled()))
            try persist(league)
            return league
        }
    }

    public func simulateNextDay() throws -> DayReport {
        var league = try loadLeague()
        var season = league.season
        let report = try season.simulateNextDay()
        league.season = season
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
        let evaluation = try season.evaluate(offer)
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
        let season = try Season(roster: .bundled(), options: options)
        let league = League(season: season)
        try persist(league)
        return league
    }

    public func updateLeagueRules(difficulty: LeagueDifficulty, salaryCap: Int) throws -> Season {
        var league = try loadLeague()
        var season = league.season
        season.setDifficulty(difficulty)
        season.setSalaryCap(salaryCap)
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

    private func persist(_ league: League) throws {
        let data = try JSONEncoder().encode(Save(version: 5, league: league))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        current = league
    }
}
