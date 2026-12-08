import BMCore
import SwiftUI

@MainActor
struct NewsCenterEntryRow: View {
    let entry: NewsCenterEntry
    let season: Season
    let team: Team
    var compact: Bool = false
    var onTap: (() -> Void)?

    var body: some View {
        if let onTap {
            Button(action: onTap) {
                rowBody
            }
            .buttonStyle(.plain)
        } else {
            rowBody
        }
    }

    private var rowBody: some View {
        HStack(spacing: 11) {
            leadingVisual
                .frame(width: 44, alignment: .center)

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.headline)
                    .font(.system(size: compact ? 13.5 : 14.5, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if let detail = entry.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                HStack(spacing: 6) {
                    tagPill(entry.tag, tone: entry.tagTone)
                    if compact {
                        Text(seasonDateLabel(entry.date, includeWeekday: false))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .padding(.top, 2)
            }

            Spacer(minLength: 4)

            trailingAccessory
        }
        .padding(.vertical, compact ? 9 : 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var leadingVisual: some View {
        switch entry.payload {
        case .game(_, let opponentTeamID):
            if let opponent = season.team(opponentTeamID) {
                TeamMark(team: opponent, size: 38, bare: true)
            } else {
                iconBox("basketball.fill", tone: .neutral)
            }
        case .highlight(_, let line):
            PlayerThumb(playerID: line.playerID, name: line.playerName, width: 38, height: 46)
        case .injury(let injury, _):
            if let player = season.players.first(where: { $0.id == injury.playerID }) {
                PlayerThumb(playerID: player.id, name: player.name, width: 38, height: 46)
            } else {
                iconBox("cross.case.fill", tone: .gold)
            }
        case .trade(let record):
            dualTeamBadge(teamA: record.teamA, teamB: record.teamB)
        case .tradeSummary:
            iconBox("arrow.left.arrow.right", tone: .mint)
        case .freeAgency(_, let playerID, let teamID, let isSummary):
            if let playerID, let player = season.players.first(where: { $0.id == playerID }) {
                PlayerThumb(playerID: player.id, name: player.name, width: 38, height: 46)
            } else if let teamID, let matchedTeam = season.team(teamID) {
                TeamMark(team: matchedTeam, size: 36, bare: true)
            } else {
                iconBox(isSummary ? "arrow.left.arrow.right" : "dollarsign", tone: .blue)
            }
        case .renewal:
            iconBox("doc.text.fill", tone: .blue)
        case .draft:
            iconBox("star.fill", tone: .mint)
        case .postseasonSeries(let winnerID, let loserID, _, _, _, let isFinals):
            if isFinals {
                iconBox("trophy.fill", tone: .gold)
            } else {
                dualTeamBadge(teamA: winnerID, teamB: loserID)
            }
        case .award(let playerID, _):
            if let playerID, let player = season.players.first(where: { $0.id == playerID }) {
                PlayerThumb(playerID: player.id, name: player.name, width: 38, height: 46)
            } else {
                iconBox("trophy.fill", tone: .gold)
            }
        case .retirement(let retiree):
            PlayerThumb(playerID: retiree.playerID, name: retiree.name, width: 38, height: 46)
        case .retirementSummary(let total, _, _):
            Text("\(total)")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.gold)
                .frame(width: 38, height: 38)
                .background(Theme.warm, in: RoundedRectangle(cornerRadius: 11))
        }
    }

    @ViewBuilder
    private var trailingAccessory: some View {
        if let badge = entry.resultBadge {
            VStack(alignment: .trailing, spacing: 3) {
                Text(badge)
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(badgeForeground(entry.resultBadgeTone ?? .neutral))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(badgeBackground(entry.resultBadgeTone ?? .neutral), in: RoundedRectangle(cornerRadius: 7))
                if let score = entry.scoreLabel {
                    Text(score)
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.muted)
                }
            }
        } else if let score = entry.scoreLabel {
            VStack(alignment: .trailing, spacing: 2) {
                Text(score)
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                if onTap != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
            }
        } else if onTap != nil {
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
    }

    private func dualTeamBadge(teamA: Int, teamB: Int) -> some View {
        HStack(spacing: 1) {
            if let first = season.team(teamA) {
                TeamMark(team: first, size: 20, bare: true)
            }
            if let second = season.team(teamB) {
                TeamMark(team: second, size: 20, bare: true)
            }
        }
        .frame(width: 44, height: 38)
        .background(Theme.tab, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line)
        }
    }

    private func iconBox(_ symbol: String, tone: NewsBadgeTone) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(badgeForeground(tone))
            .frame(width: 38, height: 38)
            .background(badgeBackground(tone), in: RoundedRectangle(cornerRadius: 11))
    }

    private func tagPill(_ text: String, tone: NewsBadgeTone) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .bold))
            .foregroundStyle(badgeForeground(tone))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(badgeBackground(tone), in: RoundedRectangle(cornerRadius: 6))
    }

    private func badgeForeground(_ tone: NewsBadgeTone) -> Color {
        switch tone {
        case .neutral: return Theme.muted
        case .mint: return Theme.mint
        case .gold: return Theme.gold
        case .blue: return Color(red: 0.29, green: 0.61, blue: 0.94)
        case .red: return Theme.loss
        }
    }

    private func badgeBackground(_ tone: NewsBadgeTone) -> Color {
        switch tone {
        case .neutral: return Theme.tab
        case .mint: return Theme.active
        case .gold: return Theme.warm
        case .blue: return Color(red: 0.29, green: 0.61, blue: 0.94).opacity(0.16)
        case .red: return Theme.loss.opacity(0.15)
        }
    }
}

