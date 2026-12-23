import BMCore
import SwiftUI

@MainActor
struct SummerLeagueDesk: View {
    let initialSeason: Season
    let team: Team
    let reviewOnly: Bool
    @EnvironmentObject private var game: GameController
    @State private var selectedID: Int?
    @State private var selection: SummerGoal = .shooting
    @State private var showPlayers = false
    @State private var result: GameResult?
    @State private var error: String?
    @State private var showRecap = false

    private var season: Season { game.season ?? initialSeason }
    private var report: SummerLeagueReport {
        if reviewOnly, let previous = season.summerLeague { return previous }
        return season.upcomingSummer
    }

    var body: some View {
        let players = season.summerCandidates
        let current = players.first { $0.id == selectedID } ?? players.first
        let fixture = reviewOnly ? nil : season.nextSummerFixture
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                DeskBackButton().disabled(game.busy)
                VStack(alignment: .leading, spacing: 2) {
                    Text("SUMMER LEAGUE  /  \(String(report.year))")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.gold)
                    Text(reviewOnly ? "夏联战报" : "夏季联赛")
                        .font(.system(size: 19, weight: .heavy))
                }
                Spacer(minLength: 0)
                Text("\(report.wins) 胜 \(report.games.count - report.wins) 负")
                    .font(.system(size: 12, weight: .bold)).monospacedDigit()
                    .foregroundStyle(Theme.mint)
            }
            .padding(.top, 10)
            .padding(.horizontal, 16)
            if !report.games.isEmpty && fixture != nil {
                Picker("夏联", selection: $showRecap) {
                    Text("备战").tag(false)
                    Text("战报 \(report.games.count)").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
            }
            if !showRecap, let fixture, let current {
                preparation(fixture, player: current)
            } else {
                recap
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .swipeBackToDismiss(enabled: !game.busy)
        .sheet(isPresented: $showPlayers) { playerPicker(players, current: current) }
        .sheet(item: $result) { ResultSheet(result: $0, season: season, team: team) }
        .alert("无法完成夏联比赛", isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } }
        )) { Button("好") { error = nil } } message: { Text(error ?? "") }
    }

    private func preparation(_ fixture: Fixture, player: Player) -> some View {
        let goal = report.canTrain(player, goal: selection) ? selection
            : SummerGoal.allCases.first { report.canTrain(player, goal: $0) }
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                matchup(fixture)
                section("重点培养", detail: "当届新秀或 24 岁及以下")
                Button { showPlayers = true } label: {
                    playerRow(player, icon: "chevron.up.chevron.down")
                        .padding(12).deskCard()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("summer-player")
                section("本场任务", detail: "达标后对应技能 +1")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(SummerGoal.allCases, id: \.self) { option in
                        goalTile(option, player: player, selected: option == goal)
                    }
                }
                Text(goal?.strategy ?? "没有可用任务，请更换球员。")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.mint)
                Text("优先安排年轻人出场，重点球员首发。每名球员每项技能每届最多提升一次。夏联不计入正式战绩，不消耗体能，也不会受伤。")
                    .font(.system(size: 12)).lineSpacing(3).foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            DeskButton(game.busy ? "比赛中…" : "开打第 \(report.games.count + 1) 场",
                       icon: "play.fill", primary: true) {
                guard let goal else { return }
                Task {
                    do {
                        try await game.playSummerGame(fixture: fixture, playerID: player.id, goal: goal)
                        showRecap = true
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
            }
            .accessibilityIdentifier("summer-play")
            .disabled(goal == nil || game.busy)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Theme.background)
        }
        .disabled(game.busy)
    }

    private func matchup(_ fixture: Fixture) -> some View {
        VStack(spacing: 10) {
            HStack {
                Text("第 \(report.games.count + 1) / \(SummerLeagueReport.gameCount) 场")
                Spacer()
                Text(fixtureDate(fixture.date))
            }
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Theme.muted)
            HStack {
                if let home = season.team(fixture.homeID), let away = season.team(fixture.awayID) {
                    TeamTile(team: home, warm: home.id != team.id).frame(maxWidth: .infinity)
                    Text("VS").font(.system(size: 24, weight: .black, design: .rounded)).italic()
                        .foregroundStyle(Theme.gold)
                    TeamTile(team: away, warm: away.id != team.id).frame(maxWidth: .infinity)
                }
            }
        }
        .padding(14).deskCard()
    }

    private func goalTile(_ goal: SummerGoal, player: Player, selected: Bool) -> some View {
        let enabled = report.canTrain(player, goal: goal)
        let value = goal.value(for: player)
        return Button { selection = goal } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(goal.title).font(.system(size: 14, weight: .bold))
                    Spacer(minLength: 0)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                }
                .foregroundStyle(selected ? Theme.mint : Theme.ink)
                Text(enabled ? "\(goal.metric) ≥ \(goal.target) · \(goal.skill) \(value)" : (value >= 99 ? "已满级" : "本届已达标"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .padding(12)
            .background(selected ? Theme.active : Theme.panel, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? Theme.mint : Theme.line) }
        }
        .buttonStyle(.plain).disabled(!enabled).opacity(enabled ? 1 : 0.62)
        .accessibilityIdentifier("summer-\(goal.rawValue)")
    }

    private func playerPicker(_ players: [Player], current: Player?) -> some View {
        NavigationStack {
            List(players) { player in
                Button {
                    selectedID = player.id
                    showPlayers = false
                } label: {
                    playerRow(player, icon: current?.id == player.id ? "checkmark.circle.fill" : "circle")
                }
                .listRowBackground(Theme.panel)
            }
            .scrollContentBackground(.hidden).background(Theme.background)
            .navigationTitle("选择重点球员").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showPlayers = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func playerRow(_ player: Player, icon: String) -> some View {
        HStack(spacing: 10) {
            PlayerThumb(playerID: player.id, name: player.name, imageID: player.imageID, width: 40, height: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(player.name).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.ink)
                Text("\(player.position.code) · \(player.age) 岁 · 潜力 \(PotentialGrade.label(for: player.potential))")
                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Text("\(player.rating)").font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(Theme.ink)
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.mint)
        }
        .contentShape(Rectangle())
    }

    private func section(_ title: String, detail: String) -> some View {
        HStack {
            Text(title).font(.system(size: 14, weight: .heavy))
            Spacer()
            Text(detail).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted)
        }
    }

    private var recap: some View {
        ScrollView {
            VStack(spacing: 12) {
                if !reviewOnly && report.games.count < SummerLeagueReport.gameCount && season.nextSummerFixture == nil {
                    Text(season.summerCandidates.isEmpty ? "没有符合条件的健康球员，可直接进入新赛季。" : "可出场阵容不足，无法继续夏联。")
                        .font(.subheadline).foregroundStyle(Theme.muted)
                }
                if !report.games.isEmpty {
                    section("培养成果", detail: "技能累计提升 \(report.gains) 点")
                    ForEach(report.games.reversed()) { game in
                        gameCard(game)
                    }
                }
                if !reviewOnly, season.nextSummerFixture != nil {
                    DeskButton("备战下一场", icon: "arrow.right", primary: true) { showRecap = false }
                } else if !reviewOnly {
                    Text("返回首页后可开启新赛季。换季后可在「球队 → 训练」回看本届战报。")
                        .font(.footnote).foregroundStyle(Theme.muted)
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 20)
        }
    }

    private func gameCard(_ entry: SummerGame) -> some View {
        let match = entry.result
        let win = match.winnerID == team.id
        return Button { result = match } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(fixtureDate(match.fixture.date))
                    Text(win ? "胜" : "负").foregroundStyle(win ? Theme.win : Theme.loss)
                    Spacer()
                    Text("数据与回放")
                    Image(systemName: "chevron.right")
                }
                .font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.muted)
                HStack {
                    Text(season.team(match.home.teamID)?.name ?? "").frame(maxWidth: .infinity)
                    Text("\(match.home.points) : \(match.away.points)")
                        .font(.system(size: 24, weight: .heavy, design: .rounded)).monospacedDigit()
                    Text(season.team(match.away.teamID)?.name ?? "").frame(maxWidth: .infinity)
                }
                .font(.system(size: 14, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                Divider()
                if let line = entry.line {
                    HStack {
                        Text(line.name).lineLimit(1)
                        Spacer()
                        Text("\(line.points) 分 · \(line.rebounds) 篮板 · \(line.assists) 助攻")
                    }
                    .font(.system(size: 13, weight: .semibold)).minimumScaleFactor(0.8)
                    HStack {
                        Text("\(entry.goal.metric) \(entry.goal.progress(line)) / \(entry.goal.target)")
                        Spacer()
                        Text(entry.after > entry.before ? "\(entry.goal.skill) \(entry.before) → \(entry.after)" : "未达标")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(entry.after > entry.before ? Theme.mint : Theme.muted)
                }
            }
            .padding(16).deskCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("summer-result-\(entry.id)")
    }
}

private extension SummerGoal {
    var title: String {
        switch self {
        case .shooting: "定点射手"
        case .finishing: "冲击篮筐"
        case .creating: "持球组织"
        case .rebounding: "篮板保护"
        }
    }

    var strategy: String {
        switch self {
        case .shooting: "主攻手拉开空间，全队增加三分出手。"
        case .finishing: "主攻手接管进攻，全队增加内线出手。"
        case .creating: "交给重点球员组织，增加助攻机会。"
        case .rebounding: "收缩防线保护篮筐，争抢防守篮板。"
        }
    }
}
