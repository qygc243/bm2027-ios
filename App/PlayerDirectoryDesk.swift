import BMCore
import SwiftUI

@MainActor
struct PlayerDirectoryDesk: View {
    let season: Season
    let team: Team
    @ObservedObject var game: GameController
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore

    @State private var query = ""
    @State private var scope: PlayerDirectoryScope = .all
    @State private var selectedPosition: Position? = nil
    @State private var ageBand: PlayerDirectoryAgeBand = .all
    @State private var minOverall = 0
    @State private var sort: PlayerDirectorySort = .overall
    @State private var ascending = false
    @State private var showFilterDropdown = false
    @State private var detailPlayer: Player? = nil
    @State private var displayLimit = 60

    private var currentSeason: Season {
        game.season ?? season
    }

    private var filter: PlayerDirectoryFilter {
        PlayerDirectoryFilter(
            query: query,
            scope: scope,
            position: selectedPosition,
            ageBand: ageBand,
            minOverall: minOverall
        )
    }

    private var entries: [PlayerDirectoryEntry] {
        currentSeason.playerDirectory(filter: filter, sort: sort, ascending: ascending)
    }

    private var filterSummaryText: String {
        var parts: [String] = []
        if scope != .all { parts.append(shortScopeTitle(scope)) }
        if let pos = selectedPosition { parts.append(pos.code) }
        if ageBand != .all { parts.append(ageBand.rawValue) }
        if minOverall > 0 { parts.append("\(minOverall)+") }
        if parts.isEmpty { return "筛选" }
        if parts.count <= 2 { return parts.joined(separator: "·") }
        return "\(parts[0])+\(parts.count - 1)"
    }

    private func shortScopeTitle(_ s: PlayerDirectoryScope) -> String {
        switch s {
        case .all: return "全联盟"
        case .freeAgents: return "自由"
        case .expiring: return "到期"
        case .injured: return "伤病"
        case .watched: return "关注"
        case .userTeam: return "本队"
        }
    }

    var body: some View {
        let allEntries = entries
        let visibleEntries = Array(allEntries.prefix(displayLimit))
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 10) {
                toolbar
                sortTabBar
                summaryStrip(total: allEntries.count)
                if visibleEntries.isEmpty {
                    emptyCard
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(visibleEntries.enumerated()), id: \.element.id) { idx, entry in
                            playerRow(entry)
                            if idx < visibleEntries.count - 1 {
                                Divider()
                                    .overlay(Theme.line)
                                    .padding(.horizontal, 12)
                            }
                        }
                    }
                    .deskCard()

                    if allEntries.count > displayLimit {
                        Button {
                            displayLimit += 60
                        } label: {
                            Text("加载更多（还有 \(allEntries.count - displayLimit) 名）")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Theme.mint)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .deskCard()
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.bottom, 16)

