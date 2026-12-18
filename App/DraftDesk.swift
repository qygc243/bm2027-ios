import BMCore
import SwiftUI
import UIKit

private enum DraftPositionFilter: String, CaseIterable, Identifiable {
    case all, pointGuard, shootingGuard, smallForward, powerForward, center

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "全部"
        case .pointGuard: "PG"
        case .shootingGuard: "SG"
        case .smallForward: "SF"
        case .powerForward: "PF"
        case .center: "C"
        }
    }

    var position: Position? {
        switch self {
        case .all: nil
        case .pointGuard: .pointGuard
        case .shootingGuard: .shootingGuard
        case .smallForward: .smallForward
        case .powerForward: .powerForward
        case .center: .center
        }
    }
}

private enum DraftSort: String, CaseIterable, Identifiable {
    case rating, potential

    var id: String { rawValue }
    var title: String { self == .rating ? "综评" : "潜力" }
}

private enum DraftBoardTab: String, CaseIterable {
    case available = "待选"
    case watched = "关注"
    case selected = "已选动态"
}

private struct DraftSheetHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

@MainActor
struct DraftDesk: View {
    let initialSeason: Season
    let team: Team
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var assets: AssetLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var filter: DraftPositionFilter = .all
    @State private var sort: DraftSort = .rating
    @State private var tab: DraftBoardTab = .available
    @State private var selectedPlayerID: Int?
    @State private var signingPlayerID: Int?
    @State private var showPassConfirmation = false
    @State private var resultsRound = 1
    @State private var measuredSheetHeight: CGFloat = 620

    init(season: Season, team: Team) {
        initialSeason = season
        self.team = team
    }

    private var season: Season { game.season ?? initialSeason }
    private var selectedPlayer: Player? {
        season.players.first { $0.id == selectedPlayerID }
    }
    private var signingPlayer: Player? {
        season.players.first { $0.id == signingPlayerID }
    }
    private var pick: DraftPick? { season.currentDraftPick }
    private var onUserClock: Bool { season.awaitingUserDraftPick }
    private var isFinished: Bool { season.draftState?.finished == true }

