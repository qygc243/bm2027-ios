import BMCore
import SwiftUI

// MARK: - Player Career Tab View (embedded in PlayerDetailSheet)

@MainActor
struct PlayerCareerSectionView: View {
    let player: Player
    let season: Season
    let archives: [SeasonArchive]
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @State private var showTotals = false

    private var summary: PlayerCareerSummary {
        season.careerSummary(for: player.id, archives: archives)
    }

    var body: some View {
        let career = summary
        VStack(spacing: 10) {
            summaryCard(career)
            trendCard(career)
            seasonTableCard(career)
        }
    }

    private func summaryCard(_ career: PlayerCareerSummary) -> some View {
        let t = career.totals
        let g = max(1, t.games)
        let ptsText = t.games == 0 ? "—" : (showTotals ? "\(t.points)" : String(format: "%.1f", Double(t.points) / Double(g)))
        let rebText = t.games == 0 ? "—" : (showTotals ? "\(t.rebounds)" : String(format: "%.1f", Double(t.rebounds) / Double(g)))
        let astText = t.games == 0 ? "—" : (showTotals ? "\(t.assists)" : String(format: "%.1f", Double(t.assists) / Double(g)))
        let tsText = t.trueShooting.map { String(format: "%.1f%%", $0 * 100) } ?? "—"

        return VStack(spacing: 10) {
            HStack {
                Text("生涯汇总 · \(career.seasonCount) 赛季（\(t.games) 场）")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                HStack(spacing: 2) {
                    miniSeg("场均", active: !showTotals) { showTotals = false }
                    miniSeg("总计", active: showTotals) { showTotals = true }
                }
                .padding(2)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 6) {
                kpiTile(value: ptsText, label: showTotals ? "总得分" : "得分", accent: true)
                kpiTile(value: rebText, label: showTotals ? "总篮板" : "篮板", accent: false)
                kpiTile(value: astText, label: showTotals ? "总助攻" : "助攻", accent: false)
                kpiTile(value: tsText, label: "真实%", accent: false)
            }

            if career.highs.hasAny {
                Divider().overlay(Theme.line)
                HStack(spacing: 6) {
                    Text("单场新高")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    highPill("\(career.highs.points) 分")
                    Text("·").foregroundStyle(Theme.muted.opacity(0.6))
                    highPill("\(career.highs.rebounds) 篮板")
                    Text("·").foregroundStyle(Theme.muted.opacity(0.6))
                    highPill("\(career.highs.assists) 助攻")
                    Text("·").foregroundStyle(Theme.muted.opacity(0.6))
                    highPill("\(career.highs.threeMade) 三分")
                }
                .font(.system(size: 11.5, weight: .bold))
                .monospacedDigit()
            }
        }
        .padding(12)
        .deskCard()
    }

