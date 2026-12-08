import BMCore
import SwiftUI

// MARK: - 成长履历

private enum GrowthScope: String, CaseIterable, Identifiable {
    case team = "本队"
    case league = "全联盟"
    var id: String { rawValue }
}

private enum GrowthFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case up = "成长"
    case down = "下滑"
    var id: String { rawValue }
}

private struct GrowthRow: Identifiable {
    let player: Player
    let team: Team?
    let openingRating: Int
    let delta: Int
    let skillDeltas: [(String, Int)]
    var id: Int { player.id }
}

@MainActor
struct GrowthHistoryDesk: View {
    let season: Season
    let team: Team
    let isModal: Bool

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss

    @State private var scope: GrowthScope = .team
    @State private var filter: GrowthFilter = .all
    @State private var inspectPlayer: Player?

    init(season: Season, team: Team, isModal: Bool = false) {
        self.season = season
        self.team = team
        self.isModal = isModal
    }

    private var activeSeason: Season { game.season ?? season }
    private var activeTeam: Team { activeSeason.team(activeSeason.userTeamID) ?? team }

    private var baseRows: [GrowthRow] {
        let pool: [Player] = scope == .team
            ? activeSeason.roster(activeTeam.id)
            : activeSeason.players.filter { !$0.retired && $0.teamID > 0 }

        return pool.map { p in
            let openR = activeSeason.openingRatings[p.id] ?? p.rating
            let delta = p.rating - openR
            let openS = activeSeason.openingSkills[p.id] ?? p.skills
            let diffs = Self.topSkillDeltas(current: p.skills, opening: openS)
            return GrowthRow(
                player: p,
                team: activeSeason.team(p.teamID),
                openingRating: openR,
                delta: delta,
                skillDeltas: diffs
            )
        }
        .sorted {
            if $0.delta != $1.delta { return $0.delta > $1.delta }
            return $0.player.rating > $1.player.rating
        }
    }

    private static func topSkillDeltas(current: PlayerSkills, opening: PlayerSkills) -> [(String, Int)] {
        let pairs: [(String, Int)] = [
            ("内线", current.interior - opening.interior),
            ("中投", current.midRange - opening.midRange),
            ("外线", current.perimeter - opening.perimeter),
            ("传球", current.passing - opening.passing),
            ("篮板", current.rebounding - opening.rebounding),
            ("抢断", current.steal - opening.steal),
            ("盖帽", current.block - opening.block),
            ("体能", current.physique - opening.physique)
        ]
        let nonZero = pairs.filter { $0.1 != 0 }
        let sorted = nonZero.sorted { abs($0.1) > abs($1.1) }
        return Array(sorted.prefix(3))
    }

    private var filteredRows: [GrowthRow] {
        switch filter {
        case .all:
            let changed = baseRows.filter { $0.delta != 0 || !$0.skillDeltas.isEmpty }
            return changed.isEmpty ? Array(baseRows.prefix(20)) : Array(changed.prefix(60))
        case .up:
            return Array(baseRows.filter { $0.delta > 0 || $0.skillDeltas.contains(where: { $0.1 > 0 }) }.prefix(60))
        case .down:
            return Array(baseRows.filter { $0.delta < 0 || $0.skillDeltas.contains(where: { $0.1 < 0 }) }.prefix(60))
        }
    }

