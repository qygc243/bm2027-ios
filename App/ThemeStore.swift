import SwiftUI

enum ThemeAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "亮色"
        case .dark: return "深色"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@MainActor
final class ThemeStore: ObservableObject {
    static let shared = ThemeStore()

    @Published private(set) var appearance: ThemeAppearance
    @Published private(set) var useTeamColor: Bool
    @Published private(set) var teamCode: String
    @Published private(set) var revision = 0

    private let defaults = UserDefaults.standard
    private var debugTeamOverride: String?

    nonisolated static func paletteSettings() -> (teamCode: String, useTeamColor: Bool) {
        let defaults = UserDefaults.standard
        return (
            defaults.string(forKey: "themeTeamCode") ?? "BOS",
            defaults.object(forKey: "useTeamColor") as? Bool ?? true
        )
    }

    private init() {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-themeTeamOverride"), arguments.indices.contains(index + 1) {
            debugTeamOverride = arguments[index + 1].uppercased()
        }
        #endif

        appearance = ThemeAppearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
        useTeamColor = defaults.object(forKey: "useTeamColor") as? Bool ?? true
        teamCode = debugTeamOverride ?? defaults.string(forKey: "themeTeamCode") ?? "BOS"
        defaults.set(teamCode, forKey: "themeTeamCode")
    }

    func setAppearance(_ rawValue: String) {
        let value = ThemeAppearance(rawValue: rawValue) ?? .system
        guard appearance != value else { return }
        appearance = value
        defaults.set(value.rawValue, forKey: "appearance")
        revision += 1
    }

    func setUseTeamColor(_ value: Bool) {
        guard useTeamColor != value else { return }
        useTeamColor = value
        defaults.set(value, forKey: "useTeamColor")
        revision += 1
    }

    func setTeamCode(_ code: String) {
        let value = (debugTeamOverride ?? code).uppercased()
        guard teamCode != value else { return }
        teamCode = value
        defaults.set(value, forKey: "themeTeamCode")
        revision += 1
    }
}
