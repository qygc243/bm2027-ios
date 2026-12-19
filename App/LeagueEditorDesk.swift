import BMCore
import SwiftUI

private enum LeagueEditorTab: Int, CaseIterable, Identifiable {
    case rulesAndTeams
    case playerLibrary
    case draftClass
    case payrollOverview

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .rulesAndTeams: return "球队规则"
        case .playerLibrary: return "球员库"
        case .draftClass: return "选秀名单"
        case .payrollOverview: return "薪资"
        }
    }
}

private enum ConferenceFilter: Int, CaseIterable, Identifiable {
    case all, east, west
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .all: "全部 30 队"
        case .east: "东部 15"
        case .west: "西部 15"
        }
    }
}

private func formatBillionSalary(_ amount: Int) -> String {
    let absVal = abs(amount)
    let sign = amount < 0 ? "-" : ""
    if absVal >= 100_000_000 {
        return String(format: "%@$%.2f亿", sign, Double(absVal) / 100_000_000.0)
    } else if absVal >= 10_000 {
        let wan = Int((Double(absVal) / 10_000.0).rounded())
        return "\(sign)$\(wan.formatted(.number.grouping(.automatic)))万"
    }
    return "\(sign)$\(absVal)"
}

private func formatCapStep(_ amount: Int) -> String {
    String(format: "$%.2f 亿", Double(amount) / 100_000_000.0)
}

// MARK: - League Editor Desk

@MainActor
struct LeagueEditorDesk: View {
    let season: Season
    let team: Team
    let isModal: Bool
    let initialTab: Int
    let initialEditTeamID: Int?

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss

    @State private var tab: LeagueEditorTab
    @State private var selectedDifficulty: LeagueDifficulty
    @State private var sliderCap: Double
    @State private var payrollSort: LeaguePayrollSort = .payroll
    @State private var payrollAscending = false
    @State private var expandedTeamID: Int? = nil
    @State private var editingTeam: Team? = nil
    @State private var inspectPlayer: Player? = nil

    init(
        season: Season,
        team: Team,
        isModal: Bool = false,
        initialTab: Int = 0,
        initialEditTeamID: Int? = nil
    ) {
        self.season = season
        self.team = team
        self.isModal = isModal
        self.initialTab = initialTab
        self.initialEditTeamID = initialEditTeamID
        _tab = State(initialValue: LeagueEditorTab(rawValue: initialTab) ?? .rulesAndTeams)
        _selectedDifficulty = State(initialValue: season.difficulty)
        _sliderCap = State(initialValue: Double(season.salaryCap))
    }

    private var currentSeason: Season { game.season ?? season }
    private var currentTeam: Team { currentSeason.team(currentSeason.userTeamID) ?? team }

    private var overview: LeaguePayrollOverview {
        currentSeason.leaguePayrollOverview(sort: payrollSort, ascending: payrollAscending)
    }

