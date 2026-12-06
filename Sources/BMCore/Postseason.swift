import Foundation

public enum PostseasonRound: String, Codable, CaseIterable, Sendable {
    case firstRound
    case secondRound
    case conferenceFinals
    case finals

    public var title: String {
        switch self {
        case .firstRound: return "首轮"
        case .secondRound: return "半决赛"
        case .conferenceFinals: return "分区决赛"
        case .finals: return "总决赛"
        }
    }

    public var dayOffset: Int {
        switch self {
        case .firstRound: return 0
        case .secondRound: return 14
        case .conferenceFinals: return 28
        case .finals: return 44
        }
    }

    public func label(conference: Conference?, gameNumber: Int) -> String {
        guard self == .finals else {
            let side = conference == .east ? "东部" : "西部"
            let roundName: String
            switch self {
            case .firstRound: roundName = "首轮"
            case .secondRound: roundName = "半决赛"
            case .conferenceFinals: roundName = "分区决赛"
            case .finals: roundName = "总决赛"
            }
            return "\(side)\(roundName) 第 \(gameNumber) 场"
        }
        return "总决赛 第 \(gameNumber) 场"
    }
}

public enum PlayInMatchup: String, Codable, Sendable {
    case seventhEighth
    case ninthTenth
    case eighthSeed

    fileprivate var label: String {
        switch self {
        case .seventhEighth: return "附加赛 7 打 8"
        case .ninthTenth: return "附加赛 9 打 10"
        case .eighthSeed: return "附加赛 8 号种子赛"
        }
    }

    fileprivate var idComponent: Int {
        switch self {
        case .seventhEighth: return 1
        case .ninthTenth: return 2
        case .eighthSeed: return 3
        }
    }
}

public struct PlayInFixture: Codable, Equatable, Identifiable, Sendable {
    public let conference: Conference
    public let matchup: PlayInMatchup
    public let fixture: Fixture

    public var id: Int { fixture.id }
}

public struct PostseasonGame: Equatable, Identifiable, Sendable {
    public let fixture: Fixture
    public let result: GameResult?
    public let label: String
    public let gameNumber: Int
    public let seriesID: String?

    public var id: Int { fixture.id }
}

public struct PostseasonSeries: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let round: PostseasonRound
    public let conference: Conference?
    public let slot: Int
    public let higherSeed: Int
    public let higherSeedTeamID: Int
    public let lowerSeed: Int
    public let lowerSeedTeamID: Int
}

public struct PostseasonSeriesView: Equatable, Identifiable, Sendable {
    public let series: PostseasonSeries
    public let higherSeedWins: Int
    public let lowerSeedWins: Int
    public let winnerID: Int?
    public let games: [PostseasonGame]

    public var id: String { series.id }
    public var isComplete: Bool { winnerID != nil }
    public var score: String { "\(higherSeedWins)–\(lowerSeedWins)" }
    public var status: String {
        if isComplete { return "系列赛结束" }
        if higherSeedWins == 0 && lowerSeedWins == 0 { return "尚未开赛" }
        return "进行中"
    }

    public func wins(for teamID: Int) -> Int {
        if teamID == series.higherSeedTeamID { return higherSeedWins }
        if teamID == series.lowerSeedTeamID { return lowerSeedWins }
        return 0
    }
}

public enum PostseasonTeamStatus: Equatable, Sendable {
    case notStarted
    case directlyQualified(seed: Int)
    case playIn(seed: Int)
    case qualified(seed: Int)
    case missedPlayoffs
    case eliminated
    case champion

    public var isAliveInPlayoffs: Bool {
        switch self {
        case .directlyQualified(_), .qualified(_): return true
        case .notStarted, .playIn, .missedPlayoffs, .eliminated, .champion: return false
        }
    }
}

public struct Postseason: Codable, Equatable, Sendable {
    public let eastRankings: [Int]
    public let westRankings: [Int]
    public private(set) var playInFixtures: [PlayInFixture]
    public private(set) var series: [PostseasonSeries]
    public private(set) var results: [GameResult]
    public private(set) var championID: Int?
    private let startYear: Int

