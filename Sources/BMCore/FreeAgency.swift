import Foundation

public struct FreeAgencyBid: Codable, Equatable, Identifiable, Sendable {
    public let asset: RenewalAsset
    public let years: Int
    public let step: Int
    public let salary: Int
    public let probability: Int

    public var id: String { asset.key }

    public init(asset: RenewalAsset, years: Int, step: Int, salary: Int, probability: Int) {
        self.asset = asset
        self.years = years
        self.step = step
        self.salary = salary
        self.probability = probability
    }
}

public struct FreeAgencyOffer: Codable, Equatable, Identifiable, Sendable {
    public let asset: RenewalAsset
    public let teamID: Int
    public let years: Int
    public let step: Int
    public let salary: Int
    public let probability: Int

    public var id: String { "\(asset.key)-\(teamID)" }

    public init(
        asset: RenewalAsset,
        teamID: Int,
        years: Int,
        step: Int,
        salary: Int,
        probability: Int
    ) {
        self.asset = asset
        self.teamID = teamID
        self.years = years
        self.step = step
        self.salary = salary
        self.probability = probability
    }
}

public struct FreeAgencyMarket: Codable, Equatable, Sendable {
    public var offers: [FreeAgencyOffer]

    public init(offers: [FreeAgencyOffer] = []) {
        self.offers = offers
    }
}

public struct FreeAgencySigning: Codable, Equatable, Identifiable, Sendable {
    public let asset: RenewalAsset
    public let teamID: Int
    public let salary: Int
    public let years: Int

    public var id: String { "\(asset.key)-\(teamID)" }

    public init(asset: RenewalAsset, teamID: Int, salary: Int, years: Int) {
        self.asset = asset
        self.teamID = teamID
        self.salary = salary
        self.years = years
    }
}

public struct FreeAgencyBidResult: Codable, Equatable, Identifiable, Sendable {
    public let bid: FreeAgencyBid
    public let won: Bool
    public let signedTeamID: Int?
    public let signedSalary: Int?
    public let signedYears: Int?

    public var id: String { bid.id }

    public init(
        bid: FreeAgencyBid,
        won: Bool,
        signedTeamID: Int?,
        signedSalary: Int?,
        signedYears: Int?
    ) {
        self.bid = bid
        self.won = won
        self.signedTeamID = signedTeamID
        self.signedSalary = signedSalary
        self.signedYears = signedYears
    }
}

public struct FreeAgencyReport: Codable, Equatable, Sendable {
    public let userBidResults: [FreeAgencyBidResult]
    public let signings: [FreeAgencySigning]
    public let passes: Int
    public let fallbackGenerated: Int
    public let releasedPlayers: [Int]
    public let coachChanges: [Int]

    public init(
        userBidResults: [FreeAgencyBidResult],
        signings: [FreeAgencySigning],
        passes: Int,
        fallbackGenerated: Int,
        releasedPlayers: [Int] = [],
        coachChanges: [Int] = []
    ) {
        self.userBidResults = userBidResults
        self.signings = signings
        self.passes = passes
        self.fallbackGenerated = fallbackGenerated
        self.releasedPlayers = releasedPlayers
        self.coachChanges = coachChanges
    }
}

public enum FreeAgencyBidSubmission: Equatable, Sendable {
    case accepted(FreeAgencyBid)
    case capExceeded
    case rosterLimit
    case unavailable
}

public enum FreeAgencyRules {
    public static let bidSteps = Array(stride(from: -20, through: 20, by: 5))

    public static func salary(for asset: RenewalAsset, step: Int, in season: Season) -> Int? {
        switch asset.kind {
        case .player:
            guard let player = season.players.first(where: { $0.id == asset.assetID && !$0.retired }) else { return nil }
            let base = RenewalRules.scaledSalaryBase(for: player, salaryIndex: season.salaryIndex)
            return RenewalRules.salary(base: base, step: step)
        case .coach:
            guard let coach = season.coaches.first(where: { $0.id == asset.assetID && !$0.retired }) else { return nil }
            let base = RenewalRules.scaledSalaryBase(for: coach, salaryIndex: season.salaryIndex)
            return RenewalRules.salary(base: base, step: step)
        }
    }

