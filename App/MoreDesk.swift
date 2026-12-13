import BMCore
import SwiftUI

struct MoreItem: Identifiable {
    let title: String
    let icon: String
    let badge: String?

    init(title: String, icon: String, badge: String? = nil) {
        self.title = title
        self.icon = icon
        self.badge = badge
    }

    var id: String { title }
}

struct MoreDesk: View {
    let season: Season
    let archives: [SeasonArchive]
    let team: Team
    let teams: [Team]
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var game: GameController

    private var seasonItems: [MoreItem] {
        let watchCount = season.watchlist.count
        return [
            MoreItem(title: "伤病中心", icon: "cross.case.fill"),
            MoreItem(title: "赛季总结", icon: "trophy.fill"),
            MoreItem(title: "退役与成长", icon: "sparkles"),
            MoreItem(title: "成长履历", icon: "arrow.up.right"),
            MoreItem(title: "我的关注", icon: "star.fill", badge: watchCount > 0 ? "\(watchCount) 人" : nil),
            MoreItem(title: "选秀前瞻", icon: "list.star"),
            MoreItem(title: "球员对比", icon: "arrow.left.arrow.right")
        ]
    }

    private let offseasonItems = [
        MoreItem(title: "续约", icon: "pencil"),
        MoreItem(title: "选秀大会", icon: "diamond.fill"),
        MoreItem(title: "自由市场", icon: "dollarsign")
    ]

    private let archiveItems = [
        MoreItem(title: "名人堂 · 历史", icon: "crown.fill"),
        MoreItem(title: "联盟编辑", icon: "slider.horizontal.3"),
        MoreItem(title: "存档管理与导入导出", icon: "externaldrive.fill"),
        MoreItem(title: "素材包导入", icon: "square.stack.3d.up.fill"),
        MoreItem(title: "外观与主题", icon: "paintpalette.fill"),
        MoreItem(title: "游戏设置", icon: "gearshape.fill"),
        MoreItem(title: "返回启动首页", icon: "house.fill")
    ]

    var body: some View {
        let _ = themeStore.revision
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
        } else if item.title == "外观与主题" {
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
        } else if item.title == "成长履历" {
            NavigationLink {
                GrowthHistoryDesk(season: season, team: team)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(item.title))
            .accessibilityIdentifier("more-entry-" + item.title)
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
                PlayerCompareDesk(season: season, team: team, archives: archives, initialLeftID: nil)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(item.title))
            .accessibilityIdentifier("more-entry-" + item.title)
        } else if item.title == "名人堂 · 历史" {
            NavigationLink {
                HallOfFameHistoryDesk(season: season, archives: archives, team: team)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(item.title))
            .accessibilityIdentifier("more-entry-" + item.title)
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
        } else if item.title == "游戏设置" {
            NavigationLink {
                SettingsDesk(season: season, team: team)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(item.title))
            .accessibilityIdentifier("more-entry-" + item.title)
        } else if item.title == "返回启动首页" {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    game.showLaunchHome = true
                }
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
        HStack(spacing: 10) {
            Image(systemName: item.icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.mint)
                .frame(width: 28, height: 28)
                .background(Theme.tab, in: RoundedRectangle(cornerRadius: 8))
            Text(item.title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            if let badge = item.badge {
                Text(badge)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.mint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Theme.active, in: Capsule())
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.muted.opacity(0.55))
        }
        .frame(minHeight: 45)
        .contentShape(Rectangle())
    }
}