    public init(
        leagueCalendar: LeagueCalendar,
        eastStandings: [TeamRecord],
        westStandings: [TeamRecord]
    ) {
        startYear = leagueCalendar.startYear
        eastRankings = eastStandings.map(\.teamID)
        westRankings = westStandings.map(\.teamID)
        playInFixtures = []
        series = []
        results = []
        championID = nil

        for conference: Conference in [.east, .west] {
            let rankings = conference == .east ? eastRankings : westRankings
            guard rankings.count >= 10 else { continue }
            let conferenceOffset = conference == .east ? 0 : 1
            let day = leagueCalendar.playIn.lowerBound + conferenceOffset
            appendPlayInFixture(
                conference: conference,
                matchup: .seventhEighth,
                homeID: rankings[6],
                awayID: rankings[7],
                day: day,
                calendar: leagueCalendar
            )
            appendPlayInFixture(
                conference: conference,
                matchup: .ninthTenth,
                homeID: rankings[8],
                awayID: rankings[9],
                day: day,
                calendar: leagueCalendar
            )
        }
    }

    public func rankings(in conference: Conference) -> [Int] {
        conference == .east ? eastRankings : westRankings
    }

    public func initialSeed(of teamID: Int) -> Int? {
        for conference: Conference in [.east, .west] {
            if let index = rankings(in: conference).firstIndex(of: teamID) { return index + 1 }
        }
        return nil
    }

    public func playoffSeed(of teamID: Int) -> Int? {
        guard let seed = initialSeed(of: teamID) else { return nil }
        if seed <= 6 { return seed }
        guard let conference = conference(of: teamID) else { return nil }
        if let winner = result(for: conference, matchup: .seventhEighth)?.winnerID, winner == teamID {
            return 7
        }
        if let winner = result(for: conference, matchup: .eighthSeed)?.winnerID, winner == teamID {
            return 8
        }
        return nil
    }

    public func conference(of teamID: Int) -> Conference? {
        if eastRankings.contains(teamID) { return .east }
        if westRankings.contains(teamID) { return .west }
        return nil
    }

    public func games(forPlayIn conference: Conference? = nil, calendar: LeagueCalendar) -> [PostseasonGame] {
        playInFixtures
            .filter { conference == nil || $0.conference == conference }
            .sorted {
                if $0.fixture.day != $1.fixture.day { return $0.fixture.day < $1.fixture.day }
                return $0.fixture.id < $1.fixture.id
            }
            .map { game in
                PostseasonGame(
                    fixture: game.fixture,
                    result: result(for: game.fixture.id),
                    label: "\(game.conference == .east ? "东部" : "西部")\(game.matchup.label)",
                    gameNumber: 1,
                    seriesID: nil
                )
            }
    }

    public func seriesViews(
        round: PostseasonRound,
        conference: Conference? = nil,
        calendar: LeagueCalendar
    ) -> [PostseasonSeriesView] {
        series
            .filter { $0.round == round && (conference == nil || $0.conference == conference) }
            .sorted { $0.slot < $1.slot }
            .map { seriesView($0, calendar: calendar) }
    }

    public func allSeriesViews(calendar: LeagueCalendar) -> [PostseasonSeriesView] {
        series
            .sorted {
                if $0.round != $1.round { return $0.round.rawValue < $1.round.rawValue }
                if $0.conference != $1.conference {
                    return conferenceOrder($0.conference) < conferenceOrder($1.conference)
                }
                return $0.slot < $1.slot
            }
            .map { seriesView($0, calendar: calendar) }
    }

    public func currentSeries(for teamID: Int, calendar: LeagueCalendar) -> PostseasonSeriesView? {
        allSeriesViews(calendar: calendar).first {
            !$0.isComplete
                && ($0.series.higherSeedTeamID == teamID || $0.series.lowerSeedTeamID == teamID)
        }
    }