    private func trendCard(_ career: PlayerCareerSummary) -> some View {
        let chrono = career.chronological.filter { $0.totals.games > 0 }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("生涯走势")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                HStack(spacing: 10) {
                    legendDot("分", color: Theme.mint)
                    legendDot("板", color: Theme.gold)
                    legendDot("助", color: Color(red: 0.36, green: 0.64, blue: 1.0))
                }
            }
            if chrono.count >= 2 {
                CareerTrendChart(entries: chrono)
                    .frame(height: 118)
            } else {
                Text("进入下一个赛季后将自动绘制跨赛季场均曲线")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            }
        }
        .padding(12)
        .deskCard()
    }

    private func seasonTableCard(_ career: PlayerCareerSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("逐季数据与荣誉")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("本档完整记录")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }

            HStack(spacing: 4) {
                Text("赛季")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("场").frame(width: 28, alignment: .trailing)
                Text("分").frame(width: 38, alignment: .trailing)
                Text("板").frame(width: 34, alignment: .trailing)
                Text("助").frame(width: 34, alignment: .trailing)
                Text("命中").frame(width: 44, alignment: .trailing)
            }
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Theme.muted)

            Divider().overlay(Theme.line)

            ForEach(career.seasons) { entry in
                seasonRow(entry)
                Divider().overlay(Theme.line.opacity(0.65))
            }

            summaryRow(career.totals)
        }
        .padding(12)
        .deskCard()
    }

    private func seasonRow(_ entry: PlayerCareerSeasonEntry) -> some View {
        let t = entry.totals
        let g = max(1, t.games)
        let pts = t.games == 0 ? "—" : (showTotals ? "\(t.points)" : String(format: "%.1f", Double(t.points) / Double(g)))
        let reb = t.games == 0 ? "—" : (showTotals ? "\(t.rebounds)" : String(format: "%.1f", Double(t.rebounds) / Double(g)))
        let ast = t.games == 0 ? "—" : (showTotals ? "\(t.assists)" : String(format: "%.1f", Double(t.assists) / Double(g)))
        let fg = t.attempted > 0 ? String(format: "%.1f%%", Double(t.made) / Double(t.attempted) * 100) : "—"

        return HStack(spacing: 4) {
            HStack(spacing: 4) {
                if let team = season.team(entry.teamID) {
                    TeamMark(team: team, warm: false, size: 15, bare: true)
                }
                Text(entry.seasonLabel)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                ForEach(entry.badges, id: \.self) { badge in
                    Text(badge.title)
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(badge.gold ? Theme.gold : Theme.mint)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1.5)
                        .background(
                            (badge.gold ? Theme.gold : Theme.mint).opacity(0.16),
                            in: RoundedRectangle(cornerRadius: 4)
                        )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("\(t.games)")
                .foregroundStyle(Theme.muted)
                .frame(width: 28, alignment: .trailing)
            Text(pts)
                .fontWeight(.bold)
                .foregroundStyle(Theme.ink)
                .frame(width: 38, alignment: .trailing)
            Text(reb)
                .foregroundStyle(Theme.ink.opacity(0.86))
                .frame(width: 34, alignment: .trailing)
            Text(ast)
                .foregroundStyle(Theme.ink.opacity(0.86))
                .frame(width: 34, alignment: .trailing)
            Text(fg)
                .foregroundStyle(Theme.muted)
                .frame(width: 44, alignment: .trailing)
        }
        .font(.system(size: 11.5, weight: .medium))
        .monospacedDigit()
        .padding(.vertical, 3)
    }

    private func summaryRow(_ t: PlayerSeasonTotals) -> some View {
        let g = max(1, t.games)
        let pts = t.games == 0 ? "—" : (showTotals ? "\(t.points)" : String(format: "%.1f", Double(t.points) / Double(g)))
        let reb = t.games == 0 ? "—" : (showTotals ? "\(t.rebounds)" : String(format: "%.1f", Double(t.rebounds) / Double(g)))
        let ast = t.games == 0 ? "—" : (showTotals ? "\(t.assists)" : String(format: "%.1f", Double(t.assists) / Double(g)))
        let fg = t.attempted > 0 ? String(format: "%.1f%%", Double(t.made) / Double(t.attempted) * 100) : "—"

        return HStack(spacing: 4) {
            Text(showTotals ? "生涯总计" : "生涯场均")
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(t.games)").frame(width: 28, alignment: .trailing)
            Text(pts)
                .foregroundStyle(Theme.mint)
                .frame(width: 38, alignment: .trailing)
            Text(reb).frame(width: 34, alignment: .trailing)
            Text(ast).frame(width: 34, alignment: .trailing)
            Text(fg).frame(width: 44, alignment: .trailing)
        }
        .font(.system(size: 12, weight: .heavy))
        .foregroundStyle(Theme.ink)
        .monospacedDigit()
        .padding(.top, 2)
    }

    private func miniSeg(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(active ? Theme.onAccent : Theme.muted)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(active ? Theme.mint : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
    }

    private func kpiTile(value: String, label: String, accent: Bool) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 19, weight: .heavy))
                .foregroundStyle(accent ? Theme.mint : Theme.ink)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private func highPill(_ text: String) -> some View {
        Text(text).foregroundStyle(Theme.ink)
    }

    private func legendDot(_ title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
    }
}

