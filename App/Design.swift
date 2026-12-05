import BMCore
import SwiftUI

enum Theme {
    static let background = Color(red: 16/255, green: 21/255, blue: 23/255)
    static let panel = Color(red: 26/255, green: 33/255, blue: 36/255)
    static let tab = Color(red: 23/255, green: 30/255, blue: 33/255)
    static let line = Color(red: 42/255, green: 52/255, blue: 56/255)
    static let ink = Color(red: 241/255, green: 245/255, blue: 242/255)
    static let muted = Color(red: 154/255, green: 168/255, blue: 170/255)
    static let mint = Color(red: 173/255, green: 244/255, blue: 195/255)
    static let gold = Color(red: 237/255, green: 194/255, blue: 133/255)
    static let loss = Color(red: 240/255, green: 120/255, blue: 110/255)
    static let active = Color(red: 42/255, green: 68/255, blue: 56/255)
    static let warm = Color(red: 60/255, green: 53/255, blue: 42/255)
    static let green = Color(red: 34/255, green: 61/255, blue: 51/255)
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
            Spacer(minLength: 0)
            if let control, let action {
                Button(action: action) {
                    Label(control, systemImage: icon)
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                        .background(Theme.tab, in: RoundedRectangle(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 2)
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

    var body: some View {
        Text(title).font(.system(size: 10, weight: .bold))
            .foregroundStyle(warm ? Theme.gold : Theme.mint)
            .padding(.horizontal, 7).padding(.vertical, 5)
            .background(warm ? Theme.warm : Theme.active, in: RoundedRectangle(cornerRadius: 7))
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
                .foregroundStyle(primary ? Theme.background : Theme.ink)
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
                        .strokeBorder((warm ? Theme.gold : Theme.mint).opacity(0.23))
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
