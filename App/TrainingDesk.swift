import BMCore
import SwiftUI

@MainActor
struct TrainingDesk: View {
    let initialSeason: Season
    let team: Team
    @ObservedObject var game: GameController
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @State private var selectedPlayer: Player?
    @State private var playerDetailRequest: PlayerDetailRequest?
    @State private var longPressedPlayerID: Int?
    @State private var showSummer = false

    private var season: Season { game.season ?? initialSeason }
    private var roster: [Player] {
        season.roster(team.id).sorted {
            if $0.rating != $1.rating { return $0.rating > $1.rating }
            return $0.id < $1.id
        }
    }
    private var coach: Coach? { season.coach(of: team.id) }
    private var coachDevelopment: Int { coach?.techDev ?? -2 }

    var body: some View {
        VStack(spacing: 10) {
            if let report = season.summerLeague, report.teamID == team.id, !report.games.isEmpty {
                DeskButton("\(report.year) 夏联战报 · \(report.wins) 胜 \(report.games.count - report.wins) 负",
                           icon: "sun.max.fill") {
                    showSummer = true
                }
                .accessibilityIdentifier("summer-review")
                .fullScreenCover(isPresented: $showSummer) {
                    SummerLeagueDesk(initialSeason: season, team: team, reviewOnly: true)
                }
            }
            overviewCard
            sortHintRow
            playerList
        }
        .sheet(item: $selectedPlayer) { player in
            TrainingPlanSheet(player: player, initialSeason: season, team: team)
                .environmentObject(game)
                .environmentObject(themeStore)
                .environmentObject(assets)
        }
        .fullScreenCover(item: $playerDetailRequest, onDismiss: {
            longPressedPlayerID = nil
        }) { request in
            PlayerDetailSheet(
                playerID: request.playerID,
                season: season,
                team: detailTeam(for: request.playerID)
            )
            .environmentObject(game)
            .environmentObject(themeStore)
            .environmentObject(assets)
        }
    }

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("TRAINING")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(Theme.mint)
                    Text("全队训练")
                        .font(.system(size: 22, weight: .bold))
                        .tracking(-0.5)
                        .foregroundStyle(Theme.ink)
                }
                Spacer(minLength: 0)
                Button {
                    Task { await game.assignTrainingByPosition() }
                } label: {
                    Label("按位置安排", systemImage: "wand.and.stars")
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .frame(height: 38)
                        .background(Theme.tab, in: RoundedRectangle(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
                }
                .buttonStyle(.plain)
                .disabled(game.busy)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("训练只改方向，不加总量")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text("重点技能获得的成长更多，其他技能相应减少。年轻球员和培养能力更强的教练，能转移更多成长机会。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)
            }

            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)

            HStack(alignment: .top, spacing: 8) {
                metric(
                    title: "已安排",
                    value: "\(plannedCount)/\(roster.count)",
                    detail: "名球员",
                    color: Theme.ink
                )
                metric(
                    title: "主教练",
                    value: coach?.name ?? "暂无",
                    detail: "培养 \(signedValue(coachDevelopment))",
                    color: Theme.ink
                )
                metric(
                    title: "本季平均综评",
                    value: signedRatingChange(meanRatingChange),
                    detail: "当前阵容",
                    color: deltaColor(meanRatingChange)
                )
            }
        }
        .padding(12)
        .deskCard()
    }

    private var sortHintRow: some View {
        HStack {
            Label("按综评排序", systemImage: "arrow.down")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(Theme.panel, in: Capsule())
                .overlay { Capsule().strokeBorder(Theme.line) }
            Spacer()
            Text("长按看球员详情")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 2)
    }

    private var playerList: some View {
        VStack(spacing: 0) {
            if roster.isEmpty {
                Text("当前没有球员")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 90)
            } else {
                ForEach(roster, id: \.id) { player in
                    Button {
                        if longPressedPlayerID == player.id {
                            longPressedPlayerID = nil
                            return
                        }
                        selectedPlayer = player
                    } label: {
                        playerRow(player)
                            .contentShape(Rectangle())
                            .onLongPressGesture(minimumDuration: 0.4) {
                                longPressedPlayerID = player.id
                                playerDetailRequest = PlayerDetailRequest(playerID: player.id)
                            }
                    }
                    .buttonStyle(.plain)
                    if player.id != roster.last?.id {
                        Divider().overlay(Theme.line).padding(.leading, 57)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .deskCard()
    }

    private func playerRow(_ player: Player) -> some View {
        let plan = season.trainingPlans[player.id] ?? .balanced
        let focusNames = plan.focusSkills.map(skillName)
        let ratingChange = player.rating - season.openingRatings[player.id, default: player.rating]
        return HStack(spacing: 9) {
            PlayerThumb(playerID: player.id, name: player.name, width: 40, height: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(player.name)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text("\(player.position.code) · \(player.age) 岁 · 潜力 \(PotentialGrade.label(for: player.potential))")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    planChip(plan)
                    if !focusNames.isEmpty {
                        Text(focusNames.joined(separator: " · "))
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 2)
            VStack(alignment: .trailing, spacing: 3) {
                Text("\(player.rating)")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                Text("本季 \(signedValue(ratingChange))")
                    .font(.system(size: 9, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(deltaColor(Double(ratingChange)))
            }
            .frame(minWidth: 48, alignment: .trailing)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    private func planChip(_ plan: TrainingPlan) -> some View {
        let isBalanced: Bool
        let title: String
        switch plan {
        case .balanced:
            isBalanced = true
            title = "全面发展"
        case .role(let role):
            isBalanced = false
            title = role.title
        case .custom:
            isBalanced = false
            title = "自定义"
        }
        return Text(title)
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(isBalanced ? Theme.muted : Theme.mint)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(isBalanced ? Theme.chip : Theme.active, in: Capsule())
    }

    private func metric(title: String, value: String, detail: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var plannedCount: Int {
        roster.filter { season.trainingPlans[$0.id, default: .balanced] != .balanced }.count
    }

    private var meanRatingChange: Double {
        guard !roster.isEmpty else { return 0 }
        let total = roster.reduce(0.0) { sum, player in
            sum + Double(player.rating - season.openingRatings[player.id, default: player.rating])
        }
        return total / Double(roster.count)
    }

    private func detailTeam(for playerID: Int) -> Team {
        guard let player = season.players.first(where: { $0.id == playerID }),
              let playerTeam = season.team(player.teamID) else { return team }
        return playerTeam
    }
}

@MainActor
private struct TrainingPlanSheet: View {
    private enum EditorMode: String, CaseIterable, Identifiable {
        case roles = "角色模板"
        case custom = "自定义"

        var id: String { rawValue }
    }

    let player: Player
    let initialSeason: Season
    let team: Team
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.dismiss) private var dismiss
    @State private var mode: EditorMode
    @State private var selectedRole: TrainingRole?
    @State private var customSkills: [Int]

    init(player: Player, initialSeason: Season, team: Team) {
        self.player = player
        self.initialSeason = initialSeason
        self.team = team
        switch initialSeason.trainingPlans[player.id] ?? .balanced {
        case .balanced:
            _mode = State(initialValue: .roles)
            _selectedRole = State(initialValue: nil)
            _customSkills = State(initialValue: [])
        case .role(let role):
            _mode = State(initialValue: .roles)
            _selectedRole = State(initialValue: role)
            _customSkills = State(initialValue: role.skills)
        case .custom(let skills):
            _mode = State(initialValue: .custom)
            _selectedRole = State(initialValue: nil)
            _customSkills = State(initialValue: Array(skills.sorted().prefix(3)))
        }
    }

    private var season: Season { game.season ?? initialSeason }
    private var focusSkills: [Int] { draftPlan.focusSkills }
    private var focusedSet: Set<Int> { Set(focusSkills) }
    private var coachDevelopment: Int { season.coach(of: team.id)?.techDev ?? -2 }
    private var probabilities: [Int: Int] { TrainingRules.rawProbabilities(for: player) }
    private var share: Double {
        TrainingRules.transferShare(age: player.age, coachDev: coachDevelopment)
    }
    private var otherSkills: [Int] { (1...8).filter { !focusedSet.contains($0) } }
    private var focusMultiplier: Double {
        guard let index = focusSkills.first else { return 1 }
        return TrainingRules.multiplier(
            skillIndex: index,
            focus: focusSkills,
            probabilities: probabilities,
            share: share,
            increment: true
        )
    }
    private var otherMultiplier: Double {
        guard let index = otherSkills.first else { return 1 }
        return TrainingRules.multiplier(
            skillIndex: index,
            focus: focusSkills,
            probabilities: probabilities,
            share: share,
            increment: true
        )
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    playerHeader
                    Picker("训练方式", selection: $mode) {
                        ForEach(EditorMode.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    if mode == .roles {
                        roleGrid
                    } else {
                        customGrid
                    }
                    skillTable
                    effectCard
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 12)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            actionBar
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onChange(of: mode) { selectedMode in
            if selectedMode == .custom {
                if customSkills.isEmpty, let selectedRole {
                    customSkills = selectedRole.skills
                }
            } else if selectedRole == nil {
                selectedRole = TrainingRules.autoRole(for: player)
            }
        }
    }

    private var playerHeader: some View {
        HStack(spacing: 10) {
            PlayerThumb(playerID: player.id, name: player.name, width: 48, height: 54)
            VStack(alignment: .leading, spacing: 4) {
                Text(player.name)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                let ratingChange = player.rating - season.openingRatings[player.id, default: player.rating]
                Text("\(player.position.code) · \(player.age) 岁 · 潜力 \(PotentialGrade.label(for: player.potential)) · 综评 \(player.rating)（本季 \(signedValue(ratingChange))）")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 30, height: 30)
                    .background(Theme.tab, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭")
        }
    }

    private var roleGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 2), spacing: 7) {
            ForEach(0..<6, id: \.self) { index in
                let role = index == 0 ? nil : TrainingRole.allCases[index - 1]
                let selected = role.map { selectedRole?.rawValue == $0.rawValue } ?? (selectedRole == nil)
                Button {
                    selectedRole = role
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(role?.title ?? "全面发展")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(selected ? Theme.mint : Theme.ink)
                        Text(role.map { $0.skills.map(skillName).joined(separator: " · ") } ?? "八项技能均衡成长")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 51, alignment: .leading)
                    .padding(.horizontal, 10)
                    .background(selected ? Theme.active : Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(selected ? Theme.accentBorder : Theme.line, lineWidth: selected ? 1.5 : 1)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var customGrid: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("选择 1–3 项重点技能")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(customSkills.count)/3")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(customSkills.count == 3 ? Theme.mint : Theme.muted)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(1...8, id: \.self) { index in
                    let selected = customSkills.contains(index)
                    let disabled = !selected && customSkills.count >= 3
                    Button {
                        toggleCustomSkill(index)
                    } label: {
                        VStack(spacing: 4) {
                            Text(skillName(index))
                                .font(.system(size: 10, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text("\(skillValue(player.skills, index: index))")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .monospacedDigit()
                        }
                        .foregroundStyle(selected ? Theme.mint : Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 43)
                        .background(selected ? Theme.active : Theme.panel, in: RoundedRectangle(cornerRadius: 10))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(selected ? Theme.accentBorder : Theme.line, lineWidth: selected ? 1.5 : 1)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(disabled)
                    .opacity(disabled ? 0.48 : 1)
                }
            }
            if customSkills.count == 3 {
                Text("已达到 3 项上限，先取消一项再选择其他技能。")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private var skillTable: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack {
                Text("技能成长")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("当前 · 本季")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.bottom, 3)
            ForEach(1...8, id: \.self) { index in
                skillRow(index)
            }
        }
    }

    private func skillRow(_ index: Int) -> some View {
        let value = skillValue(player.skills, index: index)
        let delta = skillDelta(index)
        let focused = focusedSet.contains(index)
        return HStack(spacing: 8) {
            Text(skillName(index))
                .font(.system(size: 10, weight: focused ? .bold : .medium))
                .foregroundStyle(focused ? Theme.mint : Theme.ink)
                .frame(width: 46, alignment: .leading)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.tab)
                    Capsule()
                        .fill(focused ? Theme.mint : Theme.bar)
                        .frame(width: max(3, geometry.size.width * CGFloat(min(100, max(0, value))) / 100))
                }
            }
            .frame(height: 4)
            Text("\(value)")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .frame(width: 24, alignment: .trailing)
            Text(signedValue(delta))
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(deltaColor(Double(delta)))
                .frame(width: 32, alignment: .trailing)
        }
        .padding(.horizontal, 6)
        .frame(height: 27)
        .background(focused ? Theme.active : Color.clear, in: RoundedRectangle(cornerRadius: 7))
    }

    private var effectCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("训练效果")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text(effectDescription)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(2)
            HStack(spacing: 8) {
                multiplierTile(title: "重点技能成长", value: focusMultiplier, accented: !focusSkills.isEmpty)
                multiplierTile(title: "其他技能成长", value: otherMultiplier, accented: false)
            }
        }
        .padding(11)
        .deskCard()
    }

    private var effectDescription: String {
        guard !focusSkills.isEmpty else {
            return "全面发展不转移成长机会，八项技能按原有概率均衡成长。"
        }
        let agePercent = Int((TrainingRules.ageShare(age: player.age) * 100).rounded())
        let sharePercent = Int((share * 100).rounded())
        let coachPercent = coachDevelopment * 5
        let coachEffect = coachPercent >= 0 ? "加 \(coachPercent)%" : "减 \(abs(coachPercent))%"
        return "其余 \(otherSkills.count) 项的成长有 \(sharePercent)% 转到重点项（\(player.age) 岁 \(agePercent)% + 主教练培养 \(signedValue(coachDevelopment)) \(coachEffect)）。衰退时反过来，重点项掉得更慢。"
    }

    private func multiplierTile(title: String, value: Double, accented: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            Text("×\(String(format: "%.2f", value))")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(accented ? Theme.mint : Theme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(Theme.tab, in: RoundedRectangle(cornerRadius: 10))
    }

    private var actionBar: some View {
        HStack(spacing: 8) {
            Button {
                Task { await save(.balanced) }
            } label: {
                Text("改回全面发展")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
            }
            .buttonStyle(.plain)
            .disabled(game.busy)
            Button {
                Task { await save(draftPlan) }
            } label: {
                Text("保存")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(game.busy || (mode == .custom && customSkills.isEmpty))
            .opacity(game.busy || (mode == .custom && customSkills.isEmpty) ? 0.5 : 1)
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(Theme.background)
    }

    private var draftPlan: TrainingPlan {
        if mode == .custom {
            return .custom(customSkills.sorted())
        }
        return selectedRole.map(TrainingPlan.role) ?? .balanced
    }

    private func toggleCustomSkill(_ index: Int) {
        if customSkills.contains(index) {
            customSkills.removeAll { $0 == index }
        } else if customSkills.count < 3 {
            customSkills.append(index)
        }
    }

    private func save(_ plan: TrainingPlan) async {
        guard await game.setTrainingPlan(playerID: player.id, plan: plan) else { return }
        dismiss()
    }

    private func skillDelta(_ index: Int) -> Int {
        guard let opening = season.openingSkills[player.id] else { return 0 }
        return skillValue(player.skills, index: index) - skillValue(opening, index: index)
    }
}

private func skillName(_ index: Int) -> String {
    switch index {
    case 1: return "体能"
    case 2: return "盖帽"
    case 3: return "抢断"
    case 4: return "篮板"
    case 5: return "传球"
    case 6: return "内线"
    case 7: return "外线"
    case 8: return "中投"
    default: return "—"
    }
}

private func skillValue(_ skills: PlayerSkills, index: Int) -> Int {
    switch index {
    case 1: return skills.physique
    case 2: return skills.block
    case 3: return skills.steal
    case 4: return skills.rebounding
    case 5: return skills.passing
    case 6: return skills.interior
    case 7: return skills.perimeter
    case 8: return skills.midRange
    default: return 0
    }
}

private func signedValue(_ value: Int) -> String {
    if value > 0 { return "+\(value)" }
    if value < 0 { return "−\(-value)" }
    return "±0"
}

private func signedRatingChange(_ value: Double) -> String {
    let rounded = value.formatted(.number.precision(.fractionLength(1)))
    if value > 0 { return "+\(rounded)" }
    if value < 0 { return "−\(abs(value).formatted(.number.precision(.fractionLength(1))))" }
    return "±0.0"
}

private func deltaColor(_ value: Double) -> Color {
    if value > 0 { return Theme.win }
    if value < 0 { return Theme.loss }
    return Theme.muted
}
