import BMCore
import SwiftUI

@MainActor
struct LiveReplaySheet: View {
    let season: Season
    let team: Team
    let result: GameResult
    let startLive: Bool
    var initialProgress: Double? = nil
    var initialShowStats: Bool = false
    var initialHighlightOnly: Bool = false
    var onOpenFullResult: ((GameResult) -> Void)? = nil

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss

    @State private var visibleCount: Int = 1
    @State private var isPlaying: Bool = false
    @State private var speed: PlaybackSpeed = .x2
    @State private var selectedPeriod: Int? = nil
    @State private var highlightOnly: Bool = false
    @State private var showStatsTab: Bool = false
    @State private var statsShowAway: Bool = false
    @State private var inspectedPlayerID: Int? = nil
    @State private var seekRevision = 0

    enum PlaybackSpeed: Double, CaseIterable, Identifiable {
        case x1 = 1
        case x2 = 2
        case x4 = 4
        case x8 = 8

        var id: Double { rawValue }
        var label: String { "\(Int(rawValue))×" }
        var intervalNanoseconds: UInt64 {
            switch self {
            case .x1: return 920_000_000
            case .x2: return 460_000_000
            case .x4: return 220_000_000
            case .x8: return 95_000_000
            }
        }
    }

    private var events: [PlayByPlayEvent] { result.playByPlay }
    private var totalEvents: Int { events.count }
    private var isFinished: Bool { totalEvents == 0 || visibleCount >= totalEvents }

    private var homeTeam: Team? { season.team(result.home.teamID) }
    private var awayTeam: Team? { season.team(result.away.teamID) }

    private var currentEvent: PlayByPlayEvent? {
        guard !events.isEmpty else { return nil }
        let idx = max(0, min(visibleCount - 1, events.count - 1))
        return events[idx]
    }

    private var liveHomeScore: Int {
        currentEvent?.homeScore ?? result.home.points
    }

    private var liveAwayScore: Int {
        currentEvent?.awayScore ?? result.away.points
    }

    private var livePeriod: Int {
        currentEvent?.period ?? result.home.periods.count
    }

    private var liveClock: String {
        currentEvent?.clockText ?? "00:00"
    }

    private var isClutch: Bool {
        guard let ev = currentEvent else { return false }
        return ev.period >= 4 && ev.clockSeconds <= 120 && abs(ev.homeScore - ev.awayScore) <= 5 && !isFinished
    }

    private var periodCount: Int {
        max(4, result.home.periods.count)
    }

    private var liveSnapshot: LiveStatsSnapshot {
        result.liveStats(upTo: visibleCount)
    }

    private var displayedEvents: [PlayByPlayEvent] {
        guard !events.isEmpty else { return [] }
        let prefix = events.prefix(max(0, min(visibleCount, events.count)))
        let filtered = prefix.filter { ev in
            if let selectedPeriod, ev.period != selectedPeriod { return false }
            if highlightOnly && !ev.isHighlight && ev.kind != .periodStart && ev.kind != .periodEnd {
                return false
            }
            return true
        }
        return Array(filtered.reversed())
    }

