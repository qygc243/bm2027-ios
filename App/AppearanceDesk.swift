import BMCore
import SwiftUI

@MainActor
struct AppearanceDesk: View {
    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("appearance") private var appearance = ThemeAppearance.system.rawValue
    @AppStorage("useTeamColor") private var useTeamColor = true

    let team: Team
    let teams: [Team]

    private let paletteCodes = ["LAL", "NYK", "BOS", "POR", "IND", "CLE", "MIL", "LAC", "PHI", "MIA"]

    private var activeTeam: Team {
        teams.first { $0.code == themeStore.teamCode } ?? team
    }

    private var colorMode: TeamColorMode {
        colorScheme == .dark ? .dark : .light
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                pageHeader
                sectionTitle("显示模式")
                displayMode
                Text("跟随系统：iPhone 切换深色/浅色时自动跟着变")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 2)
                    .padding(.top, 7)

                sectionTitle("主题色")
                themeOptions
                Text("关闭后用默认薄荷绿。换球队后主题色自动跟着换。两队页面（比赛结果、对手情报）左右两侧各用各的队色。")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)
                    .padding(.horizontal, 2)
                    .padding(.top, 7)

                sectionTitle("调整后的队色（节选）")
                paletteGrid

                sectionTitle("预览")
                preview.id(themeStore.revision)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 20)
        .background(Theme.background)
        .navigationTitle("外观")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear {
            themeStore.setAppearance(appearance)
            themeStore.setUseTeamColor(useTeamColor)
        }
        .onChange(of: appearance) { value in
            themeStore.setAppearance(value)
        }
        .onChange(of: useTeamColor) { value in
            themeStore.setUseTeamColor(value)
        }
    }

    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("更多 / 设置")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundStyle(Theme.mint)
            Text("外观")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text("只影响这台设备")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 2)
        .padding(.bottom, 15)
    }

    private var displayMode: some View {
        HStack(spacing: 4) {
            ForEach(ThemeAppearance.allCases, id: \.rawValue) { item in
                let selected = appearance == item.rawValue
                Button {
                    appearance = item.rawValue
                } label: {
                    Text(item.title)
                        .font(.system(size: 13, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? Theme.mint : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(selected ? Theme.active : Theme.chip, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(6)
        .deskCard()
    }

    private var themeOptions: some View {
        VStack(spacing: 0) {
            Toggle(isOn: $useTeamColor) {
                Text("使用球队主题色")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
            .tint(Theme.mint)
            .frame(minHeight: 50)
            .padding(.horizontal, 13)

            Divider().overlay(Theme.line)

            HStack {
                Text("当前")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(color(for: activeTeam.code))
                        .frame(width: 14, height: 14)
                    Text("\(activeTeam.name) · 原色 #\(TeamColors.originalHex(for: activeTeam.code))")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            .frame(minHeight: 50)
            .padding(.horizontal, 13)
        }
        .deskCard()
    }

    private var paletteGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
            ForEach(paletteCodes, id: \.self) { code in
                let selected = code == themeStore.teamCode
                Text(code)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(color(for: code))
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(Theme.sub, in: RoundedRectangle(cornerRadius: 9))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9)
                            .strokeBorder(selected ? Theme.accentBorder : Theme.line, lineWidth: selected ? 1.5 : 1)
                    }
            }
        }
        .padding(10)
        .deskCard()
    }

    private var preview: some View {
        HStack(spacing: 8) {
            DeskButton("模拟下一场", icon: "play.fill", primary: true) {}
            Badge(title: "5 胜 5 负", tone: .win)
            Badge(title: "伤停", warm: true)
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.ink)
            Spacer()
        }
        .padding(.top, 16)
        .padding(.bottom, 8)
    }

    private func color(for code: String) -> Color {
        let color = TeamColors.adjusted(for: code, mode: colorMode)
        return Color(red: color.red, green: color.green, blue: color.blue)
    }
}