    var body: some View {
        let _ = themeStore.revision
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                if isModal {
                    modalTopBar
                }
                tabBar
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        switch tab {
                        case .rulesAndTeams:
                            globalRulesCard
                            teamsEditorCard
                        case .playerLibrary:
                            PlayerLibrarySection(season: currentSeason)
                        case .draftClass:
                            DraftClassEditorSection(season: currentSeason)
                        case .payrollOverview:
                            payrollKpiCard
                            payrollSortBar
                            payrollListCard
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
            }
        }
        .swipeBackToDismiss(enabled: isModal)
        .navigationTitle(isModal ? "" : "联盟编辑")
        .onAppear {
            if let tid = initialEditTeamID, let found = currentSeason.team(tid) {
                editingTeam = found
            }
        }
        .onChange(of: currentSeason.salaryCap) { newVal in
            let clamped = Double(newVal)
            if abs(sliderCap - clamped) > 100_000 {
                sliderCap = clamped
            }
        }
        .onChange(of: currentSeason.difficulty) { newDiff in
            selectedDifficulty = newDiff
        }
        .fullScreenCover(item: $editingTeam) { target in
            TeamEditDesk(
                season: currentSeason,
                team: target,
                initialTab: ProcessInfo.processInfo.arguments.contains("-debugTeamRosterEdit") ? 1 : 0
            )
                .environmentObject(assets)
                .environmentObject(avatars)
                .environmentObject(themeStore)
                .environmentObject(game)
        }
        .fullScreenCover(item: $inspectPlayer) { target in
            PlayerDetailSheet(
                playerID: target.id,
                season: currentSeason,
                team: currentTeam
            )
            .environmentObject(assets)
            .environmentObject(avatars)
            .environmentObject(themeStore)
            .environmentObject(game)
        }
    }

    private var modalTopBar: some View {
        ZStack {
            Text("联盟编辑")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Theme.ink)
            HStack {
                DeskBackButton()
                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(LeagueEditorTab.allCases) { item in
                let on = tab == item
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) { tab = item }
                } label: {
                    VStack(spacing: 7) {
                        Text(item.title)
                            .font(.system(size: 14, weight: on ? .bold : .semibold))
                            .foregroundStyle(on ? Theme.mint : Theme.muted)
                        Rectangle()
                            .fill(on ? Theme.mint : Color.clear)
                            .frame(width: 68, height: 2.5)
                            .clipShape(Capsule())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.line).frame(height: 1)
        }
        .padding(.horizontal, 14)
    }

    // MARK: - Tab 1: Rules & Teams

    private var globalRulesCard: some View {
        let capVal = Int((sliderCap / 1_000_000).rounded()) * 1_000_000
        let hardVal = SalaryRules.hardCap(for: capVal)
        let mleVal = SalaryRules.midLevelException(for: capVal)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("联盟全局规则")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("即时生效")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("经营难度")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text(selectedDifficulty.summary)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 8)
                difficultyPicker(selection: selectedDifficulty) { next in
                    selectedDifficulty = next
                    game.updateLeagueRules(difficulty: next)
                }
            }

            Divider().overlay(Theme.line)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("联盟工资帽")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Text(formatCapStep(capVal))
                        .font(.system(size: 14, weight: .heavy).monospacedDigit())
                        .foregroundStyle(Theme.mint)
                }

                CapTrackSlider(
                    value: $sliderCap,
                    range: Double(NewLeagueOptions.minSalaryCap)...Double(max(currentSeason.salaryCap, NewLeagueOptions.maxSalaryCap)),
                    step: 5_000_000
                ) { finalVal in
                    let rounded = Int((finalVal / 1_000_000).rounded()) * 1_000_000
                    game.updateLeagueRules(difficulty: selectedDifficulty, salaryCap: rounded)
                }

                Text("硬工资帽 \(formatCapStep(hardVal)) · 全额中产 \(formatBillionSalary(mleVal))")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(14)
        .deskCard()
    }

    private var teamsEditorCard: some View {
        let sorted = currentSeason.teams.sorted { lhs, rhs in
            if lhs.id == currentSeason.userTeamID { return true }
            if rhs.id == currentSeason.userTeamID { return false }
            let la = currentSeason.teamAverageRating(lhs.id)
            let ra = currentSeason.teamAverageRating(rhs.id)
            return la == ra ? lhs.id < rhs.id : la > ra
        }

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("30 支球队编辑")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("点球队改名或接管执教")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.bottom, 4)

            ForEach(Array(sorted.enumerated()), id: \.element.id) { idx, t in
                let isUser = t.id == currentSeason.userTeamID
                let avg = currentSeason.teamAverageRating(t.id)
                let pay = currentSeason.payroll(t.id)
                Button {
                    editingTeam = t
                } label: {
                    HStack(spacing: 10) {
                        TeamMark(team: t, warm: false, size: 32, bare: true)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text("\(t.city) \(t.name)")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(1)
                                if isUser {
                                    Text("本队")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Theme.mint)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(Theme.active, in: RoundedRectangle(cornerRadius: 4))
                                }
                            }
                            Text("\(t.code) · \(t.conference == .east ? "东部" : "西部") · \(currentSeason.roster(t.id).count) 人")
                                .font(.system(size: 11.5))
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(avg)")
                                .font(.system(size: 15, weight: .heavy).monospacedDigit())
                                .foregroundStyle(Theme.mint)
                            Text(formatBillionSalary(pay))
                                .font(.system(size: 11).monospacedDigit())
                                .foregroundStyle(Theme.muted)
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.muted.opacity(0.6))
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if idx < sorted.count - 1 {
                    Divider().overlay(Theme.line)
                }
            }
        }
        .padding(14)
        .deskCard()
    }

    // MARK: - Tab 2: Payroll Overview

    private var payrollKpiCard: some View {
        let ov = overview
        return HStack(spacing: 0) {
            kpiCell(formatBillionSalary(ov.salaryCap), label: "工资帽", color: Theme.mint)
            kpiCell(formatBillionSalary(ov.hardCap), label: "硬工资帽", color: Theme.ink)
            kpiCell(formatBillionSalary(ov.averagePayroll), label: "联盟均薪", color: Theme.ink)
            kpiCell("\(ov.overCapCount) 队", label: "超帽队数", color: Color(red: 0.85, green: 0.47, blue: 0.02))
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .deskCard()
    }

    private func kpiCell(_ value: String, label: String, color: Color) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 15.5, weight: .heavy).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private var payrollSortBar: some View {
        HStack(spacing: 0) {
            ForEach(LeaguePayrollSort.allCases) { item in
                let on = payrollSort == item
                Button {
                    if payrollSort == item {
                        payrollAscending.toggle()
                    } else {
                        payrollSort = item
                        payrollAscending = false
                    }
                } label: {
                    HStack(spacing: 2) {
                        Text(item.title)
                            .font(.system(size: 12.5, weight: on ? .bold : .medium))
                        if on {
                            Text(payrollAscending ? "↑" : "↓")
                                .font(.system(size: 11, weight: .bold))
                        }
                    }
                    .foregroundStyle(on ? Theme.mint : Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var payrollListCard: some View {
        let ov = overview
        let hardMax = max(Double(ov.hardCap), 1)
        let capFraction = min(1.0, Double(ov.salaryCap) / hardMax)

        return VStack(spacing: 0) {
            ForEach(Array(ov.rows.enumerated()), id: \.element.id) { idx, row in
                let ratio = min(1.0, Double(row.payroll) / hardMax)
                let barColor: Color = row.isNearHardCap
                    ? Color(red: 0.86, green: 0.24, blue: 0.24)
                    : (row.capRoom < 0 ? Color(red: 0.85, green: 0.47, blue: 0.02) : Theme.mint)
                let statusText: String = row.capRoom >= 0
                    ? "空间 \(formatBillionSalary(row.capRoom))"
                    : "超帽 \(formatBillionSalary(-row.capRoom))"
                let isExpanded = expandedTeamID == row.team.id

                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            expandedTeamID = isExpanded ? nil : row.team.id
                        }
                    } label: {
                        VStack(spacing: 6) {
                            HStack(spacing: 8) {
                                Text("\(idx + 1)")
                                    .font(.system(size: 12, weight: .bold).monospacedDigit())
                                    .foregroundStyle(Theme.muted)
                                    .frame(width: 18)
                                TeamMark(team: row.team, warm: false, size: 22, bare: true)
                                HStack(spacing: 5) {
                                    Text("\(row.team.city) \(row.team.name)")
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundStyle(Theme.ink)
                                        .lineLimit(1)
                                    if row.isUserTeam {
                                        Text("本队")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundStyle(Theme.mint)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Theme.active, in: RoundedRectangle(cornerRadius: 4))
                                    }
                                }
                                Spacer()
                                Text(formatBillionSalary(row.payroll))
                                    .font(.system(size: 13, weight: .heavy).monospacedDigit())
                                    .foregroundStyle(Theme.ink)
                            }

                            HStack(spacing: 8) {
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule()
                                            .fill(Theme.line)
                                            .frame(height: 6)
                                        Capsule()
                                            .fill(barColor)
                                            .frame(width: max(4, geo.size.width * ratio), height: 6)
                                        Rectangle()
                                            .fill(Theme.ink.opacity(0.45))
                                            .frame(width: 1.5, height: 10)
                                            .offset(x: geo.size.width * capFraction)
                                    }
                                }
                                .frame(height: 10)
                                .padding(.leading, 26)

                                Text(statusText)
                                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                                    .foregroundStyle(barColor)
                                    .frame(minWidth: 88, alignment: .trailing)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if isExpanded {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("队均综评 \(row.avgRating) · 阵容 \(row.rosterCount) 人 · 到期 \(row.expiringCount) 人")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Theme.muted)
                                Spacer()
                                Text("长按球员看详情")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Theme.muted)
                            }
                            HStack(spacing: 6) {
                                ForEach(row.topPlayers) { p in
                                    HStack(spacing: 5) {
                                        PlayerCard(playerID: p.id, name: p.name, width: 22)
                                        VStack(alignment: .leading, spacing: 0) {
                                            Text(p.name)
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(Theme.ink)
                                                .lineLimit(1)
                                            Text("\(formatBillionSalary(p.salary))/\(p.contractYears)年")
                                                .font(.system(size: 9.5).monospacedDigit())
                                                .foregroundStyle(Theme.muted)
                                        }
                                    }
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 5)
                                    .background(Theme.chip, in: RoundedRectangle(cornerRadius: 9))
                                    .onLongPressGesture { inspectPlayer = p }
                                    .onTapGesture { inspectPlayer = p }
                                }
                            }
                        }
                        .padding(.leading, 26)
                        .padding(.top, 4)
                    }
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(row.isUserTeam ? Theme.active.opacity(0.45) : Color.clear)

                if idx < ov.rows.count - 1 {
                    Divider().overlay(Theme.line).padding(.horizontal, 12)
                }
            }
        }
        .deskCard()
    }
}

