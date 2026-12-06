import Foundation

public struct DayReport: Sendable {
    public let day: Int
    public let date: Date
    public let results: [GameResult]
    public let userResult: GameResult?
    public let userInjuries: [InjuryRecord]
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

public enum AdvanceSpan: Sendable {
    case day
    case week
    case month
    case playoffRound
    case postseason
}

public enum SeasonPhase: Sendable, Equatable {
    case regularSeason
    case playIn
    case playoffs
    case renewals
    case draft
    case freeAgency
    case complete
}

public struct SeasonKeyDate: Identifiable, Equatable, Sendable {
    public enum Kind: String, CaseIterable, Equatable, Sendable {
        case playIn
        case playoffs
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
    public let teams: [Team]
    public internal(set) var players: [Player]
    public let coaches: [Coach]
    public let userTeamID: Int
    public let leagueCalendar: LeagueCalendar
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
    public internal(set) var awardsHonorsApplied = false
    public private(set) var summaryPromptDismissed = false
    public private(set) var preseasonStrength: [Int: Double]
    public internal(set) var salaryIndex: Double
    public internal(set) var salaryPenalties: [Int: Int]
    private var rotations: [Int: [RotationSlot]]
    private var random: GameRandom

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
        players = initialPlayers
        coaches = roster.coaches
        self.userTeamID = userTeamID
        preseasonStrength = AwardCalculations.preseasonStrength(teams: roster.teams, players: initialPlayers)
        leagueCalendar = LeagueCalendar(startYear: startYear)
        calendar = SeasonSchedule.makeCalendar(teams: roster.teams, leagueCalendar: leagueCalendar, seed: seed)
        records = Dictionary(uniqueKeysWithValues: ids.map { ($0, TeamRecord(teamID: $0)) })
        salaryIndex = 1.0
        salaryPenalties = [:]
        let healthySquads = Dictionary(grouping: initialPlayers.filter { $0.injuryState == 0 }, by: \.teamID)
        rotations = Dictionary(uniqueKeysWithValues: roster.teams.map {
            ($0.id, Self.autoRotation(for: healthySquads[$0.id, default: []]))
        })
        random = GameRandom(state: seed)
    }

