import Foundation

public struct FreeAgencyNewsEntry: Codable, Equatable, Sendable {
    public let day: Int
    public let text: String

    public init(day: Int, text: String) {
        self.day = day
        self.text = text
    }
}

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

public struct FreeAgentListing: Identifiable, Sendable {
    public let player: Player
    public let asking: Int
    public let eligibility: FreeAgencyEligibility
    public var id: Int { player.id }
}

public enum FreeAgencyEligibility: Equatable, Sendable {
    case signable(FreeAgencySigningDecision)
    case needsDiscount
    case capBlocked
    case rosterFull
    case closed

    public var canSign: Bool {
        switch self {
        case .signable, .needsDiscount: return true
        case .capBlocked, .rosterFull, .closed: return false
        }
    }
}

public enum FreeAgencySigningDecision: Equatable, Sendable {
    case capSpace
    case minimumException
    case midLevelException
    case rejected
}

public enum FreeAgencyRules {
    public static let negotiationSteps = -20...20
    public static let bidSteps = Array(stride(from: -20, through: 20, by: 5))

    public static func askingMultiplier(in season: Season) -> Double {
        let firstDay = season.leagueCalendar.freeAgencyDay
        let lastDay = season.leagueCalendar.freeAgencyLastDay
        if season.day < firstDay { return 0.5 }
        if season.day == firstDay { return 1.0 }
        if season.day >= lastDay { return 0.5 }
        let day = season.day - firstDay
        return 1.0 - 0.5 * Double(day) / 6.0
    }

    public static func marketSalaryBase(for player: Player, in season: Season) -> Int {
        let base = RenewalRules.scaledSalaryBase(for: player, salaryIndex: season.salaryIndex)
        let asking = Int((Double(base) * askingMultiplier(in: season)).rounded())
        let minimum = SalaryRules.scaled(SalaryRules.minSalary, index: season.salaryIndex)
        return max(minimum, season.difficulty.contractAsk(asking))
    }

    public static func maximumYears(for player: Player, salary: Int, in season: Season) -> Int {
        guard player.rating >= 80 else { return 5 }
        let base = RenewalRules.scaledSalaryBase(for: player, salaryIndex: season.salaryIndex)
        let ratio = Double(salary) / Double(max(1, base))
        if ratio >= 0.90 { return 5 }
        if ratio >= 0.75 { return 3 }
        if ratio >= 0.60 { return 2 }
        return 1
    }

    public static func salary(for asset: RenewalAsset, step: Int, in season: Season) -> Int? {
        switch asset.kind {
        case .player:
            guard let player = season.players.first(where: { $0.id == asset.assetID && !$0.retired }) else { return nil }
            let base = marketSalaryBase(for: player, in: season)
            let minimum = SalaryRules.scaled(SalaryRules.minSalary, index: season.salaryIndex)
            return max(minimum, RenewalRules.salary(base: base, step: step))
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
            guard offer.years <= maximumYears(for: player, salary: offer.salary, in: season) else { return 0 }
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
           }) {
            let freeAgentOverall = PlayerRatings.overall(position: player.position, skills: player.skills)
            if season.players.contains(where: {
                guard !$0.retired, $0.teamID == offer.teamID,
                      $0.position == player.position, $0.age < player.age else { return false }
                let overall = PlayerRatings.overall(position: $0.position, skills: $0.skills)
                return overall >= 80 && overall > freeAgentOverall
            }) {
                probability /= 3
            }
        }
        return probability
    }
}

public extension Season {
    var isFreeAgencySigningWindow: Bool {
        (phase == .freeAgency
            && day > leagueCalendar.freeAgencyDay
            && day <= leagueCalendar.freeAgencyLastDay)
            || (phase == .regularSeason && day <= leagueCalendar.regularSeasonLastDay)
    }

    func freeAgencyNegotiation(for asset: RenewalAsset) -> RenewalNegotiation? {
        freeAgencyNegotiations.first {
            $0.startYear == leagueCalendar.startYear && $0.asset == asset
        }
    }

    func freeAgencyBid(for asset: RenewalAsset) -> FreeAgencyBid? {
        freeAgencyBids.first { $0.asset == asset }
    }

    var freeAgencyMarketOffers: [FreeAgencyOffer] {
        freeAgencyMarket?.offers ?? []
    }

    func freeAgencyOfferCount(for asset: RenewalAsset) -> Int {
        freeAgencyMarketOffers.filter { $0.asset == asset }.count
    }

    mutating func prepareFreeAgency() {
        guard day >= leagueCalendar.freeAgencyDay, freeAgencyMarket == nil else { return }
        finishRenewalsIfNeeded()
        var offers = prepareAICoachOffers()
        offers.append(contentsOf: prepareAIPlayerOffers())
        freeAgencyMarket = FreeAgencyMarket(offers: offers)
    }

