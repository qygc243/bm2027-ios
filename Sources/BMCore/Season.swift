import Foundation

public struct DayReport: Sendable {
    public let day: Int
    public let date: Date
    public let results: [GameResult]
    public let userResult: GameResult?
    public let userInjuries: [InjuryRecord]
    public let newTradeOffers: [IncomingTradeOffer]
    public let userRecord: TeamRecord
    public let conferenceRank: Int
}

public struct StandingsGameOutcome: Equatable, Sendable {
    public let homeTeamID: Int
    public let awayTeamID: Int
    public let homePoints: Int
    public let awayPoints: Int

    public init(homeTeamID: Int, awayTeamID: Int, homePoints: Int, awayPoints: Int) {
        self.homeTeamID = homeTeamID
        self.awayTeamID = awayTeamID
        self.homePoints = homePoints
        self.awayPoints = awayPoints
    }

    public var winnerID: Int { homePoints > awayPoints ? homeTeamID : awayTeamID }
}

public enum AdvanceSpan: Equatable, Sendable {
    case day
    case week
    case month
    case playoffRound
    case postseason
    case draft
    case freeAgency
}

public enum SeasonPhase: Sendable, Equatable {
    case regularSeason
    case playIn
    case playoffs
    case lottery
    case renewals
    case draft
    case freeAgency
    case complete
}

public struct SeasonKeyDate: Identifiable, Equatable, Sendable {
    public enum Kind: String, CaseIterable, Equatable, Sendable {
        case playIn
        case playoffs
        case lottery
        case secondRound
        case conferenceFinals
        case finalsStart
        case renewals
        case draftRound1
        case draftRound2
        case freeAgency
        case newSeason
    }

    public let kind: Kind
    public let day: Int
    public let title: String

    public var id: Kind { kind }
}

public struct SeasonMilestone: Identifiable, Equatable, Sendable {
    public enum Kind: Sendable, Equatable {
        case tradeDeadline
        case allStarBreak
        case regularSeasonEnd
    }

    public let kind: Kind
    public let day: Int
    public let title: String

    public var id: Kind { kind }
}

public struct Season: Codable, Sendable {
    public internal(set) var teams: [Team]
    public internal(set) var players: [Player]
    public internal(set) var coaches: [Coach]
    public internal(set) var userTeamID: Int
    public internal(set) var difficulty: LeagueDifficulty = .standard
    public let leagueCalendar: LeagueCalendar
    public private(set) var avatarNamespace = UUID()
    public internal(set) var foundingYear: Int
    public internal(set) var openingRatings: [Int: Int] = [:]
    public internal(set) var openingSkills: [Int: PlayerSkills] = [:]
    public internal(set) var trainingPlans: [Int: TrainingPlan] = [:]
    public internal(set) var teamCoachPlan: TeamCoachPlan? = nil
    public internal(set) var watchlist: [Int] = []
    public internal(set) var pickOwners: [String: Int] = [:]
    public internal(set) var tradeOffers: [IncomingTradeOffer] = []
    public internal(set) var tradeHistory: [TradeRecord] = []
    public internal(set) var tradePatience: [Int: Int] = [:]
    public internal(set) var tradePatienceRestoredDay = 0
    public internal(set) var recentlyTradedDay: [Int: Int] = [:]
    var expiredTradeOfferCount = 0
    var aiTradeAttemptFailures = AITradeAttemptFailureCounts()
    var tradeRosterAudits: [TradeRosterAudit] = []
    var aiTradingEnabled = true
    var trainingEnabled = true
    public let calendar: [[Fixture]]
    public private(set) var day = 0
    public private(set) var results: [GameResult] = []
    public private(set) var records: [Int: TeamRecord]
    public internal(set) var injuriesEnabled = true
    public internal(set) var staminaEnabled = true
    public internal(set) var injuryLog: [InjuryRecord] = []
    public internal(set) var postseason: Postseason? = nil
    public internal(set) var awards: SeasonAwards? = nil
    public internal(set) var summary: SeasonSummary? = nil
    public internal(set) var seasonEndProcessed = false
    public internal(set) var seasonTransitionReport: SeasonTransitionReport?
    public internal(set) var summerLeague: SummerLeagueReport?
    public internal(set) var awardsHonorsApplied = false
    public private(set) var summaryPromptDismissed = false
    public private(set) var preseasonStrength: [Int: Double]
    public internal(set) var salaryIndex: Double
    public internal(set) var salaryPenalties: [Int: Int]
    public internal(set) var nextSeasonSalaryPenalties: [Int: Int] = [:]
    public internal(set) var renewalNegotiations: [RenewalNegotiation] = []
    public internal(set) var renewalNews: String?
    public internal(set) var renewalsProcessed = false
    public internal(set) var renewalsFinished = false
    public internal(set) var freeAgencyNegotiations: [RenewalNegotiation] = []
    public internal(set) var freeAgencyBids: [FreeAgencyBid] = []
    public internal(set) var freeAgencyBidAssetIDs: [RenewalAsset] = []
    public internal(set) var freeAgencyMarket: FreeAgencyMarket?
    public internal(set) var freeAgencyReport: FreeAgencyReport?
    public internal(set) var freeAgencyResolved = false
    public internal(set) var freeAgencyReportPresented = false
    public internal(set) var freeAgencyNews: [FreeAgencyNewsEntry] = []
    public internal(set) var midLevelExceptionUsedTeamIDs: Set<Int> = []
    public internal(set) var releasedPlayerIDs: [Int] = []
    public internal(set) var draftState: DraftState? = nil
    var historicalProspectIDs: Set<Int> = []
    var lastRemovedProspectID = 0
    public internal(set) var customProspectIDs: Set<Int> = []
    public internal(set) var scenarioID: String = EraScenarioCatalog.defaultScenarioID
    public internal(set) var fantasyPicks: [FantasyPick]?
    public internal(set) var autoHistoricalDrafts: Bool = false
    public internal(set) var draftNews: [String] = []
    public internal(set) var lotteryResult: LotteryResult? = nil
    var rotations: [Int: [RotationSlot]]
    var random: GameRandom
    public private(set) var courtside: CourtsideBreak?
    private var cachedReportResultsCount = -1
    private var cachedReportConferenceRank = 0

