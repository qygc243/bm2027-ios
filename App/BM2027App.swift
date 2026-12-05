import BMCore
#if DEBUG
import OSLog
#endif
import SwiftUI

@main
@MainActor
struct BM2027App: App {
    var body: some Scene {
        WindowGroup {
            Dashboard()
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
        }
    }
}

enum Desk: String, CaseIterable {
    case schedule = "赛程", rotation = "阵容", result = "比赛", trade = "交易"

    var icon: String {
        switch self {
        case .schedule: return "calendar"
        case .rotation: return "person.2"
        case .result: return "basketball"
        case .trade: return "arrow.left.arrow.right"
        }
    }
}

@MainActor
final class GameController: ObservableObject {
    @Published private(set) var season: Season?
    @Published private(set) var busy = false
    @Published private(set) var status = ""
    @Published var message: String?
    @Published var desk: Desk = .schedule
    @Published var selectedResult: GameResult?

    private let store = GameStore(url: URL.applicationSupportDirectory
        .appendingPathComponent("BM2027", isDirectory: true)
        .appendingPathComponent("season-v1.json"))

    func load() async {
        guard season == nil else { return }
        await perform("正在读取本地存档…") {
            season = try await store.load()
        }
    }

    func simulate(through day: Int) async {
        await perform("正在后台模拟并保存…") {
            #if DEBUG
            let startDay = season?.day ?? 0
            let startTime = ProcessInfo.processInfo.systemUptime
            #endif
            let updated = try await store.simulate(through: day)
            #if DEBUG
            let milliseconds = (ProcessInfo.processInfo.systemUptime - startTime) * 1_000
            Logger(subsystem: "com.bm2027.personal", category: "simulation")
                .notice("Simulation + save: \(updated.day - startDay, privacy: .public) game days, \(milliseconds, format: .fixed(precision: 2), privacy: .public) ms")
            #endif
            season = updated
            selectedResult = updated.userResults.last
            desk = .result
        }
    }

    func saveRotation(_ slots: [RotationSlot]) async {
        await perform("正在保存轮换…") {
            season = try await store.setRotation(slots)
        }
    }

    func submit(_ offer: TradeOffer) async {
        await perform("正在评估报价…") {
            let result = try await store.submit(offer)
            season = result.season
            message = result.accepted ? "交易完成，双方名单已更新。" : "对方拒绝了这份报价，请调整筹码后再试。"
        }
    }

    private func perform(_ status: String, _ action: () async throws -> Void) async {
        guard !busy else { return }
        self.status = status
        busy = true
        defer { busy = false }
        do { try await action() }
        catch { message = error.localizedDescription }
    }
}

@MainActor
struct Dashboard: View {
    @StateObject private var game = GameController()

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if let season = game.season, let team = season.team(season.userTeamID) {
                ScrollView {
                    Group {
                        switch game.desk {
                        case .schedule: ScheduleDesk(season: season, team: team, game: game)
                        case .rotation: RotationDesk(season: season, team: team, game: game)
                        case .result: ResultDesk(season: season, team: team, game: game)
                        case .trade: TradeDesk(season: season, team: team, game: game)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 5)
                    .padding(.bottom, 12)
                    .frame(maxWidth: 540)
                    .frame(maxWidth: .infinity)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) { tabBar }
                .scrollIndicators(.hidden)
                .overlay(alignment: .top) {
                    if game.busy { loadingPill.padding(.top, 2).allowsHitTesting(false) }
                }
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "basketball").font(.system(size: 42)).foregroundStyle(Theme.mint)
                    Text("篮球经理 2027").font(.title.bold())
                    if game.busy {
                        loadingPill
                    } else {
                        DeskButton("重新载入", icon: "arrow.clockwise", primary: true) { Task { await game.load() } }
                            .frame(maxWidth: 200)
                    }
                }
            }
        }
        .task { await game.load() }
        .alert("经理办公室", isPresented: Binding(
            get: { game.message != nil },
            set: { if !$0 { game.message = nil } }
        )) {
            Button("确定", role: .cancel) { game.message = nil }
        } message: {
            Text(game.message ?? "")
        }
    }

    private var loadingPill: some View {
        HStack(spacing: 9) {
            ProgressView().tint(Theme.mint)
            Text(game.status).font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 15).padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .accessibilityElement(children: .combine)
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(Desk.allCases, id: \.self) { item in
                Button {
                    game.desk = item
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.icon)
                            .font(.system(size: 17, weight: .medium))
                            .frame(width: 40, height: 27)
                            .background(game.desk == item ? Theme.active : .clear, in: RoundedRectangle(cornerRadius: 10))
                        Text(item.rawValue).font(.system(size: 10, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .contentShape(Rectangle())
                    .foregroundStyle(game.desk == item ? Theme.mint : Theme.muted)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(game.desk == item ? .isSelected : [])
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Theme.tab)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }
}