    mutating func submitFreeAgencyBid(
        _ asset: RenewalAsset,
        years: Int,
        step: Int
    ) -> FreeAgencyBidSubmission {
        guard day == leagueCalendar.freeAgencyDay, !freeAgencyResolved else { return .unavailable }
        prepareFreeAgency()
        guard !freeAgencyBidAssetIDs.contains(asset),
              isFreeAgencyAssetAvailable(asset) else {
            return .unavailable
        }
        guard let salary = FreeAgencyRules.salary(for: asset, step: step, in: self),
              FreeAgencyRules.bidSteps.contains(step),
              (1...5).contains(years) else {
            return .unavailable
        }
        if asset.kind == .player,
           let player = players.first(where: { $0.id == asset.assetID && !$0.retired }),
           years > FreeAgencyRules.maximumYears(for: player, salary: salary, in: self) {
            return .unavailable
        }
        if asset.kind == .player && roster(userTeamID).count >= SalaryRules.rosterMax {
            return .rosterLimit
        }
        guard freeAgencySigningDecision(for: asset, salary: salary, years: years) != .rejected else {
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
    mutating func withdrawFreeAgencyBid(_ asset: RenewalAsset) -> Bool {
        guard day == leagueCalendar.freeAgencyDay, !freeAgencyResolved,
              let index = freeAgencyBids.firstIndex(where: { $0.asset == asset }) else { return false }
        freeAgencyBids.remove(at: index)
        freeAgencyBidAssetIDs.removeAll { $0 == asset }
        return true
    }

    mutating func prepareFreeAgencyNegotiation(for asset: RenewalAsset) -> RenewalNegotiation? {
        guard isFreeAgencySigningWindow,
              isFreeAgencyAssetAvailable(asset) else { return nil }
        if let existing = freeAgencyNegotiation(for: asset) { return existing }
        let years: Int
        let maximumYears: Int
        let loyalty: Int?
        switch asset.kind {
        case .player:
            guard let player = players.first(where: { $0.id == asset.assetID && !$0.retired }) else { return nil }
            years = RenewalRules.yearsContract(for: player, random: &random)
            let salary = FreeAgencyRules.salary(for: asset, step: 0, in: self) ?? 0
            maximumYears = FreeAgencyRules.maximumYears(for: player, salary: salary, in: self)
            loyalty = player.loyalty
        case .coach:
            guard let coach = coaches.first(where: { $0.id == asset.assetID && !$0.retired }) else { return nil }
            years = RenewalRules.yearsContract(for: coach, random: &random)
            maximumYears = 5
            loyalty = coach.loyalty
        }
        let askYears = min(5, years, maximumYears)
        let negotiation = RenewalNegotiation(
            startYear: leagueCalendar.startYear,
            asset: asset,
            askYears: askYears,
            askStep: RenewalRules.askingStep(years: askYears, loyalty: loyalty, maximumYears: askYears)
        )
        freeAgencyNegotiations.append(negotiation)
        return negotiation
    }

    mutating func releasePlayer(_ playerID: Int) throws -> Int {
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
        guard let penalty = releasePlayerFromTeam(
            playerID,
            teamID: userTeamID,
            offseason: phase == .freeAgency,
            recordsReleaseNews: true
        ) else {
            throw GameError.playerNotOnUserTeam
        }
        return penalty
    }

    @discardableResult
    mutating func submitFreeAgencyOffer(
        _ asset: RenewalAsset,
        years: Int,
        step: Int
    ) -> RenewalOfferOutcome {
        guard isFreeAgencySigningWindow,
              let negotiation = prepareFreeAgencyNegotiation(for: asset),
              let index = freeAgencyNegotiations.firstIndex(where: { $0.id == negotiation.id }),
              isFreeAgencyAssetAvailable(asset) else {
            return RenewalOfferOutcome(result: .unavailable, negotiation: freeAgencyNegotiation(for: asset))
        }
        let offeredYears = min(5, max(1, years))
        guard FreeAgencyRules.negotiationSteps.contains(step),
              let salary = FreeAgencyRules.salary(for: asset, step: step, in: self),
              freeAgencyNegotiations[index].status == .notStarted
                || freeAgencyNegotiations[index].status == .negotiating else {
            return RenewalOfferOutcome(result: .unavailable, negotiation: freeAgencyNegotiations[index])
        }
        if asset.kind == .player,
           let player = players.first(where: { $0.id == asset.assetID && !$0.retired }),
           offeredYears > FreeAgencyRules.maximumYears(for: player, salary: salary, in: self) {
            return RenewalOfferOutcome(result: .unavailable, negotiation: freeAgencyNegotiations[index])
        }
        if asset.kind == .player && roster(userTeamID).count >= SalaryRules.rosterMax {
            return RenewalOfferOutcome(result: .unavailable, negotiation: freeAgencyNegotiations[index])
        }
        guard freeAgencyPayrollAllows(asset: asset, salary: salary, years: offeredYears) else {
            return RenewalOfferOutcome(result: .capExceeded, negotiation: freeAgencyNegotiations[index])
        }
        var current = freeAgencyNegotiations[index]
        let counterSalary = current.counterStep.flatMap {
            FreeAgencyRules.salary(for: asset, step: $0, in: self)
        }
        let loyalty = freeAgencyLoyalty(for: asset)
        let probability = RenewalRules.probability(
            years: offeredYears,
            step: step,
            loyalty: loyalty,
            askYears: current.askYears
        )
        let accepted = (counterSalary.map { salary >= $0 } == true && current.counterYears == offeredYears)
            || Self.randomInt(0...100, random: &random) < probability
        let result = RenewalRules.respond(
            negotiation: &current,
            offeredYears: offeredYears,
            offeredStep: step,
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
    mutating func acceptFreeAgencyCounter(_ asset: RenewalAsset) -> RenewalOfferOutcome {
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
              isFreeAgencyAssetAvailable(asset) else {
            return RenewalOfferOutcome(result: .unavailable, negotiation: negotiation)
        }
        if asset.kind == .player,
           let player = players.first(where: { $0.id == asset.assetID && !$0.retired }),
           years > FreeAgencyRules.maximumYears(for: player, salary: salary, in: self) {
            return RenewalOfferOutcome(result: .unavailable, negotiation: negotiation)
        }
        guard freeAgencyPayrollAllows(asset: asset, salary: salary, years: years) else {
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
    mutating func resolveFreeAgency() -> FreeAgencyReport {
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
        var upgradePasses = 0
        while upgradePasses < 40 {
            let signedPlayerIDs = freeAgencySignedPlayerIDs(in: signings)
            let offers = prepareAIUpgradeOffers(signedPlayerIDs: signedPlayerIDs)
            guard !offers.isEmpty else { break }
            upgradePasses += 1
            passes += 1
            let oldCount = signings.count
            resolveOffers(offers, signings: &signings, coachChanges: &coachChanges)
            if signings.count == oldCount { break }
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

    mutating func markFreeAgencyReportPresented() {
        freeAgencyReportPresented = true
    }

    mutating func processDailyFreeAgencyMarket() {
        guard phase == .freeAgency,
              day > leagueCalendar.freeAgencyDay,
              day <= leagueCalendar.freeAgencyLastDay,
              let report = freeAgencyReport else { return }
        var signings = report.signings
        var coachChanges = report.coachChanges
        let offers = prepareAIPlayerOffers()
            + prepareAIUpgradeOffers(signedPlayerIDs: freeAgencySignedPlayerIDs(in: signings))
        resolveOffers(offers, signings: &signings, coachChanges: &coachChanges)
        freeAgencyReport = FreeAgencyReport(
            userBidResults: report.userBidResults,
            signings: signings,
            passes: report.passes + 1,
            fallbackGenerated: report.fallbackGenerated,
            releasedPlayers: releasedPlayerIDs,
            coachChanges: coachChanges
        )
        if day == leagueCalendar.freeAgencyLastDay {
            processAI83Guarantees()
        }
    }

    private mutating func processAI83Guarantees() {
        guard let report = freeAgencyReport else { return }
        var signings = report.signings
        var processedPlayerIDs = Set<Int>()
        while let player = self.freeAgents
            .filter({
                !processedPlayerIDs.contains($0.id)
                    && PlayerRatings.overall(position: $0.position, skills: $0.skills) >= 83
            })
            .sorted(by: {
                let left = PlayerRatings.overall(position: $0.position, skills: $0.skills)
                let right = PlayerRatings.overall(position: $1.position, skills: $1.skills)
                if left != right { return left > right }
                return $0.id < $1.id
            })
            .first {
            processedPlayerIDs.insert(player.id)
            let asset = RenewalAsset(kind: .player, assetID: player.id)
            let asking = FreeAgencyRules.salary(for: asset, step: 0, in: self) ?? 0
            var choices: [(
                teamID: Int,
                releaseCandidate: Player?,
                salary: Int,
                years: Int,
                decision: FreeAgencySigningDecision,
                payroll: Int,
                positionMatch: Bool
            )] = []
            for teamID in teams.map(\.id).filter({ $0 != userTeamID }) {
                let squad = roster(teamID)
                let releaseCandidate = squad.count >= SalaryRules.rosterMax
                    ? aiUpgradeReleaseCandidate(
                        in: squad,
                        signedPlayerIDs: freeAgencySignedPlayerIDs(in: signings)
                    )
                    : nil
                guard squad.count < SalaryRules.rosterMax || releaseCandidate != nil else { continue }
                let payroll = renewalCommittedPayroll(teamID: teamID)
                let capRoom = renewalCap - payroll
                let hasCapRoom = asking <= capRoom
                guard hasCapRoom || !midLevelExceptionUsedTeamIDs.contains(teamID) else { continue }
                let salary = hasCapRoom ? asking : min(asking, midLevelExceptionAmount)
                var years = FreeAgencyRules.maximumYears(for: player, salary: salary, in: self)
                let replacementPayroll = payroll + (releaseCandidate.map {
                    ($0.pendingContract?.salary
                        ?? ($0.contractYears < 2 ? 0 : $0.salary))
                        - ($0.pendingContract?.salary
                            ?? ($0.contractYears >= 2 ? $0.salary : 0))
                } ?? 0)
                let replacementRosterCount = squad.count - (releaseCandidate == nil ? 0 : 1)
                let decisionWithOneYear = canSign(
                    salary: salary,
                    payroll: replacementPayroll,
                    cap: renewalCap,
                    teamID: teamID,
                    years: 1,
                    isPlayer: true,
                    rosterCount: replacementRosterCount
                )
                if decisionWithOneYear == .midLevelException {
                    years = min(years, 3)
                }
                let decision = canSign(
                    salary: salary,
                    payroll: replacementPayroll,
                    cap: renewalCap,
                    teamID: teamID,
                    years: years,
                    isPlayer: true,
                    rosterCount: replacementRosterCount
                )
                guard decision != .rejected else { continue }
                let position = weakestPosition(in: squad)
                choices.append((
                    teamID: teamID,
                    releaseCandidate: releaseCandidate,
                    salary: salary,
                    years: years,
                    decision: decision,
                    payroll: payroll,
                    positionMatch: position == player.position || position == player.secondaryPosition
                ))
            }
            choices.sort {
                if $0.positionMatch != $1.positionMatch { return $0.positionMatch }
                if $0.payroll != $1.payroll { return $0.payroll < $1.payroll }
                return $0.teamID < $1.teamID
            }
            guard let choice = choices.first else { continue }
            if let releaseCandidate = choice.releaseCandidate {
                guard releasePlayerFromTeam(
                    releaseCandidate.id,
                    teamID: choice.teamID,
                    offseason: true,
                    recordsReleaseNews: true
                ) != nil else { continue }
            }
            let offer = FreeAgencyOffer(
                asset: asset,
                teamID: choice.teamID,
                years: choice.years,
                step: 0,
                salary: choice.salary,
                probability: 100
            )
            applyMarketPlayerContract(
                offer,
                contract: PendingContract(salary: choice.salary, years: choice.years)
            )
            guard players.first(where: { $0.id == player.id })?.teamID == choice.teamID else { continue }
            signings.append(FreeAgencySigning(
                asset: asset,
                teamID: choice.teamID,
                salary: choice.salary,
                years: choice.years
            ))
            if let news = freeAgencySigningNews(
                asset: asset,
                teamID: choice.teamID,
                salary: choice.salary,
                years: choice.years,
                decision: choice.decision,
                guaranteed: true
            ) {
                freeAgencyNews.append(FreeAgencyNewsEntry(day: day, text: news))
            }
        }
        freeAgencyReport = FreeAgencyReport(
            userBidResults: report.userBidResults,
            signings: signings,
            passes: report.passes,
            fallbackGenerated: report.fallbackGenerated,
            releasedPlayers: releasedPlayerIDs,
            coachChanges: report.coachChanges
        )
    }

    private func offseasonSalaryLabel(_ salary: Int) -> String {
        let whole = salary / 10_000
        let tenth = salary % 10_000 / 1_000
        return tenth == 0 ? "\(whole) 万" : "\(whole).\(tenth) 万"
    }

    private func freeAgencySigningNews(
        asset: RenewalAsset,
        teamID: Int,
        salary: Int,
        years: Int,
        decision: FreeAgencySigningDecision,
        guaranteed: Bool = false
    ) -> String? {
        guard asset.kind == .player,
              let player = players.first(where: { $0.id == asset.assetID && !$0.retired }) else {
            return nil
        }
        let method: String
        switch decision {
        case .capSpace: method = "帽下签约"
        case .minimumException: method = "底薪特例"
        case .midLevelException: method = "中产例外"
        case .rejected: return nil
        }
        let guaranteeLabel = guaranteed ? " · 保障签约" : ""
        let overall = PlayerRatings.overall(position: player.position, skills: player.skills)
        return "\(team(teamID)?.name ?? "球队")签下 \(player.name)（\(overall)）· \(offseasonSalaryLabel(salary)) × \(years) 年 · \(method)\(guaranteeLabel)"
    }

    private func isFreeAgencyAssetAvailable(_ asset: RenewalAsset) -> Bool {
        switch asset.kind {
        case .player:
            return !pendingProspectIDs.contains(asset.assetID)
                && players.first(where: { $0.id == asset.assetID && !$0.retired })?.teamID == 0
        case .coach: return coaches.first(where: { $0.id == asset.assetID && !$0.retired })?.teamID == 0
        }
    }

    private var isNextSeasonContract: Bool { phase != .regularSeason }

    private var aiTeamsNeedingPlayers: [Int] {
        var counts: [Int: Int] = [:]
        for player in players where player.teamID > 0 && !player.retired {
            counts[player.teamID, default: 0] += 1
        }
        return teams.filter { $0.id != userTeamID && counts[$0.id, default: 0] < 16 }.map(\.id).sorted()
    }

    private var aiTeamsNeedingPlayersExist: Bool { !aiTeamsNeedingPlayers.isEmpty }

    private func freeAgencySignedPlayerIDs(in signings: [FreeAgencySigning]) -> Set<Int> {
        let reported = freeAgencyReport?.signings ?? []
        return Set((reported + signings).compactMap {
            $0.asset.kind == .player ? $0.asset.assetID : nil
        })
    }

    private var rankedMarket: [(player: Player, overall: Int)] {
        freeAgents.map { (player: $0, overall: PlayerRatings.overall(position: $0.position, skills: $0.skills)) }
        .sorted {
            if $0.overall != $1.overall { return $0.overall > $1.overall }
            return $0.player.id < $1.player.id
        }
    }

    private mutating func prepareAIUpgradeOffers(signedPlayerIDs: Set<Int>) -> [FreeAgencyOffer] {
        let market = rankedMarket
        let squads = Dictionary(grouping: players.lazy.filter { $0.teamID > 0 && !$0.retired }, by: \.teamID)
        let salarySteps = Array(stride(from: -20, through: 20, by: 5))
        let minimumSalary = SalaryRules.scaled(SalaryRules.minSalary, index: salaryIndex)
        var offers: [FreeAgencyOffer] = []
        for teamID in teams.map(\.id).filter({ $0 != userTeamID }).sorted() {
            let squad = squads[teamID] ?? []
            guard squad.count >= 16,
                  let releaseCandidate = aiUpgradeReleaseCandidate(
                      in: squad,
                      signedPlayerIDs: signedPlayerIDs
                  ) else { continue }
            let weakestOverall = squad.map {
                PlayerRatings.overall(position: $0.position, skills: $0.skills)
            }.min() ?? 100
            let weakestPosition = weakestPosition(in: squad)
            let payroll = renewalCommittedPayroll(teamID: teamID)
            for (player, overall) in market {
                guard overall >= weakestOverall + 5 else { break }
                let asset = RenewalAsset(kind: .player, assetID: player.id)
                let base = FreeAgencyRules.marketSalaryBase(for: player, in: self)
                let startIndex = RenewalRules.gaussianIndex(0...(salarySteps.count - 1), random: &random)
                let positionMatch = player.position == weakestPosition
                    || player.secondaryPosition == weakestPosition
                let preferredIndex = min(
                    salarySteps.count - 1,
                    startIndex + (positionMatch ? 1 : 0) + (overall >= 90 ? 1 : 0)
                )
                let requestedYears = RenewalRules.yearsContract(for: player, random: &random)
                var selectedOffer: FreeAgencyOffer?
                for offerIndex in stride(from: preferredIndex, through: 0, by: -1) {
                    let step = salarySteps[offerIndex]
                    let salary = max(minimumSalary, RenewalRules.salary(base: base, step: step))
                    var years = min(
                        requestedYears,
                        FreeAgencyRules.maximumYears(for: player, salary: salary, in: self)
                    )
                    let replacementPayroll = payroll
                        + (releaseCandidate.pendingContract?.salary
                            ?? (releaseCandidate.contractYears < 2 ? 0 : releaseCandidate.salary))
                        - (releaseCandidate.pendingContract?.salary
                            ?? (releaseCandidate.contractYears >= 2 ? releaseCandidate.salary : 0))
                    var decision = canSign(
                        salary: salary,
                        payroll: replacementPayroll,
                        cap: renewalCap,
                        teamID: teamID,
                        years: years,
                        isPlayer: true,
                        rosterCount: squad.count - 1,
                        allowsMidLevelException: overall >= 83
                    )
                    let oneYearDecision = canSign(
                        salary: salary,
                        payroll: replacementPayroll,
                        cap: renewalCap,
                        teamID: teamID,
                        years: 1,
                        isPlayer: true,
                        rosterCount: squad.count - 1,
                        allowsMidLevelException: overall >= 83
                    )
                    if decision == .rejected && oneYearDecision == .midLevelException {
                        years = min(years, 3)
                        decision = canSign(
                            salary: salary,
                            payroll: replacementPayroll,
                            cap: renewalCap,
                            teamID: teamID,
                            years: years,
                            isPlayer: true,
                            rosterCount: squad.count - 1,
                            allowsMidLevelException: overall >= 83
                        )
                    }
                    guard decision != .rejected else { continue }
                    let offer = FreeAgencyOffer(
                        asset: asset,
                        teamID: teamID,
                        years: years,
                        step: step,
                        salary: salary,
                        probability: 0
                    )
                    selectedOffer = FreeAgencyOffer(
                        asset: offer.asset,
                        teamID: offer.teamID,
                        years: offer.years,
                        step: offer.step,
                        salary: offer.salary,
                        probability: FreeAgencyRules.probability(for: offer, in: self)
                    )
                    break
                }
                if let selectedOffer {
                    offers.append(selectedOffer)
                    break
                }
            }
        }
        return offers
    }

    func freeAgencySigningDecision(
        for asset: RenewalAsset,
        salary: Int,
        years: Int,
        teamID requestedTeamID: Int? = nil,
        replacingPlayerID: Int? = nil
    ) -> FreeAgencySigningDecision {
        let teamID = requestedTeamID ?? userTeamID
        guard team(teamID) != nil, (1...5).contains(years) else { return .rejected }
        let replacement = replacingPlayerID.flatMap { playerID in
            players.first { $0.id == playerID && !$0.retired && $0.teamID == teamID }
        }
        if replacingPlayerID != nil && replacement == nil { return .rejected }
        let rosterCount = roster(teamID).count - (replacement == nil ? 0 : 1)
        if asset.kind == .player && rosterCount >= SalaryRules.rosterMax {
            return .rejected
        }
        let replacingCoach = asset.kind == .coach
            ? coaches.first(where: { $0.teamID == teamID && !$0.retired })
            : nil
        let cap: Int
        let payroll: Int
        if isNextSeasonContract {
            cap = renewalCap
            let penalty = replacingCoach.map { coachPenalty($0, offseason: true) } ?? 0
            var committed = renewalCommittedPayroll(teamID: teamID)
                - (replacingCoach.map(coachNextSeasonSalary) ?? 0)
                + penalty
            if let replacement {
                let oldSalary = replacement.pendingContract?.salary
                    ?? (replacement.contractYears >= 2 ? replacement.salary : 0)
                let replacementPenalty = replacement.pendingContract?.salary
                    ?? (replacement.contractYears < 2 ? 0 : replacement.salary)
                committed += replacementPenalty - oldSalary
            }
            payroll = committed
        } else {
            cap = salaryCap
            let penalty = replacingCoach.map { coachPenalty($0, offseason: false) } ?? 0
            var committed = self.payroll(teamID) - (replacingCoach?.salary ?? 0) + penalty
            if let replacement {
                committed += replacement.salary * replacement.contractYears - replacement.salary
            }
            payroll = committed
        }
        let playerOverall = asset.kind == .player
            ? players.first(where: { $0.id == asset.assetID && !$0.retired })
                .map { PlayerRatings.overall(position: $0.position, skills: $0.skills) } ?? 0
            : 0
        return canSign(
            salary: salary,
            payroll: payroll,
            cap: cap,
            teamID: teamID,
            years: years,
            isPlayer: asset.kind == .player,
            rosterCount: rosterCount,
            allowsMidLevelException: teamID == userTeamID || playerOverall >= 83
        )
    }

    private func canSign(
        salary: Int,
        payroll: Int,
        cap: Int,
        teamID: Int,
        years: Int,
        isPlayer: Bool,
        rosterCount: Int,
        allowsMidLevelException: Bool = true
    ) -> FreeAgencySigningDecision {
        guard salary > 0 else { return .rejected }
        let projectedPayroll = payroll + salary
        let minimumSalary = SalaryRules.scaled(SalaryRules.minSalary, index: salaryIndex)
        let belowRosterMinimum = isPlayer
            && rosterCount < SalaryRules.rosterMin
            && salary <= minimumSalary
        guard projectedPayroll <= hardCap || belowRosterMinimum else { return .rejected }
        if projectedPayroll <= cap { return .capSpace }
        let minimumException = SalaryRules.scaled(
            SalaryRules.minContractExceptionLimit,
            index: salaryIndex
        )
        if salary <= minimumException { return .minimumException }
        let marketOpen = phase == .freeAgency
            && day >= leagueCalendar.freeAgencyDay
            && day <= leagueCalendar.freeAgencyLastDay
        if isPlayer,
           allowsMidLevelException,
           salary <= midLevelExceptionAmount,
           years <= 3,
           marketOpen,
           !midLevelExceptionUsedTeamIDs.contains(teamID) {
            return .midLevelException
        }
        return .rejected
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

    var freeAgentListings: [FreeAgentListing] {
        let bidDay = day == leagueCalendar.freeAgencyDay && !freeAgencyResolved
        let open = bidDay || isFreeAgencySigningWindow
        let count = roster(userTeamID).count
        let payroll = isNextSeasonContract ? renewalCommittedPayroll(teamID: userTeamID) : self.payroll(userTeamID)
        let cap = isNextSeasonContract ? renewalCap : salaryCap
        let minimum = SalaryRules.scaled(SalaryRules.minSalary, index: salaryIndex)
        let lowestStep = bidDay ? FreeAgencyRules.bidSteps.first ?? -20 : FreeAgencyRules.negotiationSteps.lowerBound
        func decision(_ salary: Int) -> FreeAgencySigningDecision {
            canSign(salary: salary, payroll: payroll, cap: cap, teamID: userTeamID,
                    years: 1, isPlayer: true, rosterCount: count)
        }
        return freeAgents.map { player in
            let base = FreeAgencyRules.marketSalaryBase(for: player, in: self)
            let asking = max(minimum, RenewalRules.salary(base: base, step: 0))
            let eligibility: FreeAgencyEligibility
            if !open {
                eligibility = .closed
            } else if count >= SalaryRules.rosterMax {
                eligibility = .rosterFull
            } else {
                let atAsking = decision(asking)
                let lowest = max(minimum, RenewalRules.salary(base: base, step: lowestStep))
                eligibility = atAsking != .rejected ? .signable(atAsking)
                    : (decision(lowest) != .rejected ? .needsDiscount : .capBlocked)
            }
            return FreeAgentListing(player: player, asking: asking, eligibility: eligibility)
        }
    }

    func freeAgencyEligibility(for asset: RenewalAsset) -> FreeAgencyEligibility {
        let bidDay = day == leagueCalendar.freeAgencyDay && !freeAgencyResolved
        guard bidDay || isFreeAgencySigningWindow, isFreeAgencyAssetAvailable(asset) else { return .closed }
        if asset.kind == .player && roster(userTeamID).count >= SalaryRules.rosterMax { return .rosterFull }
        let lowestStep = bidDay ? FreeAgencyRules.bidSteps.first ?? -20 : FreeAgencyRules.negotiationSteps.lowerBound
        guard let asking = FreeAgencyRules.salary(for: asset, step: 0, in: self),
              let lowest = FreeAgencyRules.salary(for: asset, step: lowestStep, in: self) else { return .closed }
        let askingDecision = freeAgencySigningDecision(for: asset, salary: asking, years: 1)
        if askingDecision != .rejected { return .signable(askingDecision) }
        if freeAgencySigningDecision(for: asset, salary: lowest, years: 1) != .rejected { return .needsDiscount }
        return .capBlocked
    }

    private func freeAgencyPayrollAllows(asset: RenewalAsset, salary: Int, years: Int) -> Bool {
        freeAgencySigningDecision(for: asset, salary: salary, years: years) != .rejected
    }

    private mutating func applyFreeAgencyContract(asset: RenewalAsset, contract: PendingContract) {
        let decision = freeAgencySigningDecision(
            for: asset,
            salary: contract.salary,
            years: contract.years
        )
        guard decision != .rejected else { return }
        if decision == .midLevelException {
            midLevelExceptionUsedTeamIDs.insert(userTeamID)
        }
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
            if phase == .freeAgency,
               let news = freeAgencySigningNews(
                   asset: asset,
                   teamID: userTeamID,
                   salary: contract.salary,
                   years: contract.years,
                   decision: decision
               ) {
                freeAgencyNews.append(FreeAgencyNewsEntry(day: day, text: news))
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
            guard isFreeAgencyAssetAvailable(asset) else { continue }
            let rankedOffers = groups[asset, default: []].sorted(by: preferredOffer)
            for offer in rankedOffers {
                let squad = offer.teamID != userTeamID && offer.asset.kind == .player ? roster(offer.teamID) : []
                let requiresUpgradeRelease = squad.count >= 16
                let releaseCandidate = requiresUpgradeRelease
                    ? aiUpgradeReleaseCandidate(
                        in: squad,
                        signedPlayerIDs: freeAgencySignedPlayerIDs(in: signings)
                    )
                    : nil
                guard offer.teamID != 0,
                      !requiresUpgradeRelease || releaseCandidate != nil,
                      freeAgencyPayrollAllows(
                          offer: offer,
                          replacingPlayerID: releaseCandidate?.id
                      ) else { continue }
                if let releaseCandidate {
                    guard releasePlayerFromTeam(
                        releaseCandidate.id,
                        teamID: offer.teamID,
                        offseason: isNextSeasonContract,
                        recordsReleaseNews: true
                    ) != nil else { continue }
                }
                let contract = PendingContract(salary: offer.salary, years: offer.years)
                if offer.asset.kind == .player {
                    let decision = freeAgencySigningDecision(
                        for: offer.asset,
                        salary: offer.salary,
                        years: offer.years,
                        teamID: offer.teamID
                    )
                    applyMarketPlayerContract(offer, contract: contract)
                    if players.first(where: { $0.id == offer.asset.assetID })?.teamID == offer.teamID,
                       let news = freeAgencySigningNews(
                           asset: offer.asset,
                           teamID: offer.teamID,
                           salary: offer.salary,
                           years: offer.years,
                           decision: decision
                       ) {
                        freeAgencyNews.append(FreeAgencyNewsEntry(day: day, text: news))
                    }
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

    private func freeAgencyPayrollAllows(
        offer: FreeAgencyOffer,
        replacingPlayerID: Int? = nil
    ) -> Bool {
        freeAgencySigningDecision(
            for: offer.asset,
            salary: offer.salary,
            years: offer.years,
            teamID: offer.teamID,
            replacingPlayerID: replacingPlayerID
        ) != .rejected
    }

    private mutating func releasePlayerFromTeam(
        _ playerID: Int,
        teamID: Int,
        offseason: Bool,
        recordsReleaseNews: Bool
    ) -> Int? {
        guard let index = players.firstIndex(where: { $0.id == playerID && !$0.retired && $0.teamID == teamID }) else {
            return nil
        }
        let player = players[index]
        let penalty = player.pendingContract?.salary
            ?? (offseason && player.contractYears < 2 ? 0 : player.salary)
        if offseason {
            nextSeasonSalaryPenalties[teamID, default: 0] += penalty
        } else {
            salaryPenalties[teamID, default: 0] += penalty
        }
        players[index].teamID = 0
        players[index].salary = 0
        players[index].contractYears = 0
        players[index].pendingContract = nil
        rotations[teamID] = rotation(teamID).filter { $0.playerID != playerID }
        repairRotation(for: teamID)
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
        if recordsReleaseNews && phase == .freeAgency {
            let overall = PlayerRatings.overall(position: player.position, skills: player.skills)
            freeAgencyNews.append(FreeAgencyNewsEntry(
                day: day,
                text: "\(team(teamID)?.name ?? "球队")裁掉 \(player.name)（\(overall)）"
            ))
        }
        return penalty
    }

    private func nextSeasonSalary(for player: Player) -> Int {
        player.pendingContract?.salary ?? (player.contractYears >= 2 ? player.salary : 0)
    }

    private func aiUpgradeReleaseCandidate(
        in squad: [Player],
        signedPlayerIDs: Set<Int>
    ) -> Player? {
        let minimumException = SalaryRules.scaled(
            SalaryRules.minContractExceptionLimit,
            index: salaryIndex
        )
        return squad
            .filter { player in
                !signedPlayerIDs.contains(player.id)
                    && player.draft / 100 != previewDraftYear
                    && nextSeasonSalary(for: player) <= minimumException
            }
            .min { lhs, rhs in
                let leftOverall = PlayerRatings.overall(position: lhs.position, skills: lhs.skills)
                let rightOverall = PlayerRatings.overall(position: rhs.position, skills: rhs.skills)
                if leftOverall != rightOverall { return leftOverall < rightOverall }
                let leftSalary = nextSeasonSalary(for: lhs)
                let rightSalary = nextSeasonSalary(for: rhs)
                if leftSalary != rightSalary { return leftSalary < rightSalary }
                return lhs.id < rhs.id
            }
    }

    private mutating func applyMarketPlayerContract(_ offer: FreeAgencyOffer, contract: PendingContract) {
        let decision = freeAgencySigningDecision(
            for: offer.asset,
            salary: contract.salary,
            years: contract.years,
            teamID: offer.teamID
        )
        guard decision != .rejected else { return }
        guard let index = players.firstIndex(where: {
            $0.id == offer.asset.assetID && !$0.retired && $0.teamID == 0
        }) else { return }
        if decision == .midLevelException {
            midLevelExceptionUsedTeamIDs.insert(offer.teamID)
        }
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
        let needingPlayers = aiTeamsNeedingPlayers
        guard !needingPlayers.isEmpty else { return [] }
        let market = rankedMarket
        var result: [FreeAgencyOffer] = []
        let floor = SalaryRules.scaled(2_000_000, index: salaryIndex)
        let salarySteps = Array(stride(from: -20, through: 20, by: 5))
        for teamID in needingPlayers {
            let squad = roster(teamID)
            guard squad.count < 16, squad.count < SalaryRules.rosterMax else { continue }
            let payroll = renewalCommittedPayroll(teamID: teamID)
            let minimumException = SalaryRules.scaled(
                SalaryRules.minContractExceptionLimit,
                index: salaryIndex
            )
            let exceptionRoom = midLevelExceptionUsedTeamIDs.contains(teamID)
                ? minimumException
                : max(minimumException, midLevelExceptionAmount)
            let hardCapRoom = hardCap - payroll
            let available = max(
                floor,
                min(hardCapRoom, max(renewalCap - payroll, exceptionRoom))
            )
            let weakPosition = weakestPosition(in: squad)
            for (player, overall) in market {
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
                let base = FreeAgencyRules.marketSalaryBase(for: player, in: self)
                let minimum = SalaryRules.scaled(SalaryRules.minSalary, index: salaryIndex)
                let salary = max(minimum, RenewalRules.salary(base: base, step: salarySteps[offerIndex]))
                guard salary <= floor || salary <= available else { continue }
                var years = RenewalRules.yearsContract(for: player, random: &random)
                years = min(years, FreeAgencyRules.maximumYears(for: player, salary: salary, in: self))
                if squad.count >= SalaryRules.rosterMin && overall < 75 { years = 1 }
                let asset = RenewalAsset(kind: .player, assetID: player.id)
                var decision = canSign(
                    salary: salary,
                    payroll: payroll,
                    cap: renewalCap,
                    teamID: teamID,
                    years: years,
                    isPlayer: true,
                    rosterCount: squad.count,
                    allowsMidLevelException: overall >= 83
                )
                let oneYearDecision = canSign(
                    salary: salary,
                    payroll: payroll,
                    cap: renewalCap,
                    teamID: teamID,
                    years: 1,
                    isPlayer: true,
                    rosterCount: squad.count,
                    allowsMidLevelException: overall >= 83
                )
                if decision == .rejected && oneYearDecision == .midLevelException {
                    years = min(years, 3)
                    decision = canSign(
                        salary: salary,
                        payroll: payroll,
                        cap: renewalCap,
                        teamID: teamID,
                        years: years,
                        isPlayer: true,
                        rosterCount: squad.count,
                        allowsMidLevelException: overall >= 83
                    )
                }
                guard decision != .rejected else { continue }
                let offer = FreeAgencyOffer(
                    asset: asset,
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
        let base = FreeAgencyRules.marketSalaryBase(for: player, in: self)
        let minimum = SalaryRules.scaled(SalaryRules.minSalary, index: salaryIndex)
        let salary = max(minimum, RenewalRules.salary(base: base, step: offers[candidate]))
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
            let generated = DraftRules.randomProspects(
                startingID: nextPlayerID,
                startYear: leagueCalendar.startYear + 1,
                seed: random.next(), excluding: activePlayerKeys
            )
            guard var player = generated.first else { continue }
            player.teamID = 0
            let salary = RenewalRules.salary(
                base: RenewalRules.scaledSalaryBase(for: player, salaryIndex: salaryIndex),
                step: 0
            )
            let payroll = renewalCommittedPayroll(teamID: teamID)
            let cap = renewalCap
            let minSalary = SalaryRules.scaled(SalaryRules.minSalary, index: salaryIndex)
            let rosterCount = roster(teamID).count
            let overall = PlayerRatings.overall(position: player.position, skills: player.skills)
            var years = RenewalRules.yearsContract(for: player, random: &random)
            if rosterCount >= SalaryRules.rosterMin { years = 1 }
            let baseDecision = canSign(
                salary: salary,
                payroll: payroll,
                cap: cap,
                teamID: teamID,
                years: years,
                isPlayer: true,
                rosterCount: rosterCount,
                allowsMidLevelException: overall >= 83
            )
            let affordableSalary = baseDecision == .rejected ? minSalary : salary
            var decision = canSign(
                salary: affordableSalary,
                payroll: payroll,
                cap: cap,
                teamID: teamID,
                years: years,
                isPlayer: true,
                rosterCount: rosterCount,
                allowsMidLevelException: overall >= 83
            )
            let oneYearDecision = canSign(
                salary: affordableSalary,
                payroll: payroll,
                cap: cap,
                teamID: teamID,
                years: 1,
                isPlayer: true,
                rosterCount: rosterCount,
                allowsMidLevelException: overall >= 83
            )
            if decision == .rejected && oneYearDecision == .midLevelException {
                years = min(years, 3)
                decision = canSign(
                    salary: affordableSalary,
                    payroll: payroll,
                    cap: cap,
                    teamID: teamID,
                    years: years,
                    isPlayer: true,
                    rosterCount: rosterCount,
                    allowsMidLevelException: overall >= 83
                )
            }
            guard decision != .rejected else { continue }
            players.append(player)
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
            if let news = freeAgencySigningNews(
                asset: RenewalAsset(kind: .player, assetID: player.id),
                teamID: teamID,
                salary: affordableSalary,
                years: years,
                decision: decision
            ) {
                freeAgencyNews.append(FreeAgencyNewsEntry(day: day, text: news))
            }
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