    public init(roster: Roster, userTeamID: Int = 1, seed: UInt64 = 2027, startYear: Int = 2026) throws {
        let ids = Set(roster.teams.map(\.id))
        var initialPlayers = roster.players
        for index in initialPlayers.indices {
            initialPlayers[index].energy = 99
        }
        let squads = Dictionary(grouping: initialPlayers, by: \.teamID)
        let teamCoaches = Dictionary(grouping: roster.coaches.filter { $0.teamID != 0 }, by: \.teamID)
        guard ids.count == 30, roster.teams.count == 30, ids.contains(userTeamID),
              Set(roster.players.map(\.id)).count == roster.players.count,
              roster.players.allSatisfy({ $0.teamID == 0 || ids.contains($0.teamID) }),
              roster.coaches.allSatisfy({ $0.teamID == 0 || ids.contains($0.teamID) }),
              ids.allSatisfy({ (squads[$0]?.count ?? 0) >= 5 }),
              ids.allSatisfy({ teamCoaches[$0]?.count == 1 }) else {
            throw GameError.rosterUnavailable
        }
        teams = roster.teams
        let prospects = DraftRules.generateProspects(
            after: initialPlayers,
            startYear: startYear + 1,
            seed: seed
        )
        players = initialPlayers + prospects
        coaches = roster.coaches
        self.userTeamID = userTeamID
        preseasonStrength = AwardCalculations.preseasonStrength(teams: roster.teams, players: initialPlayers)
        leagueCalendar = LeagueCalendar(startYear: startYear)
        foundingYear = startYear
        calendar = try SeasonSchedule.makeCalendar(teams: roster.teams, leagueCalendar: leagueCalendar, seed: seed)
        openingRatings = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0.rating) })
        openingSkills = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0.skills) })
        records = Dictionary(uniqueKeysWithValues: ids.map { ($0, TeamRecord(teamID: $0)) })
        salaryIndex = 1.0
        salaryPenalties = [:]
        let healthySquads = Dictionary(grouping: initialPlayers.filter { $0.injuryState == 0 }, by: \.teamID)
        rotations = Dictionary(uniqueKeysWithValues: roster.teams.map {
            ($0.id, Self.autoRotation(for: healthySquads[$0.id, default: []]))
        })
        random = GameRandom(state: seed)
        draftState = DraftState(prospectIDs: prospects.map(\.id), order: [])
        historicalProspectIDs = Set(prospects.filter { $0.englishName != $0.name || $0.imageID != nil }.map(\.id))
    }

    init(rollingOver previous: Season) throws {
        var previousRandom = previous.random
        let scheduleSeed = previousRandom.next()
        let growthRate = Double(300 + Int(previousRandom.next() % 501)) / 10_000
        let nextSalaryIndex = previous.salaryIndex * (1 + growthRate)

        var nextPlayers = previous.players
        let enteringClass = Set(previous.draftState?.prospectIDs ?? []).union(previous.draftState?.picks.compactMap(\.playerID) ?? [])
        let skippedOffseasonDays = max(
            0,
            previous.leagueCalendar.nextOpeningDay - previous.leagueCalendar.offseasonEndDay
        )
        for index in nextPlayers.indices {
            if previous.injuriesEnabled,
               nextPlayers[index].teamID > 0,
               !nextPlayers[index].retired {
                nextPlayers[index].injuryState = max(
                    0,
                    nextPlayers[index].injuryState - skippedOffseasonDays
                )
            }
            nextPlayers[index].age += 1
            if !enteringClass.contains(nextPlayers[index].id) {
                nextPlayers[index].yearsLeague += 1
            }
            if let pending = nextPlayers[index].pendingContract {
                nextPlayers[index].salary = pending.salary
                nextPlayers[index].contractYears = pending.years
                nextPlayers[index].pendingContract = nil
            } else {
                nextPlayers[index].contractYears = max(0, nextPlayers[index].contractYears - 1)
            }
            nextPlayers[index].energy = 99
        }
        RosterNormalization.trimOversizedRosters(
            &nextPlayers,
            teamIDs: previous.teams.map(\.id),
            exempt: previous.userTeamID
        )
        var nextCoaches = previous.coaches
        for index in nextCoaches.indices {
            nextCoaches[index].age += 1
            nextCoaches[index].yearsCoached += 1
            if let pending = nextCoaches[index].pendingContract {
                nextCoaches[index].salary = pending.salary
                nextCoaches[index].contractYears = pending.years
                nextCoaches[index].pendingContract = nil
            } else {
                nextCoaches[index].contractYears = max(0, nextCoaches[index].contractYears - 1)
            }
        }

        let nextLeagueCalendar = LeagueCalendar(startYear: previous.leagueCalendar.startYear + 1)
        let healthySquads = Dictionary(
            grouping: nextPlayers.filter { !$0.retired && $0.injuryState == 0 },
            by: \.teamID
        )
        var nextRotations = Dictionary(uniqueKeysWithValues: previous.teams.map {
            ($0.id, Self.autoRotation(for: healthySquads[$0.id, default: []]))
        })
        let userRotation = previous.rotation(previous.userTeamID)
        if previous.validRotation(userRotation, for: previous.userTeamID) {
            nextRotations[previous.userTeamID] = userRotation
        }

        teams = previous.teams
        let prospects = DraftRules.generateProspects(
            startingID: previous.nextPlayerID,
            startYear: nextLeagueCalendar.startYear + 1,
            seed: scheduleSeed, roster: nextPlayers
        )
        players = nextPlayers + prospects
        coaches = nextCoaches
        let nextUserTeamID = previous.userTeamID
        userTeamID = nextUserTeamID
        let nextUserPlayerIDs = Set(nextPlayers.filter {
            $0.teamID == nextUserTeamID && !$0.retired
        }.map(\.id))
        trainingPlans = previous.trainingPlans.filter { nextUserPlayerIDs.contains($0.key) }
        if let prevPlan = previous.teamCoachPlan {
            let nextUserRoster = nextPlayers.filter { $0.teamID == nextUserTeamID && !$0.retired }
            teamCoachPlan = prevPlan.sanitized(roster: nextUserRoster)
        }
        let activeNextPlayerIDs = Set(nextPlayers.filter { !$0.retired }.map(\.id))
        watchlist = previous.watchlist.filter { activeNextPlayerIDs.contains($0) }
        pickOwners = previous.pickOwners.filter {
            let draftYear = Int($0.key.split(separator: "-").first ?? "") ?? 0
            return draftYear > previous.leagueCalendar.startYear + 1
        }
        tradeOffers = []
        tradeHistory = Array(previous.tradeHistory.suffix(300))
        tradePatience = [:]
        tradePatienceRestoredDay = 0
        recentlyTradedDay = [:]
        expiredTradeOfferCount = 0
        trainingEnabled = previous.trainingEnabled
        preseasonStrength = AwardCalculations.preseasonStrength(teams: previous.teams, players: nextPlayers)
        leagueCalendar = nextLeagueCalendar
        avatarNamespace = previous.avatarNamespace
        foundingYear = previous.foundingYear
        calendar = try SeasonSchedule.makeCalendar(
            teams: previous.teams,
            leagueCalendar: nextLeagueCalendar,
            seed: scheduleSeed
        )
        day = 0
        results = []
        records = Dictionary(uniqueKeysWithValues: previous.teams.map {
            ($0.id, TeamRecord(teamID: $0.id))
        })
        injuriesEnabled = previous.injuriesEnabled
        staminaEnabled = previous.staminaEnabled
        difficulty = previous.difficulty
        scenarioID = previous.scenarioID
        fantasyPicks = previous.fantasyPicks
        autoHistoricalDrafts = previous.autoHistoricalDrafts
        injuryLog = []
        salaryIndex = nextSalaryIndex
        salaryPenalties = previous.nextSeasonSalaryPenalties
        nextSeasonSalaryPenalties = [:]
        rotations = nextRotations
        random = GameRandom(state: scheduleSeed)
        draftState = DraftState(prospectIDs: prospects.map(\.id), order: [])
        historicalProspectIDs = Set(prospects.filter { $0.englishName != $0.name || $0.imageID != nil }.map(\.id))
        if autoHistoricalDrafts {
            applyAutoHistoricalDraftClass(for: nextLeagueCalendar.startYear + 1, seed: scheduleSeed)
        }
        draftNews = []
        freeAgencyNews = []
        midLevelExceptionUsedTeamIDs = []
        openingRatings = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0.rating) })
        openingSkills = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0.skills) })
        seasonEndProcessed = false
        seasonTransitionReport = nil
        summerLeague = previous.summerLeague?.year == nextLeagueCalendar.startYear ? previous.summerLeague : nil
    }

    public var nextFixture: Fixture? { upcoming(limit: 1).first }
    public var userResults: [GameResult] { results.filter { $0.fixture.includes(userTeamID) } }
    public var pendingProspectIDs: Set<Int> {
        guard let draftState, !draftState.finished else { return [] }
        return Set(draftState.prospectIDs).subtracting(draftState.picks.compactMap(\.playerID))
    }
    public var freeAgents: [Player] {
        let pending = pendingProspectIDs
        return players.filter { $0.teamID == 0 && !$0.retired && !pending.contains($0.id) }
    }
    public var draftProspects: [Player] {
        let ids = Set(draftState?.prospectIDs ?? [])
        return players.filter { ids.contains($0.id) && !$0.retired }
    }
    public var currentDraftPick: DraftPick? { draftState?.nextPick }
    public var lotteryPreview: [LotterySeed]? {
        var previewRandom = random
        return LotteryRules.preview(
            teams: teams,
            records: records,
            playoffTeamIDs: lotteryPlayoffTeamIDs,
            random: &previewRandom
        )
    }

    private var lotteryPlayoffTeamIDs: Set<Int> {
        let participants = Set(postseason?.series.filter { $0.round == .firstRound }.flatMap {
            [$0.higherSeedTeamID, $0.lowerSeedTeamID]
        } ?? [])
        guard participants.count != 16 else { return participants }
        return Set(standings(.east).prefix(8).map(\.teamID)
            + standings(.west).prefix(8).map(\.teamID))
    }

    public func draftSalary(for pick: DraftPick) -> Int {
        DraftRules.salary(round: pick.round, position: pick.position, salaryIndex: salaryIndex)
    }
    public var awaitingUserDraftPick: Bool {
        guard day == leagueCalendar.draftRound1Day || day == leagueCalendar.draftRound2Day else { return false }
        guard let pick = draftState?.nextPick else { return false }
        return pick.teamID == userTeamID && pick.round == (day == leagueCalendar.draftRound1Day ? 1 : 2)
    }
    public func requiresDraftAdvanceGate(whenAdvancingTo targetDay: Int, completingRound: Bool = false) -> Bool {
        awaitingUserDraftPick && (targetDay > day || completingRound)
    }
    public var pendingSecondRoundPlayers: [Player] {
        let ids = Set((draftState?.picks ?? []).filter {
            $0.round == 2 && $0.teamID == userTeamID && $0.playerID != nil
        }.compactMap(\.playerID))
        return roster(userTeamID).filter {
            ids.contains($0.id) && $0.pendingContract == nil
        }.sorted { $0.id < $1.id }
    }
    public var userRenewalAssets: [RenewalAsset] {
        renewalAssets(for: userTeamID)
    }

    public func isRenewalSigned(_ asset: RenewalAsset) -> Bool {
        let hasPendingContract: Bool
        switch asset.kind {
        case .player:
            hasPendingContract = players.first(where: { $0.id == asset.assetID })?.pendingContract != nil
        case .coach:
            hasPendingContract = coaches.first(where: { $0.id == asset.assetID })?.pendingContract != nil
        }
        return hasPendingContract || negotiation(for: asset)?.status == .signed
    }

    public var outstandingUserRenewalAssets: [RenewalAsset] {
        userRenewalAssets.filter { !isRenewalSigned($0) }
    }
    public func requiresRenewalGate(whenAdvancingTo targetDay: Int) -> Bool {
        day >= leagueCalendar.renewalsDay
            && day < leagueCalendar.freeAgencyDay
            && targetDay >= leagueCalendar.freeAgencyDay - 1
            && !outstandingUserRenewalAssets.isEmpty
    }
    public var currentDate: Date { leagueCalendar.date(of: min(day, yearLastDay)) }
    public var lastDay: Int { calendar.count - 1 }
    // The new-season milestone marks the start of the final offseason day.
    // A rollover must settle that day before League.startNextSeason can run.
    public func shouldPauseAdvance(from startDay: Int, startingNextSeason: Bool, targetDay: Int? = nil) -> Bool {
        guard day > startDay else { return false }
        if startingNextSeason && day == yearLastDay { return false }
        if let targetDay, targetDay > day,
           day == leagueCalendar.draftRound1Day || day == leagueCalendar.draftRound2Day {
            let round = day == leagueCalendar.draftRound1Day ? 1 : 2
            return draftState?.completedRounds.contains(round) != true
        }
        return keyDates.contains { $0.day == day }
    }

    public var yearLastDay: Int { leagueCalendar.offseasonEndDay }
    public var phase: SeasonPhase {
        let calendar = leagueCalendar
        if day > calendar.offseasonEndDay { return .complete }
        if day >= calendar.freeAgencyDay { return .freeAgency }
        if day >= calendar.draftRound1Day { return .draft }
        if day >= calendar.renewalsDay { return .renewals }
        if day >= calendar.lotteryDay && lotteryResult == nil { return .lottery }
        if day >= calendar.playoffsStartDay { return .playoffs }
        if day > calendar.regularSeasonLastDay { return .playIn }
        return .regularSeason
    }
    public var phaseTitle: String {
        switch phase {
        case .regularSeason: return "常规赛"
        case .playIn: return "附加赛"
        case .lottery: return "选秀抽签"
        case .playoffs:
            let start = leagueCalendar.playoffsStartDay
            if day < start + PostseasonRound.secondRound.dayOffset { return "季后赛首轮" }
            if day < start + PostseasonRound.conferenceFinals.dayOffset { return "次轮" }
            if day < start + PostseasonRound.finals.dayOffset { return "分区决赛" }
            return "总决赛"
        case .renewals, .draft, .freeAgency: return "休赛期"
        case .complete: return "休赛期"
        }
    }
    public var keyDates: [SeasonKeyDate] {
        var dates = [
            SeasonKeyDate(kind: .playIn, day: leagueCalendar.regularSeasonLastDay + 1, title: "附加赛"),
            SeasonKeyDate(kind: .playoffs, day: leagueCalendar.playoffsStartDay, title: "季后赛"),
            SeasonKeyDate(kind: .lottery, day: leagueCalendar.lotteryDay, title: "选秀抽签"),
            SeasonKeyDate(kind: .renewals, day: leagueCalendar.renewalsDay, title: "续约"),
            SeasonKeyDate(kind: .draftRound1, day: leagueCalendar.draftRound1Day, title: "选秀首轮"),
            SeasonKeyDate(kind: .draftRound2, day: leagueCalendar.draftRound2Day, title: "选秀次轮"),
            SeasonKeyDate(kind: .freeAgency, day: leagueCalendar.freeAgencyDay, title: "自由市场"),
            SeasonKeyDate(kind: .newSeason, day: leagueCalendar.offseasonEndDay, title: "新赛季")
        ]
        if postseason?.isAliveInPlayoffs(userTeamID, day: day, calendar: leagueCalendar) == true {
            dates.append(contentsOf: [
                SeasonKeyDate(
                    kind: .secondRound,
                    day: leagueCalendar.playoffsStartDay + PostseasonRound.secondRound.dayOffset,
                    title: "季后赛半决赛"
                ),
                SeasonKeyDate(
                    kind: .conferenceFinals,
                    day: leagueCalendar.playoffsStartDay + PostseasonRound.conferenceFinals.dayOffset,
                    title: "分区决赛"
                ),
                SeasonKeyDate(
                    kind: .finalsStart,
                    day: leagueCalendar.playoffsStartDay + PostseasonRound.finals.dayOffset,
                    title: "总决赛"
                )
            ])
        }
        return dates.sorted { $0.day < $1.day }
    }
    public var salaryCap: Int { SalaryRules.scaled(SalaryRules.baseCap, index: salaryIndex) }
    public var hardCap: Int { SalaryRules.hardCap(for: salaryCap) }
    public var midLevelExceptionAmount: Int { SalaryRules.midLevelException(for: salaryCap) }
    public var milestones: [SeasonMilestone] {
        [
            SeasonMilestone(kind: .tradeDeadline, day: leagueCalendar.tradeDeadlineDay, title: "交易截止日"),
            SeasonMilestone(kind: .allStarBreak, day: leagueCalendar.allStarBreak.lowerBound - 1, title: "全明星前"),
            SeasonMilestone(kind: .regularSeasonEnd, day: leagueDayEnd, title: "常规赛结束")
        ]
    }
    public var nextMilestone: SeasonMilestone? { milestones.first { $0.day >= day } }

    private var leagueDayEnd: Int { leagueCalendar.regularSeasonLastDay }

    public func team(_ id: Int) -> Team? { teams.first { $0.id == id } }
    public func roster(_ id: Int) -> [Player] {
        guard team(id) != nil else { return [] }
        return players.filter { $0.teamID == id && !$0.retired }
    }
    public func effectiveTrainingPlan(for player: Player) -> TrainingPlan {
        guard player.teamID > 0, !player.retired else { return .balanced }
        guard player.teamID == userTeamID else { return .role(TrainingRules.autoRole(for: player)) }
        return trainingPlans[player.id] ?? .balanced
    }

    public mutating func setTrainingPlan(playerID: Int, plan: TrainingPlan) throws {
        guard let player = players.first(where: { $0.id == playerID }) else {
            throw GameError.playerNotFound
        }
        guard player.teamID == userTeamID, !player.retired else {
            throw GameError.playerNotOnUserTeam
        }
        switch plan {
        case .balanced:
            trainingPlans.removeValue(forKey: playerID)
        case .role(_):
            trainingPlans[playerID] = plan
        case .custom(let skills):
            guard (1...3).contains(skills.count),
                  Set(skills).count == skills.count,
                  skills.allSatisfy({ (1...8).contains($0) }) else {
                throw GameError.invalidTrainingPlan
            }
            trainingPlans[playerID] = .custom(skills.sorted())
        }
    }

    public mutating func assignTrainingByPosition() {
        for player in roster(userTeamID) {
            trainingPlans[player.id] = .role(TrainingRules.autoRole(for: player))
        }
    }

    public func coach(of teamID: Int) -> Coach? {
        guard team(teamID) != nil else { return nil }
        return coaches.first { $0.teamID == teamID && !$0.retired }
    }
    public func payroll(_ teamID: Int) -> Int {
        roster(teamID).reduce(0) { $0 + $1.salary }
            + (coach(of: teamID)?.salary ?? 0)
            + salaryPenalties[teamID, default: 0]
    }
    public func capRoom(_ teamID: Int) -> Int { salaryCap - payroll(teamID) }
    public func nextGameDay(for teamID: Int) -> Int? {
        guard day <= yearLastDay else { return nil }
        if day <= lastDay {
            for gameDay in day...lastDay where calendar[gameDay].contains(where: { $0.includes(teamID) }) {
                return gameDay
            }
        }
        guard let postseason else { return nil }
        return (max(day, lastDay + 1)...yearLastDay).first { gameDay in
            postseason.fixtures(on: gameDay, calendar: leagueCalendar).contains {
                $0.fixture.includes(teamID)
            }
        }
    }
    public func gameDay(ofNext n: Int, for teamID: Int) -> Int? {
        guard n > 0, day <= yearLastDay else { return nil }
        var upcomingCount = 0
        if day <= lastDay {
            for gameDay in day...lastDay where calendar[gameDay].contains(where: { $0.includes(teamID) }) {
                upcomingCount += 1
                if upcomingCount == n { return gameDay }
            }
        }
        guard let postseason else { return nil }
        for gameDay in max(day, lastDay + 1)...yearLastDay
        where postseason.fixtures(on: gameDay, calendar: leagueCalendar).contains(where: {
            $0.fixture.includes(teamID)
        }) {
            upcomingCount += 1
            if upcomingCount == n { return gameDay }
        }
        return nil
    }
    public func rotation(_ id: Int) -> [RotationSlot] { rotations[id] ?? [] }
    public func lineupComplete(_ teamID: Int) -> Bool {
        let starters = rotation(teamID).filter(\.starter)
        return starters.count == 5 && Set(starters.map(\.position)).count == 5
    }

    public func targetDay(for span: AdvanceSpan) -> Int? {
        guard day <= yearLastDay, phase != .complete else { return nil }
        let target: Int
        switch span {
        case .day:
            target = day
        case .week:
            guard day <= yearLastDay else { return nil }
            target = min(day <= lastDay ? lastDay : yearLastDay, day + 6)
        case .month:
            guard day <= lastDay else { return nil }
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = TimeZone(secondsFromGMT: 0)!
            let currentDate = leagueCalendar.date(of: day)
            let nextMonth = utc.date(byAdding: .month, value: 1, to: currentDate) ?? currentDate
            let monthEnd = utc.date(byAdding: .day, value: -1, to: nextMonth) ?? currentDate
            target = min(lastDay, leagueCalendar.day(of: monthEnd))
        case .playoffRound:
            guard day < leagueCalendar.freeAgencyDay else { return nil }
            let nextStart = [
                leagueCalendar.playoffsStartDay + PostseasonRound.firstRound.dayOffset,
                leagueCalendar.playoffsStartDay + PostseasonRound.secondRound.dayOffset,
                leagueCalendar.playoffsStartDay + PostseasonRound.conferenceFinals.dayOffset,
                leagueCalendar.playoffsStartDay + PostseasonRound.finals.dayOffset,
                leagueCalendar.renewalsDay
            ].first { $0 > day } ?? leagueCalendar.renewalsDay
            target = nextStart - 1
        case .postseason:
            guard day < leagueCalendar.freeAgencyDay else { return nil }
            target = leagueCalendar.renewalsDay - 1
        case .draft:
            guard day < leagueCalendar.freeAgencyDay else { return nil }
            target = leagueCalendar.draftRound1Day
        case .freeAgency:
            guard day < leagueCalendar.freeAgencyDay else { return nil }
            target = leagueCalendar.freeAgencyDay
        }
        return max(day, target)
    }

    public func renewalAssets(for teamID: Int) -> [RenewalAsset] {
        let drafted = Set(draftState?.picks.compactMap(\.playerID) ?? [])
        let players = players
            .filter { $0.teamID == teamID && !$0.retired && $0.contractYears <= 1 && !drafted.contains($0.id) }
            .sorted { $0.id < $1.id }
            .map { RenewalAsset(kind: .player, assetID: $0.id) }
        let coach = coaches.first(where: { $0.teamID == teamID && !$0.retired && $0.contractYears <= 1 })
            .map { [RenewalAsset(kind: .coach, assetID: $0.id)] } ?? []
        return players + coach
    }

    public func negotiation(for asset: RenewalAsset) -> RenewalNegotiation? {
        renewalNegotiations.first { $0.startYear == leagueCalendar.startYear && $0.asset == asset }
    }

    public func renewalSalaryBase(for asset: RenewalAsset) -> Int? {
        switch asset.kind {
        case .player:
            guard let player = players.first(where: { $0.id == asset.assetID && !$0.retired }) else { return nil }
            return difficulty.contractAsk(RenewalRules.scaledSalaryBase(for: player, salaryIndex: salaryIndex))
        case .coach:
            guard let coach = coaches.first(where: { $0.id == asset.assetID && !$0.retired }) else { return nil }
            return RenewalRules.scaledSalaryBase(for: coach, salaryIndex: salaryIndex)
        }
    }

    public func renewalSalary(for asset: RenewalAsset, step: Int) -> Int? {
        guard let base = renewalSalaryBase(for: asset) else { return nil }
        return RenewalRules.salary(base: base, step: step)
    }

    public var renewalCap: Int { salaryCap }
    public var renewalCeiling: Int { SalaryRules.renewalCeiling(cap: renewalCap) }
    public func hasBirdRights(_ asset: RenewalAsset) -> Bool {
        guard asset.kind == .player,
              let player = players.first(where: {
                  $0.id == asset.assetID && !$0.retired && $0.teamID == userTeamID && $0.contractYears <= 1
              }) else { return false }
        return PlayerRatings.overall(position: player.position, skills: player.skills) >= 83
    }

    public func renewalOfferWithinCeiling(_ asset: RenewalAsset, salary: Int) -> Bool {
        let payroll = renewalPayrollAfterSigning(asset, salary: salary)
        guard payroll <= hardCap else { return false }
        return hasBirdRights(asset) || payroll <= renewalCeiling
    }

    public func renewalCommittedPayroll(teamID: Int, replacing asset: RenewalAsset? = nil) -> Int {
        let playerPayroll = roster(teamID)
            .reduce(0) { total, player in
                if let pending = player.pendingContract { return total + pending.salary }
                return total + (player.contractYears >= 2 ? player.salary : 0)
            }
        let coach = coach(of: teamID)
        var coachPayroll = coach?.pendingContract?.salary ?? coach?.salary ?? 0
        if let asset, asset.kind == .coach, coach?.id == asset.assetID, coach?.pendingContract == nil {
            coachPayroll = 0
        }
        return playerPayroll + coachPayroll + nextSeasonSalaryPenalties[teamID, default: 0]
    }

    public func renewalPayrollAfterSigning(_ asset: RenewalAsset, salary: Int) -> Int {
        renewalCommittedPayroll(teamID: userTeamID, replacing: asset) + salary
    }

    public mutating func prepareRenewals() {
        guard day >= leagueCalendar.renewalsDay, day < leagueCalendar.freeAgencyDay else { return }
        beginRenewalsIfNeeded()
        ensureUserRenewalNegotiations()
    }

    @discardableResult
    public mutating func submitRenewal(
        _ asset: RenewalAsset,
        years: Int,
        step: Int
    ) -> RenewalOfferOutcome {
        prepareRenewals()
        guard let index = renewalNegotiations.firstIndex(where: {
            $0.startYear == leagueCalendar.startYear && $0.asset == asset
        }) else {
            return RenewalOfferOutcome(result: .unavailable, negotiation: self.negotiation(for: asset))
        }
        var negotiation = renewalNegotiations[index]
        let offeredYears = min(6, max(1, years))
        let offeredStep = min(20, max(-20, step))
        guard negotiation.status == .notStarted || negotiation.status == .negotiating,
              let salary = renewalSalary(for: asset, step: offeredStep),
              let loyalty = renewalLoyalty(for: asset) else {
            return RenewalOfferOutcome(result: .unavailable, negotiation: negotiation)
        }
        guard renewalOfferWithinCeiling(asset, salary: salary) else {
            return RenewalOfferOutcome(result: .capExceeded, negotiation: negotiation)
        }
        let counterSalary = negotiation.counterStep.flatMap { renewalSalary(for: asset, step: $0) }
        let matchesCounter = counterSalary.map { salary >= $0 } == true
            && negotiation.counterYears == offeredYears
        let probability = RenewalRules.probability(
            years: offeredYears,
            step: offeredStep,
            loyalty: loyalty,
            askYears: negotiation.askYears
        )
        let accepted = matchesCounter || Self.randomInt(0...100, random: &random) < probability
        let result = RenewalRules.respond(
            negotiation: &negotiation,
            offeredYears: offeredYears,
            offeredStep: offeredStep,
            salary: salary,
            accepted: accepted,
            counterSalary: { renewalSalary(for: asset, step: $0) }
        )
        if result == .accepted {
            setPendingContract(PendingContract(salary: salary, years: offeredYears), for: asset)
            renewalNegotiations[index] = negotiation
            return RenewalOfferOutcome(result: result, negotiation: negotiation)
        }
        renewalNegotiations[index] = negotiation
        return RenewalOfferOutcome(result: result, negotiation: negotiation)
    }

    @discardableResult
    public mutating func acceptRenewalCounter(_ asset: RenewalAsset) -> RenewalOfferOutcome {
        prepareRenewals()
        guard let index = renewalNegotiations.firstIndex(where: {
            $0.startYear == leagueCalendar.startYear && $0.asset == asset
        }) else {
            return RenewalOfferOutcome(result: .unavailable, negotiation: self.negotiation(for: asset))
        }
        var negotiation = renewalNegotiations[index]
        guard negotiation.status == .negotiating,
              let step = negotiation.counterStep,
              let years = negotiation.counterYears,
              let salary = renewalSalary(for: asset, step: step) else {
            return RenewalOfferOutcome(result: .unavailable, negotiation: negotiation)
        }
        guard renewalOfferWithinCeiling(asset, salary: salary) else {
            return RenewalOfferOutcome(result: .capExceeded, negotiation: negotiation)
        }
        setPendingContract(PendingContract(salary: salary, years: years), for: asset)
        negotiation.status = .signed
        negotiation.history.append(RenewalMessage(
            id: negotiation.attempts * 2 + 2,
            speaker: .manager,
            text: "接受还价：\(years) 年，年薪 \(salary.formatted())。"
        ))
        renewalNegotiations[index] = negotiation
        return RenewalOfferOutcome(result: .accepted, negotiation: negotiation)
    }

    private func renewalLoyalty(for asset: RenewalAsset) -> Int? {
        switch asset.kind {
        case .player:
            return players.first(where: { $0.id == asset.assetID })?.loyalty
        case .coach:
            return coaches.first(where: { $0.id == asset.assetID })?.loyalty
        }
    }

    private mutating func setPendingContract(_ contract: PendingContract, for asset: RenewalAsset) {
        switch asset.kind {
        case .player:
            guard let index = players.firstIndex(where: { $0.id == asset.assetID && !$0.retired }) else { return }
            players[index].pendingContract = contract
        case .coach:
            guard let index = coaches.firstIndex(where: { $0.id == asset.assetID && !$0.retired }) else { return }
            coaches[index].pendingContract = contract
        }
    }

    private mutating func ensureUserRenewalNegotiations() {
        for asset in renewalAssets(for: userTeamID)
        where negotiation(for: asset) == nil {
            let years: Int
            let loyalty: Int?
            switch asset.kind {
            case .player:
                guard let player = players.first(where: { $0.id == asset.assetID }) else { continue }
                years = RenewalRules.yearsContract(for: player, random: &random)
                loyalty = player.loyalty
            case .coach:
                guard let coach = coaches.first(where: { $0.id == asset.assetID }) else { continue }
                years = RenewalRules.yearsContract(for: coach, random: &random)
                loyalty = coach.loyalty
            }
            let askStep = RenewalRules.askingStep(years: years, loyalty: loyalty, maximumYears: years)
            renewalNegotiations.append(RenewalNegotiation(
                startYear: leagueCalendar.startYear,
                asset: asset,
                askYears: years,
                askStep: askStep
            ))
        }
    }

    private mutating func beginRenewalsIfNeeded() {
        guard !renewalsProcessed else { return }
        renewalsProcessed = true
        var projectedPayrolls = Dictionary(uniqueKeysWithValues: teams.map { team in
            let playerPayroll = players
                .filter { $0.teamID == team.id && !$0.retired }
                .reduce(0) { total, player in
                    if let pending = player.pendingContract { return total + pending.salary }
                    return total + (player.contractYears > 1 ? player.salary : 0)
                }
            let coach = coaches.first { $0.teamID == team.id && !$0.retired }
            let coachPayroll: Int
            if let pending = coach?.pendingContract {
                coachPayroll = pending.salary
            } else if let coach, coach.contractYears > 1 {
                coachPayroll = coach.salary
            } else {
                coachPayroll = 0
            }
            return (team.id, playerPayroll + coachPayroll + nextSeasonSalaryPenalties[team.id, default: 0])
        })
        var renewedCount = 0
        var unsignedCount = 0

        for team in teams.sorted(by: { $0.id < $1.id }) where team.id != userTeamID {
            let rankedIndices = players.indices
                .filter { players[$0].teamID == team.id && !players[$0].retired }
                .map { index in
                    (
                        index: index,
                        overall: PlayerRatings.overall(
                            position: players[index].position,
                            skills: players[index].skills
                        )
                    )
                }
                .sorted {
                    if $0.overall != $1.overall { return $0.overall > $1.overall }
                    return players[$0.index].id < players[$1.index].id
                }
                .map { $0.index }
            let committedCount = rankedIndices.filter {
                players[$0].contractYears > 1 || players[$0].pendingContract != nil
            }.count
            let expiringIndices = rankedIndices.filter {
                players[$0].contractYears <= 1 && players[$0].pendingContract == nil
            }
            var keepIndices = rankedIndices
                .prefix(10)
                .filter { players[$0].contractYears <= 1 && players[$0].pendingContract == nil }
            var keepSet = Set(keepIndices)
            for index in expiringIndices
            where PlayerRatings.overall(position: players[index].position, skills: players[index].skills) >= 83 {
                guard keepSet.insert(index).inserted else { continue }
                keepIndices.append(index)
            }
            for index in expiringIndices where committedCount + keepIndices.count < SalaryRules.rosterMin {
                guard keepSet.insert(index).inserted else { continue }
                keepIndices.append(index)
            }

            var failedIndices: [Int] = []
            var renewedPlayers = 0
            for index in keepIndices {
                let player = players[index]
                guard let pending = attemptAIRenewal(player: player, payroll: projectedPayrolls[team.id, default: 0]) else {
                    failedIndices.append(index)
                    continue
                }
                players[index].pendingContract = pending
                projectedPayrolls[team.id, default: 0] += pending.salary
                renewedPlayers += 1
            }

            var retainedCount = committedCount + renewedPlayers
            if retainedCount < SalaryRules.rosterMin {
                let unselectedIndices = expiringIndices.filter { !keepSet.contains($0) }
                for index in failedIndices + unselectedIndices {
                    guard retainedCount < SalaryRules.rosterMin else { break }
                    let player = players[index]
                    let base = RenewalRules.scaledSalaryBase(for: player, salaryIndex: salaryIndex)
                    let stepZeroOffer = RenewalRules.salary(base: base, step: 0)
                    let minSalary = SalaryRules.scaled(SalaryRules.minSalary, index: salaryIndex)
                    let payroll = projectedPayrolls[team.id, default: 0]
                    let salary = payroll + stepZeroOffer <= renewalCeiling
                        ? stepZeroOffer
                        : minSalary
                    guard payroll + salary <= hardCap
                        || (salary == minSalary && retainedCount < SalaryRules.rosterMin) else { continue }
                    players[index].pendingContract = PendingContract(
                        salary: salary,
                        years: RenewalRules.yearsContract(for: player, random: &random)
                    )
                    projectedPayrolls[team.id, default: 0] += salary
                    retainedCount += 1
                    renewedPlayers += 1
                }
            }

            renewedCount += renewedPlayers
            unsignedCount += expiringIndices.count - renewedPlayers

            if let coachIndex = coaches.firstIndex(where: {
                $0.teamID == team.id && !$0.retired
                    && $0.contractYears <= 1 && $0.pendingContract == nil
            }) {
                let coach = coaches[coachIndex]
                if let pending = attemptAIRenewal(coach: coach, payroll: projectedPayrolls[team.id, default: 0]) {
                    coaches[coachIndex].pendingContract = pending
                    projectedPayrolls[team.id, default: 0] += pending.salary
                    renewedCount += 1
                } else {
                    unsignedCount += 1
                }
            }
        }
        ensureUserRenewalNegotiations()
        renewalNews = "联盟续约动态：AI 球队续约 \(renewedCount) 人，\(unsignedCount) 人将在自由市场开启后进入待处理名单。"
    }

    private mutating func attemptAIRenewal(player: Player, payroll: Int) -> PendingContract? {
        let base = RenewalRules.scaledSalaryBase(for: player, salaryIndex: salaryIndex)
        let offers = stride(from: -20, through: 20, by: 5).map {
            RenewalRules.salary(base: base, step: $0)
        }
        let birdRights = PlayerRatings.overall(position: player.position, skills: player.skills) >= 83
        let gaussianIndex = RenewalRules.gaussianIndex(2...(offers.count - 3), random: &random)
        let baseIndex = birdRights ? max(gaussianIndex, 4) : gaussianIndex
        let attempts = birdRights ? 5 : 3
        for attempt in 0..<attempts {
            let offerIndex = min(baseIndex + attempt, offers.count - 1)
            let years = RenewalRules.yearsContract(for: player, random: &random)
            let roll = Self.randomInt(0...100, random: &random)
            let payrollLimit = birdRights ? hardCap : renewalCeiling
            guard payroll + offers[offerIndex] <= payrollLimit else { continue }
            let step = -20 + offerIndex * 5
            if roll < RenewalRules.probability(
                years: years,
                step: step,
                loyalty: player.loyalty,
                askYears: 6
            ) {
                return PendingContract(salary: offers[offerIndex], years: years)
            }
        }
        return nil
    }

    private mutating func attemptAIRenewal(coach: Coach, payroll: Int) -> PendingContract? {
        let base = RenewalRules.scaledSalaryBase(for: coach, salaryIndex: salaryIndex)
        let offers = stride(from: -20, through: 20, by: 5).map {
            RenewalRules.salary(base: base, step: $0)
        }
        let baseIndex = RenewalRules.gaussianIndex(2...(offers.count - 3), random: &random)
        for attempt in 0..<3 {
            let offerIndex = min(baseIndex + attempt, offers.count - 1)
            let years = RenewalRules.yearsContract(for: coach, random: &random)
            let roll = Self.randomInt(0...100, random: &random)
            guard payroll + offers[offerIndex] <= renewalCeiling else { continue }
            let step = -20 + offerIndex * 5
            if roll < RenewalRules.probability(
                years: years,
                step: step,
                loyalty: coach.loyalty,
                askYears: 6
            ) {
                return PendingContract(salary: offers[offerIndex], years: years)
            }
        }
        return nil
    }

    mutating func finishRenewalsIfNeeded() {
        guard !renewalsFinished else { return }
        renewalsFinished = true
        let freeCoachPoolExists = coaches.contains { $0.teamID == 0 && !$0.retired }
        var releasedPlayers = 0
        var releasedCoaches = 0
        var retainedCoaches = 0

        for index in players.indices {
            let player = players[index]
            let asset = RenewalAsset(kind: .player, assetID: player.id)
            guard !player.retired, player.teamID != 0, player.contractYears <= 1, !isRenewalSigned(asset) else { continue }
            players[index].teamID = 0
            players[index].salary = 0
            players[index].contractYears = 0
            releasedPlayers += 1
        }
        for team in teams { repairRotation(for: team.id) }
        for index in coaches.indices {
            let coach = coaches[index]
            let asset = RenewalAsset(kind: .coach, assetID: coach.id)
            guard !coach.retired, coach.teamID != 0, coach.contractYears <= 1, !isRenewalSigned(asset) else { continue }
            guard freeCoachPoolExists else {
                retainedCoaches += 1
                continue
            }
            coaches[index].teamID = 0
            coaches[index].salary = 0
            coaches[index].contractYears = 0
            releasedCoaches += 1
        }

        for team in teams {
            let rosterIDs = Set(roster(team.id).map(\.id))
            if team.id == userTeamID {
                rotations[team.id] = rotation(team.id).filter { rosterIDs.contains($0.playerID) }
            } else {
                let healthy = roster(team.id).filter { $0.injuryState == 0 }
                rotations[team.id] = Self.autoRotation(for: healthy.count >= 5 ? healthy : roster(team.id))
            }
        }
        let retained = retainedCoaches > 0 ? "；无自由教练池，保留 \(retainedCoaches) 名未续约教练" : ""
        renewalNews = (renewalNews ?? "联盟续约动态")
            + " 自由市场开启：释放 \(releasedPlayers) 名球员、\(releasedCoaches) 名教练\(retained)。"
    }

    public func conferenceRank(of teamID: Int) -> Int {
        guard let conference = team(teamID)?.conference else { return 0 }
        return (standings(conference).firstIndex { $0.teamID == teamID } ?? -1) + 1
    }

    private mutating func reportConferenceRank() -> Int {
        guard cachedReportResultsCount != results.count else { return cachedReportConferenceRank }
        cachedReportConferenceRank = conferenceRank(of: userTeamID)
        cachedReportResultsCount = results.count
        return cachedReportConferenceRank
    }

    public mutating func setInjuriesEnabled(_ enabled: Bool) {
        injuriesEnabled = enabled
        if !enabled {
            for index in players.indices {
                players[index].injuryState = 0
            }
        }
    }

    public mutating func setStaminaEnabled(_ enabled: Bool) {
        staminaEnabled = enabled
        if !enabled {
            for index in players.indices {
                players[index].energy = 99
            }
        }
    }

    public mutating func editPlayer(_ id: Int, _ edit: PlayerEdit) throws {
        guard let index = players.firstIndex(where: { $0.id == id && !$0.retired }) else {
            throw GameError.playerNotFound
        }
        let original = players[index]
        var player = original
        var skills = edit.skills
        skills.passing = Self.clamp(skills.passing, 25...99)
        skills.rebounding = Self.clamp(skills.rebounding, 25...99)
        skills.perimeter = Self.clamp(skills.perimeter, 25...99)
        skills.interior = Self.clamp(skills.interior, 25...99)
        skills.midRange = Self.clamp(skills.midRange, 25...99)
        skills.physique = Self.clamp(skills.physique, 25...99)
        skills.block = Self.clamp(skills.block, 25...99)
        skills.steal = Self.clamp(skills.steal, 25...99)
        skills.insideTendency = Self.clamp(skills.insideTendency, 25...99)
        skills.outsideTendency = Self.clamp(skills.outsideTendency, 25...99)
        skills.midRangeTendency = Self.clamp(skills.midRangeTendency, 25...99)

        let name = edit.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let english = edit.englishName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw GameError.playerNotFound }
        let changedKeys = PlayerIdentity.keys(name, english).subtracting(original.identityKeys)
        if !changedKeys.isEmpty && !activePlayerKeys.isDisjoint(with: changedKeys) {
            throw GameError.duplicatePlayerName(name)
        }
        player.name = name
        player.englishName = english
        player.position = edit.position
        player.secondaryPosition = edit.secondaryPosition
        player.age = Self.clamp(edit.age, 16...50)
        if [11, 10, 9, 7, 6, 5].contains(edit.potential) { player.potential = edit.potential }
        player.loyalty = Self.clamp(edit.loyalty, 1...6)
        player.yearsLeague = Self.clamp(edit.yearsLeague, 0...30)
        player.salary = Self.clamp(edit.salary, 0...2_000_000_000)
        player.contractYears = Self.clamp(edit.contractYears, 0...10)
        player.injuryState = Self.clamp(edit.injuryState, 0...400)
        player.energy = Self.clamp(edit.energy, 0...100)
        player.passing = skills.passing
        player.rebounding = skills.rebounding
        player.perimeter = skills.perimeter
        player.interior = skills.interior
        player.midRange = skills.midRange
        player.physique = skills.physique
        player.block = skills.block
        player.steal = skills.steal
        player.insideTendency = skills.insideTendency
        player.outsideTendency = skills.outsideTendency
        player.midRangeTendency = skills.midRangeTendency
        player.rating = PlayerRatings.overall(position: player.position, skills: skills)
        player.offense = PlayerRatings.offense(position: player.position, skills: skills)
        player.defense = PlayerRatings.defense(position: player.position, skills: skills)
        players[index] = player
    }

    private static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(range.upperBound, max(range.lowerBound, value))
    }

    public func upcoming(limit: Int) -> [Fixture] {
        guard limit > 0, day <= yearLastDay else { return [] }
        var fixtures: [Fixture] = []
        if day <= lastDay {
            for games in calendar[day...] {
                if let fixture = games.first(where: { $0.includes(userTeamID) }) {
                    fixtures.append(fixture)
                    if fixtures.count == limit { return fixtures }
                }
            }
        }
        guard let postseason, day <= yearLastDay else { return fixtures }
        for gameDay in max(day, lastDay + 1)...yearLastDay {
            if let fixture = postseason.fixtures(on: gameDay, calendar: leagueCalendar)
                .first(where: { $0.fixture.includes(userTeamID) })?.fixture {
                fixtures.append(fixture)
                if fixtures.count == limit { break }
            }
        }
        return fixtures
    }

    public var playInGames: [PostseasonGame] {
        postseason?.games(forPlayIn: nil, calendar: leagueCalendar) ?? []
    }

    public func series(round: PostseasonRound, conference: Conference? = nil) -> [PostseasonSeriesView] {
        postseason?.seriesViews(round: round, conference: conference, calendar: leagueCalendar) ?? []
    }

    public func allPostseasonSeries() -> [PostseasonSeriesView] {
        postseason?.allSeriesViews(calendar: leagueCalendar) ?? []
    }

    public var userCurrentSeries: PostseasonSeriesView? {
        postseason?.currentSeries(for: userTeamID, calendar: leagueCalendar)
    }

    public var userPostseasonStatus: PostseasonTeamStatus {
        postseason?.status(for: userTeamID, day: day, calendar: leagueCalendar) ?? .notStarted
    }

    public var userEliminatedFromPostseason: Bool {
        userPostseasonStatus == .eliminated
    }

    public var userMissedPlayoffs: Bool {
        userPostseasonStatus == .missedPlayoffs
    }

    public var userAliveInPlayoffs: Bool {
        postseason?.isAliveInPlayoffs(userTeamID, day: day, calendar: leagueCalendar) == true
    }

    public func postseasonFixtures(on day: Int) -> [PostseasonGame] {
        postseason?.fixtures(on: day, calendar: leagueCalendar) ?? []
    }

    public func postseasonSchedule(on day: Int) -> [PostseasonGame] {
        guard let postseason else { return [] }
        let played = postseason.results
            .filter { $0.fixture.day == day }
            .compactMap { postseasonGame(for: $0.fixture.id) }
        let scheduled = postseason.fixtures(on: day, calendar: leagueCalendar)
        return (played + scheduled).sorted { $0.fixture.id < $1.fixture.id }
    }

    public var postseasonResults: [GameResult] { postseason?.results ?? [] }
    public var userPostseasonResults: [GameResult] {
        postseasonResults.filter { $0.fixture.includes(userTeamID) }
    }

    public func postseasonRoundLabel(for fixture: Fixture) -> String? {
        postseason?.roundLabel(for: fixture, calendar: leagueCalendar)
    }

    public func postseasonGame(for fixtureID: Int) -> PostseasonGame? {
        for series in allPostseasonSeries() {
            if let game = series.games.first(where: { $0.fixture.id == fixtureID }) { return game }
        }
        return playInGames.first { $0.fixture.id == fixtureID }
    }

    public func upcomingPostseasonGames(limit: Int) -> [PostseasonGame] {
        guard limit > 0, day <= yearLastDay else { return [] }
        var games: [PostseasonGame] = []
        for gameDay in max(day, lastDay + 1)...yearLastDay {
            games.append(contentsOf: postseasonFixtures(on: gameDay))
            if games.count >= limit { return Array(games.prefix(limit)) }
        }
        return games
    }

    public func standings(_ conference: Conference) -> [TeamRecord] {
        Self.standingsOrder(
            teams: teams,
            records: records,
            outcomes: results.map {
                StandingsGameOutcome(
                    homeTeamID: $0.home.teamID,
                    awayTeamID: $0.away.teamID,
                    homePoints: $0.home.points,
                    awayPoints: $0.away.points
                )
            },
            conference: conference
        )
    }

    public static func standingsOrder(
        teams: [Team],
        records: [Int: TeamRecord],
        outcomes: [StandingsGameOutcome],
        conference: Conference
    ) -> [TeamRecord] {
        let teamsByID = Dictionary(uniqueKeysWithValues: teams.map { ($0.id, $0) })
        var outcomesByTeamID: [Int: [StandingsGameOutcome]] = [:]
        for outcome in outcomes {
            outcomesByTeamID[outcome.homeTeamID, default: []].append(outcome)
            if outcome.awayTeamID != outcome.homeTeamID {
                outcomesByTeamID[outcome.awayTeamID, default: []].append(outcome)
            }
        }
        let conferenceRecords = teams
            .filter { $0.conference == conference }
            .compactMap { records[$0.id] }
        let playoffEligible = Dictionary(grouping: teams, by: \.conference).mapValues { conferenceTeams in
            let ranked = conferenceTeams.compactMap { records[$0.id] }.sorted {
                $0.winRate == $1.winRate ? $0.teamID < $1.teamID : $0.winRate > $1.winRate
            }
            guard !ranked.isEmpty else { return Set<Int>() }
            let cutoff = ranked[min(9, ranked.count - 1)].winRate
            return Set(ranked.filter { $0.winRate >= cutoff }.map(\.teamID))
        }
        var divisionWinners = Set<Int>()

        func percentage(_ teamID: Int, opponentMatches: (Team) -> Bool) -> Double {
            var games = 0
            var wins = 0
            for outcome in outcomesByTeamID[teamID] ?? [] {
                let opponentID = outcome.homeTeamID == teamID ? outcome.awayTeamID : outcome.homeTeamID
                guard let opponent = teamsByID[opponentID], opponentMatches(opponent) else { continue }
                games += 1
                if outcome.winnerID == teamID {
                    wins += 1
                }
            }
            guard games > 0 else { return 0 }
            return Double(wins) / Double(games)
        }

        func orderedTiedGroup(_ group: [TeamRecord], includeDivisionWinner: Bool) -> [TeamRecord] {
            guard group.count > 1 else { return group }

            func split(by score: (TeamRecord) -> Double) -> [TeamRecord]? {
                let buckets = Dictionary(grouping: group, by: score)
                guard buckets.count > 1 else { return nil }
                return buckets.keys.sorted(by: >).flatMap { value in
                    orderByWinRate(buckets[value]!, includeDivisionWinner: includeDivisionWinner)
                }
            }

            func headToHead(_ record: TeamRecord) -> Double {
                let tiedIDs = Set(group.map(\.teamID))
                return percentage(record.teamID) { tiedIDs.contains($0.id) }
            }

            let oneDivision = Set(group.compactMap { teamsByID[$0.teamID]?.division }).count == 1
            let criteria: [(TeamRecord) -> Double] = {
                let headToHeadFirst = group.count == 2
                var values: [(TeamRecord) -> Double] = []
                if headToHeadFirst {
                    values.append(headToHead)
                }
                if includeDivisionWinner {
                    values.append { divisionWinners.contains($0.teamID) ? 1 : 0 }
                }
                if !headToHeadFirst {
                    values.append(headToHead)
                }
                if oneDivision {
                    values.append { record in
                        guard let team = teamsByID[record.teamID] else { return 0 }
                        return percentage(record.teamID) {
                            $0.conference == team.conference && $0.division == team.division
                        }
                    }
                }
                values.append { record in
                    guard let team = teamsByID[record.teamID] else { return 0 }
                    return percentage(record.teamID) { $0.conference == team.conference }
                }
                values.append { record in
                    guard let team = teamsByID[record.teamID] else { return 0 }
                    return percentage(record.teamID) {
                        $0.conference == team.conference
                            && playoffEligible[team.conference, default: []].contains($0.id)
                    }
                }
                values.append { record in
                    guard let team = teamsByID[record.teamID] else { return 0 }
                    let otherConference: Conference = team.conference == .east ? .west : .east
                    return percentage(record.teamID) {
                        $0.conference == otherConference
                            && playoffEligible[otherConference, default: []].contains($0.id)
                    }
                }
                values.append { row in Double(records[row.teamID]?.differential ?? 0) }
                return values
            }()

            for criterion in criteria {
                if let separated = split(by: criterion) {
                    return separated
                }
            }
            return group.sorted { $0.teamID < $1.teamID }
        }

        func orderByWinRate(_ rows: [TeamRecord], includeDivisionWinner: Bool) -> [TeamRecord] {
            let groups = Dictionary(grouping: rows, by: \.winRate)
            return groups.keys.sorted(by: >).flatMap { rate in
                orderedTiedGroup(groups[rate]!, includeDivisionWinner: includeDivisionWinner)
            }
        }

        let divisionGroups = Dictionary(grouping: teams.filter { $0.conference == conference }) {
            $0.division
        }
        for divisionTeams in divisionGroups.values {
            let divisionRecords = divisionTeams.compactMap { records[$0.id] }
            if let winner = orderByWinRate(divisionRecords, includeDivisionWinner: false).first {
                divisionWinners.insert(winner.teamID)
            }
        }

        return orderByWinRate(conferenceRecords, includeDivisionWinner: true)
    }

    public static func autoRotation(for players: [Player]) -> [RotationSlot] {
        guard players.count >= 5 else { return [] }
        var available = players.sorted { $0.rating == $1.rating ? $0.id < $1.id : $0.rating > $1.rating }
        let starterMinutes = [36, 36, 37, 36, 32]
        var slots = Position.allCases.enumerated().map { index, position in
            let match = available.firstIndex { $0.position == position }
                ?? available.firstIndex { $0.secondaryPosition == position } ?? 0
            let player = available.remove(at: match)
            return RotationSlot(playerID: player.id, position: position, minutes: starterMinutes[index], starter: true)
        }
        for position in Position.allCases {
            let starterIndex = slots.firstIndex { $0.starter && $0.position == position }!
            let benchIndex = available.firstIndex { $0.position == position }
                ?? available.firstIndex { $0.secondaryPosition == position } ?? available.indices.first
            if let benchIndex {
                let player = available.remove(at: benchIndex)
                slots.append(RotationSlot(
                    playerID: player.id,
                    position: position,
                    minutes: 48 - slots[starterIndex].minutes,
                    starter: false
                ))
            } else {
                slots[starterIndex].minutes = 48
            }
        }
        return slots
    }

    public func validRotation(_ slots: [RotationSlot], for teamID: Int) -> Bool {
        let members = Set(roster(teamID).map(\.id))
        guard team(teamID) != nil,
              Set(slots.map(\.id)).count == slots.count,
              slots.allSatisfy({ members.contains($0.playerID) }) else { return false }
        for position in Position.allCases {
            let atPosition = slots.filter { $0.position == position }
            guard atPosition.count <= 2,
                  Set(atPosition.map(\.starter)).count == atPosition.count else { return false }
            if atPosition.count == 1 {
                guard atPosition[0].minutes == 48 else { return false }
            } else if atPosition.count == 2 {
                guard let starter = atPosition.first(where: \.starter),
                      let bench = atPosition.first(where: { !$0.starter }),
                      (1...48).contains(starter.minutes),
                      (1...47).contains(bench.minutes),
                      starter.minutes + bench.minutes == 48 else { return false }
            }
        }
        return true
    }

    mutating func repairRotation(for teamID: Int) {
        guard !validRotation(rotation(teamID), for: teamID) else { return }
        rotations[teamID] = Self.autoRotation(for: roster(teamID).filter { $0.injuryState == 0 })
    }

    public mutating func setRotation(_ slots: [RotationSlot], for teamID: Int) throws {
        guard validRotation(slots, for: teamID) else { throw GameError.invalidRotation }
        rotations[teamID] = slots
    }

    @discardableResult
    public mutating func simulate(through targetDay: Int) throws -> GameResult? {
        guard phase != .complete, day <= yearLastDay, targetDay >= day, targetDay <= yearLastDay else {
            throw GameError.seasonFinished
        }
        createPostseasonIfNeeded()
        let startingDay = day
        var userResult: GameResult?
        while day <= targetDay {
            if shouldPauseAdvance(from: startingDay, startingNextSeason: false) { break }
            let report = try simulateNextDay()
            if let result = report.userResult { userResult = result }
            if awaitingUserDraftPick { break }
        }
        return userResult
    }

    public mutating func simulateNextDay() throws -> DayReport {
        try simulateNextDay(possessionRule: .liveRebounds)
    }

    mutating func simulateNextDay(possessionRule: PossessionRule) throws -> DayReport {
        if let courtside {
            guard let report = try coachPeriod(fixture: courtside.result.fixture,
                                               period: courtside.nextPeriod, plan: courtside.currentPlan,
                                               finish: true, possession: courtside.nextPossession) else {
                throw GameError.unsupportedSave
            }
            return report
        }
        if phase == .complete, summary == nil {
            if var postseason {
                postseason.prepareAvailableSeries(
                    calendar: leagueCalendar,
                    records: records,
                    outcomes: regularSeasonOutcomes
                )
                self.postseason = postseason
            }
            finalizeAwardsIfNeeded()
            if summary != nil {
                return DayReport(
                    day: day,
                    date: leagueCalendar.date(of: day),
                    results: [],
                    userResult: nil,
                    userInjuries: [],
                    newTradeOffers: [],
                    userRecord: records[userTeamID] ?? TeamRecord(teamID: userTeamID),
                    conferenceRank: reportConferenceRank()
                )
            }
        }
        guard phase != .complete, day <= yearLastDay else { throw GameError.seasonFinished }
        if day >= leagueCalendar.lotteryDay && day < leagueCalendar.renewalsDay {
            _ = drawLottery()
        }
        if day >= leagueCalendar.renewalsDay && day < leagueCalendar.freeAgencyDay {
            beginRenewalsIfNeeded()
        }
        if day >= leagueCalendar.freeAgencyDay { finishRenewalsIfNeeded() }
        if day >= leagueCalendar.freeAgencyDay { _ = releaseUndecidedSecondRoundPicks() }
        if day >= leagueCalendar.freeAgencyDay, var draftState, !draftState.finished {
            draftState.finished = true
            self.draftState = draftState
            draftNews.append("选秀大会结束：未被选中的新秀进入自由球员市场。")
        }
        if day >= leagueCalendar.freeAgencyDay && !freeAgencyResolved {
            prepareFreeAgency()
            _ = resolveFreeAgency()
        }
        if day == leagueCalendar.draftRound1Day || day == leagueCalendar.draftRound2Day {
            if continueDraftToUserPick() {
                return DayReport(
                    day: day,
                    date: leagueCalendar.date(of: day),
                    results: [],
                    userResult: nil,
                    userInjuries: [],
                    newTradeOffers: [],
                    userRecord: records[userTeamID] ?? TeamRecord(teamID: userTeamID),
                    conferenceRank: reportConferenceRank()
                )
            }
        }
        let games = try playScheduledGames(coaching: nil, possessionRule: possessionRule)
        return settleDay(games)
    }

    public var courtsideRotation: [Player] {
        let active = Set(effectiveRotation(for: userTeamID).filter { $0.minutes > 0 }.map(\.playerID))
        return roster(userTeamID).filter { active.contains($0.id) && $0.injuryState == 0 }
            .sorted { $0.rating == $1.rating ? $0.id < $1.id : $0.rating > $1.rating }
    }

    public var courtsidePairs: [PeriodRotation] {
        guard courtside?.inPossessionMode != true else { return [] }
        let game = courtside?.result
        let box = game?.home.teamID == userTeamID ? game?.home : game?.away
        let available = Set(courtsideRotation.map(\.id)).subtracting(
            (box?.players ?? []).filter { $0.fouls >= 6 }.map(\.id)
        )
        return PeriodRotation.pairs(effectiveRotation(for: userTeamID), period: courtside?.nextPeriod ?? 1)
            .filter { available.contains($0.starterID) && available.contains($0.reserveID) }
    }

    public var courtsideOpponents: [Player] {
        guard let fixture = nextFixture else { return [] }
        let opponent = fixture.opponent(of: userTeamID)
        var candidates = roster(opponent).filter { $0.injuryState == 0 }
        if let game = courtside?.result {
            let box = game.home.teamID == opponent ? game.home : game.away
            let points = Dictionary(box.players.map { ($0.id, $0.points) }, uniquingKeysWith: max)
            candidates = candidates.filter { points[$0.id] != nil }
            candidates.sort {
                let lhs = points[$0.id, default: 0], rhs = points[$1.id, default: 0]
                return lhs == rhs ? $0.offense > $1.offense : lhs > rhs
            }
        } else {
            candidates.sort { $0.offense > $1.offense }
        }
        return candidates
    }

    mutating func coachPeriod(fixture: Fixture, period: Int, plan: PeriodPlan, finish: Bool,
                              pauseAtTwoMinutes: Bool = false, possession: Int? = nil) throws -> DayReport? {
        guard fixture == nextFixture, fixture.day == day, day < leagueCalendar.lotteryDay,
              period == (courtside?.nextPeriod ?? 1), possession == courtside?.nextPossession,
              !pauseAtTwoMinutes || period >= 4 else { throw GameError.unsupportedSave }
        if plan.timing != nil {
            guard !finish, let courtside, courtside.canChooseTiming,
                  courtside.attackingTeamID == userTeamID else { throw GameError.unsupportedSave }
        }
        if plan.tacticalFoul == true {
            guard !finish, courtside?.foulOutcome(for: userTeamID) != nil else { throw GameError.unsupportedSave }
        }
        if let minutes = plan.starterMinutes {
            let pairs = courtsidePairs
            guard !minutes.isEmpty, minutes.allSatisfy({ id, value in
                pairs.contains { $0.starterID == id && $0.range.contains(value) && value != $0.baseline }
            }) else { throw GameError.invalidRotation }
        }
        if let id = plan.scorerID, !courtsideRotation.contains(where: { $0.id == id }) {
            throw GameError.playerNotOnUserTeam
        }
        if let id = plan.pressureID, !courtsideOpponents.contains(where: { $0.id == id }) {
            throw GameError.playerNotFound
        }
        var plans = courtside?.plans ?? []
        var decisions = courtside?.latePlans ?? [:]
        if possession != nil {
            decisions[period, default: []].append(plan)
        } else {
            plans.append(plan)
            if pauseAtTwoMinutes && !finish { decisions[period] = [] }
        }
        let coaching = GameCoaching(teamID: userTeamID, plans: plans, stopAtBreak: !finish,
                                    latePlans: decisions, finishPlan: finish ? plan : nil)
        // Keep the pre-tip RNG and records until the final buzzer. Replay only completed
        // periods from that seed so a save needs no private engine state or future score.
        var staged = self
        let rule = courtside.map { $0.possessionRule ?? .alternating } ?? .liveRebounds
        let games = try staged.playScheduledGames(coaching: coaching, possessionRule: rule)
        guard let result = games.first(where: { $0.fixture == fixture }) else { throw GameError.unsupportedSave }
        if let prior = courtside?.result {
            guard prior.fixture == fixture, result.playByPlay.starts(with: prior.playByPlay) else {
                throw GameError.unsupportedSave
            }
        }
        if period == 1, let target = plan.pressureID {
            let opponent = result.home.teamID == userTeamID ? result.away : result.home
            if !opponent.players.contains(where: { $0.id == target }) {
                plans[0].pressureID = nil
            }
        }
        if result.playByPlay.last?.kind != .periodEnd || result.home.periods.count < 4
            || result.home.points == result.away.points {
            let stop = CourtsideBreak(result: result, plans: plans, latePlans: decisions.isEmpty ? nil : decisions,
                                      possessionRule: rule)
            guard stop.validStop else { throw GameError.unsupportedSave }
            courtside = stop
            return nil
        }
        staged.courtside = nil
        let report = staged.settleDay(games)
        self = staged
        return report
    }

    private mutating func playScheduledGames(coaching: GameCoaching?, possessionRule: PossessionRule) throws -> [GameResult] {
        createPostseasonIfNeeded()
        if var postseason {
            postseason.prepareAvailableSeries(
                calendar: leagueCalendar,
                records: records,
                outcomes: regularSeasonOutcomes
            )
            self.postseason = postseason
        }
        finalizeAwardsIfNeeded()
        var dayResults: [GameResult] = []
        let fixtures = day <= lastDay
            ? calendar[day]
            : postseasonFixtures(on: day).map(\.fixture)
        if fixtures.contains(where: { $0.includes(userTeamID) }), !lineupComplete(userTeamID) {
            throw GameError.incompleteLineup
        }
        if !fixtures.isEmpty {
            rebuildAIRotations()
            // Validate every fixture before recording any result for today.
            for fixture in fixtures {
                for id in [fixture.homeID, fixture.awayID] where effectiveRotation(for: id).count < 5 {
                    throw GameError.shortRoster(team(id)?.name ?? String(id))
                }
            }
            let indexed = Dictionary(uniqueKeysWithValues: players.indices.map { (players[$0].id, $0) })
            for fixture in fixtures {
                let home = effectiveRotation(for: fixture.homeID).compactMap { slot in
                    indexed[slot.playerID].map { Participant(player: players[$0], slot: slot) }
                }
                let away = effectiveRotation(for: fixture.awayID).compactMap { slot in
                    indexed[slot.playerID].map { Participant(player: players[$0], slot: slot) }
                }
                let userPlan = fixture.includes(userTeamID) ? effectiveCoachPlan() : nil
                let recordPBP = fixture.includes(userTeamID) || day > lastDay
                let result = MatchEngine.play(
                    fixture,
                    home: home,
                    away: away,
                    homeCoachPlan: fixture.homeID == userTeamID ? userPlan : nil,
                    awayCoachPlan: fixture.awayID == userTeamID ? userPlan : nil,
                    recordPlayByPlay: recordPBP,
                    coaching: fixture.includes(userTeamID) ? coaching : nil,
                    possessionRule: possessionRule,
                    random: &random
                )
                dayResults.append(result)
                if coaching != nil, fixture.includes(userTeamID),
                   result.playByPlay.last?.kind != .periodEnd || result.home.periods.count < 4
                    || result.home.points == result.away.points {
                    break
                }
            }
        }
        return dayResults
    }

    private mutating func settleDay(_ dayResults: [GameResult]) -> DayReport {
        let simulatedDay = day
        let shouldDevelopPlayers = simulatedDay <= leagueCalendar.regularSeasonLastDay
            || (postseason != nil && !seasonEndProcessed)
        let previousInjuryCount = injuryLog.count
        if simulatedDay <= lastDay {
            for result in dayResults {
                results.append(result)
                record(result.home, opponent: result.away)
                record(result.away, opponent: result.home)
            }
        }
        processConditions(afterDay: simulatedDay, results: dayResults)
        if shouldDevelopPlayers {
            developPlayers(after: dayResults)
        }
        if simulatedDay > lastDay, !dayResults.isEmpty, var postseason {
            postseason.append(dayResults)
            postseason.prepareAvailableSeries(
                calendar: leagueCalendar,
                records: records,
                outcomes: regularSeasonOutcomes
            )
            self.postseason = postseason
        }
        finalizeAwardsIfNeeded()
        let userInjuries = injuryLog.dropFirst(previousInjuryCount).filter { $0.teamID == userTeamID }
        if simulatedDay > leagueCalendar.freeAgencyDay,
           simulatedDay <= leagueCalendar.freeAgencyLastDay {
            processDailyFreeAgencyMarket()
        }
        let newTradeOffers = processDailyTrades(on: simulatedDay)
        let report = DayReport(
            day: simulatedDay,
            date: leagueCalendar.date(of: simulatedDay),
            results: dayResults,
            userResult: dayResults.first { $0.fixture.includes(userTeamID) },
            userInjuries: Array(userInjuries),
            newTradeOffers: newTradeOffers,
            userRecord: records[userTeamID] ?? TeamRecord(teamID: userTeamID),
            conferenceRank: reportConferenceRank()
        )
        day += 1
        if day >= leagueCalendar.renewalsDay && day < leagueCalendar.freeAgencyDay {
            beginRenewalsIfNeeded()
        }
        if day >= leagueCalendar.freeAgencyDay { finishRenewalsIfNeeded() }
        if day >= leagueCalendar.freeAgencyDay { _ = releaseUndecidedSecondRoundPicks() }
        if day >= leagueCalendar.freeAgencyDay, var draftState, !draftState.finished {
            draftState.finished = true
            self.draftState = draftState
            draftNews.append("选秀大会结束：未被选中的新秀进入自由球员市场。")
        }
        if day == leagueCalendar.freeAgencyDay { prepareFreeAgency() }
        createPostseasonIfNeeded()
        if day == leagueCalendar.offseasonEndDay {
            if var postseason {
                postseason.prepareAvailableSeries(
                    calendar: leagueCalendar,
                    records: records,
                    outcomes: regularSeasonOutcomes
                )
                self.postseason = postseason
            }
            finalizeAwardsIfNeeded()
        }
        return report
    }

    private mutating func developPlayers(after results: [GameResult]) {
        var gameLines: [Int: (line: PlayerLine, won: Bool)] = [:]
        for result in results {
            for box in [result.home, result.away] {
                let won = result.winnerID == box.teamID
                for line in box.players {
                    gameLines[line.playerID] = (line, won)
                }
            }
        }
        for index in players.indices where !players[index].retired {
            let gameLine = gameLines[players[index].id]
            let minutes = gameLine?.line.minutes ?? 0
            let per = gameLine.map {
                SeasonDevelopmentRules.gamePER(line: $0.line, won: $0.won)
            } ?? 0
            SeasonDevelopmentRules.develop(
                playerIndex: index,
                minutes: minutes,
                per: per,
                season: &self
            )
        }
    }

    private var regularSeasonOutcomes: [StandingsGameOutcome] {
        results.map {
            StandingsGameOutcome(
                homeTeamID: $0.home.teamID,
                awayTeamID: $0.away.teamID,
                homePoints: $0.home.points,
                awayPoints: $0.away.points
            )
        }
    }

    private mutating func createPostseasonIfNeeded() {
        guard day == lastDay + 1, postseason == nil else { return }
        postseason = Postseason(
            leagueCalendar: leagueCalendar,
            eastStandings: standings(.east),
            westStandings: standings(.west)
        )
    }

    static func applyLongInjury(days: Int, to player: inout Player, random: inout GameRandom) {
        for _ in 0..<(days / 50) {
            switch randomInt(0...14, random: &random) {
            case 0...4: player.physique = max(1, player.physique - 1)
            case 5: player.block = max(1, player.block - 1)
            case 6: player.passing = max(1, player.passing - 1)
            case 7: player.rebounding = max(1, player.rebounding - 1)
            case 8: player.perimeter = max(1, player.perimeter - 1)
            case 9: player.midRange = max(1, player.midRange - 1)
            case 10: player.interior = max(1, player.interior - 1)
            case 11: player.steal = max(1, player.steal - 1)
            case 12: player.insideTendency = max(1, player.insideTendency - 1)
            case 13: player.outsideTendency = max(1, player.outsideTendency - 1)
            default: player.midRangeTendency = max(1, player.midRangeTendency - 1)
            }
        }
        if days / 50 >= 3 {
            player.potential = max(1, player.potential - 1)
        }
    }

    private mutating func rebuildAIRotations() {
        var healthyByTeam: [Int: [Player]] = [:]
        for player in players where player.teamID > 0 && player.teamID != userTeamID
            && !player.retired && player.injuryState == 0 {
            healthyByTeam[player.teamID, default: []].append(player)
        }
        for team in teams where team.id != userTeamID {
            let healthyPlayers = healthyByTeam[team.id] ?? []
            var available = healthyPlayers.filter { $0.energy >= readinessThreshold(for: $0) }
            if available.count < 9 {
                let selectedIDs = Set(available.map(\.id))
                let restedFirst = healthyPlayers.filter { !selectedIDs.contains($0.id) }.sorted {
                    if $0.energy != $1.energy { return $0.energy > $1.energy }
                    if $0.rating != $1.rating { return $0.rating > $1.rating }
                    return $0.id < $1.id
                }
                let fillCount = min(9 - available.count, restedFirst.count)
                available.append(contentsOf: restedFirst.prefix(fillCount))
            }
            rotations[team.id] = Self.autoRotation(for: available)
        }
    }

    private func readinessThreshold(for player: Player) -> Int {
        let threshold = (player.rating - 60) * 67 / 100 + 30
        return min(60, max(30, threshold))
    }

    func effectiveRotation(for teamID: Int) -> [RotationSlot] {
        let stored = rotation(teamID)
        guard teamID == userTeamID else { return stored }
        let teamPlayers = roster(teamID)
        let healthy = teamPlayers.filter { $0.injuryState == 0 }
        var effective = stored
        var usedIDs = Set(stored.map(\.playerID))
        for index in effective.indices {
            let slot = effective[index]
            guard let player = teamPlayers.first(where: { $0.id == slot.playerID }), player.injuryState > 0 else {
                continue
            }
            let spares = healthy.filter { !usedIDs.contains($0.id) }.sorted {
                if $0.rating != $1.rating { return $0.rating > $1.rating }
                return $0.id < $1.id
            }
            let replacement = spares.first(where: { $0.position == slot.position })
                ?? spares.first(where: { $0.secondaryPosition == slot.position })
                ?? spares.first
            guard let replacement else { return Self.autoRotation(for: healthy) }
            effective[index] = RotationSlot(
                playerID: replacement.id,
                position: slot.position,
                minutes: slot.minutes,
                starter: slot.starter
            )
            usedIDs.insert(replacement.id)
        }
        return effective
    }

    private mutating func processConditions(afterDay dayIndex: Int, results dayResults: [GameResult]) {
        var linesByPlayer: [Int: PlayerLine] = [:]
        for result in dayResults {
            for side in [result.home, result.away] {
                for line in side.players {
                    linesByPlayer[line.playerID] = line
                }
            }
        }

        var healthyCounts: [Int: Int] = [:]
        if injuriesEnabled {
            for player in players where player.teamID > 0 && !player.retired && player.injuryState == 0 {
                healthyCounts[player.teamID, default: 0] += 1
            }
        }

        for index in players.indices where players[index].teamID > 0 && !players[index].retired {
            let playerID = players[index].id
            let teamID = players[index].teamID
            let line = linesByPlayer[playerID]
            let minutes = line?.minutes ?? 0

            if injuriesEnabled {
                if players[index].injuryState > 0 {
                    players[index].injuryState -= 1
                    if players[index].injuryState == 0 {
                        healthyCounts[teamID, default: 0] += 1
                    }
                } else if minutes > 0 && healthyCounts[teamID, default: 0] > 12 {
                    let injuryCheckMaximum = max(0, 99 - minutes)
                    let baseInjuryTrigger = Self.randomInt(0...injuryCheckMaximum, random: &random) < 5
                    let injuryCheck = baseInjuryTrigger && (
                        difficulty != .casual || Self.randomInt(0...99, random: &random) >= 25
                    )
                    if injuryCheck {
                        let fatigueCheck = Self.randomInt(0...99, random: &random)
                        let threshold = (players[index].energy + players[index].physique) / 2
                        if fatigueCheck > threshold {
                            let severity = Self.randomInt(0...100, random: &random)
                            var daysOut = 0
                            if severity >= 99 {
                                daysOut = Self.randomInt(50...180, random: &random)
                                Self.applyLongInjury(days: daysOut, to: &players[index], random: &random)
                            } else if severity >= 95 {
                                daysOut = Self.randomInt(8...50, random: &random)
                            } else if severity >= 80 {
                                daysOut = Self.randomInt(2...8, random: &random)
                            }
                            if daysOut > 0 {
                                players[index].injuryState = daysOut
                                healthyCounts[teamID, default: 0] -= 1
                                injuryLog.append(InjuryRecord(
                                    playerID: playerID,
                                    teamID: teamID,
                                    date: leagueCalendar.date(of: dayIndex),
                                    days: daysOut
                                ))
                            }
                        }
                    }
                }
            }

            if staminaEnabled {
                var gain = 0
                let recoveryCheck = Self.randomInt(0...(players[index].age + 31), random: &random)
                if recoveryCheck < players[index].physique {
                    gain += Self.randomInt(0...5, random: &random)
                }
                if minutes == 0 {
                    gain += Self.randomInt(0...5, random: &random)
                    let fatigueMaximum = max(0, 99 - players[index].potential)
                    let fatigueCheck = Self.randomInt(0...fatigueMaximum, random: &random)
                    if fatigueCheck > players[index].energy {
                        gain += Self.randomInt(0...5, random: &random)
                    }
                } else {
                    gain -= Self.randomInt(0...(minutes / 2), random: &random)
                    let fieldGoals = line?.attempted ?? 0
                    let freeThrows = line?.freeThrowsAttempted ?? 0
                    if fieldGoals > 25 {
                        gain -= (fieldGoals - 25) * 2 / 3
                    }
                    if freeThrows > 20 {
                        gain -= (freeThrows - 20) / 3
                    }
                }
                players[index].energy = min(99, max(10, players[index].energy + gain))
            }
        }
    }

    static func randomInt(_ range: ClosedRange<Int>, random: inout GameRandom) -> Int {
        let width = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(random.next() % width)
    }

    private mutating func record(_ side: BoxScore, opponent: BoxScore) {
        guard var row = records[side.teamID] else { return }
        row.pointsFor += side.points
        row.pointsAgainst += opponent.points
        if side.points > opponent.points { row.wins += 1 } else { row.losses += 1 }
        records[side.teamID] = row
    }

    private enum CodingKeys: String, CodingKey {
        case teams, players, coaches, userTeamID, difficulty, leagueCalendar, calendar, day, results, records
        case injuriesEnabled, staminaEnabled, injuryLog, postseason, awards, summary, awardsHonorsApplied
        case summaryPromptDismissed, preseasonStrength, salaryIndex, salaryPenalties, nextSeasonSalaryPenalties
        case rotations, random, courtside
        case avatarNamespace, foundingYear, openingRatings, openingSkills, trainingPlans, teamCoachPlan, watchlist, seasonEndProcessed, seasonTransitionReport
        case pickOwners, tradeOffers, tradeHistory, tradePatience, tradePatienceRestoredDay, recentlyTradedDay
        case renewalNegotiations, renewalNews, renewalsProcessed, renewalsFinished
        case freeAgencyNegotiations, freeAgencyBids, freeAgencyBidAssetIDs, freeAgencyMarket, freeAgencyReport
        case freeAgencyResolved, freeAgencyReportPresented, freeAgencyNews, midLevelExceptionUsedTeamIDs
        case releasedPlayerIDs
        case draftState, draftNews, lotteryResult, customProspectIDs, scenarioID, autoHistoricalDrafts, fantasyPicks
        case historicalProspectIDs, lastRemovedProspectID
        case summerLeague
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        teams = try container.decode([Team].self, forKey: .teams)
        players = try container.decode([Player].self, forKey: .players)
        guard Set(players.map(\.id)).count == players.count,
              Set(teams.map(\.id)).count == teams.count else {
            throw DecodingError.dataCorruptedError(forKey: .players, in: container,
                                                   debugDescription: "存档包含重复的球员或球队编号")
        }
        coaches = try container.decode([Coach].self, forKey: .coaches)
        userTeamID = try container.decode(Int.self, forKey: .userTeamID)
        difficulty = try container.decodeIfPresent(LeagueDifficulty.self, forKey: .difficulty) ?? .standard
        leagueCalendar = try container.decode(LeagueCalendar.self, forKey: .leagueCalendar)
        calendar = try container.decode([[Fixture]].self, forKey: .calendar)
        day = try container.decode(Int.self, forKey: .day)
        results = try container.decode([GameResult].self, forKey: .results)
        records = try container.decode([Int: TeamRecord].self, forKey: .records)
        injuriesEnabled = try container.decodeIfPresent(Bool.self, forKey: .injuriesEnabled) ?? true
        staminaEnabled = try container.decodeIfPresent(Bool.self, forKey: .staminaEnabled) ?? true
        injuryLog = try container.decodeIfPresent([InjuryRecord].self, forKey: .injuryLog) ?? []
        postseason = try container.decodeIfPresent(Postseason.self, forKey: .postseason)
        awards = try container.decodeIfPresent(SeasonAwards.self, forKey: .awards)
        summary = try container.decodeIfPresent(SeasonSummary.self, forKey: .summary)
        avatarNamespace = try container.decodeIfPresent(UUID.self, forKey: .avatarNamespace) ?? UUID()
        foundingYear = try container.decodeIfPresent(Int.self, forKey: .foundingYear) ?? leagueCalendar.startYear
        openingRatings = try container.decodeIfPresent([Int: Int].self, forKey: .openingRatings) ?? [:]
        openingSkills = try container.decodeIfPresent([Int: PlayerSkills].self, forKey: .openingSkills) ?? [:]
        trainingPlans = try container.decodeIfPresent([Int: TrainingPlan].self, forKey: .trainingPlans) ?? [:]
        teamCoachPlan = try container.decodeIfPresent(TeamCoachPlan.self, forKey: .teamCoachPlan)
        watchlist = try container.decodeIfPresent([Int].self, forKey: .watchlist) ?? []
        pickOwners = try container.decodeIfPresent([String: Int].self, forKey: .pickOwners) ?? [:]
        tradeOffers = try container.decodeIfPresent([IncomingTradeOffer].self, forKey: .tradeOffers) ?? []
        tradeHistory = Array((try container.decodeIfPresent([TradeRecord].self, forKey: .tradeHistory) ?? []).suffix(300))
        tradePatience = try container.decodeIfPresent([Int: Int].self, forKey: .tradePatience) ?? [:]
        tradePatienceRestoredDay = try container.decodeIfPresent(Int.self, forKey: .tradePatienceRestoredDay) ?? 0
        recentlyTradedDay = try container.decodeIfPresent([Int: Int].self, forKey: .recentlyTradedDay) ?? [:]
        seasonEndProcessed = try container.decodeIfPresent(Bool.self, forKey: .seasonEndProcessed) ?? false
        summerLeague = try container.decodeIfPresent(SummerLeagueReport.self, forKey: .summerLeague)
        seasonTransitionReport = try container.decodeIfPresent(
            SeasonTransitionReport.self,
            forKey: .seasonTransitionReport
        )
        awardsHonorsApplied = try container.decodeIfPresent(Bool.self, forKey: .awardsHonorsApplied)
            ?? (awards != nil)
        summaryPromptDismissed = try container.decodeIfPresent(Bool.self, forKey: .summaryPromptDismissed) ?? false
        preseasonStrength = try container.decodeIfPresent([Int: Double].self, forKey: .preseasonStrength)
            ?? AwardCalculations.preseasonStrength(teams: teams, players: players)
        salaryIndex = try container.decodeIfPresent(Double.self, forKey: .salaryIndex) ?? 1.0
        salaryPenalties = try container.decodeIfPresent([Int: Int].self, forKey: .salaryPenalties) ?? [:]
        nextSeasonSalaryPenalties = try container.decodeIfPresent([Int: Int].self, forKey: .nextSeasonSalaryPenalties) ?? [:]
        renewalNegotiations = try container.decodeIfPresent([RenewalNegotiation].self, forKey: .renewalNegotiations) ?? []
        renewalNews = try container.decodeIfPresent(String.self, forKey: .renewalNews)
        renewalsProcessed = try container.decodeIfPresent(Bool.self, forKey: .renewalsProcessed) ?? false
        renewalsFinished = try container.decodeIfPresent(Bool.self, forKey: .renewalsFinished) ?? false
        freeAgencyNegotiations = try container.decodeIfPresent([RenewalNegotiation].self, forKey: .freeAgencyNegotiations) ?? []
        freeAgencyBids = try container.decodeIfPresent([FreeAgencyBid].self, forKey: .freeAgencyBids) ?? []
        freeAgencyBidAssetIDs = try container.decodeIfPresent([RenewalAsset].self, forKey: .freeAgencyBidAssetIDs) ?? []
        freeAgencyMarket = try container.decodeIfPresent(FreeAgencyMarket.self, forKey: .freeAgencyMarket)
        freeAgencyReport = try container.decodeIfPresent(FreeAgencyReport.self, forKey: .freeAgencyReport)
        freeAgencyResolved = try container.decodeIfPresent(Bool.self, forKey: .freeAgencyResolved) ?? false
        freeAgencyReportPresented = try container.decodeIfPresent(Bool.self, forKey: .freeAgencyReportPresented) ?? false
        freeAgencyNews = try container.decodeIfPresent(
            [FreeAgencyNewsEntry].self,
            forKey: .freeAgencyNews
        ) ?? []
        midLevelExceptionUsedTeamIDs = try container.decodeIfPresent(
            Set<Int>.self,
            forKey: .midLevelExceptionUsedTeamIDs
        ) ?? []
        releasedPlayerIDs = try container.decodeIfPresent([Int].self, forKey: .releasedPlayerIDs) ?? []
        draftState = try container.decodeIfPresent(DraftState.self, forKey: .draftState)
        historicalProspectIDs = try container.decodeIfPresent(Set<Int>.self, forKey: .historicalProspectIDs) ?? []
        lastRemovedProspectID = try container.decodeIfPresent(Int.self, forKey: .lastRemovedProspectID) ?? 0
        customProspectIDs = try container.decodeIfPresent(Set<Int>.self, forKey: .customProspectIDs) ?? []
        scenarioID = try container.decodeIfPresent(String.self, forKey: .scenarioID) ?? EraScenarioCatalog.defaultScenarioID
        fantasyPicks = try container.decodeIfPresent([FantasyPick].self, forKey: .fantasyPicks)
        autoHistoricalDrafts = try container.decodeIfPresent(Bool.self, forKey: .autoHistoricalDrafts) ?? false
        draftNews = try container.decodeIfPresent([String].self, forKey: .draftNews) ?? []
        lotteryResult = try container.decodeIfPresent(LotteryResult.self, forKey: .lotteryResult)
        rotations = try container.decode([Int: [RotationSlot]].self, forKey: .rotations)
        random = try container.decode(GameRandom.self, forKey: .random)
        courtside = try container.decodeIfPresent(CourtsideBreak.self, forKey: .courtside)
        if draftState == nil, day <= leagueCalendar.draftRound1Day {
            let prospects = DraftRules.generateProspects(
                after: players,
                startYear: previewDraftYear,
                seed: random.state
            )
            players.append(contentsOf: prospects)
            draftState = DraftState(prospectIDs: prospects.map(\.id), order: [])
        }
        if !container.contains(.historicalProspectIDs) { migrateDraftClass() }
        for team in teams where rotations[team.id] == nil || !validRotation(rotation(team.id), for: team.id) {
            rotations[team.id] = Self.autoRotation(for: roster(team.id))
        }
        if let courtside {
            let game = courtside.result
            let count = courtside.plans.count
            guard count > 0, game.fixture.day == day, game.fixture == nextFixture,
                  game.home.teamID == game.fixture.homeID, game.away.teamID == game.fixture.awayID,
                  game.home.periods.count == count, game.away.periods.count == count,
                  courtside.validStop,
                  game.playByPlay.last?.homeScore == game.home.points,
                  game.playByPlay.last?.awayScore == game.away.points else {
                throw GameError.unsupportedSave
            }
        }
    }

    public mutating func markSeasonSummaryPromptDismissed() {
        summaryPromptDismissed = true
    }

    @discardableResult
    public mutating func selectDraftProspect(_ playerID: Int) -> Bool {
        guard awaitingUserDraftPick else { return false }
        guard var state = draftState,
              let pick = state.nextPick,
              pick.teamID == userTeamID,
              let index = players.firstIndex(where: { $0.id == playerID && $0.teamID == 0 && !$0.retired }),
              state.prospectIDs.contains(playerID) else { return false }
        let years = DraftRules.contractYears(round: pick.round)
        let salary = DraftRules.salary(round: pick.round, position: pick.position, salaryIndex: salaryIndex)
        players[index].teamID = userTeamID
        players[index].draft = previewDraftYear * 100 + pick.overallPosition
        players[index].yearsLeague = 0
        players[index].pendingContract = pick.round == 1 ? PendingContract(salary: salary, years: years) : nil
        if roster(pick.teamID).count >= 5 {
            rotations[pick.teamID] = Self.autoRotation(for: roster(pick.teamID))
        }
        guard let pickIndex = state.picks.firstIndex(where: { $0.id == pick.id }) else { return false }
        state.picks[pickIndex].playerID = playerID
        draftNews.append("选秀第 \(pick.overallPosition) 顺位（第 \(pick.round) 轮）：\(team(pick.teamID)?.name ?? "球队") 选中 \(players[index].name)。")
        draftState = state
        _ = continueDraftToUserPick()
        return true
    }

    @discardableResult
    public mutating func passDraftPick() -> Bool {
        guard awaitingUserDraftPick else { return false }
        guard var state = draftState, let pick = state.nextPick, pick.teamID == userTeamID,
              let index = state.picks.firstIndex(where: { $0.id == pick.id }) else { return false }
        state.picks[index].passed = true
        draftNews.append("选秀第 \(pick.overallPosition) 顺位（第 \(pick.round) 轮）：\(team(pick.teamID)?.name ?? "球队") 放弃选秀权。")
        draftState = state
        _ = continueDraftToUserPick()
        return true
    }

    @discardableResult
    public mutating func autoResolveUserDraftPick(pass: Bool = false) -> Bool {
        guard awaitingUserDraftPick else { return false }
        guard let pick = draftState?.nextPick, pick.teamID == userTeamID else { return false }
        if pass { return passDraftPick() }
        guard let player = DraftRules.bestAvailable(
            draftProspects.filter { $0.teamID == 0 && !$0.retired },
            roster: roster(userTeamID),
            random: &random
        ) else { return passDraftPick() }
        return selectDraftProspect(player.id)
    }

    @discardableResult
    public mutating func continueDraftToUserPick() -> Bool {
        guard day == leagueCalendar.draftRound1Day || day == leagueCalendar.draftRound2Day,
              var state = draftState else { return false }
        if state.order.isEmpty {
            if lotteryResult == nil { _ = drawLottery() }
            guard let lotteryResult else { return false }
            state = draftBoard(from: state, lottery: lotteryResult)
            state.orderAnnounced = true
            draftNews.append("选秀顺位公布：前四顺位通过乐透抽签产生，其余顺位按常规赛战绩排列。")
            draftState = state
        }
        defer { discardUsedPickOffers() }
        let round = day == leagueCalendar.draftRound1Day ? 1 : 2
        while let pick = draftState?.nextPick, pick.round == round {
            if pick.teamID == userTeamID { return true }
            guard let player = DraftRules.bestAvailable(
                draftProspects.filter { $0.teamID == 0 && !$0.retired },
                roster: roster(pick.teamID),
                random: &random
            ) else {
                if var current = draftState,
                   let index = current.picks.firstIndex(where: { $0.id == pick.id }) {
                    current.picks[index].passed = true
                    draftState = current
                }
                continue
            }
            _ = applyDraftPick(playerID: player.id, pick: pick)
        }
        if var current = draftState,
           !current.picks.contains(where: { $0.round == round && $0.playerID == nil && !$0.passed }),
           !current.completedRounds.contains(round) {
            current.completedRounds.append(round)
            draftNews.append(round == 1 ? "首轮选秀完成。" : "次轮选秀完成。")
            if round == 2 { current.finished = true }
            draftState = current
            if round == 2 {
                finalizeAISecondRoundPicks()
                draftNews.append("选秀大会结束：未被选中的新秀进入自由球员市场。")
            }
        }
        return false
    }

    public mutating func prepareDraft() {
        _ = continueDraftToUserPick()
    }

    @discardableResult
    public mutating func drawLottery() -> Bool {
        guard lotteryResult == nil else { return false }
        guard let result = LotteryRules.draw(
            teams: teams,
            records: records,
            playoffTeamIDs: lotteryPlayoffTeamIDs,
            random: &random
        ) else { return false }
        lotteryResult = result
        let firstPickTeam = team(result.lotteryPicks[0])?.name ?? "球队"
        draftNews.append("乐透抽签完成：\(firstPickTeam) 获得状元签。")
        return true
    }

    @discardableResult
    public mutating func signSecondRoundPick(_ playerID: Int) -> Bool {
        guard let index = players.firstIndex(where: {
            $0.id == playerID && $0.teamID == userTeamID && !$0.retired && $0.pendingContract == nil
        }), pendingSecondRoundPlayers.contains(where: { $0.id == playerID }),
           roster(userTeamID).count <= 18 else { return false }
        let salary = SalaryRules.scaled(SalaryRules.minSalary, index: salaryIndex)
        players[index].pendingContract = PendingContract(salary: salary, years: 2)
        draftNews.append("次轮新秀 \(players[index].name) 签下两年底薪合同。")
        return true
    }

    @discardableResult
    public mutating func releaseSecondRoundPick(_ playerID: Int) -> Bool {
        guard let index = players.firstIndex(where: {
            $0.id == playerID && $0.teamID == userTeamID && !$0.retired && $0.pendingContract == nil
        }), pendingSecondRoundPlayers.contains(where: { $0.id == playerID }) else { return false }
        let name = players[index].name
        players[index].teamID = 0
        repairRotation(for: userTeamID)
        draftNews.append("次轮新秀 \(name) 放弃签约，进入自由球员市场。")
        return true
    }

    @discardableResult
    public mutating func releaseUndecidedSecondRoundPicks() -> Int {
        let ids = pendingSecondRoundPlayers.map(\.id)
        for playerID in ids { _ = releaseSecondRoundPick(playerID) }
        return ids.count
    }

    private mutating func finalizeAISecondRoundPicks() {
        guard let picks = draftState?.picks else { return }
        for pick in picks where pick.round == 2 && pick.teamID != userTeamID {
            guard let playerID = pick.playerID,
                  let index = players.firstIndex(where: { $0.id == playerID && $0.teamID == pick.teamID && !$0.retired }) else { continue }
            let committed = roster(pick.teamID).filter {
                $0.contractYears > 1 || $0.pendingContract != nil
            }.count
            if committed < 15 {
                let salary = SalaryRules.scaled(SalaryRules.minSalary, index: salaryIndex)
                players[index].pendingContract = PendingContract(salary: salary, years: 2)
            } else {
                players[index].teamID = 0
                repairRotation(for: pick.teamID)
            }
        }
    }

    private mutating func applyDraftPick(playerID: Int, pick: DraftPick) -> Bool {
        guard var state = draftState,
              let playerIndex = players.firstIndex(where: { $0.id == playerID && $0.teamID == 0 && !$0.retired }),
              let pickIndex = state.picks.firstIndex(where: { $0.id == pick.id }) else { return false }
        let years = DraftRules.contractYears(round: pick.round)
        let salary = DraftRules.salary(round: pick.round, position: pick.position, salaryIndex: salaryIndex)
        players[playerIndex].teamID = pick.teamID
        players[playerIndex].draft = previewDraftYear * 100 + pick.overallPosition
        players[playerIndex].yearsLeague = 0
        players[playerIndex].pendingContract = pick.round == 1 ? PendingContract(salary: salary, years: years) : nil
        state.picks[pickIndex].playerID = playerID
        draftState = state
        if pick.teamID != userTeamID, roster(pick.teamID).count >= 5 {
            rotations[pick.teamID] = Self.autoRotation(for: roster(pick.teamID))
        }
        return true
    }

}
