import BMCore
import SwiftUI

private enum LeagueSection: String, CaseIterable {
    case rankings = "排名"
    case leaders = "数据榜"
    case players = "球员"
    case coaches = "教练"
    case history = "历史"
}

private enum RankingScope: String, CaseIterable {
    case all = "全联盟"
    case east = "东部"
    case west = "西部"
    case matchups = "对阵图"
    case awards = "奖项榜"
}

private struct BracketMatchup: Identifiable {
    let id: String
    let slot: Int
    let higherSeed: Int
    let higherTeamID: Int
    let lowerSeed: Int
    let lowerTeamID: Int
    let higherWins: Int
    let lowerWins: Int
    let status: String
    let winnerID: Int?
    let series: PostseasonSeriesView?
}

@MainActor
struct LeagueDesk: View {
    @EnvironmentObject private var assets: AssetLibrary
    let season: Season
    let team: Team
    @State private var section: LeagueSection = .rankings
    @State private var scope: RankingScope
    @State private var selectedSeries: PostseasonSeriesView?
    @State private var selectedResult: GameResult?
    @State private var seriesResult: GameResult?

    init(season: Season, team: Team) {
        self.season = season
        self.team = team
        _scope = State(initialValue: team.conference == .east ? .east : .west)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            DeskHeader(overline: "NBA / 联盟", title: "联盟", subtitle: "\(seasonYearLabel(season)) \(season.phaseTitle)")
            sectionPicker
            if section == .rankings {
                rankingContent
            } else {
                placeholder("将在 M5 做")
            }
        }
    }

    private var sectionPicker: some View {
        HStack(spacing: 5) {
            ForEach(LeagueSection.allCases, id: \.self) { item in
                sectionChip(item.rawValue, selected: section == item) {
                    section = item
                }
            }
        }
    }

    private var rankingContent: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 4) {
                ForEach(RankingScope.allCases, id: \.self) { item in
                    sectionChip(item.rawValue, selected: scope == item, compact: true) {
                        scope = item
                    }
                }
            }
            if scope == .matchups {
                bracketContent
            } else if scope == .awards {
                placeholder("将在 M3 做")
            } else {
                rankingsTable
                Text("1–6 直通季后赛 · 7–10 附加赛")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 1)
            }
        }
        .sheet(item: $selectedSeries) { series in
            seriesDetail(series)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $selectedResult) { result in
            ResultSheet(result: result, season: season, team: team)
                .environmentObject(assets)
        }
    }

    private var bracketContent: some View {
        VStack(alignment: .leading, spacing: 9) {
            phaseBanner
            if season.phase == .playIn {
                HStack(alignment: .top, spacing: 8) {
                    playInCard(.east)
                    playInCard(.west)
                }
            }
            conferenceBracket(.east)
            finalsCard
            conferenceBracket(.west)
            Text("每轮七战四胜 · 2–2–1–1–1 主客场 · 不重新排位")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
                .padding(.top, 1)
        }
    }

    private var phaseBanner: some View {
        let (tag, detail) = phaseBannerContent
        return HStack(spacing: 8) {
            Text(tag)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.mint)
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .background(Theme.chip, in: RoundedRectangle(cornerRadius: 7))
            Text(detail)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
    }

    private var phaseBannerContent: (tag: String, detail: String) {
        let conferenceName = team.conference == .east ? "东部" : "西部"
        switch season.phase {
        case .regularSeason:
            return ("预测", "按今天的排名")
        case .playIn:
            let playoffsStart = seasonShortDateLabel(day: season.leagueCalendar.playoffsStartDay, in: season) + "日"
            switch season.userPostseasonStatus {
            case .directlyQualified(let seed):
                return ("附加赛", "常规赛结束，你的\(team.name) \(conferenceName)第 \(seed)，直接进季后赛。季后赛 \(playoffsStart) 开始。")
            case .playIn(let seed):
                return ("附加赛", "你的\(team.name) \(conferenceName)第 \(seed)，正在争夺季后赛席位。")
            case .missedPlayoffs:
                return ("附加赛", "你的球队未进季后赛，可以继续推进其他系列赛。")
            case .qualified(let seed):
                return ("附加赛", "你的球队已锁定季后赛第 \(seed) 号种子。")
            case .eliminated:
                return ("附加赛", "你的球队已出局，可以继续推进其他系列赛。")
            case .champion:
                return ("总冠军", "季后赛结束 · 总冠军 \(team.name)")
            case .notStarted:
                return ("附加赛", "常规赛结束，附加赛正在进行。")
            }
        case .playoffs:
            if let series = season.userCurrentSeries {
                let opponentID = series.series.higherSeedTeamID == team.id
                    ? series.series.lowerSeedTeamID
                    : series.series.higherSeedTeamID
                let opponent = season.team(opponentID)
                let userWins = series.wins(for: team.id)
                let opponentWins = series.wins(for: opponentID)
                let result = userWins == opponentWins
                    ? "\(userWins)–\(opponentWins) 与 \(opponent?.name ?? "对手") 战平"
                    : "\(userWins)–\(opponentWins) \(userWins > opponentWins ? "领先" : "落后") \(opponent?.name ?? "对手")"
                let today = seasonShortDateLabel(day: season.day, in: season) + "日"
                let nextGame = series.games.first { $0.result == nil && $0.fixture.day >= season.day }
                let nextGameText = nextGame.map { game in
                    let venue = game.fixture.homeID == team.id ? "主场" : "客场"
                    return "，第 \(game.gameNumber) 场 \(seasonShortDateLabel(day: game.fixture.day, in: season))日 \(venue)"
                } ?? ""
                return (roundTitle(series.series.round), "\(today) · 你的\(team.name) \(result)\(nextGameText)")
            }
            switch season.userPostseasonStatus {
            case .eliminated:
                return ("已出局", "你的球队已出局，可以继续推进其他系列赛。")
            case .missedPlayoffs:
                return ("未进季后赛", "你的球队未进季后赛，可以继续推进其他系列赛。")
            case .champion:
                return ("总冠军", "季后赛结束 · 总冠军 \(team.name)")
            case .directlyQualified(let seed), .qualified(let seed):
                return ("季后赛", "你的球队是\(conferenceName)第 \(seed) 号种子。")
            case .playIn(let seed):
                return ("季后赛", "你的球队从附加赛以第 \(seed) 号种子晋级。")
            case .notStarted:
                return ("季后赛", "季后赛即将开始。")
            }
        case .renewals, .draft, .freeAgency, .complete:
            if let championID = season.postseason?.championID {
                return ("总冠军", "季后赛结束 · 总冠军 \(season.team(championID)?.name ?? "球队")")
            }
            return ("休赛期", "季后赛已结束。")
        }
    }

    private func roundTitle(_ round: PostseasonRound) -> String {
        switch round {
        case .firstRound: return "首轮"
        case .secondRound: return "半决赛"
        case .conferenceFinals: return "分区决赛"
        case .finals: return "总决赛"
        }
    }

    private func conferenceBracket(_ conference: Conference) -> some View {
        let title = conference == .east ? "东部" : "西部"
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("\(title) · 1–8 号种子")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("首轮 → 半决赛 → 分区决赛")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            HStack(alignment: .top, spacing: 6) {
                roundColumn(.firstRound, conference: conference)
                roundColumn(.secondRound, conference: conference)
                roundColumn(.conferenceFinals, conference: conference)
            }
        }
        .padding(10)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line) }
    }

    private func roundColumn(_ round: PostseasonRound, conference: Conference) -> some View {
        let matches = bracketMatchups(round: round, conference: conference)
        return VStack(alignment: .leading, spacing: 5) {
            Text(round.title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(0..<bracketSlotCount(round), id: \.self) { slot in
                if let matchup = matches.first(where: { $0.slot == slot }) {
                    bracketSeriesCard(matchup)
                } else {
                    bracketSlotPlaceholder(round: round, slot: slot)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func bracketSlotCount(_ round: PostseasonRound) -> Int {
        switch round {
        case .firstRound: return 4
        case .secondRound: return 2
        case .conferenceFinals, .finals: return 1
        }
    }

    private func bracketSlotPlaceholder(round: PostseasonRound, slot: Int) -> some View {
        let sides: (String, String)
        switch round {
        case .firstRound:
            sides = ("待定", "待定")
        case .secondRound:
            sides = slot == 0 ? ("1/8 胜者", "4/5 胜者") : ("3/6 胜者", "2/7 胜者")
        case .conferenceFinals:
            sides = ("上半区胜者", "下半区胜者")
        case .finals:
            sides = ("东部冠军", "西部冠军")
        }
        return VStack(alignment: .leading, spacing: 4) {
            Text(sides.0)
            Text(sides.1)
        }
        .font(.system(size: 8, weight: .semibold))
        .foregroundStyle(Theme.muted)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, minHeight: 37, alignment: .leading)
        .padding(5)
        .background(Theme.sub, in: RoundedRectangle(cornerRadius: 8))
    }

    private func bracketMatchups(round: PostseasonRound, conference: Conference) -> [BracketMatchup] {
        if season.postseason != nil {
            let live = season.series(round: round, conference: conference).map { view in
                BracketMatchup(
                    id: view.id,
                    slot: view.series.slot,
                    higherSeed: view.series.higherSeed,
                    higherTeamID: view.series.higherSeedTeamID,
                    lowerSeed: view.series.lowerSeed,
                    lowerTeamID: view.series.lowerSeedTeamID,
                    higherWins: view.higherSeedWins,
                    lowerWins: view.lowerSeedWins,
                    status: view.status,
                    winnerID: view.winnerID,
                    series: view
                )
            }
            if !live.isEmpty { return live }
        }
        guard round == .firstRound else { return [] }
        let postseason = season.postseason
        let teamIDs = postseason?.rankings(in: conference)
            ?? season.standings(conference).map(\.teamID)
        let pairings = [(1, 8), (4, 5), (3, 6), (2, 7)]
        return pairings.enumerated().compactMap { slot, pairing in
            let (higher, lower) = pairing
            guard teamIDs.count >= lower else { return nil }
            let higherTeamID = teamIDs[higher - 1]
            let lowerTeamID: Int
            if season.phase == .playIn, lower >= 7 {
                lowerTeamID = teamIDs.first {
                    postseason?.playoffSeed(of: $0) == lower
                } ?? 0
            } else {
                lowerTeamID = teamIDs[lower - 1]
            }
            return BracketMatchup(
                id: "\(conference.rawValue)-\(higher)-\(lower)",
                slot: slot,
                higherSeed: higher,
                higherTeamID: higherTeamID,
                lowerSeed: lower,
                lowerTeamID: lowerTeamID,
                higherWins: 0,
                lowerWins: 0,
                status: season.phase == .regularSeason ? "预测" : lowerTeamID == 0 ? "附加赛" : "待赛",
                winnerID: nil,
                series: nil
            )
        }
    }

    private func bracketSeriesCard(_ matchup: BracketMatchup) -> some View {
        Button {
            if let series = matchup.series { selectedSeries = series }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                bracketTeamLine(seed: matchup.higherSeed, teamID: matchup.higherTeamID,
                               wins: matchup.higherWins, matchup: matchup)
                bracketTeamLine(seed: matchup.lowerSeed, teamID: matchup.lowerTeamID,
                               wins: matchup.lowerWins, matchup: matchup)
                HStack(spacing: 2) {
                    Text(matchup.status)
                    if matchup.higherWins + matchup.lowerWins > 0 {
                        Text("\(matchup.higherWins)–\(matchup.lowerWins)")
                            .monospacedDigit()
                    }
                }
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            }
            .padding(5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.sub, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(isUserSeries(matchup) ? Theme.accentBorder : Theme.line,
                                  lineWidth: isUserSeries(matchup) ? 1.5 : 1)
            }
        }
        .buttonStyle(.plain)
    }

    private func bracketTeamLine(seed: Int, teamID: Int, wins: Int, matchup: BracketMatchup) -> some View {
        let entry = matchup.winnerID != nil && matchup.winnerID != teamID
        let rowTeam = season.team(teamID)
        let teamName = rowTeam?.name ?? (teamID == 0 && seed >= 7 ? "附加赛" : "待定")
        return HStack(spacing: 2) {
            Text("\(seed)")
                .font(.system(size: 8, weight: .heavy, design: .rounded))
                .foregroundStyle(entry ? Theme.muted : Theme.ink)
                .frame(width: 11, height: 13)
                .background(Theme.chip, in: RoundedRectangle(cornerRadius: 3))
            if let rowTeam { TeamMark(team: rowTeam, size: 14, bare: true) }
            Text(teamName)
                .font(.system(size: 8, weight: isUserSeries(matchup) && teamID == team.id ? .bold : .medium))
                .foregroundStyle(entry ? Theme.muted : teamID == 0 ? Theme.muted : teamID == team.id ? Theme.mint : Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Text("\(wins)")
                .font(.system(size: 8, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(entry ? Theme.muted : Theme.ink)
        }
        .opacity(entry ? 0.52 : 1)
    }

    private func isUserSeries(_ matchup: BracketMatchup) -> Bool {
        matchup.higherTeamID == team.id || matchup.lowerTeamID == team.id
    }

    private var finalsCard: some View {
        let series = season.series(round: .finals).first
        let finalsStartDate = seasonShortDateLabel(
            day: season.leagueCalendar.playoffsStartDay + PostseasonRound.finals.dayOffset,
            in: season
        )
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "trophy.fill").foregroundStyle(Theme.gold)
                Text("总决赛").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.gold)
                Spacer()
                Text(series?.status ?? "\(finalsStartDate) 开始")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.muted)
            }
            HStack(spacing: 8) {
                finalsTeamLine(conference: .east)
                Text(series?.score ?? "—")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Theme.muted)
                finalsTeamLine(conference: .west)
            }
        }
        .padding(10)
        .background(Theme.warm, in: RoundedRectangle(cornerRadius: 13))
        .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.gold.opacity(0.5)) }
    }

    private func finalsTeamLine(conference: Conference) -> some View {
        let champion = season.series(round: .conferenceFinals, conference: conference)
            .first(where: \.isComplete)?.winnerID
        let name = champion.flatMap { season.team($0)?.name }
            ?? (conference == .east ? "东部冠军" : "西部冠军")
        return HStack(spacing: 4) {
            Text("◦").foregroundStyle(Theme.muted)
            Text(name).foregroundStyle(Theme.ink).lineLimit(1)
            Spacer(minLength: 0)
            Text(champion == nil ? "—" : "0")
                .foregroundStyle(Theme.ink)
        }
        .font(.system(size: 9, weight: .semibold))
        .frame(maxWidth: .infinity)
    }

    private func playInCard(_ conference: Conference) -> some View {
        let label = conference == .east ? "东部附加赛" : "西部附加赛"
        let games = season.playInGames.filter {
            $0.label.hasPrefix(conference == .east ? "东部" : "西部")
        }
        let openingGames = games.filter { !$0.label.contains("8 号种子赛") }
        let challenge = games.first { $0.label.contains("8 号种子赛") }
        let dates = "\(seasonShortDateLabel(day: season.leagueCalendar.playIn.lowerBound, in: season))/\(seasonShortDateLabel(day: season.leagueCalendar.playIn.upperBound, in: season))"
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer(minLength: 1)
                Text(dates).font(.system(size: 8, weight: .medium)).foregroundStyle(Theme.muted)
            }
            ForEach(openingGames) { game in playInGameCard(game) }
            if let challenge {
                playInGameCard(challenge)
            } else {
                playInChallengePlaceholder()
            }
            if games.isEmpty {
                Text("等待附加赛比赛").font(.system(size: 8, weight: .medium)).foregroundStyle(Theme.muted)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
    }

    private func playInGameCard(_ game: PostseasonGame) -> some View {
        let fixture = game.fixture
        let home = season.team(fixture.homeID)
        let away = season.team(fixture.awayID)
        let result = game.result
        let homeSeed = season.postseason?.initialSeed(of: fixture.homeID) ?? 0
        let awaySeed = season.postseason?.initialSeed(of: fixture.awayID) ?? 0
        let title: String
        if game.label.contains("7 打 8") {
            title = "7 打 8 · 胜者 7 号种子"
        } else if game.label.contains("9 打 10") {
            title = "9 打 10 · 负者淘汰"
        } else {
            title = "争 8 号种子 · 7/8 负者迎战 9/10 胜者"
        }
        return Button {
            if let result { selectedResult = result }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                VStack(spacing: 2) {
                    playInTeamLine(team: home, seed: homeSeed, points: result?.home.points, winnerID: result?.winnerID)
                    playInTeamLine(team: away, seed: awaySeed, points: result?.away.points, winnerID: result?.winnerID)
                }
                HStack {
                    Text(seasonShortDateLabel(day: fixture.day, in: season) + "日")
                    Spacer(minLength: 0)
                    Text(result == nil ? "待赛" : "完赛")
                }
                .font(.system(size: 7, weight: .medium))
                .foregroundStyle(Theme.muted)
            }
            .padding(5)
            .background(Theme.sub, in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
    }

    private func playInTeamLine(team: Team?, seed: Int, points: Int?, winnerID: Int?) -> some View {
        let isLoser = winnerID.map { team?.id != $0 } ?? false
        return HStack(spacing: 3) {
            Text(seed == 0 ? "—" : "\(seed)")
                .font(.system(size: 7, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
                .frame(width: 12, height: 13)
                .background(Theme.chip, in: RoundedRectangle(cornerRadius: 3))
            if let team { TeamMark(team: team, size: 14, bare: true) }
            Text(team?.name ?? "待定")
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Text(points.map { String($0) } ?? "—")
                .font(.system(size: 8, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
        }
        .opacity(isLoser ? 0.52 : 1)
    }

    private func playInChallengePlaceholder() -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("争 8 号种子 · 7/8 负者迎战 9/10 胜者")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            playInPlaceholderTeamLine("7/8 负者")
            playInPlaceholderTeamLine("9/10 胜者")
            Text(seasonShortDateLabel(day: season.leagueCalendar.playIn.upperBound, in: season) + "日")
                .font(.system(size: 7, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .padding(5)
        .background(Theme.sub, in: RoundedRectangle(cornerRadius: 7))
    }

    private func playInPlaceholderTeamLine(_ label: String) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Text("—").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.muted)
        }
    }

    private func seriesDetail(_ view: PostseasonSeriesView) -> some View {
        let higher = season.team(view.series.higherSeedTeamID)
        let lower = season.team(view.series.lowerSeedTeamID)
        return VStack(spacing: 12) {
            Capsule().fill(Theme.line).frame(width: 34, height: 4).padding(.top, 8)
            Text(seriesTitle(view.series))
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Theme.ink)
            HStack(spacing: 12) {
                seriesTeamSummary(higher, seed: view.series.higherSeed)
                VStack(spacing: 2) {
                    Text(view.score).font(.system(size: 26, weight: .heavy, design: .rounded))
                        .monospacedDigit().foregroundStyle(Theme.ink)
                    Text("系列赛").font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
                }
                seriesTeamSummary(lower, seed: view.series.lowerSeed)
            }
            VStack(spacing: 0) {
                ForEach(view.games) { game in
                    Button {
                        if let result = game.result { seriesResult = result }
                    } label: {
                        seriesGameRow(game, view: view)
                    }
                    .buttonStyle(.plain)
                    if game.gameNumber < 7 { Divider().overlay(Theme.line) }
                }
            }
            .padding(.horizontal, 10)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
            Text(view.isComplete
                 ? "\(season.team(view.winnerID ?? 0)?.name ?? "球队") \(max(view.higherSeedWins, view.lowerSeedWins))–\(min(view.higherSeedWins, view.lowerSeedWins)) 晋级"
                 : view.status)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.mint)
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(Theme.green, in: RoundedRectangle(cornerRadius: 9))
            Text("点已打完的一场打开技术统计")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .sheet(item: $seriesResult) { result in
            ResultSheet(result: result, season: season, team: team)
                .environmentObject(assets)
        }
    }

    private func seriesTitle(_ series: PostseasonSeries) -> String {
        let conference = series.conference == .east ? "东部" : series.conference == .west ? "西部" : ""
        let round: String
        switch series.round {
        case .firstRound: round = "首轮"
        case .secondRound: round = "半决赛"
        case .conferenceFinals: round = "分区决赛"
        case .finals: round = "总决赛"
        }
        return "\(conference)\(round) · \(series.higherSeed) 号 vs \(series.lowerSeed) 号"
    }

    private func seriesTeamSummary(_ rowTeam: Team?, seed: Int) -> some View {
        VStack(spacing: 3) {
            if let rowTeam { TeamMark(team: rowTeam, size: 34, bare: true) }
            Text(rowTeam?.name ?? "球队")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            Text("\(seed) 号种子")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private func seriesGameRow(_ game: PostseasonGame, view: PostseasonSeriesView) -> some View {
        let fixture = game.fixture
        let home = season.team(fixture.homeID)
        let away = season.team(fixture.awayID)
        let result = game.result
        let homeScore = result.map { $0.home.points }
        let awayScore = result.map { $0.away.points }
        let userPerspectiveHome = fixture.homeID == view.series.higherSeedTeamID
        let homeLabel = userPerspectiveHome ? "主" : "客"
        let outcome = result.map { $0.winnerID == view.series.higherSeedTeamID ? "胜" : "负" }
        let outcomeColor = result.map {
            $0.winnerID == view.series.higherSeedTeamID ? Theme.win : Theme.loss
        } ?? Theme.muted
        return HStack(spacing: 7) {
            Text("G\(game.gameNumber)")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .frame(width: 23, alignment: .leading)
            Text(seasonShortDateLabel(day: fixture.day, in: season) + "日")
                .frame(width: 48, alignment: .leading)
            Text(homeLabel).foregroundStyle(Theme.muted).frame(width: 20)
            Text(result == nil ? "—" : "\(homeScore ?? 0) : \(awayScore ?? 0)")
                .monospacedDigit().frame(maxWidth: .infinity, alignment: .leading)
            Text(outcome ?? (game.gameNumber > view.games.filter { $0.result != nil }.count ? "如需要" : ""))
                .fontWeight(.bold)
                .foregroundStyle(outcomeColor)
                .frame(width: 42, alignment: .trailing)
        }
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(Theme.ink)
        .frame(minHeight: 29)
        .opacity(result == nil && game.gameNumber > view.games.filter { $0.result != nil }.count ? 0.68 : 1)
        .accessibilityLabel("\(game.label)，\(home?.name ?? "主队") 对 \(away?.name ?? "客队")")
    }

    private var rankingsTable: some View {
        let ranked = rankedRecords
        let leader = ranked.first
        return VStack(spacing: 0) {
            standingRow(rank: "#", team: nil, record: "胜–负", gamesBehind: "胜差", streak: "近况",
                        header: true)
            ForEach(Array(ranked.enumerated()), id: \.element.teamID) { index, record in
                if let rowTeam = season.team(record.teamID) {
                    let gamesBehind = record.teamID == leader?.teamID ? "—" : gamesBehindString(record, leader: leader)
                    let streak = season.streak(of: rowTeam.id)
                    standingRow(
                        rank: String(index + 1),
                        team: rowTeam,
                        record: "\(record.wins)–\(record.losses)",
                        gamesBehind: gamesBehind,
                        streak: streak.map { "\($0.win ? "胜" : "负") \($0.count)" } ?? "—",
                        highlighted: rowTeam.id == team.id
                    )
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .deskCard()
    }

    private var rankedRecords: [TeamRecord] {
        switch scope {
        case .east:
            return season.standings(.east)
        case .west:
            return season.standings(.west)
        case .all:
            return season.records.values.sorted {
                if $0.winRate != $1.winRate { return $0.winRate > $1.winRate }
                if $0.differential != $1.differential { return $0.differential > $1.differential }
                return $0.teamID < $1.teamID
            }
        case .matchups, .awards:
            return []
        }
    }

    private func sectionChip(_ title: String, selected: Bool, compact: Bool = false,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: compact ? 10 : 11, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(selected ? Theme.onAccent : Theme.muted)
                .frame(maxWidth: .infinity, minHeight: compact ? 31 : 34)
                .padding(.horizontal, compact ? 2 : 5)
                .background(selected ? Theme.mint : Theme.panel, in: Capsule())
                .overlay { Capsule().strokeBorder(selected ? Theme.accentBorder : Theme.line) }
        }
        .buttonStyle(.plain)
    }

    private func standingRow(rank: String, team rowTeam: Team?, record: String,
                             gamesBehind: String, streak: String, header: Bool = false,
                             highlighted: Bool = false) -> some View {
        HStack(spacing: 3) {
            Text(rank)
                .frame(width: 22, alignment: .leading)
            if let rowTeam {
                HStack(spacing: 5) {
                    if assets.teamLogo(rowTeam.id) != nil {
                        TeamMark(team: rowTeam, size: 24, bare: true)
                    } else {
                        Text(rowTeam.code)
                            .font(.system(size: 8, weight: .heavy, design: .monospaced))
                            .foregroundStyle(highlighted ? Theme.mint : Theme.muted)
                            .frame(width: 25, height: 22)
                            .background(highlighted ? Theme.green : Theme.tab, in: RoundedRectangle(cornerRadius: 6))
                    }
                    Text(rowTeam.name)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("球队")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(record).frame(width: 49, alignment: .leading)
            Text(gamesBehind).frame(width: 39, alignment: .trailing)
            Text(streak).frame(width: 43, alignment: .trailing)
        }
        .font(.system(size: header ? 9 : 10, weight: header ? .regular : .medium))
        .monospacedDigit()
        .foregroundStyle(highlighted ? Theme.mint : header ? Theme.muted : Theme.ink)
        .padding(.horizontal, 5)
        .frame(minHeight: header ? 25 : 32)
        .background(highlighted ? Theme.active : .clear, in: RoundedRectangle(cornerRadius: 7))
    }

    private func gamesBehindString(_ record: TeamRecord, leader: TeamRecord?) -> String {
        guard let leader else { return "—" }
        let gamesBehind = Double((leader.wins - record.wins) + (record.losses - leader.losses)) / 2
        return gamesBehind.formatted(.number.precision(.fractionLength(1)))
    }

    private func placeholder(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, minHeight: 110)
            .deskCard()
    }
}
