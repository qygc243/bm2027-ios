import BMCore
import SwiftUI

struct PlayerDetailRequest: Identifiable {
    let playerID: Int
    let initialTab: Int

    var id: Int { playerID }

    init(playerID: Int, initialTab: Int = 0) {
        self.playerID = playerID
        self.initialTab = initialTab
    }
}

@MainActor
struct PlayerDetailButton<Label: View>: View {
    let playerID: Int
    let season: Season
    let team: Team
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @ViewBuilder let label: () -> Label
    @State private var request: PlayerDetailRequest?

    var body: some View {
        Button {
            request = PlayerDetailRequest(playerID: playerID)
        } label: {
            label()
        }
        .buttonStyle(.plain)
        .fullScreenCover(item: $request) { request in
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
}

private enum PlayerDetailTab: Int, CaseIterable, Identifiable {
    case ability, data, career, log, honors

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .ability: return "能力"
        case .data: return "数据"
        case .career: return "生涯"
        case .log: return "日志"
        case .honors: return "荣誉"
        }
    }
}

private struct PlayerAttribute: Identifiable {
    let title: String
    let value: Int

    var id: String { title }
}

private struct PlayerShotRow: Identifiable {
    let title: String
    let made: Int
    let attempts: Int

    var id: String { title }
}

@MainActor
struct PlayerDetailSheet: View {
    let playerID: Int
    let season: Season
    let team: Team
    private let logStatAreaWidth: CGFloat = 221
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: PlayerDetailTab
    @State private var shownResult: GameResult?
    @State private var editing = false
    @State private var comparing = false
    @State private var showPostseasonStats = false
    @State private var showingReleaseConfirmation = false