    public static func probability(for offer: FreeAgencyOffer, in season: Season) -> Int {
        let loyalty: Int?
        switch offer.asset.kind {
        case .player:
            guard let player = season.players.first(where: { $0.id == offer.asset.assetID && !$0.retired }) else { return 0 }
            loyalty = player.loyalty
        case .coach:
            guard let coach = season.coaches.first(where: { $0.id == offer.asset.assetID && !$0.retired }) else { return 0 }
            loyalty = coach.loyalty
        }
        var probability = RenewalRules.probability(
            years: offer.years,
            step: offer.step,
            loyalty: loyalty,
            askYears: offer.years
        )
        if offer.asset.kind == .player,
           let player = season.players.first(where: {
               $0.id == offer.asset.assetID && !$0.retired
           }),
           season.players.contains(where: {
               let overall = PlayerRatings.overall(position: $0.position, skills: $0.skills)
               let freeAgentOverall = PlayerRatings.overall(position: player.position, skills: player.skills)
               return !$0.retired && $0.teamID == offer.teamID
                   && $0.position == player.position
                   && overall >= 80
                   && overall > freeAgentOverall
                   && $0.age < player.age
           }) {
            probability /= 3
        }
        return probability
    }
}

public extension Season {
    var isFreeAgencySigningWindow: Bool {
        (phase == .freeAgency && day > leagueCalendar.freeAgencyDay)
            || (phase == .regularSeason && day <= leagueCalendar.regularSeasonLastDay)
    }

    public func freeAgencyNegotiation(for asset: RenewalAsset) -> RenewalNegotiation? {
        freeAgencyNegotiations.first {
            $0.startYear == leagueCalendar.startYear && $0.asset == asset
        }
    }

    public func freeAgencyBid(for asset: RenewalAsset) -> FreeAgencyBid? {
        freeAgencyBids.first { $0.asset == asset }
    }

    public var freeAgencyMarketOffers: [FreeAgencyOffer] {
        freeAgencyMarket?.offers ?? []
    }

    public func freeAgencyOfferCount(for asset: RenewalAsset) -> Int {
        freeAgencyMarketOffers.filter { $0.asset == asset }.count
    }

    public mutating func prepareFreeAgency() {
        guard day >= leagueCalendar.freeAgencyDay, freeAgencyMarket == nil else { return }
        finishRenewalsIfNeeded()
        var offers = prepareAICoachOffers()
        offers.append(contentsOf: prepareAIPlayerOffers())
        freeAgencyMarket = FreeAgencyMarket(offers: offers)
    }

    public mutating func submitFreeAgencyBid(
        _ asset: RenewalAsset,
        years: Int,
        step: Int
    ) -> FreeAgencyBidSubmission {
        guard day == leagueCalendar.freeAgencyDay, !freeAgencyResolved else { return .unavailable }
        prepareFreeAgency()
        guard !freeAgencyBidAssetIDs.contains(asset),
              Self.isFreeAgencyAssetAvailable(asset, players: players, coaches: coaches) else {
            return .unavailable
        }
        guard let salary = FreeAgencyRules.salary(for: asset, step: step, in: self),
              FreeAgencyRules.bidSteps.contains(step),
              (1...5).contains(years) else {
            return .unavailable
        }
        let rosterCount = roster(userTeamID).count
        if asset.kind == .player && rosterCount >= SalaryRules.rosterMax {
            return .rosterLimit
        }
        let replacingCoach = asset.kind == .coach
            ? coaches.first(where: { $0.teamID == userTeamID && !$0.retired })
            : nil
        let penalty = replacingCoach.map { coachPenalty($0, offseason: true) } ?? 0
        let payroll = renewalCommittedPayroll(teamID: userTeamID)
            - (replacingCoach.map(coachNextSeasonSalary) ?? 0)
            + penalty
        guard canSign(salary: salary, payroll: payroll, cap: renewalCap) else {
            return .capExceeded
        }
        let offer = FreeAgencyOffer(
            asset: asset,
            teamID: userTeamID,
            years: years,
            step: step,
            salary: salary,
            probability: 0
        )
        let bid = FreeAgencyBid(
            asset: asset,
            years: years,
            step: step,
            salary: salary,
            probability: FreeAgencyRules.probability(for: offer, in: self)
        )
        freeAgencyBids.append(bid)
        freeAgencyBidAssetIDs.append(asset)
        return .accepted(bid)
    }

    @discardableResult
    public mutating func withdrawFreeAgencyBid(_ asset: RenewalAsset) -> Bool {
        guard day == leagueCalendar.freeAgencyDay, !freeAgencyResolved,
              let index = freeAgencyBids.firstIndex(where: { $0.asset == asset }) else { return false }
        freeAgencyBids.remove(at: index)
        freeAgencyBidAssetIDs.removeAll { $0 == asset }
        return true
    }