@MainActor
struct AllNewsSheet: View {
    let season: Season
    let team: Team
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedFilter: NewsCenterFilter = .all
    @State private var shownResult: GameResult?
    @State private var playerDetailRequest: PlayerDetailRequest?
    @State private var shownTrade: TradeRecord?
    @State private var showTransitionDesk = false
    @State private var showSeasonSummary = false

    private struct DayGroup: Identifiable {
        let date: Date
        let entries: [NewsCenterEntry]
        var id: Date { date }
    }

    var body: some View {
        let rawEntries = season.newsCenterEntries(filter: selectedFilter)
        let hero = selectedFilter == .all ? season.featuredNewsHeadline() : nil
        let feedEntries = hero.map { featured in
            rawEntries.filter { $0.id != featured.id }
        } ?? rawEntries
        let groups = groupedByDate(feedEntries)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    headerBar(count: rawEntries.count)
                    filterBar

                    if let hero {
                        heroBanner(hero)
                    }

                    if groups.isEmpty && hero == nil {
                        emptyState
                    } else {
                        ForEach(groups) { group in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(seasonDateLabel(group.date, includeWeekday: true))
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(Theme.muted)
                                    Spacer()
                                    Text("\(group.entries.count) 条")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(Theme.muted)
                                }
                                .padding(.horizontal, 4)

                                VStack(spacing: 0) {
                                    ForEach(Array(group.entries.enumerated()), id: \.element.id) { index, entry in
                                        NewsCenterEntryRow(
                                            entry: entry,
                                            season: season,
                                            team: team,
                                            onTap: isInteractive(entry) ? { handleTap(entry) } : nil
                                        )
                                        if index < group.entries.count - 1 {
                                            Divider().overlay(Theme.line)
                                        }
                                    }
                                }
                                .padding(.horizontal, 13)
                                .deskCard()
                            }
                        }

