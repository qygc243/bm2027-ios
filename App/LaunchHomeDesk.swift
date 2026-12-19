import BMCore
import SwiftUI

@MainActor
struct LaunchHomeDesk: View {
    let season: Season
    let team: Team
    let onContinue: () -> Void

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var game: GameController
    @Environment(\.colorScheme) private var colorScheme

    @State private var showNewCareer = false
    @State private var showSaveManager = false
    @State private var showAssets = false
    @State private var showSettings = false

    private var activeSeason: Season { game.season ?? season }
    private var activeTeam: Team { activeSeason.team(activeSeason.userTeamID) ?? team }

    private var coreStars: [Player] {
        Array(activeSeason.roster(activeTeam.id).sorted { $0.rating > $1.rating }.prefix(2))
    }

    private var seasonLabel: String {
        let y = activeSeason.leagueCalendar.startYear
        return "\(y)–\(String(format: "%02d", (y + 1) % 100))"
    }

    private var phaseLabel: String {
        switch activeSeason.phase {
        case .regularSeason: "常规赛第 \(activeSeason.day) 天"
        case .playIn: "附加赛"
        case .playoffs: "季后赛"
        case .lottery: "乐透抽签"
        case .renewals: "续约期"
        case .draft: "选秀大会"
        case .freeAgency: "自由市场"
        case .complete: "休赛期"
        }
    }

    private var record: (wins: Int, losses: Int) {
        let r = activeSeason.records[activeTeam.id]
        return (r?.wins ?? 0, r?.losses ?? 0)
    }

    var body: some View {
        let _ = themeStore.revision
        ZStack {
            backgroundStage
            VStack(spacing: 0) {
                brandHeader
                    .padding(.top, 18)

                Spacer(minLength: 8)

                dualCardStage

                Spacer(minLength: 8)

                bottomDock
                    .padding(.horizontal, 18)
                    .padding(.bottom, 16)
            }
        }
        .fullScreenCover(isPresented: $showNewCareer) {
            NewCareerDesk(season: activeSeason)
                .environmentObject(assets)
                .environmentObject(avatars)
                .environmentObject(themeStore)
                .environmentObject(game)
        }
        .fullScreenCover(isPresented: $showSaveManager) {
            SaveManagerDesk(season: activeSeason, team: activeTeam, isModal: true)
                .environmentObject(assets)
                .environmentObject(themeStore)
                .environmentObject(game)
        }
        .fullScreenCover(isPresented: $showAssets) {
            NavigationStack {
                AssetPackView()
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("完成") { showAssets = false }
                                .foregroundStyle(Theme.mint)
                        }
                    }
            }
            .environmentObject(assets)
            .environmentObject(themeStore)
        }
        .fullScreenCover(isPresented: $showSettings) {
            NavigationStack {
                SettingsDesk(season: activeSeason, team: activeTeam)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("完成") { showSettings = false }
                                .foregroundStyle(Theme.mint)
                        }
                    }
            }
            .environmentObject(assets)
            .environmentObject(avatars)
            .environmentObject(themeStore)
            .environmentObject(game)
        }
    }

    private var backgroundStage: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            // Dynamic team-colored ambient glow
            RadialGradient(
                colors: [
                    Theme.mint.opacity(colorScheme == .dark ? 0.30 : 0.22),
                    Theme.mint.opacity(colorScheme == .dark ? 0.08 : 0.05),
                    Color.clear
                ],
                center: UnitPoint(x: 0.5, y: 0.12),
                startRadius: 10,
                endRadius: 340
            )
            .ignoresSafeArea()

            // Oversized translucent team crest watermark
            TeamMark(team: activeTeam, warm: false, size: 320, bare: true)
                .opacity(colorScheme == .dark ? 0.09 : 0.08)
                .offset(y: -70)
        }
    }

    private var brandHeader: some View {
        VStack(spacing: 6) {
            Text("BASKETBALL MANAGER · \(seasonLabel)")
                .font(.system(size: 11, weight: .heavy))
                .tracking(2.2)
                .foregroundStyle(Theme.mint)

            HStack(spacing: 0) {
                Text("BM")
                    .foregroundStyle(Theme.ink)
                Text("27")
                    .foregroundStyle(Theme.mint)
            }
            .font(.system(size: 68, weight: .black, design: .rounded))
            .tracking(-2.5)
            .lineLimit(1)
        }
    }

    private var dualCardStage: some View {
        ZStack(alignment: .bottom) {
            if coreStars.count >= 2 {
                let second = coreStars[1]
                PlayerCard(playerID: second.id, name: second.name, width: 152)
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.5 : 0.18), radius: 22, y: 12)
                    .rotationEffect(.degrees(7.5))
                    .offset(x: 62, y: -6)
                    .opacity(0.86)
            }

            if let first = coreStars.first {
                PlayerCard(playerID: first.id, name: first.name, width: 178)
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.62 : 0.24), radius: 28, y: 16)
                    .rotationEffect(.degrees(-4.5))
                    .offset(x: coreStars.count >= 2 ? -34 : 0, y: 0)
            }

            // Smooth bottom stage fade into background
            LinearGradient(
                colors: [Color.clear, Theme.background.opacity(0.85), Theme.background],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 68)
            .allowsHitTesting(false)
        }
        .frame(height: 270)
    }

    private var bottomDock: some View {
        VStack(spacing: 12) {
            // Live current save bar
            HStack(spacing: 11) {
                TeamMark(team: activeTeam, warm: false, size: 36, bare: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(activeTeam.city) \(activeTeam.name)")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                    HStack(spacing: 4) {
                        Text("\(seasonLabel) · \(phaseLabel) ·")
                            .foregroundStyle(Theme.muted)
                        Text("\(record.wins)胜 \(record.losses)负")
                            .fontWeight(.bold)
                            .foregroundStyle(Theme.mint)
                    }
                    .font(.system(size: 12))
                }
                Spacer(minLength: 4)
                Text("存档 \(game.activeSlot.rawValue) · \(activeSeason.difficulty.title)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.mint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Theme.active, in: Capsule())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .background(Theme.panel.opacity(colorScheme == .dark ? 0.92 : 0.96), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )

            // Primary Continue CTA
            Button(action: onContinue) {
                Text(activeSeason.courtside == nil ? "继续执教" : "继续临场执教")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Theme.mint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: Theme.mint.opacity(0.32), radius: 16, y: 8)
            }
            .buttonStyle(.plain)

            // 4-item sleek bottom utility dock
            HStack(spacing: 0) {
                dockItem(icon: "plus", title: "新开档") { showNewCareer = true }
                dockDivider
                dockItem(icon: "externaldrive.fill", title: "读档/导入") { showSaveManager = true }
                dockDivider
                dockItem(icon: "square.stack.3d.up.fill", title: "素材包") { showAssets = true }
                dockDivider
                dockItem(icon: "gearshape.fill", title: "设置") { showSettings = true }
            }
            .padding(.vertical, 10)
            .background(Theme.panel.opacity(colorScheme == .dark ? 0.88 : 0.96), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )
        }
    }

    private func dockItem(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.mint)
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var dockDivider: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(width: 1, height: 22)
    }
}