private struct CareerTrendChart: View {
    let entries: [PlayerCareerSeasonEntry]

    var body: some View {
        let ptsVals = entries.map { Double($0.totals.points) / Double(max(1, $0.totals.games)) }
        let rebVals = entries.map { Double($0.totals.rebounds) / Double(max(1, $0.totals.games)) }
        let astVals = entries.map { Double($0.totals.assists) / Double(max(1, $0.totals.games)) }
        let maxVal = max(32.0, (ptsVals.max() ?? 30) * 1.18)
        let mintColor = Theme.mint
        let goldColor = Theme.gold
        let blueColor = Color(red: 0.36, green: 0.64, blue: 1.0)
        let gridColor = Theme.line
        let mutedColor = Theme.muted

        return Canvas { ctx, size in
            let padL: CGFloat = 34
            let padR: CGFloat = 20
            let padT: CGFloat = 18
            let padB: CGFloat = 20
            let plotW = max(1, size.width - padL - padR)
            let plotH = max(1, size.height - padT - padB)
            let count = entries.count

            func xPos(_ i: Int) -> CGFloat {
                guard count > 1 else { return padL + plotW / 2 }
                return padL + plotW * CGFloat(i) / CGFloat(count - 1)
            }
            func yPos(_ v: Double) -> CGFloat {
                let ratio = CGFloat(min(1.0, max(0.0, v / maxVal)))
                return padT + plotH * (1 - ratio)
            }

            // Grid lines
            for tick in [10.0, 20.0, 30.0] where tick <= maxVal {
                let y = yPos(tick)
                var p = Path()
                p.move(to: CGPoint(x: padL - 4, y: y))
                p.addLine(to: CGPoint(x: size.width - padR + 4, y: y))
                ctx.stroke(p, with: .color(gridColor), style: StrokeStyle(lineWidth: 0.8, dash: [3, 3]))
                let lbl = Text("\(Int(tick))").font(.system(size: 9, weight: .medium)).foregroundColor(mutedColor)
                ctx.draw(lbl, at: CGPoint(x: 11, y: y), anchor: .center)
            }

            func drawSeries(_ vals: [Double], color: Color, fillArea: Bool, showValues: Bool) {
                var line = Path()
                for i in 0..<count {
                    let pt = CGPoint(x: xPos(i), y: yPos(vals[i]))
                    if i == 0 { line.move(to: pt) } else { line.addLine(to: pt) }
                }
                if fillArea && count >= 2 {
                    var area = line
                    area.addLine(to: CGPoint(x: xPos(count - 1), y: padT + plotH))
                    area.addLine(to: CGPoint(x: xPos(0), y: padT + plotH))
                    area.closeSubpath()
                    ctx.fill(area, with: .color(color.opacity(0.11)))
                }
                ctx.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                for i in 0..<count {
                    let pt = CGPoint(x: xPos(i), y: yPos(vals[i]))
                    let dot = CGRect(x: pt.x - 3.2, y: pt.y - 3.2, width: 6.4, height: 6.4)
                    ctx.fill(Path(ellipseIn: dot), with: .color(color))
                    if showValues {
                        let txt = Text(String(format: "%.1f", vals[i]))
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(color)
                        ctx.draw(txt, at: CGPoint(x: pt.x, y: pt.y - 10), anchor: .center)
                    }
                }
            }

            drawSeries(ptsVals, color: mintColor, fillArea: true, showValues: true)
            drawSeries(rebVals, color: goldColor, fillArea: false, showValues: false)
            drawSeries(astVals, color: blueColor, fillArea: false, showValues: false)

            for i in 0..<count {
                let lbl = Text(entries[i].seasonLabel)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(mutedColor)
                ctx.draw(lbl, at: CGPoint(x: xPos(i), y: size.height - 7), anchor: .center)
            }
        }
    }
}

