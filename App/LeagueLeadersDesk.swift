import BMCore
import SwiftUI

private enum LeaderBoardMode: String, CaseIterable {
    case players = "球员榜"
    case teams = "球队榜"
}

@MainActor
struct LeagueLeadersDesk: View {
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore

    let season: Season
    let team: Team
    @ObservedObject var game: GameController

    @State private var mode: LeaderBoardMode = .players
    @State private var postseason = false
    @State private var perGame = true
    @State private var selectedPosition: Position? = nil
    @State private var playerMetric: PlayerLeaderMetric = .points
    @State private var teamMetric: TeamLeaderMetric = .pointsFor
    @State private var showFilterPopover = false
    @State private var detailPlayer: Player? = nil

    private var hasNonDefaultFilter: Bool {
        postseason || (mode == .players && (!perGame || selectedPosition != nil))
    }

    private var filterSummaryText: String {
        var parts = [postseason ? "季后赛" : "常规赛"]
        if mode == .players {
            parts.append(perGame ? "场均" : "总计")
            if let pos = selectedPosition {
                parts.append(pos.code)
            }
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 10) {
                toolbar
                metricTabBar
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        if mode == .players {
                            playerBoardContent
                        } else {
                            teamBoardContent
                        }
                    }
                    .padding(.bottom, 16)
                }
            }

            if showFilterPopover {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.9)) {
                            showFilterPopover = false
                        }
                    }

                filterDropdown
                    .padding(.top, 42)
                    .transition(
                        .asymmetric(
                            insertion: .opacity
                                .combined(with: .scale(scale: 0.94, anchor: .topTrailing))
                                .combined(with: .offset(y: -6)),
                            removal: .opacity
                                .combined(with: .scale(scale: 0.96, anchor: .topTrailing))
                                .combined(with: .offset(y: -4))
                        )
                    )
                    .zIndex(20)
            }
        }
        .sheet(item: $detailPlayer) { player in
            PlayerDetailSheet(playerID: player.id, season: season, team: team)
                .environmentObject(assets)
                .environmentObject(themeStore)
        }
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-debugLeadersTeams") {
                mode = .teams
                teamMetric = .pointDiff
            } else if args.contains("-debugLeadersThreePct") {
                mode = .players
                playerMetric = .threePointPct
            }
            if args.contains("-debugLeadersFilter") {
                showFilterPopover = true
            }
        }
    }

    // MARK: - Toolbar (Row 1)

    private var toolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(LeaderBoardMode.allCases, id: \.self) { item in
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            mode = item
                        }
                    } label: {
                        Text(item.rawValue)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(mode == item ? .white : Theme.muted)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(
                                mode == item ? Theme.mint : Color.clear,
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.line, lineWidth: 1))

            Spacer()

            Button {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                    showFilterPopover.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    if hasNonDefaultFilter {
                        Circle()
                            .fill(Theme.mint)
                            .frame(width: 6, height: 6)
                    }
                    Text(filterSummaryText)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .rotationEffect(.degrees(showFilterPopover ? 180 : 0))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(showFilterPopover ? Theme.mint.opacity(0.6) : Theme.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Borderless Underline Metric Bar (Row 2)

    private var metricTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                if mode == .players {
                    ForEach(PlayerLeaderMetric.allCases) { metric in
                        underlineTab(metric.title, selected: playerMetric == metric) {
                            playerMetric = metric
                        }
                    }
                } else {
                    ForEach(TeamLeaderMetric.allCases) { metric in
                        underlineTab(metric.title, selected: teamMetric == metric) {
                            teamMetric = metric
                        }
                    }
                }
            }
            .padding(.horizontal, 2)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
        }
    }

    private func underlineTab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Text(title)
                    .font(.system(size: 13.5, weight: selected ? .heavy : .semibold))
                    .foregroundStyle(selected ? Theme.mint : Theme.muted)
                Rectangle()
                    .fill(selected ? Theme.mint : Color.clear)
                    .frame(height: 2.5)
                    .clipShape(Capsule())
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Player Leaderboard

    @ViewBuilder
    private var playerBoardContent: some View {
        let entries = season.playerLeaders(
            metric: playerMetric,
            postseason: postseason,
            perGame: perGame,
            position: selectedPosition,
            limit: 50
        )

        if entries.isEmpty {
            emptyStateCard
        } else {
            let showPodium = selectedPosition == nil && entries.count >= 3
            if showPodium {
                podiumView(topThree: Array(entries.prefix(3)))
            }

            let listEntries = showPodium ? Array(entries.dropFirst(3)) : entries

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text("#")
                        .frame(width: 24, alignment: .center)
                    Text("球员")
                    Spacer()
                    Text("场次")
                        .frame(width: 34, alignment: .trailing)
                    Text(playerMetric.columnTitle(perGame: perGame))
                        .frame(width: 82, alignment: .trailing)
                }
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .overlay(alignment: .bottom) { Divider().overlay(Theme.line) }

                ForEach(Array(listEntries.enumerated()), id: \.element.id) { idx, entry in
                    if idx > 0 {
                        Divider().overlay(Theme.line)
                    }
                    playerRow(entry)
                }

                Divider().overlay(Theme.line)
                Text(playerMetric.footerNote(perGame: perGame))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
            }
            .deskCard()
        }
    }

    private func podiumView(topThree: [PlayerLeaderEntry]) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            podiumCard(topThree[1], rankLabel: "#2", accent: Theme.ink, badgeBg: Theme.line, isFirst: false)
            podiumCard(topThree[0], rankLabel: "#1 榜首", accent: Theme.gold, badgeBg: Theme.warm, isFirst: true)
            podiumCard(topThree[2], rankLabel: "#3", accent: Color(red: 0.83, green: 0.57, blue: 0.32), badgeBg: Theme.warm, isFirst: false)
        }
    }

    private func podiumCard(_ entry: PlayerLeaderEntry, rankLabel: String, accent: Color, badgeBg: Color, isFirst: Bool) -> some View {
        Button {
            openPlayer(entry.playerID)
        } label: {
            VStack(spacing: 5) {
                Text(rankLabel)
                    .font(.system(size: 10.5, weight: .heavy))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(badgeBg, in: Capsule())

                PlayerThumb(playerID: entry.playerID, name: entry.name, width: 42, height: 50)

                Text(entry.name)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text("\(entry.teamName) · \(entry.position.code)")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)

                Text(entry.formattedValue)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isFirst ? Theme.gold : Theme.mint)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(isFirst ? Theme.warm.opacity(0.65) : Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(isFirst ? Theme.gold.opacity(0.7) : Theme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onLongPressGesture {
            openPlayer(entry.playerID)
        }
    }

    private func playerRow(_ entry: PlayerLeaderEntry) -> some View {
        let isMyTeam = entry.teamID == team.id
        return Button {
            openPlayer(entry.playerID)
        } label: {
            HStack(spacing: 8) {
                Text("\(entry.rank)")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(rankColor(entry.rank))
                    .frame(width: 24, alignment: .center)

                PlayerThumb(playerID: entry.playerID, name: entry.name, width: 32, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(entry.name)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        if isMyTeam {
                            Text("本队")
                                .font(.system(size: 9.5, weight: .heavy))
                                .foregroundStyle(Theme.mint)
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 1)
                                .background(Theme.active, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(Theme.mint.opacity(0.5), lineWidth: 0.7))
                        }
                    }
                    Text("\(entry.teamName) · \(entry.position.code) · 综评 \(entry.rating)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Text("\(entry.games)")
                    .font(.system(size: 12.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.muted)
                    .frame(width: 34, alignment: .trailing)

                VStack(alignment: .trailing, spacing: 1) {
                    Text(entry.formattedValue)
                        .font(.system(size: 15.5, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.mint)
                    Text(entry.secondaryText)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                .frame(width: 82, alignment: .trailing)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(isMyTeam ? Theme.active.opacity(0.65) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onLongPressGesture {
            openPlayer(entry.playerID)
        }
    }

    // MARK: - Team Leaderboard

    @ViewBuilder
    private var teamBoardContent: some View {
        let entries = season.teamLeaders(metric: teamMetric, postseason: postseason)
        if entries.isEmpty {
            emptyStateCard
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text("#")
                        .frame(width: 24, alignment: .center)
                    Text("球队")
                    Spacer()
                    Text("已赛")
                        .frame(width: 34, alignment: .trailing)
                    Text(teamMetric.columnTitle)
                        .frame(width: 82, alignment: .trailing)
                }
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .overlay(alignment: .bottom) { Divider().overlay(Theme.line) }

                ForEach(Array(entries.enumerated()), id: \.element.id) { idx, entry in
                    if idx > 0 {
                        Divider().overlay(Theme.line)
                    }
                    teamRow(entry)
                }

                Divider().overlay(Theme.line)
                Text("共 \(entries.count) 支球队 · 场均失分按由低到高排序")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
            }
            .deskCard()
        }
    }

    private func teamRow(_ entry: TeamLeaderEntry) -> some View {
        let isMyTeam = entry.teamID == team.id
        let teamObj = season.teams.first(where: { $0.id == entry.teamID })
        let confText = entry.conference == .east ? "东部" : "西部"
        return HStack(spacing: 8) {
            Text("\(entry.rank)")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(rankColor(entry.rank))
                .frame(width: 24, alignment: .center)

            if let teamObj {
                TeamMark(team: teamObj, size: 30, bare: true)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(entry.teamName)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    if isMyTeam {
                        Text("本队")
                            .font(.system(size: 9.5, weight: .heavy))
                            .foregroundStyle(Theme.mint)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(Theme.active, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(Theme.mint.opacity(0.5), lineWidth: 0.7))
                    }
                }
                Text("\(confText)第 \(entry.conferenceRank) · \(entry.wins) 胜 \(entry.losses) 负")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text("\(entry.games)")
                .font(.system(size: 12.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.muted)
                .frame(width: 34, alignment: .trailing)

            VStack(alignment: .trailing, spacing: 1) {
                Text(entry.formattedValue)
                    .font(.system(size: 15.5, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.mint)
                Text(entry.secondaryText)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            .frame(width: 82, alignment: .trailing)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .background(isMyTeam ? Theme.active.opacity(0.65) : Color.clear)
    }

    // MARK: - Floating Top-Right Filter Dropdown

    private var filterDropdown: some View {
        let posColumns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 3)
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("赛事阶段")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    if hasNonDefaultFilter {
                        Button("重置") {
                            postseason = false
                            perGame = true
                            selectedPosition = nil
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.mint)
                    }
                }
                HStack(spacing: 6) {
                    filterOptionButton("常规赛", selected: !postseason) { postseason = false }
                    filterOptionButton("季后赛", selected: postseason) { postseason = true }
                }
            }

            if mode == .players {
                VStack(alignment: .leading, spacing: 5) {
                    Text("统计方式")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.muted)
                    HStack(spacing: 6) {
                        filterOptionButton("场均", selected: perGame) { perGame = true }
                        filterOptionButton("总计", selected: !perGame) { perGame = false }
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("位置筛选")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.muted)
                    LazyVGrid(columns: posColumns, spacing: 5) {
                        filterOptionButton("全部", selected: selectedPosition == nil) { selectedPosition = nil }
                        ForEach(Position.allCases, id: \.self) { pos in
                            filterOptionButton(pos.code, selected: selectedPosition == pos) { selectedPosition = pos }
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 224)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Theme.line, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.22), radius: 16, x: 0, y: 8)
    }

    private func filterOptionButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(selected ? .white : Theme.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(
                    selected ? Theme.mint : Theme.background,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helpers

    private var emptyStateCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 28))
                .foregroundStyle(Theme.muted)
            Text(postseason ? "本赛季季后赛尚未开打" : "暂无符合条件的数据")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text(postseason ? "进入季后赛后将自动统计各项数据榜" : "推进赛程或放宽筛选条件即可查看")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .deskCard()
    }

    private func rankColor(_ rank: Int) -> Color {
        switch rank {
        case 1: return Theme.gold
        case 2: return Theme.ink
        case 3: return Color(red: 0.83, green: 0.57, blue: 0.32)
        default: return Theme.muted
        }
    }

    private func openPlayer(_ playerID: Int) {
        if let found = season.players.first(where: { $0.id == playerID }) {
            detailPlayer = found
        }
    }
}
