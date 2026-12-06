import BMCore
import SwiftUI

private enum TradeSection: String, CaseIterable {
    case desk = "交易台"
    case received = "收到报价"
    case history = "交易记录"
}

@MainActor
struct TradeDesk: View {
    private enum Editor: String, Identifiable {
        case teams, assets
        var id: String { rawValue }
    }

    let season: Season
    let team: Team
    @ObservedObject var game: GameController
    @State private var partnerID = 26
    @State private var outgoing: Set<Int> = []
    @State private var incoming: Set<Int> = []
    @State private var editor: Editor?
    @State private var confirm = false
    @State private var section: TradeSection = .desk

    private var ours: [Player] { season.roster(team.id) }
    private var theirs: [Player] { season.roster(partnerID) }
    private var sent: [Player] { ours.filter { outgoing.contains($0.id) } }
    private var received: [Player] { theirs.filter { incoming.contains($0.id) } }
    private var offer: TradeOffer { TradeOffer(partnerID: partnerID, outgoingIDs: outgoing, incomingIDs: incoming) }
    private var evaluation: TradeEvaluation? { try? season.evaluate(offer) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DeskHeader(overline: team.code + " / 交易", title: "交易", subtitle: deadlineSubtitle)
            sectionPicker
            if section == .desk {
                if let partner = season.team(partnerID) {
                    SectionBar(title: "交易筹码", detail: "更换球队 ›") { editor = .teams }
                    HStack(alignment: .top, spacing: 8) {
                        assetPanel(team, label: "我方送出", players: sent)
                        assetPanel(partner, label: "对方送出", players: received, warm: true)
                    }
                    SectionBar(title: "薪资检查", detail: "金额：美元")
                    salaryCheck
                    acceptance
                    HStack(spacing: 8) {
                        DeskButton("调整筹码", icon: "slider.horizontal.3") { editor = .assets }
                        DeskButton("提交报价", icon: "arrow.left.arrow.right", primary: true) { confirm = true }
                            .disabled(game.busy || evaluation == nil || evaluation?.problem != nil)
                    }
                    Text("接受意向仅为 AI 评估，不代表交易达成。").font(.system(size: 10))
                        .foregroundStyle(Theme.muted).frame(maxWidth: .infinity)
                }
            } else {
                placeholder("将在 M4 做")
            }
        }
        .onAppear { keepOwnedAssets() }
        .onChange(of: ours.map(\.id)) { _ in keepOwnedAssets() }
        .sheet(item: $editor) { open in
            NavigationStack {
                switch open {
                case .teams:
                    List(season.teams.filter { $0.id != team.id }) { partner in
                        Button {
                            if partnerID != partner.id {
                                partnerID = partner.id
                                incoming.removeAll()
                            }
                            editor = nil
                        } label: {
                            HStack {
                                TeamMark(team: partner, warm: true, size: 28)
                                Text(partner.city + partner.name)
                                Spacer()
                                if partner.id == partnerID { Image(systemName: "checkmark") }
                            }
                        }
                    }
                    .navigationTitle("选择交易对象")
                    .toolbar { Button("取消") { editor = nil } }
                case .assets:
                    List {
                        Section(team.name + " · 我方送出") {
                            ForEach(ours.sorted { $0.rating > $1.rating }) { item in
                                assetRow(item, checked: outgoing.contains(item.id)) { toggle(item.id, in: &outgoing) }
                            }
                        }
                        Section((season.team(partnerID)?.name ?? "") + " · 对方送出") {
                            ForEach(theirs.sorted { $0.rating > $1.rating }) { item in
                                assetRow(item, checked: incoming.contains(item.id)) { toggle(item.id, in: &incoming) }
                            }
                        }
                    }
                    .navigationTitle("选择交易筹码")
                    .toolbar { Button("完成") { editor = nil } }
                }
            }
        }
        .confirmationDialog("提交这份报价？", isPresented: $confirm, titleVisibility: .visible) {
            Button("提交报价") {
                let proposal = offer
                Task { await game.submit(proposal) }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("对方接受后，双方名单和相关轮换会立即更新并存档。")
        }
    }

    private var deadlineSubtitle: String {
        let deadline = season.leagueCalendar.tradeDeadlineDay
        guard season.day <= deadline else { return "交易截止日已过" }
        return "交易截止日 " + fixtureDate(season.leagueCalendar.date(of: deadline)) + " · 还有 \(deadline - season.day) 天"
    }