    public mutating func prepareFreeAgencyNegotiation(for asset: RenewalAsset) -> RenewalNegotiation? {
        guard isFreeAgencySigningWindow,
              Self.isFreeAgencyAssetAvailable(asset, players: players, coaches: coaches) else { return nil }
        if let existing = freeAgencyNegotiation(for: asset) { return existing }
        let years: Int
        let loyalty: Int?
        switch asset.kind {
        case .player:
            guard let player = players.first(where: { $0.id == asset.assetID && !$0.retired }) else { return nil }
            years = RenewalRules.yearsContract(for: player, random: &random)
            loyalty = player.loyalty
        case .coach:
            guard let coach = coaches.first(where: { $0.id == asset.assetID && !$0.retired }) else { return nil }
            years = RenewalRules.yearsContract(for: coach, random: &random)
            loyalty = coach.loyalty
        }
        let negotiation = RenewalNegotiation(
            startYear: leagueCalendar.startYear,
            asset: asset,
            askYears: min(5, years),
            askStep: RenewalRules.askingStep(years: min(5, years), loyalty: loyalty, maximumYears: min(5, years))
        )
        freeAgencyNegotiations.append(negotiation)
        return negotiation
    }

    public mutating func releasePlayer(_ playerID: Int) throws -> Int {
        guard phase == .freeAgency || phase == .regularSeason else {
            throw GameError.freeAgencyUnavailable
        }
        guard let index = players.firstIndex(where: { $0.id == playerID && !$0.retired }) else {
            throw GameError.playerNotFound
        }
        guard players[index].teamID == userTeamID else { throw GameError.playerNotOnUserTeam }
        let inSeason = phase == .regularSeason
        if inSeason && roster(userTeamID).count <= SalaryRules.rosterMin {
            throw GameError.rosterMinimum
        }
        let player = players[index]
        let offseason = phase == .freeAgency
        let penalty = player.pendingContract?.salary
            ?? (offseason && player.contractYears < 2 ? 0 : player.salary)
        if offseason {
            nextSeasonSalaryPenalties[userTeamID, default: 0] += penalty
        } else {
            salaryPenalties[userTeamID, default: 0] += penalty
        }
        players[index].teamID = 0
        players[index].salary = 0
        players[index].contractYears = 0
        players[index].pendingContract = nil
        rotations[userTeamID] = rotation(userTeamID).filter { $0.playerID != playerID }
        releasedPlayerIDs.append(playerID)
        if let report = freeAgencyReport {
            freeAgencyReport = FreeAgencyReport(
                userBidResults: report.userBidResults,
                signings: report.signings,
                passes: report.passes,
                fallbackGenerated: report.fallbackGenerated,
                releasedPlayers: report.releasedPlayers + [playerID],
                coachChanges: report.coachChanges
            )
        }
        return penalty
    }

    @discardableResult
    public mutating func submitFreeAgencyOffer(
        _ asset: RenewalAsset,
        years: Int,
        step: Int
    ) -> RenewalOfferOutcome {
        guard isFreeAgencySigningWindow,
              let negotiation = prepareFreeAgencyNegotiation(for: asset),
              let index = freeAgencyNegotiations.firstIndex(where: { $0.id == negotiation.id }),
              Self.isFreeAgencyAssetAvailable(asset, players: players, coaches: coaches) else {
            return RenewalOfferOutcome(result: .unavailable, negotiation: freeAgencyNegotiation(for: asset))
        }
        let offeredYears = min(5, max(1, years))
        let offeredStep = min(20, max(-20, step))
        guard FreeAgencyRules.bidSteps.contains(offeredStep),
              let salary = FreeAgencyRules.salary(for: asset, step: offeredStep, in: self),
              freeAgencyNegotiations[index].status == .notStarted
                || freeAgencyNegotiations[index].status == .negotiating else {
            return RenewalOfferOutcome(result: .unavailable, negotiation: freeAgencyNegotiations[index])
        }
        if asset.kind == .player && roster(userTeamID).count >= SalaryRules.rosterMax {
            return RenewalOfferOutcome(result: .unavailable, negotiation: freeAgencyNegotiations[index])
        }
        guard freeAgencyPayrollAllows(asset: asset, salary: salary) else {
            return RenewalOfferOutcome(result: .capExceeded, negotiation: freeAgencyNegotiations[index])
        }
        var current = freeAgencyNegotiations[index]
        let counterSalary = current.counterStep.flatMap {
            FreeAgencyRules.salary(for: asset, step: $0, in: self)
        }
        let loyalty = freeAgencyLoyalty(for: asset)
        let probability = RenewalRules.probability(
            years: offeredYears,
            step: offeredStep,
            loyalty: loyalty,
            askYears: current.askYears
        )
        let accepted = (counterSalary.map { salary >= $0 } == true && current.counterYears == offeredYears)
            || Self.randomInt(0...100, random: &random) < probability
        let result = RenewalRules.respond(
            negotiation: &current,
            offeredYears: offeredYears,
            offeredStep: offeredStep,
            salary: salary,
            accepted: accepted,
            counterSalary: { FreeAgencyRules.salary(for: asset, step: $0, in: self) }
        )
        if result == .accepted {
            applyFreeAgencyContract(asset: asset, contract: PendingContract(salary: salary, years: offeredYears))
            appendFreeAgencySigning(asset: asset, teamID: userTeamID, salary: salary, years: offeredYears)
        }
        freeAgencyNegotiations[index] = current
        return RenewalOfferOutcome(result: result, negotiation: current)
    }

