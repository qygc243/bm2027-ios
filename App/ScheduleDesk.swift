import BMCore
import SwiftUI

@MainActor
struct ScheduleDesk: View {
    let season: Season
    let team: Team
    @ObservedObject var game: GameController
    @State private var pickingDay = false
    @State private var showCalendar = false
    @State private var showNews = false
    @State private var showSeasonSummary = false
    @State private var scoutingFixture: Fixture?
    @State private var pendingScoutingResult: GameResult?
    @State private var confirmSummer = false
    @State private var showSummer = false
    @State private var skipRemainingGames = false

    private var officeDate: Date {
        if season.phase == .complete, let game = season.upcomingSummer.games.last {
            return game.result.fixture.date
        }
        return season.currentDate
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DeskHeader(overline: team.code + " / 经理办公室", title: team.name,
                       subtitle: "\(seasonYearLabel(season)) \(isRenewalWindow ? "续约窗口" : season.phaseTitle) · " + seasonDateLabel(officeDate),
                       control: "赛季日历", icon: "calendar") { showCalendar = true }
            if let report = season.seasonTransitionReport, season.phase != .regularSeason {
                NavigationLink {
                    SeasonTransitionDesk(
                        season: season,
                        archives: game.archives,
                        team: team,
                        initialYear: season.leagueCalendar.startYear
                    )
                    .environmentObject(game)
                    .deskNavigationBar()
                } label: {
                    offseasonRow(
                        title: "退役与成长",
                        detail: "\(report.retirees.count) 名球员退役 · 本队 \(report.userTeamRatingChanges.filter { $0.delta > 0 }.count) 人综评上升",
                        symbol: "arrow.up.forward.circle.fill",
                        accent: Theme.mint
                    )
                }
                .buttonStyle(.plain)
                if report.userCoachRetired && season.coach(of: team.id) == nil {
                    Button {
                        Task { await game.openFreeAgency() }
                    } label: {
                        offseasonRow(
                            title: "主教练已退休",
                            detail: season.day >= season.leagueCalendar.freeAgencyDay
                                ? "前往自由市场手动聘任新教练"
                                : "7 月 1 日起可前往自由市场手动聘任",
                            symbol: "person.crop.rectangle.badge.plus",
                            accent: Theme.gold
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(game.busy || season.day < season.leagueCalendar.freeAgencyDay)
                }
            }
            if isLotteryStopWindow {
                lotteryStopCard
            } else if isDraftWindow && !draftFinished {
                draftStopCard
            } else if isRenewalWindow {
                renewalStopCard
            } else if isFreeAgencyWindow {
                if season.phase == .freeAgency { freeAgencyStopCard }
                summerEntry
            }
            if season.phase == .playIn, case .directlyQualified(let seed) = season.userPostseasonStatus {
                postseasonStatusCard(title: "附加赛", detail: "你的球队\(team.conference == .east ? "东部" : "西部")第 \(seed)，直接进季后赛",
                                     symbol: "checkmark.seal.fill", accent: Theme.win)
                advanceControls
                if let keyDate = nextPostseasonKeyDate { postseasonMilestoneCard(keyDate) }
            } else if let next = season.nextFixture, let opponent = season.team(next.opponent(of: team.id)) {
                matchup(next: next, opponent: opponent)
                HStack(spacing: 10) {
                    DeskButton("模拟下一场", icon: "play.fill", primary: true) {
                        Task { await game.simulate(through: next.day) }
                    }
                    DeskButton("临场执教", icon: "sportscourt.fill") {
                        game.showCourtside = true
                    }
                    .accessibilityIdentifier("coach-open")
                }
                .disabled(game.busy)
                advanceControls
                if season.phase == .regularSeason, let milestone = season.nextMilestone {
                    milestoneCard(milestone)
                } else if let keyDate = nextPostseasonKeyDate {
                    postseasonMilestoneCard(keyDate)
                }
            } else {
                if season.phase == .complete {
                    summerExit
                } else if isRenewalWindow || isFreeAgencyWindow {
                    advanceControls
                } else {
                    noGameStatus
                    if season.day < season.leagueCalendar.renewalsDay {
                        advanceControls
                    }
                }
            }
            if isDraftWindow {
                draftNewsSection
            } else if isRenewalWindow {
                offseasonNewsSection
            } else {
                if season.lotteryResult != nil && season.day < season.leagueCalendar.renewalsDay {
                    lotteryResultNews
                }
                newsSection
            }
        }
        .sheet(isPresented: $showCalendar) {
            SeasonCalendarSheet(season: season, teamID: team.id)
        }
        .sheet(isPresented: $showNews) {
            AllNewsSheet(season: season, team: team)
        }
        .sheet(isPresented: $showSeasonSummary) {
            NavigationStack {
                SeasonSummaryDesk(season: season, archives: game.archives, team: team)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("关闭") { showSeasonSummary = false }
                        }
                    }
            }
            .environmentObject(game)
        }
        .sheet(isPresented: $pickingDay) {
            AdvancePickerSheet(season: season, teamID: team.id) { target, label in
                Task { await game.advance(through: target, label: label) }
            }
        }
        .sheet(item: $scoutingFixture, onDismiss: {
            if let result = pendingScoutingResult {
                pendingScoutingResult = nil
                game.selectedResult = result
            }
        }) { fixture in
            if let scouting = OpponentScouting.make(season: season, userTeamID: team.id, fixture: fixture) {
                OpponentSheet(scouting: scouting, season: season, game: game) { result in
                    pendingScoutingResult = result
                    scoutingFixture = nil
                }
            }
        }
    }

    private var advanceControls: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
        let postseason = season.day > season.lastDay && season.day < season.leagueCalendar.renewalsDay
        return VStack(spacing: 8) {
            LazyVGrid(columns: columns, spacing: 8) {
                if isDraftWindow && draftFinished {
                    quickAdvanceButton(title: "一天", span: .day)
                    Button {
                        Task { await game.openDraft() }
                    } label: {
                        quickAdvanceTile(title: "选秀结果", subtitle: "查看两轮名单")
                    }
                    .buttonStyle(.plain)
                    quickAdvanceButton(title: "自由市场", span: .freeAgency)
                } else if isDraftWindow {
                    Button {
                        Task { await game.advance(through: season.day, label: "到我的签") }
                    } label: {
                        quickAdvanceTile(title: "到我的签", subtitle: "处理前序选秀权", highlighted: true)
                    }
                    .buttonStyle(.plain)
                    Button {
                        Task { await game.advance(through: season.day, label: "本轮") }
                    } label: {
                        quickAdvanceTile(title: "本轮", subtitle: "逐签推进")
                    }
                    .buttonStyle(.plain)
                    quickAdvanceButton(title: "自由市场", span: .freeAgency)
                } else if isRenewalWindow {
                    quickAdvanceButton(title: "一天", span: .day)
                    quickAdvanceButton(title: "选秀", span: .draft)
                    quickAdvanceButton(title: "自由市场", span: .freeAgency)
                } else if isFreeAgencyWindow {
                    quickAdvanceButton(title: "一天", span: .day)
                    quickAdvanceButton(title: "一周", span: .week)
                    Button {
                        Task { await game.startNextSeason() }
                    } label: {
                        quickAdvanceTile(title: "新赛季", subtitle: "完成休赛期", highlighted: true)
                    }
                    .buttonStyle(.plain)
                } else if postseason {
                    quickAdvanceButton(title: "一天", span: .day)
                    quickAdvanceButton(title: "本轮", span: .playoffRound)
                    quickAdvanceButton(title: "季后赛", span: .postseason)
                } else {
                    quickAdvanceButton(title: "一天", span: .day)
                    quickAdvanceButton(title: "一周", span: .week)
                    quickAdvanceButton(title: "一月", span: .month)
                }
                Button {
                    pickingDay = true
                } label: {
                    quickAdvanceTile(title: "模拟到…", subtitle: "在日历上选", highlighted: true)
                }
                .buttonStyle(.plain)
                .disabled(game.busy || season.day >= season.yearLastDay || season.phase == .complete)
            }
        }
        .disabled(game.busy)
    }

    private var isRenewalWindow: Bool {
        season.day >= season.leagueCalendar.renewalsDay
            && season.day < season.leagueCalendar.freeAgencyDay
    }

    private var isFreeAgencyWindow: Bool {
        season.phase == .freeAgency || season.phase == .complete
    }

    private var summerEntry: some View {
        let report = season.upcomingSummer
        let count = report.games.count
        let finished = count >= SummerLeagueReport.gameCount
        return Button {
            if season.phase == .complete { showSummer = true } else { confirmSummer = true }
        } label: {
            offseasonRow(
                title: finished ? "夏联战报" : (count == 0 ? "夏季联赛" : "继续夏季联赛"),
                detail: count == 0 ? "7 月 10 日开赛 · 三场培养机会 · 可跳过"
                    : "已打 \(count) 场 · \(report.wins) 胜 · 技能提升 \(report.gains) 点",
                symbol: "sun.max.fill", accent: Theme.gold
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("summer-entry")
        .disabled(game.busy)
        .alert("结束自由市场，前往夏季联赛？", isPresented: $confirmSummer) {
            Button("取消", role: .cancel) {}
            Button("推进到夏联") {
                Task {
                    await game.advanceToSummerLeague()
                    if game.season?.phase == .complete && !game.showFreeAgencyReport && game.summary == nil {
                        showSummer = true
                    }
                }
            }
        } message: {
            Text("将模拟剩余市场日，之后不能再交易或签约。若中途收到报价或市场报告，请先处理，再从首页进入夏联。")
        }
        .fullScreenCover(isPresented: $showSummer) {
            SummerLeagueDesk(initialSeason: season, team: team, reviewOnly: false)
        }
    }

    private var summerExit: some View {
        DeskButton("开启新赛季", icon: "arrow.right", primary: true) {
            if !season.upcomingSummer.games.isEmpty && season.nextSummerFixture != nil {
                skipRemainingGames = true
            } else {
                Task { await game.startNextSeason() }
            }
        }
        .disabled(game.busy)
        .alert("跳过剩余夏联比赛？", isPresented: $skipRemainingGames) {
            Button("取消", role: .cancel) {}
            Button("跳过并换季") { Task { await game.startNextSeason() } }
        } message: {
            Text("已获得的成长和战报会保留。开启新赛季后，不能补打剩余场次。")
        }
    }

    private var isLotteryStopWindow: Bool {
        season.day >= season.leagueCalendar.lotteryDay
            && season.day < season.leagueCalendar.renewalsDay
            && season.lotteryResult == nil
    }

    private var isDraftWindow: Bool {
        season.day >= season.leagueCalendar.draftRound1Day
            && season.day < season.leagueCalendar.freeAgencyDay
    }

    private var draftFinished: Bool {
        season.draftState?.finished == true || season.day > season.leagueCalendar.draftRound2Day
    }

    private var draftStopCard: some View {
        let firstRoundDone = season.day == season.leagueCalendar.draftRound1Day
            && season.draftState?.completedRounds.contains(1) == true
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("OFFSEASON")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(Theme.mint)
                Spacer()
                Text("6/24 — 6/25")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.muted)
            }
            Text(firstRoundDone ? "首轮已完成" : (season.day == season.leagueCalendar.draftRound2Day ? "选秀次轮" : "选秀首轮"))
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(Theme.ink)
            Text("轮到你时可以选人、交易或放弃签位。首轮结束后，未使用的次轮签仍可交易。")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 0) {
                renewalStep("续约", day: season.leagueCalendar.renewalsDay)
                renewalStep("选秀", day: season.leagueCalendar.draftRound1Day)
                renewalStep("自由市场", day: season.leagueCalendar.freeAgencyDay)
                renewalStep("新赛季", day: season.leagueCalendar.offseasonEndDay)
            }
            Button {
                Task {
                    if firstRoundDone {
                        await game.advance(through: season.day, label: "次轮")
                    } else {
                        await game.openDraft()
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    Text(firstRoundDone ? "进入次轮" : "前往选秀大会")
                    Image(systemName: "arrow.right")
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(game.busy)
            DraftTradeButton(season: season)
        }
        .padding(14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line) }
    }

    private var freeAgencyStopCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(season.day == season.leagueCalendar.freeAgencyDay ? "OFFSEASON / 竞价日" : "OFFSEASON / 自由市场")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(Theme.gold)
                Spacer()
                Text(seasonDateLabel(season.currentDate))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.muted)
            }
            Text(season.day == season.leagueCalendar.freeAgencyDay ? "自由市场竞价日" : "自由市场")
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(Theme.ink)
            Text(season.day == season.leagueCalendar.freeAgencyDay
                 ? "今天可提交一次球员或教练报价。推进到明天后，联盟将按接受概率完成签约。"
                 : "竞价结果已结算；你仍可与未签约球员或教练直接谈判，并管理阵容。")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 0) {
                renewalStep("竞价日", day: season.leagueCalendar.freeAgencyDay)
                renewalStep("新赛季", day: season.leagueCalendar.offseasonEndDay)
            }
            Button {
                Task { await game.openFreeAgency() }
            } label: {
                HStack(spacing: 7) {
                    Text("前往自由市场")
                    Image(systemName: "arrow.right")
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(game.busy)
            if season.freeAgencyReport != nil {
                Button {
                    game.openFreeAgencyReport()
                } label: {
                    offseasonRow(
                        title: "自由市场结果",
                        detail: "\(season.freeAgencyReport?.signings.count ?? 0) 笔联盟签约 · 查看竞价结果",
                        symbol: "chart.bar.fill",
                        accent: Theme.gold
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line) }
    }

    private var lotteryStopCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("选秀乐透")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(Theme.mint)
                Spacer()
                Text("5/12")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.muted)
            }
            Text("选秀乐透抽签")
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(Theme.ink)
            Text("查看 14 支乐透球队的状元签与前四顺位概率，或揭晓抽签结果。")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                game.openLottery()
            } label: {
                HStack(spacing: 7) {
                    Text("查看乐透抽签")
                    Image(systemName: "arrow.right")
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(game.busy)
        }
        .padding(14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
    }

    private var lotteryResultNews: some View {
        Button {
            game.openLottery()
        } label: {
            offseasonRow(
                title: "选秀乐透结果已公布",
                detail: season.draftNews.first(where: { $0.contains("乐透抽签完成") }) ?? "查看乐透抽签与前四顺位",
                symbol: "sparkles",
                accent: Theme.gold
            )
        }
        .buttonStyle(.plain)
    }

    private var draftNewsSection: some View {
        VStack(spacing: 8) {
            if !season.pendingSecondRoundPlayers.isEmpty {
                Button {
                    Task { await game.openDraft() }
                } label: {
                    offseasonRow(
                        title: "次轮新秀待签约",
                        detail: "\(season.pendingSecondRoundPlayers.count) 名次轮新秀等待你的决定",
                        symbol: "signature",
                        accent: Theme.gold
                    )
                }
                .buttonStyle(.plain)
            }
            Button {
                Task { await game.openDraft() }
            } label: {
                offseasonRow(
                    title: season.draftState?.finished == true ? "选秀结果" : "选秀顺位",
                    detail: season.draftState?.finished == true
                        ? "首轮与次轮选秀结果"
                        : season.draftState?.orderAnnounced == true
                            ? "首轮与次轮顺位已公布"
                            : "查看新秀名单与选秀顺位",
                    symbol: "list.number",
                    accent: Theme.mint
                )
            }
            .buttonStyle(.plain)
            Button { showNews = true } label: {
                offseasonRow(
                    title: "续约结果",
                    detail: season.renewalNews ?? "查看联盟续约动态",
                    symbol: "arrow.left.arrow.right",
                    accent: Theme.gold
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var renewalStopCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("OFFSEASON")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(Theme.mint)
                Spacer()
                Text("6/22 — 6/30")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.muted)
            }
            Text("续约")
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(Theme.ink)
            Text("\(season.userRenewalAssets.filter { $0.kind == .player }.count) 名球员合同到期 · 6 月 30 日前谈妥，未续约球员将在 7 月 1 日进入自由市场。")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 0) {
                renewalStep("续约", day: season.leagueCalendar.renewalsDay)
                renewalStep("选秀", day: season.leagueCalendar.draftRound1Day)
                renewalStep("自由市场", day: season.leagueCalendar.freeAgencyDay)
                renewalStep("新赛季", day: season.leagueCalendar.offseasonEndDay)
            }
            Button {
                game.showRenewals = true
            } label: {
                HStack(spacing: 7) {
                    Text("前往续约")
                    Image(systemName: "arrow.right")
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(game.busy)
        }
        .padding(14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line) }
    }

    private func renewalStep(_ title: String, day: Int) -> some View {
        let nextDate = [
            season.leagueCalendar.draftRound1Day,
            season.leagueCalendar.freeAgencyDay,
            season.leagueCalendar.offseasonEndDay
        ].first(where: { $0 > day }) ?? season.leagueCalendar.offseasonEndDay
        let current = season.day >= day && season.day < nextDate
        let completed = season.day >= nextDate
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Circle()
                    .fill(current || completed ? Theme.mint : Theme.line)
                    .frame(width: 7, height: 7)
                Text(title)
                    .font(.system(size: 9, weight: current ? .bold : .medium))
                    .foregroundStyle(current ? Theme.ink : Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(seasonShortDateLabel(day: day, in: season))
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if title != "新赛季" {
                Rectangle()
                    .fill(current || completed ? Theme.mint.opacity(0.35) : Theme.line)
                    .frame(height: 1)
                    .padding(.horizontal, 3)
                    .padding(.top, 3)
            }
        }
    }

    private var noGameStatus: some View {
        switch season.userPostseasonStatus {
        case .missedPlayoffs:
            return AnyView(postseasonStatusCard(
                title: "未进季后赛",
                detail: "你的球队未进入附加赛前十，可继续推进联盟季后赛。",
                symbol: "calendar.badge.exclamationmark",
                accent: Theme.muted
            ))
        case .eliminated:
            return AnyView(postseasonStatusCard(
                title: "你的球队已出局",
                detail: "仍可继续推进，查看其他系列赛并等候总冠军。",
                symbol: "xmark.seal.fill",
                accent: Theme.loss
            ))
        case .champion:
            return AnyView(postseasonStatusCard(
                title: "季后赛结束 · 总冠军 \(season.team(season.postseason?.championID ?? 0)?.name ?? "球队")",
                detail: "本赛季总决赛已经结束。",
                symbol: "trophy.fill",
                accent: Theme.gold
            ))
        default:
            if isRenewalWindow {
                return AnyView(postseasonStatusCard(
                    title: "续约窗口开启",
                    detail: "处理到期合同，推进至 7 月 1 日前完成续约。",
                    symbol: "pencil.and.list.clipboard",
                    accent: Theme.gold
                ))
            }
            if season.phase == .freeAgency {
                return AnyView(postseasonStatusCard(
                    title: "自由市场已开启",
                    detail: "本次续约处理已完成，可查看阵容与球员池。",
                    symbol: "person.3.fill",
                    accent: Theme.mint
                ))
            }
            if season.phase == .regularSeason {
                return AnyView(postseasonStatusCard(
                    title: "82 场全部完成",
                    detail: "可继续查看排名与历史赛果。",
                    symbol: "checkmark.seal.fill",
                    accent: Theme.win
                ))
            }
            return AnyView(postseasonStatusCard(
                title: "暂无下一场",
                detail: "可以继续推进季后赛。",
                symbol: "basketball.fill",
                accent: Theme.mint
            ))
        }
    }

    private var nextPostseasonKeyDate: SeasonKeyDate? {
        season.keyDates.first {
            $0.day > season.day && $0.day < season.leagueCalendar.renewalsDay
        }
    }

    private func postseasonStatusCard(title: String, detail: String, symbol: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(accent)
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 0)
            }
            Text(detail)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line) }
    }

    private func postseasonMilestoneCard(_ keyDate: SeasonKeyDate) -> some View {
        let remaining = max(0, keyDate.day - season.day)
        return Button {
            Task { await game.advance(through: keyDate.day, label: keyDate.title) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "arrow.right.circle.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text("下一节点：\(keyDate.title)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("\(seasonDateLabel(day: keyDate.day, in: season, includeWeekday: false)) · 还有 \(remaining) 天")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                Badge(title: "直达", warm: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 13))
            .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.line) }
        }
        .buttonStyle(.plain)
        .disabled(game.busy)
    }

    private func quickAdvanceButton(title: String, span: AdvanceSpan) -> some View {
        let target = season.targetDay(for: span)
        return Button {
            guard let target else { return }
            Task { await game.advance(through: target, label: title) }
        } label: {
            let destinationDay = target.map { target -> Int in
                switch span {
                case .day, .week, .month: return target + 1
                case .playoffRound, .postseason, .draft, .freeAgency: return target
                }
            }
            let destination = span == .freeAgency
                ? seasonShortDateLabel(day: season.leagueCalendar.freeAgencyDay, in: season)
                : destinationDay.map { seasonShortDateLabel(day: $0, in: season) }
            quickAdvanceTile(title: title, subtitle: destination.map { "到 " + $0 } ?? "已结束")
        }
        .buttonStyle(.plain)
        .disabled(game.busy || target == nil)
    }

    private func quickAdvanceTile(title: String, subtitle: String, highlighted: Bool = false) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(highlighted ? Theme.mint : Theme.ink)
            Text(subtitle)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, minHeight: 58)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13)
                .strokeBorder(highlighted ? Theme.accentBorder : Theme.line)
        }
    }

    private func milestoneCard(_ milestone: SeasonMilestone) -> some View {
        let remaining = max(0, milestone.day - season.day)
        return Button {
            Task { await game.advance(through: milestone.day, label: milestone.title) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.gold)
                    .frame(width: 30, height: 30)
                    .background(Theme.warm, in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 2) {
                    Text("下一个节点：\(milestone.title)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("\(seasonDateLabel(day: milestone.day, in: season)) · \(remaining == 0 ? "就是今天" : "还有 \(remaining) 天")")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 4)
                Badge(title: "直达", warm: true)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [Theme.green, Theme.panel],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 19))
            .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(Theme.accentBorder) }
        }
        .buttonStyle(.plain)
        .disabled(game.busy)
    }

    private var newsSection: some View {
        let news = Array(season.newsCenterEntries(filter: .all).prefix(3))
        return VStack(alignment: .leading, spacing: 8) {
            SectionBar(title: "新闻", detail: "全部 ›") { showNews = true }
            if news.isEmpty {
                Text("还没有新闻，模拟比赛后这里会显示赛果、伤病和联盟动态。")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                    .padding(.horizontal, 13)
                    .deskCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(news.enumerated()), id: \.element.id) { index, entry in
                        NewsCenterEntryRow(
                            entry: entry,
                            season: season,
                            team: team,
                            compact: true
                        ) {
                            switch entry.payload {
                            case .game(let result, _), .highlight(let result, _):
                                game.selectedResult = result
                            case .draft:
                                Task { await game.openDraft() }
                            default:
                                showNews = true
                            }
                        }
                        if index < news.count - 1 {
                            Divider().overlay(Theme.line)
                        }
                    }
                }
                .padding(.horizontal, 13)
                .deskCard()
            }
        }
    }

    private var offseasonNewsSection: some View {
        let champion = season.summary.flatMap { season.team($0.championID)?.name }
        return VStack(spacing: 8) {
            Button { showNews = true } label: {
                offseasonRow(
                    title: "联盟续约动态",
                    detail: season.renewalNews ?? "查看今天的联盟续约动态",
                    symbol: "arrow.left.arrow.right",
                    accent: Theme.gold
                )
            }
            .buttonStyle(.plain)
            Button { showSeasonSummary = true } label: {
                offseasonRow(
                    title: "赛季总结",
                    detail: champion.map { "总冠军 · \($0)" } ?? "查看本赛季总结",
                    symbol: "trophy.fill",
                    accent: Theme.mint
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func offseasonRow(title: String, detail: String, symbol: String, accent: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(accent)
                .frame(width: 30, height: 30)
                .background(Theme.tab, in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .deskCard()
    }

    private func matchup(next: Fixture, opponent: Team) -> some View {
        Button {
            scoutingFixture = next
        } label: {
            NextGameCard(season: season, team: team, fixture: next, opponent: opponent)
        }
        .buttonStyle(.plain)
    }

}