// MARK: - Dual Player Compare Desk

private enum CompareTab: Int, CaseIterable, Identifiable {
    case ability, stats
    var id: Int { rawValue }
    var title: String { self == .ability ? "能力对比" : "数据对比" }
}

private enum PickerSide: Int, Identifiable {
    case left, right
    var id: Int { rawValue }
}

@MainActor
struct PlayerCompareDesk: View {
    let season: Season
    let team: Team
    let archives: [SeasonArchive]
    let isModal: Bool
    let initialLeftID: Int?
    let initialRightID: Int?
    let initialTab: Int
    let openPickerOnAppear: Bool

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss

    @State private var leftID: Int
    @State private var rightID: Int
    @State private var selectedTab: CompareTab
    @State private var careerStats = false
    @State private var pickerSide: PickerSide?
    @State private var inspectedPlayerID: Int?

    init(
        season: Season,
        team: Team,
        archives: [SeasonArchive],
        isModal: Bool = false,
        initialLeftID: Int? = nil,
        initialRightID: Int? = nil,
        initialTab: Int = 0,
        openPickerOnAppear: Bool = false
    ) {
        self.season = season
        self.team = team
        self.archives = archives
        self.isModal = isModal
        self.initialLeftID = initialLeftID
        self.initialRightID = initialRightID
        self.initialTab = initialTab
        self.openPickerOnAppear = openPickerOnAppear

        let active = season.players.filter { !$0.retired }.sorted { $0.rating > $1.rating }
        let userTop = season.roster(team.id).sorted { $0.rating > $1.rating }.first
        let defLeft = initialLeftID ?? userTop?.id ?? active.first?.id ?? 1
        let defRight = initialRightID
            ?? active.first(where: { $0.id != defLeft && $0.teamID != team.id })?.id
            ?? active.first(where: { $0.id != defLeft })?.id
            ?? defLeft
        _leftID = State(initialValue: defLeft)
        _rightID = State(initialValue: defRight)
        _selectedTab = State(initialValue: CompareTab(rawValue: initialTab) ?? .ability)
    }

    private var activeSeason: Season { game.season ?? season }
    private var activeArchives: [SeasonArchive] { game.archives.isEmpty ? archives : game.archives }

    private var leftColor: Color { Theme.mint }
    private var rightColor: Color { Color(red: 0.36, green: 0.64, blue: 1.0) }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                if isModal {
                    modalTopBar
                        .padding(.horizontal, 14)
                        .padding(.top, 6)
                        .padding(.bottom, 6)
                }