    private var sectionPicker: some View {
        HStack(spacing: 6) {
            ForEach(TradeSection.allCases, id: \.self) { item in
                let selected = section == item
                Button {
                    section = item
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(selected ? Theme.onAccent : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(selected ? Theme.mint : Theme.panel, in: Capsule())
                        .overlay { Capsule().strokeBorder(selected ? Theme.accentBorder : Theme.line) }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func placeholder(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, minHeight: 110)
            .deskCard()
    }

    private func assetPanel(_ team: Team, label: String, players: [Player], warm: Bool = false) -> some View {
        Button { editor = .assets } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    TeamMark(team: team, warm: warm, size: 29)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(team.name).font(.system(size: 13, weight: .bold)).lineLimit(1)
                        Text(label).font(.system(size: 10)).foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "plus").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.muted)
                }
                Divider().background(Theme.line)
                if players.isEmpty {
                    Text("＋ 添加球员").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(warm ? Theme.gold : Theme.mint)
                        .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
                } else {
                    ForEach(players) { player in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(player.name).font(.system(size: 11, weight: .bold)).lineLimit(1)
                            Text(player.position.code + " · " + money(player.salary))
                                .font(.system(size: 10)).foregroundStyle(Theme.muted).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                    }
                }
                Divider().background(Theme.line)
                HStack(spacing: 2) {
                    Text("送出薪资").font(.system(size: 9)).foregroundStyle(Theme.muted)
                    Spacer(minLength: 0)
                    Text(money(players.reduce(0) { $0 + $1.salary }))
                        .font(.system(size: 12, weight: .bold)).monospacedDigit().lineLimit(1)
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(10).deskCard(warm ? Theme.warm : Theme.green)
        }
        .buttonStyle(.plain)
    }

    private var salaryCheck: some View {
        let difference = evaluation?.netSalary ?? 0
        return VStack(spacing: 0) {
            checkRow("我方送出 / 获得", money(sent.reduce(0) { $0 + $1.salary }) + " / " + money(received.reduce(0) { $0 + $1.salary }))
            Divider().background(Theme.line)
            checkRow("我方净薪资变化", evaluation == nil ? "—" : (difference > 0 ? "+" : "") + money(difference))
            Divider().background(Theme.line)
            checkRow("游戏内交易限制", evaluation.map { $0.problem == nil ? "✓  通过" : "未通过" } ?? "待选筹码",
                     color: evaluation.map { $0.problem == nil ? Theme.win : Theme.gold } ?? Theme.muted)
        }
        .padding(.horizontal, 11).padding(.vertical, 4).deskCard()
    }

    private var acceptance: some View {
        let chance = evaluation?.acceptance ?? 0
        let note: String
        if evaluation == nil { note = "请选择双方筹码，查看对方接受意向。" }
        else if let problem = evaluation?.problem { note = problem }
        else if chance >= 55 { note = "对方愿意考虑；提交后才能确定结果。" }
        else { note = "对方兴趣不高，调整筹码可提高接受意向。" }
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("对方接受意向").font(.system(size: 13, weight: .bold))
                Spacer()
                Text(evaluation == nil ? "—" : "\(chance)%")
                    .font(.system(size: 24, weight: .heavy)).monospacedDigit().foregroundStyle(Theme.mint)
            }
            GeometryReader { geometry in
                Capsule().fill(Theme.background)
                    .overlay(alignment: .leading) {
                        Capsule().fill(LinearGradient(colors: [Theme.active, Theme.mint], startPoint: .leading, endPoint: .trailing))
                            .frame(width: geometry.size.width * CGFloat(chance) / 100)
                    }
            }
            .frame(height: 6)
            .accessibilityHidden(true)
            Text(note).font(.system(size: 11)).foregroundStyle(Theme.muted)
        }
        .padding(12).deskCard(Theme.green)
    }

    private func checkRow(_ title: String, _ detail: String, color: Color = Theme.ink) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.muted)
            Spacer()
            Text(detail).foregroundStyle(color).fontWeight(.semibold).monospacedDigit().lineLimit(1)
        }
        .font(.system(size: 11)).frame(minHeight: 35)
    }

    private func assetRow(_ player: Player, checked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(player.name).font(.subheadline.bold()).foregroundStyle(Theme.ink)
                    Text("\(player.position.code) · 评分 \(player.rating) · \(money(player.salary))")
                        .font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(checked ? Theme.mint : Theme.muted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func keepOwnedAssets() {
        outgoing.formIntersection(Set(ours.map(\.id)))
        incoming.formIntersection(Set(theirs.map(\.id)))
    }

    private func toggle(_ id: Int, in values: inout Set<Int>) {
        if !values.insert(id).inserted { values.remove(id) }
    }
}