    @discardableResult
    public mutating func acceptFreeAgencyCounter(_ asset: RenewalAsset) -> RenewalOfferOutcome {
        guard isFreeAgencySigningWindow,
              let index = freeAgencyNegotiations.firstIndex(where: {
                  $0.startYear == leagueCalendar.startYear && $0.asset == asset
              }) else {
            return RenewalOfferOutcome(result: .unavailable, negotiation: freeAgencyNegotiation(for: asset))
        }
        var negotiation = freeAgencyNegotiations[index]
        guard negotiation.status == .negotiating,
              let step = negotiation.counterStep,
              let years = negotiation.counterYears,
              let salary = FreeAgencyRules.salary(for: asset, step: step, in: self),
              Self.isFreeAgencyAssetAvailable(asset, players: players, coaches: coaches) else {
            return RenewalOfferOutcome(result: .unavailable, negotiation: negotiation)
        }
        guard freeAgencyPayrollAllows(asset: asset, salary: salary) else {
            return RenewalOfferOutcome(result: .capExceeded, negotiation: negotiation)
        }
        negotiation.status = .signed
        negotiation.history.append(RenewalMessage(
            id: negotiation.attempts * 2 + 2,
            speaker: .manager,
            text: "接受还价：\(years) 年，年薪 \(salary.formatted())。"
        ))
        applyFreeAgencyContract(asset: asset, contract: PendingContract(salary: salary, years: years))
        appendFreeAgencySigning(asset: asset, teamID: userTeamID, salary: salary, years: years)
        freeAgencyNegotiations[index] = negotiation
        return RenewalOfferOutcome(result: .accepted, negotiation: negotiation)
    }

    @discardableResult
    public mutating func resolveFreeAgency() -> FreeAgencyReport {
        if freeAgencyResolved, let freeAgencyReport { return freeAgencyReport }
        prepareFreeAgency()
        finishRenewalsIfNeeded()
        freeAgencyResolved = true
        var signings: [FreeAgencySigning] = []
        var coachChanges: [Int] = []
        var fallbackCount = 0
        var passes = 1
        let firstPass = freeAgencyMarketOffers + freeAgencyBids.map {
            FreeAgencyOffer(
                asset: $0.asset,
                teamID: userTeamID,
                years: $0.years,
                step: $0.step,
                salary: $0.salary,
                probability: $0.probability
            )
        }
        resolveOffers(
            firstPass.filter { $0.asset.kind == .coach },
            signings: &signings,
            coachChanges: &coachChanges
        )
        resolveOffers(
            firstPass.filter { $0.asset.kind == .player },
            signings: &signings,
            coachChanges: &coachChanges
        )

        while passes < 40 && aiTeamsNeedingPlayersExist {
            passes += 1
            let offers = prepareAIPlayerOffers()
            let oldCount = signings.count
            resolveOffers(offers, signings: &signings, coachChanges: &coachChanges)
            if signings.count == oldCount {
                fallbackCount += signFallbackPlayers(for: aiTeamsNeedingPlayers, signings: &signings)
            }
            if signings.count == oldCount && aiTeamsNeedingPlayersExist {
                break
            }
        }
        let bidResults = freeAgencyBids.map { bid -> FreeAgencyBidResult in
            let signing = signings.first { $0.asset == bid.asset }
            return FreeAgencyBidResult(
                bid: bid,
                won: signing?.teamID == userTeamID,
                signedTeamID: signing?.teamID,
                signedSalary: signing?.salary,
                signedYears: signing?.years
            )
        }
        let report = FreeAgencyReport(
            userBidResults: bidResults,
            signings: signings,
            passes: passes,
            fallbackGenerated: fallbackCount,
            releasedPlayers: releasedPlayerIDs,
            coachChanges: coachChanges
        )
        freeAgencyReport = report
        return report
    }