    private func leave() {
        isPlaying = false
        dismiss()
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if events.isEmpty {
                legacyFallbackView
            } else if let home = homeTeam, let away = awayTeam {
                VStack(spacing: 0) {
                    topBar
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 8)

                    GeometryReader { geo in
                        let pinHeader = geo.size.height >= 520
                        let snap = liveSnapshot
                        let header = VStack(spacing: 10) {
                            scoreboardCard(home: home, away: away, snap: snap)
                            if !showStatsTab {
                                controlBar
                                filterBar
                                feedMetaRow
                            }
                        }
                        VStack(spacing: 10) {
                            if pinHeader { header }
                            ScrollView {
                                VStack(spacing: 10) {
                                    if !pinHeader { header }
                                    if showStatsTab {
                                        liveStatsSection(home: home, away: away, snap: snap)
                                    } else {
                                        playFeedList(home: home, away: away)
                                    }
                                }
                                .padding(.bottom, 22)
                            }
                            .id(seekRevision)
                            .scrollIndicators(.hidden)
                        }
                        .padding(.horizontal, 16)
                        .frame(maxWidth: 540)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .swipeBackToDismiss(leave)
        .onAppear {
            if let initialProgress, totalEvents > 0 {
                visibleCount = max(1, min(totalEvents, Int((Double(totalEvents) * initialProgress).rounded())))
                isPlaying = false
            } else if startLive {
                visibleCount = min(1, totalEvents)
                isPlaying = totalEvents > 1
            } else {
                visibleCount = totalEvents
                isPlaying = false
            }
            showStatsTab = initialShowStats
            highlightOnly = initialHighlightOnly
        }
        .task(id: "\(isPlaying)-\(speed.rawValue)") {
            guard isPlaying else { return }
            while isPlaying && visibleCount < totalEvents {
                try? await Task.sleep(nanoseconds: speed.intervalNanoseconds)
                guard isPlaying, !Task.isCancelled else { return }
                if visibleCount < totalEvents { visibleCount += 1 }
                if visibleCount >= totalEvents {
                    isPlaying = false
                }
            }
        }
        .sheet(item: Binding(
            get: { inspectedPlayerID.map { LivePlayerInspect(id: $0) } },
            set: { inspectedPlayerID = $0?.id }
        )) { item in
            PlayerDetailSheet(playerID: item.id, season: season, team: team)
                .environmentObject(assets)
                .environmentObject(avatars)
                .environmentObject(themeStore)
                .environmentObject(game)
        }
        .accessibilityIdentifier("live-replay-\(themeStore.revision)")
    }

    private struct LivePlayerInspect: Identifiable { let id: Int }

    private var topBar: some View {
        ZStack {
            Text(startLive && !isFinished ? "文字直播" : "逐回合回放")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(Theme.ink)

            HStack {
                DeskBackButton(action: leave)

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        showStatsTab.toggle()
                    }
                } label: {
                    Text(showStatsTab ? "文字流" : "实时数据")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Theme.active, in: Capsule())
                        .overlay { Capsule().strokeBorder(Theme.mint.opacity(0.30)) }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func scoreboardCard(home: Team, away: Team, snap: LiveStatsSnapshot) -> some View {
        let sideColors = Theme.sideColors(left: home, right: away, userTeamID: team.id)
        let roundText = season.postseasonRoundLabel(for: result.fixture) ?? "常规赛"

        return VStack(spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Circle()
                        .fill(isFinished ? Theme.muted : Theme.mint)
                        .frame(width: 6, height: 6)
                    Text(isFinished ? "FINAL · 终场" : "\(currentEvent?.periodLabel ?? "Q1") · \(liveClock)")
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundStyle(isFinished ? Theme.muted : Theme.mint)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background((isFinished ? Theme.chip : Theme.active), in: Capsule())
                .frame(width: 100, alignment: .leading)

                Spacer()

                Text("\(roundText) · \(home.city)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)

                Spacer()

                Group {
                    if isClutch {
                        Text("关键时刻")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.gold)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Theme.gold.opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
                    } else {
                        Text("\(visibleCount)/\(totalEvents)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .frame(width: 60, alignment: .trailing)
            }
            .lineLimit(1)
            .frame(height: 21)

            HStack(spacing: 6) {
                teamColumn(home, record: season.records[home.id], warm: false)
                VStack(spacing: 5) {
                    HStack(spacing: 5) {
                        Text("\(liveHomeScore)")
                            .foregroundStyle(liveHomeScore >= liveAwayScore ? sideColors.0 : Theme.ink)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        Text(":")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(Theme.muted.opacity(0.6))
                        Text("\(liveAwayScore)")
                            .foregroundStyle(liveAwayScore > liveHomeScore ? sideColors.1 : Theme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .frame(height: 42)

                    HStack(spacing: 2) {
                        ForEach(0..<min(4, periodCount), id: \.self) { idx in
                            let hVal = idx < snap.homePeriods.count ? snap.homePeriods[idx] : 0
                            let aVal = idx < snap.awayPeriods.count ? snap.awayPeriods[idx] : 0
                            let isCur = !isFinished && livePeriod == idx + 1
                            let reached = livePeriod >= idx + 1
                            VStack(spacing: 1) {
                                Text("Q\(idx + 1)")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(isCur ? Theme.mint : Theme.muted.opacity(0.75))
                                Text(reached ? "\(hVal):\(aVal)" : "-:-")
                                    .font(.system(size: 9.5, weight: isCur ? .heavy : .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(isCur ? Theme.mint : Theme.muted)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        if periodCount > 4 {
                            let hOT = snap.homePeriods.dropFirst(4).reduce(0, +)
                            let aOT = snap.awayPeriods.dropFirst(4).reduce(0, +)
                            VStack(spacing: 1) {
                                Text("OT")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(livePeriod > 4 ? Theme.gold : Theme.muted)
                                Text(livePeriod > 4 ? "\(hOT):\(aOT)" : "-:-")
                                    .font(.system(size: 9.5, weight: .heavy))
                                    .monospacedDigit()
                                    .foregroundStyle(livePeriod > 4 ? Theme.gold : Theme.muted)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .frame(height: 25)
                }
                .frame(maxWidth: .infinity)
                teamColumn(away, record: season.records[away.id], warm: true)
            }
            .padding(.vertical, 2)

            VStack(spacing: 5) {
                LeadChartView(
                    events: Array(events.prefix(max(1, visibleCount))),
                    totalCount: max(1, totalEvents),
                    homeCode: home.code,
                    awayCode: away.code,
                    homeColor: sideColors.0,
                    awayColor: sideColors.1
                )
                .frame(height: 58)

                progressScrubber
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Theme.background.opacity(0.45), in: RoundedRectangle(cornerRadius: 11))
        }
        .padding(12)
        .background {
            ZStack {
                LinearGradient(colors: [Theme.green, Theme.panel], startPoint: .topLeading, endPoint: .bottomTrailing)
                CourtBackdrop()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 19, style: .continuous)
                .strokeBorder(Theme.accentBorder)
        }
    }

    private func teamColumn(_ t: Team, record: TeamRecord?, warm: Bool) -> some View {
        VStack(spacing: 3) {
            TeamMark(team: t, warm: warm, size: 36, bare: true)
            Text(t.name)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if let record {
                Text("\(record.wins)胜\(record.losses)负")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
        }
        .frame(width: 64)
    }

    private var progressScrubber: some View {
        let fraction = totalEvents > 1 ? CGFloat(visibleCount - 1) / CGFloat(totalEvents - 1) : 1
        return VStack(spacing: 4) {
            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let x = max(6, min(width - 6, width * fraction))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Theme.line)
                        .frame(height: 4)
                    Capsule()
                        .fill(Theme.mint)
                        .frame(width: max(4, x), height: 4)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 12, height: 12)
                        .overlay {
                            Circle().strokeBorder(Theme.mint, lineWidth: 2.5)
                        }
                        .shadow(color: Color.black.opacity(0.28), radius: 2, y: 1)
                        .position(x: x, y: geo.size.height / 2)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isPlaying = false
                            let pct = max(0, min(1, value.location.x / width))
                            let nextCount = 1 + Int((pct * CGFloat(max(0, totalEvents - 1))).rounded())
                            visibleCount = max(1, min(totalEvents, nextCount))
                        }
                )
            }
            .frame(height: 18)

            HStack {
                ForEach(1...min(4, periodCount), id: \.self) { q in
                    Text("Q\(q)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(livePeriod == q ? Theme.mint : Theme.muted.opacity(0.65))
                    if q < min(4, periodCount) { Spacer() }
                }
                if periodCount > 4 {
                    Spacer()
                    Text("OT")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(livePeriod > 4 ? Theme.gold : Theme.muted.opacity(0.65))
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private var controlBar: some View {
        HStack(spacing: 8) {
            Button {
                if isFinished {
                    seek(to: 1)
                    isPlaying = true
                } else {
                    isPlaying.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: isFinished ? "arrow.counterclockwise" : (isPlaying ? "pause.fill" : "play.fill"))
                        .font(.system(size: 11, weight: .bold))
                    Text(isFinished ? "重播" : (isPlaying ? "暂停" : "播放"))
                        .font(.system(size: 12, weight: .heavy))
                }
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(Theme.mint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)

            HStack(spacing: 2) {
                ForEach(PlaybackSpeed.allCases) { item in
                    Button {
                        speed = item
                    } label: {
                        Text(item.label)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(speed == item ? Theme.onAccent : Theme.muted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                speed == item ? Theme.mint : Color.clear,
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Theme.chip, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            Spacer(minLength: 4)

            Button {
                isPlaying = false
                if isFinished, let onOpenFullResult {
                    dismiss()
                    onOpenFullResult(result)
                } else {
                    seek(to: totalEvents)
                }
            } label: {
                Text(isFinished && onOpenFullResult != nil ? "赛后报告 ›" : "跳至终场 ›")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Theme.chip, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private var filterBar: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    periodTab(label: "全部", period: nil)
                    ForEach(1...periodCount, id: \.self) { p in
                        periodTab(label: p <= 4 ? "Q\(p)" : "OT\(p - 4)", period: p)
                    }
                }
            }

            Spacer(minLength: 8)

            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    highlightOnly.toggle()
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .bold))
                    Text("仅看精彩")
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(highlightOnly ? Theme.gold : Theme.muted)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(highlightOnly ? Theme.gold.opacity(0.18) : Theme.chip, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(highlightOnly ? Theme.gold.opacity(0.45) : Color.clear)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 5)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.line).frame(height: 1)
        }
    }

    private func periodTab(label: String, period: Int?) -> some View {
        let active = selectedPeriod == period
        return Button {
            selectedPeriod = period
        } label: {
            VStack(spacing: 5) {
                Text(label)
                    .font(.system(size: 12.5, weight: active ? .heavy : .semibold))
                    .foregroundStyle(active ? Theme.mint : Theme.muted)
                Rectangle()
                    .fill(active ? Theme.mint : Color.clear)
                    .frame(height: 2)
                    .clipShape(Capsule())
            }
        }
        .buttonStyle(.plain)
    }

    private func seek(to count: Int) {
        isPlaying = false
        visibleCount = count
        selectedPeriod = nil
        seekRevision += 1
    }

    private var feedMetaRow: some View {
        HStack {
            let periodDesc = selectedPeriod.map { $0 <= 4 ? "第 \($0) 节" : "第 \($0 - 4) 加时" } ?? "全场"
            Text("\(periodDesc) · 已播 \(visibleCount) / \(totalEvents) 回合")
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.muted)
            Spacer()
            if livePeriod < periodCount && !isFinished {
                Button {
                    if let count = result.nextPeriodVisibleCount(after: visibleCount) {
                        seek(to: count)
                    }
                } label: {
                    Label("模拟到下一节", systemImage: "forward.end.fill")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .foregroundStyle(Theme.mint)
                        .background(Theme.active, in: RoundedRectangle(cornerRadius: 10))
                        .frame(height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Text("点击或长按球员看详情")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(height: 44)
    }

    private func playFeedList(home: Team, away: Team) -> some View {
        let sideColors = Theme.sideColors(left: home, right: away, userTeamID: team.id)
        let rows = displayedEvents
        return LazyVStack(spacing: 0) {
            if rows.isEmpty {
                Text(highlightOnly ? "当前筛选下暂无精彩回合" : "暂无回合记录")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
            } else {
                ForEach(rows) { ev in
                    VStack(spacing: 0) {
                        if ev.kind == .periodStart || ev.kind == .periodEnd {
                            periodDividerRow(ev)
                        } else {
                            playRow(
                                ev,
                                isLatest: ev.id == rows.first?.id && !isFinished,
                                homeColor: sideColors.0,
                                awayColor: sideColors.1
                            )
                        }
                        if ev.id != rows.last?.id { Divider().background(Theme.line) }
                    }
                }
            }
        }
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Theme.line)
        }
    }

    private func periodDividerRow(_ ev: PlayByPlayEvent) -> some View {
        HStack(spacing: 8) {
            Text(ev.periodLabel)
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(Theme.mint)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Theme.active, in: RoundedRectangle(cornerRadius: 5))
            Text(ev.text)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(Theme.ink)
            Spacer()
            Text("\(ev.homeScore) : \(ev.awayScore)")
                .font(.system(size: 11.5, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Theme.chip.opacity(0.45))
    }

    private func playRow(_ ev: PlayByPlayEvent, isLatest: Bool, homeColor: Color, awayColor: Color) -> some View {
        let isHome = ev.teamID == result.home.teamID
        let barColor = isHome ? homeColor : awayColor
        return HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(barColor)
                .frame(width: 3, height: 32)

            Text(ev.clockText)
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(Theme.muted)
                .frame(width: 36, alignment: .leading)

            if let pid = ev.primaryPlayerID, let pname = ev.primaryPlayerName {
                PlayerThumb(playerID: pid, name: pname, width: 30, height: 34)
                    .environmentObject(assets)
                    .environmentObject(avatars)
            }

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 5) {
                    Text(ev.primaryPlayerName ?? "")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)

                    if let tag = ev.kind.shortTag {
                        Text(tag)
                            .font(.system(size: 9.5, weight: .heavy))
                            .foregroundStyle(barColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(barColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 5))
                    }

                    if ev.isLeadChange {
                        Text("反超")
                            .font(.system(size: 9.5, weight: .heavy))
                            .foregroundStyle(Theme.gold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Theme.gold.opacity(0.18), in: RoundedRectangle(cornerRadius: 5))
                    } else if ev.isHighlight && ev.kind != .madeThree && ev.kind != .steal && ev.kind != .block {
                        Text("高光")
                            .font(.system(size: 9.5, weight: .heavy))
                            .foregroundStyle(Theme.gold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Theme.gold.opacity(0.18), in: RoundedRectangle(cornerRadius: 5))
                    }
                }
                Text(ev.text)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            Text("\(ev.homeScore):\(ev.awayScore)")
                .font(.system(size: 11.5, weight: .heavy))
                .monospacedDigit()
                .fixedSize()
                .foregroundStyle(ev.pointsScored > 0 ? Theme.ink : Theme.muted)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(isLatest ? barColor.opacity(0.10) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            if let pid = ev.primaryPlayerID {
                inspectedPlayerID = pid
            }
        }
        .onLongPressGesture {
            if let pid = ev.primaryPlayerID {
                inspectedPlayerID = pid
            }
        }
    }

    private func liveStatsSection(home: Team, away: Team, snap: LiveStatsSnapshot) -> some View {
        let leaders = statsShowAway ? snap.awayPlayers : snap.homePlayers
        let players = isFinished ? leaders : leaders.sorted { $0.playerID < $1.playerID }

        return VStack(spacing: 10) {
            HStack(spacing: 4) {
                statsTeamButton(title: "\(home.name)（\(snap.homeTeam.score)）", selected: !statsShowAway) {
                    statsShowAway = false
                }
                statsTeamButton(title: "\(away.name)（\(snap.awayTeam.score)）", selected: statsShowAway) {
                    statsShowAway = true
                }
            }
            .padding(3)
            .background(Theme.chip, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack(spacing: 7) {
                statMiniTile(
                    label: "投篮",
                    top: String(format: "%.1f%%", snap.homeTeam.fgPercent),
                    bottom: String(format: "%.1f%%", snap.awayTeam.fgPercent)
                )
                statMiniTile(
                    label: "三分",
                    top: String(format: "%.1f%%", snap.homeTeam.threePercent),
                    bottom: String(format: "%.1f%%", snap.awayTeam.threePercent)
                )
                statMiniTile(
                    label: "篮板",
                    top: "\(snap.homeTeam.rebounds)",
                    bottom: "\(snap.awayTeam.rebounds)"
                )
                statMiniTile(
                    label: "失误",
                    top: "\(snap.homeTeam.turnovers)",
                    bottom: "\(snap.awayTeam.turnovers)"
                )
            }

            HStack {
                Text("球员（截至当前回合累计）")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                Spacer()
                HStack(spacing: 14) {
                    Text("分").frame(width: 24, alignment: .trailing)
                    Text("板").frame(width: 22, alignment: .trailing)
                    Text("助").frame(width: 22, alignment: .trailing)
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 6)

            LazyVStack(spacing: 0) {
                ForEach(Array(players.enumerated()), id: \.element.id) { idx, p in
                    HStack(spacing: 8) {
                        PlayerThumb(playerID: p.playerID, name: p.name, width: 32, height: 36)
                            .environmentObject(assets)
                            .environmentObject(avatars)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name)
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                            Text("投篮 \(p.fgMade)-\(p.fgAttempted) · 三分 \(p.threeMade)-\(p.threeAttempted) · 罚球 \(p.ftMade)-\(p.ftAttempted)")
                                .font(.system(size: 10.5))
                                .monospacedDigit()
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        HStack(spacing: 14) {
                            Text("\(p.points)")
                                .font(.system(size: 13.5, weight: .heavy))
                                .foregroundStyle(Theme.mint)
                                .frame(width: 24, alignment: .trailing)
                            Text("\(p.rebounds)")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 22, alignment: .trailing)
                            Text("\(p.assists)")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 22, alignment: .trailing)
                        }
                        .monospacedDigit()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .contentShape(Rectangle())
                    .onTapGesture { inspectedPlayerID = p.playerID }
                    .onLongPressGesture { inspectedPlayerID = p.playerID }

                    if idx < players.count - 1 {
                        Divider().background(Theme.line)
                    }
                }
            }
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Theme.line)
            }

            Text("数据随直播回合实时累加，不会剧透终场结果")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Theme.active.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func statsTeamButton(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(selected ? Theme.onAccent : Theme.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(selected ? Theme.mint : Color.clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func statMiniTile(label: String, top: String, bottom: String) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
            Text(top)
                .font(.system(size: 12.5, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(Theme.mint)
            Text(bottom)
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.line)
        }
    }

    private var legacyFallbackView: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Text("本场比赛为旧存档或非本队常规赛，未记录逐回合文字日志。")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                if let home = homeTeam, let away = awayTeam {
                    HStack(spacing: 16) {
                        TeamTile(team: home)
                        Text("\(result.home.points) : \(result.away.points)")
                            .font(.system(size: 30, weight: .heavy))
                            .monospacedDigit()
                        TeamTile(team: away, warm: true)
                    }
                }
            }
            .padding(24)
            .navigationTitle("逐回合回放")
            .toolbar { Button("完成") { dismiss() } }
        }
    }
}

private struct LeadChartView: View {
    let events: [PlayByPlayEvent]
    let totalCount: Int
    let homeCode: String
    let awayCode: String
    let homeColor: Color
    let awayColor: Color

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let mid = h / 2
            let maxLead = max(8, events.map { abs($0.scoreDiff) }.max() ?? 8)
            let maxPos = events.map { max(0, $0.scoreDiff) }.max() ?? 0
            let maxNeg = events.map { max(0, -$0.scoreDiff) }.max() ?? 0

            // Quarter gridlines
            for frac in [0.25, 0.5, 0.75] {
                let x = 6 + (w - 12) * frac
                var p = Path()
                p.move(to: CGPoint(x: x, y: 4))
                p.addLine(to: CGPoint(x: x, y: h - 4))
                context.stroke(p, with: .color(Theme.line), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }

            // Zero line
            var zeroPath = Path()
            zeroPath.move(to: CGPoint(x: 6, y: mid))
            zeroPath.addLine(to: CGPoint(x: w - 6, y: mid))
            context.stroke(zeroPath, with: .color(Theme.muted.opacity(0.32)), lineWidth: 1)

            let denom = CGFloat(max(1, totalCount - 1))
            let usableW = w - 12
            let strideStep = max(1, totalCount / 128)
            var pts: [CGPoint] = []
            for idx in stride(from: 0, to: events.count, by: strideStep) {
                let ev = events[idx]
                let x = 6 + usableW * (CGFloat(idx) / denom)
                let y = mid - (CGFloat(ev.scoreDiff) / CGFloat(maxLead)) * (mid - 7)
                pts.append(CGPoint(x: x, y: y))
            }
            if let last = events.last {
                let x = 6 + usableW * (CGFloat(events.count - 1) / denom)
                let y = mid - (CGFloat(last.scoreDiff) / CGFloat(maxLead)) * (mid - 7)
                let tip = CGPoint(x: x, y: y)
                if pts.last != tip {
                    pts.append(tip)
                }
            }

            if pts.count >= 2 {
                var line = Path()
                line.move(to: pts[0])
                for pt in pts.dropFirst() { line.addLine(to: pt) }

                var area = line
                area.addLine(to: CGPoint(x: pts.last!.x, y: mid))
                area.addLine(to: CGPoint(x: pts[0].x, y: mid))
                area.closeSubpath()

                context.drawLayer { layer in
                    layer.clip(to: Path(CGRect(x: 0, y: 0, width: w, height: mid)))
                    layer.fill(area, with: .color(homeColor.opacity(0.24)))
                    layer.stroke(line, with: .color(homeColor), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                context.drawLayer { layer in
                    layer.clip(to: Path(CGRect(x: 0, y: mid, width: w, height: h - mid)))
                    layer.fill(area, with: .color(awayColor.opacity(0.24)))
                    layer.stroke(line, with: .color(awayColor), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }

                if let tip = pts.last {
                    let dotColor = (events.last?.scoreDiff ?? 0) >= 0 ? homeColor : awayColor
                    let rect = CGRect(x: tip.x - 3.5, y: tip.y - 3.5, width: 7, height: 7)
                    context.fill(Path(ellipseIn: rect), with: .color(dotColor))
                }
            }

            // Peak lead labels
            if maxPos > 0 {
                let txt = Text("\(homeCode) +\(maxPos)").font(.system(size: 8.5, weight: .bold)).foregroundColor(homeColor)
                context.draw(txt, at: CGPoint(x: 8, y: 4), anchor: .topLeading)
            }
            if maxNeg > 0 {
                let txt = Text("\(awayCode) +\(maxNeg)").font(.system(size: 8.5, weight: .bold)).foregroundColor(awayColor)
                context.draw(txt, at: CGPoint(x: 8, y: h - 4), anchor: .bottomLeading)
            }
        }
    }
}