// MARK: - New Career Desk

@MainActor
struct NewCareerDesk: View {
    let season: Season
    let preferredSlot: SaveSlot?

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTeamID: Int
    @State private var confFilter: ConferenceFilter = .all
    @State private var difficulty: LeagueDifficulty = .standard
    @State private var initialCap: Int = NewLeagueOptions.defaultSalaryCap
    @State private var injuriesAndStamina = true
    @State private var selectedScenario: EraScenario
    @State private var autoHistoricalDrafts: Bool
    @State private var previewRoster: Roster? = nil
    @State private var showScenarioPicker = false
    @State private var showRules = false
    @State private var chooseSlot = false
    @State private var inspectPlayer: Player? = nil
    @State private var fantasy = false
    @State private var firstPick = 0
    @State private var draft: FantasyDraft?
    @State private var confirmRestart = false
    @State private var draftError = false
    @AppStorage(FantasyDraftDesk.checkpointKey) private var checkpoint = Data()
    @State private var squads: [Int: [Player]] = [:]

    init(season: Season, preferredSlot: SaveSlot? = nil) {
        self.season = season
        self.preferredSlot = preferredSlot
        let args = ProcessInfo.processInfo.arguments
        let initialScenario: EraScenario = args.contains("-debugNewCareer1996")
            ? EraScenarioCatalog.scenario(id: "1996")
            : EraScenarioCatalog.scenario(id: EraScenarioCatalog.defaultScenarioID)
        _selectedScenario = State(initialValue: initialScenario)
        _autoHistoricalDrafts = State(initialValue: initialScenario.defaultAutoHistoricalDrafts)
        if args.contains("-debugNewCareer1996"),
           let chiID = season.teams.first(where: { $0.code == "CHI" })?.id {
            _selectedTeamID = State(initialValue: chiID)
        } else {
            _selectedTeamID = State(initialValue: season.userTeamID)
        }
        _showScenarioPicker = State(initialValue: args.contains("-debugEraPicker"))
    }