    public mutating func markFreeAgencyReportPresented() {
        freeAgencyReportPresented = true
    }

    private static func isFreeAgencyAssetAvailable(
        _ asset: RenewalAsset,
        players: [Player],
        coaches: [Coach]
    ) -> Bool {
        switch asset.kind {
        case .player: return players.first(where: { $0.id == asset.assetID && !$0.retired })?.teamID == 0
        case .coach: return coaches.first(where: { $0.id == asset.assetID && !$0.retired })?.teamID == 0
        }
    }

    private var isNextSeasonContract: Bool { phase != .regularSeason }

    private var aiTeamsNeedingPlayers: [Int] {
        teams.filter { $0.id != userTeamID && roster($0.id).count < 16 }.map(\.id).sorted()
    }

    private var aiTeamsNeedingPlayersExist: Bool { !aiTeamsNeedingPlayers.isEmpty }

    private func canSign(salary: Int, payroll: Int, cap: Int) -> Bool {
        salary <= SalaryRules.scaled(SalaryRules.minContractExceptionLimit, index: salaryIndex)
            || payroll + salary <= cap
    }

    private func coachNextSeasonSalary(_ coach: Coach) -> Int {
        coach.pendingContract?.salary ?? coach.salary
    }

    private func coachPenalty(_ coach: Coach, offseason: Bool) -> Int {
        if offseason {
            if let pending = coach.pendingContract { return pending.salary * pending.years }
            return coach.salary * max(0, coach.contractYears - 1)
        }
        return coach.salary * coach.contractYears
    }

    private func freeAgencyLoyalty(for asset: RenewalAsset) -> Int? {
        switch asset.kind {
        case .player: return players.first(where: { $0.id == asset.assetID && !$0.retired })?.loyalty
        case .coach: return coaches.first(where: { $0.id == asset.assetID && !$0.retired })?.loyalty
        }
    }

    private func freeAgencyPayrollAllows(asset: RenewalAsset, salary: Int) -> Bool {
        let teamID = userTeamID
        if asset.kind == .player && roster(teamID).count >= SalaryRules.rosterMax { return false }
        let replacingCoach = asset.kind == .coach
            ? coaches.first(where: { $0.teamID == teamID && !$0.retired })
            : nil
        if isNextSeasonContract {
            let penalty = replacingCoach.map { coachPenalty($0, offseason: true) } ?? 0
            let payroll = renewalCommittedPayroll(teamID: teamID)
                - (replacingCoach.map(coachNextSeasonSalary) ?? 0)
                + penalty
            return canSign(salary: salary, payroll: payroll, cap: renewalCap)
        }
        let penalty = replacingCoach.map { coachPenalty($0, offseason: false) } ?? 0
        let payroll = self.payroll(teamID) - (replacingCoach?.salary ?? 0) + penalty
        return canSign(salary: salary, payroll: payroll, cap: salaryCap)
    }

    private mutating func applyFreeAgencyContract(asset: RenewalAsset, contract: PendingContract) {
        if asset.kind == .player,
           let index = players.firstIndex(where: { $0.id == asset.assetID && !$0.retired }) {
            players[index].teamID = userTeamID
            if isNextSeasonContract {
                players[index].salary = 0
                players[index].contractYears = 0
                players[index].pendingContract = contract
            } else {
                players[index].salary = contract.salary
                players[index].contractYears = contract.years
                players[index].pendingContract = nil
            }
        } else if asset.kind == .coach {
            if let oldCoachID = signCoach(assetID: asset.assetID, teamID: userTeamID, contract: contract),
               let report = freeAgencyReport {
                freeAgencyReport = FreeAgencyReport(
                    userBidResults: report.userBidResults,
                    signings: report.signings,
                    passes: report.passes,
                    fallbackGenerated: report.fallbackGenerated,
                    releasedPlayers: report.releasedPlayers,
                    coachChanges: report.coachChanges + [oldCoachID]
                )
            }
        }
    }

