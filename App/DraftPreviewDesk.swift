import BMCore
import SwiftUI

private enum DraftPreviewTab: String, CaseIterable, Identifiable {
    case bigBoard = "新秀大榜"
    case mockDraft = "模拟顺位 · 乐透"

    var id: String { rawValue }
}

@MainActor
struct DraftPreviewDesk: View {
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.colorScheme) private var colorScheme

    let season: Season
    let team: Team
    @ObservedObject var game: GameController

    @State private var tab: DraftPreviewTab = .bigBoard
    @State private var filter = DraftProspectFilter()
    @State private var sort: DraftProspectSort = .mockRank
    @State private var ascending: Bool = true
    @State private var showFilterPopover = false
    @State private var inspectedPlayerID: Int?
    @State private var didApplyDebugArgs = false

    private var watchlist: Set<Int> {
        Set(season.watchlist)
    }

    private var summary: DraftPreviewSummary {
        season.draftPreviewSummary(watchlist: watchlist)
    }

    private var prospects: [DraftProspectEntry] {
        season.draftProspectBoard(
            filter: filter,
            sort: sort,
            ascending: ascending,
            watchlist: watchlist
        )
    }

    private var mockSlots: [MockDraftSlot] {
        season.mockDraftFirstRound(watchlist: watchlist)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    bannerCard
                    segmentBar

                    if tab == .bigBoard {
                        searchAndFilterBar
                        sortTabs
                        bigBoardMetaRow
                        bigBoardList
                    } else {
                        mockDraftMetaRow
                        mockDraftList
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(Theme.background.ignoresSafeArea())

            if showFilterPopover && tab == .bigBoard {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture { closeFilter() }

                filterPopover
                    .padding(.top, 180)
                    .padding(.trailing, 14)
                    .transition(
                        .asymmetric(
                            insertion: .opacity
                                .combined(with: .scale(scale: 0.94, anchor: .topTrailing))
                                .combined(with: .offset(y: -8)),
                            removal: .opacity
                                .combined(with: .scale(scale: 0.96, anchor: .topTrailing))
                                .combined(with: .offset(y: -4))
                        )
                    )
                    .zIndex(20)
            }
        }
        .navigationTitle("\(String(summary.draftYear)) 选秀前瞻")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Text(countdownLabel)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
        }
        .sheet(isPresented: Binding(
            get: { inspectedPlayerID != nil },
            set: { if !$0 { inspectedPlayerID = nil } }
        )) {
            if let playerID = inspectedPlayerID {
                PlayerDetailSheet(
                    playerID: playerID,
                    season: season,
                    team: team
                )
                .environmentObject(assets)
                .environmentObject(avatars)
                .environmentObject(themeStore)
                .environmentObject(game)
            }
        }
        .onAppear {
            applyDebugArgumentsIfNeeded()
        }
    }

    private var countdownLabel: String {
        if summary.isDraftFinished {
            return "本届已完成"
        }
        if summary.isOrderAnnounced {
            return summary.daysUntilDraft > 0 ? "距选秀 \(summary.daysUntilDraft) 天" : "选秀日"
        }
        return summary.daysUntilLottery > 0 ? "距抽签 \(summary.daysUntilLottery) 天" : "乐透抽签"
    }

    private var bannerCard: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(tab == .bigBoard ? "本队本届签位（\(team.name)）" : (summary.isOrderAnnounced ? "本届选秀顺位已公布" : "模拟顺位依据当前战绩实时更新"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.mint)

                if tab == .bigBoard {
                    Text(userPicksText)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                        .minimumScaleFactor(0.86)
                    Text("\(String(summary.draftYear)) 届共 \(summary.prospectCount) 名参选新秀 · 已关注 \(summary.watchedCount) 人")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                } else {
                    Text(summary.isOrderAnnounced ? "1–30 顺位已锁定 · 已同步交易选秀权归属" : "1–14 顺位为乐透区 · 抽签日确定最终顺位")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.86)
                    Text("已包含已交易选秀权归属 · 含状元与前四概率")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 4)
            Text(tab == .bigBoard ? "\(summary.userPicks.count) 枚签" : (summary.isOrderAnnounced ? "已确定" : "乐透预测"))
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.mint)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Theme.active, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Theme.mint.opacity(0.28))
                }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .deskCard()
    }

    private var userPicksText: String {
        if summary.userPicks.isEmpty {
            return "本队暂未持有 \(String(summary.draftYear)) 届选秀权"
        }
        return summary.userPicks.map(\.shortLabel).joined(separator: " · ")
    }

    private var segmentBar: some View {
        HStack(spacing: 6) {
            ForEach(DraftPreviewTab.allCases) { item in
                let isSelected = tab == item
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        tab = item
                        showFilterPopover = false
                    }
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(isSelected ? .white : Theme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            isSelected ? Theme.mint : Color.clear,
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.line)
        }
    }

    private var searchAndFilterBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.muted)
                TextField("搜索新秀姓名、国籍或类型...", text: $filter.query)
                    .font(.system(size: 13.5))
                    .foregroundStyle(Theme.ink)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                if !filter.query.isEmpty {
                    Button {
                        filter.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.muted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 38)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Theme.line)
            }

            Button {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                    showFilterPopover.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    if filter.activeCount > 0 {
                        Circle()
                            .fill(Theme.mint)
                            .frame(width: 6, height: 6)
                    }
                    Text(filter.compactLabel)
                        .font(.system(size: 12.5, weight: .bold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .rotationEffect(.degrees(showFilterPopover ? 180 : 0))
                }
                .foregroundStyle(filter.activeCount > 0 || showFilterPopover ? Theme.mint : Theme.ink)
                .padding(.horizontal, 11)
                .frame(height: 38)
                .background(
                    filter.activeCount > 0 || showFilterPopover ? Theme.active : Theme.panel,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(filter.activeCount > 0 || showFilterPopover ? Theme.mint.opacity(0.38) : Theme.line)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var sortTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                ForEach(DraftProspectSort.allCases) { item in
                    let isSelected = sort == item
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            if sort == item {
                                ascending.toggle()
                            } else {
                                sort = item
                                ascending = item.defaultAscending
                            }
                        }
                    } label: {
                        VStack(spacing: 5) {
                            HStack(spacing: 2) {
                                Text(item.rawValue)
                                if isSelected {
                                    Text(ascending ? "↑" : "↓")
                                        .font(.system(size: 11, weight: .bold))
                                }
                            }
                            .font(.system(size: 13, weight: isSelected ? .bold : .semibold))
                            .foregroundStyle(isSelected ? Theme.mint : Theme.muted)

                            Rectangle()
                                .fill(isSelected ? Theme.mint : Color.clear)
                                .frame(height: 2)
                                .cornerRadius(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
        }
        .overlay(alignment: .bottom) {
            Divider().overlay(Theme.line)
        }
    }

    private var bigBoardMetaRow: some View {
        HStack {
            Text("共 \(prospects.count) 名新秀 · \(String(summary.draftYear)) 届")
            Spacer()
            Text("点击或长按看详情")
        }
        .font(.system(size: 11.5, weight: .semibold))
        .foregroundStyle(Theme.muted)
        .padding(.horizontal, 2)
    }

    private var bigBoardList: some View {
        Group {
            if prospects.isEmpty {
                VStack(spacing: 8) {
                    Text(summary.isDraftFinished ? "本届选秀已完成，下届新秀将在换季后生成" : "没有符合筛选条件的新秀")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                    if filter.activeCount > 0 || !filter.query.isEmpty {
                        Button("重置筛选") {
                            filter = DraftProspectFilter()
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.mint)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
                .deskCard()
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(prospects.enumerated()), id: \.element.id) { index, entry in
                        prospectRow(entry)
                        if index < prospects.count - 1 {
                            Divider().overlay(Theme.line)
                        }
                    }
                }
                .deskCard()
            }
        }
    }

    private func prospectRow(_ entry: DraftProspectEntry) -> some View {
        let p = entry.player
        let isTop = entry.mockRank <= 3
        let isWatched = entry.isWatched

        return HStack(spacing: 10) {
            Text("\(entry.mockRank)")
                .font(.system(size: 13, weight: .heavy).monospacedDigit())
                .foregroundStyle(isTop ? Theme.gold : Theme.muted)
                .frame(width: 24)

            rookieThumb(player: p, highlight: isTop)

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 5) {
                    Text(p.name)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text(p.position.code)
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(isTop ? Theme.mint : Theme.muted)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(isTop ? Theme.active : Theme.chip, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                Text("\(p.age)岁 · \(p.nationality) · \(entry.archetype)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(p.rating)")
                    .font(.system(size: 16, weight: .heavy).monospacedDigit())
                    .foregroundStyle(p.rating >= 78 ? Theme.mint : Theme.ink)
                Text("潜 \(PotentialGrade.label(for: p.potential))")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(p.potential >= 10 ? Theme.gold : Theme.muted)
            }

            Button {
                Task { await game.toggleWatchlist(p.id) }
            } label: {
                Image(systemName: isWatched ? "star.fill" : "star")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isWatched ? Color(red: 0.94, green: 0.71, blue: 0.16) : Theme.muted.opacity(0.6))
                    .frame(width: 28, height: 32)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture {
            inspectedPlayerID = p.id
        }
        .onLongPressGesture {
            inspectedPlayerID = p.id
        }
    }

    @ViewBuilder
    private func rookieThumb(player: Player, highlight: Bool) -> some View {
        if avatars.image(for: player.id, assets: assets) != nil {
            PlayerThumb(playerID: player.id, name: player.name, width: 36, height: 42)
                .environmentObject(assets)
                .environmentObject(avatars)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(highlight ? Theme.active : Theme.chip)
                    .overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(highlight ? Theme.mint.opacity(0.35) : Theme.line)
                    }
                Text(player.position.code)
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(highlight ? Theme.mint : Theme.ink)
            }
            .frame(width: 36, height: 42)
        }
    }

    private var mockDraftMetaRow: some View {
        HStack {
            Text("\(String(summary.draftYear)) 首轮\(summary.isOrderAnnounced ? "顺位" : "预测")（30 顺位）")
            Spacer()
            Text(summary.isOrderAnnounced ? "已确定顺位" : "状元概率 / 前四")
        }
        .font(.system(size: 11.5, weight: .semibold))
        .foregroundStyle(Theme.muted)
        .padding(.horizontal, 2)
    }

    private var mockDraftList: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(mockSlots.enumerated()), id: \.element.id) { index, slot in
                mockSlotRow(slot)
                if index < mockSlots.count - 1 {
                    Divider().overlay(Theme.line)
                }
            }
        }
        .deskCard()
    }

    private func mockSlotRow(_ slot: MockDraftSlot) -> some View {
        let isTop = slot.pickNumber <= 3
        let ownerTeam = season.team(slot.ownerTeamID)

        return HStack(spacing: 10) {
            Text("#\(slot.pickNumber)")
                .font(.system(size: 13, weight: .heavy).monospacedDigit())
                .foregroundStyle(isTop ? Theme.gold : Theme.muted)
                .frame(width: 28, alignment: .leading)

            if let ownerTeam {
                TeamMark(team: ownerTeam, size: 30, bare: true)
                    .environmentObject(assets)
            }

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 5) {
                    Text(slot.ownerTeamName)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    if slot.isUserPick {
                        slotBadge("本队", fg: Theme.mint, bg: Theme.active)
                    }
                    if slot.isTraded {
                        slotBadge("原属 \(slot.originTeamName)", fg: Color(red: 0.37, green: 0.65, blue: 0.98), bg: Color(red: 0.37, green: 0.65, blue: 0.98).opacity(0.16))
                    }
                }
                if let prospect = slot.projectedProspect {
                    let p = prospect.player
                    Text("预计：\(p.name) · \(p.position.code) · \(p.rating) / 潜 \(PotentialGrade.label(for: p.potential))")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.84)
                } else {
                    Text("战绩：\(slot.originWins)胜\(slot.originLosses)负")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 2) {
                if let top1 = slot.top1OddsPercent, let top4 = slot.top4OddsPercent {
                    Text(String(format: "%.1f%%", top1))
                        .font(.system(size: 12.5, weight: .heavy).monospacedDigit())
                        .foregroundStyle(Theme.mint)
                    Text(String(format: "前四 %.0f%%", top4))
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                } else {
                    Text("\(slot.originWins)-\(slot.originLosses)")
                        .font(.system(size: 12, weight: .bold).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                    Text(slot.isLockedOrder ? "已锁定" : "非乐透")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(slot.isUserPick ? Theme.active.opacity(0.55) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            if let pid = slot.projectedProspect?.id {
                inspectedPlayerID = pid
            }
        }
        .onLongPressGesture {
            if let pid = slot.projectedProspect?.id {
                inspectedPlayerID = pid
            }
        }
    }

    private func slotBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .heavy))
            .foregroundStyle(fg)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(bg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    private var filterPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("位置")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button("重置") {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        filter.position = nil
                        filter.potential = .all
                        filter.minRating = .all
                    }
                }
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(Theme.mint)
                .buttonStyle(.plain)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                filterChip("全部", selected: filter.position == nil) {
                    filter.position = nil
                }
                ForEach(Position.allCases, id: \.self) { pos in
                    filterChip(pos.code, selected: filter.position == pos) {
                        filter.position = pos
                    }
                }
            }

            Text("潜力评级")
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(Theme.muted)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(DraftPotentialFilter.allCases) { item in
                    filterChip(item.rawValue, selected: filter.potential == item) {
                        filter.potential = item
                    }
                }
            }

            Text("最低综评")
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(Theme.muted)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(DraftMinRatingFilter.allCases) { item in
                    filterChip(item.label, selected: filter.minRating == item) {
                        filter.minRating = item
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 248)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.line)
        }
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.42 : 0.14),
            radius: 18,
            x: 0,
            y: 10
        )
    }

    private func filterChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.14)) {
                action()
            }
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(selected ? .white : Theme.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(selected ? Theme.mint : Theme.chip, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func closeFilter() {
        withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
            showFilterPopover = false
        }
    }

    private func applyDebugArgumentsIfNeeded() {
        guard !didApplyDebugArgs else { return }
        didApplyDebugArgs = true
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-debugDraftPreviewMock") {
            tab = .mockDraft
        }
        if args.contains("-debugDraftPreviewFilter") {
            tab = .bigBoard
            filter.position = .pointGuard
            filter.potential = .aOrBetter
            showFilterPopover = true
        }
    }
}
