import BMCore
import SwiftUI
import UIKit

enum Theme {
    private enum Token: Sendable {
        case background, panel, tab, line, ink, muted, mint, win, loss, lossBackground
        case gold, active, soft, accentBorder, warm, warmBorder, green, sub, chip, dim2, grab, bar, onAccent
    }

    private struct RGB {
        let red: Double
        let green: Double
        let blue: Double
    }

    static var background: Color { color(.background) }
    static var panel: Color { color(.panel) }
    static var tab: Color { color(.tab) }
    static var line: Color { color(.line) }
    static var ink: Color { color(.ink) }
    static var muted: Color { color(.muted) }
    static var mint: Color { color(.mint) }
    static var win: Color { color(.win) }
    static var loss: Color { color(.loss) }
    static var lossBackground: Color { color(.lossBackground) }
    static var gold: Color { color(.gold) }
    static var active: Color { color(.active) }
    static var soft: Color { color(.soft) }
    static var accentBorder: Color { color(.accentBorder) }
    static var warm: Color { color(.warm) }
    static var warmBorder: Color { color(.warmBorder) }
    static var green: Color { color(.green) }
    static var sub: Color { color(.sub) }
    static var chip: Color { color(.chip) }
    static var dim2: Color { color(.dim2) }
    static var grab: Color { color(.grab) }
    static var bar: Color { color(.bar) }
    static var onAccent: Color { color(.onAccent) }

    static func sideColors(left: Team, right: Team, userTeamID: Int) -> (Color, Color) {
        (
            sideColor(team: left, other: right, userTeamID: userTeamID, isRight: false),
            sideColor(team: right, other: left, userTeamID: userTeamID, isRight: true)
        )
    }

    private static func sideColor(team: Team, other: Team, userTeamID: Int, isRight: Bool) -> Color {
        Color(uiColor: UIColor { traits in
            let preferences = ThemeStore.paletteSettings()
            let useTeamColor = preferences.useTeamColor
            guard useTeamColor else { return resolve(.mint, traits: traits) }

            let mode: TeamColorMode = traits.userInterfaceStyle == .dark ? .dark : .light
            let leftIsUser = isRight ? other.id == userTeamID : team.id == userTeamID
            let rightIsUser = isRight ? team.id == userTeamID : other.id == userTeamID
            let neitherIsUser = !leftIsUser && !rightIsUser
            let isClose = TeamColors.areTooClose(team.code, other.code, mode: mode)
            if isClose && team.id != userTeamID && (other.id == userTeamID || (neitherIsUser && isRight)) {
                return resolve(.ink, traits: traits)
            }

            return uiColor(TeamColors.adjusted(for: team.code, mode: mode))
        })
    }

    private static func color(_ token: Token) -> Color {
        Color(uiColor: UIColor { traits in resolve(token, traits: traits) })
    }

    private static func resolve(_ token: Token, traits: UITraitCollection) -> UIColor {
        let dark = traits.userInterfaceStyle == .dark
        let mode: TeamColorMode = dark ? .dark : .light
        let preferences = ThemeStore.paletteSettings()
        let teamCode = preferences.useTeamColor ? preferences.teamCode : "MINT"
        let teamColor = TeamColors.adjusted(for: teamCode, mode: mode)
        let accent = RGB(red: teamColor.red, green: teamColor.green, blue: teamColor.blue)

        let background = rgb(dark ? "101517" : "E8ECEA")
        let panel = rgb(dark ? "1A2124" : "F7F9F8")
        let value: RGB
        switch token {
        case .background: value = background
        case .panel: value = panel
        case .tab: value = rgb(dark ? "171E21" : "F1F4F3")
        case .line: value = rgb(dark ? "2A3438" : "D3DAD8")
        case .ink: value = rgb(dark ? "F1F5F2" : "151B1D")
        case .muted: value = rgb(dark ? "9AA8AA" : "5A676A")
        case .mint: value = accent
        case .win: value = rgb(dark ? "ADF4C3" : "16834A")
        case .loss: value = rgb(dark ? "F0786E" : "C9372C")
        case .lossBackground: value = rgb(dark ? "3D2624" : "FBE3E0")
        case .gold: value = rgb(dark ? "EDC285" : "9A6512")
        case .active: value = mix(accent, panel, dark ? 0.20 : 0.12)
        case .soft: value = mix(accent, panel, dark ? 0.30 : 0.22)
        case .accentBorder: value = mix(accent, panel, 0.40)
        case .warm: value = rgb(dark ? "3C352A" : "F6EBD9")
        case .warmBorder: value = rgb(dark ? "5A4D38" : "E3CFAE")
        case .green: value = mix(accent, panel, dark ? 0.16 : 0.08)
        case .sub: value = rgb(dark ? "141A1C" : "EEF2F0")
        case .chip: value = rgb(dark ? "232C2F" : "E1E6E4")
        case .dim2: value = rgb(dark ? "C8D2D3" : "3A4447")
        case .grab: value = rgb(dark ? "3A4549" : "C9D0CE")
        case .bar: value = rgb(dark ? "5B6B70" : "B8C2C4")
        case .onAccent: value = dark ? background : RGB(red: 1, green: 1, blue: 1)
        }
        return uiColor(value)
    }

