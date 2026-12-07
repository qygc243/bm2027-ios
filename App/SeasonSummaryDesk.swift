import BMCore
import SwiftUI

private enum SummaryScope: String, CaseIterable {
    case league = "联盟"
    case team = "我的球队"
}

@MainActor
struct SeasonSummaryDesk: View {
    let season: Season
    let archives: [SeasonArchive]
    let team: Team

    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss
    @State private var selectedYear: Int?
    @State private var scope: SummaryScope = .league
    @State private var expandedAllLeague = false
    @State private var expandedAllDefense = false

    init(
        season: Season,
        archives: [SeasonArchive],
        team: Team,
        initialYear: Int? = nil,
        initialTeam: Bool = false
    ) {
        self.season = season
        self.archives = archives
        self.team = team
        _selectedYear = State(initialValue: initialYear)
        _scope = State(initialValue: initialTeam ? .team : .league)
    }

    private var summaries: [SeasonSummary] {
        var values = archives.compactMap(\.summary)
        if let summary = season.summary { values.append(summary) }
        var seen = Set<Int>()
        return values.sorted { $0.startYear > $1.startYear }.filter { seen.insert($0.startYear).inserted }
    }

    private var selectedSummary: SeasonSummary? {
        let year = selectedYear ?? summaries.first?.startYear
        return summaries.first { $0.startYear == year }
    }

