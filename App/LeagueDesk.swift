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

private enum HistoryScope: String, CaseIterable {
    case champions = "历届冠军"
    case awards = "各项奖项"
    case myTeam = "我的球队"
    case hallOfFame = "名人堂"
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
    let archives: [SeasonArchive]
    @ObservedObject var game: GameController
    @State private var section: LeagueSection = .rankings
    @State private var scope: RankingScope
    @State private var selectedAward: SeasonAwardCategory = .mvp
    @State private var historyScope: HistoryScope = .champions
    @State private var selectedSeries: PostseasonSeriesView?
    @State private var selectedResult: GameResult?
    @State private var seriesResult: GameResult?
    @State private var profileTeamID: Int?
    @State private var showTeamProfile = false

    init(season: Season, team: Team, archives: [SeasonArchive], game: GameController) {
        self.season = season
        self.team = team
        self.archives = archives
        self.game = game
        _scope = State(initialValue: team.conference == .east ? .east : .west)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            DeskHeader(overline: "NBA / 联盟", title: "联盟", subtitle: "\(seasonYearLabel(season)) \(season.phaseTitle)")
            sectionPicker
            if section == .rankings {
                rankingContent
            } else if section == .leaders {
                LeagueLeadersDesk(season: season, team: team, game: game)
                    .frame(maxHeight: .infinity)
            } else if section == .players {
                PlayerDirectoryDesk(season: season, team: team, game: game)
                    .frame(maxHeight: .infinity)
            } else if section == .coaches {
                CoachDirectoryDesk(season: season, team: team, game: game)
                    .frame(maxHeight: .infinity)
            } else if section == .history {
                historyContent
            } else {
                placeholder("将在 M5 做")
            }
        }
        .onAppear(perform: consumeBracketRequest)
        .onChange(of: game.openLeagueBracket) { _ in consumeBracketRequest() }
        .onChange(of: game.openLeagueAwards) { _ in consumeNavigationRequest() }
        .onChange(of: game.openLeagueHistory) { _ in consumeNavigationRequest() }
        .onChange(of: game.openLeagueLeaders) { _ in consumeNavigationRequest() }
        .onChange(of: game.openLeaguePlayers) { _ in consumeNavigationRequest() }
        .onChange(of: game.openLeagueCoaches) { _ in consumeNavigationRequest() }
    }

    private var sectionPicker: some View {
        HStack(spacing: 6) {
            ForEach(LeagueSection.allCases, id: \.self) { item in
                sectionChip(item.rawValue, selected: section == item) {
                    section = item
                }
            }
        }
    }

    private var rankingContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(RankingScope.allCases, id: \.self) { item in
                    sectionChip(item.rawValue, selected: scope == item, compact: true) {
                        scope = item
                    }
                }
            }
            if scope == .matchups {
                bracketContent
            } else if scope == .awards {
                awardContent
            } else {
                rankingsTable
                Text("1–6 直通季后赛 · 7–10 附加赛 · 点球队查看详情")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 1)
            }
        }
        .navigationDestination(isPresented: $showTeamProfile) {
            if let profileTeamID, let profileTeam = season.team(profileTeamID) {
                TeamProfileDesk(season: season, team: profileTeam, userTeam: team, game: game)
                    .environmentObject(assets)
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

    private var awardContent: some View {
        let race = season.awardRace(for: selectedAward)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(SeasonAwardCategory.allCases) { category in
                    sectionChip(category.title, selected: selectedAward == category, compact: true) {
                        selectedAward = category
                    }
                }
            }
            Text(awardRuleText(race))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                if selectedAward == .coach {
                    VStack(spacing: 0) {
                        ForEach(Array(race.coaches.enumerated()), id: \.element.id) { index, entry in
                            HStack(spacing: 8) {
                                Text("\(index + 1)")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(index == 0 ? Theme.gold : Theme.muted)
                                    .frame(width: 18)
                                if let coachTeam = season.team(entry.teamID) {
                                    TeamMark(team: coachTeam, size: 30, bare: true)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.coachName).font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.ink)
                                    Text("\(entry.teamName) · \(entry.wins) 胜 · 预期 \(String(format: "%.1f", entry.expectedWins)) 胜")
                                        .font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                Text(String(format: "%+.1f", entry.score))
                                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                                    .foregroundStyle(Theme.win)
                            }
                            .frame(minHeight: 45)
                            if index < race.coaches.count - 1 { Divider().overlay(Theme.line) }
                        }
                    }
                    .padding(.horizontal, 9)
                    .deskCard()
                } else if race.players.isEmpty {
                    Text("达到出场门槛后显示实时排名。")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                        .padding(.horizontal, 12)
                        .deskCard()
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(race.players.enumerated()), id: \.element.id) { index, entry in
                            awardRaceRow(entry, rank: index + 1)
                            if index < race.players.count - 1 { Divider().overlay(Theme.line) }
                        }
                    }
                    .padding(.horizontal, 9)
                    .deskCard()
                }
            Text("点球员打开球员详情。赛季结束时按最终排名颁奖。")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
    }

    private func awardRaceRow(_ entry: AwardRaceEntry, rank: Int) -> some View {
        let player = season.players.first { $0.id == entry.playerID }
        let opponent = season.team(entry.teamID)
        return PlayerDetailButton(playerID: entry.playerID, season: season, team: team) {
            HStack(spacing: 7) {
                Text(entry.exclusionReason == nil ? "\(rank)" : "–")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(rank == 1 ? Theme.gold : Theme.muted)
                    .frame(width: 18)
                if let player { PlayerThumb(playerID: player.id, name: player.name, width: 34, height: 40) }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(player?.name ?? "球员")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        if entry.teamID == team.id {
                            Text("我的球队")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(Theme.onAccent)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .background(Theme.mint, in: Capsule())
                        }
                    }
                    if let reason = entry.exclusionReason {
                        Text(reason).font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted).lineLimit(2)
                    } else {
                        Text("\(opponent?.name ?? "球队") · \(opponent?.conference == .east ? "东部" : "西部")第 \(entry.seed) · "
                             + "\(String(format: "%.1f", average(entry.totals.points, entry.totals.games)))分 "
                             + "\(String(format: "%.1f", average(entry.totals.rebounds, entry.totals.games)))板 "
                             + "\(String(format: "%.1f", average(entry.totals.assists, entry.totals.games)))助")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 2)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(String(format: "%.1f", entry.value))
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(entry.exclusionReason == nil ? Theme.win : Theme.muted)
                    Text(selectedAward.valueLabel)
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
            }
            .frame(minHeight: 51)
            .opacity(entry.exclusionReason == nil ? 1 : 0.55)
        }
    }

    private func awardRuleText(_ race: AwardRace) -> String {
        let threshold = "出场 ≥ \(race.requiredGames) 场（赛季进行中按已赛 \(race.gamesPlayed) 场折算）"
        switch selectedAward {
        case .mvp: return "\(threshold)，球队需进入分区前 4，按效率值排名。"
        case .defense: return "\(threshold)，球队需进入分区前 8，按防守值排名。"
        case .rookie: return "\(threshold)，仅限联盟年限为 0 的新秀，按效率值排名。"
        case .sixthMan: return "\(threshold)，首发比例不超过 30%，按效率值排名。"
        case .coach: return "按季前阵容实力计算预期胜场，实际胜场超出越多排名越高。"
        }
    }

    private var historyContent: some View {
        let summaries = historySummaries
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(HistoryScope.allCases, id: \.self) { value in
                    sectionChip(value.rawValue, selected: historyScope == value, compact: true) {
                        historyScope = value
                    }
                }
            }
            if historyScope == .hallOfFame {
                hallOfFameContent
            } else if summaries.isEmpty {
                Text("总决赛结束后，这里会保存每个赛季的总结。")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                    .padding(.horizontal, 12)
                    .deskCard()
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(summaries, id: \.startYear) { summary in
                        if historyScope == .awards {
                            ForEach(Array(historyAwards(summary).enumerated()), id: \.offset) { _, item in
                                summaryHistoryLink(summary, text: "\(yearLabel(summary.startYear)) · \(item.0) \(item.1)")
                            }
                        } else {
                            let text = historyScope == .champions
                                ? championHistoryText(summary)
                                : userHistoryText(summary)
                            summaryHistoryLink(summary, text: text)
                        }
                        Divider().overlay(Theme.line)
                    }
                }
                .padding(.horizontal, 11)
                .deskCard()
            }
            if historyScope != .hallOfFame {
                Text("点一季打开该赛季的总结；各项奖项记录也会累加到球员荣誉。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
        }
        .navigationDestination(isPresented: $showSummaryFromHistory) {
            if let selectedHistorySummary {
                SeasonSummaryDesk(season: season, archives: archives, team: team, initialYear: selectedHistorySummary.startYear)
                    .environmentObject(game)
                    .deskNavigationBar()
            }
        }
    }

    private var hallOfFameContent: some View {
        let players = season.players.filter {
            $0.hallOfFameYear != nil && $0.hallOfFameScore != nil
        }.sorted {
            if $0.hallOfFameScore != $1.hallOfFameScore {
                return ($0.hallOfFameScore ?? 0) > ($1.hallOfFameScore ?? 0)
            }
            if $0.hallOfFameYear != $1.hallOfFameYear {
                return ($0.hallOfFameYear ?? 0) < ($1.hallOfFameYear ?? 0)
            }
            return $0.id < $1.id
        }
        return Group {
            if players.isEmpty {
                Text("球员退役后达到名人堂标准，将出现在这里。")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                    .padding(.horizontal, 12)
                    .deskCard()
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(players.enumerated()), id: \.element.id) { index, player in
                        PlayerDetailButton(playerID: player.id, season: season, team: team) {
                            HStack(spacing: 8) {
                                PlayerThumb(playerID: player.id, name: player.name, width: 38, height: 44)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(player.name)
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(Theme.ink)
                                        .lineLimit(1)
                                    Text("\(player.position.code) · \(player.yearsLeague) 季 · \(player.honors.rings) 冠 · \(player.honors.mvps) 次 MVP")
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(Theme.muted)
                                        .lineLimit(1)
                                    Text(hallOfFameTeamsLine(player))
                                        .font(.system(size: 8, weight: .medium))
                                        .foregroundStyle(Theme.muted)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(String(player.hallOfFameScore ?? 0))
                                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                                        .foregroundStyle(Theme.gold)
                                        .monospacedDigit()
                                    Text("\(player.hallOfFameYear ?? 0) 入选")
                                        .font(.system(size: 8, weight: .medium))
                                        .foregroundStyle(Theme.muted)
                                }
                            }
                            .padding(.vertical, 5)
                        }
                        .buttonStyle(.plain)
                        if index < players.count - 1 { Divider().overlay(Theme.line) }
                    }
                }
                .padding(.horizontal, 11)
                .deskCard()
            }
        }
    }

    private func hallOfFameTeamsLine(_ player: Player) -> String {
        var teamIDs = Set(archives.flatMap { archive in
            archive.playerLines.filter { $0.playerID == player.id }.map(\.teamID)
        })
        teamIDs.formUnion(archives.flatMap { archive in
            archive.transitionReport?.retirees
                .filter { $0.playerID == player.id }
                .compactMap(\.lastTeamID) ?? []
        })
        if let report = season.seasonTransitionReport {
            teamIDs.formUnion(report.retirees.filter { $0.playerID == player.id }.compactMap(\.lastTeamID))
        }
        let names = teamIDs.sorted().compactMap { season.team($0)?.name }
        return names.isEmpty ? "球队记录" : "效力球队 · " + names.joined(separator: " / ")
    }

    @State private var selectedHistorySummary: SeasonSummary?
    @State private var showSummaryFromHistory = false

    private var historySummaries: [SeasonSummary] {
        var values = archives.compactMap(\.summary)
        if let summary = season.summary { values.append(summary) }
        var seen = Set<Int>()
        return values.sorted { $0.startYear > $1.startYear }.filter { seen.insert($0.startYear).inserted }
    }

    private func summaryHistoryLink(_ summary: SeasonSummary, text: String) -> some View {
        Button {
            selectedHistorySummary = summary
            showSummaryFromHistory = true
        } label: {
            HStack(spacing: 7) {
                Text(text)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.muted)
            }
            .frame(minHeight: 38)
        }
        .buttonStyle(.plain)
    }

    private func historyAwards(_ summary: SeasonSummary) -> [(String, String)] {
        [
            ("MVP", summary.awards.mvp?.name),
            ("最佳防守", summary.awards.defense?.name),
            ("最佳新秀", summary.awards.rookie?.name),
            ("最佳第六人", summary.awards.sixthMan?.name),
            ("最佳教练", summary.awards.coach?.name),
            ("FMVP", summary.awards.fmvp?.name)
        ].compactMap { title, name in name.map { (title, $0) } }
    }

    private func championHistoryText(_ summary: SeasonSummary) -> String {
        let champion = summary.allTeams.first { $0.teamID == summary.championID }?.teamName ?? "总冠军"
        let runner = summary.allTeams.first { $0.teamID == summary.runnerUpID }?.teamName ?? "对手"
        return "\(yearLabel(summary.startYear)) · \(champion) \(summary.championWins)–\(summary.runnerUpWins) 胜 \(runner)"
    }

    private func userHistoryText(_ summary: SeasonSummary) -> String {
        guard let team = summary.userTeam else { return "\(yearLabel(summary.startYear)) · 未进季后赛" }
        return "\(yearLabel(summary.startYear)) · \(team.wins)–\(team.losses) \(team.conference == .east ? "东部" : "西部")第 \(team.seed) · \(team.playoffResult)"
    }

    private func yearLabel(_ year: Int) -> String {
        "\(year)–\(String(format: "%02d", (year + 1) % 100))"
    }

    private func average(_ total: Int, _ games: Int) -> Double {
        games > 0 ? Double(total) / Double(games) : 0
    }

    private func consumeBracketRequest() {
        consumeNavigationRequest()
    }

    private func consumeNavigationRequest() {
        if game.openLeagueBracket {
            section = .rankings
            scope = .matchups
            game.openLeagueBracket = false
        }
        if game.openLeagueAwards {
            section = .rankings
            scope = .awards
            game.openLeagueAwards = false
        }
        if game.openLeagueHistory {
            section = .history
            game.openLeagueHistory = false
        }
        if game.openLeagueLeaders {
            section = .leaders
            game.openLeagueLeaders = false
        }
        if game.openLeaguePlayers {
            section = .players
            game.openLeaguePlayers = false
        }
        if game.openLeagueCoaches {
            section = .coaches
            game.openLeagueCoaches = false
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
        case .lottery, .renewals, .draft, .freeAgency, .complete:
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
            let east = finalist(.east)
            let west = finalist(.west)
            HStack(spacing: 8) {
                finalsTeamLine(east, conference: .east, winnerID: series?.winnerID)
                Text(finalsScore(series, east: east, west: west))
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .fixedSize()
                finalsTeamLine(west, conference: .west, winnerID: series?.winnerID)
            }
        }
        .padding(10)
        .background(Theme.warm, in: RoundedRectangle(cornerRadius: 13))
        .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.gold.opacity(0.5)) }
    }

    private func finalist(_ conference: Conference) -> Int? {
        season.series(round: .conferenceFinals, conference: conference)
            .first(where: \.isComplete)?.winnerID
    }

    /// Always east–west, matching the team order on screen.
    private func finalsScore(_ series: PostseasonSeriesView?, east: Int?, west: Int?) -> String {
        guard let series, let east, let west else { return "—" }
        return "\(series.wins(for: east))–\(series.wins(for: west))"
    }

    private func finalsTeamLine(_ teamID: Int?, conference: Conference, winnerID: Int?) -> some View {
        let finalsTeam = teamID.flatMap { season.team($0) }
        let name = finalsTeam?.name ?? (conference == .east ? "东部冠军" : "西部冠军")
        let lost = winnerID != nil && winnerID != teamID
        let leading = conference == .east
        return HStack(spacing: 6) {
            if !leading { Spacer(minLength: 0) }
            if leading, let finalsTeam, assets.teamLogo(finalsTeam.id) != nil {
                TeamMark(team: finalsTeam, size: 22, bare: true)
            }
            Text(name)
                .font(.system(size: 13, weight: winnerID == teamID && teamID != nil ? .heavy : .semibold))
                .foregroundStyle(lost ? Theme.muted : Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if !leading, let finalsTeam, assets.teamLogo(finalsTeam.id) != nil {
                TeamMark(team: finalsTeam, size: 22, bare: true)
            }
            if leading { Spacer(minLength: 0) }
        }
        .opacity(lost ? 0.75 : 1)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("finals-\(conference == .east ? "east" : "west")")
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
                    Button {
                        openTeam(rowTeam)
                    } label: {
                        standingRow(
                            rank: String(index + 1),
                            team: rowTeam,
                            record: "\(record.wins)–\(record.losses)",
                            gamesBehind: gamesBehind,
                            streak: streak.map { "\($0.win ? "胜" : "负") \($0.count)" } ?? "—",
                            highlighted: rowTeam.id == team.id
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("standing-\(rowTeam.code)")
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .deskCard()
    }

    private func openTeam(_ rowTeam: Team) {
        if rowTeam.id == team.id {
            game.teamSection = .overview
            game.desk = .team
        } else {
            profileTeamID = rowTeam.id
            showTeamProfile = true
        }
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
                .font(.system(size: compact ? 11 : 12, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(selected ? Theme.onAccent : Theme.muted)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: compact ? 34 : 36)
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
                .frame(width: 22, alignment: .center)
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
            Image(systemName: "chevron.right")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(Theme.muted)
                .frame(width: 10)
                .opacity(header ? 0 : 1)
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