    init(playerID: Int, season: Season, team: Team, initialTab: Int = 0) {
        self.playerID = playerID
        self.season = season
        self.team = team
        let index = min(PlayerDetailTab.allCases.count - 1, max(0, initialTab))
        _selectedTab = State(initialValue: PlayerDetailTab(rawValue: index) ?? .ability)
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                navigationHeader
                    .padding(.horizontal, 14)
                    .padding(.top, 5)
                    .padding(.bottom, 3)
                if let profile = (game.season ?? season).playerProfile(playerID) {
                    ScrollView {
                        VStack(spacing: 8) {
                            hero(profile)
                            informationGrid(profile.player)
                            staminaStrip(profile.player)
                            tabPicker
                            selectedContent(profile)
                            if canRelease(profile.player) {
                                releaseControl(profile.player)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 5)
                        .padding(.bottom, 22)
                        .frame(maxWidth: 540)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                } else {
                    Text("暂无球员资料")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 100)
                        .deskCard()
                        .padding(16)
                }
            }
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $shownResult) { result in
            ResultSheet(result: result, season: season, team: team)
                .environmentObject(themeStore)
                .environmentObject(assets)
        }
        .fullScreenCover(isPresented: $editing) {
            let current = game.season ?? season
            if let player = current.players.first(where: { $0.id == playerID }), !player.retired {
                PlayerEditorView(player: player, season: current, team: team)
                    .environmentObject(game)
                    .environmentObject(assets)
                    .environmentObject(themeStore)
            }
        }
        .fullScreenCover(isPresented: $comparing) {
            let current = game.season ?? season
            PlayerCompareDesk(
                season: current,
                team: team,
                archives: game.archives,
                isModal: true,
                initialLeftID: playerID
            )
            .environmentObject(game)
            .environmentObject(assets)
            .environmentObject(themeStore)
        }
        .confirmationDialog(
            "裁掉 \(currentPlayerName)",
            isPresented: $showingReleaseConfirmation,
            titleVisibility: .visible
        ) {
            Button("确认裁掉", role: .destructive) {
                Task {
                    await game.releasePlayer(playerID)
                    dismiss()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("球员将进入自由市场。本次一次性薪资罚款：\(money(releasePenalty))。")
        }
    }

    private var navigationHeader: some View {
        HStack(spacing: 10) {
            Button { dismiss() } label: {
                Text("‹")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 30, height: 30)
                    .background(Theme.panel, in: Circle())
                    .overlay { Circle().strokeBorder(Theme.line) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回")
            Text("球员详情")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Spacer()
            if let currentSeason = game.season ?? Optional(season),
               let player = currentSeason.players.first(where: { $0.id == playerID }),
               !player.retired {
                Button {
                    comparing = true
                } label: {
                    Text("对比")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.active, in: Capsule())
                        .overlay { Capsule().strokeBorder(Theme.mint.opacity(0.30)) }
                }
                .buttonStyle(.plain)

                let watched = currentSeason.isWatched(playerID)
                Button {
                    Task { await game.toggleWatchlist(playerID) }
                } label: {
                    Image(systemName: watched ? "star.fill" : "star")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(watched ? Color(red: 0.94, green: 0.71, blue: 0.16) : Theme.muted)
                        .frame(width: 30, height: 30)
                        .background(Theme.panel, in: Circle())
                        .overlay { Circle().strokeBorder(Theme.line) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(watched ? "取消关注" : "关注球员")

                Button("编辑") { editing = true }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.mint)
            }
        }
        .frame(height: 40)
    }

    private func hero(_ profile: PlayerProfile) -> some View {
        let player = profile.player
        let positions = [player.position.code, player.secondaryPosition?.code]
            .compactMap { $0 }
            .joined(separator: " / ")

        return HStack(alignment: .top, spacing: 12) {
            PlayerCard(playerID: player.id, name: player.name, width: 92)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    if player.retired {
                        Text("已退役 · \(positions)")
                    } else if let playerTeam = season.team(player.teamID) {
                        TeamMark(team: playerTeam, size: 16, bare: true)
                        Text("\(playerTeam.name) · \(positions)")
                    } else {
                        Text("自由球员")
                    }
                }
                .font(.system(size: 10, weight: .bold))
                .tracking(0.3)
                .foregroundStyle(Theme.mint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

                Text(player.name)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 4)
                if player.hallOfFameYear != nil {
                    statusTag("名人堂", accent: Theme.gold, background: Theme.warm)
                        .padding(.top, 3)
                }
                Text(player.englishName)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                HStack(alignment: .top, spacing: 13) {
                    ratingValue("综评", value: String(player.rating), accent: true)
                    ratingValue("潜力", value: PotentialGrade.label(for: player.potential))
                    ratingValue("进攻 / 防守", value: "\(player.offense) / \(player.defense)", compact: true)
                }
                .padding(.top, 9)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background {
            LinearGradient(colors: [Theme.green, Theme.panel], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line) }
    }

    private func ratingValue(_ title: String, value: String, accent: Bool = false, compact: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            Text(value)
                .font(.system(size: compact ? 18 : 26, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(accent ? Theme.mint : Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private func statusTag(_ title: String, accent: Color, background: Color) -> some View {
        Text(title)
            .font(.system(size: 8, weight: .bold))
            .foregroundStyle(accent)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(background, in: Capsule())
    }

    private func informationGrid(_ player: Player) -> some View {
        let salary = Int((Double(player.salary) / 10_000).rounded())
            .formatted(.number.grouping(.automatic).precision(.fractionLength(0)))
        let contract: String
        if player.retired {
            if let retiredYear = player.retiredYear {
                contract = "\(retiredYear)–\(String(format: "%02d", (retiredYear + 1) % 100)) 退役"
            } else {
                contract = "已退役"
            }
        } else {
            contract = "\(salary) 万 · \(player.contractYears) 年"
        }
        let items = [
            ("年龄", "\(player.age) 岁"),
            ("身高 / 体重", "\(player.height) cm · \(player.weight) kg"),
            ("国籍", player.nationality),
            ("选秀", season.draftState?.finished == false && player.teamID == 0 && season.draftState?.prospectIDs.contains(player.id) == true
                ? "\(season.previewDraftYear) · 待选" : PlayerDraft.label(for: player.draft)),
            ("球龄", "\(player.yearsLeague) 年"),
            ("合同", contract)
        ]

        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.0)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Text(item.1)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
            }
        }
    }

    @ViewBuilder
    private func staminaStrip(_ player: Player) -> some View {
        if season.staminaEnabled && !player.retired {
            HStack(spacing: 9) {
                Text("体能")
                    .foregroundStyle(Theme.muted)
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.chip)
                        Capsule()
                            .fill(Theme.win)
                            .frame(width: geometry.size.width * CGFloat(min(99, max(0, player.energy))) / 99)
                    }
                }
                .frame(height: 6)
                Text(String(player.energy))
                    .fontWeight(.bold)
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                Text("|").foregroundStyle(Theme.line)
                Text(player.injuryState > 0 ? "伤停 \(player.injuryState) 天" : "健康")
                    .fontWeight(.semibold)
                    .foregroundStyle(player.injuryState > 0 ? Theme.gold : Theme.win)
                    .lineLimit(1)
            }
            .font(.system(size: 11))
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .deskCard()
        }
    }