    var body: some View {
        let _ = themeStore.revision
        let upCount = baseRows.filter { $0.delta > 0 }.count
        let maxUp = baseRows.map(\.delta).max() ?? 0
        let downCount = baseRows.filter { $0.delta < 0 }.count

        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                if isModal { modalBar("成长履历") }

                HStack(spacing: 0) {
                    ForEach(GrowthScope.allCases) { item in
                        let on = scope == item
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) { scope = item }
                        } label: {
                            VStack(spacing: 7) {
                                Text(item.rawValue)
                                    .font(.system(size: 14, weight: on ? .bold : .medium))
                                    .foregroundStyle(on ? Theme.mint : Theme.muted)
                                Rectangle()
                                    .fill(on ? Theme.mint : .clear)
                                    .frame(width: 56, height: 2.5)
                                    .clipShape(Capsule())
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 8)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .overlay(alignment: .bottom) { Divider().overlay(Theme.line) }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        HStack(spacing: 0) {
                            kpi("\(upCount) 人", label: "本季成长", color: Theme.mint)
                            kpi(maxUp > 0 ? "+\(maxUp)" : "0", label: "最大涨幅", color: Theme.mint)
                            kpi("\(downCount) 人", label: "老化下滑", color: downCount > 0 ? Theme.loss : Theme.ink)
                        }
                        .padding(.vertical, 12)
                        .deskCard()

                        HStack(spacing: 8) {
                            ForEach(GrowthFilter.allCases) { f in
                                let on = filter == f
                                Button {
                                    withAnimation(.easeInOut(duration: 0.16)) { filter = f }
                                } label: {
                                    Text(f.rawValue)
                                        .font(.system(size: 13, weight: on ? .bold : .medium))
                                        .foregroundStyle(on ? Theme.mint : Theme.muted)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(on ? Theme.active : Theme.panel, in: RoundedRectangle(cornerRadius: 10))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .stroke(on ? Theme.mint.opacity(0.32) : Theme.line, lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("本季能力变化")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Theme.ink)
                                Spacer()
                                Text("开季 → 当前")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Theme.muted)
                            }
                            .padding(.bottom, 4)

                            if filteredRows.isEmpty {
                                Text("暂无符合条件的能力变化，推进训练与比赛后将自动记录。")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(Theme.muted)
                                    .padding(.vertical, 16)
                            } else {
                                ForEach(Array(filteredRows.enumerated()), id: \.element.id) { idx, row in
                                    Button {
                                        inspectPlayer = row.player
                                    } label: {
                                        growthRowView(row)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button("查看球员详情") { inspectPlayer = row.player }
                                    }

                                    if idx < filteredRows.count - 1 {
                                        Divider().overlay(Theme.line)
                                    }
                                }
                            }
                        }
                        .padding(14)
                        .deskCard()
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
            }
        }
        .navigationTitle(isModal ? "" : "成长履历")
        .fullScreenCover(item: $inspectPlayer) { target in
            PlayerDetailSheet(playerID: target.id, season: activeSeason, team: activeTeam)
                .environmentObject(assets)
                .environmentObject(avatars)
                .environmentObject(themeStore)
                .environmentObject(game)
        }
    }

    private func growthRowView(_ row: GrowthRow) -> some View {
        HStack(spacing: 10) {
            PlayerCard(playerID: row.player.id, name: row.player.name, width: 36)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    if let t = row.team {
                        TeamMark(team: t, warm: false, size: 16, bare: true)
                    }
                    Text(row.player.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text("\(row.player.position.code) · \(row.player.age)岁")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.muted)
                }
                if !row.skillDeltas.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(row.skillDeltas, id: \.0) { label, d in
                            let pos = d > 0
                            Text("\(label) \(pos ? "+\(d)" : "\(d)")")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(pos ? Theme.mint : Theme.loss)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(pos ? Theme.active : Theme.lossBackground, in: RoundedRectangle(cornerRadius: 5))
                        }
                    }
                } else {
                    Text("开季至今保持稳定")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text(row.delta > 0 ? "+\(row.delta)" : (row.delta < 0 ? "\(row.delta)" : "±0"))
                    .font(.system(size: 15, weight: .heavy).monospacedDigit())
                    .foregroundStyle(row.delta > 0 ? Theme.mint : (row.delta < 0 ? Theme.loss : Theme.muted))
                Text("\(row.openingRating) → \(row.player.rating)")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
    }

    private func kpi(_ value: String, label: String, color: Color) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 17, weight: .heavy).monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private func modalBar(_ title: String) -> some View {
        ZStack {
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Theme.ink)
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 34, height: 34)
                        .background(Theme.chip, in: Circle())
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
}