    private mutating func signCoach(
        assetID: Int,
        teamID: Int,
        contract: PendingContract
    ) -> Int? {
        guard let newIndex = coaches.firstIndex(where: { $0.id == assetID && !$0.retired }) else { return nil }
        var replacedCoachID: Int?
        if let oldIndex = coaches.firstIndex(where: { $0.teamID == teamID && !$0.retired && $0.id != assetID }) {
            let old = coaches[oldIndex]
            let penalty = coachPenalty(old, offseason: isNextSeasonContract)
            if isNextSeasonContract {
                nextSeasonSalaryPenalties[teamID, default: 0] += penalty
            } else {
                salaryPenalties[teamID, default: 0] += penalty
            }
            coaches[oldIndex].teamID = 0
            coaches[oldIndex].salary = 0
            coaches[oldIndex].contractYears = 0
            coaches[oldIndex].pendingContract = nil
            replacedCoachID = old.id
        }
        coaches[newIndex].teamID = teamID
        if isNextSeasonContract {
            coaches[newIndex].salary = 0
            coaches[newIndex].contractYears = 0
            coaches[newIndex].pendingContract = contract
        } else {
            coaches[newIndex].salary = contract.salary
            coaches[newIndex].contractYears = contract.years
            coaches[newIndex].pendingContract = nil
        }
        return replacedCoachID
    }

    private mutating func appendFreeAgencySigning(
        asset: RenewalAsset,
        teamID: Int,
        salary: Int,
        years: Int
    ) {
        guard let report = freeAgencyReport else { return }
        freeAgencyReport = FreeAgencyReport(
            userBidResults: report.userBidResults,
            signings: report.signings + [FreeAgencySigning(
                asset: asset, teamID: teamID, salary: salary, years: years
            )],
            passes: report.passes,
            fallbackGenerated: report.fallbackGenerated,
            releasedPlayers: report.releasedPlayers,
            coachChanges: report.coachChanges
        )
    }

    private mutating func resolveOffers(
        _ offers: [FreeAgencyOffer],
        signings: inout [FreeAgencySigning],
        coachChanges: inout [Int]
    ) {
        let groups = Dictionary(grouping: offers, by: \.asset)
        let sortedAssets = groups.keys.sorted { lhs, rhs in
            let left = groups[lhs, default: []].map(\.probability).max() ?? 0
            let right = groups[rhs, default: []].map(\.probability).max() ?? 0
            if left != right { return left > right }
            return lhs.key < rhs.key
        }
        for asset in sortedAssets {
            guard Self.isFreeAgencyAssetAvailable(asset, players: players, coaches: coaches) else { continue }
            let rankedOffers = groups[asset, default: []].sorted(by: preferredOffer)
            for offer in rankedOffers {
                guard offer.teamID != 0,
                      offer.asset.kind != .player || roster(offer.teamID).count < SalaryRules.rosterMax,
                      freeAgencyPayrollAllows(offer: offer) else { continue }
                let contract = PendingContract(salary: offer.salary, years: offer.years)
                if offer.asset.kind == .player {
                    applyMarketPlayerContract(offer, contract: contract)
                } else {
                    if let oldCoachID = signCoach(
                        assetID: offer.asset.assetID,
                        teamID: offer.teamID,
                        contract: contract
                    ) {
                        coachChanges.append(oldCoachID)
                    }
                }
                signings.append(FreeAgencySigning(
                    asset: offer.asset,
                    teamID: offer.teamID,
                    salary: offer.salary,
                    years: offer.years
                ))
                break
            }
        }
    }

    private func preferredOffer(_ lhs: FreeAgencyOffer, _ rhs: FreeAgencyOffer) -> Bool {
        if lhs.probability != rhs.probability { return lhs.probability > rhs.probability }
        if lhs.asset.kind == .player,
           let player = players.first(where: {
               $0.id == lhs.asset.assetID && !$0.retired
           }),
           teams.contains(where: { $0.id == player.draft }) {
            if lhs.teamID == player.draft { return true }
            if rhs.teamID == player.draft { return false }
        }
        let left = records[lhs.teamID] ?? TeamRecord(teamID: lhs.teamID)
        let right = records[rhs.teamID] ?? TeamRecord(teamID: rhs.teamID)
        if left.winRate != right.winRate { return left.winRate > right.winRate }
        if left.wins != right.wins { return left.wins > right.wins }
        return lhs.teamID < rhs.teamID
    }

    private func freeAgencyPayrollAllows(offer: FreeAgencyOffer) -> Bool {
        let teamID = offer.teamID
        let replacingCoach = offer.asset.kind == .coach
            ? coaches.first(where: { $0.teamID == teamID && !$0.retired })
            : nil
        if isNextSeasonContract {
            let penalty = replacingCoach.map { coachPenalty($0, offseason: true) } ?? 0
            let payroll = renewalCommittedPayroll(teamID: teamID)
                - (replacingCoach.map(coachNextSeasonSalary) ?? 0)
                + penalty
            return canSign(salary: offer.salary, payroll: payroll, cap: renewalCap)
        }
        let penalty = replacingCoach.map { coachPenalty($0, offseason: false) } ?? 0
        let payroll = self.payroll(teamID) - (replacingCoach?.salary ?? 0) + penalty
        return canSign(salary: offer.salary, payroll: payroll, cap: salaryCap)
    }