    public func fixtures(on day: Int, calendar: LeagueCalendar) -> [PostseasonGame] {
        var games = games(forPlayIn: nil, calendar: calendar).filter {
            $0.fixture.day == day && $0.result == nil
        }
        for series in series where seriesWinner(series, calendar: calendar) == nil {
            let played = seriesResults(series, calendar: calendar).count
            let gameNumber = played + 1
            guard gameNumber <= 7,
                  day == Self.roundStartDay(series.round, calendar: calendar) + 2 * (gameNumber - 1),
                  let game = seriesGame(series, number: gameNumber, calendar: calendar) else { continue }
            games.append(game)
        }
        return games.sorted { $0.fixture.id < $1.fixture.id }
    }

    public func roundLabel(for fixture: Fixture, calendar: LeagueCalendar) -> String? {
        if let playIn = playInFixtures.first(where: { $0.fixture.id == fixture.id }) {
            return "\(playIn.conference == .east ? "东部" : "西部")\(playIn.matchup.label)"
        }
        for series in series {
            for gameNumber in 1...7 {
                guard let game = seriesGame(series, number: gameNumber, calendar: calendar),
                      game.fixture.id == fixture.id else { continue }
                return game.label
            }
        }
        return nil
    }

    public func status(for teamID: Int, day: Int, calendar: LeagueCalendar) -> PostseasonTeamStatus {
        guard let seed = initialSeed(of: teamID) else { return .notStarted }
        if championID == teamID { return .champion }
        if seed > 10 { return .missedPlayoffs }

        if allSeriesViews(calendar: calendar).contains(where: {
            $0.isComplete
                && ($0.series.higherSeedTeamID == teamID || $0.series.lowerSeedTeamID == teamID)
                && $0.winnerID != teamID
        }) {
            return .eliminated
        }

        if seed <= 6 {
            let roundOneExists = series.contains { $0.round == .firstRound }
            return roundOneExists ? .qualified(seed: seed) : .directlyQualified(seed: seed)
        }

        guard let conference = conference(of: teamID) else { return .notStarted }
        if seed == 7 || seed == 8 {
            if let seventhEighthResult = result(for: conference, matchup: .seventhEighth) {
                if seventhEighthResult.winnerID == teamID { return .qualified(seed: 7) }
                if let challenge = result(for: conference, matchup: .eighthSeed) {
                    return challenge.winnerID == teamID ? .qualified(seed: 8) : .eliminated
                }
            }
            return .playIn(seed: seed)
        }

        if let ninthTenthResult = result(for: conference, matchup: .ninthTenth) {
            if ninthTenthResult.winnerID != teamID { return .eliminated }
            if let challenge = result(for: conference, matchup: .eighthSeed) {
                return challenge.winnerID == teamID ? .qualified(seed: 8) : .eliminated
            }
        }
        return .playIn(seed: seed)
    }

    public func isAliveInPlayoffs(_ teamID: Int, day: Int, calendar: LeagueCalendar) -> Bool {
        status(for: teamID, day: day, calendar: calendar).isAliveInPlayoffs
    }

    public mutating func append(_ newResults: [GameResult]) {
        let existing = Set(results.map(\.id))
        results.append(contentsOf: newResults.filter { !existing.contains($0.id) })
    }

    public mutating func prepareAvailableSeries(
        calendar: LeagueCalendar,
        records: [Int: TeamRecord],
        outcomes: [StandingsGameOutcome]
    ) {
        createEighthSeedGamesIfReady(calendar: calendar)
        guard playInFixtures.count == 6,
              playInFixtures.allSatisfy({ result(for: $0.fixture.id) != nil }) else { return }

        createFirstRoundIfNeeded(calendar: calendar)
        createSecondRoundIfReady(calendar: calendar)
        createConferenceFinalsIfReady(calendar: calendar)
        createFinalsIfReady(calendar: calendar, records: records, outcomes: outcomes)

        if let finals = series.first(where: { $0.round == .finals }),
           let winner = seriesWinner(finals, calendar: calendar) {
            championID = winner
        }
    }

    private func result(for fixtureID: Int) -> GameResult? {
        results.first { $0.fixture.id == fixtureID }
    }

