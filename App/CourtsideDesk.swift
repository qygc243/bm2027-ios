import BMCore
import SwiftUI

@MainActor
struct CourtsideDesk: View {
    let season: Season
    let fixture: Fixture
    let team: Team
    let opponent: Team
    @ObservedObject var game: GameController
    @State private var plan = PeriodPlan()
    @State private var confirmFinish = false
    @State private var showOpponent = true

    private var played: GameResult? { season.courtside?.result }
    private var home: Bool { team.id == fixture.homeID }
    private var own: BoxScore? { home ? played?.home : played?.away }
    private var other: BoxScore? { home ? played?.away : played?.home }
    private var period: Int { (season.courtside?.plans.count ?? 0) + 1 }
    private var periodTitle: String { period <= 4 ? "第 \(period) 节" : "加时 \(period - 4)" }
    private var rotation: [Player] { season.courtsideRotation }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                DeskBackButton(action: leave)
                Spacer()
                Text("临场执教").font(.headline)
                Spacer()
                Button("重置") { plan = PeriodPlan() }
                    .font(.subheadline.bold()).foregroundStyle(Theme.mint)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("恢复教练默认战术")
            }
            .padding(.vertical, 4)
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        scoreboard.id("score")
                        if let own, let other { report(own, other) }
                        tactics
                        playerTable
                    }
                    .padding(.bottom, 16)
                }
                .onChange(of: period) { _ in proxy.scrollTo("score", anchor: .top) }
            }
            VStack(spacing: 8) {
                Text(game.busy ? game.status : (played == nil ? "每节自动保存 · 战术仅本场有效" : "本节已保存 · 返回启动页后可继续"))
                    .font(.caption).foregroundStyle(Theme.muted)
                HStack(spacing: 10) {
                    DeskButton("托管完赛", icon: "forward.end.fill") { confirmFinish = true }
                        .accessibilityIdentifier("coach-finish")
                    DeskButton("开始" + periodTitle, icon: "play.fill", primary: true) { advance(false) }
                        .accessibilityIdentifier("coach-next")
                }
            }
            .padding(.vertical, 10)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 16)
        .frame(maxWidth: 540)
        .disabled(game.busy)
        .onAppear { plan = season.courtside?.plans.last ?? PeriodPlan() }
        .swipeBackToDismiss(enabled: !game.busy, leave)
        .alert("托管到终场？", isPresented: $confirmFinish) {
            Button("取消", role: .cancel) {}
            Button("确认托管") { advance(true) }
        } message: {
            Text("剩余时间和加时都将沿用当前战术，不再暂停。")
        }
    }

    private func leave() {
        guard !game.busy else { return }
        if played != nil { game.showLaunchHome = true }
        game.showCourtside = false
    }

    private func advance(_ finish: Bool) {
        let number = period
        Task { await game.coachPeriod(fixture, period: number, plan: plan, finish: finish) }
    }

    private var scoreboard: some View {
        VStack(spacing: 10) {
            HStack {
                Text((season.postseasonRoundLabel(for: fixture) ?? "常规赛") + " · " + fixtureDate(fixture.date))
                    .font(.caption.weight(.medium)).foregroundStyle(Theme.muted)
                Spacer()
                Badge(title: periodTitle + " · 布置战术")
            }
            HStack(spacing: 8) {
                TeamTile(team: home ? team : opponent, warm: !home)
                VStack(spacing: 4) {
                    Text("\(played?.home.points ?? 0) : \(played?.away.points ?? 0)")
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.64)
                    Text(home ? "我方主场" : "我方客场").font(.caption).foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity).layoutPriority(1)
                TeamTile(team: home ? opponent : team, warm: home)
            }
            if let own, let other {
                HStack {
                    ForEach(own.periods.indices.suffix(6), id: \.self) { i in
                        VStack(spacing: 2) {
                            Text(i < 4 ? "Q\(i + 1)" : "OT\(i - 3)").foregroundStyle(Theme.muted)
                            Text(home ? "\(own.periods[i])–\(other.periods[i])" : "\(other.periods[i])–\(own.periods[i])")
                                .foregroundStyle(own.periods[i] > other.periods[i] ? Theme.mint : Theme.ink)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.65)
            }
        }
        .padding(14)
        .background(LinearGradient(colors: [Theme.green, Theme.panel], startPoint: .topLeading,
                                   endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 19))
        .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(Theme.accentBorder) }
    }

    private var playerTable: some View {
        VStack(spacing: 0) {
            HStack {
                Text(played == nil ? "赛前球探" : "球员表现").font(.subheadline.bold())
                Spacer()
                Button { showOpponent.toggle() } label: {
                    Label(showOpponent ? opponent.name : team.name, systemImage: "arrow.left.arrow.right")
                        .foregroundStyle(Theme.mint).frame(minHeight: 44)
                }
            }
            if let box = showOpponent ? other : own {
                playerRow("球员", "得分", "投篮", "三分").foregroundStyle(Theme.muted)
                ForEach(box.players.sorted { $0.points > $1.points }) { line in
                    Divider().overlay(Theme.line)
                    playerRow(line.name, "\(line.points)", "\(line.made)/\(line.attempted)", "\(line.threeMade)/\(line.threeAttempted)")
                }
            } else {
                let squad = showOpponent ? season.roster(opponent.id).filter { $0.injuryState == 0 } : rotation
                playerRow("重点球员", "内线", "外线", "进攻").foregroundStyle(Theme.muted)
                ForEach(squad.sorted { $0.offense > $1.offense }.prefix(3)) { player in
                    Divider().overlay(Theme.line)
                    playerRow(player.name, "\(player.interior)", "\(player.perimeter)", "\(player.offense)")
                }
            }
        }
        .font(.system(size: 12, weight: .semibold)).monospacedDigit()
        .padding(.horizontal, 14).padding(.bottom, 8).deskCard()
    }

    private func report(_ own: BoxScore, _ other: BoxScore) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text("累计战况").font(.subheadline.bold())
                Spacer()
                Text("篮下").frame(width: 50)
                Text("三分").frame(width: 50)
                Text("失误").frame(width: 36)
            }
            .foregroundStyle(Theme.muted)
            ForEach([own, other], id: \.teamID) { box in
                HStack {
                    Text(box.teamID == team.id ? team.name : opponent.name)
                        .foregroundStyle(box.teamID == team.id ? Theme.mint : Theme.gold)
                    Spacer()
                    Text("\(box.insideMade)/\(box.insideAttempted)").frame(width: 50)
                    Text("\(box.threeMade)/\(box.threeAttempted)").frame(width: 50)
                    Text("\(box.turnovers)").frame(width: 36)
                }
            }
        }
        .font(.system(size: 13, weight: .semibold)).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.75)
        .padding(14).deskCard()
    }

    private var tactics: some View {
        VStack(spacing: 9) {
            choices("进攻", $plan.attack)
            choices("防守", $plan.defense)
            choices("节奏", $plan.pace)
            Menu {
                Button("自动分配") { plan.scorerID = nil }
                ForEach(rotation) { player in
                    Button("\(player.position.code) · \(player.name) · \(player.rating)") { plan.scorerID = player.id }
                }
            } label: {
                HStack {
                    Text("主攻手").foregroundStyle(Theme.ink)
                    Spacer()
                    Text(rotation.first(where: { $0.id == plan.scorerID })?.name ?? "自动分配")
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .font(.subheadline.bold()).foregroundStyle(Theme.mint)
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityIdentifier("coach-scorer")
            Text(guidance)
                .font(.caption).foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).deskCard()
    }

    private var guidance: String {
        let coverage: String
        switch plan.defense {
        case .balanced: coverage = "均衡防守，兼顾篮下与外线。"
        case .protectRim: coverage = "收缩保护篮下，对方三分更容易命中。"
        case .closeOut: coverage = "压低对方三分命中率，篮下更容易失守。"
        }
        let pace: String
        switch plan.pace {
        case .normal: pace = "节奏跟随双方阵容。"
        case .fast: pace = "双方各多 \(period > 4 ? 1 : 3) 回合。"
        case .slow: pace = "双方各少 \(period > 4 ? 1 : 3) 回合。"
        }
        return coverage + pace + (plan.scorerID != nil ? "优先给主攻手出手机会。" : "")
    }

    private func choices<T>(_ label: String, _ value: Binding<T>) -> some View
    where T: CaseIterable & RawRepresentable & Hashable, T.RawValue == String {
        HStack(spacing: 5) {
            Text(label).frame(width: 38, alignment: .leading)
            ForEach(Array(T.allCases), id: \.self) { item in
                let active = value.wrappedValue == item
                Button { value.wrappedValue = item } label: {
                    Text(item.rawValue)
                        .foregroundStyle(active ? Theme.mint : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(active ? Theme.active : Theme.background, in: RoundedRectangle(cornerRadius: 11))
                        .overlay {
                            if active { RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.accentBorder) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .font(.system(size: 13, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
    }

    private func playerRow(_ name: String, _ points: String, _ shots: String, _ threes: String) -> some View {
        HStack(spacing: 5) {
            Text(name).frame(maxWidth: .infinity, alignment: .leading)
            Text(points).frame(width: 34)
            Text(shots).frame(width: 45)
            Text(threes).frame(width: 45)
        }
        .lineLimit(1).minimumScaleFactor(0.7).frame(minHeight: 32)
    }
}