    private var tabPicker: some View {
        HStack(spacing: 4) {
            ForEach(PlayerDetailTab.allCases) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    Text(tab.title)
                        .font(.system(size: 11.5, weight: selectedTab == tab ? .bold : .medium))
                        .foregroundStyle(selectedTab == tab ? Theme.onAccent : Theme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            selectedTab == tab ? Theme.mint : Color.clear,
                            in: RoundedRectangle(cornerRadius: 9)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
    }

    @ViewBuilder
    private func selectedContent(_ profile: PlayerProfile) -> some View {
        switch selectedTab {
        case .ability:
            abilityTab(profile.player)
        case .data:
            dataTab(profile)
        case .career:
            PlayerCareerSectionView(
                player: profile.player,
                season: game.season ?? season,
                archives: game.archives
            )
        case .log:
            gameLogTab(profile)
        case .honors:
            honorsTab(profile)
        }
    }

    private func abilityTab(_ player: Player) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            abilityGroup("进攻", attributes: [
                PlayerAttribute(title: "内线", value: player.interior),
                PlayerAttribute(title: "外线", value: player.perimeter),
                PlayerAttribute(title: "传球", value: player.passing),
                PlayerAttribute(title: "中投", value: player.midRange)
            ])
            abilityGroup("防守", attributes: [
                PlayerAttribute(title: "篮板", value: player.rebounding),
                PlayerAttribute(title: "盖帽", value: player.block),
                PlayerAttribute(title: "抢断", value: player.steal)
            ])
            abilityGroup("身体与倾向", attributes: [
                PlayerAttribute(title: "身体素质", value: player.physique),
                PlayerAttribute(title: "内线倾向", value: player.insideTendency),
                PlayerAttribute(title: "中投倾向", value: player.midRangeTendency),
                PlayerAttribute(title: "外线倾向", value: player.outsideTendency)
            ])
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .deskCard()
    }

    private func abilityGroup(_ title: String, attributes: [PlayerAttribute]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .padding(.top, 8)
                .padding(.bottom, 2)
            ForEach(attributes) { attribute in
                HStack(spacing: 8) {
                    Text(attribute.title)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 64, alignment: .leading)
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.chip)
                            Capsule()
                                .fill(Theme.mint)
                                .frame(width: geometry.size.width * CGFloat(min(100, max(0, attribute.value))) / 100)
                        }
                    }
                    .frame(height: 5)
                    Text(String(attribute.value))
                        .font(.system(size: 11, weight: attribute.value >= 90 ? .heavy : .semibold))
                        .monospacedDigit()
                        .foregroundStyle(attribute.value >= 90 ? Theme.mint : Theme.ink)
                        .frame(width: 26, alignment: .trailing)
                }
                .padding(.vertical, 3)
            }
        }
    }

    private func dataTab(_ profile: PlayerProfile) -> some View {
        let totals = showPostseasonStats ? profile.postseasonTotals : profile.totals
        let selectedLog = showPostseasonStats ? profile.postseasonGameLog : profile.gameLog
        let hasStarterData = selectedLog.contains { $0.line?.starter != nil }
        let gameSummary = hasStarterData
            ? "\(totals.games) 场 · 首发 \(totals.starts)"
            : "\(totals.games) 场"
        return VStack(alignment: .leading, spacing: 7) {
            if !profile.postseasonGameLog.isEmpty {
                postseasonStatsPicker
            }
            HStack {
                Text(showPostseasonStats ? "季后赛场均" : "常规赛场均")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(gameSummary)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            if totals.games == 0 {
                Text("暂无数据")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .deskCard()
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    statTile("得分", value: average(totals.points, games: totals.games), highlighted: true)
                    statTile("篮板", value: average(totals.rebounds, games: totals.games))
                    statTile("助攻", value: average(totals.assists, games: totals.games), highlighted: true)
                    statTile("分钟", value: average(totals.minutes, games: totals.games))
                    statTile("抢断", value: average(totals.steals, games: totals.games))
                    statTile("盖帽", value: average(totals.blocks, games: totals.games))
                    statTile("失误", value: average(totals.turnovers, games: totals.games))
                    statTile("犯规", value: average(totals.fouls, games: totals.games))
                }
                SectionBar(title: "投篮", detail: "场均命中-出手")
                shootingTable(totals)
            }
        }
    }

    private var postseasonStatsPicker: some View {
        HStack(spacing: 3) {
            statsSegment("常规赛", selected: !showPostseasonStats) {
                showPostseasonStats = false
            }
            statsSegment("季后赛", selected: showPostseasonStats) {
                showPostseasonStats = true
            }
        }
        .padding(3)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
    }

    private func statsSegment(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(selected ? Theme.onAccent : Theme.muted)
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(selected ? Theme.mint : .clear, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private func statTile(_ title: String, value: String, highlighted: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.system(size: 17, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(highlighted ? Theme.mint : Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 46)
        .background(Theme.sub, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
    }

    private func shootingTable(_ totals: PlayerSeasonTotals) -> some View {
        let rows = [
            PlayerShotRow(title: "投篮", made: totals.made, attempts: totals.attempted),
            PlayerShotRow(title: "内线", made: totals.insideMade, attempts: totals.insideAttempted),
            PlayerShotRow(title: "中投", made: totals.midMade, attempts: totals.midAttempted),
            PlayerShotRow(title: "三分", made: totals.threeMade, attempts: totals.threeAttempted),
            PlayerShotRow(title: "罚球", made: totals.freeThrowsMade, attempts: totals.freeThrowsAttempted)
        ]

        return VStack(spacing: 0) {
            HStack {
                Text("")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("命中-出手")
                    .frame(width: 92, alignment: .trailing)
                Text("命中率")
                    .frame(width: 58, alignment: .trailing)
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(Theme.muted)
            .padding(.bottom, 3)

            ForEach(rows) { row in
                shootingRow(row, games: totals.games)
            }
            HStack {
                Text("真实命中率").foregroundStyle(Theme.muted)
                Spacer()
                Text("—").frame(width: 92, alignment: .trailing).foregroundStyle(Theme.muted)
                Text(percent(totals.trueShooting)).frame(width: 58, alignment: .trailing)
                    .fontWeight(.bold)
                    .foregroundStyle(totals.trueShooting == nil ? Theme.muted : Theme.mint)
            }
            .font(.system(size: 11))
            .padding(.vertical, 6)
            .overlay(alignment: .top) { Theme.line.frame(height: 1) }
        }
        .font(.system(size: 11))
        .monospacedDigit()
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .deskCard()
    }

    private func shootingRow(_ row: PlayerShotRow, games: Int) -> some View {
        HStack {
            Text(row.title)
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(average(row.made, games: games))-\(average(row.attempts, games: games))")
                .frame(width: 92, alignment: .trailing)
            Text(shootingPercentage(row.made, row.attempts))
                .frame(width: 58, alignment: .trailing)
                .fontWeight(.bold)
                .foregroundStyle(row.attempts > 0 ? Theme.ink : Theme.muted)
        }
        .padding(.vertical, 6)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }

    private func gameLogTab(_ profile: PlayerProfile) -> some View {
        let entries = (profile.gameLog + profile.postseasonGameLog).sorted {
            if $0.result.fixture.date != $1.result.fixture.date {
                return $0.result.fixture.date > $1.result.fixture.date
            }
            return $0.id > $1.id
        }
        return VStack(alignment: .leading, spacing: 5) {
            if entries.isEmpty {
                Text("暂无比赛")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .deskCard()
            } else {
                VStack(spacing: 0) {
                    logHeader
                    ForEach(entries) { entry in
                        if entry.line == nil {
                            dnpLogRow(entry)
                        } else {
                            Button {
                                shownResult = entry.result
                            } label: {
                                playedLogRow(entry)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .deskCard()
                Text("最近的在上面 · 点一行看那场的技术统计")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 2)
            }
        }
    }

    private var logHeader: some View {
        HStack(spacing: 2) {
            logHeading("日期", width: 34, alignment: .leading)
            Text("对手")
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            logHeading("结果", width: 68)
            logHeading("分钟", width: 25)
            logHeading("得分", width: 24)
            logHeading("篮板", width: 26)
            logHeading("助攻", width: 26)
            logHeading("投篮", width: 42)
        }
        .padding(.bottom, 3)
    }

    private func logHeading(_ title: String, width: CGFloat, alignment: Alignment = .trailing) -> some View {
        Text(title)
            .font(.system(size: 9.5, weight: .medium))
            .foregroundStyle(Theme.muted)
            .frame(width: width, alignment: alignment)
    }

    private func playedLogRow(_ entry: PlayerGameLogEntry) -> some View {
        HStack(spacing: 2) {
            Text(gameDate(entry.result.fixture.date))
                .frame(width: 34, alignment: .leading)
            opponentCell(entry)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(entry.won ? "胜" : "负") \(entry.teamPoints):\(entry.opponentPoints)")
                .fontWeight(.semibold)
                .foregroundStyle(entry.won ? Theme.win : Theme.loss)
                .frame(width: 68, alignment: .trailing)
            Text(String(entry.line?.minutes ?? 0)).frame(width: 25, alignment: .trailing)
            Text(String(entry.line?.points ?? 0))
                .fontWeight(.heavy)
                .foregroundStyle(Theme.mint)
                .frame(width: 24, alignment: .trailing)
            Text(String(entry.line?.rebounds ?? 0)).frame(width: 26, alignment: .trailing)
            Text(String(entry.line?.assists ?? 0)).frame(width: 26, alignment: .trailing)
            Text("\(entry.line?.made ?? 0)-\(entry.line?.attempted ?? 0)")
                .frame(width: 42, alignment: .trailing)
        }
        .font(.system(size: 9.5))
        .monospacedDigit()
        .foregroundStyle(Theme.ink)
        .frame(minHeight: 31)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
        .contentShape(Rectangle())
    }

    private func dnpLogRow(_ entry: PlayerGameLogEntry) -> some View {
        HStack(spacing: 2) {
            Text(gameDate(entry.result.fixture.date))
                .frame(width: 34, alignment: .leading)
            opponentCell(entry)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("伤停 · 未出场")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.gold)
                .frame(width: logStatAreaWidth, alignment: .center)
        }
        .font(.system(size: 9.5))
        .monospacedDigit()
        .foregroundStyle(Theme.ink)
        .frame(minHeight: 31)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }

    private func opponentCell(_ entry: PlayerGameLogEntry) -> some View {
        let opponent = season.team(entry.opponentID)
        return HStack(spacing: 2) {
            Text(entry.isHome ? "vs" : "@")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Theme.muted)
            if let opponent {
                TeamMark(team: opponent, size: 16, bare: true)
                Text(opponent.code)
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.ink)
            }
            if let roundLabel = entry.roundLabel {
                Text(roundLabel)
                    .font(.system(size: 6.5, weight: .semibold))
                    .foregroundStyle(Theme.mint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }
        }
        .lineLimit(1)
    }

    private func honorsTab(_ profile: PlayerProfile) -> some View {
        let entries = profile.player.honors.entries
        return VStack(alignment: .leading, spacing: 7) {
            if entries.isEmpty {
                Text("暂无荣誉")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .deskCard()
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                        VStack(spacing: 1) {
                            Text(entry.title)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text("×\(entry.count)")
                                .font(.system(size: 18, weight: .heavy))
                                .monospacedDigit()
                                .foregroundStyle(entry.major ? Theme.gold : Theme.ink)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.sub, in: RoundedRectangle(cornerRadius: 10))
                        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
                    }
                }
                Text("只列出拿过的。开档前的荣誉来自原版数据，赛季结束后奖项会自动累加。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 2)
            }

            SectionBar(title: "本季伤病")
            VStack(alignment: .leading, spacing: 0) {
                if profile.injuries.isEmpty {
                    Text("本季无伤病")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 35, alignment: .leading)
                } else {
                    ForEach(Array(profile.injuries.enumerated()), id: \.offset) { index, injury in
                        HStack {
                            Text("\(seasonDateLabel(injury.date, includeWeekday: false)) · 伤停 \(injury.days) 天")
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Spacer(minLength: 4)
                            Text(index == 0 && profile.player.injuryState > 0 ? "伤停中" : "已复出")
                                .fontWeight(.semibold)
                                .foregroundStyle(index == 0 && profile.player.injuryState > 0 ? Theme.gold : Theme.muted)
                        }
                        .font(.system(size: 10))
                        .padding(.vertical, 7)
                        if index < profile.injuries.count - 1 {
                            Divider().overlay(Theme.line)
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .deskCard()
        }
    }

    private var currentPlayerName: String {
        (game.season ?? season).players.first(where: { $0.id == playerID })?.name ?? "球员"
    }

    private var releasePenalty: Int {
        guard let player = (game.season ?? season).players.first(where: { $0.id == playerID }) else { return 0 }
        if let pending = player.pendingContract { return pending.salary }
        if (game.season ?? season).phase == .freeAgency && player.contractYears < 2 { return 0 }
        return player.salary
    }

    private func canRelease(_ player: Player) -> Bool {
        let current = game.season ?? season
        return !player.retired && player.teamID == current.userTeamID
            && (current.phase == .freeAgency || current.phase == .regularSeason)
    }

    private func releaseControl(_ player: Player) -> some View {
        let current = game.season ?? season
        let blocked = current.phase == .regularSeason && current.roster(team.id).count <= SalaryRules.rosterMin
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                showingReleaseConfirmation = true
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "person.crop.circle.badge.minus")
                    Text("裁掉球员")
                    Spacer()
                    Text("罚款 \(money(releasePenalty))")
                        .font(.system(size: 10, weight: .semibold))
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.loss)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.lossBackground, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(blocked || game.busy)
            if blocked {
                Text("常规赛期间至少保留 13 名球员。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.top, 4)
    }

    private func average(_ total: Int, games: Int) -> String {
        guard games > 0 else { return "—" }
        return (Double(total) / Double(games)).formatted(.number.precision(.fractionLength(1)))
    }

    private func shootingPercentage(_ made: Int, _ attempts: Int) -> String {
        guard attempts > 0 else { return "—" }
        return (Double(made) * 100 / Double(attempts)).formatted(.number.precision(.fractionLength(1))) + "%"
    }

    private func percent(_ value: Double?) -> String {
        guard let value else { return "—" }
        return (value * 100).formatted(.number.precision(.fractionLength(1))) + "%"
    }

    private func gameDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "M/d"
        return formatter.string(from: date)
    }
}
