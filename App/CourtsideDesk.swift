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
    @State private var pauseAtTwoMinutes = false
    @State private var choosingPressure = false
    @State private var choosingMinutes = false
    @State private var timing = PeriodPlan.Timing.normal
    @State private var foul = false

    private var played: GameResult? { season.courtside?.result }
    private var home: Bool { team.id == fixture.homeID }
    private var own: BoxScore? { home ? played?.home : played?.away }
    private var other: BoxScore? { home ? played?.away : played?.home }
    private var period: Int { season.courtside?.nextPeriod ?? 1 }
    private var inClutch: Bool { season.courtside?.inPossessionMode == true }
    private var offense: Bool { season.courtside?.attackingTeamID == team.id }
    private var advanceTitle: String {
        if foul { return "执行犯规" }
        if inClutch { return offense ? "执行进攻" : "执行防守" }
        return period >= 4 && pauseAtTwoMinutes ? "打到 2:00" : "开始" + periodTitle
    }
    private var saveHint: String {
        if game.busy { return game.status }
        if foul { return "仅本回合生效 · 每回合自动保存" }
        if inClutch { return "每回合自动保存 · 罚球随本次出手结算" }
        return played == nil ? "每节自动保存 · 战术仅本场有效" : "本节已保存 · 返回启动页后可继续"
    }
    private var periodTitle: String { period <= 4 ? "第 \(period) 节" : "加时 \(period - 4)" }
    private var rotation: [Player] { season.courtsideRotation }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                DeskBackButton(action: leave)
                Spacer()
                Text("临场执教").font(.headline)
                Spacer()
                Button("重置") {
                    plan = PeriodPlan(pace: inClutch ? plan.pace : .normal)
                    timing = .normal
                    foul = false
                }
                    .font(.subheadline.bold()).foregroundStyle(Theme.mint)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("恢复教练默认战术")
            }
            .padding(.vertical, 4)
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        scoreboard.id("score")
                        if inClutch, let stop = season.courtside {
                            possessionCard(stop)
                        } else {
                            if period >= 4 {
                                Toggle("最后两分钟逐回合指挥", isOn: $pauseAtTwoMinutes)
                                    .font(.subheadline.bold())
                                    .tint(Theme.mint)
                                    .padding(.horizontal, 14).frame(minHeight: 54).deskCard()
                                    .accessibilityIdentifier("coach-clutch")
                            }
                            if let own, let other { report(own, other) }
                        }
                        tactics
                        if inClutch, let own, let other { report(own, other) }
                        playerTable
                    }
                    .padding(.bottom, 16)
                }
                .onChange(of: period) { _ in
                    plan = season.courtside?.currentPlan ?? PeriodPlan()
                    proxy.scrollTo("score", anchor: .top)
                }
                .onChange(of: season.courtside?.nextPossession) { _ in
                    plan.starterMinutes = nil
                    timing = .normal
                    foul = false
                    proxy.scrollTo("score", anchor: .top)
                }
            }
            VStack(spacing: 8) {
                Text(saveHint)
                    .font(.caption).foregroundStyle(Theme.muted)
                HStack(spacing: 10) {
                    DeskButton("托管完赛", icon: "forward.end.fill") { confirmFinish = true }
                        .accessibilityIdentifier("coach-finish")
                    DeskButton(advanceTitle, icon: "play.fill", primary: true) { advance(false) }
                        .accessibilityIdentifier("coach-next")
                }
            }
            .padding(.vertical, 10)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 16)
        .frame(maxWidth: 540)
        .disabled(game.busy)
        .onAppear {
            plan = season.courtside?.currentPlan ?? PeriodPlan()
            pauseAtTwoMinutes = inClutch
        }
        .swipeBackToDismiss(enabled: !game.busy, leave)
        .sheet(isPresented: $choosingPressure) { pressurePicker }
        .sheet(isPresented: $choosingMinutes) {
            RotationSheet(title: periodTitle, pairs: season.courtsidePairs, players: rotation,
                          box: own, selection: plan.starterMinutes ?? [:]) { minutes in
                plan.starterMinutes = minutes.isEmpty ? nil : minutes
            }
        }
        .alert("托管到终场？", isPresented: $confirmFinish) {
            Button("取消", role: .cancel) {}
            Button("确认托管") { advance(true) }
        } message: {
            Text("剩余时间和加时沿用当前战术，不再暂停。轮换调整仅本节生效，取消本回合的出手时机和战术犯规指令。")
        }
    }

    private func leave() {
        guard !game.busy else { return }
        if played != nil { game.showLaunchHome = true }
        game.showCourtside = false
    }

    private func advance(_ finish: Bool) {
        let number = period
        let possession = season.courtside?.nextPossession
        let pause = number >= 4 && pauseAtTwoMinutes && !finish
        var decision = plan
        if !finish && offense && timing != .normal { decision.timing = timing }
        if !finish && foul { decision.tacticalFoul = true }
        Task { await game.coachPeriod(fixture, period: number, plan: decision, finish: finish,
                                      pauseAtTwoMinutes: pause, possession: possession) }
    }

    private func possessionCard(_ stop: CourtsideBreak) -> some View {
        let seconds = stop.secondsLeft
        let diff = (own?.points ?? 0) - (other?.points ?? 0)
        let status = diff == 0 ? "打平" : (diff > 0 ? "领先 \(diff) 分" : "落后 \(-diff) 分")
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
                    .font(.system(size: 23, weight: .heavy, design: .rounded)).monospacedDigit()
                    .accessibilityIdentifier("coach-clock")
                Text(offense ? "我方进攻" : "我方防守")
                    .foregroundStyle(offense ? Theme.mint : Theme.gold)
                Spacer()
                Text(status)
            }
            .font(.subheadline.bold())
            if let last = stop.result.playByPlay.last {
                let events = stop.result.playByPlay.reversed().prefix { $0.clockSeconds == last.clockSeconds }
                ForEach(Array(events.reversed())) { event in
                    Text((event.primaryPlayerName.map { $0 + " · " } ?? "") + event.text)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(event.teamID == team.id ? Theme.mint : Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14).deskCard()
    }

    private var scoreboard: some View {
        VStack(spacing: 10) {
            HStack {
                Text((season.postseasonRoundLabel(for: fixture) ?? "常规赛") + " · " + fixtureDate(fixture.date))
                    .font(.caption.weight(.medium)).foregroundStyle(Theme.muted)
                Spacer()
                Badge(title: periodTitle + (inClutch ? " · 关键回合" : " · 布置战术"))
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
            if !inClutch || offense { choices("进攻", $plan.attack) }
            if offense, season.courtside?.canChooseTiming == true { choices("时机", $timing) }
            if !inClutch || !offense { choices("防守", $plan.defense) }
            if !inClutch { choices("节奏", $plan.pace) }
            if !inClutch || offense { scorerMenu }
            if !inClutch || !offense {
                Button { choosingPressure = true } label: {
                    let target = season.courtsideOpponents.first { $0.id == plan.pressureID }
                    assignment("重点盯防", name: target?.name ?? "不指定")
                }
                .accessibilityIdentifier("coach-pressure")
            }
            if !inClutch, !season.courtsidePairs.isEmpty {
                Button { choosingMinutes = true } label: {
                    assignment("本节轮换", name: plan.starterMinutes.map { "已调整 \($0.count) 个位置" } ?? "默认分配")
                }
                .accessibilityIdentifier("coach-rotation")
            }
            if let outcome = season.courtside?.foulOutcome(for: team.id) {
                Toggle(isOn: $foul) {
                    HStack {
                        Text("战术犯规").font(.subheadline.bold())
                        Spacer(minLength: 4)
                        Text("\(TacticalFoul.seconds) 秒 · \(outcome.rawValue)").font(.caption.bold())
                    }
                    .foregroundStyle(foul ? Theme.gold : Theme.ink)
                }
                .tint(Theme.gold)
                .padding(.horizontal, 12).frame(minHeight: 52)
                .background(foul ? Theme.warm : Theme.tab, in: RoundedRectangle(cornerRadius: 10))
                .accessibilityIdentifier("coach-foul")
            }
            if !foul {
                Text(guidance)
                    .font(.caption).foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14).deskCard()
    }

    private var scorerMenu: some View {
        Menu {
            Button("自动分配") { plan.scorerID = nil }
            ForEach(rotation) { player in
                Button("\(player.position.code) · \(player.name) · \(player.rating)") { plan.scorerID = player.id }
            }
        } label: {
            assignment("主攻手", name: rotation.first(where: { $0.id == plan.scorerID })?.name ?? "自动分配")
        }
        .accessibilityIdentifier("coach-scorer")
    }

    private func assignment(_ label: String, name: String) -> some View {
        HStack {
            Text(label).foregroundStyle(Theme.ink)
            Spacer(minLength: 8)
            Text(name).lineLimit(1).minimumScaleFactor(0.75)
            Image(systemName: "chevron.up.chevron.down").font(.caption)
        }
        .font(.subheadline.bold()).foregroundStyle(Theme.mint)
        .frame(minHeight: 44).contentShape(Rectangle())
    }

    private var pressurePicker: some View {
        let candidates = season.courtsideOpponents
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("协防会压低目标的投篮命中率，但他的队友更容易获得空位。")
                        .font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    Button {
                        plan.pressureID = nil
                        choosingPressure = false
                    } label: {
                        HStack {
                            Text("不指定").font(.subheadline.bold())
                            Spacer()
                            selectionMark(plan.pressureID == nil)
                        }
                        .padding(.horizontal, 14).frame(minHeight: 50).deskCard()
                    }
                    .accessibilityIdentifier("pressure-clear")
                    Text(other == nil ? "按进攻能力排序 · 未出场时自动取消" : "本场轮换 · 按得分排序")
                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                    VStack(spacing: 0) {
                        ForEach(candidates) { player in
                            if player.id != candidates.first?.id { Divider() }
                            pressureOption(player)
                        }
                    }
                    .padding(.horizontal, 14).deskCard()
                }
                .buttonStyle(.plain)
                .padding(16).frame(maxWidth: 540)
            }
            .background(Theme.background)
            .foregroundStyle(Theme.ink)
            .navigationTitle("重点盯防 · \(opponent.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { choosingPressure = false }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func pressureOption(_ player: Player) -> some View {
        let line = other?.players.first { $0.id == player.id }
        return Button {
            plan.pressureID = player.id
            choosingPressure = false
        } label: {
            HStack(spacing: 10) {
                PlayerThumb(playerID: player.id, name: player.name, imageID: player.imageID, width: 36, height: 44)
                VStack(alignment: .leading, spacing: 5) {
                    Text(player.name).font(.subheadline.bold())
                    if let line {
                        Text("\(line.points) 分 · 投篮 \(line.made)/\(line.attempted) · 三分 \(line.threeMade)/\(line.threeAttempted)")
                    } else {
                        Text("\(player.position.code) · 内线 \(player.interior) · 外线 \(player.perimeter)")
                    }
                }
                .font(.caption).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                selectionMark(player.id == plan.pressureID)
            }
            .padding(.vertical, 10).contentShape(Rectangle())
        }
        .accessibilityIdentifier("pressure-player-\(player.id)")
    }

    private func selectionMark(_ selected: Bool) -> some View {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(selected ? Theme.mint : Theme.muted)
            .font(.title3)
    }

    private var guidance: String {
        var coverage: String
        switch plan.defense {
        case .balanced: coverage = "均衡防守，兼顾篮下与外线。"
        case .protectRim: coverage = "收缩保护篮下，对方三分更容易命中。"
        case .closeOut: coverage = "压低对方三分命中率，篮下更容易失守。"
        }
        if plan.pressureID != nil { coverage += "重点盯防会给其他人留空位。" }
        if inClutch {
            guard offense else { return coverage }
            guard let stop = season.courtside, stop.canChooseTiming else { return "本回合节奏沿用本节设置。" }
            if timing == .normal { return "抢攻可争取更多时间，压时间可减少对手的进攻机会。仅本回合生效。" }
            let seconds = stop.timingCost(timing)
            let remaining = stop.secondsLeft - seconds
            let clock = remaining == 0 ? "本节结束" : String(format: "还剩 %d:%02d", remaining / 60, remaining % 60)
            return "\(timing.rawValue)用时 \(seconds) 秒，\(clock)。" + (seconds <= 5 ? "仓促出手会降低命中率。" : "仅本回合生效。")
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

private struct RotationSheet: View {
    let title: String
    let pairs: [PeriodRotation]
    let players: [Player]
    let box: BoxScore?
    @State var selection: [Int: Int]
    let apply: ([Int: Int]) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("加减首发时间，替补自动补足。仅本节生效。")
                        .font(.subheadline).foregroundStyle(Theme.muted)
                    ForEach(pairs) { pair in
                        let minutes = selection[pair.id] ?? pair.baseline
                        VStack(spacing: 10) {
                            HStack {
                                Text(pair.position.code).bold().foregroundStyle(Theme.mint)
                                Spacer()
                                if minutes == pair.baseline {
                                    Text("默认").foregroundStyle(Theme.muted)
                                } else {
                                    Text("首发 \(minutes > pair.baseline ? "+" : "")\(minutes - pair.baseline) 分钟")
                                        .foregroundStyle(Theme.gold)
                                }
                            }
                            .font(.caption.bold())
                            HStack(spacing: 10) {
                                VStack(spacing: 12) {
                                    row(pair.starterID, role: "首发", minutes: minutes)
                                    row(pair.reserveID, role: "替补", minutes: pair.duration - minutes)
                                }
                                HStack(spacing: 0) {
                                    step(pair, to: minutes - 1, increase: false)
                                    Divider().frame(height: 20)
                                    step(pair, to: minutes + 1, increase: true)
                                }
                                .background(Theme.background, in: RoundedRectangle(cornerRadius: 12))
                            }
                        }
                        .padding(14).deskCard()
                    }
                    Button("恢复本节默认轮换") { selection.removeAll() }
                        .font(.subheadline.bold()).foregroundStyle(Theme.mint)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .padding(16).frame(maxWidth: 540)
            }
            .background(Theme.background)
            .foregroundStyle(Theme.ink)
            .navigationTitle(title + " · 轮换")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { apply(selection); dismiss() }.accessibilityIdentifier("rotation-apply")
                }
            }
        }
    }

    private func row(_ id: Int, role: String, minutes: Int) -> some View {
        HStack(spacing: 5) {
            Text(players.first { $0.id == id }?.name ?? "—").font(.subheadline.bold())
                .frame(maxWidth: .infinity, alignment: .leading)
            if let line = box?.players.first(where: { $0.id == id }) {
                Text("\(line.fouls)犯").foregroundStyle(line.fouls >= 4 ? Theme.gold : Theme.muted)
            }
            Text(role).foregroundStyle(Theme.muted)
            Text("\(minutes)′").font(.body.bold()).monospacedDigit().foregroundStyle(Theme.mint)
                .frame(width: 28, alignment: .trailing)
        }
        .font(.caption).lineLimit(1).minimumScaleFactor(0.7)
    }

    private func step(_ pair: PeriodRotation, to value: Int, increase: Bool) -> some View {
        let enabled = pair.range.contains(value)
        return Button {
            selection[pair.id] = value == pair.baseline ? nil : value
        } label: {
            Image(systemName: increase ? "plus" : "minus")
                .font(.headline).foregroundStyle(enabled ? Theme.mint : Theme.muted.opacity(0.35))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!enabled)
        .accessibilityLabel("\(pair.position.code) 首发" + (increase ? "加一分钟" : "减一分钟"))
        .accessibilityIdentifier("rotation-\(pair.position.code)-" + (increase ? "plus" : "minus"))
    }
}
