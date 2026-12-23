import BMCore
import SwiftUI

struct ScenarioPortrait: View {
    let player: Player
    let scenarioID: String
    let width: CGFloat
    @EnvironmentObject private var assets: AssetLibrary

    var body: some View {
        Group {
            if let image = assets.scenarioImage(player, scenarioID: scenarioID) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(player.position.code)
                    .font(.system(size: width * 0.36, weight: .black, design: .rounded))
                    .foregroundStyle(Theme.mint)
            }
        }
        .frame(width: width, height: width * 1.32)
        .background(Theme.active)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .accessibilityHidden(true)
    }
}

struct ScenarioPlayerSheet: View {
    let player: Player
    let scenarioID: String
    var select: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    private var skills: [(String, Int)] {
        [("篮下", player.interior), ("中投", player.midRange), ("外线", player.perimeter),
         ("传球", player.passing), ("篮板", player.rebounding), ("抢断", player.steal),
         ("盖帽", player.block), ("身体", player.physique)]
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                ScenarioPortrait(player: player, scenarioID: scenarioID, width: 64)
                VStack(alignment: .leading, spacing: 6) {
                    Text(player.name).font(.headline).foregroundStyle(Theme.ink)
                    Text("\(player.position.code) · \(player.age) 岁 · 潜力 \(PotentialGrade.label(for: player.potential))")
                    Text(player.archetype).foregroundStyle(Theme.mint)
                }.font(.caption.bold())
                Spacer(minLength: 0)
                Text("\(player.rating)").font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(Theme.gold)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(skills, id: \.0) { name, value in
                    HStack {
                        Text(name)
                        ProgressView(value: Double(value), total: 100).tint(value >= 85 ? Theme.gold : Theme.mint)
                        Text("\(value)").foregroundStyle(Theme.ink).monospacedDigit()
                    }.font(.caption.bold()).padding(.horizontal, 5)
                }
            }.padding(.vertical, 10)
            HStack {
                DeskButton("返回", icon: "chevron.left") { dismiss() }
                if let select {
                    DeskButton("选入球队", icon: "checkmark", primary: true) {
                        dismiss()
                        select()
                    }
                }
            }
        }
        .padding(18).foregroundStyle(Theme.muted)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .presentationDetents([.height(360), .large]).presentationDragIndicator(.visible)
    }
}

struct FantasyDraftDesk: View {
    static let checkpointKey = "fantasyDraft.v1." + (ProcessInfo.processInfo.environment["BM_TEST_SAVE_ID"] ?? "local")
    @AppStorage(FantasyDraftDesk.checkpointKey) private var checkpoint = Data()
    @Environment(\.dismiss) private var dismiss
    @State private var draft: FantasyDraft
    let preferredSlot: SaveSlot?
    let onSaved: () -> Void
    @State private var tab = 0
    @State private var position: Position?
    @State private var query = ""
    @State private var starred = false
    @State private var sort = Sort.rating
    @State private var player: Player?
    @State private var chooseSlot = false
    @State private var confirmAuto = false
    @State private var working = false
    @State private var previous: FantasyDraft?
    @State private var saveFailed = false

    private enum Sort: String, CaseIterable {
        case rating = "综合", potential = "潜力", age = "年龄", offense = "进攻", defense = "防守"
        func score(_ p: Player) -> Int {
            switch self {
            case .rating: return p.rating
            case .potential: return p.potential
            case .age: return -p.age
            case .offense: return p.offense
            case .defense: return p.defense
            }
        }
    }

    init(draft: FantasyDraft, preferredSlot: SaveSlot?, onSaved: @escaping () -> Void) {
        _draft = State(initialValue: draft)
        self.preferredSlot = preferredSlot
        self.onSaved = onSaved
    }