                if let report = activeSeason.comparePlayers(leftID: leftID, rightID: rightID, archives: activeArchives) {
                    ScrollView {
                        VStack(spacing: 12) {
                            heroVSCard(report)
                            underlineTabBar
                            if selectedTab == .ability {
                                abilitySection(report)
                            } else {
                                statsSection(report)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, isModal ? 4 : 8)
                        .padding(.bottom, 26)
                        .frame(maxWidth: 540)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                } else {
                    Text("请选择两位球员进行对比")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .navigationTitle("球员对比")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isModal {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("换人") { pickerSide = .right }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.mint)
                }
            }
        }
        .sheet(item: $pickerSide) { side in
            ComparePlayerPickerSheet(
                season: activeSeason,
                userTeamID: team.id,
                selectedID: side == .left ? leftID : rightID,
                otherID: side == .left ? rightID : leftID,
                referencePosition: (side == .left
                    ? activeSeason.players.first(where: { $0.id == rightID })?.position
                    : activeSeason.players.first(where: { $0.id == leftID })?.position),
                onSelect: { chosenID in
                    if side == .left { leftID = chosenID } else { rightID = chosenID }
                    pickerSide = nil
                }
            )
            .environmentObject(assets)
            .environmentObject(avatars)
            .environmentObject(themeStore)
            .environmentObject(game)
        }
        .fullScreenCover(item: Binding(
            get: { inspectedPlayerID.map { InspectID(id: $0) } },
            set: { inspectedPlayerID = $0?.id }
        )) { req in
            PlayerDetailSheet(playerID: req.id, season: activeSeason, team: team)
                .environmentObject(assets)
                .environmentObject(avatars)
                .environmentObject(themeStore)
                .environmentObject(game)
        }
        .onAppear {
            if openPickerOnAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    pickerSide = .right
                }
            }
        }
        .accessibilityIdentifier("player-compare-\(themeStore.revision)")
    }

    private struct InspectID: Identifiable { let id: Int }

    private var modalTopBar: some View {
        ZStack {
            Text("球员对比")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(Theme.ink)
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 34, height: 34)
                        .background(Theme.chip, in: Circle())
                }
                .buttonStyle(.plain)
                Spacer()
                Button {
                    pickerSide = .right
                } label: {
                    Text("换人")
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

    private func heroVSCard(_ report: PlayerCompareReport) -> some View {
        HStack(spacing: 8) {
            playerSideColumn(report.left, accent: leftColor, side: .left)
            VStack(spacing: 6) {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        swap(&leftID, &rightID)
                    }
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 30, height: 30)
                        .background(Theme.chip, in: Circle())
                }
                .buttonStyle(.plain)
                Text("VS")
                    .font(.system(size: 10, weight: .black))
                    .foregroundStyle(Theme.muted.opacity(0.6))
                    .tracking(1)
            }
            .frame(width: 36)
            playerSideColumn(report.right, accent: rightColor, side: .right)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 10)
        .background(
            LinearGradient(
                colors: [
                    leftColor.opacity(0.11),
                    Theme.panel,
                    rightColor.opacity(0.11)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.line)
        }
    }

    private func playerSideColumn(_ player: Player, accent: Color, side: PickerSide) -> some View {
        let pTeam = activeSeason.team(player.teamID)
        let teamName = pTeam?.name ?? "自由球员"
        return VStack(spacing: 4) {
            ZStack(alignment: .bottomTrailing) {
                PlayerCard(playerID: player.id, name: player.name, width: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                if let pTeam {
                    TeamMark(team: pTeam, warm: false, size: 20, bare: true)
                        .padding(1.5)
                        .background(Theme.panel, in: Circle())
                        .offset(x: 4, y: 4)
                }
            }
            .onTapGesture { pickerSide = side }
            .onLongPressGesture { inspectedPlayerID = player.id }

            Text(player.name)
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .padding(.top, 2)

            Text("\(teamName) · \(player.position.code) · \(player.age)岁")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(player.rating)")
                    .font(.system(size: 23, weight: .black))
                    .foregroundStyle(accent)
                    .monospacedDigit()
                Text("潜力 \(PotentialGrade.label(for: player.potential))")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.ink.opacity(0.78))
            }

            Text(player.salary > 0 ? "\(money(player.salary)) / \(player.contractYears)年" : "自由球员")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
                .monospacedDigit()
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { pickerSide = side }
        .onLongPressGesture { inspectedPlayerID = player.id }
    }

    private var underlineTabBar: some View {
        HStack(spacing: 0) {
            ForEach(CompareTab.allCases) { tab in
                let active = selectedTab == tab
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 7) {
                        Text(tab.title)
                            .font(.system(size: 14, weight: active ? .heavy : .semibold))
                            .foregroundStyle(active ? Theme.mint : Theme.muted)
                        Capsule()
                            .fill(active ? Theme.mint : Color.clear)
                            .frame(width: 56, height: 2.5)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.line).frame(height: 1)
        }
    }

    private func abilitySection(_ report: PlayerCompareReport) -> some View {
        VStack(spacing: 12) {
            VStack(spacing: 6) {
                HStack {
                    Text("六维能力图")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    HStack(spacing: 10) {
                        radarLegend(report.left.name, color: leftColor)
                        radarLegend(report.right.name, color: rightColor)
                    }
                }
                CompareRadarChart(axes: report.radarAxes, leftColor: leftColor, rightColor: rightColor)
                    .frame(height: 210)
            }
            .padding(12)
            .deskCard()

            VStack(spacing: 10) {
                HStack {
                    Text("核心属性对比")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Text("长按头像看详情")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                ForEach(report.abilityRows) { row in
                    CompareDualBarRow(row: row, leftColor: leftColor, rightColor: rightColor)
                }
            }
            .padding(12)
            .deskCard()
        }
    }

    private func statsSection(_ report: PlayerCompareReport) -> some View {
        let rows = report.statRows(career: careerStats)
        let verdicts = report.verdictLines(career: careerStats)
        return VStack(spacing: 12) {
            VStack(spacing: 10) {
                HStack {
                    Text("赛季数据对比")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    HStack(spacing: 2) {
                        segPill("本季", active: !careerStats) { careerStats = false }
                        segPill("生涯", active: careerStats) { careerStats = true }
                    }
                    .padding(2)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 8))
                }
                ForEach(rows) { row in
                    CompareDualBarRow(row: row, leftColor: leftColor, rightColor: rightColor)
                }
            }
            .padding(12)
            .deskCard()

            VStack(alignment: .leading, spacing: 6) {
                Text("对比小结")
                    .font(.system(size: 12.5, weight: .heavy))
                    .foregroundStyle(Theme.mint)
                ForEach(verdicts, id: \.self) { line in
                    Text(line)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.ink.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.active, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.mint.opacity(0.24))
            }
        }
    }

    private func segPill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(active ? Theme.onAccent : Theme.muted)
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .background(active ? Theme.mint : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
    }

    private func radarLegend(_ name: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
        }
    }
}