    private var selectedTransitionReport: SeasonTransitionReport? {
        guard let year = selectedSummary?.startYear else { return nil }
        if year == season.leagueCalendar.startYear { return season.seasonTransitionReport }
        return archives.first(where: { $0.startYear == year })?.transitionReport
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("更多 / 赛季")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1)
                            .foregroundStyle(Theme.mint)
                        Text("赛季总结")
                            .font(.system(size: 30, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                        Text("总决赛结束时的快照")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.muted)
                    }
                    yearPicker
                    if let report = selectedTransitionReport, let summary = selectedSummary {
                        NavigationLink {
                            SeasonTransitionDesk(
                                season: season,
                                archives: archives,
                                team: team,
                                initialYear: summary.startYear
                            )
                            .environmentObject(game)
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar(.visible, for: .navigationBar)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.up.forward.circle.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Theme.mint)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("退役与成长")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(Theme.ink)
                                    Text("\(report.retirees.count) 名球员退役 · \(report.userTeamRatingChanges.filter { $0.delta > 0 }.count) 人综评上升")
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(Theme.muted)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(Theme.muted)
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 48)
                            .deskCard()
                        }
                        .buttonStyle(.plain)
                    }
                    if let summary = selectedSummary {
                        scopePicker
                        if scope == .league {
                            leagueSummary(summary)
                        } else {
                            teamSummary(summary)
                        }
                    } else {
                        Text("总决赛结束后，这里会保存每个赛季的总结。")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, minHeight: 90, alignment: .leading)
                            .padding(.horizontal, 13)
                            .deskCard()
                    }
                }
                .padding(16)
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private var yearPicker: some View {
        Menu {
            ForEach(summaries, id: \.startYear) { summary in
                Button(yearLabel(summary.startYear)) { selectedYear = summary.startYear }
            }
        } label: {
            HStack(spacing: 5) {
                Text(selectedSummary.map { yearLabel($0.startYear) } ?? "暂无赛季")
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Theme.mint, in: Capsule())
        }
        .disabled(summaries.isEmpty)
    }

    private var scopePicker: some View {
        HStack(spacing: 0) {
            ForEach(SummaryScope.allCases, id: \.self) { value in
                Button { scope = value } label: {
                    Text(value.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(scope == value ? Theme.ink : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(scope == value ? Theme.active : Theme.panel)
                }
                .buttonStyle(.plain)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
    }

    private func leagueSummary(_ summary: SeasonSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                dismiss()
                game.openPostseasonBracket()
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(yearLabel(summary.startYear)) 赛季 · 总冠军")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.gold)
                    HStack(spacing: 8) {
                        if let champion = season.team(summary.championID) {
                            TeamMark(team: champion, size: 32, bare: true)
                        }
                        Text(season.team(summary.championID)?.name
                            ?? summary.allTeams.first { $0.teamID == summary.championID }?.teamName
                            ?? "总冠军")
                            .font(.system(size: 21, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                        Image(systemName: "trophy.fill").foregroundStyle(Theme.gold)
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.muted)
                    }
                    let opponentName = summary.allTeams.first { $0.teamID == summary.runnerUpID }?.teamName ?? "对手"
                    let championRecord = summary.allTeams.first { $0.teamID == summary.championID }
                    Text("总决赛 \(summary.championWins)–\(summary.runnerUpWins) 胜 \(opponentName) · 常规赛 \(championRecord?.wins ?? 0)–\(championRecord?.losses ?? 0)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    if let fmvp = summary.awards.fmvp {
                        Text("总决赛 MVP · \(fmvp.name) · \(average(fmvp.totals.points, fmvp.totals.games))分 \(average(fmvp.totals.assists, fmvp.totals.games))助")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Theme.gold)
                            .padding(6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.warm, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                .padding(12)
                .background(LinearGradient(colors: [Theme.warm, Theme.panel], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 15))
                .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(Theme.gold.opacity(0.65)) }
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 7) {
                summarySectionTitle("奖项")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    awardCell("MVP", player: summary.awards.mvp)
                    awardCell("最佳防守", player: summary.awards.defense)
                    awardCell("最佳新秀", player: summary.awards.rookie)
                    awardCell("最佳第六人", player: summary.awards.sixthMan)
                    coachCell(summary.awards.coach)
                    bestRecordCell(summary)
                }
            }
            .padding(10)
            .deskCard()

            lineupCard(title: "最佳阵容", teams: summary.awards.allLeagueTeams,
                       expanded: $expandedAllLeague, defensive: false)
            lineupCard(title: "最佳防守阵容", teams: summary.awards.allDefenseTeams,
                       expanded: $expandedAllDefense, defensive: true)

            VStack(alignment: .leading, spacing: 5) {
                summarySectionTitle("数据王 · 常规赛场均")
                ForEach(summary.leaders) { leaderRow($0) }
            }
            .padding(10)
            .deskCard()

            Text("点球员打开球员详情。点冠军卡片打开对阵图。赛季总结在总决赛结束时保存。")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
    }

    private func teamSummary(_ summary: SeasonSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let record = summary.userTeam {
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(record.teamName) · \(yearLabel(summary.startYear))")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                    Text("\(record.wins)–\(record.losses) \(record.conference == .east ? "东部" : "西部")第 \(record.seed)")
                        .font(.system(size: 23, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                    Text(record.playoffResult)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.loss)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Theme.lossBackground, in: RoundedRectangle(cornerRadius: 7))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .deskCard()
            }

            HStack(spacing: 6) {
                ForEach(summary.userTeamLeaders.filter {
                    [.points, .rebounds, .assists].contains($0.category)
                }) { leader in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(leader.category.title)王")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Theme.muted)
                        Text(String(format: "%.1f", leader.perGame))
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                        Text(leader.player.name)
                            .font(.system(size: 9, weight: .medium))
                            .lineLimit(1)
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(7)
                    .background(Theme.sub, in: RoundedRectangle(cornerRadius: 9))
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                summarySectionTitle("本队获奖")
                if summary.userTeamAwards.isEmpty {
                    Text("本赛季没有个人奖项。")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                } else {
                    ForEach(summary.userTeamAwards) { recognition in
                        recognitionRow(recognition)
                    }
                }
            }
            .padding(10)
            .deskCard()

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    summarySectionTitle("合同到期")
                    Spacer()
                    Text("7 月 1 日进入自由市场")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                if summary.expiringPlayers.isEmpty {
                    Text("本队没有合同到期球员。")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                } else {
                    ForEach(summary.expiringPlayers) { player in
                        HStack(spacing: 7) {
                            Text(player.position.code)
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.muted)
                                .frame(width: 24, alignment: .leading)
                            Text(player.name)
                                .font(.system(size: 10, weight: .semibold))
                                .lineLimit(1)
                            Text("\(player.age) 岁 · 综评 \(player.rating)")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Text(money(player.salary))
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                        }
                        .frame(minHeight: 26)
                    }
                }
            }
            .padding(10)
            .deskCard()
            Text("续约在休赛期开放。")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
    }

    private func awardCell(_ title: String, player: SeasonAwardPlayer?) -> some View {
        Group {
            if let player {
                PlayerDetailButton(playerID: player.playerID, season: season, team: team) {
                    awardCellContent(title, name: player.name, teamName: player.teamName, mine: player.teamID == team.id)
                }
            } else {
                awardCellContent(title, name: "—", teamName: "", mine: false)
            }
        }
    }

    private func awardCellContent(_ title: String, name: String, teamName: String, mine: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
            Text(name).font(.system(size: 11, weight: .bold)).lineLimit(1)
            Text(mine ? "我的球队" : teamName)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(mine ? Theme.mint : Theme.muted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 49, alignment: .leading)
        .padding(.horizontal, 7)
        .background(mine ? Theme.active : Theme.sub, in: RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(mine ? Theme.accentBorder : Theme.line) }
    }

    private func coachCell(_ coach: SeasonAwardCoach?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("最佳教练").font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
            Text(coach?.name ?? "—").font(.system(size: 11, weight: .bold)).lineLimit(1)
            Text(coach?.teamName ?? "").font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 49, alignment: .leading)
        .padding(.horizontal, 7)
        .background(Theme.sub, in: RoundedRectangle(cornerRadius: 9))
    }

    private func bestRecordCell(_ summary: SeasonSummary) -> some View {
        let record = summary.allTeams.first { $0.teamID == summary.awards.bestRecordTeamID }
        return VStack(alignment: .leading, spacing: 3) {
            Text("常规赛最佳战绩").font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
            Text(record?.teamName ?? "—").font(.system(size: 11, weight: .bold)).lineLimit(1)
            Text("\(record?.wins ?? 0)–\(record?.losses ?? 0)").font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 49, alignment: .leading)
        .padding(.horizontal, 7)
        .background(Theme.sub, in: RoundedRectangle(cornerRadius: 9))
    }

    private func lineupCard(
        title: String,
        teams: [[SeasonAwardPlayer]],
        expanded: Binding<Bool>,
        defensive: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                summarySectionTitle(title)
                Spacer()
                Button(expanded.wrappedValue ? "收起" : (defensive ? "展开 ›" : "二阵 · 三阵 ›")) {
                    expanded.wrappedValue.toggle()
                }
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Theme.muted)
            }
            lineupRows(teams.first ?? [], tier: 1)
            if expanded.wrappedValue {
                if teams.indices.contains(1) { lineupRows(teams[1], tier: 2) }
                if teams.indices.contains(2) { lineupRows(teams[2], tier: 3) }
            }
        }
        .padding(10)
        .deskCard()
    }

    private func lineupRows(_ players: [SeasonAwardPlayer], tier: Int) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(players.enumerated()), id: \.element.playerID) { index, player in
                let slotGroups = AwardSelectionGroup.rosterOrder
                let fallbackGroup = slotGroups.indices.contains(index) ? slotGroups[index] : nil
                let group = player.selectionGroup ?? fallbackGroup
                PlayerDetailButton(playerID: player.playerID, season: season, team: team) {
                    HStack(spacing: 6) {
                        Text(group?.title ?? "\(tier)阵")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 30, alignment: .leading)
                        PlayerThumb(playerID: player.playerID, name: player.name, width: 26, height: 31)
                        Text(player.name)
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                        Text(player.teamName)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text(String(format: "%.1f", player.value))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.win)
                    }
                    .frame(minHeight: 36)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func leaderRow(_ leader: SeasonLeader) -> some View {
        PlayerDetailButton(playerID: leader.player.playerID, season: season, team: team) {
            HStack(spacing: 7) {
                Text(leader.category.title)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 32, alignment: .leading)
                PlayerThumb(playerID: leader.player.playerID, name: leader.player.name, width: 25, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(leader.player.name).font(.system(size: 10, weight: .bold)).lineLimit(1)
                    Text(leader.player.teamName).font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
                }
                Spacer()
                Text(String(format: "%.1f", leader.perGame))
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.win)
            }
            .frame(minHeight: 36)
        }
        .buttonStyle(.plain)
    }

    private func recognitionRow(_ recognition: SeasonAwardRecognition) -> some View {
        Group {
            if let player = recognition.player {
                PlayerDetailButton(playerID: player.playerID, season: season, team: team) {
                    HStack {
                        Text(player.name).font(.system(size: 10, weight: .semibold))
                        Spacer()
                        Text(recognition.title).font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
                    }
                    .frame(minHeight: 27)
                }
            } else {
                HStack {
                    Text(recognition.coach?.name ?? "教练").font(.system(size: 10, weight: .semibold))
                    Spacer()
                    Text(recognition.title).font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
                }
                .frame(minHeight: 27)
            }
        }
        .buttonStyle(.plain)
    }

    private func summarySectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(Theme.muted)
    }

    private func yearLabel(_ year: Int) -> String {
        "\(year)–\(String(format: "%02d", (year + 1) % 100))"
    }

    private func average(_ total: Int, _ games: Int) -> String {
        games > 0 ? String(format: "%.1f", Double(total) / Double(games)) : "0.0"
    }

    private func money(_ salary: Int) -> String {
        String(format: "$%.1fM", Double(salary) / 1_000_000)
    }
}
