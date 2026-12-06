import Foundation
import BMCore
import SwiftUI

private enum InjuryCenterSection: String, CaseIterable, Hashable {
    case current = "当前伤员"
    case history = "伤病记录"
}

private enum InjuryLeagueFilter: String, CaseIterable, Hashable {
    case all = "全部"
    case east = "东部"
    case west = "西部"
    case rotation = "只看轮换"
}

private enum InjuryHistoryScope: String, CaseIterable, Hashable {
    case myTeam = "我的球队"
    case league = "全联盟"
}

@MainActor
struct InjuryCenter: View {
    let season: Season
    let team: Team

    @Environment(\.dismiss) private var dismiss
    @State private var section: InjuryCenterSection = .current
    @State private var leagueFilter: InjuryLeagueFilter = .all
    @State private var historyScope: InjuryHistoryScope = .myTeam

    private var currentInjuries: [CurrentInjury] { season.currentInjuries() }
    private var myInjuries: [CurrentInjury] {
        currentInjuries.filter { $0.teamID == season.userTeamID }
    }
    private var leagueInjuries: [CurrentInjury] {
        currentInjuries.filter { $0.teamID != season.userTeamID }
    }
    private var filteredLeagueInjuries: [CurrentInjury] {
        leagueInjuries.filter { injury in
            switch leagueFilter {
            case .all: true
            case .east: season.team(injury.teamID)?.conference == .east
            case .west: season.team(injury.teamID)?.conference == .west
            case .rotation: injury.role != .outOfRotation
            }
        }
    }
    private var historyEntries: [InjuryHistoryEntry] {
        season.injuryHistory(teamID: historyScope == .myTeam ? season.userTeamID : nil)
    }
    private var historyTotals: [(playerID: Int, count: Int, days: Int)] {
        season.injuryTotals(teamID: season.userTeamID)
    }
    private var seasonLabel: String {
        let startYear = season.leagueCalendar.startYear
        return "\(startYear)-\(String(format: "%02d", (startYear + 1) % 100))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                sectionPicker
                if section == .current {
                    currentContent
                } else {
                    historyContent
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
        .navigationTitle("伤病中心")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button {
                    dismiss()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 12, weight: .semibold))
                        Text("更多")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .fixedSize()
                    .foregroundStyle(Theme.mint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("更多")
            }
        }
    }

    private var sectionPicker: some View {
        HStack(spacing: 0) {
            ForEach(InjuryCenterSection.allCases, id: \.self) { item in
                Button {
                    section = item
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(section == item ? Theme.ink : Theme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background {
                            if section == item {
                                RoundedRectangle(cornerRadius: 7).fill(Theme.panel)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Theme.chip, in: RoundedRectangle(cornerRadius: 9))
        .padding(.top, 4)
        .padding(.bottom, 10)
    }

    private var currentContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            metrics
            if !season.injuriesEnabled {
                injuriesDisabledBanner
            }

            sectionHeader("我的球队", trailing: "按还要缺阵排序")
            listPanel {
                if myInjuries.isEmpty {
                    healthyState("全员健康，没有伤员")
                } else {
                    ForEach(myInjuries.indices, id: \.self) { index in
                        currentInjuryRow(myInjuries[index], league: false)
                        if index < myInjuries.count - 1 {
                            rowDivider
                        }
                    }
                }
            }

            sectionHeader("全联盟", trailing: "按还要缺阵排序")
            leagueFilters
            listPanel {
                if filteredLeagueInjuries.isEmpty {
                    Text("当前筛选下没有伤员。")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                } else {
                    ForEach(filteredLeagueInjuries.indices, id: \.self) { index in
                        currentInjuryRow(filteredLeagueInjuries[index], league: true)
                        if index < filteredLeagueInjuries.count - 1 {
                            rowDivider
                        }
                    }
                }
            }

            Text("点球员打开球员详情。按还要缺阵的天数排序。轻伤 8 天以内，中度 9–50 天，重伤 50 天以上（原版分档）。其他球队的「首发 / 替补」是他健康时在本队自动阵容里的位置。")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.muted)
                .lineSpacing(1)
                .padding(.horizontal, 3)
                .padding(.top, 8)
            Color.clear.frame(height: 40)
        }
    }

    private var metrics: some View {
        HStack(spacing: 8) {
            metric(value: currentInjuries.count, title: "全联盟伤员", color: Theme.loss)
            metric(value: myInjuries.count, title: "我的球队",
                   color: myInjuries.isEmpty ? Theme.win : Theme.gold)
            metric(value: currentInjuries.filter { $0.role != .outOfRotation }.count,
                   title: "伤及轮换球员", color: Theme.gold)
        }
        .padding(.bottom, 4)
    }

    private func metric(value: Int, title: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(value)")
                .font(.system(size: 20, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(color)
            Text(title)
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.line)
        }
    }

    private var injuriesDisabledBanner: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("伤病已关闭")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text("当前存档已关闭伤病，不会新增伤停。可在 更多 → 设置 打开。")
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.line)
        }
        .padding(.top, 4)
    }

    private var leagueFilters: some View {
        HStack(spacing: 6) {
            ForEach(InjuryLeagueFilter.allCases, id: \.self) { filter in
                Button {
                    leagueFilter = filter
                } label: {
                    Text(filter.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(leagueFilter == filter ? Theme.onAccent : Theme.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            leagueFilter == filter ? Theme.mint : Theme.panel,
                            in: Capsule()
                        )
                        .overlay {
                            Capsule().strokeBorder(leagueFilter == filter ? Theme.mint : Theme.line)
                        }
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, 8)
    }

    private var historyContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            historyFilters
            if historyEntries.isEmpty {
                listPanel {
                    Text("这个赛季没有伤病记录。")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
            } else {
                if historyScope == .myTeam {
                    sectionHeader("球员伤病统计",
                                  trailing: "本季 \(historyTotals.reduce(0) { $0 + $1.count }) 次 · 共 \(historyTotals.reduce(0) { $0 + $1.days }) 天")
                    historyTotalsPanel
                }

                sectionHeader("伤病经过", trailing: "最近的在上面")
                listPanel {
                    ForEach(historyEntries.indices, id: \.self) { index in
                        historyRow(historyEntries[index])
                        if index < historyEntries.count - 1 {
                            rowDivider
                        }
                    }
                }
            }

            Text("每次伤病都会记下来，伤愈日期按受伤天数推算。以后的赛季会在上面增加按钮切换。")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.muted)
                .lineSpacing(1)
                .padding(.horizontal, 3)
                .padding(.top, 8)
        }
    }

    private var historyFilters: some View {
        HStack(spacing: 6) {
            Text(seasonLabel)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Theme.mint, in: Capsule())
            Text("|")
                .font(.system(size: 12))
                .foregroundStyle(Theme.line)
                .padding(.horizontal, 2)
            ForEach(InjuryHistoryScope.allCases, id: \.self) { scope in
                Button {
                    historyScope = scope
                } label: {
                    Text(scope.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(historyScope == scope ? Theme.onAccent : Theme.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            historyScope == scope ? Theme.mint : Theme.panel,
                            in: Capsule()
                        )
                        .overlay {
                            Capsule().strokeBorder(historyScope == scope ? Theme.mint : Theme.line)
                        }
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, 4)
    }

    private var historyTotalsPanel: some View {
        listPanel {
            ForEach(historyTotals.indices, id: \.self) { index in
                let total = historyTotals[index]
                HStack {
                    Text(season.players.first { $0.id == total.playerID }?.name ?? "未知球员")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    HStack(spacing: 3) {
                        Text("\(total.count)").foregroundStyle(Theme.ink).fontWeight(.bold)
                        Text("次 ·")
                        Text("\(total.days)").foregroundStyle(Theme.ink).fontWeight(.bold)
                        Text("天")
                    }
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.muted)
                    .monospacedDigit()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                if index < historyTotals.count - 1 {
                    rowDivider
                }
            }
        }
    }

    private func currentInjuryRow(_ injury: CurrentInjury, league: Bool) -> some View {
        PlayerDetailButton(playerID: injury.player.id, season: season, team: team) {
            currentInjuryRowContent(injury, league: league)
        }
    }

    private func currentInjuryRowContent(_ injury: CurrentInjury, league: Bool) -> some View {
        HStack(alignment: .top, spacing: 9) {
            PlayerThumb(playerID: injury.player.id, name: injury.player.name, width: 36, height: 36)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(injury.player.name)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .layoutPriority(1)
                    Text(severityLabel(injury.severity))
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(severityColor(injury.severity))
                        .lineLimit(1)
                    if league {
                        Text(shortRoleLabel(injury.role))
                            .font(.system(size: 10.5, weight: injury.role == .outOfRotation ? .medium : .semibold))
                            .foregroundStyle(injury.role == .outOfRotation ? Theme.muted : Theme.mint)
                            .lineLimit(1)
                    } else {
                        Text(roleLabel(injury.role))
                            .font(.system(size: 10.5, weight: injury.role == .outOfRotation ? .medium : .semibold))
                            .foregroundStyle(injury.role == .outOfRotation ? Theme.muted : Theme.mint)
                            .lineLimit(1)
                    }
                }
                .padding(.bottom, 3)

                if league {
                    leagueInjuryDetails(injury)
                } else {
                    Text(positionLabel(injury.player) + " · 综评 \(injury.player.rating)"
                         + (injury.injuryDate.map { " · \(injuryDateLabel($0))受伤" } ?? ""))
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }

                if !league, let totalDays = injury.totalDays, let injuryDate = injury.injuryDate {
                    HStack(spacing: 7) {
                        GeometryReader { geometry in
                            let progress = min(1, max(0, Double(totalDays - injury.remainingDays) / Double(max(1, totalDays))))
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.chip)
                                Capsule().fill(Theme.gold)
                                    .frame(width: geometry.size.width * progress)
                            }
                        }
                        .frame(height: 4)
                        Text("预计 \(injuryDateLabel(injury.expectedReturn))复出")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.muted)
                            .fixedSize()
                    }
                    .padding(.top, 5)
                    .accessibilityLabel("受伤 \(injuryDateLabel(injuryDate))，预计 \(injuryDateLabel(injury.expectedReturn)) 复出")
                }

                if !league, let replacement = injury.replacement {
                    HStack(spacing: 0) {
                        Text("由 ")
                        Text(replacement.name).fontWeight(.semibold)
                        Text(" 临时顶替\(roleLabel(injury.role))")
                    }
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(injury.remainingDays)天")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Theme.gold)
                    .monospacedDigit()
                Text("还要缺阵")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.top, 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func leagueInjuryDetails(_ injury: CurrentInjury) -> some View {
        HStack(spacing: 3) {
            if let team = season.team(injury.teamID) {
                TeamMark(team: team, size: 13, bare: true)
                Text(team.name)
                Text(" · ")
            }
            Text(positionLabel(injury.player) + " · 综评 \(injury.player.rating)"
                 + (injury.injuryDate.map { " · \(injuryDateLabel($0))受伤" } ?? ""))
        }
        .font(.system(size: 10.5))
        .foregroundStyle(Theme.muted)
        .lineLimit(1)
    }

    @ViewBuilder
    private func historyRow(_ entry: InjuryHistoryEntry) -> some View {
        if let player = entry.player {
            PlayerDetailButton(playerID: player.id, season: season, team: team) {
                historyRowContent(entry)
            }
        } else {
            historyRowContent(entry)
        }
    }

    private func historyRowContent(_ entry: InjuryHistoryEntry) -> some View {
        HStack(alignment: .top, spacing: 9) {
            PlayerThumb(playerID: entry.record.playerID, name: entry.player?.name ?? "?", width: 36, height: 36)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(entry.player?.name ?? "未知球员")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .layoutPriority(1)
                    Text(severityLabel(entry.severity))
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(severityColor(entry.severity))
                }
                .padding(.bottom, 3)
                HStack(spacing: 3) {
                    if historyScope == .league, let historyTeam = season.team(entry.record.teamID) {
                        TeamMark(team: historyTeam, size: 13, bare: true)
                        Text(historyTeam.name)
                        Text(" · ")
                    }
                    if let player = entry.player {
                        Text(positionLabel(player) + " · 综评 \(player.rating)")
                    } else {
                        Text("综评 —")
                    }
                    Text(" · \(injuryDateLabel(entry.record.date))受伤")
                }
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(entry.record.days)天")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(entry.healed ? Theme.ink : Theme.gold)
                    .monospacedDigit()
                Text(entry.healed ? "\(injuryDateLabel(entry.returnDate))伤愈" : "伤停中")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            .padding(.top, 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    private func sectionHeader(_ title: String, trailing: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 6)
            Text(trailing)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
        }
        .padding(.horizontal, 2)
        .padding(.top, 12)
        .padding(.bottom, 5)
    }

    private func listPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 13))
            .overlay {
                RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.line)
            }
            .clipShape(RoundedRectangle(cornerRadius: 13))
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
    }

    private func healthyState(_ title: String) -> some View {
        HStack(spacing: 9) {
            Text("✓")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Theme.win)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.ink)
        }
        .padding(12)
    }

    private func positionLabel(_ player: Player) -> String {
        [player.position.code, player.secondaryPosition?.code].compactMap { $0 }.joined(separator: "/")
    }

    private func roleLabel(_ role: InjuryRole) -> String {
        switch role {
        case let .starter(position): "首发 \(position.code)"
        case let .bench(position): "替补 \(position.code)"
        case .outOfRotation: "未进轮换"
        }
    }

    private func shortRoleLabel(_ role: InjuryRole) -> String {
        switch role {
        case .starter: "首发"
        case .bench: "替补"
        case .outOfRotation: "未进轮换"
        }
    }

    private func severityLabel(_ severity: InjurySeverity) -> String {
        switch severity {
        case .minor: "轻伤"
        case .moderate: "中度"
        case .severe: "重伤"
        }
    }

    private func severityColor(_ severity: InjurySeverity) -> Color {
        switch severity {
        case .minor: Theme.muted
        case .moderate: Theme.gold
        case .severe: Theme.loss
        }
    }

    private func injuryDateLabel(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let components = calendar.dateComponents([.month, .day], from: date)
        return "\(components.month ?? 1)月\(components.day ?? 1)日"
    }
}
