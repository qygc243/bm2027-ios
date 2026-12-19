import BMCore
import SwiftUI

@MainActor
struct ResultDesk: View {
    let season: Season
    let team: Team
    let result: GameResult
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss
    @State private var showingOpponent = false
    private struct Review: Identifiable {
        let progress: Double?
        var id: Double { progress ?? -1 }
    }
    @State private var review: Review?
    @State private var sortColumn: BoxScoreColumn?

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            DeskHeader(overline: team.code + " / 赛后报告", title: "比赛结果",
                       subtitle: fixtureDate(result.fixture.date) + " · "
                        + (season.postseasonRoundLabel(for: result.fixture) ?? "常规赛")
                        + " · " + (season.team(result.home.teamID)?.city ?? ""),
                       control: "完成", icon: "xmark") { dismiss() }
            if let home = season.team(result.home.teamID), let away = season.team(result.away.teamID) {
                scoreboard(result, home: home, away: away)
                if let player = result.playerOfGame { standout(player) }
                if let flow = GameFlow(result) {
                    FlowCard(flow: flow, home: home, away: away, userID: team.id) {
                        review = Review(progress: $0)
                    }
                }
                teamStats(home: home, away: away)
                let selected = showingOpponent ? result.fixture.opponent(of: team.id) : team.id
                let box = selected == result.home.teamID ? result.home : result.away
                SectionBar(title: "技术统计", detail: (season.team(selected)?.name ?? "") + " ⇄") {
                    showingOpponent.toggle()
                    sortColumn = nil
                }
                boxScore(box)
                DeskButton(result.playByPlay.isEmpty ? "分节回顾" : "逐回合文字回放", icon: "play.fill", primary: true) {
                    review = Review(progress: nil)
                }
                    .fullScreenCover(item: $review) { point in
                        if result.playByPlay.isEmpty {
                            PeriodReview(result: result, home: home, away: away)
                        } else {
                            LiveReplaySheet(season: season, team: team, result: result, startLive: false,
                                            initialProgress: point.progress)
                                .environmentObject(assets)
                                .environmentObject(avatars)
                                .environmentObject(themeStore)
                                .environmentObject(game)
                        }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("result-\(themeStore.revision)")
    }

    private func scoreboard(_ result: GameResult, home: Team, away: Team) -> some View {
        let sideColors = Theme.sideColors(left: home, right: away, userTeamID: team.id)
        return VStack(spacing: 8) {
            HStack {
                Text("FINAL / 全场结束").font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1).foregroundStyle(Theme.mint)
                Spacer()
                Badge(title: (result.winnerID == home.id ? home.name : away.name) + "胜",
                      tone: result.winnerID == team.id ? .win : .loss)
            }
            HStack(spacing: 5) {
                TeamTile(team: home)
                HStack(spacing: 4) {
                    Text(String(result.home.points)).foregroundStyle(result.winnerID == home.id ? sideColors.0 : Theme.ink)
                    Text(":").foregroundStyle(Theme.muted).font(.system(size: 20, weight: .semibold))
                    Text(String(result.away.points)).foregroundStyle(result.winnerID == away.id ? sideColors.1 : Theme.ink)
                }
                .font(.system(size: 37, weight: .heavy)).tracking(-1.8).monospacedDigit()
                .fixedSize(horizontal: true, vertical: false)
                TeamTile(team: away, warm: true)
            }
            .padding(.vertical, 3)
            Divider().background(Theme.line)
            let homeScores = quarterScores(result.home)
            let awayScores = quarterScores(result.away)
            periodRow("球队", values: ["第一节", "第二节", "第三节", "第四节"] + (result.home.periods.count > 4 ? ["加时"] : []) + ["总分"], header: true)
            periodRow(home.code, values: homeScores.map { String($0) },
                      scores: homeScores, opponentScores: awayScores, sideColor: sideColors.0)
            periodRow(away.code, values: awayScores.map { String($0) },
                      scores: awayScores, opponentScores: homeScores, sideColor: sideColors.1)
        }
        .padding(13)
        .background {
            ZStack {
                LinearGradient(colors: [Theme.green, Theme.panel], startPoint: .topLeading, endPoint: .bottomTrailing)
                CourtBackdrop()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 19))
        .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(Theme.accentBorder) }
    }

    private func quarterScores(_ box: BoxScore) -> [Int] {
        var scores = Array(box.periods.prefix(4))
        if box.periods.count > 4 {
            let overtime = box.periods.dropFirst(4).reduce(0, +)
            scores.append(overtime)
        }
        scores.append(box.points)
        return scores
    }

    private func periodRow(_ title: String, values: [String], scores: [Int] = [],
                           opponentScores: [Int] = [], sideColor: Color = Theme.ink,
                           header: Bool = false) -> some View {
        HStack(spacing: 3) {
            Text(title).frame(width: 38, alignment: .leading).fontWeight(.semibold)
            ForEach(values.indices, id: \.self) { i in
                let isAhead = !header && i < scores.count && i < opponentScores.count
                    && scores[i] > opponentScores[i]
                Text(values[i]).frame(maxWidth: .infinity)
                    .foregroundStyle(isAhead ? sideColor : Theme.muted)
                    .fontWeight(isAhead ? .bold : .regular)
                    .lineLimit(1).minimumScaleFactor(0.65)
            }
        }
        .font(.system(size: 10)).monospacedDigit()
    }

    private func standout(_ player: PlayerLine) -> some View {
        PlayerDetailButton(playerID: player.playerID, season: season, team: team) {
            HStack(spacing: 9) {
                PlayerCard(playerID: player.playerID, name: player.name, width: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text(player.name).font(.system(size: 13, weight: .bold)).lineLimit(1)
                    Text("\(player.points) 分 · \(player.rebounds) 篮板 · \(player.assists) 助攻")
                        .font(.system(size: 11)).foregroundStyle(Theme.muted)
                    Text("投篮 \(player.made)-\(player.attempted) · 三分 \(player.threeMade)-\(player.threeAttempted) · 抢断 \(player.steals)")
                        .font(.system(size: 11)).foregroundStyle(Theme.muted)
                }
                Spacer()
                Badge(title: "本场最佳")
            }
            .padding(10)
            .deskCard()
        }
    }

    private func teamStats(home: Team, away: Team) -> some View {
        let sideColors = Theme.sideColors(left: home, right: away, userTeamID: team.id)
        let rows = [
            TeamComparisonRowData(title: "投篮",
                         leftMain: percentageText(shootingPercent(result.home.made, result.home.attempted)),
                         leftNote: "\(result.home.made)-\(result.home.attempted)",
                         rightMain: percentageText(shootingPercent(result.away.made, result.away.attempted)),
                         rightNote: "\(result.away.made)-\(result.away.attempted)",
                         leftValue: shootingPercent(result.home.made, result.home.attempted),
                         rightValue: shootingPercent(result.away.made, result.away.attempted)),
            TeamComparisonRowData(title: "三分",
                         leftMain: percentageText(shootingPercent(result.home.threeMade, result.home.threeAttempted)),
                         leftNote: "\(result.home.threeMade)-\(result.home.threeAttempted)",
                         rightMain: percentageText(shootingPercent(result.away.threeMade, result.away.threeAttempted)),
                         rightNote: "\(result.away.threeMade)-\(result.away.threeAttempted)",
                         leftValue: shootingPercent(result.home.threeMade, result.home.threeAttempted),
                         rightValue: shootingPercent(result.away.threeMade, result.away.threeAttempted)),
            TeamComparisonRowData(title: "罚球",
                         leftMain: percentageText(shootingPercent(result.home.freeThrowsMade, result.home.freeThrowsAttempted)),
                         leftNote: "\(result.home.freeThrowsMade)-\(result.home.freeThrowsAttempted)",
                         rightMain: percentageText(shootingPercent(result.away.freeThrowsMade, result.away.freeThrowsAttempted)),
                         rightNote: "\(result.away.freeThrowsMade)-\(result.away.freeThrowsAttempted)",
                         leftValue: shootingPercent(result.home.freeThrowsMade, result.home.freeThrowsAttempted),
                         rightValue: shootingPercent(result.away.freeThrowsMade, result.away.freeThrowsAttempted)),
            TeamComparisonRowData(title: "篮板（前场）",
                         leftMain: String(result.home.rebounds),
                         leftNote: "前场 \(result.home.offensiveRebounds)",
                         rightMain: String(result.away.rebounds),
                         rightNote: "前场 \(result.away.offensiveRebounds)",
                         leftValue: Double(result.home.rebounds),
                         rightValue: Double(result.away.rebounds)),
            TeamComparisonRowData(title: "助攻", leftMain: String(result.home.assists), leftNote: nil,
                         rightMain: String(result.away.assists), rightNote: nil,
                         leftValue: Double(result.home.assists), rightValue: Double(result.away.assists)),
            TeamComparisonRowData(title: "抢断", leftMain: String(result.home.steals), leftNote: nil,
                         rightMain: String(result.away.steals), rightNote: nil,
                         leftValue: Double(result.home.steals), rightValue: Double(result.away.steals)),
            TeamComparisonRowData(title: "盖帽", leftMain: String(result.home.blocks), leftNote: nil,
                         rightMain: String(result.away.blocks), rightNote: nil,
                         leftValue: Double(result.home.blocks), rightValue: Double(result.away.blocks)),
            TeamComparisonRowData(title: "失误", leftMain: String(result.home.turnovers), leftNote: nil,
                         rightMain: String(result.away.turnovers), rightNote: nil,
                         leftValue: Double(result.home.turnovers), rightValue: Double(result.away.turnovers),
                         lowerIsBetter: true),
            TeamComparisonRowData(title: "犯规", leftMain: String(result.home.fouls), leftNote: nil,
                         rightMain: String(result.away.fouls), rightNote: nil,
                         leftValue: Double(result.home.fouls), rightValue: Double(result.away.fouls),
                         lowerIsBetter: true)
        ]

        return VStack(alignment: .leading, spacing: 7) {
            SectionBar(title: "球队数据")
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        TeamMark(team: home, size: 18, bare: true)
                        Text(home.name).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 4) {
                        Text(away.name).lineLimit(1).minimumScaleFactor(0.75)
                        TeamMark(team: away, size: 18, bare: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.ink)
                ForEach(rows.indices, id: \.self) { index in
                    let row = rows[index]
                    TeamComparisonRow(row: row, leftColor: sideColors.0, rightColor: sideColors.1)
                    if index < rows.count - 1 {
                        Divider().overlay(Theme.line)
                    }
                }
            }
            .padding(12)
            .deskCard()
        }
    }

    private func shootingPercent(_ made: Int, _ attempted: Int) -> Double {
        guard attempted > 0 else { return 0 }
        return Double(made) * 100 / Double(attempted)
    }

    private func percentageText(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1))) + "%"
    }

    private func boxScore(_ box: BoxScore) -> some View {
        let players = sortedPlayers(in: box)

        return HStack(spacing: 0) {
            VStack(spacing: 0) {
                Text("球员")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 26)
                ForEach(players) { player in
                    PlayerDetailButton(playerID: player.playerID, season: season, team: team) {
                        HStack(spacing: 6) {
                            PlayerThumb(playerID: player.playerID, name: player.name, width: 30, height: 36)
                            Text(player.name)
                                .font(.system(size: 10.5, weight: .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .truncationMode(.tail)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 44)
                        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
                    }
                }
                Text("全队合计")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 32)
                    .overlay(alignment: .top) { Theme.line.frame(height: 1) }
            }
            .frame(width: 122)
            .overlay(alignment: .trailing) { Theme.line.frame(width: 1) }

            ScrollView(.horizontal, showsIndicators: false) {
                VStack(spacing: 0) {
                    boxScoreHeader
                    ForEach(players) { player in
                        boxScoreRow(player)
                    }
                    boxScoreTotal(box)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.leading, 6)
        .padding(.vertical, 4)
        .deskCard()
    }

    private var boxScoreHeader: some View {
        HStack(spacing: 0) {
            ForEach(BoxScoreColumn.allCases) { column in
                Button {
                    sortColumn = sortColumn == column ? nil : column
                } label: {
                    Text(column.title)
                        .font(.system(size: 10, weight: sortColumn == column ? .bold : .regular))
                        .foregroundStyle(sortColumn == column ? Theme.mint : Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .frame(width: column.width, height: 26, alignment: .trailing)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("按\(column.title)排序")
            }
        }
        .frame(height: 26)
    }

    private func boxScoreRow(_ player: PlayerLine) -> some View {
        HStack(spacing: 0) {
            ForEach(BoxScoreColumn.allCases) { column in
                Text(column.displayText(for: player))
                    .font(.system(size: 11, weight: column == .points ? .bold : .regular))
                    .foregroundStyle(column == .points ? Theme.mint : Theme.ink)
                    .monospacedDigit()
                    .frame(width: column.width, alignment: .trailing)
            }
        }
        .frame(height: 44)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }

    private func boxScoreTotal(_ box: BoxScore) -> some View {
        HStack(spacing: 0) {
            ForEach(BoxScoreColumn.allCases) { column in
                Text(column.displayText(for: box))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                    .frame(width: column.width, alignment: .trailing)
            }
        }
        .frame(height: 32)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }

    private func sortedPlayers(in box: BoxScore) -> [PlayerLine] {
        let players = box.players.filter { $0.minutes > 0 }
        guard let sortColumn else { return players }

        return players.enumerated().sorted { left, right in
            let leftMetrics = sortColumn.playerMetrics(for: left.element)
            let rightMetrics = sortColumn.playerMetrics(for: right.element)
            if leftMetrics.value != rightMetrics.value {
                return leftMetrics.value > rightMetrics.value
            }
            if sortColumn.isShot && leftMetrics.attempts != rightMetrics.attempts {
                return leftMetrics.attempts > rightMetrics.attempts
            }
            return left.offset < right.offset
        }.map(\.element)
    }
}

private enum BoxScoreColumn: CaseIterable, Identifiable, Equatable {
    case minutes, points, rebounds, assists, steals, blocks, turnovers, fouls
    case fieldGoals, threes, freeThrows, inside, midRange, offensiveRebounds, defensiveRebounds

    var id: Self { self }

    var title: String {
        switch self {
        case .minutes: "分钟"
        case .points: "得分"
        case .rebounds: "篮板"
        case .assists: "助攻"
        case .steals: "抢断"
        case .blocks: "盖帽"
        case .turnovers: "失误"
        case .fouls: "犯规"
        case .fieldGoals: "投篮"
        case .threes: "三分"
        case .freeThrows: "罚球"
        case .inside: "内线"
        case .midRange: "中投"
        case .offensiveRebounds: "前板"
        case .defensiveRebounds: "后板"
        }
    }

    var width: CGFloat {
        switch self {
        case .fieldGoals, .threes, .freeThrows, .inside, .midRange: 42
        default: 29
        }
    }

    var isShot: Bool {
        switch self {
        case .fieldGoals, .threes, .freeThrows, .inside, .midRange: true
        default: false
        }
    }

    func displayText(for player: PlayerLine) -> String {
        let metrics = playerMetrics(for: player)
        return text(value: metrics.value, attempts: metrics.attempts)
    }

    func displayText(for box: BoxScore) -> String {
        let metrics = teamMetrics(for: box)
        return text(value: metrics.value, attempts: metrics.attempts)
    }

    func playerMetrics(for player: PlayerLine) -> (value: Int, attempts: Int) {
        switch self {
        case .minutes: (player.minutes, 0)
        case .points: (player.points, 0)
        case .rebounds: (player.rebounds, 0)
        case .assists: (player.assists, 0)
        case .steals: (player.steals, 0)
        case .blocks: (player.blocks, 0)
        case .turnovers: (player.turnovers, 0)
        case .fouls: (player.fouls, 0)
        case .fieldGoals: (player.made, player.attempted)
        case .threes: (player.threeMade, player.threeAttempted)
        case .freeThrows: (player.freeThrowsMade, player.freeThrowsAttempted)
        case .inside: (player.insideMade, player.insideAttempted)
        case .midRange: (player.midMade, player.midAttempted)
        case .offensiveRebounds: (player.offensiveRebounds, 0)
        case .defensiveRebounds: (player.defensiveRebounds, 0)
        }
    }

    private func teamMetrics(for box: BoxScore) -> (value: Int, attempts: Int) {
        switch self {
        case .minutes: (box.minutes, 0)
        case .points: (box.points, 0)
        case .rebounds: (box.rebounds, 0)
        case .assists: (box.assists, 0)
        case .steals: (box.steals, 0)
        case .blocks: (box.blocks, 0)
        case .turnovers: (box.turnovers, 0)
        case .fouls: (box.fouls, 0)
        case .fieldGoals: (box.made, box.attempted)
        case .threes: (box.threeMade, box.threeAttempted)
        case .freeThrows: (box.freeThrowsMade, box.freeThrowsAttempted)
        case .inside: (box.insideMade, box.insideAttempted)
        case .midRange: (box.midMade, box.midAttempted)
        case .offensiveRebounds: (box.offensiveRebounds, 0)
        case .defensiveRebounds: (box.defensiveRebounds, 0)
        }
    }

    private func text(value: Int, attempts: Int) -> String {
        isShot ? "\(value)-\(attempts)" : String(value)
    }
}

private struct FlowCard: View {
    let flow: GameFlow
    let home: Team
    let away: Team
    let userID: Int
    let open: (Double) -> Void

    var body: some View {
        let colors = Theme.sideColors(left: home, right: away, userTeamID: userID)
        VStack(spacing: 10) {
            HStack {
                Text("比赛走势").font(.subheadline.bold())
                Spacer()
                Text("交替领先 \(flow.changes) 次").foregroundStyle(Theme.muted)
            }
            HStack {
                Text("\(home.code)  最大领先 \(flow.homePeak)").foregroundStyle(colors.0)
                Spacer()
                Text("\(away.code)  最大领先 \(flow.awayPeak)").foregroundStyle(colors.1)
            }
            chart(colors.0, colors.1)
            HStack {
                Text("关键节点").font(.subheadline.bold())
                Spacer()
                Text("点击定位回放").foregroundStyle(Theme.muted)
            }
            .padding(.top, 4)
            ForEach(flow.moments.indices, id: \.self) { index in
                let moment = flow.moments[index]
                let event = moment.event
                let local = event.teamID == home.id
                let label = moment.runPoints.map { "连得 \($0) 分" } ?? "最后一次取得领先"
                Button { open(moment.progress) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text((local ? home.name : away.name) + " · " + label)
                                .font(.subheadline.bold()).foregroundStyle(local ? colors.0 : colors.1)
                            Text("\(event.periodLabel)  \(event.clockText)     \(event.homeScore) : \(event.awayScore)")
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "play.circle").font(.title3)
                    }
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 12).frame(minHeight: 58)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(moment.runPoints == nil ? "flow-lead" : "flow-run-\(event.teamID)")
            }
        }
        .font(.caption.weight(.semibold)).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.75).padding(14).deskCard()
    }

    private func chart(_ top: Color, _ bottom: Color) -> some View {
        let total = CGFloat(flow.duration)
        let peak = CGFloat(max(1, flow.homePeak, flow.awayPeak))
        return VStack(spacing: 4) {
            Canvas { context, size in
                let mid = size.height / 2
                let scale = size.width / total
                for slice in flow.segments where slice.lead != 0 {
                    let height = CGFloat(abs(slice.lead)) / peak * mid
                    let bar = CGRect(x: CGFloat(slice.start) * scale,
                                     y: slice.lead > 0 ? mid - height : mid,
                                     width: CGFloat(slice.end - slice.start) * scale, height: height)
                    context.fill(Path(bar), with: .color(slice.lead > 0 ? top : bottom))
                }
                context.fill(Path(CGRect(x: 0, y: mid, width: size.width, height: 1)), with: .color(Theme.muted))
                for second in stride(from: 720, through: min(2880, flow.duration - 1), by: 720) {
                    let bar = CGRect(x: CGFloat(second) * scale, y: 0, width: 1, height: size.height)
                    context.fill(Path(bar), with: .color(Theme.line))
                }
            }
            .frame(height: 76)
            GeometryReader { geo in
                ForEach(0..<4, id: \.self) { quarter in
                    Text("Q\(quarter + 1)")
                        .position(x: geo.size.width * CGFloat(720 * quarter + 360) / total, y: 8)
                }
                if flow.duration > 2880 {
                    Text("OT").position(x: geo.size.width * (1 + 2880 / total) / 2, y: 8)
                }
            }
            .font(.caption2.bold()).foregroundStyle(Theme.muted).frame(height: 16)
        }
        .accessibilityHidden(true)
    }
}