// MARK: - Radar Chart & Dual Bar

private struct CompareRadarChart: View {
    let axes: [CompareRadarAxis]
    let leftColor: Color
    let rightColor: Color

    var body: some View {
        let gridColor = Theme.line
        let inkColor = Theme.ink
        let lCol = leftColor
        let rCol = rightColor
        let count = axes.count

        return Canvas { ctx, size in
            guard count == 6 else { return }
            let cx = size.width / 2
            let cy = size.height / 2
            let radius = min(size.width, size.height) * 0.33

            func norm(_ val: Int) -> CGFloat {
                CGFloat(max(0.12, min(1.0, (Double(val) - 45.0) / 55.0)))
            }
            func point(_ ratio: CGFloat, index: Int) -> CGPoint {
                let angle = -Double.pi / 2 + Double(index) * (2 * Double.pi / Double(count))
                return CGPoint(
                    x: cx + radius * ratio * CGFloat(cos(angle)),
                    y: cy + radius * ratio * CGFloat(sin(angle))
                )
            }

            // Concentric hexagonal rings
            for lv in [CGFloat(0.33), 0.66, 1.0] {
                var ring = Path()
                for i in 0..<count {
                    let p = point(lv, index: i)
                    if i == 0 { ring.move(to: p) } else { ring.addLine(to: p) }
                }
                ring.closeSubpath()
                ctx.stroke(ring, with: .color(gridColor), lineWidth: 1)
            }

            // Spokes
            for i in 0..<count {
                var spoke = Path()
                spoke.move(to: CGPoint(x: cx, y: cy))
                spoke.addLine(to: point(1.0, index: i))
                ctx.stroke(spoke, with: .color(gridColor), lineWidth: 1)
            }

            func drawPolygon(_ values: [Int], color: Color) {
                var poly = Path()
                for i in 0..<count {
                    let p = point(norm(values[i]), index: i)
                    if i == 0 { poly.move(to: p) } else { poly.addLine(to: p) }
                }
                poly.closeSubpath()
                ctx.fill(poly, with: .color(color.opacity(0.20)))
                ctx.stroke(poly, with: .color(color), style: StrokeStyle(lineWidth: 2.2, lineJoin: .round))
                for i in 0..<count {
                    let p = point(norm(values[i]), index: i)
                    let dot = CGRect(x: p.x - 3.2, y: p.y - 3.2, width: 6.4, height: 6.4)
                    ctx.fill(Path(ellipseIn: dot), with: .color(color))
                }
            }

            drawPolygon(axes.map(\.rightValue), color: rCol)
            drawPolygon(axes.map(\.leftValue), color: lCol)

            // Axis labels + numeric pair
            for i in 0..<count {
                let lp = point(1.30, index: i)
                let title = Text(axes[i].label)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(inkColor)
                ctx.draw(title, at: CGPoint(x: lp.x, y: lp.y - 5), anchor: .center)

                let nums = Text("\(axes[i].leftValue)")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(lCol)
                    + Text(" / ")
                    .font(.system(size: 9))
                    .foregroundColor(gridColor)
                    + Text("\(axes[i].rightValue)")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(rCol)
                ctx.draw(nums, at: CGPoint(x: lp.x, y: lp.y + 8), anchor: .center)
            }
        }
    }
}

