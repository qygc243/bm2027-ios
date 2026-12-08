import BMCore
import SwiftUI

struct CoachDirectoryDesk: View {
    let season: Season
    let team: Team
    @ObservedObject var game: GameController

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.colorScheme) private var colorScheme

    @State private var query = ""
    @State private var scope: CoachDirectoryScope = .all
    @State private var minSkill: CoachSkillFilter = .all
    @State private var style: CoachStyleBias = .all
    @State private var sort: CoachDirectorySort = .techLevel
    @State private var ascending = false
    @State private var showFilterDropdown = false
    @State private var selectedEntry: CoachDirectoryEntry?
    @State private var didApplyDebugArgs = false

    private var filter: CoachDirectoryFilter {
        CoachDirectoryFilter(
            query: query,
            scope: scope,
            minSkill: minSkill,
            style: style
        )
    }

    private var summary: CoachDirectorySummary {
        season.coachDirectorySummary()
    }

    private var entries: [CoachDirectoryEntry] {
        season.coachDirectory(
            filter: filter,
            sort: sort,
            ascending: ascending,
            archives: game.archives
        )
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                toolbar
                    .padding(.bottom, 6)

                sortBar
                    .padding(.bottom, 6)

                summaryHeader
                    .padding(.bottom, 8)

                if entries.isEmpty {
                    emptyState
                } else {
                    coachList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if showFilterDropdown {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                            showFilterDropdown = false
                        }
                    }
                    .zIndex(10)

                filterDropdown
                    .padding(.top, 46)
                    .padding(.trailing, 2)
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
                    .zIndex(11)
            }
        }
        .onAppear(perform: applyDebugArgsIfNeeded)
        .sheet(item: $selectedEntry) { entry in
            CoachDetailSheet(
                entry: entry,
                season: season,
                game: game
            )
            .environmentObject(assets)
            .environmentObject(themeStore)
            .presentationDetents([.fraction(0.68), .large])
            .presentationDragIndicator(.visible)
        }
    }

    private func applyDebugArgsIfNeeded() {
        guard !didApplyDebugArgs else { return }
        didApplyDebugArgs = true
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-debugCoachesFilter") {
            scope = .freeAgent
            minSkill = .sOrAbove
            showFilterDropdown = true
        } else if args.contains("-debugCoachesDetail") {
            let list = entries
            if let kerr = list.first(where: { $0.coach.name.contains("科尔") }) ?? list.first {
                selectedEntry = kerr
            }
        }
    }

    // MARK: - Top Search + Floating Filter Button

    private var toolbar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                TextField("搜索教练或球队...", text: $query)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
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
            .frame(height: 38)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Theme.line)
            }

            Button {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                    showFilterDropdown.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    if filter.isActive {
                        Circle()
                            .fill(Theme.mint)
                            .frame(width: 6, height: 6)
                        Text(filter.activeSummary)
                            .font(.system(size: 12.5, weight: .bold))
                            .lineLimit(1)
                    } else {
                        Text("筛选")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .rotationEffect(.degrees(showFilterDropdown ? 180 : 0))
                }
                .foregroundStyle((filter.isActive || showFilterDropdown) ? Theme.mint : Theme.ink)
                .padding(.horizontal, 12)
                .frame(height: 38)
                .background(
                    (filter.isActive || showFilterDropdown) ? Theme.active : Theme.panel,
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder((filter.isActive || showFilterDropdown) ? Theme.accentBorder : Theme.line)
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Borderless Underline Sort Bar

    private var sortBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(CoachDirectorySort.allCases, id: \.self) { item in
                    let isSelected = sort == item
                    Button {
                        if sort == item {
                            ascending.toggle()
                        } else {
                            sort = item
                            ascending = item.defaultAscending
                        }
                    } label: {
                        VStack(spacing: 5) {
                            HStack(spacing: 2) {
                                Text(item.title)
                                    .font(.system(size: 13.5, weight: isSelected ? .bold : .semibold))
                                if isSelected {
                                    Text(ascending ? "↑" : "↓")
                                        .font(.system(size: 11.5, weight: .heavy))
                                }
                            }
                            .foregroundStyle(isSelected ? Theme.mint : Theme.muted)

                            Capsule()
                                .fill(isSelected ? Theme.mint : Color.clear)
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
                .frame(height: 0.75)
        }
    }

    private var summaryHeader: some View {
        HStack {
            Text(
                filter.isActive || !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "筛选结果 \(entries.count) / \(summary.totalCount) 名教练"
                    : "共 \(summary.totalCount) 名教练 · 自由教练 \(summary.freeAgentCount) 人"
            )
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.muted)
            Spacer()
            Text("点击查看战术详情")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Coach List

    private var coachList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    coachRow(entry)
                    if index < entries.count - 1 {
                        Divider()
                            .overlay(Theme.line)
                            .padding(.leading, 62)
                    }
                }
            }
            .deskCard()
            .padding(.bottom, 18)
        }
        .scrollIndicators(.hidden)
    }

    private func coachRow(_ entry: CoachDirectoryEntry) -> some View {
        let levelGrade = CoachSkillGrade.label(for: entry.coach.techLevel)
        let devGrade = CoachSkillGrade.label(for: entry.coach.techDev)
        let isTopLevel = entry.coach.techLevel >= 2
        let isTopDev = entry.coach.techDev >= 2

        return HStack(spacing: 11) {
            CoachAvatar(
                coach: entry.coach,
                team: entry.isFreeAgent ? nil : season.team(entry.coach.teamID),
                width: 40,
                height: 44,
                cornerRadius: 10,
                showTeamCornerBadge: true
            )
            .environmentObject(assets)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(entry.coach.name)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)

                    if entry.isUserTeam {
                        rowTag("本队", fg: Theme.mint, bg: Theme.active)
                    } else if entry.isFreeAgent {
                        rowTag("自由", fg: Color(red: 0.37, green: 0.65, blue: 0.98), bg: Color(red: 0.37, green: 0.65, blue: 0.98).opacity(0.16))
                    } else if entry.isExpiring {
                        rowTag("到期", fg: Theme.gold, bg: Theme.warm)
                    }
                }

                Text(rowSubtitle(entry))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 4) {
                Text("执教 \(levelGrade)")
                    .font(.system(size: 12.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(isTopLevel ? Theme.mint : Theme.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        isTopLevel ? Theme.active : Theme.chip,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                    .overlay {
                        if isTopLevel {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(Theme.accentBorder)
                        }
                    }

                HStack(spacing: 3) {
                    Text("培养 \(devGrade)")
                        .font(.system(size: 11.5, weight: isTopDev ? .bold : .semibold))
                        .foregroundStyle(isTopDev ? Theme.gold : Theme.muted)
                    Text("· \(entry.styleTag)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(entry.isUserTeam ? Theme.active.opacity(0.45) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            selectedEntry = entry
        }
        .onLongPressGesture(minimumDuration: 0.38) {
            selectedEntry = entry
        }
    }

    private func rowTag(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(fg)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 2)
            .background(bg, in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
    }

    private func rowSubtitle(_ entry: CoachDirectoryEntry) -> String {
        if entry.isFreeAgent {
            return "自由教练 · 执教\(entry.coach.yearsCoached)季 · \(entry.coach.age)岁"
        }
        let rec = entry.gamesPlayed > 0 ? "\(entry.wins)胜\(entry.losses)负" : "未开赛"
        let sal = formatCoachWan(entry.coach.salary)
        return "\(entry.teamName) · \(rec) · \(entry.coach.age)岁 · \(sal)/\(entry.coach.contractYears)年"
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Text("没有符合条件的教练")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text("调整搜索关键词或右上角筛选条件再试。")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.muted)
            if filter.isActive || !query.isEmpty {
                Button("重置筛选") {
                    query = ""
                    scope = .all
                    minSkill = .all
                    style = .all
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.mint)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .deskCard()
    }

    // MARK: - Floating Top-Right Filter Dropdown

    private var filterDropdown: some View {
        let cols2 = Array(repeating: GridItem(.flexible(), spacing: 6), count: 2)
        let cols3 = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

        return VStack(alignment: .leading, spacing: 11) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("范围")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    if filter.isActive {
                        Button("重置") {
                            scope = .all
                            minSkill = .all
                            style = .all
                        }
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Theme.mint)
                    }
                }
                LazyVGrid(columns: cols2, spacing: 6) {
                    ForEach(CoachDirectoryScope.allCases, id: \.self) { item in
                        dropdownOption(item.title, selected: scope == item) {
                            scope = item
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("执教评级")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Theme.muted)
                LazyVGrid(columns: cols3, spacing: 6) {
                    ForEach(CoachSkillFilter.allCases, id: \.self) { item in
                        dropdownOption(item.title, selected: minSkill == item) {
                            minSkill = item
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("战术偏向")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Theme.muted)
                LazyVGrid(columns: cols3, spacing: 6) {
                    ForEach(CoachStyleBias.allCases, id: \.self) { item in
                        dropdownOption(item.title, selected: style == item) {
                            style = item
                        }
                    }
                }
            }
        }
        .padding(13)
        .frame(width: 264)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Theme.line)
        }
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.55 : 0.16),
            radius: 22,
            x: 0,
            y: 10
        )
    }

    private func dropdownOption(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(selected ? Theme.onAccent : Theme.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(
                    selected ? Theme.mint : Theme.chip,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Coach Detail Sheet

@MainActor
private struct CoachDetailSheet: View {
    let entry: CoachDirectoryEntry
    let season: Season
    @ObservedObject var game: GameController

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.dismiss) private var dismiss

    private var canOpenFreeAgency: Bool {
        entry.isFreeAgent && season.isFreeAgencySigningWindow
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    heroCard
                    tacticalCard
                    honorsCard
                    if canOpenFreeAgency {
                        freeAgencyButton
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("教练详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.mint)
                }
            }
        }
    }

    private var heroCard: some View {
        let levelGrade = CoachSkillGrade.label(for: entry.coach.techLevel)
        let devGrade = CoachSkillGrade.label(for: entry.coach.techDev)
        let recordText = entry.isFreeAgent
            ? "自由教练"
            : (entry.gamesPlayed > 0 ? "本季 \(entry.wins)胜\(entry.losses)负" : "本季未开赛")

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                CoachAvatar(
                    coach: entry.coach,
                    team: entry.isFreeAgent ? nil : season.team(entry.coach.teamID),
                    width: 54,
                    height: 60,
                    cornerRadius: 12,
                    showTeamCornerBadge: true
                )
                .environmentObject(assets)

                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.coach.name)
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                    Text(
                        entry.isFreeAgent
                            ? "自由教练 · \(entry.coach.age)岁 · 执教 \(entry.coach.yearsCoached) 季"
                            : "\(entry.teamName)主教练 · \(entry.coach.age)岁 · 执教 \(entry.coach.yearsCoached) 季"
                    )
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    Text(
                        entry.isFreeAgent
                            ? "当前自由身，可在自由市场窗口签约"
                            : "合同 \(formatCoachWan(entry.coach.salary))/年 · 剩 \(entry.coach.contractYears) 年"
                    )
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 7) {
                heroPill("执教 \(levelGrade)", fg: Theme.mint, bg: Theme.active)
                heroPill("培养 \(devGrade)", fg: Theme.gold, bg: Theme.warm)
                heroPill(recordText, fg: Theme.ink, bg: Theme.chip)
            }
        }
        .padding(14)
        .deskCard()
    }

    private func heroPill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(fg)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var tacticalCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("战术偏向")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(entry.detailStyleSummary)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(Theme.mint)
            }

            ForEach(entry.tacticalMetrics) { metric in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(metric.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(metric.value) · \(metric.descriptor)")
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(metric.isStrength ? Theme.mint : Theme.muted)
                    }

                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Theme.chip)
                            Capsule()
                                .fill(metric.isStrength ? Theme.mint : Theme.muted.opacity(0.45))
                                .frame(width: max(12, proxy.size.width * metric.normalized))
                        }
                    }
                    .frame(height: 6.5)
                }
            }
        }
        .padding(14)
        .deskCard()
    }

    private var honorsCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("本档荣誉与忠诚度")
                .font(.system(size: 14.5, weight: .bold))
                .foregroundStyle(Theme.ink)

            HStack {
                honorItem("总冠军", value: "\(entry.championships) 次")
                Spacer()
                honorItem("最佳教练", value: "\(entry.coyAwards) 次")
                Spacer()
                honorItem("忠诚度", value: LoyaltyGrade.label(for: entry.coach.loyalty))
            }
        }
        .padding(14)
        .deskCard()
    }

    private func honorItem(_ label: String, value: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.system(size: 13.5, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
        }
    }

    private var freeAgencyButton: some View {
        Button {
            dismiss()
            Task { await game.openFreeAgency() }
        } label: {
            Text("去自由市场签约")
                .font(.system(size: 14.5, weight: .bold))
                .foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private func formatCoachWan(_ salary: Int) -> String {
    if salary <= 0 { return "自由身" }
    let wan = Int((Double(salary) / 10_000.0).rounded())
    return "\(wan)万"
}

struct CoachAvatar: View {
    @EnvironmentObject private var assets: AssetLibrary
    let coach: Coach
    let team: Team?
    var width: CGFloat = 40
    var height: CGFloat = 44
    var cornerRadius: CGFloat = 10
    var showTeamCornerBadge: Bool = true

    var body: some View {
        let photo = assets.coachImage(coach.id)
        ZStack(alignment: .bottomTrailing) {
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height, alignment: .top)
                    .background(Theme.chip)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(Theme.line)
                    }
            } else if let team {
                TeamMark(team: team, size: width, bare: true)
                    .environmentObject(assets)
                    .frame(width: width, height: height)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color(red: 0.37, green: 0.65, blue: 0.98).opacity(0.16))
                        .overlay {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .strokeBorder(Color(red: 0.37, green: 0.65, blue: 0.98).opacity(0.32))
                        }
                    Text("自")
                        .font(.system(size: width * 0.42, weight: .heavy))
                        .foregroundStyle(Color(red: 0.37, green: 0.65, blue: 0.98))
                }
                .frame(width: width, height: height)
            }

            if showTeamCornerBadge, photo != nil, let team {
                TeamMark(team: team, size: max(16, width * 0.38), bare: true)
                    .environmentObject(assets)
                    .padding(1.5)
                    .background(Theme.panel, in: Circle())
                    .overlay { Circle().strokeBorder(Theme.line, lineWidth: 0.75) }
                    .offset(x: 4, y: 4)
            }
        }
        .frame(width: width, height: height)
    }
}