    init(rollingOver previous: Season) {
        var previousRandom = previous.random
        let scheduleSeed = previousRandom.next()
        let growthRate = Double(300 + Int(previousRandom.next() % 501)) / 10_000
        let nextSalaryIndex = previous.salaryIndex * (1 + growthRate)

        var nextPlayers = previous.players
        for index in nextPlayers.indices {
            nextPlayers[index].age += 1
            nextPlayers[index].yearsLeague += 1
            nextPlayers[index].contractYears = max(0, nextPlayers[index].contractYears - 1)
            nextPlayers[index].energy = 99
        }
        var nextCoaches = previous.coaches
        for index in nextCoaches.indices {
            nextCoaches[index].age += 1
            nextCoaches[index].contractYears = max(0, nextCoaches[index].contractYears - 1)
        }

        let nextLeagueCalendar = LeagueCalendar(startYear: previous.leagueCalendar.startYear + 1)
        let healthySquads = Dictionary(grouping: nextPlayers.filter { $0.injuryState == 0 }, by: \.teamID)
        var nextRotations = Dictionary(uniqueKeysWithValues: previous.teams.map {
            ($0.id, Self.autoRotation(for: healthySquads[$0.id, default: []]))
        })
        let userRotation = previous.rotation(previous.userTeamID)
        if previous.validRotation(userRotation, for: previous.userTeamID) {
            nextRotations[previous.userTeamID] = userRotation
        }

        teams = previous.teams
        players = nextPlayers
        coaches = nextCoaches
        userTeamID = previous.userTeamID
        preseasonStrength = AwardCalculations.preseasonStrength(teams: previous.teams, players: nextPlayers)
        leagueCalendar = nextLeagueCalendar
        calendar = SeasonSchedule.makeCalendar(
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
        injuryLog = []
        salaryIndex = nextSalaryIndex
        salaryPenalties = previous.salaryPenalties
        rotations = nextRotations
        random = GameRandom(state: scheduleSeed)
    }

    public var nextFixture: Fixture? { upcoming(limit: 1).first }
    public var userResults: [GameResult] { results.filter { $0.fixture.includes(userTeamID) } }
    public var freeAgents: [Player] { players.filter { $0.teamID == 0 } }
    public var currentDate: Date { leagueCalendar.date(of: min(day, yearLastDay)) }
    public var lastDay: Int { calendar.count - 1 }
    public var yearLastDay: Int { leagueCalendar.nextOpeningDay - 1 }
    public var phase: SeasonPhase {
        let calendar = leagueCalendar
        if day >= calendar.nextOpeningDay { return .complete }
        if day >= calendar.freeAgencyDay { return .freeAgency }
        if day >= calendar.draftRound1Day { return .draft }
        if day >= calendar.renewalsDay { return .renewals }
        if day >= calendar.playoffsStartDay { return .playoffs }
        if day > calendar.regularSeasonLastDay { return .playIn }
        return .regularSeason
    }
    public var phaseTitle: String {
        switch phase {
        case .regularSeason: return "常规赛"
        case .playIn: return "附加赛"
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
            SeasonKeyDate(kind: .renewals, day: leagueCalendar.renewalsDay, title: "续约"),
            SeasonKeyDate(kind: .draftRound1, day: leagueCalendar.draftRound1Day, title: "选秀首轮"),
            SeasonKeyDate(kind: .draftRound2, day: leagueCalendar.draftRound2Day, title: "选秀次轮"),
            SeasonKeyDate(kind: .freeAgency, day: leagueCalendar.freeAgencyDay, title: "自由市场"),
            SeasonKeyDate(kind: .newSeason, day: leagueCalendar.nextOpeningDay, title: "新赛季")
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
        return players.filter { $0.teamID == id }
    }
    public func coach(of teamID: Int) -> Coach? {
        guard team(teamID) != nil else { return nil }
        return coaches.first { $0.teamID == teamID }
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
        guard day < leagueCalendar.renewalsDay else { return nil }
        let target: Int
        switch span {
        case .day:
            target = day
        case .week:
            guard day <= lastDay else { return nil }
            target = min(lastDay, day + 6)
        case .month:
            guard day <= lastDay else { return nil }
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = TimeZone(secondsFromGMT: 0)!
            let currentDate = leagueCalendar.date(of: day)
            let nextMonth = utc.date(byAdding: .month, value: 1, to: currentDate) ?? currentDate
            let monthEnd = utc.date(byAdding: .day, value: -1, to: nextMonth) ?? currentDate
            target = min(lastDay, leagueCalendar.day(of: monthEnd))
        case .playoffRound:
            let nextStart = [
                leagueCalendar.playoffsStartDay + PostseasonRound.firstRound.dayOffset,
                leagueCalendar.playoffsStartDay + PostseasonRound.secondRound.dayOffset,
                leagueCalendar.playoffsStartDay + PostseasonRound.conferenceFinals.dayOffset,
                leagueCalendar.playoffsStartDay + PostseasonRound.finals.dayOffset,
                leagueCalendar.renewalsDay
            ].first { $0 > day } ?? leagueCalendar.renewalsDay
            target = nextStart - 1
        case .postseason:
            target = leagueCalendar.renewalsDay - 1
        }
        return max(day, target)
    }

    public func conferenceRank(of teamID: Int) -> Int {
        guard let conference = team(teamID)?.conference else { return 0 }
        return (standings(conference).firstIndex { $0.teamID == teamID } ?? -1) + 1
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
        guard let index = players.firstIndex(where: { $0.id == id }) else {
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

        player.name = edit.name
        player.englishName = edit.englishName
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
            let games = outcomes.filter { outcome in
                let opponentID: Int
                if outcome.homeTeamID == teamID {
                    opponentID = outcome.awayTeamID
                } else if outcome.awayTeamID == teamID {
                    opponentID = outcome.homeTeamID
                } else {
                    return false
                }
                guard let opponent = teamsByID[opponentID] else { return false }
                return opponentMatches(opponent)
            }
            guard !games.isEmpty else { return 0 }
            return Double(games.filter { $0.winnerID == teamID }.count) / Double(games.count)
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

    public mutating func setRotation(_ slots: [RotationSlot], for teamID: Int) throws {
        guard validRotation(slots, for: teamID) else { throw GameError.invalidRotation }
        rotations[teamID] = slots
    }

    @discardableResult
    public mutating func simulate(through targetDay: Int) throws -> GameResult? {
        guard day <= yearLastDay, targetDay >= day, targetDay <= yearLastDay else {
            throw GameError.seasonFinished
        }
        createPostseasonIfNeeded()
        let startingDay = day
        var userResult: GameResult?
        while day <= targetDay {
            if day > startingDay && keyDates.contains(where: { $0.day == day }) { break }
            let report = try simulateNextDay()
            if let result = report.userResult { userResult = result }
        }
        return userResult
    }

    public mutating func simulateNextDay() throws -> DayReport {
        guard day <= yearLastDay else { throw GameError.seasonFinished }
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
        let simulatedDay = day
        let previousInjuryCount = injuryLog.count
        var dayResults: [GameResult] = []
        var postseasonDayResults: [GameResult] = []
        let fixtures = day <= lastDay
            ? calendar[day]
            : postseasonFixtures(on: day).map(\.fixture)
        if fixtures.contains(where: { $0.includes(userTeamID) }), !lineupComplete(userTeamID) {
            throw GameError.incompleteLineup
        }
        if !fixtures.isEmpty {
            rebuildAIRotations()
            let indexed = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0) })
            for fixture in fixtures {
                let home = effectiveRotation(for: fixture.homeID).compactMap { slot in
                    indexed[slot.playerID].map { Participant(player: $0, slot: slot) }
                }
                let away = effectiveRotation(for: fixture.awayID).compactMap { slot in
                    indexed[slot.playerID].map { Participant(player: $0, slot: slot) }
                }
                let result = MatchEngine.play(fixture, home: home, away: away, random: &random)
                dayResults.append(result)
                if simulatedDay <= lastDay {
                    results.append(result)
                    record(result.home, opponent: result.away)
                    record(result.away, opponent: result.home)
                } else {
                    postseasonDayResults.append(result)
                }
            }
        }
        processConditions(afterDay: simulatedDay, results: dayResults)
        if !postseasonDayResults.isEmpty, var postseason {
            postseason.append(postseasonDayResults)
            postseason.prepareAvailableSeries(
                calendar: leagueCalendar,
                records: records,
                outcomes: regularSeasonOutcomes
            )
            self.postseason = postseason
        }
        finalizeAwardsIfNeeded()
        let userInjuries = injuryLog.dropFirst(previousInjuryCount).filter { $0.teamID == userTeamID }
        let report = DayReport(
            day: simulatedDay,
            date: leagueCalendar.date(of: simulatedDay),
            results: dayResults,
            userResult: dayResults.first { $0.fixture.includes(userTeamID) },
            userInjuries: Array(userInjuries),
            userRecord: records[userTeamID] ?? TeamRecord(teamID: userTeamID),
            conferenceRank: conferenceRank(of: userTeamID)
        )
        day += 1
        createPostseasonIfNeeded()
        return report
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
        for team in teams where team.id != userTeamID {
            let healthyPlayers = roster(team.id).filter { $0.injuryState == 0 }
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
            for player in players where player.teamID > 0 && player.injuryState == 0 {
                healthyCounts[player.teamID, default: 0] += 1
            }
        }

        for index in players.indices where players[index].teamID > 0 {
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
                    let injuryCheck = Self.randomInt(0...injuryCheckMaximum, random: &random) < 5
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

    private static func randomInt(_ range: ClosedRange<Int>, random: inout GameRandom) -> Int {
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
        case teams, players, coaches, userTeamID, leagueCalendar, calendar, day, results, records
        case injuriesEnabled, staminaEnabled, injuryLog, postseason, awards, summary, awardsHonorsApplied
        case summaryPromptDismissed, preseasonStrength, salaryIndex, salaryPenalties, rotations, random
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        teams = try container.decode([Team].self, forKey: .teams)
        players = try container.decode([Player].self, forKey: .players)
        coaches = try container.decode([Coach].self, forKey: .coaches)
        userTeamID = try container.decode(Int.self, forKey: .userTeamID)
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
        awardsHonorsApplied = try container.decodeIfPresent(Bool.self, forKey: .awardsHonorsApplied)
            ?? (awards != nil)
        summaryPromptDismissed = try container.decodeIfPresent(Bool.self, forKey: .summaryPromptDismissed) ?? false
        preseasonStrength = try container.decodeIfPresent([Int: Double].self, forKey: .preseasonStrength)
            ?? AwardCalculations.preseasonStrength(teams: teams, players: players)
        salaryIndex = try container.decodeIfPresent(Double.self, forKey: .salaryIndex) ?? 1.0
        salaryPenalties = try container.decodeIfPresent([Int: Int].self, forKey: .salaryPenalties) ?? [:]
        rotations = try container.decode([Int: [RotationSlot]].self, forKey: .rotations)
        random = try container.decode(GameRandom.self, forKey: .random)
        for team in teams where rotations[team.id] == nil || !validRotation(rotation(team.id), for: team.id) {
            rotations[team.id] = Self.autoRotation(for: roster(team.id))
        }
    }

    public mutating func markSeasonSummaryPromptDismissed() {
        summaryPromptDismissed = true
    }

    public func evaluate(_ offer: TradeOffer) throws -> TradeEvaluation {
        guard offer.partnerID != userTeamID, team(offer.partnerID) != nil,
              !offer.outgoingIDs.isEmpty, !offer.incomingIDs.isEmpty else { throw GameError.invalidTrade }
        let ours = roster(userTeamID), theirs = roster(offer.partnerID)
        let outgoing = ours.filter { offer.outgoingIDs.contains($0.id) }
        let incoming = theirs.filter { offer.incomingIDs.contains($0.id) }
        guard outgoing.count == offer.outgoingIDs.count, incoming.count == offer.incomingIDs.count,
              !outgoing.isEmpty, !incoming.isEmpty else { throw GameError.invalidTrade }

        let outgoingSalary = outgoing.reduce(0) { $0 + $1.salary }
        let incomingSalary = incoming.reduce(0) { $0 + $1.salary }
        let userPayrollAfter = payroll(userTeamID) - outgoingSalary + incomingSalary
        let partnerPayrollAfter = payroll(offer.partnerID) - incomingSalary + outgoingSalary
        let userSalaryMatches = userPayrollAfter <= salaryCap
            || Double(incomingSalary) <= Double(outgoingSalary) * SalaryRules.tradeOverCapRatio
        let partnerSalaryMatches = partnerPayrollAfter <= salaryCap
            || Double(outgoingSalary) <= Double(incomingSalary) * SalaryRules.tradeOverCapRatio
        let salaryMatches = userSalaryMatches && partnerSalaryMatches

        let userName = team(userTeamID)?.name ?? "\(userTeamID)"
        let partnerName = team(offer.partnerID)?.name ?? "\(offer.partnerID)"
        let userRosterAfter = ours.count - outgoing.count + incoming.count
        let partnerRosterAfter = theirs.count - incoming.count + outgoing.count
        let userRosterProblem: String?
        if userRosterAfter > SalaryRules.rosterMax && incoming.count > outgoing.count {
            userRosterProblem = "\(userName) 交易后超过 18 人"
        } else if userRosterAfter < SalaryRules.rosterMin && incoming.count < outgoing.count {
            userRosterProblem = "\(userName) 交易后不足 13 人"
        } else {
            userRosterProblem = nil
        }
        let partnerRosterProblem: String?
        if partnerRosterAfter > SalaryRules.rosterMax && outgoing.count > incoming.count {
            partnerRosterProblem = "\(partnerName) 交易后超过 18 人"
        } else if partnerRosterAfter < SalaryRules.rosterMin && outgoing.count < incoming.count {
            partnerRosterProblem = "\(partnerName) 交易后不足 13 人"
        } else {
            partnerRosterProblem = nil
        }

        let problem: String?
        let failure: GameError?
        if !userSalaryMatches {
            problem = "\(userName) 交易后超帽，收进薪金不能超过送出的 110%"
            failure = .salaryMismatch
        } else if !partnerSalaryMatches {
            problem = "\(partnerName) 交易后超帽，收进薪金不能超过送出的 110%"
            failure = .salaryMismatch
        } else if let userRosterProblem {
            problem = userRosterProblem
            failure = .rosterLimit
        } else if let partnerRosterProblem {
            problem = partnerRosterProblem
            failure = .rosterLimit
        } else {
            problem = nil
            failure = nil
        }
        return TradeEvaluation(
            outgoing: outgoing,
            incoming: incoming,
            salaryMatches: salaryMatches,
            problem: problem,
            failure: failure
        )
    }

    @discardableResult
    public mutating func submit(_ offer: TradeOffer) throws -> Bool {
        let evaluation = try evaluate(offer)
        if let failure = evaluation.failure { throw failure }
        var quote = GameRandom(state: UInt64(day + offer.partnerID * 99) ^ 0x137C7)
        for id in offer.outgoingIDs.sorted() + [0] + offer.incomingIDs.sorted() {
            quote.state = quote.next() ^ UInt64(id)
        }
        guard quote.unit() < Double(evaluation.acceptance) / 100 else { return false }
        for i in players.indices {
            if offer.outgoingIDs.contains(players[i].id) {
                players[i].teamID = offer.partnerID
            } else if offer.incomingIDs.contains(players[i].id) {
                players[i].teamID = userTeamID
            }
        }
        for id in [userTeamID, offer.partnerID] where !validRotation(rotation(id), for: id) {
            let slots = Self.autoRotation(for: roster(id))
            try setRotation(slots, for: id)
        }
        return true
    }
}

public struct TradeOffer: Sendable {
    public let partnerID: Int
    public let outgoingIDs: Set<Int>
    public let incomingIDs: Set<Int>

    public init(partnerID: Int, outgoingIDs: Set<Int>, incomingIDs: Set<Int>) {
        self.partnerID = partnerID
        self.outgoingIDs = outgoingIDs
        self.incomingIDs = incomingIDs
    }
}

public struct TradeEvaluation: Sendable {
    public let outgoingSalary: Int
    public let incomingSalary: Int
    public let salaryMatches: Bool
    public let problem: String?
    public let acceptance: Int
    let failure: GameError?

    public var netSalary: Int { incomingSalary - outgoingSalary }

    init(
        outgoing: [Player],
        incoming: [Player],
        salaryMatches: Bool,
        problem: String?,
        failure: GameError?
    ) {
        outgoingSalary = outgoing.reduce(0) { $0 + $1.salary }
        incomingSalary = incoming.reduce(0) { $0 + $1.salary }
        self.salaryMatches = salaryMatches
        self.problem = problem
        self.failure = failure
        func value(_ players: [Player]) -> Double {
            players.reduce(0) { total, player in
                total + pow(Double(max(0, player.rating - 55)), 1.25)
                    + Double(max(0, 30 - player.age)) * 1.3 - Double(player.salary) / 7_000_000
            }
        }
        acceptance = problem == nil
            ? min(98, max(2, Int((50 + (value(outgoing) - value(incoming)) * 1.25).rounded())))
            : 0
    }
}