    private static func rgb(_ hex: String) -> RGB {
        RGB(
            red: Double(Int(hex.prefix(2), radix: 16) ?? 0) / 255,
            green: Double(Int(hex.dropFirst(2).prefix(2), radix: 16) ?? 0) / 255,
            blue: Double(Int(hex.dropFirst(4).prefix(2), radix: 16) ?? 0) / 255
        )
    }

    private static func mix(_ first: RGB, _ second: RGB, _ amount: Double) -> RGB {
        RGB(
            red: first.red * amount + second.red * (1 - amount),
            green: first.green * amount + second.green * (1 - amount),
            blue: first.blue * amount + second.blue * (1 - amount)
        )
    }

    private static func uiColor(_ color: TeamColorRGB) -> UIColor {
        UIColor(red: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue), alpha: 1)
    }

    private static func uiColor(_ color: RGB) -> UIColor {
        UIColor(red: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue), alpha: 1)
    }
}

extension View {
    func deskCard(_ fill: Color = Theme.panel) -> some View {
        background(fill, in: RoundedRectangle(cornerRadius: 19))
            .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(Theme.line, lineWidth: 1) }
    }
}

struct DeskHeader: View {
    let overline: String
    let title: String
    let subtitle: String
    var control: String? = nil
    var icon: String = ""
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            VStack(alignment: .leading, spacing: 4) {
                Text(overline).font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1.2).foregroundStyle(Theme.mint)
                Text(title).font(.system(size: 34, weight: .bold))
                    .tracking(-1.2).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
                Text(subtitle).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            if let control, let action {
                Button(action: action) {
                    Label(control, systemImage: icon)
                        .font(.system(size: 11, weight: .semibold))
                        .fixedSize()
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                        .background(Theme.tab, in: RoundedRectangle(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 3)
    }
}

struct SectionBar: View {
    let title: String
    var detail = ""
    var action: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title).font(.system(size: 15, weight: .bold)).accessibilityAddTraits(.isHeader)
            Spacer()
            if let action {
                Button(detail, action: action)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.mint)
                    .padding(.vertical, 5)
            } else {
                Text(detail).foregroundStyle(Theme.muted)
            }
        }
        .font(.system(size: 11, weight: .medium))
        .padding(.horizontal, 2)
    }
}

struct Badge: View {
    let title: String
    var warm = false
    var tone: Tone? = nil

    enum Tone {
        case win
        case loss
    }

    var body: some View {
        Text(title).font(.system(size: 10, weight: .bold))
            .foregroundStyle(warm ? Theme.gold : toneColor)
            .padding(.horizontal, 7).padding(.vertical, 5)
            .background(warm ? Theme.warm : toneBackground, in: RoundedRectangle(cornerRadius: 7))
    }

    private var toneColor: Color {
        switch tone {
        case .win: return Theme.win
        case .loss: return Theme.loss
        case nil: return Theme.mint
        }
    }

    private var toneBackground: Color {
        switch tone {
        case .win: return Theme.win.opacity(0.14)
        case .loss: return Theme.lossBackground
        case nil: return Theme.active
        }
    }
}

struct DeskButton: View {
    @Environment(\.isEnabled) private var enabled
    let title: String
    let icon: String
    var primary: Bool
    let action: () -> Void

    init(_ title: String, icon: String, primary: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.primary = primary
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 13, weight: .bold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(primary ? Theme.onAccent : Theme.ink)
                .background(primary ? Theme.mint : Theme.panel, in: RoundedRectangle(cornerRadius: 13))
                .overlay {
                    if !primary { RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.line) }
                }
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.45)
    }
}

struct TeamMark: View {
    @EnvironmentObject private var assets: AssetLibrary
    let team: Team
    var warm = false
    var size: CGFloat = 50
    var bare = false

