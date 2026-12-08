import BMCore
import SwiftUI

private struct MoreItem: Identifiable {
    let title: String
    let icon: String
    let milestone: String

    var id: String { title }
}

@MainActor
struct MoreDesk: View {
    @EnvironmentObject private var themeStore: ThemeStore

    let team: Team
    let teams: [Team]
    let season: Season
    let archives: [SeasonArchive]
    @ObservedObject var game: GameController

    private let seasonItems = [
        MoreItem(title: "伤病中心", icon: "cross.case.fill", milestone: "M2"),
        MoreItem(title: "赛季总结", icon: "star.fill", milestone: "M3"),
        MoreItem(title: "退役与成长", icon: "arrow.up.forward.circle.fill", milestone: "M3.6"),
        MoreItem(title: "成长履历", icon: "arrow.up.right", milestone: "M4"),
        MoreItem(title: "我的关注", icon: "star.fill", milestone: "M5"),
        MoreItem(title: "选秀前瞻", icon: "sparkles", milestone: "M5"),
        MoreItem(title: "球员对比", icon: "arrow.left.arrow.right", milestone: "M6")
    ]
    private let offseasonItems = [
        MoreItem(title: "续约", icon: "pencil", milestone: "M3"),
        MoreItem(title: "选秀大会", icon: "diamond.fill", milestone: "M3"),
        MoreItem(title: "自由市场", icon: "dollarsign", milestone: "M3")
    ]
    private let archiveItems = [
        MoreItem(title: "名人堂 · 历史", icon: "crown.fill", milestone: "M6"),
        MoreItem(title: "联盟编辑", icon: "slider.horizontal.3", milestone: "M6"),
        MoreItem(title: "存档管理与导入导出", icon: "externaldrive.fill", milestone: "M6"),
        MoreItem(title: "素材包导入", icon: "square.stack.3d.up.fill", milestone: "M2"),
        MoreItem(title: "外观", icon: "paintpalette.fill", milestone: "M2"),
        MoreItem(title: "设置：伤病 / 体能开关、存档", icon: "flag.fill", milestone: "M2")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("更多")
                .font(.system(size: 34, weight: .bold))
                .tracking(-1.2)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 2)
                .padding(.bottom, 10)
            group("赛季", items: seasonItems)
            group("休赛期（到时间才开放）", items: offseasonItems)
            group("联盟与存档", items: archiveItems)
        }
        .accessibilityIdentifier("more-\(themeStore.revision)")
        .navigationDestination(isPresented: $game.openWatchlist) {
            WatchlistDesk(season: season, team: team, game: game)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.visible, for: .navigationBar)
        }
        .navigationDestination(isPresented: $game.openDraftPreview) {
            DraftPreviewDesk(season: season, team: team, game: game)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.visible, for: .navigationBar)
        }
    }

    private func group(_ title: String, items: [MoreItem]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 4)
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    row(item)
                    if index < items.count - 1 {
                        Divider().overlay(Theme.line)
                    }
                }
            }
            .padding(.horizontal, 12)
            .deskCard()
        }
        .padding(.bottom, 11)
    }

    @ViewBuilder
    private func row(_ item: MoreItem) -> some View {
        if item.title == "伤病中心" {
            NavigationLink {
                InjuryCenter(season: season, team: team)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
        } else if item.title == "外观" {
            NavigationLink {
                AppearanceDesk(team: team, teams: teams)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
        } else if item.title == "素材包导入" {
            NavigationLink {
                AssetPackView()
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
        } else if item.title == "赛季总结" {
            NavigationLink {
                SeasonSummaryDesk(season: season, archives: archives, team: team)
                    .environmentObject(game)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
        } else if item.title == "退役与成长" {
            NavigationLink {
                SeasonTransitionDesk(season: season, archives: archives, team: team)
                    .environmentObject(game)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
        } else if item.title == "我的关注" {
            NavigationLink {
                WatchlistDesk(season: season, team: team, game: game)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
        } else if item.title == "选秀前瞻" {
            NavigationLink {
                DraftPreviewDesk(season: season, team: team, game: game)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
        } else if item.title == "球员对比" {
            NavigationLink {
                PlayerCompareDesk(season: season, team: team, archives: archives)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
        } else if item.title == "联盟编辑" {
            NavigationLink {
                LeagueEditorDesk(season: season, team: team)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
        } else if item.title == "存档管理与导入导出" {
            NavigationLink {
                SaveManagerDesk(season: season, team: team)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
        } else if item.title == "续约" {
            Button {
                game.showRenewals = true
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
        } else if item.title == "选秀大会" {
            Button {
                if let season = game.season,
                   (season.lotteryResult != nil
                    || (season.day >= season.leagueCalendar.lotteryDay
                        && season.day < season.leagueCalendar.draftRound1Day)) {
                    game.openLottery()
                } else {
                    Task { await game.openDraft() }
                }
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
        } else if item.title == "自由市场" {
            Button {
                if let season = game.season,
                   season.freeAgencyReport != nil,
                   season.day > season.leagueCalendar.freeAgencyDay {
                    game.openFreeAgencyReport()
                } else {
                    Task { await game.openFreeAgency() }
                }
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
        } else {
            rowContent(item)
        }
    }

    private func rowContent(_ item: MoreItem) -> some View {
        HStack(spacing: 9) {
            Image(systemName: item.icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.mint)
                .frame(width: 28, height: 28)
                .background(Theme.tab, in: RoundedRectangle(cornerRadius: 8))
            Text(item.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(item.milestone)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(item.milestone == "M2" ? Theme.mint : Theme.muted)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(item.milestone == "M2" ? Theme.active : Theme.tab,
                            in: RoundedRectangle(cornerRadius: 6))
            Spacer(minLength: 0)
        }
        .frame(minHeight: 43)
        .contentShape(Rectangle())
    }
}
