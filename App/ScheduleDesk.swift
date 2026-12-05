import BMCore
import SwiftUI

@MainActor
struct ScheduleDesk: View {
    let season: Season
    let team: Team
    @ObservedObject var game: GameController
    @State private var pickingDay = false
    @State private var showCalendar = false
    @State private var showStandings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DeskHeader(overline: team.code + " / 经理办公室", title: team.name,
                       subtitle: "2026–27 常规赛 · " + seasonDateLabel(season.currentDate),
                       control: "赛季日历", icon: "calendar") { showCalendar = true }
            if let next = season.nextFixture, let opponent = season.team(next.opponent(of: team.id)) {
                matchup(next: next, opponent: opponent)
                DeskButton("模拟下一场", icon: "play.fill", primary: true) {
                    if let gameDay = season.nextGameDay(for: team.id) {
                        Task { await game.simulate(through: gameDay) }
                    }
                }
                .disabled(game.busy)
                advanceControls
                if let milestone = season.nextMilestone {
                    milestoneCard(milestone)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Badge(title: "82 场全部完成")
                    Text("常规赛已结束").font(.headline)
                    Text("可继续查看排名与历史赛果。").font(.caption).foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14).deskCard(Theme.green)
            }
            SectionBar(title: team.conference == .east ? "东部排名" : "西部排名", detail: "查看完整排名 ›") {
                showStandings = true
            }
            standings(full: false)
            SectionBar(title: "近期赛程", detail: recentForm)
            VStack(spacing: 0) {
                let fixtures = season.upcoming(limit: 4).filter { $0.day > season.day }
                if fixtures.isEmpty {
                    Text("没有后续比赛").font(.caption).foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 42)
                } else {
                    ForEach(fixtures) { fixture in
                        fixtureRow(fixture)
                        if fixture.id != fixtures.last?.id { Divider().background(Theme.line) }
                    }
                }
            }
            .padding(.horizontal, 11).deskCard()
        }
        .sheet(isPresented: $showStandings) {
            NavigationStack {
                ScrollView { standings(full: true).padding(16) }
                    .background(Theme.background)
                    .navigationTitle(team.conference == .east ? "东部排名" : "西部排名")
                    .toolbar { Button("完成") { showStandings = false } }
            }
        }
        .sheet(isPresented: $showCalendar) {
            SeasonCalendarSheet(season: season, teamID: team.id, game: game)
        }
        .sheet(isPresented: $pickingDay) {
            AdvancePickerSheet(season: season, teamID: team.id) { target, label in
                Task { await game.advance(through: target, label: label) }
            }
        }
    }

    private var advanceControls: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
        return VStack(spacing: 8) {
            LazyVGrid(columns: columns, spacing: 8) {
                quickAdvanceButton(title: "一天", span: .day)
                quickAdvanceButton(title: "一周", span: .week)
                quickAdvanceButton(title: "一月", span: .month)
                Button {
                    pickingDay = true
                } label: {
                    quickAdvanceTile(title: "模拟到…", subtitle: "在日历上选", highlighted: true)
                }
                .buttonStyle(.plain)
                .disabled(game.busy || season.day > season.lastDay)
            }
        }
        .disabled(game.busy)
    }

    private func quickAdvanceButton(title: String, span: AdvanceSpan) -> some View {
        let target = season.targetDay(for: span)
        return Button {
            guard let target else { return }
            Task { await game.advance(through: target, label: title) }
        } label: {
            quickAdvanceTile(title: title, subtitle: target.map { "到 " + seasonShortDateLabel(day: $0, in: season) } ?? "已结束")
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
                .strokeBorder(highlighted ? Theme.mint.opacity(0.45) : Theme.line)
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
            .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(Theme.mint.opacity(0.17)) }
        }
        .buttonStyle(.plain)
        .disabled(game.busy)
    }

    private var recentForm: String {
        let last = season.userResults.suffix(5)
        guard !last.isEmpty else { return "赛季尚未开始" }
        return "近\(last.count)场  " + last.map { $0.winnerID == team.id ? "胜" : "负" }.joined(separator: " ")
    }

    private func matchup(next: Fixture, opponent: Team) -> some View {
        VStack(spacing: 12) {
            HStack {
                Text("NEXT GAME / 下一场").font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1).foregroundStyle(Theme.mint)
                Spacer()
                Badge(title: next.homeID == team.id ? "主场" : "客场")
            }
            HStack(spacing: 10) {
                TeamTile(team: team, record: season.records[team.id])
                Text("VS").font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(Theme.muted)
                TeamTile(team: opponent, record: season.records[opponent.id], warm: true)
            }
            let host = next.homeID == team.id ? team : opponent
            Text("\(fixtureDate(next.date)) · 19:30　/　\(host.city)")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted)
        }
        .padding(13)
        .background {
            ZStack {
                LinearGradient(colors: [Theme.green, Theme.panel], startPoint: .topLeading, endPoint: .bottomTrailing)
                CourtBackdrop()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 19))
        .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(Theme.mint.opacity(0.17)) }
    }

    private func fixtureRow(_ fixture: Fixture) -> some View {
        HStack(spacing: 8) {
            Text(fixtureDate(fixture.date)).foregroundStyle(Theme.muted).font(.system(size: 10))
                .frame(width: 57, alignment: .leading)
            Text(team.name + " vs " + (season.team(fixture.opponent(of: team.id))?.name ?? ""))
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.ink)
                .lineLimit(1)
            Spacer()
            Text(fixture.homeID == team.id ? "主场" : "客场").font(.system(size: 10)).foregroundStyle(Theme.muted)
        }
        .frame(minHeight: 43)
    }

    private func standings(full: Bool) -> some View {
        let ranked = season.standings(team.conference)
        let top = Array(ranked.prefix(3))
        let rows = full ? ranked : top + (top.contains { $0.id == team.id } ? [] : ranked.filter { $0.id == team.id })
        return VStack(spacing: 0) {
            standingRow(rank: "#", name: "球队", record: "胜–负", rate: "胜率", header: true)
            ForEach(rows) { row in
                let rank = (ranked.firstIndex { $0.id == row.id } ?? 0) + 1
                standingRow(rank: String(rank), name: season.team(row.id)?.name ?? "",
                            record: "\(row.wins)–\(row.losses)",
                            rate: row.winRate.formatted(.number.precision(.fractionLength(3))),
                            ours: row.id == team.id)
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 5).deskCard()
    }

    private func standingRow(rank: String, name: String, record: String, rate: String, header: Bool = false,
                             ours: Bool = false) -> some View {
        HStack(spacing: 4) {
            Text(rank).frame(width: 26, alignment: .leading)
            Text(name).fontWeight(header ? .regular : .semibold)
            Spacer(minLength: 4)
            Text(record).frame(width: 50, alignment: .leading)
            Text(rate).frame(width: 47, alignment: .trailing)
        }
        .font(.system(size: header ? 10 : 12))
        .monospacedDigit().foregroundStyle(ours ? Theme.mint : header ? Theme.muted : Theme.ink)
        .padding(.horizontal, 7).frame(minHeight: header ? 26 : 34)
        .background(ours ? Theme.active : .clear, in: RoundedRectangle(cornerRadius: 8))
    }
}