    private mutating func applyMarketPlayerContract(_ offer: FreeAgencyOffer, contract: PendingContract) {
        guard let index = players.firstIndex(where: {
            $0.id == offer.asset.assetID && !$0.retired && $0.teamID == 0
        }) else { return }
        players[index].teamID = offer.teamID
        if isNextSeasonContract {
            players[index].salary = 0
            players[index].contractYears = 0
            players[index].pendingContract = contract
        } else {
            players[index].salary = contract.salary
            players[index].contractYears = contract.years
            players[index].pendingContract = nil
        }
    }

    private mutating func prepareAICoachOffers() -> [FreeAgencyOffer] {
        let freeCoaches = coaches.filter { $0.teamID == 0 && !$0.retired }.sorted {
            let left = $0.techDev * 2 + $0.techLevel
            let right = $1.techDev * 2 + $1.techLevel
            if left != right { return left > right }
            return $0.id < $1.id
        }
        var available = Set(freeCoaches.map(\.id))
        var offers: [FreeAgencyOffer] = []
        for teamID in teams.map(\.id).filter({ $0 != userTeamID }).sorted(by: preferredTeam) {
            guard !coaches.contains(where: { $0.teamID == teamID && !$0.retired }),
                  let coach = freeCoaches.first(where: { available.contains($0.id) }) else { continue }
            let reserve = SalaryRules.scaled(1_500_000, index: salaryIndex)
            let room = renewalCap - renewalCommittedPayroll(teamID: teamID)
            let salaryAvailable = max(reserve, room)
            let index = RenewalRules.gaussianIndex(1...7, random: &random)
            var offerIndex = index
            let salaryOffers = stride(from: -20, through: 20, by: 5).map {
                RenewalRules.salary(
                    base: RenewalRules.scaledSalaryBase(for: coach, salaryIndex: salaryIndex),
                    step: $0
                )
            }
            while offerIndex < salaryOffers.count - 1,
                  salaryOffers[offerIndex] > salaryAvailable,
                  salaryOffers[offerIndex + 1] <= salaryAvailable {
                offerIndex += 1
            }
            let salary = salaryOffers[offerIndex]
            guard salary <= salaryAvailable else { continue }
            let years = RenewalRules.yearsContract(for: coach, random: &random)
            let step = -20 + offerIndex * 5
            let offer = FreeAgencyOffer(
                asset: RenewalAsset(kind: .coach, assetID: coach.id),
                teamID: teamID,
                years: years,
                step: step,
                salary: salary,
                probability: RenewalRules.probability(
                    years: years, step: step, loyalty: coach.loyalty, askYears: years
                )
            )
            offers.append(offer)
            available.remove(coach.id)
        }
        return offers
    }

    private mutating func prepareAIPlayerOffers() -> [FreeAgencyOffer] {
        let freeAgents = self.freeAgents.sorted {
            let left = PlayerRatings.overall(position: $0.position, skills: $0.skills)
            let right = PlayerRatings.overall(position: $1.position, skills: $1.skills)
            if left != right { return left > right }
            return $0.id < $1.id
        }
        var result: [FreeAgencyOffer] = []
        let floor = SalaryRules.scaled(2_000_000, index: salaryIndex)
        let salarySteps = Array(stride(from: -20, through: 20, by: 5))
        for teamID in teams.map(\.id).filter({ $0 != userTeamID }).sorted() {
            let squad = roster(teamID)
            guard squad.count < 16, squad.count < SalaryRules.rosterMax else { continue }
            let payroll = renewalCommittedPayroll(teamID: teamID)
            let available = max(floor, renewalCap - payroll)
            let weakPosition = weakestPosition(in: squad)
            for player in freeAgents {
                let overall = PlayerRatings.overall(position: player.position, skills: player.skills)
                var score = 0
                var offerIndex = RenewalRules.gaussianIndex(0...(salarySteps.count - 1), random: &random)
                if weakPosition == player.position || weakPosition == player.secondaryPosition {
                    score += 4
                    offerIndex = adjustOfferIndex(offerIndex, by: 1, offers: salarySteps, player: player, available: available, floor: floor)
                }
                if overall > 85 {
                    score += 4
                    offerIndex = adjustOfferIndex(offerIndex, by: 1, offers: salarySteps, player: player, available: available, floor: floor)
                    offerIndex = adjustOfferIndex(offerIndex, by: 1, offers: salarySteps, player: player, available: available, floor: floor)
                } else if overall >= 80 {
                    score += 2
                    offerIndex = adjustOfferIndex(offerIndex, by: 1, offers: salarySteps, player: player, available: available, floor: floor)
                } else if overall <= 70 {
                    score -= 1
                    offerIndex = adjustOfferIndex(offerIndex, by: -1, offers: salarySteps, player: player, available: available, floor: floor)
                }
                guard Self.randomInt(0...10, random: &random) < score else { continue }
                let base = RenewalRules.scaledSalaryBase(for: player, salaryIndex: salaryIndex)
                let salary = RenewalRules.salary(base: base, step: salarySteps[offerIndex])
                guard salary <= floor || salary <= available else { continue }
                var years = RenewalRules.yearsContract(for: player, random: &random)
                if squad.count >= SalaryRules.rosterMin && overall < 75 { years = 1 }
                let offer = FreeAgencyOffer(
                    asset: RenewalAsset(kind: .player, assetID: player.id),
                    teamID: teamID,
                    years: years,
                    step: salarySteps[offerIndex],
                    salary: salary,
                    probability: 0
                )
                result.append(FreeAgencyOffer(
                    asset: offer.asset,
                    teamID: teamID,
                    years: years,
                    step: offer.step,
                    salary: salary,
                    probability: FreeAgencyRules.probability(for: offer, in: self)
                ))
                break
            }
        }
        return result
    }

