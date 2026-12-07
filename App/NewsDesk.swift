import BMCore
import SwiftUI

@MainActor
struct NewsItemRow: View {
    let item: NewsItem
    let season: Season
    let team: Team
    var onSelect: (() -> Void)?

    @ViewBuilder
    var body: some View {
        switch item.kind {
        case .game(let result):
            if let onSelect {
                Button(action: onSelect) {
                    gameRow(result)
                }
                .buttonStyle(.plain)
            } else {
                gameRow(result)
            }
        case .injury(let injury):
            if let player = season.players.first(where: { $0.id == injury.playerID }) {
                PlayerDetailButton(playerID: player.id, season: season, team: team) {
                    injuryRow(injury)
                }
            } else {
                injuryRow(injury)
            }
        case .story(let text):
            if text.contains("选秀"), let onSelect {
                Button(action: onSelect) {
                    storyRow(text)
                }
                .buttonStyle(.plain)
            } else {
                storyRow(text)
            }
        }
    }

    private func gameRow(_ result: GameResult) -> some View {
        let userBox = result.home.teamID == team.id ? result.home : result.away
        let opponentBox = result.home.teamID == team.id ? result.away : result.home
        let opponent = season.team(opponentBox.teamID)
        let opponentName = opponent?.name ?? ""
        let player = result.playerOfGame
        let title = "\(team.name) \(userBox.points) : \(opponentBox.points) \(opponentName)，\(player?.name ?? "本场最佳") \(player?.points ?? 0) 分 \(player?.rebounds ?? 0) 板"

        return HStack(spacing: 9) {
            if let opponent {
                TeamMark(team: opponent, size: 30, bare: true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(seasonDateLabel(item.date, includeWeekday: false) + " · "
                    + (season.postseasonRoundLabel(for: result.fixture) ?? "比赛"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 4)
            Text(result.winnerID == team.id ? "胜" : "负")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(result.winnerID == team.id ? Theme.win : Theme.loss)
        }
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func injuryRow(_ injury: InjuryRecord) -> some View {
        let player = season.players.first { $0.id == injury.playerID }
        return HStack(spacing: 9) {
            if let player {
                PlayerThumb(playerID: player.id, name: player.name)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("\(player?.name ?? "球员") 受伤，预计伤停 \(injury.days) 天")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                Text(seasonDateLabel(item.date, includeWeekday: false) + " · 伤病")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func storyRow(_ text: String) -> some View {
        let category: String
        if item.id.hasPrefix("free-agency") {
            category = "自由市场"
        } else if item.id.hasPrefix("trade") {
            category = "交易"
        } else if text.contains("选秀") {
            category = "选秀"
        } else {
            category = "季后赛"
        }
        return HStack(spacing: 9) {
            Image(systemName: text.contains("总冠军") ? "trophy.fill" : "basketball.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.gold)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(text)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                Text(
                    seasonDateLabel(item.date, includeWeekday: false) + " · "
                        + category
                )
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .contentShape(Rectangle())
    }
}

@MainActor
struct AllNewsSheet: View {
    let season: Season
    let team: Team
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss
    @State private var shownResult: GameResult?

    var body: some View {
        NavigationStack {
            ScrollView {
                let news = season.userNews()
                VStack(spacing: 0) {
                    if news.isEmpty {
                        Text("还没有新闻，模拟比赛后这里会显示赛果和伤病。")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
                            .padding(.horizontal, 13)
                            .deskCard()
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(news.enumerated()), id: \.element.id) { index, item in
                                NewsItemRow(item: item, season: season, team: team) {
                                    if case .game(let result) = item.kind {
                                        shownResult = result
                                    } else if case .story(let text) = item.kind, text.contains("选秀") {
                                        dismiss()
                                        Task { await game.openDraft() }
                                    }
                                }
                                if index < news.count - 1 {
                                    Divider().overlay(Theme.line)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .deskCard()
                    }
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("新闻")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheet(item: $shownResult) { result in
            ResultSheet(result: result, season: season, team: team)
        }
    }
}