            if showFilterDropdown {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.9)) {
                            showFilterDropdown = false
                        }
                    }

                filterDropdown
                    .padding(.top, 44)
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
            PlayerDetailSheet(playerID: player.id, season: currentSeason, team: team)
                .environmentObject(assets)
                .environmentObject(themeStore)
                .environmentObject(game)
        }
        .onChange(of: query) { _ in displayLimit = 60 }
        .onChange(of: scope) { _ in displayLimit = 60 }
        .onChange(of: selectedPosition) { _ in displayLimit = 60 }
        .onChange(of: ageBand) { _ in displayLimit = 60 }
        .onChange(of: minOverall) { _ in displayLimit = 60 }
        .onChange(of: sort) { _ in displayLimit = 60 }
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-debugPlayersFilter") {
                scope = .expiring
                minOverall = 80
                showFilterDropdown = true
            }
        }
    }

    // MARK: - Row 1: Search + Filter Button

    private var toolbar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                TextField("搜索球员或球队...", text: $query)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.muted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.line, lineWidth: 1))

            Button {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                    showFilterDropdown.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    if filter.hasActiveFilters {
                        Circle()
                            .fill(Theme.mint)
                            .frame(width: 6, height: 6)
                    }
                    Text(filterSummaryText)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .rotationEffect(.degrees(showFilterDropdown ? 180 : 0))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8.5)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(showFilterDropdown ? Theme.mint.opacity(0.65) : Theme.line, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Row 2: Borderless Underline Sort Bar

    private var sortTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                ForEach(PlayerDirectorySort.allCases) { item in
                    let selected = (sort == item)
                    Button {
                        withAnimation(.easeInOut(duration: 0.14)) {
                            if sort == item {
                                ascending.toggle()
                            } else {
                                sort = item
                                ascending = (item == .age)
                            }
                        }
                    } label: {
                        VStack(spacing: 5) {
                            HStack(spacing: 2) {
                                Text(item.rawValue)
                                    .font(.system(size: 13.5, weight: selected ? .bold : .semibold))
                                if selected {
                                    Text(ascending ? "↑" : "↓")
                                        .font(.system(size: 11.5, weight: .bold))
                                }
                            }
                            .foregroundStyle(selected ? Theme.mint : Theme.muted)
                            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                .fill(selected ? Theme.mint : Color.clear)
                                .frame(height: 2.5)
                        }
                        .padding(.top, 2)
                    }
                    .buttonStyle(.plain)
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

    private func summaryStrip(total: Int) -> some View {
        HStack {
            Text("共 \(total) 名球员 · 已关注 \(currentSeason.watchlist.count) 人")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Theme.muted)
            Spacer()
            Text("点击或长按看详情")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Player Row

    private func playerRow(_ entry: PlayerDirectoryEntry) -> some View {
        HStack(spacing: 10) {
            PlayerThumb(playerID: entry.id, name: entry.player.name, width: 34, height: 42)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(entry.player.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    if let badge = rowBadge(entry) {
                        Text(badge.text)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(badge.fg)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(badge.bg, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                }
                Text("\(entry.teamName) · \(entry.player.position.code) · \(entry.player.age)岁 · \(entry.contractSummary)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 1) {
                Text(primaryMetricValue(entry))
                    .font(.system(size: 17, weight: .heavy).monospacedDigit())
                    .foregroundStyle(primaryMetricColor(entry))
                Text(secondaryMetricValue(entry))
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.muted)
            }
            .frame(minWidth: 44, alignment: .trailing)

            Button {
                Task { await game.toggleWatchlist(entry.id) }
            } label: {
                Image(systemName: entry.isWatched ? "star.fill" : "star")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(entry.isWatched ? Color(red: 0.94, green: 0.71, blue: 0.16) : Theme.muted.opacity(0.65))
                    .frame(width: 28, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(entry.isWatched ? "取消关注" : "关注球员")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(entry.isUserTeam ? Theme.mint.opacity(0.09) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            detailPlayer = entry.player
        }
        .onLongPressGesture {
            detailPlayer = entry.player
        }
    }

    private func rowBadge(_ entry: PlayerDirectoryEntry) -> (text: String, fg: Color, bg: Color)? {
        if entry.injuryDays > 0 {
            return ("伤停 \(entry.injuryDays) 天", Color(red: 0.88, green: 0.32, blue: 0.32), Color(red: 0.88, green: 0.32, blue: 0.32).opacity(0.16))
        }
        if entry.isUserTeam {
            return ("本队", Theme.mint, Theme.mint.opacity(0.16))
        }
        if entry.isFreeAgent {
            return ("自由球员", Color(red: 0.28, green: 0.58, blue: 0.96), Color(red: 0.28, green: 0.58, blue: 0.96).opacity(0.16))
        }
        if entry.isExpiring {
            return ("到期", Color(red: 0.85, green: 0.58, blue: 0.09), Color(red: 0.94, green: 0.71, blue: 0.16).opacity(0.18))
        }
        return nil
    }

    private func primaryMetricValue(_ entry: PlayerDirectoryEntry) -> String {
        switch sort {
        case .overall: return "\(entry.player.rating)"
        case .potential: return PotentialGrade.label(for: entry.player.potential)
        case .age: return "\(entry.player.age)"
        case .salary: return PlayerDirectoryEntry.formatWan(entry.effectiveSalary)
        case .points: return entry.gamesPlayed > 0 ? String(format: "%.1f", entry.pointsPerGame) : "—"
        case .rebounds: return entry.gamesPlayed > 0 ? String(format: "%.1f", entry.reboundsPerGame) : "—"
        case .assists: return entry.gamesPlayed > 0 ? String(format: "%.1f", entry.assistsPerGame) : "—"
        }
    }

    private func secondaryMetricValue(_ entry: PlayerDirectoryEntry) -> String {
        switch sort {
        case .overall: return "潜 \(PotentialGrade.label(for: entry.player.potential))"
        default: return "综 \(entry.player.rating)"
        }
    }

    private func primaryMetricColor(_ entry: PlayerDirectoryEntry) -> Color {
        switch sort {
        case .overall: return entry.player.rating >= 90 ? Theme.mint : Theme.ink
        case .potential: return entry.player.potential >= 10 ? Theme.mint : Theme.ink
        case .points, .rebounds, .assists: return entry.gamesPlayed > 0 ? Theme.mint : Theme.muted
        default: return Theme.ink
        }
    }

    // MARK: - Floating Top-Right Filter Dropdown

    private var filterDropdown: some View {
        let cols3 = Array(repeating: GridItem(.flexible(), spacing: 5), count: 3)
        let cols4 = Array(repeating: GridItem(.flexible(), spacing: 5), count: 4)
        let minOptions = [(0, "全部"), (75, "75+"), (80, "80+"), (85, "85+")]

        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("范围")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    if filter.hasActiveFilters {
                        Button("重置") {
                            scope = .all
                            selectedPosition = nil
                            ageBand = .all
                            minOverall = 0
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.mint)
                    }
                }
                LazyVGrid(columns: cols3, spacing: 5) {
                    ForEach(PlayerDirectoryScope.allCases) { item in
                        dropdownOption(item.rawValue, selected: scope == item) {
                            scope = item
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("位置")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.muted)
                LazyVGrid(columns: cols3, spacing: 5) {
                    dropdownOption("全部", selected: selectedPosition == nil) {
                        selectedPosition = nil
                    }
                    ForEach(Position.allCases, id: \.self) { pos in
                        dropdownOption(pos.code, selected: selectedPosition == pos) {
                            selectedPosition = pos
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("年龄")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.muted)
                LazyVGrid(columns: cols4, spacing: 5) {
                    ForEach(PlayerDirectoryAgeBand.allCases) { band in
                        dropdownOption(band.rawValue, selected: ageBand == band) {
                            ageBand = band
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("最低综评")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.muted)
                LazyVGrid(columns: cols4, spacing: 5) {
                    ForEach(minOptions, id: \.0) { val, label in
                        dropdownOption(label, selected: minOverall == val) {
                            minOverall = val
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 244)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.24), radius: 16, x: 0, y: 8)
    }

    private func dropdownOption(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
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

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "person.2.slash")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Theme.muted)
            Text("没有符合条件的球员")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.ink)
            if filter.hasActiveFilters || !query.isEmpty {
                Button("清空筛选条件") {
                    query = ""
                    scope = .all
                    selectedPosition = nil
                    ageBand = .all
                    minOverall = 0
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.mint)
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .deskCard()
    }
}

// MARK: - Watchlist Desk (更多 → 我的关注)

@MainActor
struct WatchlistDesk: View {
    let season: Season
    let team: Team
    @ObservedObject var game: GameController
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.dismiss) private var dismiss

    @State private var detailPlayer: Player? = nil

    private var currentSeason: Season {
        game.season ?? season
    }

    private var entries: [PlayerDirectoryEntry] {
        currentSeason.watchlistEntries()
    }

    private var summary: WatchlistSummary {
        currentSeason.watchlistSummary()
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    kpiStrip
                    if entries.isEmpty {
                        emptyWatchlistCard
                    } else {
                        ForEach(entries) { entry in
                            watchlistCard(entry)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle("我的关注")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    dismiss()
                    game.openPlayerDirectory()
                } label: {
                    Text("+ 球员库")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(Theme.mint)
                }
            }
        }
        .sheet(item: $detailPlayer) { player in
            PlayerDetailSheet(playerID: player.id, season: currentSeason, team: team)
                .environmentObject(assets)
                .environmentObject(themeStore)
                .environmentObject(game)
        }
    }

    private var kpiStrip: some View {
        HStack(spacing: 0) {
            kpiCell(value: "\(summary.total)", label: "已关注", color: Theme.ink)
            Divider().overlay(Theme.line).frame(height: 32)
            kpiCell(value: "\(summary.expiring)", label: "到期合同", color: Color(red: 0.88, green: 0.61, blue: 0.1))
            Divider().overlay(Theme.line).frame(height: 32)
            kpiCell(value: "\(summary.freeAgents)", label: "自由球员", color: Theme.mint)
            Divider().overlay(Theme.line).frame(height: 32)
            kpiCell(value: "\(summary.injured)", label: "伤病", color: Color(red: 0.88, green: 0.32, blue: 0.32))
        }
        .padding(.vertical, 12)
        .deskCard()
    }

    private func kpiCell(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 20, weight: .heavy).monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private func watchlistCard(_ entry: PlayerDirectoryEntry) -> some View {
        let status = statusBadge(entry)
        return VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 11) {
                PlayerThumb(playerID: entry.id, name: entry.player.name, width: 44, height: 54)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center, spacing: 6) {
                        Text(entry.player.name)
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Button {
                            Task { await game.toggleWatchlist(entry.id) }
                        } label: {
                            Image(systemName: "star.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(Color(red: 0.94, green: 0.71, blue: 0.16))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("取消关注")
                    }

                    Text("\(entry.teamName) · \(entry.player.position.code) · \(entry.player.age)岁 · 综评 \(entry.player.rating) / 潜 \(PotentialGrade.label(for: entry.player.potential))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)

                    HStack {
                        Text(entry.contractDetail)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Text(status.text)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(status.fg)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(status.bg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }

            Divider().overlay(Theme.line)

            HStack(spacing: 8) {
                Text(entry.seasonStatLine)
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                Spacer(minLength: 4)
                quickActionButton(entry)
            }
        }
        .padding(13)
        .deskCard()
        .contentShape(Rectangle())
        .onTapGesture {
            detailPlayer = entry.player
        }
        .onLongPressGesture {
            detailPlayer = entry.player
        }
    }

    @ViewBuilder
    private func quickActionButton(_ entry: PlayerDirectoryEntry) -> some View {
        if entry.isFreeAgent {
            Button {
                dismiss()
                Task { await game.openFreeAgency() }
            } label: {
                Text("去自由市场")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.mint)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Theme.mint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        } else if !entry.isUserTeam && currentSeason.tradeWindowOpen {
            Button {
                dismiss()
                game.initiateTrade(partnerTeamID: entry.player.teamID, targetPlayerID: entry.id)
            } label: {
                Text("发起交易")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.mint)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Theme.mint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        } else {
            Button {
                detailPlayer = entry.player
            } label: {
                Text("查看详情")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Theme.tab, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func statusBadge(_ entry: PlayerDirectoryEntry) -> (text: String, fg: Color, bg: Color) {
        if entry.injuryDays > 0 {
            return ("伤停 \(entry.injuryDays) 天", Color(red: 0.88, green: 0.32, blue: 0.32), Color(red: 0.88, green: 0.32, blue: 0.32).opacity(0.16))
        }
        if entry.isFreeAgent {
            return ("自由球员", Color(red: 0.28, green: 0.58, blue: 0.96), Color(red: 0.28, green: 0.58, blue: 0.96).opacity(0.16))
        }
        if entry.isExpiring {
            return ("到期", Color(red: 0.85, green: 0.58, blue: 0.09), Color(red: 0.94, green: 0.71, blue: 0.16).opacity(0.18))
        }
        return ("健康", Theme.mint, Theme.mint.opacity(0.15))
    }

    private var emptyWatchlistCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "star.circle")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(Theme.muted)
            Text("还没有关注任何球员")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text("在联盟球员库或球员详情页点亮星标，即可在这里追踪合同到期、伤病和赛季表现。")
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
            Button {
                dismiss()
                game.openPlayerDirectory()
            } label: {
                Text("前往联盟球员库")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(Theme.mint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .deskCard()
    }
}