    private func result(for conference: Conference, matchup: PlayInMatchup) -> GameResult? {
        guard let fixture = playInFixtures.first(where: {
            $0.conference == conference && $0.matchup == matchup
        }) else { return nil }
        return result(for: fixture.fixture.id)
    }

    private mutating func appendPlayInFixture(
        conference: Conference,
        matchup: PlayInMatchup,
        homeID: Int,
        awayID: Int,
        day: Int,
        calendar: LeagueCalendar
    ) {
        guard !playInFixtures.contains(where: { $0.conference == conference && $0.matchup == matchup }) else {
            return
        }
        let fixture = Fixture(
            id: Self.playInFixtureID(startYear: startYear, conference: conference, matchup: matchup),
            day: day,
            homeID: homeID,
            awayID: awayID,
            date: calendar.date(of: day)
        )
        playInFixtures.append(PlayInFixture(conference: conference, matchup: matchup, fixture: fixture))
    }

    private mutating func createEighthSeedGamesIfReady(calendar: LeagueCalendar) {
        for conference: Conference in [.east, .west] where !playInFixtures.contains(where: {
            $0.conference == conference && $0.matchup == .eighthSeed
        }) {
            guard let seventhEighth = result(for: conference, matchup: .seventhEighth),
                  let ninthTenth = result(for: conference, matchup: .ninthTenth) else { continue }
            let loser = seventhEighth.home.teamID == seventhEighth.winnerID
                ? seventhEighth.away.teamID : seventhEighth.home.teamID
            appendPlayInFixture(
                conference: conference,
                matchup: .eighthSeed,
                homeID: loser,
                awayID: ninthTenth.winnerID,
                day: calendar.playIn.upperBound,
                calendar: calendar
            )
        }
    }

    private mutating func createFirstRoundIfNeeded(calendar: LeagueCalendar) {
        guard !series.contains(where: { $0.round == .firstRound }) else { return }
        for conference: Conference in [.east, .west] {
            let seeds = qualifiedSeeds(in: conference)
            guard seeds.count == 8 else { continue }
            let pairings = [(1, 8), (4, 5), (3, 6), (2, 7)]
            for (slot, pairing) in pairings.enumerated() {
                guard let higher = seeds.first(where: { $0.seed == pairing.0 }),
                      let lower = seeds.first(where: { $0.seed == pairing.1 }) else { continue }
                appendSeries(
                    round: .firstRound,
                    conference: conference,
                    slot: slot,
                    first: higher,
                    second: lower
                )
            }
        }
        _ = calendar
    }

    private mutating func createSecondRoundIfReady(calendar: LeagueCalendar) {
        for conference: Conference in [.east, .west] {
            let firstRound = series.filter { $0.round == .firstRound && $0.conference == conference }
            for (slot, feeders) in [[0, 1], [2, 3]].enumerated() {
                let feederSeries = feeders.compactMap { number in firstRound.first { $0.slot == number } }
                guard feederSeries.count == 2,
                      let firstWinner = seriesWinner(feederSeries[0], calendar: calendar),
                      let secondWinner = seriesWinner(feederSeries[1], calendar: calendar),
                      !series.contains(where: { $0.round == .secondRound && $0.conference == conference && $0.slot == slot }),
                      let first = seedEntry(for: firstWinner, in: feederSeries[0]),
                      let second = seedEntry(for: secondWinner, in: feederSeries[1]) else { continue }
                appendSeries(round: .secondRound, conference: conference, slot: slot, first: first, second: second)
            }
        }
    }

    private mutating func createConferenceFinalsIfReady(calendar: LeagueCalendar) {
        for conference: Conference in [.east, .west] {
            let secondRound = series.filter { $0.round == .secondRound && $0.conference == conference }
            guard secondRound.count == 2,
                  let firstWinner = seriesWinner(secondRound[0], calendar: calendar),
                  let secondWinner = seriesWinner(secondRound[1], calendar: calendar),
                  !series.contains(where: { $0.round == .conferenceFinals && $0.conference == conference }),
                  let first = seedEntry(for: firstWinner, in: secondRound[0]),
                  let second = seedEntry(for: secondWinner, in: secondRound[1]) else { continue }
            appendSeries(round: .conferenceFinals, conference: conference, slot: 0, first: first, second: second)
        }
    }

