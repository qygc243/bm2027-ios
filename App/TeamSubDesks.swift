import BMCore
import SwiftUI

// MARK: - Shared Formatting Helpers

private func formatCompactSalary(_ salary: Int) -> String {
    if salary >= 100_000_000 {
        return String(format: "%.2f亿", Double(salary) / 100_000_000.0)
    }
    let wan = Int((Double(salary) / 10_000.0).rounded())
    return "\(wan)万"
}

private func coachGrade(_ value: Int) -> String {
    CoachSkillGrade.label(for: value)
}

private func divisionName(_ division: Int, conference: Conference) -> String {
    switch (conference, division) {
    case (.east, 1): return "大西洋赛区"
    case (.east, 2): return "中部赛区"
    case (.east, 3): return "东南赛区"
    case (.west, 1): return "西北赛区"
    case (.west, 2): return "太平洋赛区"
    case (.west, 3): return "西南赛区"
    default: return conference == .east ? "东部赛区" : "西部赛区"
    }
}

// MARK: - 1. Coach Desk

struct TeamCoachDesk: View {
    let season: Season
    let team: Team
    @ObservedObject var game: GameController

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @State private var plan: TeamCoachPlan
    @State private var activePicker: CoachRoleSlot?
    @State private var detailRequest: PlayerDetailRequest?

    enum CoachRoleSlot: String, Identifiable {
        case star1 = "当家球星 1"
        case star2 = "当家球星 2"
        case playmaker = "发牌手"
        case futureStar = "未来巨星"
        case futureCoach = "未来教父"

        var id: String { rawValue }
    }

    init(season: Season, team: Team, game: GameController) {
        self.season = season
        self.team = team
        self.game = game
        _plan = State(initialValue: season.effectiveCoachPlan())
    }

    private var roster: [Player] {
        season.roster(team.id).sorted { lhs, rhs in
            if lhs.rating != rhs.rating { return lhs.rating > rhs.rating }
            return lhs.id < rhs.id
        }
    }

    private var coach: Coach? {
        season.coaches.first { $0.teamID == team.id && !$0.retired }
    }

    private func player(for id: Int?) -> Player? {
        guard let id else { return nil }
        return roster.first { $0.id == id }
    }

    private func savePlan(_ updated: TeamCoachPlan) {
        let sanitized = updated.sanitized(roster: roster)
        plan = sanitized
        Task { await game.updateCoachPlan(sanitized) }
    }