    private var team: Team { draft.teams.first { $0.id == draft.options.userTeamID }! }
    private var candidates: [Player] {
        let text = query.trimmingCharacters(in: .whitespaces)
        let ids = draft.favorites
        let filtered = draft.available.filter {
            (position == nil || $0.position == position) && (!starred || ids.contains($0.id))
                && (text.isEmpty || $0.name.localizedCaseInsensitiveContains(text)
                    || $0.englishName.localizedCaseInsensitiveContains(text))
        }
        let order = sort
        if order == .rating { return filtered }
        return filtered.sorted {
            let a = order.score($0), b = order.score($1)
            return a == b ? $0.rating > $1.rating : a > b
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                DeskBackButton()
                Spacer()
                Text("梦幻选秀").font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                Button("撤回") {
                    if let previous {
                        draft = previous
                        self.previous = nil
                        resetBoard()
                    }
                }.font(.subheadline.bold()).foregroundStyle(previous == nil ? Theme.muted : Theme.mint)
                    .disabled(previous == nil).frame(width: 44, height: 44)
            }
            banner
            Picker("选秀视图", selection: $tab) {
                if !draft.isComplete { Text("候选池").tag(0) }
                Text("我的阵容 \(draft.userPicks.count)").tag(1)
                Text("全联盟").tag(2)
            }.pickerStyle(.segmented)
            if tab == 0 && !draft.isComplete {
                filters
                pool
            } else {
                FantasyResults(picks: draft.picks, teams: draft.teams, userID: team.id,
                               onlyUser: tab == 1, newestFirst: !draft.isComplete && tab == 2)
            }
            if draft.isComplete {
                DeskButton("选择存档位 · 开始执教", icon: "play.fill", primary: true) { chooseSlot = true }
                    .accessibilityIdentifier("fantasy-save")
            } else {
                HStack(spacing: 10) {
                    DeskButton(working ? "选人中…" : "自动选完", icon: "forward.end.fill") { confirmAuto = true }
                    DeskButton("球探推荐", icon: "sparkles", primary: true) { player = draft.recommendation() }
                        .accessibilityIdentifier("fantasy-recommend")
                }
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(Theme.background.ignoresSafeArea())
        .disabled(working)
        .onAppear {
            if draft.isComplete { tab = 1 }
            persist()
        }
        .sheet(item: $player) { selected in
            ScenarioPlayerSheet(player: selected, scenarioID: draft.options.scenarioID) {
                select(selected.id)
            }
        }
        .sheet(isPresented: $chooseSlot) {
            SaveDestinationSheet(title: "\(team.name) · 梦幻选秀 · \(draft.rounds) 人",
                                 action: .fantasy(draft), preferred: preferredSlot) {
                checkpoint = Data()
                dismiss()
                onSaved()
            }
        }
        .alert("交给球探选完？", isPresented: $confirmAuto) {
            Button("取消", role: .cancel) {}
            Button("确认托管") { select(nil) }
        } message: {
            Text("保留已选球员，按照位置缺口、能力和成长空间补齐剩余轮次。可在开档前撤回本次托管。")
        }
        .alert("选秀暂存失败", isPresented: $saveFailed) {
            Button("知道了", role: .cancel) {}
        }
        .swipeBackToDismiss(enabled: !working)
    }

    private var banner: some View {
        let scenario = EraScenarioCatalog.scenario(id: draft.options.scenarioID)
        let signed = draft.userPicks.reduce(0) { $0 + $1.salary }
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 11) {
                TeamMark(team: team, size: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(scenario.badge)  /  \(team.name)").font(.caption.bold()).foregroundStyle(Theme.muted)
                    Text(draft.isComplete ? "建队完成" : "第 \(draft.round) 轮 · 轮到你了")
                        .font(.system(size: 18, weight: .heavy)).foregroundStyle(Theme.ink)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(draft.isComplete ? "\(draft.userPicks.count) 人" : "#\(draft.picks.count + 1)")
                        .font(.system(size: 24, weight: .black, design: .rounded)).foregroundStyle(Theme.mint)
                    Text(draft.nextUserPick.map { "下次 #\($0)" } ?? (draft.isComplete ? "最终阵容" : "最后一选"))
                        .font(.caption2.bold()).foregroundStyle(Theme.muted)
                }
            }
            ProgressView(value: Double(draft.userPicks.count), total: Double(draft.rounds)).tint(Theme.mint)
            HStack {
                if draft.isComplete {
                    Text("球员年薪 \(salaryMoney(signed))")
                    Spacer()
                    Text("工资帽 \(salaryMoney(draft.options.initialSalaryCap))")
                } else {
                    Text("本轮 \(salaryMoney(draft.contract.salary)) × \(draft.contract.years) 年").foregroundStyle(Theme.gold)
                    Spacer()
                    Text("共 \(draft.rounds) 轮 · 自动暂存")
                }
            }.font(.caption.bold()).foregroundStyle(Theme.muted)
        }
        .padding(13)
        .background(LinearGradient(colors: [Theme.active, Theme.panel], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.accentBorder) }
    }

    private var filters: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                TextField("搜索球员", text: $query).foregroundStyle(Theme.ink).autocorrectionDisabled()
                if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") } }
            }.padding(.horizontal, 10).frame(height: 38).deskCard()
            Menu {
                Button("全部位置") { position = nil }
                ForEach(Position.allCases, id: \.self) { pos in
                    Button("\(pos.code) · 已选 \(draft.userPicks.filter { $0.position == pos }.count) 人") { position = pos }
                }
            } label: { Text("\(position?.code ?? "位置") ▾") }
            Menu {
                ForEach(Sort.allCases, id: \.self) { option in
                    Button(option.rawValue) { sort = option }
                }
            } label: { Text("\(sort.rawValue) ▾") }
            Button { starred.toggle() } label: {
                Image(systemName: starred ? "star.fill" : "star").foregroundStyle(Theme.gold).frame(width: 34, height: 38)
            }.accessibilityLabel("只看收藏")
        }.font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted)
    }

    private var pool: some View {
        let list = candidates
        let counts = Dictionary(grouping: draft.userPicks, by: \.position)
        return ScrollView {
            LazyVStack(spacing: 8) {
                HStack {
                    Text("\(list.count) 人")
                    Spacer()
                    ForEach(Position.allCases, id: \.self) { pos in
                        let n = counts[pos]?.count ?? 0
                        Text("\(pos.code) \(n)").foregroundStyle(n == 0 ? Theme.gold : Theme.muted)
                    }
                }.font(.caption2.bold()).foregroundStyle(Theme.muted)
                if list.isEmpty {
                    Text(starred ? "当前没有可选的收藏球员" : "没有匹配的球员")
                        .foregroundStyle(Theme.muted).padding(.top, 35)
                }
                ForEach(list) { p in candidateRow(p) }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .id(draft.picks.count)
    }

    private func candidateRow(_ p: Player) -> some View {
        let favorite = draft.favorites.contains(p.id)
        return HStack(spacing: 4) {
            Button { player = p } label: {
                HStack(spacing: 10) {
                    ScenarioPortrait(player: p, scenarioID: draft.options.scenarioID, width: 36)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.name).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.ink)
                        Text("\(p.position.code) · \(p.age) 岁 · 潜力 \(PotentialGrade.label(for: p.potential))")
                        Text("攻 \(p.offense)  防 \(p.defense) · \(p.archetype)")
                    }.font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Text("\(p.rating)").font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(p.rating >= 90 ? Theme.gold : Theme.mint)
                }.contentShape(Rectangle())
            }.accessibilityIdentifier("fantasy-player-\(p.id)")
            Button {
                draft.toggleFavorite(p.id)
                persist()
            } label: {
                Image(systemName: favorite ? "star.fill" : "star")
                    .foregroundStyle(favorite ? Theme.gold : Theme.muted).frame(width: 38, height: 44)
            }.accessibilityLabel(favorite ? "取消收藏" : "收藏")
        }
        .padding(.vertical, 9).padding(.leading, 10).padding(.trailing, 4).deskCard()
    }

    private func select(_ id: Int?) {
        guard !working else { return }
        working = true
        let current = draft
        Task {
            let next = await Task.detached(priority: .userInitiated) {
                var next = current
                if let id { next.select(id) } else { next.finish() }
                return next
            }.value
            previous = current
            draft = next
            working = false
            resetBoard()
        }
    }

    private func resetBoard() {
        query = ""
        position = nil
        starred = false
        tab = draft.isComplete ? 1 : 0
        persist()
    }

    private func persist() {
        do { checkpoint = try draft.checkpoint() }
        catch { saveFailed = true }
    }
}