struct ResultSheet: View {
    let result: GameResult
    let season: Season
    let team: Team

    var body: some View {
        ScrollView {
            ResultDesk(season: season, team: team, result: result)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
        }
        .background(Theme.background)
        .scrollIndicators(.hidden)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

private struct PeriodReview: View {
    @Environment(\.dismiss) private var dismiss
    @State private var period = 1
    let result: GameResult
    let home: Team
    let away: Team

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 17) {
                    Badge(title: period <= 4 ? "第 \(period) 节结束" : "第 \(period - 4) 次加时结束")
                    HStack {
                        TeamTile(team: home)
                        Text("\(result.home.periods.prefix(period).reduce(0, +)) : \(result.away.periods.prefix(period).reduce(0, +))")
                            .font(.system(size: 32, weight: .heavy)).monospacedDigit().fixedSize()
                        TeamTile(team: away, warm: true)
                    }
                    Text("单节比分　\(result.home.periods[period - 1]) : \(result.away.periods[period - 1])")
                        .font(.caption).foregroundStyle(Theme.muted)
                    HStack(spacing: 8) {
                        DeskButton("上一节", icon: "chevron.left") { period -= 1 }.disabled(period <= 1)
                        DeskButton("下一节", icon: "chevron.right", primary: true) { period += 1 }
                            .disabled(period >= result.home.periods.count)
                    }
                }
                .padding(14).deskCard().padding(16)
            }
            .background(Theme.background)
            .navigationTitle("分节回顾")
            .toolbar { Button("完成") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }
}