    private mutating func createFinalsIfReady(
        calendar: LeagueCalendar,
        records: [Int: TeamRecord],
        outcomes: [StandingsGameOutcome]
    ) {
        guard !series.contains(where: { $0.round == .finals }) else { return }
        let east = series.first { $0.round == .conferenceFinals && $0.conference == .east }
        let west = series.first { $0.round == .conferenceFinals && $0.conference == .west }
        guard let east, let west,
              let eastChampion = seriesWinner(east, calendar: calendar),
              let westChampion = seriesWinner(west, calendar: calendar),
              let eastEntry = seedEntry(for: eastChampion, in: east),
              let westEntry = seedEntry(for: westChampion, in: west) else { return }
        let firstIsHigher = Self.isBetterFinalsSeed(
            eastEntry.teamID,
            than: westEntry.teamID,
            records: records,
            outcomes: outcomes
        )
        appendSeries(
            round: .finals,
            conference: nil,
            slot: 0,
            first: firstIsHigher ? eastEntry : westEntry,
            second: firstIsHigher ? westEntry : eastEntry
        )
    }

    private mutating func appendSeries(
        round: PostseasonRound,
        conference: Conference?,
        slot: Int,
        first: (seed: Int, teamID: Int),
        second: (seed: Int, teamID: Int)
    ) {
        guard !series.contains(where: {
            $0.round == round && $0.conference == conference && $0.slot == slot
        }) else { return }
        let firstIsHigher = round == .finals
            ? true
            : first.seed <= second.seed
        let higher = firstIsHigher ? first : second
        let lower = firstIsHigher ? second : first
        let seriesID = "\(startYear)-\(round.rawValue)-\(conference?.rawValue ?? "finals")-\(slot)"
        series.append(PostseasonSeries(
            id: seriesID,
            round: round,
            conference: conference,
            slot: slot,
            higherSeed: higher.seed,
            higherSeedTeamID: higher.teamID,
            lowerSeed: lower.seed,
            lowerSeedTeamID: lower.teamID
        ))
    }

    private func qualifiedSeeds(in conference: Conference) -> [(seed: Int, teamID: Int)] {
        guard let seventhEighth = result(for: conference, matchup: .seventhEighth),
              let eighthSeed = result(for: conference, matchup: .eighthSeed) else { return [] }
        let rankings = rankings(in: conference)
        guard rankings.count >= 8 else { return [] }
        let sevenWinner = seventhEighth.winnerID
        let eightWinner = eighthSeed.winnerID
        return (1...8).compactMap { seed in
            switch seed {
            case 1...6: return (seed, rankings[seed - 1])
            case 7: return (7, sevenWinner)
            case 8: return (8, eightWinner)
            default: return nil
            }
        }
    }

    private func seedEntry(for teamID: Int, in series: PostseasonSeries) -> (seed: Int, teamID: Int)? {
        if teamID == series.higherSeedTeamID { return (series.higherSeed, teamID) }
        if teamID == series.lowerSeedTeamID { return (series.lowerSeed, teamID) }
        return nil
    }

    private func seriesView(_ series: PostseasonSeries, calendar: LeagueCalendar) -> PostseasonSeriesView {
        let seriesResults = seriesResults(series, calendar: calendar)
        let higherWins = seriesResults.filter { $0.winnerID == series.higherSeedTeamID }.count
        let lowerWins = seriesResults.filter { $0.winnerID == series.lowerSeedTeamID }.count
        return PostseasonSeriesView(
            series: series,
            higherSeedWins: higherWins,
            lowerSeedWins: lowerWins,
            winnerID: seriesWinner(series, calendar: calendar),
            games: (1...7).compactMap { seriesGame(series, number: $0, calendar: calendar) }
        )
    }