    var body: some View {
        VStack(spacing: 12) {
            coreCard
            futureCard
            coachCard
        }
        .onChange(of: season.effectiveCoachPlan()) { newValue in
            if plan != newValue {
                plan = newValue
            }
        }
        .sheet(item: $activePicker) { slot in
            CoachRolePickerSheet(
                slot: slot,
                candidates: candidates(for: slot),
                selectedID: currentID(for: slot),
                onSelect: { selectedID in
                    applySelection(selectedID, to: slot)
                    activePicker = nil
                }
            )
            .environmentObject(assets)
            .environmentObject(themeStore)
        }
        .fullScreenCover(item: $detailRequest) { request in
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

    private var coreCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("球队核心")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("影响比赛出手与组织")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }

            HStack(spacing: 8) {
                roleSlotTile(
                    slot: .star1,
                    player: player(for: plan.starPlayerIDs.first),
                    subtitle: { "\($0.position.code) · \($0.rating)" },
                    emptyText: "点击指定"
                )
                roleSlotTile(
                    slot: .star2,
                    player: player(for: plan.starPlayerIDs.count > 1 ? plan.starPlayerIDs[1] : nil),
                    subtitle: { "\($0.position.code) · \($0.rating)" },
                    emptyText: "点击指定"
                )
                roleSlotTile(
                    slot: .playmaker,
                    player: player(for: plan.playmakerID),
                    subtitle: { "\($0.position.code) · 传 \($0.passing)" },
                    emptyText: "点击指定"
                )
            }

            Text("当家球星出手权重 +15%，发牌手传球助攻权重 +20%。点击更换，长按看详情。")
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
        }
        .padding(14)
        .deskCard()
    }

    private var futureCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("球队未来")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("加速成长 · 教练传承")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }

            HStack(spacing: 10) {
                roleSlotTile(
                    slot: .futureStar,
                    player: player(for: plan.futureStarID),
                    subtitle: { "\($0.age) 岁 · 成长 ×1.25" },
                    emptyText: "限 25 岁以下"
                )
                roleSlotTile(
                    slot: .futureCoach,
                    player: player(for: plan.futureCoachID),
                    subtitle: { "\($0.age) 岁 · 退役转教练" },
                    emptyText: "限 30 岁以上"
                )
            }
        }
        .padding(14)
        .deskCard()
    }

    private func roleSlotTile(
        slot: CoachRoleSlot,
        player: Player?,
        subtitle: (Player) -> String,
        emptyText: String
    ) -> some View {
        let active = player != nil
        return VStack(spacing: 6) {
            Text(slot.rawValue)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(active ? Theme.mint : Theme.muted)

            if let player {
                PlayerThumb(playerID: player.id, name: player.name, width: 38, height: 46)
                Text(player.name)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(subtitle(player))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            } else {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.panel)
                    .frame(width: 38, height: 46)
                    .overlay(
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                    )
                Text("未指定")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                Text(emptyText)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.muted.opacity(0.8))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(active ? Theme.active : Theme.tab)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(active ? Theme.accentBorder : Theme.line, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture {
            activePicker = slot
        }
        .onLongPressGesture {
            if let player {
                detailRequest = PlayerDetailRequest(playerID: player.id)
            }
        }
    }

    private var coachCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let coach {
                HStack(alignment: .center, spacing: 11) {
                    CoachAvatar(
                        coach: coach,
                        team: team,
                        width: 44,
                        height: 48,
                        cornerRadius: 10,
                        showTeamCornerBadge: false
                    )
                    .environmentObject(assets)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(coach.name)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Text("\(coach.age) 岁 · \(formatCompactSalary(coach.salary))/年 · 剩 \(coach.contractYears) 年 · 执教 \(coach.yearsCoached) 季")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        coachPill("执教 \(coachGrade(coach.techLevel))", color: Theme.mint, bg: Theme.active)
                        coachPill("培养 \(coachGrade(coach.techDev))", color: Theme.gold, bg: Theme.warm)
                    }
                }
            } else {
                Text("暂无主教练")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.ink)
            }

            Divider().overlay(Theme.line)

            tacticalSlider(
                title: "整体风格",
                value: Binding(
                    get: { plan.overallStyle },
                    set: { var next = plan; next.overallStyle = $0; savePlan(next) }
                ),
                left: "侧重进攻",
                mid: "均衡",
                right: "侧重防守",
                status: sliderStatus(plan.overallStyle, low: "侧重进攻", mid: "攻守均衡", high: "侧重防守")
            )

            tacticalSlider(
                title: "主攻区域",
                value: Binding(
                    get: { plan.attackZone },
                    set: { var next = plan; next.attackZone = $0; savePlan(next) }
                ),
                left: "低位强攻",
                mid: "均衡",
                right: "高位空间",
                status: sliderStatus(plan.attackZone, low: "偏重内线", mid: "内外均衡", high: "偏重外线")
            )

            tacticalSlider(
                title: "投射偏好",
                value: Binding(
                    get: { plan.shotPreference },
                    set: { var next = plan; next.shotPreference = $0; savePlan(next) }
                ),
                left: "中距离",
                mid: "均衡",
                right: "三分球",
                status: sliderStatus(plan.shotPreference, low: "中投优先", mid: "均衡投射", high: "三分优先")
            )

            tacticalSlider(
                title: "防守策略",
                value: Binding(
                    get: { plan.defenseStrategy },
                    set: { var next = plan; next.defenseStrategy = $0; savePlan(next) }
                ),
                left: "内线护框",
                mid: "均衡",
                right: "外线压迫",
                status: sliderStatus(plan.defenseStrategy, low: "护框优先", mid: "均衡防守", high: "外线压迫")
            )

            if season.isFreeAgencySigningWindow {
                Button {
                    Task { await game.openFreeAgency() }
                } label: {
                    HStack {
                        Image(systemName: "person.badge.plus")
                        Text("前往自由市场签约 / 更换教练")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.mint)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Theme.active, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .deskCard()
    }

    private func coachPill(_ text: String, color: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(bg, in: Capsule())
    }

    private func sliderStatus(_ value: Double, low: String, mid: String, high: String) -> String {
        if value < 0.38 { return low }
        if value > 0.62 { return high }
        return mid
    }

    private func tacticalSlider(
        title: String,
        value: Binding<Double>,
        left: String,
        mid: String,
        right: String,
        status: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(status)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.mint)
            }
            TacticalSlider(title: title, value: value.wrappedValue) { value.wrappedValue = $0 }
            HStack {
                Text(left)
                Spacer()
                Text(mid)
                Spacer()
                Text(right)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.muted)
        }
    }

    private func candidates(for slot: CoachRoleSlot) -> [Player] {
        switch slot {
        case .star1, .star2, .playmaker:
            return roster
        case .futureStar:
            return roster.filter { $0.age < 25 }
        case .futureCoach:
            return roster.filter { $0.age >= 30 }
        }
    }

    private func currentID(for slot: CoachRoleSlot) -> Int? {
        switch slot {
        case .star1: return plan.starPlayerIDs.first
        case .star2: return plan.starPlayerIDs.count > 1 ? plan.starPlayerIDs[1] : nil
        case .playmaker: return plan.playmakerID
        case .futureStar: return plan.futureStarID
        case .futureCoach: return plan.futureCoachID
        }
    }

    private func applySelection(_ selectedID: Int?, to slot: CoachRoleSlot) {
        var updated = plan
        switch slot {
        case .star1:
            let second = updated.starPlayerIDs.count > 1 ? updated.starPlayerIDs[1] : nil
            var list: [Int] = []
            if let selectedID { list.append(selectedID) }
            if let second, second != selectedID { list.append(second) }
            updated.starPlayerIDs = list
        case .star2:
            let first = updated.starPlayerIDs.first
            var list: [Int] = []
            if let first, first != selectedID { list.append(first) }
            if let selectedID { list.append(selectedID) }
            updated.starPlayerIDs = list
        case .playmaker:
            updated.playmakerID = selectedID
        case .futureStar:
            updated.futureStarID = selectedID
        case .futureCoach:
            updated.futureCoachID = selectedID
        }
        savePlan(updated)
    }
}