                        Text("点比赛看技术统计 · 点球员看详情 · 交易可查看筹码明细")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 4)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .font(.system(size: 15, weight: .semibold))
                }
            }
            .navigationDestination(isPresented: $showTransitionDesk) {
                SeasonTransitionDesk(season: season, archives: game.archives, team: team)
                    .environmentObject(game)
                    .navigationBarTitleDisplayMode(.inline)
            }
            .navigationDestination(isPresented: $showSeasonSummary) {
                SeasonSummaryDesk(season: season, archives: game.archives, team: team)
                    .environmentObject(game)
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheet(item: $shownResult) { result in
            ResultSheet(result: result, season: season, team: team)
        }
        .sheet(item: $shownTrade) { record in
            NewsTradeDetailSheet(
                record: record,
                season: season,
                team: team,
                onSelectPlayer: { playerID in
                    shownTrade = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        playerDetailRequest = PlayerDetailRequest(playerID: playerID)
                    }
                },
                onOpenTradeTab: {
                    shownTrade = nil
                    dismiss()
                    game.desk = .trade
                }
            )
            .environmentObject(themeStore)
            .environmentObject(assets)
        }
        .fullScreenCover(item: $playerDetailRequest) { request in
            PlayerDetailSheet(
                playerID: request.playerID,
                season: season,
                team: team,
                initialTab: request.initialTab
            )
            .environmentObject(themeStore)
            .environmentObject(assets)
        }
    }

    private func headerBar(count: Int) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("新闻中心")
                    .font(.system(size: 26, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(Theme.ink)
                Text(subtitleText)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            Text("共 \(count) 条")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line)
                }
        }
    }

    private var subtitleText: String {
        switch selectedFilter {
        case .all:
            let seasonTitle = "\(season.leagueCalendar.startYear)–\(String(season.leagueCalendar.startYear + 1).suffix(2)) 赛季"
            return "\(seasonTitle) · \(seasonDateLabel(season.currentDate, includeWeekday: false))"
        case .team:
            return "\(team.name) · 仅看本队动态"
        case .market:
            return "交易、自由市场签约与续约"
        case .injury:
            return "本队全部伤病与联盟核心伤情"
        case .league:
            return "高光表现、季后赛、奖项、选秀与退役"
        }
    }

    private var filterBar: some View {
        HStack(spacing: 3) {
            ForEach(NewsCenterFilter.allCases, id: \.self) { filter in
                let selected = selectedFilter == filter
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        selectedFilter = filter
                    }
                } label: {
                    Text(filter.rawValue)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(selected ? Theme.onAccent : Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 33)
                        .background(selected ? Theme.mint : .clear, in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line)
        }
    }

    private func heroBanner(_ entry: NewsCenterEntry) -> some View {
        Button {
            handleTap(entry)
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 7) {
                    Text(entry.tag)
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.mint, in: RoundedRectangle(cornerRadius: 6))
                    Text(seasonDateLabel(entry.date, includeWeekday: false) + " · 头条")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.muted)
                }

                HStack(spacing: 12) {
                    heroVisual(entry)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.headline)
                            .font(.system(size: 15.5, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if let detail = entry.detail, !detail.isEmpty {
                            Text(detail)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(Theme.muted)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(13)
            .background(
                LinearGradient(
                    colors: [Theme.active, Theme.panel],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 16)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.accentBorder)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func heroVisual(_ entry: NewsCenterEntry) -> some View {
        switch entry.payload {
        case .trade(let record):
            HStack(spacing: 2) {
                if let first = season.team(record.teamA) {
                    TeamMark(team: first, size: 24, bare: true)
                }
                if let second = season.team(record.teamB) {
                    TeamMark(team: second, size: 24, bare: true)
                }
            }
            .frame(width: 58, height: 42)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 11))
            .overlay {
                RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.line)
            }
        case .highlight(_, let line):
            PlayerThumb(playerID: line.playerID, name: line.playerName, width: 42, height: 50)
        case .retirement(let retiree):
            PlayerThumb(playerID: retiree.playerID, name: retiree.name, width: 42, height: 50)
        default:
            Image(systemName: "trophy.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.gold)
                .frame(width: 48, height: 48)
                .background(Theme.warm, in: RoundedRectangle(cornerRadius: 13))
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(emptyTitle)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text("模拟比赛或推进赛季后，这里会自动收录相关动态。")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .padding(.horizontal, 15)
        .deskCard()
    }

    private var emptyTitle: String {
        switch selectedFilter {
        case .all: return "还没有新闻"
        case .team: return "本队暂时没有新闻"
        case .market: return "本季暂无交易或签约动态"
        case .injury: return "目前没有重要伤病报告"
        case .league: return "暂无高光表现或联盟大事"
        }
    }

    private func groupedByDate(_ entries: [NewsCenterEntry]) -> [DayGroup] {
        var orderedDates: [Date] = []
        var map: [Date: [NewsCenterEntry]] = [:]
        for entry in entries {
            if map[entry.date] == nil {
                orderedDates.append(entry.date)
            }
            map[entry.date, default: []].append(entry)
        }
        return orderedDates.map { DayGroup(date: $0, entries: map[$0] ?? []) }
    }

    private func isInteractive(_ entry: NewsCenterEntry) -> Bool {
        switch entry.payload {
        case .game, .highlight, .injury, .trade, .tradeSummary, .draft, .postseasonSeries, .retirement, .retirementSummary:
            return true
        case .freeAgency(_, let playerID, _, _):
            return playerID != nil
        case .award(let playerID, _):
            return playerID != nil
        case .renewal:
            return false
        }
    }

    private func handleTap(_ entry: NewsCenterEntry) {
        switch entry.payload {
        case .game(let result, _), .highlight(let result, _):
            shownResult = result
        case .injury(let injury, _):
            playerDetailRequest = PlayerDetailRequest(playerID: injury.playerID)
        case .trade(let record):
            shownTrade = record
        case .tradeSummary:
            dismiss()
            game.desk = .trade
        case .freeAgency(_, let playerID, _, _):
            if let playerID {
                playerDetailRequest = PlayerDetailRequest(playerID: playerID)
            }
        case .renewal:
            break
        case .draft:
            dismiss()
            Task { await game.openDraft() }
        case .postseasonSeries(_, _, _, _, _, let isFinals):
            if isFinals && season.summary != nil {
                showSeasonSummary = true
            } else {
                dismiss()
                game.openPostseasonBracket()
            }
        case .award(let playerID, _):
            if let playerID {
                playerDetailRequest = PlayerDetailRequest(playerID: playerID)
            }
        case .retirement(let retiree):
            playerDetailRequest = PlayerDetailRequest(playerID: retiree.playerID)
        case .retirementSummary:
            showTransitionDesk = true
        }
    }
}

@MainActor
private struct NewsTradeDetailSheet: View {
    let record: TradeRecord
    let season: Season
    let team: Team
    let onSelectPlayer: (Int) -> Void
    let onOpenTradeTab: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let teamA = season.team(record.teamA)
        let teamB = season.team(record.teamB)
        let teamAName = teamA?.name ?? "球队"
        let teamBName = teamB?.name ?? "球队"

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        if let teamA { TeamMark(team: teamA, size: 36, bare: true) }
                        Text(teamAName)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Theme.mint)
                        if let teamB { TeamMark(team: teamB, size: 36, bare: true) }
                        Text(teamBName)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .deskCard()

                    VStack(alignment: .leading, spacing: 0) {
                        assetGroup(title: "\(teamAName)得到", assets: record.teamAReceived)
                        Divider().overlay(Theme.line)
                        assetGroup(title: "\(teamBName)得到", assets: record.teamBReceived)
                    }
                    .padding(.horizontal, 14)
                    .deskCard()

                    Button(action: onOpenTradeTab) {
                        Text("前往交易页查看全部记录")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(Theme.mint, in: RoundedRectangle(cornerRadius: 13))
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("交易明细")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func assetGroup(title: String, assets: [TradeAssetSnapshot]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(Theme.muted)
            ForEach(Array(assets.enumerated()), id: \.offset) { _, asset in
                switch asset {
                case .player(let player):
                    Button {
                        onSelectPlayer(player.id)
                    } label: {
                        HStack(spacing: 10) {
                            PlayerThumb(playerID: player.id, name: player.name, width: 34, height: 42)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(player.name)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Theme.ink)
                                Text("\(player.position.code) · 综评 \(player.rating)")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Theme.muted)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                case .pick(let pick):
                    HStack(spacing: 10) {
                        Text(pick.round == 1 ? "首轮" : "次轮")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(Theme.mint)
                            .frame(width: 34, height: 34)
                            .background(Theme.active, in: RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(pick.draftYear) \(pick.round == 1 ? "首轮签" : "次轮签")")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Theme.ink)
                            if let origin = season.team(pick.originalTeamID)?.name {
                                Text("原属 \(origin)")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                        Spacer()
                    }
                }
            }
        }
        .padding(.vertical, 12)
    }
}