// MARK: - 名人堂 · 历史

private enum HistoryTab: String, CaseIterable, Identifiable {
    case champions = "历届总冠军"
    case hallOfFame = "名人堂"
    var id: String { rawValue }
}

@MainActor
struct HallOfFameHistoryDesk: View {
    let season: Season
    let archives: [SeasonArchive]
    let team: Team
    let isModal: Bool

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss

    @State private var tab: HistoryTab
    @State private var inspectPlayer: Player?

    init(
        season: Season,
        archives: [SeasonArchive],
        team: Team,
        initialTab: Int = 1,
        isModal: Bool = false
    ) {
        self.season = season
        self.archives = archives
        self.team = team
        self.isModal = isModal
        _tab = State(initialValue: initialTab == 0 ? .champions : .hallOfFame)
    }

    private var activeSeason: Season { game.season ?? season }
    private var activeTeam: Team { activeSeason.team(activeSeason.userTeamID) ?? team }
    private var activeArchives: [SeasonArchive] { game.archives.isEmpty ? archives : game.archives }

    private var inductedPlayers: [Player] {
        activeSeason.players
            .filter { $0.hallOfFameYear != nil }
            .sorted { ($0.hallOfFameScore ?? 0) > ($1.hallOfFameScore ?? 0) }
    }

    private var activeWatchlist: [(player: Player, score: Int)] {
        activeSeason.players
            .filter { !$0.retired && $0.hallOfFameYear == nil }
            .map { ($0, SeasonTransitionRules.hallOfFameScore($0.honors)) }
            .sorted {
                if $0.1 != $1.1 { return $0.1 > $1.1 }
                return $0.0.rating > $1.0.rating
            }
            .prefix(15)
            .map { $0 }
    }