    private func seriesGame(_ series: PostseasonSeries, number: Int, calendar: LeagueCalendar) -> PostseasonGame? {
        guard (1...7).contains(number) else { return nil }
        let homeIsHigherSeed = [1, 2, 5, 7].contains(number)
        let homeID = homeIsHigherSeed ? series.higherSeedTeamID : series.lowerSeedTeamID
        let awayID = homeIsHigherSeed ? series.lowerSeedTeamID : series.higherSeedTeamID
        let day = Self.roundStartDay(series.round, calendar: calendar) + 2 * (number - 1)
        let fixture = Fixture(
            id: Self.seriesFixtureID(startYear: startYear, round: series.round,
                                     conference: series.conference, slot: series.slot, gameNumber: number),
            day: day,
            homeID: homeID,
            awayID: awayID,
            date: calendar.date(of: day)
        )
        return PostseasonGame(
            fixture: fixture,
            result: result(for: fixture.id),
            label: series.round.label(conference: series.conference, gameNumber: number),
            gameNumber: number,
            seriesID: series.id
        )
    }

    private func seriesResults(_ series: PostseasonSeries, calendar: LeagueCalendar) -> [GameResult] {
        let fixtureIDs = Set((1...7).compactMap { seriesGame(series, number: $0, calendar: calendar)?.fixture.id })
        return results.filter { fixtureIDs.contains($0.fixture.id) }
            .sorted { $0.fixture.day < $1.fixture.day }
    }

    private func seriesWinner(_ series: PostseasonSeries, calendar: LeagueCalendar) -> Int? {
        let games = seriesResults(series, calendar: calendar)
        let higherWins = games.filter { $0.winnerID == series.higherSeedTeamID }.count
        let lowerWins = games.filter { $0.winnerID == series.lowerSeedTeamID }.count
        if higherWins >= 4 { return series.higherSeedTeamID }
        if lowerWins >= 4 { return series.lowerSeedTeamID }
        return nil
    }

    private static func roundStartDay(_ round: PostseasonRound, calendar: LeagueCalendar) -> Int {
        calendar.playoffsStartDay + round.dayOffset
    }

    private static func playInFixtureID(
        startYear: Int,
        conference: Conference,
        matchup: PlayInMatchup
    ) -> Int {
        let conferenceComponent = conference == .east ? 0 : 1
        return 1_000_000 + (startYear - 2000) * 10_000
            + 100 + conferenceComponent * 10 + matchup.idComponent
    }

    private static func seriesFixtureID(
        startYear: Int,
        round: PostseasonRound,
        conference: Conference?,
        slot: Int,
        gameNumber: Int
    ) -> Int {
        let roundComponent = PostseasonRound.allCases.firstIndex(of: round) ?? 0
        let conferenceComponent: Int
        switch conference {
        case .east: conferenceComponent = 0
        case .west: conferenceComponent = 1
        case nil: conferenceComponent = 2
        }
        return 1_000_000 + (startYear - 2000) * 10_000
            + 1_000 + roundComponent * 1_000 + conferenceComponent * 100 + slot * 10 + gameNumber
    }

    private static func isBetterFinalsSeed(
        _ firstID: Int,
        than secondID: Int,
        records: [Int: TeamRecord],
        outcomes: [StandingsGameOutcome]
    ) -> Bool {
        let firstRecord = records[firstID] ?? TeamRecord(teamID: firstID)
        let secondRecord = records[secondID] ?? TeamRecord(teamID: secondID)
        if firstRecord.winRate != secondRecord.winRate { return firstRecord.winRate > secondRecord.winRate }
        let matchups = outcomes.filter {
            ($0.homeTeamID == firstID && $0.awayTeamID == secondID)
                || ($0.homeTeamID == secondID && $0.awayTeamID == firstID)
        }
        let firstWins = matchups.filter { $0.winnerID == firstID }.count
        let secondWins = matchups.count - firstWins
        if firstWins != secondWins { return firstWins > secondWins }
        if firstRecord.differential != secondRecord.differential {
            return firstRecord.differential > secondRecord.differential
        }
        return firstID < secondID
    }

    private func conferenceOrder(_ conference: Conference?) -> Int {
        switch conference {
        case .east: return 0
        case .west: return 1
        case nil: return 2
        }
    }
}
