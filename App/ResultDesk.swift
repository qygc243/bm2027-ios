import BMCore
import SwiftUI

@MainActor
struct ResultDesk: View {
    let season: Season
    let team: Team
    let result: GameResult
    @Environment(\.dismiss) private var dismiss
    @State private var showingOpponent = false
    @State private var reviewing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            DeskHeader(overline: team.code + " / 赛后报告", title: "比赛结果",
                       subtitle: fixtureDate(result.fixture.date) + " · 常规赛 · " + (season.team(result.home.teamID)?.city ?? ""),
                       control: "完成", icon: "xmark") { dismiss() }
            if let home = season.team(result.home.teamID), let away = season.team(result.away.teamID) {
                scoreboard(result, home: home, away: away)
                if let player = result.playerOfGame { standout(player) }
                let selected = showingOpponent ? result.fixture.opponent(of: team.id) : team.id
                let box = selected == result.home.teamID ? result.home : result.away
                SectionBar(title: "技术统计", detail: (season.team(selected)?.name ?? "") + " ⇄") {
                    showingOpponent.toggle()
                }
                boxScore(box)
                DeskButton("分节回顾", icon: "play.fill", primary: true) { reviewing = true }
                    .sheet(isPresented: $reviewing) {
                        PeriodReview(result: result, home: home, away: away)
                    }
            }
        }
    }

    private func scoreboard(_ result: GameResult, home: Team, away: Team) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text("FINAL / 全场结束").font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1).foregroundStyle(Theme.mint)
                Spacer()
                Badge(title: (result.winnerID == home.id ? home.name : away.name) + "胜", warm: result.winnerID != team.id)
            }
            HStack(spacing: 5) {
                TeamTile(team: home)
                HStack(spacing: 4) {
                    Text(String(result.home.points)).foregroundStyle(result.winnerID == home.id ? Theme.mint : Theme.ink)
                    Text(":").foregroundStyle(Theme.muted).font(.system(size: 20, weight: .semibold))
                    Text(String(result.away.points)).foregroundStyle(result.winnerID == away.id ? Theme.mint : Theme.ink)
                }
                .font(.system(size: 37, weight: .heavy)).tracking(-1.8).monospacedDigit()
                .fixedSize(horizontal: true, vertical: false)
                TeamTile(team: away, warm: true)
            }
            .padding(.vertical, 3)
            Divider().background(Theme.line)
            periodRow("球队", values: ["第一节", "第二节", "第三节", "第四节"] + (result.home.periods.count > 4 ? ["加时"] : []) + ["总分"], header: true)
            periodRow(home.code, values: quarterValues(result.home))
            periodRow(away.code, values: quarterValues(result.away))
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

    private func quarterValues(_ box: BoxScore) -> [String] {
        box.periods.prefix(4).map(String.init) +
            (box.periods.count > 4 ? [String(box.periods.dropFirst(4).reduce(0, +))] : []) + [String(box.points)]
    }

    private func periodRow(_ title: String, values: [String], header: Bool = false) -> some View {
        HStack(spacing: 3) {
            Text(title).frame(width: 38, alignment: .leading).fontWeight(.semibold)
            ForEach(values.indices, id: \.self) { i in
                Text(values[i]).frame(maxWidth: .infinity)
                    .foregroundStyle(!header && i == values.count - 1 ? Theme.mint : Theme.muted)
                    .lineLimit(1).minimumScaleFactor(0.65)
            }
        }
        .font(.system(size: 10)).monospacedDigit()
    }

    private func standout(_ player: PlayerLine) -> some View {
        HStack(spacing: 9) {
            PlayerCard(playerID: player.playerID, name: player.name, width: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(player.name).font(.system(size: 13, weight: .bold)).lineLimit(1)
                Text("\(player.points) 分 · \(player.rebounds) 篮板 · \(player.assists) 助攻")
                    .font(.system(size: 11)).foregroundStyle(Theme.muted)
            }
            Spacer()
            Badge(title: "本场最佳")
        }
        .padding(10).deskCard()
    }

    private func boxScore(_ box: BoxScore) -> some View {
        VStack(spacing: 0) {
            statRow("球员", values: ["分钟", "得分", "篮板", "助攻", "投篮"], header: true)
            ForEach(box.players.filter { $0.minutes > 0 }) { player in
                Divider().background(Theme.line)
                statRow(player.name, playerID: player.playerID,
                        values: [String(player.minutes), String(player.points), String(player.rebounds),
                                 String(player.assists), "\(player.made)–\(player.attempted)"])
            }
            Divider().background(Theme.line)
            statRow("全队合计", values: [String(box.minutes), String(box.points), String(box.rebounds),
                                           String(box.assists), "\(box.made)–\(box.attempted)"], total: true)
        }
        .padding(.horizontal, 10).padding(.vertical, 3).deskCard()
    }

    private func statRow(_ name: String, playerID: Int? = nil, values: [String],
                         header: Bool = false, total: Bool = false) -> some View {
        HStack(spacing: 4) {
            HStack(spacing: 6) {
                if let playerID {
                    PlayerThumb(playerID: playerID, name: name, width: 30, height: 36)
                }
                Text(name).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(values.indices, id: \.self) { i in
                Text(values[i]).frame(width: i == 4 ? 39 : 28, alignment: .trailing)
                    .foregroundStyle(!header && i == 1 ? Theme.mint : header ? Theme.muted : Theme.ink)
                    .fontWeight(!header && i == 1 ? .bold : total ? .semibold : .regular)
            }
        }
        .font(.system(size: header ? 10 : 11, weight: total ? .semibold : .regular))
        .foregroundStyle(header ? Theme.muted : Theme.ink)
        .monospacedDigit().frame(minHeight: header ? 26 : playerID == nil ? 31 : 44)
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
