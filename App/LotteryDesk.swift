import BMCore
import SwiftUI

@MainActor
struct LotteryDesk: View {
    let initialSeason: Season
    let team: Team
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss
    @State private var revealedTeams: Set<Int> = []
    @State private var revealTask: Task<Void, Never>?

    private var season: Season { game.season ?? initialSeason }
    private var result: LotteryResult? { season.lotteryResult }
    private var preview: [LotterySeed] { season.lotteryPreview ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("NBA / 选秀")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(Theme.mint)
                    Text(result == nil ? "乐透概率" : "乐透结果")
                        .font(.system(size: 27, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                    Text(verbatim: "\(season.leagueCalendar.startYear + 1) 选秀 · \(fixtureDate(season.leagueCalendar.date(of: season.leagueCalendar.lotteryDay)))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button { dismiss() } label: {
                    Text("完成")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .deskTapTarget()
                }
            }
            .deskColumn()
            .padding(.top, 14)
            ScrollView {
                VStack(spacing: 14) {
                    if let result {
                        results(result)
                    } else {
                        previewList
                    }
                }
                .deskColumn()
                .padding(.vertical, 16)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(ThemeStore.shared.appearance.colorScheme)
        .onAppear {
            if let result { revealedTeams = Set(result.firstFour) }
        }
        .onDisappear { revealTask?.cancel() }
    }

    private var previewList: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("乐透球队")
                Spacer()
                Text("战绩").frame(width: 42, alignment: .trailing)
                Text("状元").frame(width: 48, alignment: .trailing)
                Text("前四").frame(width: 50, alignment: .trailing)
            }
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 11)
            ForEach(preview) { seed in
                if let originalTeam = season.team(seed.teamID) {
                    let pick = TradePick(
                        draftYear: season.leagueCalendar.startYear + 1,
                        round: 1,
                        originalTeamID: seed.teamID
                    )
                    let owner = season.team(season.owner(of: pick)) ?? originalTeam
                    HStack(spacing: 6) {
                        Text(String(format: "%02d", seed.seed))
                            .font(.system(size: 11, weight: .heavy, design: .monospaced))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 20, alignment: .leading)
                        TeamMark(team: owner, size: 22, bare: true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(owner.name)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Theme.ink)
                            if owner.id != originalTeam.id {
                                Text("原属 \(originalTeam.code)")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        Spacer(minLength: 2)
                        Text(recordText(seed.teamID))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 42, alignment: .trailing)
                        Text(percent(seed.firstPickOdds))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 48, alignment: .trailing)
                        Text(percent(seed.topFourOdds))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.mint)
                            .frame(width: 50, alignment: .trailing)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(owner.id == team.id ? Theme.active : Theme.panel,
                                in: RoundedRectangle(cornerRadius: 13))
                }
            }
            Button {
                startDraw()
            } label: {
                HStack {
                    Text("开始抽签")
                    Image(systemName: "sparkles")
                }
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Theme.mint, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(game.busy || preview.count != 14)
        }
        .padding(14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18))
    }

    private func results(_ result: LotteryResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let first = result.firstFour.first,
               revealedTeams.contains(first),
               let originalFirstTeam = season.team(first) {
                let firstPick = TradePick(
                    draftYear: season.leagueCalendar.startYear + 1,
                    round: 1,
                    originalTeamID: first
                )
                let firstTeam = season.team(season.owner(of: firstPick)) ?? originalFirstTeam
                let originalLabel = firstTeam.id == originalFirstTeam.id
                    ? "" : "（原属 \(originalFirstTeam.name)）"
                VStack(alignment: .leading, spacing: 9) {
                    Text("状元签")
                        .font(.system(size: 10, weight: .heavy))
                        .tracking(1.4)
                        .foregroundStyle(Theme.gold)
                    HStack(spacing: 12) {
                        TeamMark(team: firstTeam, size: 48)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(firstTeam.name + originalLabel)
                                .font(.system(size: 20, weight: .heavy))
                                .foregroundStyle(Theme.ink)
                            Text(verbatim: "获得 \(season.leagueCalendar.startYear + 1) 选秀状元签")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .background(Theme.active, in: RoundedRectangle(cornerRadius: 16))
                }
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("前四顺位")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                ForEach(Array(result.firstFour.enumerated()), id: \.offset) { index, teamID in
                    if revealedTeams.contains(teamID), season.team(teamID) != nil {
                        resultRow(originalTeamID: teamID, pick: index + 1, result: result)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .padding(14)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))

            if result.firstFour.allSatisfy(revealedTeams.contains) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("第 5–14 顺位")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                    ForEach(Array(result.lotteryPicks.dropFirst(4).enumerated()), id: \.offset) { offset, teamID in
                        if season.team(teamID) != nil {
                            resultRow(originalTeamID: teamID, pick: offset + 5, result: result)
                        }
                    }
                }
                .padding(14)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
            } else {
                Button("轻点跳过揭晓动画") {
                    revealTask?.cancel()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) {
                        revealedTeams = Set(result.firstFour)
                    }
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.mint)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func resultRow(originalTeamID: Int, pick: Int, result: LotteryResult) -> some View {
        let originalTeam = season.team(originalTeamID)
        let pickAsset = TradePick(
            draftYear: season.leagueCalendar.startYear + 1,
            round: 1,
            originalTeamID: originalTeamID
        )
        let owner = season.team(season.owner(of: pickAsset)) ?? originalTeam
        let originalSlot = result.seeds.first(where: { $0.teamID == originalTeamID })?.seed
        let movement = originalSlot.map { $0 - pick } ?? 0
        return HStack(spacing: 9) {
            Text(String(format: "%02d", pick))
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(Theme.muted)
                .frame(width: 22, alignment: .leading)
            if let owner {
                TeamMark(team: owner, size: 25, bare: true)
            }
            Text((owner?.name ?? "球队") + ((owner?.id ?? originalTeamID) == originalTeamID
                ? "" : "（原属 \(originalTeam?.name ?? "球队")）"))
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.ink)
            Spacer()
            if originalSlot != nil && movement != 0 {
                Text("\(movement > 0 ? "↑" : "↓")\(abs(movement))")
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundStyle(movement > 0 ? Theme.win : Theme.loss)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(owner?.id == team.id ? Theme.active : Theme.tab,
                    in: RoundedRectangle(cornerRadius: 12))
    }

    private func startDraw() {
        revealTask?.cancel()
        revealTask = Task { @MainActor in
            await game.drawLottery()
            guard let result = game.season?.lotteryResult else { return }
            revealedTeams = []
            for teamID in result.firstFour.reversed() {
                guard !Task.isCancelled else { return }
                _ = withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
                    revealedTeams.insert(teamID)
                }
                try? await Task.sleep(for: .milliseconds(520))
            }
        }
    }

    private func recordText(_ teamID: Int) -> String {
        guard let record = season.records[teamID] else { return "0–0" }
        return "\(record.wins)–\(record.losses)"
    }

    private func percent(_ value: Double) -> String {
        String(format: "%.1f%%", value)
    }
}