    var body: some View {
        let _ = themeStore.revision
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                if isModal {
                    ZStack {
                        Text("名人堂 · 历史")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        HStack {
                            Button { dismiss() } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(Theme.ink)
                                    .frame(width: 34, height: 34)
                                    .background(Theme.chip, in: Circle())
                            }
                            .buttonStyle(.plain)
                            Spacer()
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
                }

                HStack(spacing: 0) {
                    ForEach(HistoryTab.allCases) { item in
                        let on = tab == item
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) { tab = item }
                        } label: {
                            VStack(spacing: 7) {
                                Text(item.rawValue)
                                    .font(.system(size: 14, weight: on ? .bold : .medium))
                                    .foregroundStyle(on ? Theme.mint : Theme.muted)
                                Rectangle()
                                    .fill(on ? Theme.mint : .clear)
                                    .frame(width: 72, height: 2.5)
                                    .clipShape(Capsule())
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 8)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .overlay(alignment: .bottom) { Divider().overlay(Theme.line) }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        if tab == .champions {
                            championsView
                        } else {
                            hallOfFameView
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
            }
        }
        .navigationTitle(isModal ? "" : "名人堂 · 历史")
        .fullScreenCover(item: $inspectPlayer) { target in
            PlayerDetailSheet(playerID: target.id, season: activeSeason, team: activeTeam)
                .environmentObject(assets)
                .environmentObject(avatars)
                .environmentObject(themeStore)
                .environmentObject(game)
        }
    }

    @ViewBuilder
    private var championsView: some View {
        if activeArchives.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("历届总冠军")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Text("0 个已完结赛季")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.muted)
                }
                Text("当前处于首个赛季，总决赛决出总冠军并进入新赛季后，历届冠军与 MVP 荣誉将永久归档于此。")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)
            }
            .padding(14)
            .deskCard()
        } else {
            ForEach(Array(activeArchives.reversed().enumerated()), id: \.offset) { _, arch in
                championArchiveCard(arch)
            }
        }
    }

    private func championArchiveCard(_ arch: SeasonArchive) -> some View {
        let champTeam: Team? = arch.champion.flatMap { activeSeason.team($0) }
        let label = "\(arch.startYear)-\(String(format: "%02d", (arch.startYear + 1) % 100))"
        let champRecord: TeamRecord? = arch.champion.flatMap { cid in
            arch.records.first(where: { $0.teamID == cid })
        }
        let mvpPlayer: Player? = arch.awards?.mvp.flatMap { mvp in
            activeSeason.players.first(where: { $0.id == mvp.playerID })
        }
        let fmvpPlayer: Player? = arch.awards?.fmvp.flatMap { fmvp in
            activeSeason.players.first(where: { $0.id == fmvp.playerID })
        }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if let t = champTeam {
                    TeamMark(team: t, warm: false, size: 36, bare: true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(label) 赛季总冠军")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Theme.gold)
                    Text(champTeam.map { "\($0.city) \($0.name)" } ?? "待定")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                }
                Spacer()
                if let rec = champRecord {
                    Text("\(rec.wins)胜\(rec.losses)负")
                        .font(.system(size: 12.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                }
            }
            if mvpPlayer != nil || fmvpPlayer != nil {
                Divider().overlay(Theme.line)
                HStack(spacing: 12) {
                    if let mvp = mvpPlayer { awardChip("MVP", name: mvp.name) }
                    if let fmvp = fmvpPlayer { awardChip("FMVP", name: fmvp.name) }
                }
            }
        }
        .padding(14)
        .deskCard()
    }

    private func awardChip(_ label: String, name: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10.5, weight: .black))
                .foregroundStyle(Theme.gold)
            Text(name)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Theme.warm, in: RoundedRectangle(cornerRadius: 7))
    }

    @ViewBuilder
    private var hallOfFameView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("已入选名人堂")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("荣誉分 ≥ 120 入选")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.muted)
            }

            if inductedPlayers.isEmpty {
                Text("尚无退役入选球员，赛季结束后达标退役球星将载入名人堂。")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 4)
            } else {
                ForEach(Array(inductedPlayers.enumerated()), id: \.element.id) { idx, p in
                    Button { inspectPlayer = p } label: {
                        hofPlayerRow(p, score: p.hallOfFameScore ?? SeasonTransitionRules.hallOfFameScore(p.honors), inducted: true)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { Button("查看球员详情") { inspectPlayer = p } }
                    if idx < inductedPlayers.count - 1 { Divider().overlay(Theme.line) }
                }
            }
        }
        .padding(14)
        .deskCard()

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("现役名人堂追踪")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("按当前荣誉分排序")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.muted)
            }

            ForEach(Array(activeWatchlist.enumerated()), id: \.element.player.id) { idx, item in
                Button { inspectPlayer = item.player } label: {
                    hofPlayerRow(item.player, score: item.score, inducted: false)
                }
                .buttonStyle(.plain)
                .contextMenu { Button("查看球员详情") { inspectPlayer = item.player } }

                if idx < activeWatchlist.count - 1 { Divider().overlay(Theme.line) }
            }
        }
        .padding(14)
        .deskCard()
    }

    private func hofPlayerRow(_ p: Player, score: Int, inducted: Bool) -> some View {
        let ratio = min(1.0, Double(score) / 120.0)
        var badges: [String] = []
        if p.honors.rings > 0 { badges.append("\(p.honors.rings) 冠") }
        if p.honors.mvps > 0 { badges.append("\(p.honors.mvps) MVP") }
        if p.honors.fmvps > 0 { badges.append("\(p.honors.fmvps) FMVP") }
        if p.honors.allStars > 0 { badges.append("\(p.honors.allStars) 全明星") }
        let honorText = badges.isEmpty ? "综评 \(p.rating) · 生涯积累中" : badges.joined(separator: " · ")

        return HStack(spacing: 10) {
            PlayerCard(playerID: p.id, name: p.name, width: 36)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    if let t = activeSeason.team(p.teamID) {
                        TeamMark(team: t, warm: false, size: 16, bare: true)
                    }
                    Text(p.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    if inducted, let yr = p.hallOfFameYear {
                        Text("\(yr) 届")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.gold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Theme.warm, in: RoundedRectangle(cornerRadius: 4))
                    }
                }
                Text(honorText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.chip)
                        Capsule()
                            .fill(score >= 120 ? Theme.mint : Theme.gold)
                            .frame(width: max(6, geo.size.width * ratio))
                    }
                }
                .frame(height: 5.5)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 1) {
                Text("\(score)")
                    .font(.system(size: 16, weight: .heavy).monospacedDigit())
                    .foregroundStyle(score >= 120 ? Theme.mint : Theme.gold)
                Text("/ 120")
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

// MARK: - 游戏设置

@MainActor
struct SettingsDesk: View {
    let season: Season
    let team: Team
    let isModal: Bool

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss

    init(season: Season, team: Team, isModal: Bool = false) {
        self.season = season
        self.team = team
        self.isModal = isModal
    }

    private var activeSeason: Season { game.season ?? season }
    private var activeTeam: Team { activeSeason.team(activeSeason.userTeamID) ?? team }

    var body: some View {
        let _ = themeStore.revision
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                if isModal {
                    ZStack {
                        Text("游戏设置")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        HStack {
                            Button { dismiss() } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(Theme.ink)
                                    .frame(width: 34, height: 34)
                                    .background(Theme.chip, in: Circle())
                            }
                            .buttonStyle(.plain)
                            Spacer()
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
                }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("比赛与模拟规则")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Theme.ink)
                                Spacer()
                                Text("即时保存")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Theme.muted)
                            }

                            Toggle(isOn: Binding(
                                get: { activeSeason.injuriesEnabled },
                                set: { game.setInjuriesEnabled($0) }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("伤病系统")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(Theme.ink)
                                    Text("关闭后球员不再受伤并自动清空现伤")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(Theme.muted)
                                }
                            }
                            .tint(Theme.mint)

                            Divider().overlay(Theme.line)

                            Toggle(isOn: Binding(
                                get: { activeSeason.staminaEnabled },
                                set: { game.setStaminaEnabled($0) }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("体能消耗")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(Theme.ink)
                                    Text("关闭后每场保持满体能出战")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(Theme.muted)
                                }
                            }
                            .tint(Theme.mint)
                        }
                        .padding(14)
                        .deskCard()

                        VStack(alignment: .leading, spacing: 0) {
                            Text("快捷入口")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Theme.ink)
                                .padding(.bottom, 8)

                            NavigationLink {
                                AppearanceDesk(team: activeTeam, teams: activeSeason.teams)
                                    .navigationBarTitleDisplayMode(.inline)
                                    .toolbar(.visible, for: .navigationBar)
                            } label: {
                                settingLinkRow("外观与球队主题色")
                            }
                            .buttonStyle(.plain)

                            Divider().overlay(Theme.line)

                            NavigationLink {
                                AssetPackView()
                                    .navigationBarTitleDisplayMode(.inline)
                                    .toolbar(.visible, for: .navigationBar)
                            } label: {
                                settingLinkRow("素材包与头像管理")
                            }
                            .buttonStyle(.plain)

                            Divider().overlay(Theme.line)

                            NavigationLink {
                                SaveManagerDesk(season: activeSeason, team: activeTeam)
                                    .navigationBarTitleDisplayMode(.inline)
                                    .toolbar(.visible, for: .navigationBar)
                            } label: {
                                settingLinkRow("存档管理与导入导出")
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                        .deskCard()

                        VStack(spacing: 4) {
                            Text("BM2027 篮球经理 · iOS 版")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(Theme.ink)
                            Text("离线单机版 · v1.0")
                                .font(.system(size: 11.5))
                                .foregroundStyle(Theme.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .deskCard()
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
                    .padding(.bottom, 28)
                }
            }
        }
        .navigationTitle(isModal ? "" : "游戏设置")
    }

    private func settingLinkRow(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.muted.opacity(0.6))
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}