    private func weakestPosition(in squad: [Player]) -> Position? {
        Position.allCases.min { lhs, rhs in
            let left = squad.filter { $0.position == lhs || $0.secondaryPosition == lhs }.count
            let right = squad.filter { $0.position == rhs || $0.secondaryPosition == rhs }.count
            if left != right { return left < right }
            return lhs.rawValue < rhs.rawValue
        }
    }

    private mutating func adjustOfferIndex(
        _ startingIndex: Int,
        by delta: Int,
        offers: [Int],
        player: Player,
        available: Int,
        floor: Int
    ) -> Int {
        let candidate = startingIndex + delta
        guard offers.indices.contains(candidate) else { return startingIndex }
        let base = RenewalRules.scaledSalaryBase(for: player, salaryIndex: salaryIndex)
        let salary = RenewalRules.salary(base: base, step: offers[candidate])
        return salary <= floor || salary <= available ? candidate : startingIndex
    }

    private func preferredTeam(_ lhs: Int, _ rhs: Int) -> Bool {
        let left = records[lhs] ?? TeamRecord(teamID: lhs)
        let right = records[rhs] ?? TeamRecord(teamID: rhs)
        if left.winRate != right.winRate { return left.winRate > right.winRate }
        if left.wins != right.wins { return left.wins > right.wins }
        return lhs < rhs
    }

    private mutating func signFallbackPlayers(
        for teamIDs: [Int],
        signings: inout [FreeAgencySigning]
    ) -> Int {
        var generatedCount = 0
        for teamID in teamIDs where roster(teamID).count < 16 && roster(teamID).count < SalaryRules.rosterMax {
            let nextID = (players.map(\.id).max() ?? 0) + 1
            let generated = DraftRules.generateProspects(
                startingID: nextID,
                startYear: leagueCalendar.startYear + 1,
                seed: random.next()
            )
            guard var player = generated.first else { continue }
            player.teamID = 0
            let salary = RenewalRules.salary(
                base: RenewalRules.scaledSalaryBase(for: player, salaryIndex: salaryIndex),
                step: 0
            )
            let payroll = renewalCommittedPayroll(teamID: teamID)
            let cap = renewalCap
            let affordableSalary = canSign(salary: salary, payroll: payroll, cap: cap)
                ? salary : SalaryRules.scaled(SalaryRules.minSalary, index: salaryIndex)
            guard canSign(salary: affordableSalary, payroll: payroll, cap: cap) else { continue }
            players.append(player)
            var years = RenewalRules.yearsContract(for: player, random: &random)
            if roster(teamID).count >= SalaryRules.rosterMin { years = 1 }
            applyMarketPlayerContract(
                FreeAgencyOffer(
                    asset: RenewalAsset(kind: .player, assetID: player.id),
                    teamID: teamID,
                    years: years,
                    step: 0,
                    salary: affordableSalary,
                    probability: 100
                ),
                contract: PendingContract(salary: affordableSalary, years: years)
            )
            signings.append(FreeAgencySigning(
                asset: RenewalAsset(kind: .player, assetID: player.id),
                teamID: teamID,
                salary: affordableSalary,
                years: years
            ))
            generatedCount += 1
        }
        return generatedCount
    }
}