    var body: some View {
        Group {
            if bare {
                if let image = assets.teamLogo(team.id) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(size * 0.1)
                }
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.3)
                        .fill(warm ? Theme.warm : Theme.active)
                    RoundedRectangle(cornerRadius: size * 0.3)
                        .strokeBorder(warm ? Theme.warmBorder : Theme.accentBorder)
                    if let image = assets.teamLogo(team.id) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .padding(size * 0.1)
                    } else if team.code == "BOS" || team.code == "GSW" {
                        Image(systemName: team.code == "BOS" ? "suit.club" : "building.columns")
                            .font(.system(size: size * 0.52, weight: .medium))
                    } else {
                        Text(team.code).font(.system(size: size * 0.27, weight: .heavy, design: .monospaced))
                    }
                }
                .foregroundStyle(warm ? Theme.gold : Theme.mint)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct TeamTile: View {
    let team: Team
    var record: TeamRecord? = nil
    var warm = false

    var body: some View {
        VStack(spacing: 5) {
            TeamMark(team: team, warm: warm)
            Text(team.name).font(.system(size: 13, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
            if let record {
                Text("\(record.wins) 胜 \(record.losses) 负")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted)
            }
        }.frame(maxWidth: .infinity)
    }
}

struct CourtBackdrop: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let rect = CGRect(x: w * 0.22, y: h * 0.08, width: w * 0.88, height: h * 0.84)
            var court = Path(roundedRect: rect, cornerRadius: 7)
            court.move(to: CGPoint(x: rect.midX, y: rect.minY))
            court.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            court.addEllipse(in: CGRect(x: rect.midX - h * 0.15, y: h * 0.35, width: h * 0.3, height: h * 0.3))
            court.addRect(CGRect(x: rect.maxX - w * 0.23, y: h * 0.27, width: w * 0.23, height: h * 0.46))
            court.addRect(CGRect(x: rect.minX, y: h * 0.27, width: w * 0.23, height: h * 0.46))
            context.stroke(court, with: .color(Theme.mint.opacity(0.12)), lineWidth: 1)
        }
        .rotationEffect(.degrees(-14))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

func fixtureDate(_ date: Date) -> String {
    let parts = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: date)
    return "\(parts.month ?? 1) 月 \(parts.day ?? 1) 日"
}

func money(_ dollars: Int) -> String {
    (Double(dollars) / 10_000).formatted(.number.precision(.fractionLength(1))) + " 万"
}

func salaryMoney(_ dollars: Int) -> String {
    if dollars >= 100_000_000 {
        return String(format: "%.2f 亿", Double(dollars) / 100_000_000)
    }
    return String(format: "%.0f 万", Double(dollars) / 10_000)
}

func tradeSalaryMoney(_ dollars: Int) -> String {
    let amount = Int((Double(dollars) / 10_000).rounded())
    return "$\(amount.formatted(.number)) 万"
}

/// Shared header for full-screen presentations. Pushed screens use the system bar.
struct MoreModalHeader: View {
    let title: String
    var choosePlayer: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Text(title).font(.headline).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            HStack {
                DeskBackButton()
                Spacer()
                if let choosePlayer {
                    Button("换人", action: choosePlayer)
                        .font(.subheadline.bold()).foregroundStyle(Theme.mint)
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }
}

/// Matches the system back button so pushed pages and full-screen pages look the same.
struct DeskBackButton: View {
    var action: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button {
            if let action { action() } else { dismiss() }
        } label: {
            backLabel
        }
        .buttonStyle(.plain)
        .accessibilityLabel("返回")
        .accessibilityIdentifier("desk-back")
    }

    @ViewBuilder
    private var backLabel: some View {
        let icon = Image(systemName: "chevron.left")
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(width: 44, height: 44)
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            icon.glassEffect(.regular.interactive(), in: Circle())
        } else {
            icon
                .background(Theme.chip, in: Circle())
                .overlay { Circle().strokeBorder(Theme.line) }
        }
        #else
        icon
            .background(Theme.chip, in: Circle())
            .overlay { Circle().strokeBorder(Theme.line) }
        #endif
    }
}

private struct SwipeBackToDismiss: ViewModifier {
    var enabled: Bool
    var action: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @GestureState private var dragX: CGFloat = 0

    func body(content: Content) -> some View {
        if enabled {
            swipeable(content)
        } else {
            content
        }
    }

    private func swipeable(_ content: Content) -> some View {
        content
            .offset(x: dragX)
            .overlay(alignment: .leading) {
                Color.clear
                    .frame(width: 16)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 10, coordinateSpace: .global)
                            .updating($dragX) { value, state, _ in
                                state = max(0, value.translation.width)
                            }
                            .onEnded { value in
                                let travelled = max(value.translation.width, value.predictedEndTranslation.width)
                                guard travelled > 110, abs(value.translation.height) < 120 else { return }
                                if let action { action() } else { dismiss() }
                            }
                    )
                    .ignoresSafeArea()
            }
            .animation(.interactiveSpring(response: 0.28, dampingFraction: 0.86), value: dragX)
    }
}

extension View {
    /// Left-edge swipe for full-screen pages, mirroring the navigation pop gesture.
    func swipeBackToDismiss(enabled: Bool = true, _ action: (() -> Void)? = nil) -> some View {
        modifier(SwipeBackToDismiss(enabled: enabled, action: action))
    }

    func deskNavigationBar() -> some View {
        // iOS 26 uses an icon-only back button by default; editor also shifts the title left.
        let role: ToolbarRole
        if #available(iOS 26, *) {
            role = .automatic
        } else {
            role = .editor
        }
        return navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbarRole(role)
    }

    func deskColumn() -> some View {
        padding(.horizontal, 16)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
    }

    func morePageContent() -> some View {
        deskColumn()
            .padding(.top, 12)
            .padding(.bottom, 28)
    }

    func deskTapTarget() -> some View {
        frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }
}