private struct CompareDualBarRow: View {
    let row: CompareMetricRow
    let leftColor: Color
    let rightColor: Color

    var body: some View {
        let maxVal = max(row.leftValue, row.rightValue, 0.01)
        let lFrac = CGFloat(min(1.0, max(0.0, row.leftValue / maxVal)))
        let rFrac = CGFloat(min(1.0, max(0.0, row.rightValue / maxVal)))
        let dimColor = Theme.muted.opacity(0.28)

        return HStack(spacing: 6) {
            Text(row.leftText)
                .font(.system(size: 12, weight: row.leftWins ? .heavy : .medium))
                .foregroundStyle(row.leftWins ? leftColor : Theme.muted)
                .monospacedDigit()
                .frame(width: 44, alignment: .trailing)

            GeometryReader { geo in
                ZStack(alignment: .trailing) {
                    Capsule().fill(Theme.line.opacity(0.7)).frame(height: 6)
                    Capsule()
                        .fill(row.leftWins ? leftColor : dimColor)
                        .frame(width: max(row.leftValue > 0 ? 4 : 0, geo.size.width * lFrac), height: 6)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 14)

            Text(row.label)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(Theme.ink.opacity(0.78))
                .frame(width: 60, alignment: .center)
                .lineLimit(1)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.line.opacity(0.7)).frame(height: 6)
                    Capsule()
                        .fill(row.rightWins ? rightColor : dimColor)
                        .frame(width: max(row.rightValue > 0 ? 4 : 0, geo.size.width * rFrac), height: 6)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 14)

            Text(row.rightText)
                .font(.system(size: 12, weight: row.rightWins ? .heavy : .medium))
                .foregroundStyle(row.rightWins ? rightColor : Theme.muted)
                .monospacedDigit()
                .frame(width: 44, alignment: .leading)
        }
    }
}

// MARK: - Compare Player Picker Sheet

private enum ComparePickerScope: Int, CaseIterable, Identifiable {
    case all, team, watched, samePos
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .all: return "全联盟"
        case .team: return "本队"
        case .watched: return "已关注"
        case .samePos: return "同位置"
        }
    }
}

@MainActor
private struct ComparePlayerPickerSheet: View {
    let season: Season
    let userTeamID: Int
    let selectedID: Int
    let otherID: Int
    let referencePosition: Position?
    let onSelect: (Int) -> Void

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var scope: ComparePickerScope = .all
    @State private var inspectedPlayerID: Int?