    private var visibleProspects: [Player] {
        let ids = season.pendingProspectIDs
        let filtered = season.players.filter {
            ids.contains($0.id) && $0.teamID == 0 && !$0.retired
                && (tab != .watched || season.isWatched($0.id))
                && (filter.position == nil || $0.position == filter.position)
        }
        return filtered.sorted {
            let lhs = sort == .rating ? $0.rating : $0.potential
            let rhs = sort == .rating ? $1.rating : $1.potential
            if lhs != rhs { return lhs > rhs }
            if $0.rating != $1.rating { return $0.rating > $1.rating }
            return $0.id < $1.id
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            if isFinished {
                resultsView
            } else {
                boardView
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .swipeBackToDismiss()
        .draftTradeCover(game: game, fromDraft: true)
        .sheet(item: Binding(
            get: { selectedPlayer },
            set: { selectedPlayerID = $0?.id }
        )) { player in
            DraftConfirmSheet(
                player: player,
                pick: pick,
                season: season,
                onPass: { showPassConfirmation = true },
                onSelect: {
                    Task {
                        await game.selectDraftProspect(player.id)
                        selectedPlayerID = nil
                    }
                }
            )
            .presentationDetents([.height(min(measuredSheetHeight, UIScreen.main.bounds.height * 0.88))])
            .presentationDragIndicator(.visible)
            .onPreferenceChange(DraftSheetHeightKey.self) { height in
                guard height > 0 else { return }
                measuredSheetHeight = min(height + 28, UIScreen.main.bounds.height * 0.88)
            }
            .alert("放弃这个选秀权？", isPresented: $showPassConfirmation) {
                Button("取消", role: .cancel) {}
                Button("放弃这个签", role: .destructive) {
                    selectedPlayerID = nil
                    Task { await game.passDraftPick() }
                }
            } message: {
                Text("第 \(pick?.overallPosition ?? 0) 顺位将不选择新秀。此操作无法撤销。")
            }
        }
        .sheet(item: Binding(
            get: { signingPlayer },
            set: { signingPlayerID = $0?.id }
        )) { player in
            SecondRoundSigningSheet(
                player: player,
                season: season,
                onSign: { await game.signSecondRoundPick(player.id) },
                onRelease: { await game.releaseSecondRoundPick(player.id) },
                onClose: { signingPlayerID = nil }
            )
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            DeskBackButton()
            VStack(alignment: .leading, spacing: 2) {
                Text(isFinished ? "选秀结果" : "选秀大会")
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                Text(verbatim: "\(season.leagueCalendar.startYear + 1) 选秀 · \(season.draftProspects.count) 名新秀")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            if isFinished {
                Text("已完成")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.mint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Theme.active, in: Capsule())
            }
        }
        .deskColumn()
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(Theme.background)
    }

    private var boardView: some View {
        ScrollView {
            VStack(spacing: 12) {
                if season.day == season.leagueCalendar.draftRound1Day,
                   season.draftState?.completedRounds.contains(1) == true {
                    DeskButton("首轮已完成 · 进入次轮", icon: "arrow.right", primary: true) {
                        Task { await game.advance(through: season.day, label: "次轮") }
                    }
                    .disabled(game.busy)
                } else {
                    onTheClockCard
                }
                DraftTradeButton(season: season)
                if season.draftState?.orderAnnounced != true {
                    Text("选秀顺位将在 6 月 24 日公布；现在可提前查看本届新秀。")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
                Picker("选秀看板", selection: $tab) {
                    ForEach(DraftBoardTab.allCases, id: \.self) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                if tab == .selected {
                    let slots = (season.draftState?.picks ?? []).reversed().filter { $0.playerID != nil || $0.passed }
                    if slots.isEmpty {
                        Text("首个签位使用后，这里会按最新顺位显示结果。")
                            .font(.footnote).foregroundStyle(Theme.muted)
                    }
                    LazyVStack(spacing: 8) {
                        ForEach(slots) { resultRow($0) }
                    }
                } else {
                    let prospects = visibleProspects
                    filters
                    if prospects.isEmpty {
                        Text(tab == .watched ? "当前筛选下没有关注的新秀。点新秀旁的星标即可关注。" : "该位置暂无待选新秀。")
                            .font(.footnote).foregroundStyle(Theme.muted)
                    }
                    LazyVStack(spacing: 8) {
                        ForEach(prospects) { player in
                            prospectRow(player)
                        }
                    }
                }
            }
            .deskColumn()
            .padding(.top, 4)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
    }

    private var onTheClockCard: some View {
        let currentTeam = pick.flatMap { season.team($0.teamID) }
        let nextUserPick = season.draftState?.picks.first {
            $0.playerID == nil && !$0.passed && $0.teamID == season.userTeamID
        }
        let distance = pick.flatMap { current in
            nextUserPick.map { max(0, $0.overallPosition - current.overallPosition) }
        }
        return HStack(spacing: 12) {
            if let currentTeam {
                TeamMark(team: currentTeam, size: 48)
                    .environmentObject(assets)
            } else {
                Image(systemName: "basketball.fill")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Theme.gold)
                    .frame(width: 48, height: 48)
                    .background(Theme.tab, in: RoundedRectangle(cornerRadius: 14))
            }
            VStack(alignment: .leading, spacing: 4) {
                if let pick, let currentTeam {
                    Text("第 \(pick.overallPosition) 顺位 · \(currentTeam.city) \(currentTeam.name)")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(onUserClock ? "轮到你了" : distance.map { "距离你的选秀权还有 \($0) 顺位" } ?? "等待下一顺位")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(onUserClock ? Theme.mint : Theme.muted)
                } else {
                    Text("选秀顺位尚未公布")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                    Text("6 月 24 日开选")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 2)
            if onUserClock {
                Text("第 \(pick?.round ?? 1) 轮")
                    .font(.system(size: 8, weight: .heavy, design: .rounded))
                    .tracking(0.5)
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .background(Theme.mint, in: Capsule())
            }
        }
        .padding(13)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(onUserClock ? Theme.accentBorder : Theme.line) }
    }

    private var filters: some View {
        VStack(spacing: 9) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(DraftPositionFilter.allCases) { item in
                        Button { filter = item } label: {
                            Text(item.title)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(filter == item ? Theme.onAccent : Theme.muted)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(filter == item ? Theme.mint : Theme.panel, in: Capsule())
                                .deskTapTarget()
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
            HStack {
                Text("本届新秀")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                Spacer()
                ForEach(DraftSort.allCases) { item in
                    Button { sort = item } label: {
                        Text(item.title)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(sort == item ? Theme.mint : Theme.muted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(sort == item ? Theme.active : Color.clear, in: Capsule())
                            .deskTapTarget()
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func prospectRow(_ player: Player) -> some View {
        let watched = season.isWatched(player.id)
        return HStack(spacing: 0) {
            prospectButton(player)
            Button {
                Task { await game.toggleWatchlist(player.id) }
            } label: {
                Image(systemName: watched ? "star.fill" : "star")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(watched ? Theme.gold : Theme.muted)
                    .deskTapTarget()
            }
            .accessibilityLabel((watched ? "取消关注" : "关注") + player.name)
        }
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 13))
        .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(onUserClock ? Theme.accentBorder : Theme.line) }
        .buttonStyle(.plain)
        .disabled(game.busy)
    }

    private func prospectButton(_ player: Player) -> some View {
        Button { selectedPlayerID = player.id } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(Theme.active)
                    Text(initials(player.name))
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.mint)
                }
                .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Text(player.name)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        Text("潜 \(PotentialGrade.label(for: player.potential))")
                            .font(.system(size: 8, weight: .heavy))
                            .foregroundStyle(Theme.gold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 3)
                            .background(Theme.warm.opacity(0.65), in: Capsule())
                    }
                    Text("\(player.position.code) · \(player.age) 岁 · \(player.nationality) · 攻 \(player.offense) / 守 \(player.defense)")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(player.rating)")
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.ink)
                    Text("综评")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(.leading, 10)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .disabled(!onUserClock)
    }

    private var resultsView: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ForEach(1...2, id: \.self) { round in
                    Button { resultsRound = round } label: {
                        Text(round == 1 ? "首轮" : "次轮")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(resultsRound == round ? Theme.onAccent : Theme.muted)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(resultsRound == round ? Theme.mint : Theme.panel, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .deskColumn()
            ScrollView {
                LazyVStack(spacing: 7) {
                    ForEach((season.draftState?.picks ?? []).filter { $0.round == resultsRound }) { pick in
                        resultRow(pick)
                    }
                }
                .deskColumn()
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private func resultRow(_ pick: DraftPick) -> some View {
        let team = season.team(pick.teamID)
        let originalTeamID = pick.originalTeamID ?? pick.teamID
        let originalTeam = season.team(originalTeamID)
        let originalLabel = originalTeamID != pick.teamID
            ? "（原属 \(originalTeam?.name ?? "球队")）"
            : ""
        let player = pick.playerID.flatMap { id in season.players.first { $0.id == id } }
        let isUserPick = pick.teamID == season.userTeamID
        let row = HStack(spacing: 9) {
            Text("\(pick.overallPosition)")
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(isUserPick ? Theme.mint : Theme.muted)
                .frame(width: 25, alignment: .leading)
            if let team {
                TeamMark(team: team, size: 28, bare: true)
                    .environmentObject(assets)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(player.map { player in
                    let secondary = player.secondaryPosition.map { "/\($0.code)" } ?? ""
                    return "\(player.name) \(player.position.code)\(secondary)"
                } ?? (pick.passed ? "放弃选秀权" : "未选择"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                Text((team.map { "\($0.city) \($0.name)" } ?? "球队") + originalLabel)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            if let player {
                VStack(alignment: .trailing, spacing: 1) {
                    Text("\(player.rating)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.mint)
                    Text("综评")
                        .font(.system(size: 7, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
            }
            if pick.round == 2, let player {
                Text(player.teamID == 0 ? "自由球员" : (player.pendingContract == nil ? "待签约" : "已签约"))
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(player.teamID == 0 ? Theme.muted : Theme.gold)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(Theme.tab, in: Capsule())
            }
            if isUserPick {
                Text("我的选秀权")
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(Theme.mint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(Theme.active, in: Capsule())
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(isUserPick ? Theme.active.opacity(0.75) : Theme.panel, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(isUserPick ? Theme.accentBorder : Theme.line) }
        if isFinished, pick.round == 2, isUserPick, let player, player.teamID == season.userTeamID {
            Button {
                if player.pendingContract == nil { signingPlayerID = player.id }
            } label: {
                row
            }
            .buttonStyle(.plain)
        } else {
            row
        }
    }

    private func initials(_ name: String) -> String {
        let parts = name.split(whereSeparator: \.isWhitespace)
        return String(parts.prefix(2).compactMap(\.first))
    }
}

@MainActor
private struct DraftConfirmSheet: View {
    let player: Player
    let pick: DraftPick?
    let season: Season
    let onPass: () -> Void
    let onSelect: () -> Void

    private var salary: Int { pick.map(season.draftSalary(for:)) ?? 0 }
    private var years: String { pick?.round == 1 ? "4 年" : "0 年（原版未设置）" }

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 5) {
                Text(player.name)
                    .font(.system(size: 19, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                Text("\(player.position.code) · \(player.age) 岁 · \(player.nationality) · 潜力 \(PotentialGrade.label(for: player.potential))")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
            HStack(spacing: 0) {
                metric("综评", "\(player.rating)")
                metric("进攻", "\(player.offense)")
                metric("防守", "\(player.defense)")
                metric("类型", player.archetype)
            }
            .padding(10)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 13))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                attribute("传球", player.passing)
                attribute("篮板", player.rebounding)
                attribute("外线", player.perimeter)
                attribute("内线", player.interior)
                attribute("中投", player.midRange)
                attribute("体格", player.physique)
            }
            HStack(spacing: 6) {
                Image(systemName: "signature")
                    .foregroundStyle(Theme.mint)
                Text("新秀合同 · 第 \(pick?.overallPosition ?? 0) 顺位")
                    .foregroundStyle(Theme.muted)
                Spacer(minLength: 2)
                Text("\(money(salary)) × \(years)")
                    .foregroundStyle(Theme.ink)
                    .fontWeight(.heavy)
            }
            .font(.system(size: 10, weight: .semibold))
            .padding(11)
            .background(Theme.active, in: RoundedRectangle(cornerRadius: 12))
            HStack(spacing: 8) {
                Button(action: onPass) {
                    Text("放弃这个签")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
                }
                .buttonStyle(.plain)
                Button(action: onSelect) {
                    Text("用第 \(pick?.overallPosition ?? 0) 顺位选他")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(Theme.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16)
        .padding(.top, 24)
        .padding(.bottom, 18)
        .background {
            GeometryReader { proxy in
                Theme.background
                    .preference(key: DraftSheetHeightKey.self, value: proxy.size.height)
            }
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.system(size: 14, weight: .heavy)).foregroundStyle(Theme.ink)
            Text(title).font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private func attribute(_ title: String, _ value: Int) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.muted)
            Spacer()
            Text("\(value)").foregroundStyle(Theme.ink).fontWeight(.bold)
        }
        .font(.system(size: 10, weight: .medium))
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 9))
    }

    private func money(_ amount: Int) -> String {
        guard amount % 10_000 != 0 else { return "$\(amount / 10_000) 万" }
        return String(format: "$%.1f 万", Double(amount) / 10_000)
    }
}

private struct SecondRoundSigningSheet: View {
    let player: Player
    let season: Season
    let onSign: () async -> Bool
    let onRelease: () async -> Void
    let onClose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?
    @State private var measurements = SecondRoundSigningLayout()
    @State private var maximumSheetHeight: CGFloat = 0
    @State private var selectedDetent: PresentationDetent = .large

    private var minimumSalary: Int {
        SalaryRules.scaled(SalaryRules.minSalary, index: season.salaryIndex)
    }

    private var contentHeight: CGFloat {
        measurements.header + measurements.actions + 14 + 36
    }

    private var needsLargeDetent: Bool {
        maximumSheetHeight > 0 && contentHeight > maximumSheetHeight
    }

    private var sheetDetents: Set<PresentationDetent> {
        guard maximumSheetHeight > 0, contentHeight > 0, !needsLargeDetent else {
            return [.large]
        }
        return [.height(contentHeight), .large]
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("次轮新秀")
                                .font(.system(size: 10, weight: .heavy))
                                .tracking(1.2)
                                .foregroundStyle(Theme.mint)
                            Text(player.name)
                                .font(.system(size: 21, weight: .heavy))
                                .foregroundStyle(Theme.ink)
                        }
                        Spacer()
                        Text("\(player.rating)")
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(Theme.mint)
                    }
                    Text("\(player.position.code) · \(player.age) 岁 · 潜力 \(PotentialGrade.label(for: player.potential)) · \(player.nationality)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: SecondRoundSigningLayoutKey.self,
                            value: SecondRoundSigningLayout(header: proxy.size.height)
                        )
                    }
                }
                VStack(spacing: 8) {
                    Button {
                        Task {
                            if await onSign() {
                                onClose()
                                dismiss()
                            } else {
                                errorMessage = "签约会使球队名单超过 18 人，请先调整阵容后再签约。"
                            }
                        }
                    } label: {
                        VStack(spacing: 3) {
                            Text("签底薪合同")
                                .font(.system(size: 13, weight: .heavy))
                            Text("\(money(minimumSalary)) × 2 年")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(Theme.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Theme.mint, in: RoundedRectangle(cornerRadius: 13))
                    }
                    .buttonStyle(.plain)
                    Button {
                        Task {
                            await onRelease()
                            onClose()
                            dismiss()
                        }
                    } label: {
                        Text("不签约，进入自由市场")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 43)
                            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    Button("稍后决定") {
                        onClose()
                        dismiss()
                    }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 34)
                }
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: SecondRoundSigningLayoutKey.self,
                            value: SecondRoundSigningLayout(actions: proxy.size.height)
                        )
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.background.ignoresSafeArea())
            .onAppear {
                updateSheetGeometry(size: geometry.size.height)
            }
            .onChange(of: geometry.size.height) { height in
                updateSheetGeometry(size: height)
            }
            .onPreferenceChange(SecondRoundSigningLayoutKey.self) { value in
                measurements = value
                updateSelectedDetent()
            }
        }
        .presentationDetents(sheetDetents, selection: $selectedDetent)
        .presentationDragIndicator(.visible)
        .alert("暂时无法签约", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("确定", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func updateSheetGeometry(size: CGFloat) {
        maximumSheetHeight = max(maximumSheetHeight, size)
        updateSelectedDetent()
    }

    private func updateSelectedDetent() {
        guard maximumSheetHeight > 0, contentHeight > 0 else { return }
        selectedDetent = needsLargeDetent ? .large : .height(contentHeight)
    }

    private func money(_ amount: Int) -> String {
        guard amount % 10_000 != 0 else { return "$\(amount / 10_000) 万" }
        return String(format: "$%.1f 万", Double(amount) / 10_000)
    }
}

private struct SecondRoundSigningLayout: Equatable {
    var header: CGFloat = 0
    var actions: CGFloat = 0
}

private struct SecondRoundSigningLayoutKey: PreferenceKey {
    static var defaultValue = SecondRoundSigningLayout()

    static func reduce(value: inout SecondRoundSigningLayout, nextValue: () -> SecondRoundSigningLayout) {
        let next = nextValue()
        if next.header > 0 { value.header = next.header }
        if next.actions > 0 { value.actions = next.actions }
    }
}