struct FantasyResults: View {
    let picks: [FantasyPick]
    let teams: [Team]
    let userID: Int
    let onlyUser: Bool
    var newestFirst = false
    @State private var filter: Int?

    var body: some View {
        let names = Dictionary(uniqueKeysWithValues: teams.map { ($0.id, $0.name) })
        let selected = onlyUser ? userID : filter
        let list = picks.filter { selected == nil || $0.teamID == selected }
        VStack(spacing: 8) {
            if !onlyUser {
                Menu {
                    Button("所有球队") { filter = nil }
                    ForEach(teams) { team in Button(team.name) { filter = team.id } }
                } label: {
                    HStack {
                        Text(filter.flatMap { names[$0] } ?? "所有球队")
                        Image(systemName: "chevron.down")
                        Spacer()
                        Text("\(list.count) 签")
                    }.font(.subheadline.bold()).foregroundStyle(Theme.mint).padding(10).deskCard()
                }
            }
            ScrollView {
                LazyVStack(spacing: 6) {
                    if list.isEmpty { Text("尚未选人").foregroundStyle(Theme.muted).padding(.top, 40) }
                    ForEach(newestFirst ? Array(list.reversed()) : list) { pick in
                        HStack(spacing: 10) {
                            Text("#\(pick.id)").font(.system(size: 14, weight: .black, design: .rounded))
                                .foregroundStyle(pick.teamID == userID ? Theme.mint : Theme.muted).frame(width: 42)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(pick.name).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                                Text("\(names[pick.teamID] ?? "") · \(pick.position.code) · \(salaryMoney(pick.salary)) × \(pick.years) 年")
                                    .font(.caption2).foregroundStyle(Theme.muted)
                            }.lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength: 0)
                            Text("\(pick.rating)").font(.headline).foregroundStyle(Theme.gold)
                        }.padding(10).deskCard()
                    }
                }
            }.id(selected)
        }
    }
}