private struct CoachRolePickerSheet: View {
    let slot: TeamCoachDesk.CoachRoleSlot
    let candidates: [Player]
    let selectedID: Int?
    let onSelect: (Int?) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Button {
                    onSelect(nil)
                } label: {
                    HStack {
                        Text("取消指定")
                            .foregroundStyle(Theme.muted)
                        Spacer()
                        if selectedID == nil {
                            Image(systemName: "checkmark")
                                .foregroundStyle(Theme.mint)
                        }
                    }
                }

                if candidates.isEmpty {
                    Text("阵中暂无符合年龄条件的球员")
                        .foregroundStyle(Theme.muted)
                } else {
                    ForEach(candidates) { player in
                        Button {
                            onSelect(player.id)
                        } label: {
                            HStack(spacing: 10) {
                                PlayerThumb(playerID: player.id, name: player.name, width: 32, height: 38)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(player.name)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(Theme.ink)
                                    Text("\(player.position.code) · 综评 \(player.rating) · \(player.age) 岁 · 传球 \(player.passing)")
                                        .font(.system(size: 12))
                                        .foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                if selectedID == player.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Theme.mint)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("选择\(slot.rawValue)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

// MARK: - 2. Team Stats Desk

struct TeamStatsDesk: View {
    let season: Season
    let team: Team

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @State private var postseason = false
    @State private var showTotals = false
    @State private var sortColumn: StatSortColumn = .points
    @State private var detailRequest: PlayerDetailRequest?

    enum StatSortColumn: String, CaseIterable, Identifiable {
        case games = "场次"
        case minutes = "时间"
        case points = "得分"
        case rebounds = "篮板"
        case assists = "助攻"
        case steals = "抢断"
        case blocks = "盖帽"
        case turnovers = "失误"
        case fgPct = "投篮"
        case tpPct = "三分"
        case ftPct = "罚球"
        case eff = "效率"

        var id: String { rawValue }
    }

    private var summary: TeamStatsSummary {
        season.teamStats(teamID: team.id, postseason: postseason)
    }

    private var sortedRows: [TeamPlayerStatRow] {
        summary.rows.sorted { lhs, rhs in
            let lv = sortValue(lhs)
            let rv = sortValue(rhs)
            if lv != rv { return lv > rv }
            return lhs.id < rhs.id
        }
    }

    private func sortValue(_ row: TeamPlayerStatRow) -> Double {
        switch sortColumn {
        case .games: return Double(row.games)
        case .minutes: return showTotals ? Double(row.minutes) : row.minutesPerGame
        case .points: return showTotals ? Double(row.points) : row.pointsPerGame
        case .rebounds: return showTotals ? Double(row.rebounds) : row.reboundsPerGame
        case .assists: return showTotals ? Double(row.assists) : row.assistsPerGame
        case .steals: return showTotals ? Double(row.steals) : row.stealsPerGame
        case .blocks: return showTotals ? Double(row.blocks) : row.blocksPerGame
        case .turnovers: return showTotals ? Double(row.turnovers) : row.turnoversPerGame
        case .fgPct: return row.fieldGoalPct
        case .tpPct: return row.threePointPct
        case .ftPct: return row.freeThrowPct
        case .eff: return row.efficiencyPerGame
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            filterRow
            kpiGrid
            statsTableCard
        }
        .fullScreenCover(item: $detailRequest) { request in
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

    private var filterRow: some View {
        HStack(spacing: 10) {
            segmentedPill(
                leftTitle: "常规赛",
                rightTitle: "季后赛",
                isRight: $postseason
            )
            segmentedPill(
                leftTitle: "场均",
                rightTitle: "总计",
                isRight: $showTotals
            )
        }
    }

    private func segmentedPill(leftTitle: String, rightTitle: String, isRight: Binding<Bool>) -> some View {
        HStack(spacing: 0) {
            Button {
                isRight.wrappedValue = false
            } label: {
                Text(leftTitle)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(!isRight.wrappedValue ? Theme.onAccent : Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(!isRight.wrappedValue ? Theme.mint : Color.clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                isRight.wrappedValue = true
            } label: {
                Text(rightTitle)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(isRight.wrappedValue ? Theme.onAccent : Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(isRight.wrappedValue ? Theme.mint : Color.clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(3)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
    }

    private var kpiGrid: some View {
        HStack(spacing: 8) {
            kpiTile("场均得分", summary.games > 0 ? String(format: "%.1f", summary.pointsForPerGame) : "—", color: Theme.mint)
            kpiTile("场均失分", summary.games > 0 ? String(format: "%.1f", summary.pointsAgainstPerGame) : "—", color: Theme.ink)
            kpiTile("投篮 %", summary.games > 0 ? String(format: "%.1f%%", summary.fieldGoalPct * 100) : "—", color: Theme.ink)
            kpiTile("三分 %", summary.games > 0 ? String(format: "%.1f%%", summary.threePointPct * 100) : "—", color: Theme.gold)
        }
    }

    private func kpiTile(_ label: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.system(size: 16, weight: .heavy).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
        .padding(.horizontal, 10)
        .deskCard()
    }

    private var statsTableCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            if summary.rows.isEmpty {
                VStack(spacing: 6) {
                    Text(postseason ? "本赛季暂无季后赛数据" : "本赛季尚未开始比赛")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text("推进赛程后将自动统计全队与球员技术数据")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    VStack(spacing: 0) {
                        HStack {
                            Text("球员")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Theme.muted)
                            Spacer()
                        }
                        .frame(height: 36)
                        .padding(.leading, 12)

                        ForEach(sortedRows) { row in
                            Divider().overlay(Theme.line)
                            HStack(spacing: 7) {
                                PlayerThumb(playerID: row.id, name: row.name, width: 26, height: 32)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(row.name)
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(Theme.ink)
                                        .lineLimit(1)
                                    Text("\(row.position.code) · \(row.rating)")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(Theme.muted)
                                }
                                Spacer(minLength: 2)
                            }
                            .frame(height: 46)
                            .padding(.leading, 12)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                detailRequest = PlayerDetailRequest(playerID: row.id)
                            }
                            .onLongPressGesture {
                                detailRequest = PlayerDetailRequest(playerID: row.id)
                            }
                        }

                        Divider().overlay(Theme.mint.opacity(0.6))
                        HStack {
                            Text("全队合计")
                                .font(.system(size: 13, weight: .heavy))
                                .foregroundStyle(Theme.mint)
                            Spacer()
                        }
                        .frame(height: 42)
                        .padding(.leading, 12)
                        .background(Theme.active)
                    }
                    .frame(width: 134)

                    ScrollView(.horizontal, showsIndicators: false) {
                        VStack(spacing: 0) {
                            HStack(spacing: 0) {
                                ForEach(StatSortColumn.allCases) { col in
                                    Button {
                                        sortColumn = col
                                    } label: {
                                        Text(sortColumn == col ? "\(col.rawValue)↓" : col.rawValue)
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(sortColumn == col ? Theme.mint : Theme.muted)
                                            .frame(width: columnWidth(col), alignment: .trailing)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .frame(height: 36)
                            .padding(.trailing, 12)

                            ForEach(sortedRows) { row in
                                Divider().overlay(Theme.line)
                                HStack(spacing: 0) {
                                    ForEach(StatSortColumn.allCases) { col in
                                        Text(cellText(row: row, col: col))
                                            .font(.system(size: 12.5, weight: sortColumn == col ? .heavy : .semibold).monospacedDigit())
                                            .foregroundStyle(sortColumn == col ? Theme.mint : Theme.ink)
                                            .frame(width: columnWidth(col), alignment: .trailing)
                                    }
                                }
                                .frame(height: 46)
                                .padding(.trailing, 12)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    detailRequest = PlayerDetailRequest(playerID: row.id)
                                }
                                .onLongPressGesture {
                                    detailRequest = PlayerDetailRequest(playerID: row.id)
                                }
                            }

                            Divider().overlay(Theme.mint.opacity(0.6))
                            HStack(spacing: 0) {
                                ForEach(StatSortColumn.allCases) { col in
                                    Text(teamTotalText(col: col))
                                        .font(.system(size: 12.5, weight: .heavy).monospacedDigit())
                                        .foregroundStyle(Theme.mint)
                                        .frame(width: columnWidth(col), alignment: .trailing)
                                }
                            }
                            .frame(height: 42)
                            .padding(.trailing, 12)
                            .background(Theme.active)
                        }
                    }
                }

                Text("横向滑动查看更多数据 · 点击表头排序 · 点击或长按球员看详情")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .deskCard()
    }

    private func columnWidth(_ col: StatSortColumn) -> CGFloat {
        switch col {
        case .games: return 46
        case .fgPct, .tpPct, .ftPct: return 58
        default: return 52
        }
    }

    private func cellText(row: TeamPlayerStatRow, col: StatSortColumn) -> String {
        switch col {
        case .games: return "\(row.games)"
        case .minutes: return showTotals ? "\(row.minutes)" : String(format: "%.1f", row.minutesPerGame)
        case .points: return showTotals ? "\(row.points)" : String(format: "%.1f", row.pointsPerGame)
        case .rebounds: return showTotals ? "\(row.rebounds)" : String(format: "%.1f", row.reboundsPerGame)
        case .assists: return showTotals ? "\(row.assists)" : String(format: "%.1f", row.assistsPerGame)
        case .steals: return showTotals ? "\(row.steals)" : String(format: "%.1f", row.stealsPerGame)
        case .blocks: return showTotals ? "\(row.blocks)" : String(format: "%.1f", row.blocksPerGame)
        case .turnovers: return showTotals ? "\(row.turnovers)" : String(format: "%.1f", row.turnoversPerGame)
        case .fgPct: return String(format: "%.1f%%", row.fieldGoalPct * 100)
        case .tpPct: return String(format: "%.1f%%", row.threePointPct * 100)
        case .ftPct: return String(format: "%.1f%%", row.freeThrowPct * 100)
        case .eff: return String(format: "%.1f", row.efficiencyPerGame)
        }
    }

    private func teamTotalText(col: StatSortColumn) -> String {
        let g = max(1, summary.games)
        switch col {
        case .games: return "\(summary.games)"
        case .minutes: return showTotals ? "\(summary.rows.reduce(0) { $0 + $1.minutes })" : "240.0"
        case .points: return showTotals ? "\(Int((summary.pointsForPerGame * Double(g)).rounded()))" : String(format: "%.1f", summary.pointsForPerGame)
        case .rebounds: return showTotals ? "\(Int((summary.reboundsPerGame * Double(g)).rounded()))" : String(format: "%.1f", summary.reboundsPerGame)
        case .assists: return showTotals ? "\(Int((summary.assistsPerGame * Double(g)).rounded()))" : String(format: "%.1f", summary.assistsPerGame)
        case .steals: return showTotals ? "\(Int((summary.stealsPerGame * Double(g)).rounded()))" : String(format: "%.1f", summary.stealsPerGame)
        case .blocks: return showTotals ? "\(Int((summary.blocksPerGame * Double(g)).rounded()))" : String(format: "%.1f", summary.blocksPerGame)
        case .turnovers: return showTotals ? "\(Int((summary.turnoversPerGame * Double(g)).rounded()))" : String(format: "%.1f", summary.turnoversPerGame)
        case .fgPct: return String(format: "%.1f%%", summary.fieldGoalPct * 100)
        case .tpPct: return String(format: "%.1f%%", summary.threePointPct * 100)
        case .ftPct: return String(format: "%.1f%%", summary.freeThrowPct * 100)
        case .eff: return "—"
        }
    }
}

// MARK: - 3. Team Finances Desk

struct TeamFinancesDesk: View {
    let season: Season
    let team: Team
    @ObservedObject var game: GameController

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @State private var detailRequest: PlayerDetailRequest?
    @State private var releaseTarget: Player?

    private var snapshot: TeamFinancesSnapshot {
        season.teamFinances(teamID: team.id)
    }

    private var canReleasePlayers: Bool {
        team.id == season.userTeamID
            && (season.phase == .freeAgency || season.phase == .regularSeason)
            && snapshot.rosterCount > SalaryRules.rosterMin
    }

    var body: some View {
        VStack(spacing: 12) {
            capSummaryCard
            contractsCard
        }
        .fullScreenCover(item: $detailRequest) { request in
            PlayerDetailSheet(
                playerID: request.playerID,
                season: season,
                team: team,
                initialTab: request.initialTab
            )
            .environmentObject(themeStore)
            .environmentObject(assets)
        }
        .alert(
            "确认裁掉 \(releaseTarget?.name ?? "")？",
            isPresented: Binding(
                get: { releaseTarget != nil },
                set: { if !$0 { releaseTarget = nil } }
            )
        ) {
            Button("取消", role: .cancel) { releaseTarget = nil }
            Button("确认裁员", role: .destructive) {
                if let target = releaseTarget {
                    releaseTarget = nil
                    Task { await game.releasePlayer(target.id) }
                }
            }
        } message: {
            if let target = releaseTarget {
                Text("裁掉后该球员将进入自由市场，其年薪 \(formatCompactSalary(target.salary)) 将计入下一季裁人罚金。")
            }
        }
    }

    private var capSummaryCard: some View {
        let overCap = snapshot.capSpace < 0
        let statusText = overCap
            ? "超帽 \(formatCompactSalary(-snapshot.capSpace))"
            : "帽下空间 \(formatCompactSalary(snapshot.capSpace))"
        let hardRatio = max(1.0, Double(snapshot.hardCap))
        let fillFraction = min(1.0, Double(snapshot.currentPayroll) / hardRatio)
        let capFraction = min(1.0, Double(snapshot.salaryCap) / hardRatio)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("薪资帽与空间")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(statusText)
                    .font(.system(size: 13, weight: .bold).monospacedDigit())
                    .foregroundStyle(overCap ? Theme.gold : Theme.mint)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Theme.tab)
                        .frame(height: 10)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: overCap ? [Theme.mint, Theme.gold] : [Theme.mint, Theme.mint],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(8, geo.size.width * fillFraction), height: 10)
                    Rectangle()
                        .fill(Theme.ink.opacity(0.75))
                        .frame(width: 2, height: 16)
                        .offset(x: geo.size.width * capFraction - 1)
                }
            }
            .frame(height: 16)

            HStack {
                Text("本季 \(formatCompactSalary(snapshot.currentPayroll))")
                Spacer()
                Text("工资帽 \(formatCompactSalary(snapshot.salaryCap))")
                Spacer()
                Text("硬帽 \(formatCompactSalary(snapshot.hardCap))")
            }
            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
            .foregroundStyle(Theme.muted)

            Divider().overlay(Theme.line)

            HStack(spacing: 8) {
                financeMetric(
                    value: snapshot.midLevelExceptionAvailable ? "可用" : "已用",
                    label: "中产例外 \(formatCompactSalary(snapshot.midLevelExceptionAmount))",
                    color: snapshot.midLevelExceptionAvailable ? Theme.mint : Theme.muted
                )
                financeMetric(
                    value: formatCompactSalary(snapshot.deadMoney),
                    label: "裁人罚金",
                    color: snapshot.deadMoney > 0 ? Theme.gold : Theme.ink
                )
                financeMetric(
                    value: "\(snapshot.rosterCount) / \(snapshot.rosterMax)",
                    label: "阵容人数",
                    color: Theme.ink
                )
            }
        }
        .padding(14)
        .deskCard()
    }

    private func financeMetric(value: String, label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 16, weight: .heavy).monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var contractsCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text("合同明细")
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(["本季", "第2年", "第3年", "第4年"], id: \.self) { title in
                    Text(title)
                        .frame(width: 46, alignment: .trailing)
                }
            }
            .font(.system(size: 11.5, weight: .bold))
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            if let coachRow = snapshot.coachRow {
                Divider().overlay(Theme.line)
                salaryRowView(coachRow, isCoach: true)
            }

            ForEach(snapshot.playerRows) { row in
                Divider().overlay(Theme.line)
                salaryRowView(row, isCoach: false)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if let pid = row.playerID {
                            detailRequest = PlayerDetailRequest(playerID: pid)
                        }
                    }
                    .contextMenu {
                        if let pid = row.playerID {
                            Button {
                                detailRequest = PlayerDetailRequest(playerID: pid)
                            } label: {
                                Label("查看球员详情", systemImage: "person.text.rectangle")
                            }
                            if canReleasePlayers, let player = season.players.first(where: { $0.id == pid }) {
                                Button(role: .destructive) {
                                    releaseTarget = player
                                } label: {
                                    Label("裁掉球员", systemImage: "person.fill.xmark")
                                }
                            }
                        }
                    }
            }

            Divider().overlay(Theme.mint.opacity(0.6))
            HStack(spacing: 4) {
                Text("总薪资（\(snapshot.rosterCount) 人）")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Theme.mint)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(0..<4, id: \.self) { idx in
                    Text(formatCompactSalary(snapshot.yearlyTotals[idx]))
                        .font(.system(size: 11.5, weight: .heavy).monospacedDigit())
                        .foregroundStyle(Theme.mint)
                        .frame(width: 46, alignment: .trailing)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Theme.active)

            Text(canReleasePlayers ? "点击球员查看详情 · 长按球员可查看详情或裁员" : "点击或长按球员查看详情")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .deskCard()
    }

    private func salaryRowView(_ row: TeamSalaryRow, isCoach: Bool) -> some View {
        HStack(spacing: 4) {
            HStack(spacing: 8) {
                if isCoach {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.active)
                        .frame(width: 28, height: 34)
                        .overlay(
                            Text("教")
                                .font(.system(size: 12, weight: .heavy))
                                .foregroundStyle(Theme.mint)
                        )
                } else if let pid = row.playerID {
                    PlayerThumb(playerID: pid, name: row.name, width: 28, height: 34)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.name)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text(row.subtitle)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(row.isExpiring ? Theme.gold : Theme.muted)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ForEach(0..<4, id: \.self) { idx in
                let value = row.yearlySalaries[idx]
                Text(value.map(formatCompactSalary) ?? "—")
                    .font(.system(size: 11.5, weight: value != nil ? .bold : .regular).monospacedDigit())
                    .foregroundStyle(value != nil ? Theme.ink : Theme.muted.opacity(0.6))
                    .frame(width: 46, alignment: .trailing)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

// MARK: - 4. Team Info Desk

struct TeamInfoDesk: View {
    let season: Season
    let team: Team
    @ObservedObject var game: GameController

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @State private var detailRequest: PlayerDetailRequest?
    @State private var showHistory = false

    private var info: TeamInfoSnapshot {
        season.teamInfo(teamID: team.id, archives: game.archives.compactMap(\.summary))
    }

    private var seasonLabel: String {
        let y = season.leagueCalendar.startYear
        return "\(y)–\(String(format: "%02d", (y + 1) % 100)) 赛季"
    }

    var body: some View {
        VStack(spacing: 12) {
            heroCard
            overviewCard
            starsCard
            picksCard
            honorsCard
        }
        .fullScreenCover(item: $detailRequest) { request in
            PlayerDetailSheet(
                playerID: request.playerID,
                season: season,
                team: team,
                initialTab: request.initialTab
            )
            .environmentObject(themeStore)
            .environmentObject(assets)
        }
        .sheet(isPresented: $showHistory) {
            SeasonSummaryDesk(season: season, archives: game.archives, team: team)
                .environmentObject(themeStore)
                .environmentObject(assets)
        }
    }

    private var heroCard: some View {
        HStack(spacing: 14) {
            TeamMark(team: team, size: 54, bare: true)
            VStack(alignment: .leading, spacing: 5) {
                Text("\(team.city) \(team.name)")
                    .font(.system(size: 19, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                Text("\(team.conference == .east ? "东部" : "西部") · \(divisionName(team.division, conference: team.conference)) · \(seasonLabel)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                HStack(spacing: 6) {
                    badge(info.strategyLabel, fg: Theme.mint, bg: Theme.active)
                    badge("\(team.conference == .east ? "东部" : "西部")第 \(info.conferenceRank)", fg: Theme.gold, bg: Theme.warm)
                }
            }
            Spacer()
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: [Theme.active, Theme.panel],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Theme.accentBorder, lineWidth: 1)
        )
    }

    private func badge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(bg, in: Capsule())
    }

    private var overviewCard: some View {
        let total = info.wins + info.losses
        let pct = total > 0 ? String(format: "%.1f%%", Double(info.wins) / Double(total) * 100) : "—"
        let offText = info.offenseRank.map { "第 \($0)" } ?? "—"
        let defText = info.defenseRank.map { "第 \($0)" } ?? "—"
        let coachText = info.coach.map {
            "\($0.name) (执教 \(coachGrade($0.techLevel)) / 培养 \(coachGrade($0.techDev)))"
        } ?? "空缺"

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("球队与本季概况")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("已赛 \(total) 场")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                kvTile("常规赛战绩", "\(info.wins) 胜 \(info.losses) 负 (\(pct))")
                kvTile("主客场战绩", "主 \(info.homeWins)–\(info.homeLosses) · 客 \(info.awayWins)–\(info.awayLosses)")
                kvTile("进攻 / 防守排名", "\(offText) / \(defText)")
                kvTile("主教练", coachText)
            }
        }
        .padding(14)
        .deskCard()
    }

    private func kvTile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.system(size: 14, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var starsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("当家球星")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("队内综评前 3")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }

            HStack(spacing: 8) {
                ForEach(info.topStars) { star in
                    VStack(spacing: 5) {
                        PlayerThumb(playerID: star.id, name: star.name, width: 40, height: 48)
                        Text(star.name)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text("综评 \(star.rating)")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(Theme.mint)
                        Text(
                            star.pointsPerGame > 0
                                ? String(format: "%.1f分 %.1f板", star.pointsPerGame, star.reboundsPerGame)
                                : star.position.code
                        )
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 6)
                    .background(Theme.tab, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Theme.line, lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onTapGesture {
                        detailRequest = PlayerDetailRequest(playerID: star.id)
                    }
                    .onLongPressGesture {
                        detailRequest = PlayerDetailRequest(playerID: star.id)
                    }
                }
            }
        }
        .padding(14)
        .deskCard()
    }

    private var picksCard: some View {
        let teamByID = Dictionary(uniqueKeysWithValues: season.teams.map { ($0.id, $0) })
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("未来选秀权")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("共 \(info.draftPicks.count) 个")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }

            if info.draftPicks.isEmpty {
                Text("暂无未来选秀权")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(info.draftPicks, id: \.key) { pick in
                        let isFirst = pick.round == 1
                        let origin = pick.originalTeamID == team.id
                            ? "自留"
                            : (teamByID[pick.originalTeamID]?.name ?? "其他")
                        Text("\(String(pick.draftYear)) \(isFirst ? "首轮" : "次轮") (\(origin))")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(isFirst ? Theme.mint : Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .frame(maxWidth: .infinity)
                            .background(
                                isFirst ? Theme.active : Theme.tab,
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(isFirst ? Theme.accentBorder : Theme.line, lineWidth: 1)
                            )
                    }
                }
            }
        }
        .padding(14)
        .deskCard()
    }

    private var honorsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("队史荣誉")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button {
                    showHistory = true
                } label: {
                    Text("查看历史成绩 ›")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(Theme.mint)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                honorTile("总冠军", count: info.championships)
                honorTile("分区冠军", count: info.conferenceTitles)
                honorTile("常规赛第一", count: info.regularSeasonFirsts)
            }
        }
        .padding(14)
        .deskCard()
    }

    private func honorTile(_ title: String, count: Int) -> some View {
        VStack(spacing: 3) {
            Text("\(count)")
                .font(.system(size: 20, weight: .black).monospacedDigit())
                .foregroundStyle(count > 0 ? Theme.gold : Theme.muted)
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Theme.tab, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}


/// Drags locally and saves once on release, so the plan is not rewritten on every step.
private struct TacticalSlider: View {
    let title: String
    let value: Double
    let onCommit: (Double) -> Void
    @State private var shown: Double
    @State private var dragging = false

    private let thumb: CGFloat = 26
    private let step = 0.05

    init(title: String, value: Double, onCommit: @escaping (Double) -> Void) {
        self.title = title
        self.value = value
        self.onCommit = onCommit
        _shown = State(initialValue: value)
    }

    var body: some View {
        GeometryReader { geo in
            let usable = max(1, geo.size.width - thumb)
            let x = CGFloat(shown) * usable
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Theme.line)
                    .frame(height: 6)
                    .padding(.horizontal, thumb / 2)
                Capsule()
                    .fill(Theme.mint)
                    .frame(width: x, height: 6)
                    .offset(x: thumb / 2)
                Circle()
                    .fill(Color.white)
                    .frame(width: thumb, height: thumb)
                    .overlay { Circle().strokeBorder(Theme.mint, lineWidth: 2) }
                    .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                    .scaleEffect(dragging ? 1.12 : 1)
                    .offset(x: x)
            }
            .frame(height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        dragging = true
                        shown = snapped(Double((drag.location.x - thumb / 2) / usable))
                    }
                    .onEnded { _ in
                        dragging = false
                        if abs(shown - value) > 0.001 { onCommit(shown) }
                    }
            )
            .animation(.easeOut(duration: 0.12), value: dragging)
        }
        .frame(height: 32)
        .onChange(of: value) { newValue in
            if !dragging { shown = newValue }
        }
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue("\(Int((shown * 100).rounded()))%")
        .accessibilityIdentifier("coach-slider-\(title)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: shown = snapped(shown + step)
            case .decrement: shown = snapped(shown - step)
            @unknown default: return
            }
            onCommit(shown)
        }
    }

    private func snapped(_ raw: Double) -> Double {
        let clamped = min(1, max(0, raw))
        return (clamped / step).rounded() * step
    }
}