    private var previewTeams: [Team] {
        previewRoster?.teams ?? season.teams
    }

    private var selectedTeam: Team {
        previewTeams.first(where: { $0.id == selectedTeamID }) ?? previewTeams.first!
    }

    private func previewSquad(_ teamID: Int) -> [Player] {
        squads[teamID] ?? []
    }

    private func previewAvgRating(_ teamID: Int) -> Int {
        let top = previewSquad(teamID).prefix(8)
        guard !top.isEmpty else { return 65 }
        return Int((Double(top.reduce(0) { $0 + $1.rating }) / Double(top.count)).rounded())
    }

    private func previewPayroll(_ teamID: Int) -> Int {
        previewSquad(teamID).reduce(0) { $0 + $1.salary }
    }

    private func previewTier(_ teamID: Int) -> String {
        let avg = previewAvgRating(teamID)
        if avg >= 81 { return "争冠热门" }
        if avg >= 77 { return "季后赛" }
        if avg >= 74 { return "附加赛" }
        return "重建"
    }

    private var filteredTeams: [Team] {
        let base: [Team]
        switch confFilter {
        case .all: base = previewTeams
        case .east: base = previewTeams.filter { $0.conference == .east }
        case .west: base = previewTeams.filter { $0.conference == .west }
        }
        if fantasy { return base.sorted { $0.code < $1.code } }
        return base.sorted { lhs, rhs in
            let la = previewAvgRating(lhs.id)
            let ra = previewAvgRating(rhs.id)
            return la == ra ? lhs.id < rhs.id : la > ra
        }
    }