    private var filteredPlayers: [Player] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return season.players
            .filter { !$0.retired && $0.id != otherID }
            .filter { player in
                switch scope {
                case .all: return true
                case .team: return player.teamID == userTeamID
                case .watched: return season.isWatched(player.id)
                case .samePos:
                    guard let ref = referencePosition else { return true }
                    return player.position == ref || player.secondaryPosition == ref
                }
            }
            .filter { player in
                guard !q.isEmpty else { return true }
                let teamName = season.team(player.teamID)?.name.lowercased() ?? ""
                return player.name.lowercased().contains(q)
                    || player.englishName.lowercased().contains(q)
                    || teamName.contains(q)
            }
            .sorted { lhs, rhs in
                if lhs.id == selectedID { return true }
                if rhs.id == selectedID { return false }
                if lhs.rating != rhs.rating { return lhs.rating > rhs.rating }
                return lhs.id < rhs.id
            }
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 10) {
                ZStack {
                    Text("选择对比球员")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 32, height: 32)
                                .background(Theme.chip, in: Circle())
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                    TextField("搜索球员姓名或球队…", text: $query)
                        .font(.system(size: 13.5))
                        .foregroundStyle(Theme.ink)
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Theme.muted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
                .padding(.horizontal, 14)

                HStack(spacing: 0) {
                    ForEach(ComparePickerScope.allCases) { item in
                        let active = scope == item
                        Button {
                            scope = item
                        } label: {
                            VStack(spacing: 6) {
                                Text(item.title)
                                    .font(.system(size: 13.5, weight: active ? .heavy : .semibold))
                                    .foregroundStyle(active ? Theme.mint : Theme.muted)
                                Capsule()
                                    .fill(active ? Theme.mint : Color.clear)
                                    .frame(width: 36, height: 2.5)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Theme.line).frame(height: 1)
                }
                .padding(.horizontal, 14)

                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(filteredPlayers.prefix(120)) { player in
                            pickerRow(player)
                            Divider().overlay(Theme.line.opacity(0.65)).padding(.leading, 64)
                        }
                    }
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
                    .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line) }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 16)
                }
                .scrollIndicators(.hidden)

                Text("点击即可载入对比 · 长按查看球员详情")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .padding(.bottom, 10)
            }
        }
        .fullScreenCover(item: Binding(
            get: { inspectedPlayerID.map { PickerInspectID(id: $0) } },
            set: { inspectedPlayerID = $0?.id }
        )) { req in
            if let userTeam = season.team(userTeamID) {
                PlayerDetailSheet(playerID: req.id, season: season, team: userTeam)
                    .environmentObject(assets)
                    .environmentObject(avatars)
                    .environmentObject(themeStore)
                    .environmentObject(game)
            }
        }
    }

    private struct PickerInspectID: Identifiable { let id: Int }

    private func pickerRow(_ player: Player) -> some View {
        let pTeam = season.team(player.teamID)
        let isSelected = player.id == selectedID
        let teamName = pTeam?.name ?? "自由球员"
        let isUser = player.teamID == userTeamID
        let watched = season.isWatched(player.id)

        return HStack(spacing: 11) {
            ZStack(alignment: .bottomTrailing) {
                PlayerCard(playerID: player.id, name: player.name, width: 42)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                if let pTeam {
                    TeamMark(team: pTeam, warm: false, size: 15, bare: true)
                        .padding(1)
                        .background(Theme.panel, in: Circle())
                        .offset(x: 3, y: 3)
                }
            }

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 5) {
                    Text(player.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    if isSelected {
                        Text("已选")
                            .font(.system(size: 9.5, weight: .heavy))
                            .foregroundStyle(Theme.mint)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Theme.active, in: RoundedRectangle(cornerRadius: 4))
                    }
                }
                Text("\(teamName) · \(player.position.code) · \(player.age)岁\(isUser ? " · 本队" : "")\(watched ? " · 已关注" : "")")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 1) {
                Text("\(player.rating)")
                    .font(.system(size: 17, weight: .black))
                    .foregroundStyle(Theme.mint)
                    .monospacedDigit()
                Text("潜 \(PotentialGrade.label(for: player.potential))")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(isSelected ? Theme.active : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { onSelect(player.id) }
        .onLongPressGesture { inspectedPlayerID = player.id }
    }
}