    var body: some View {
        let _ = themeStore.revision
        GeometryReader { geometry in
            VStack(spacing: 0) {
                topBar
                VStack(spacing: 10) {
                    scenarioBannerCard
                    Picker("开局模式", selection: $fantasy) {
                        Text("原版阵容").tag(false)
                        Text("梦幻选秀").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if fantasy { fantasySetup } else { selectedHeroCard }
                    conferenceTabs
                    ScrollView(showsIndicators: false) {
                        teamGrid
                            .padding(.vertical, 2)
                    }
                    if geometry.size.height < 765 {
                        DeskButton("开档设置 · \(difficulty.title) · \(formatCapStep(initialCap))", icon: "slider.horizontal.3") {
                            showRules = true
                        }
                    } else {
                        rulesCard
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 6)
                bottomCTA
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(isPresented: $showRules) {
            VStack(spacing: 16) {
                rulesCard
                DeskButton("完成", icon: "checkmark", primary: true) { showRules = false }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background.ignoresSafeArea())
            .presentationDetents([.height(340), .large])
        }
        .onAppear {
            if previewRoster == nil {
                loadRoster(selectedScenario.id)
            }
        }
        .onChange(of: selectedScenario.id) { newID in
            loadRoster(newID)
            let sc = EraScenarioCatalog.scenario(id: newID)
            autoHistoricalDrafts = sc.defaultAutoHistoricalDrafts
        }
        .sheet(isPresented: $showScenarioPicker) {
            EraScenarioPickerSheet(selectedScenario: $selectedScenario)
                .environmentObject(themeStore)
        }
        .sheet(isPresented: $chooseSlot) {
            SaveDestinationSheet(title: "\(selectedTeam.city) \(selectedTeam.name) · \(selectedScenario.title)",
                                 action: .newLeague(options), preferred: preferredSlot) { dismiss() }
        }
        .sheet(item: $inspectPlayer) { target in
            ScenarioPlayerSheet(player: target, scenarioID: selectedScenario.id)
        }
        .fullScreenCover(isPresented: Binding(get: { draft != nil }, set: { if !$0 { draft = nil } })) {
            if let draft {
                FantasyDraftDesk(draft: draft, preferredSlot: preferredSlot) { dismiss() }
            }
        }
        .alert("重新开始梦幻选秀？", isPresented: $confirmRestart) {
            Button("取消", role: .cancel) {}
            Button("重新开始", role: .destructive) { startDraft() }
        } message: {
            Text("会替换暂存的选秀进度，不影响已保存的生涯。点右上角「继续选秀」可恢复上次进度。")
        }
        .alert("无法载入选秀", isPresented: $draftError) {
            Button("知道了", role: .cancel) {}
        } message: { Text("请检查剧本或重新开始梦幻选秀，现有存档未改变。") }
    }

    private func loadRoster(_ id: String) {
        previewRoster = try? EraScenarioCatalog.roster(for: id)
        let players = (previewRoster?.players ?? []).filter { !$0.retired && $0.teamID != 0 }
        squads = Dictionary(grouping: players, by: \.teamID).mapValues { $0.sorted { $0.rating > $1.rating } }
    }

    private var options: NewLeagueOptions {
        NewLeagueOptions(userTeamID: selectedTeam.id, scenarioID: selectedScenario.id,
                         autoHistoricalDrafts: selectedScenario.category == .alltime ? false : autoHistoricalDrafts,
                         difficulty: difficulty, initialSalaryCap: initialCap,
                         injuriesEnabled: injuriesAndStamina, staminaEnabled: injuriesAndStamina,
                         seed: UInt64.random(in: 1...UInt64.max))
    }

    private func startDraft() {
        do { draft = try FantasyDraft(options: options, firstPick: firstPick == 0 ? nil : firstPick) }
        catch { draftError = true }
    }

    private var fantasySetup: some View {
        let rounds = previewRoster.map(FantasyDraft.roundCount(for:)) ?? 0
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                TeamMark(team: selectedTeam, size: 34)
                Text(selectedTeam.name).font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                Menu {
                    Button("随机抽签") { firstPick = 0 }
                    ForEach(1...30, id: \.self) { n in
                        Button("第 \(n) 顺位") { firstPick = n }
                    }
                } label: {
                    Label(firstPick == 0 ? "首轮随机" : "首轮第 \(firstPick) 顺位", systemImage: "dice")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.gold)
                        .padding(.horizontal, 10).padding(.vertical, 7).background(Theme.warm, in: Capsule())
                }
            }
            Text("30 队蛇形选 \(rounds) 轮，偶数轮倒序。全员重选，按轮次签约，落选者进入自由市场。")
                .font(.system(size: 12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12).deskCard()
    }

    private var scenarioBannerCard: some View {
        let isGold = selectedScenario.category != .modern
        return Button {
            showScenarioPicker = true
        } label: {
            HStack(spacing: 11) {
                VStack(spacing: 1) {
                    Text(selectedScenario.badge)
                        .font(.system(size: 14, weight: .black).monospacedDigit())
                        .foregroundStyle(isGold ? Theme.gold : Theme.mint)
                    Text(selectedScenario.category.shortBadge)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle((isGold ? Theme.gold : Theme.mint).opacity(0.85))
                }
                .frame(width: 52, height: 42)
                .background(
                    (isGold ? Theme.gold.opacity(0.15) : Theme.active),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                )

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(selectedScenario.tag.isEmpty ? selectedScenario.title : "\(selectedScenario.title) · \(selectedScenario.tag)")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text("\(previewRoster?.players.count ?? selectedScenario.playerCount) 人 · \(selectedScenario.subtitle)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                HStack(spacing: 2) {
                    Text("切换")
                        .font(.system(size: 12.5, weight: .bold))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(Theme.mint)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Theme.active, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Theme.mint.opacity(0.28), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var topBar: some View {
        ZStack {
            Text("新建存档")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Theme.ink)
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 34, height: 34)
                        .background(Theme.chip, in: Circle())
                }
                .buttonStyle(.plain)
                Spacer()
                if !checkpoint.isEmpty {
                    Button("继续选秀") {
                        do { draft = try FantasyDraft(resuming: checkpoint) }
                        catch { draftError = true }
                    }
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.mint)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private var selectedHeroCard: some View {
        let t = selectedTeam
        let avg = previewAvgRating(t.id)
        let pay = previewPayroll(t.id)
        let squad = previewSquad(t.id)
        let tier = previewTier(t.id)
        let stars = squad.prefix(2)

        return HStack(spacing: 12) {
            TeamMark(team: t, warm: false, size: 52, bare: assets.teamLogo(t.id) != nil)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("\(t.city) \(t.name)")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text("\(t.conference == .east ? "东部" : "西部") · \(tier)")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.active, in: RoundedRectangle(cornerRadius: 5))
                }
                Text("队均综评 \(avg) · 总薪资 \(formatBillionSalary(pay)) · \(squad.count) 人")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.muted)
                HStack(spacing: 6) {
                    ForEach(stars) { p in
                        HStack(spacing: 4) {
                            ScenarioPortrait(player: p, scenarioID: selectedScenario.id, width: 18)
                            Text("\(shortPlayerName(p.name)) \(p.rating)")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Theme.ink)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Theme.chip, in: Capsule())
                        .onTapGesture { inspectPlayer = p }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(13)
        .background(
            LinearGradient(
                colors: [Theme.active.opacity(0.65), Theme.panel],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.mint.opacity(0.28), lineWidth: 1)
        )
    }

    private var conferenceTabs: some View {
        HStack(spacing: 0) {
            ForEach(ConferenceFilter.allCases) { item in
                let on = confFilter == item
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { confFilter = item }
                } label: {
                    VStack(spacing: 6) {
                        Text(item.title)
                            .font(.system(size: 13.5, weight: on ? .bold : .semibold))
                            .foregroundStyle(on ? Theme.mint : Theme.muted)
                        Rectangle()
                            .fill(on ? Theme.mint : Color.clear)
                            .frame(width: 54, height: 2.5)
                            .clipShape(Capsule())
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.line).frame(height: 1)
        }
    }

    private var teamGrid: some View {
        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        return LazyVGrid(columns: cols, spacing: 8) {
            ForEach(filteredTeams) { t in
                let on = t.id == selectedTeamID
                let avg = previewAvgRating(t.id)
                let tier = previewTier(t.id)
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { selectedTeamID = t.id }
                } label: {
                    VStack(spacing: 4) {
                        TeamMark(team: t, warm: false, size: 34, bare: assets.teamLogo(t.id) != nil)
                        Text(t.name)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        Text(fantasy ? "\(t.code) · \(t.conference == .east ? "东部" : "西部")" : "均评 \(avg) · \(tier)")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 6)
                    .background(
                        on ? Theme.active.opacity(0.8) : Theme.panel,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(on ? Theme.mint : Theme.line, lineWidth: on ? 1.5 : 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var rulesCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            if selectedScenario.category != .alltime && selectedScenario.startYear < 2026 {
                HStack {
                    Text("按历史年份自动衔接真实选秀")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Toggle("", isOn: $autoHistoricalDrafts)
                        .labelsHidden()
                        .tint(Theme.mint)
                }
                Divider().overlay(Theme.line)
            }

            HStack {
                Text("经营难度")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                difficultyPicker(selection: difficulty) { difficulty = $0 }
            }

            Divider().overlay(Theme.line)

            HStack {
                Text("初始工资帽")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                HStack(spacing: 10) {
                    Button {
                        initialCap = max(NewLeagueOptions.minSalaryCap, initialCap - 5_000_000)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 26, height: 26)
                            .background(Theme.chip, in: Circle())
                    }
                    .buttonStyle(.plain)

                    Text(formatCapStep(initialCap))
                        .font(.system(size: 13.5, weight: .heavy).monospacedDigit())
                        .foregroundStyle(Theme.mint)
                        .frame(minWidth: 68)

                    Button {
                        initialCap = min(NewLeagueOptions.maxSalaryCap, initialCap + 5_000_000)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 26, height: 26)
                            .background(Theme.chip, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider().overlay(Theme.line)

            HStack {
                Text("伤病与体能系统")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                HStack(spacing: 2) {
                    toggleChip("开启", active: injuriesAndStamina) { injuriesAndStamina = true }
                    toggleChip("关闭", active: !injuriesAndStamina) { injuriesAndStamina = false }
                }
                .padding(2)
                .background(Theme.chip, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(13)
        .deskCard()
    }

    private var bottomCTA: some View {
        Button {
            if !fantasy { chooseSlot = true }
            else if checkpoint.isEmpty { startDraft() }
            else { confirmRestart = true }
        } label: {
            Text(fantasy ? "进入梦幻选秀 · \(selectedTeam.name)  ›" : "选择存档位 · 执教\(selectedTeam.name)  ›")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(Color(red: 0.02, green: 0.09, blue: 0.05))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Theme.mint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("choose-career-slot")
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(Theme.background)
    }

    private func shortPlayerName(_ full: String) -> String {
        if let last = full.split(separator: "·").last, last.count < full.count {
            return String(last)
        }
        if let last = full.split(separator: "-").last, last.count < full.count {
            return String(last)
        }
        return full
    }
}

// MARK: - Era Scenario Picker Sheet (20 Scenarios)

@MainActor
private struct EraScenarioPickerSheet: View {
    @Binding var selectedScenario: EraScenario
    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.dismiss) private var dismiss

    private enum Filter: Int, CaseIterable, Identifiable {
        case all, modern, retro, alltime
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .all: return "全部 (20)"
            case .modern: return "现代 NBA"
            case .retro: return "复古传奇"
            case .alltime: return "历史巅峰"
            }
        }
    }

    @State private var filter: Filter = .all

    private var groupedSections: [(title: String, items: [EraScenario])] {
        let all = EraScenarioCatalog.all
        switch filter {
        case .all:
            return [
                ("现代 NBA（12 届 · 2015–2027）", all.filter { $0.category == .modern }),
                ("经典复古年代（7 届 · 1971–2012）", all.filter { $0.category == .retro }),
                ("历史巅峰（1 套）", all.filter { $0.category == .alltime }),
            ]
        case .modern:
            return [("现代 NBA（12 届 · 2015–2027）", all.filter { $0.category == .modern })]
        case .retro:
            return [("经典复古年代（7 届 · 1971–2012）", all.filter { $0.category == .retro })]
        case .alltime:
            return [("历史巅峰（1 套）", all.filter { $0.category == .alltime })]
        }
    }

    var body: some View {
        let _ = themeStore.revision
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                ZStack {
                    Text("选择开档年份")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 34, height: 34)
                                .background(Theme.chip, in: Circle())
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)

                HStack(spacing: 4) {
                    ForEach(Filter.allCases) { f in
                        let on = filter == f
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) { filter = f }
                        } label: {
                            Text(f.title)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(on ? Theme.mint : Theme.muted)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(on ? Theme.panel : Color.clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(Theme.chip, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .padding(.horizontal, 14)
                .padding(.bottom, 10)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(groupedSections, id: \.title) { section in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(section.title)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Theme.muted)
                                    .padding(.horizontal, 4)

                                ForEach(section.items) { sc in
                                    scenarioRow(sc)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 28)
                }
            }
        }
    }

    private func scenarioRow(_ sc: EraScenario) -> some View {
        let on = selectedScenario.id == sc.id
        let isGold = sc.category != .modern
        return Button {
            selectedScenario = sc
            dismiss()
        } label: {
            HStack(spacing: 11) {
                Text(sc.badge)
                    .font(.system(size: 14, weight: .black).monospacedDigit())
                    .foregroundStyle(isGold ? Theme.gold : Theme.mint)
                    .frame(width: 56, height: 38)
                    .background(
                        isGold ? Theme.gold.opacity(0.14) : Theme.chip,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(sc.title)
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                        if !sc.tag.isEmpty {
                            Text(sc.tag)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(isGold || sc.id == "2025" ? Theme.gold : Theme.muted)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    (isGold || sc.id == "2025") ? Theme.gold.opacity(0.15) : Theme.chip,
                                    in: Capsule()
                                )
                        }
                    }
                    Text("\(sc.playerCount) 人 · \(sc.starsSummary)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Text(sc.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.muted.opacity(0.85))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if on {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Theme.mint)
                }
            }
            .padding(11)
            .background(on ? Theme.active : Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(on ? Theme.mint : Theme.line, lineWidth: on ? 1.5 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Single Team Edit Desk

@MainActor
struct TeamEditDesk: View {
    let season: Season
    let team: Team

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss

    @State private var city: String
    @State private var name: String
    @State private var code: String
    @State private var conference: Conference
    @State private var confirmTakeover = false
    @State private var editorTab: Int

    init(season: Season, team: Team, initialTab: Int = 0) {
        self.season = season
        self.team = team
        _city = State(initialValue: team.city)
        _name = State(initialValue: team.name)
        _code = State(initialValue: team.code)
        _conference = State(initialValue: team.conference)
        _editorTab = State(initialValue: initialTab)
    }

    private var canSave: Bool {
        !city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        let _ = themeStore.revision
        let isUser = team.id == (game.season?.userTeamID ?? season.userTeamID)
        let avg = season.teamAverageRating(team.id)
        let pay = season.payroll(team.id)

        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                ZStack {
                    Text("编辑球队")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 34, height: 34)
                                .background(Theme.chip, in: Circle())
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Button {
                            let draft = TeamEditDraft(
                                teamID: team.id,
                                city: city,
                                name: name,
                                code: code,
                                conference: conference
                            )
                            game.updateTeam(draft)
                            dismiss()
                        } label: {
                            Text("保存")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(canSave ? Theme.mint : Theme.muted)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Theme.active, in: Capsule())
                                .overlay(Capsule().stroke(Theme.mint.opacity(0.32), lineWidth: 1))
                        }
                        .disabled(!canSave)
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 10)

                HStack(spacing: 0) {
                    ForEach([(0, "基本信息"), (1, "阵容调动")], id: \.0) { idx, label in
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) { editorTab = idx }
                        } label: {
                            VStack(spacing: 7) {
                                Text(label)
                                    .font(.system(size: 14, weight: editorTab == idx ? .bold : .medium))
                                    .foregroundStyle(editorTab == idx ? Theme.mint : Theme.muted)
                                Rectangle()
                                    .fill(editorTab == idx ? Theme.mint : Color.clear)
                                    .frame(width: 44, height: 2.5)
                                    .clipShape(Capsule())
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .overlay(alignment: .bottom) { Divider().overlay(Theme.line) }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        if editorTab == 1 {
                            TeamRosterEditorSection(team: team, season: season)
                        } else {
                        VStack(spacing: 6) {
                            TeamMark(team: team, warm: false, size: 56, bare: true)
                            Text("\(city) \(name)")
                                .font(.system(size: 18, weight: .heavy))
                                .foregroundStyle(Theme.ink)
                            Text("\(conference == .east ? "东部" : "西部") · 队均综评 \(avg) · 总薪资 \(formatBillionSalary(pay))")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .deskCard()

                        VStack(spacing: 0) {
                            formTextRow("城市名", text: $city)
                            Divider().overlay(Theme.line)
                            formTextRow("球队名", text: $name)
                            Divider().overlay(Theme.line)
                            formTextRow("3 字缩写", text: $code, monospaced: true)
                            Divider().overlay(Theme.line)
                            HStack {
                                Text("所属分区")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Theme.ink)
                                Spacer()
                                HStack(spacing: 2) {
                                    toggleChip("东部", active: conference == .east) { conference = .east }
                                    toggleChip("西部", active: conference == .west) { conference = .west }
                                }
                                .padding(2)
                                .background(Theme.chip, in: RoundedRectangle(cornerRadius: 8))
                            }
                            .padding(.vertical, 11)
                        }
                        .padding(.horizontal, 14)
                        .deskCard()

                        if !isUser {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("球队接管（上帝模式）")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Theme.ink)
                                Text("不重开当前存档，直接切换为该队总经理继续执教，原球队交由 AI 自动管理。")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(Theme.muted)
                                Button {
                                    confirmTakeover = true
                                } label: {
                                    Text("切换执教 \(name)")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(Theme.mint)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 11)
                                        .background(Theme.active, in: RoundedRectangle(cornerRadius: 12))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(Theme.mint.opacity(0.28), lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(14)
                            .deskCard()
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("恢复默认")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Theme.ink)
                            Text("将该队名称、城市与缩写恢复为开档初始设定。")
                                .font(.system(size: 12.5))
                                .foregroundStyle(Theme.muted)
                            Button {
                                game.resetTeamToDefault(team.id)
                                dismiss()
                            } label: {
                                Text("恢复默认队名与分区")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(Theme.ink)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Theme.chip, in: RoundedRectangle(cornerRadius: 11))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11)
                                            .stroke(Theme.line, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                        .deskCard()
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                }
            }
        }
        .alert("切换执教 \(name)？", isPresented: $confirmTakeover) {
            Button("取消", role: .cancel) {}
            Button("确认接管") {
                game.switchUserTeam(to: team.id)
                themeStore.setTeamCode(team.code)
                dismiss()
            }
        } message: {
            Text("当前赛季进度和全部数据都将保留，你可以随时再切回其他球队。")
        }
    }

    private func formTextRow(_ title: String, text: Binding<String>, monospaced: Bool = false) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Spacer()
            TextField(title, text: text)
                .multilineTextAlignment(.trailing)
                .font(monospaced ? .system(size: 14, weight: .bold, design: .monospaced) : .system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Theme.chip, in: RoundedRectangle(cornerRadius: 8))
                .frame(maxWidth: 160)
        }
        .padding(.vertical, 9)
    }
}

// MARK: - Shared Controls

private func difficultyPicker(
    selection: LeagueDifficulty,
    onSelect: @escaping (LeagueDifficulty) -> Void
) -> some View {
    HStack(spacing: 2) {
        ForEach(LeagueDifficulty.allCases) { item in
            toggleChip(item.title, active: selection == item) {
                onSelect(item)
            }
        }
    }
    .padding(2)
    .background(Theme.chip, in: RoundedRectangle(cornerRadius: 8))
}

private func toggleChip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(title)
            .font(.system(size: 11.5, weight: .bold))
            .foregroundStyle(active ? Color(red: 0.02, green: 0.09, blue: 0.05) : Theme.muted)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(active ? Theme.mint : Color.clear, in: RoundedRectangle(cornerRadius: 6))
    }
    .buttonStyle(.plain)
}

private struct CapTrackSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let onCommit: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let span = max(1, range.upperBound - range.lowerBound)
            let frac = CGFloat(min(1, max(0, (value - range.lowerBound) / span)))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Theme.line)
                    .frame(height: 5)
                Capsule()
                    .fill(Theme.mint)
                    .frame(width: w * frac, height: 5)
                Circle()
                    .fill(Color.white)
                    .overlay(Circle().stroke(Theme.mint, lineWidth: 2.5))
                    .frame(width: 16, height: 16)
                    .offset(x: max(0, min(w - 16, w * frac - 8)))
            }
            .frame(height: 22)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        let f = min(1, max(0, g.location.x / w))
                        let raw = range.lowerBound + Double(f) * span
                        let snapped = (raw / step).rounded() * step
                        value = min(range.upperBound, max(range.lowerBound, snapped))
                    }
                    .onEnded { _ in
                        onCommit(value)
                    }
            )
        }
        .frame(height: 22)
    }
}
