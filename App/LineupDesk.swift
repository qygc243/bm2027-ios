import BMCore
import SwiftUI

private enum LineupColumnWidth {
    static let position: CGFloat = 20
    static let portrait: CGFloat = 25
    static let standard: CGFloat = 21
    static let overall: CGFloat = 24
    static let detail: CGFloat = 17
}

private extension Position {
    var lineupName: String {
        switch self {
        case .pointGuard: return "控球后卫"
        case .shootingGuard: return "得分后卫"
        case .smallForward: return "小前锋"
        case .powerForward: return "大前锋"
        case .center: return "中锋"
        }
    }
}

@MainActor
struct LineupDesk: View {
    let season: Season
    let team: Team
    @ObservedObject var game: GameController
    @State private var placement: PlacementRequest?
    @State private var showingMinutes = false
    @State private var confirmingClear = false
    @State private var debugCleared = false
    @State private var didInspectDebugScene = false

    private var playersByID: [Int: Player] { Dictionary(uniqueKeysWithValues: season.roster(team.id).map { ($0.id, $0) }) }
    private var slots: [RotationSlot] { debugCleared ? [] : season.rotation(team.id) }
    private var starters: [RotationSlot] { slots.filter(\.starter) }
    private var bench: [RotationSlot] { slots.filter { !$0.starter } }
    private var resting: [Player] { season.roster(team.id).filter { !Set(slots.map(\.playerID)).contains($0.id) }.sorted { $0.rating > $1.rating } }
    private var complete: Bool { starters.count == 5 && Set(starters.map(\.position)).count == 5 }

    var body: some View {
        VStack(spacing: 0) {
            if !complete {
                Text("首发还差 \(max(0, 5 - starters.count)) 人。点轮休里的球员放进位置，或点「自动排阵」。首发不满 5 人时不能推进日期。")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.mint)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.soft, in: RoundedRectangle(cornerRadius: 11))
                    .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.accentBorder) }
                    .padding(.bottom, 7)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    lineupGroup(title: "首发", count: "\(starters.count)/5", players: starters, starter: true, showsHeader: true)
                    lineupGroup(title: "替补", count: "\(bench.count)/5", players: bench, starter: false, showsHeader: false)
                    lineupGroup(title: "轮休", count: "\(resting.count) 人", players: [], starter: false, showsHeader: false, restingPlayers: resting)
                }
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
            bottomBar
        }
        .sheet(item: $placement) { request in
            PlacementSheet(
                season: season,
                team: team,
                players: season.roster(team.id),
                slots: slots,
                request: request
            ) { updated in
                persist(updated)
            }
        }
        .sheet(isPresented: $showingMinutes) {
            MinutesSheet(slots: slots, players: season.roster(team.id)) { persist($0) }
        }
        .confirmationDialog("清除阵容？", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("清除", role: .destructive) { persist([]) }
            Button("取消", role: .cancel) {}
        } message: {
            Text("所有球员将移到轮休。")
        }
        .onAppear(perform: inspectDebugScene)
    }

    private func lineupGroup(
        title: String,
        count: String,
        players: [RotationSlot],
        starter: Bool,
        showsHeader: Bool,
        restingPlayers: [Player] = []
    ) -> some View {
        let groupPlayers = title == "轮休" ? restingPlayers : players.compactMap { playersByID[$0.playerID] }
        let averageOffense = groupPlayers.isEmpty ? nil : Int((Double(groupPlayers.reduce(0) { $0 + $1.offense }) / Double(groupPlayers.count)).rounded())
        let averageDefense = groupPlayers.isEmpty ? nil : Int((Double(groupPlayers.reduce(0) { $0 + $1.defense }) / Double(groupPlayers.count)).rounded())
        let salary = groupPlayers.reduce(0) { $0 + $1.salary }
        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(title).font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.ink)
                Text(count).font(.system(size: 10)).foregroundStyle(Theme.muted)
                Spacer(minLength: 2)
                Text("进攻 \(averageOffense.map { String($0) } ?? "–") · 防守 \(averageDefense.map { String($0) } ?? "–") · 薪金 \(lineupSalary(salary))")
                    .font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.65)
            }
            VStack(spacing: 0) {
                if showsHeader { columnsHeader }
                if !restingPlayers.isEmpty || title == "轮休" {
                    ForEach(restingPlayers) { player in
                        HStack(spacing: 0) {
                            Button { placement = PlacementRequest(playerID: player.id, position: nil, starter: nil) } label: {
                                playerRow(player, slot: nil)
                            }
                            .buttonStyle(.plain)
                            detailButton(player)
                        }
                        if player.id != restingPlayers.last?.id { Divider().overlay(Theme.line) }
                    }
                } else {
                    ForEach(Position.allCases, id: \.self) { position in
                        if let slot = players.first(where: { $0.position == position }), let player = playersByID[slot.playerID] {
                            HStack(spacing: 0) {
                                Button { placement = PlacementRequest(playerID: player.id, position: position, starter: starter) } label: {
                                    playerRow(player, slot: slot)
                                }
                                .buttonStyle(.plain)
                                detailButton(player)
                            }
                        } else {
                            HStack(spacing: 0) {
                                Button {
                                    placement = PlacementRequest(playerID: nil, position: position, starter: starter)
                                } label: {
                                    emptyRow(position)
                                }
                                .buttonStyle(.plain)
                                .frame(maxWidth: .infinity)
                                Color.clear.frame(width: LineupColumnWidth.detail).accessibilityHidden(true)
                            }
                        }
                        if position != Position.center { Divider().overlay(Theme.line) }
                    }
                }
            }
            .padding(.horizontal, 7)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 11))
            .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.line) }
        }
    }

    private var columnsHeader: some View {
        HStack(spacing: 0) {
            HStack(spacing: 3) {
                Text("").frame(width: LineupColumnWidth.position)
                Text("").frame(width: LineupColumnWidth.portrait)
                Text("球员").frame(maxWidth: .infinity, alignment: .leading)
                Text("体能").frame(width: LineupColumnWidth.standard)
                Text("年龄").frame(width: LineupColumnWidth.standard)
                Text("潜力").frame(width: LineupColumnWidth.standard)
                Text("进攻").frame(width: LineupColumnWidth.standard)
                Text("防守").frame(width: LineupColumnWidth.standard)
                Text("综评").frame(width: LineupColumnWidth.overall)
                Text("时间").frame(width: LineupColumnWidth.standard)
            }
            Color.clear.frame(width: LineupColumnWidth.detail).accessibilityHidden(true)
        }
        .font(.system(size: 7, weight: .medium))
        .foregroundStyle(Theme.muted)
        .padding(.vertical, 4)
    }

    private func playerRow(_ player: Player, slot: RotationSlot?) -> some View {
        HStack(spacing: 3) {
            Text(slot?.position.code ?? "")
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .foregroundStyle(Theme.mint).frame(width: LineupColumnWidth.position, alignment: .leading)
            PlayerThumb(playerID: player.id, name: player.name, width: LineupColumnWidth.portrait, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(player.name)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(player.injuryState > 0 ? Theme.gold : Theme.ink)
                    .lineLimit(1)
                Text(player.injuryState > 0
                     ? "\(positions(player)) · 伤停 \(player.injuryState) 天"
                     : "\(positions(player)) · \(player.archetype)")
                    .font(.system(size: 7))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            value(player.injuryState > 0 ? "伤" : "\(player.energy)", width: LineupColumnWidth.standard, color: player.injuryState > 0 ? Theme.gold : Theme.ink)
            value("\(player.age)", width: LineupColumnWidth.standard)
            value(PotentialGrade.label(for: player.potential), width: LineupColumnWidth.standard)
            value("\(player.offense)", width: LineupColumnWidth.standard)
            value("\(player.defense)", width: LineupColumnWidth.standard)
            value("\(player.rating)", width: LineupColumnWidth.overall, bold: true)
            value(slot.map { "\($0.minutes)" } ?? "", width: LineupColumnWidth.standard, color: Theme.mint, bold: true)
        }
        .frame(minHeight: 32)
        .contentShape(Rectangle())
    }

    private func emptyRow(_ position: Position) -> some View {
        HStack(spacing: 3) {
            Text(position.code).font(.system(size: 8, weight: .heavy, design: .monospaced))
                .foregroundStyle(Theme.mint).frame(width: LineupColumnWidth.position, alignment: .leading)
            RoundedRectangle(cornerRadius: 6).fill(Theme.chip).frame(width: LineupColumnWidth.portrait, height: 30)
            Text("空 · 点轮休球员加入").font(.system(size: 9)).italic().foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            value("–", width: LineupColumnWidth.standard, color: Theme.muted)
            value("–", width: LineupColumnWidth.standard, color: Theme.muted)
            value("–", width: LineupColumnWidth.standard, color: Theme.muted)
            value("–", width: LineupColumnWidth.standard, color: Theme.muted)
            value("–", width: LineupColumnWidth.standard, color: Theme.muted)
            value("–", width: LineupColumnWidth.overall, color: Theme.muted)
            value("–", width: LineupColumnWidth.standard, color: Theme.muted)
        }
        .frame(minHeight: 32)
        .contentShape(Rectangle())
    }

    private func value(_ text: String, width: CGFloat, color: Color = Theme.ink, bold: Bool = false) -> some View {
        Text(text).font(.system(size: 8, weight: bold ? .bold : .regular)).monospacedDigit()
            .foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.7).frame(width: width)
    }

    private func detailButton(_ player: Player) -> some View {
        PlayerDetailButton(playerID: player.id, season: season, team: team) {
            Image(systemName: "info.circle").font(.system(size: 11)).foregroundStyle(Theme.muted)
                .frame(width: LineupColumnWidth.detail, height: 32)
        }
        .accessibilityLabel("查看\(player.name)详情")
    }

    private var bottomBar: some View {
        HStack(spacing: 7) {
            Button(action: autoRotation) {
                Text("自动排阵").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 38).background(Theme.mint, in: RoundedRectangle(cornerRadius: 10))
            }
            Button { showingMinutes = true } label: {
                Text("上场时间").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 38).background(Theme.chip, in: RoundedRectangle(cornerRadius: 10))
            }
            Button { confirmingClear = true } label: {
                Text("清除").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.loss)
                    .frame(maxWidth: .infinity, minHeight: 38).background(Theme.chip, in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12).padding(.top, 7).padding(.bottom, 5)
        .background(Theme.tab)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    private func positions(_ player: Player) -> String {
        [player.position, player.secondaryPosition].compactMap { $0?.code }.joined(separator: "/")
    }

    private func lineupSalary(_ dollars: Int) -> String {
        let units = Int((Double(dollars) / 10_000).rounded())
        if units >= 10_000 {
            return "\(units / 10_000) 亿 \((units % 10_000).formatted(.number)) 万"
        }
        return "\(units.formatted(.number)) 万"
    }

    private func persist(_ slots: [RotationSlot]) {
        guard season.validRotation(slots, for: team.id) else { return }
        Task { await game.saveRotation(slots) }
    }

    private func autoRotation() {
        let roster = season.roster(team.id)
        let healthy = roster.filter { $0.injuryState == 0 }
        persist(Season.autoRotation(for: healthy.count >= 5 ? healthy : roster))
        debugCleared = false
    }

    private func inspectDebugScene() {
        #if DEBUG
        guard !didInspectDebugScene else { return }
        didInspectDebugScene = true
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-debugLineupScene"), args.indices.contains(index + 1) else { return }
        let scene = args[index + 1]
        if scene == "cleared" { debugCleared = true }
        if scene == "minutes" { showingMinutes = true }
        if scene == "placement",
           let player = season.roster(team.id).first(where: { $0.englishName == "Sam Hauser" || $0.name.contains("豪瑟") }) {
            placement = PlacementRequest(playerID: player.id, position: nil, starter: nil)
        }
        #endif
    }
}

private struct PlacementRequest: Identifiable {
    let id = UUID()
    let playerID: Int?
    let position: Position?
    let starter: Bool?
}

private struct PlacementSheet: View {
    @Environment(\.dismiss) private var dismiss
    let season: Season
    let team: Team
    let players: [Player]
    let slots: [RotationSlot]
    var apply: ([RotationSlot]) -> Void
    @State private var selectedID: Int

    init(season: Season, team: Team, players: [Player], slots: [RotationSlot], request: PlacementRequest, apply: @escaping ([RotationSlot]) -> Void) {
        self.season = season
        self.team = team
        self.players = players
        self.slots = slots
        self.apply = apply
        _selectedID = State(initialValue: request.playerID
            ?? players.first(where: { player in !slots.contains { $0.playerID == player.id } })?.id
            ?? players.first?.id ?? 0)
    }

    private var selected: Player? { players.first { $0.id == selectedID } }
    private var current: RotationSlot? { slots.first { $0.playerID == selectedID } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let player = selected {
                        HStack(spacing: 9) {
                            PlayerThumb(playerID: player.id, name: player.name, width: 44, height: 48)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(player.name) · \(player.rating)").font(.system(size: 14, weight: .bold))
                                Text("\(positions(player)) · \(current.map { "现在：\($0.starter ? "首发" : "替补") \($0.position.code)" } ?? "现在：轮休") · 进攻 \(player.offense) / 防守 \(player.defense)")
                                    .font(.system(size: 9)).foregroundStyle(Theme.muted).lineLimit(2)
                                Text(player.archetype).font(.system(size: 9)).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                        }
                        .padding(10).background(Theme.sub, in: RoundedRectangle(cornerRadius: 11))
                    }
                    HStack(spacing: 8) {
                        slotColumn(starter: true)
                        slotColumn(starter: false)
                    }
                    Text("点一个位置就换过去：那里原来的球员和他互换。加组的是他能打的位置（SF / PF），其他位置也能换。")
                        .font(.system(size: 9)).foregroundStyle(Theme.muted).lineSpacing(2)
                    HStack(spacing: 8) {
                        Button("移到轮休") { moveToRest() }
                            .foregroundStyle(Theme.loss).frame(maxWidth: .infinity).padding(9)
                            .background(Theme.chip, in: RoundedRectangle(cornerRadius: 10))
                        Button("取消") { dismiss() }
                            .foregroundStyle(Theme.ink).frame(maxWidth: .infinity).padding(9)
                            .background(Theme.chip, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .font(.system(size: 12, weight: .semibold))
                }
                .padding(14)
            }
            .background(Theme.background)
            .navigationTitle("指定位置")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func slotColumn(starter: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(starter ? "首发" : "替补").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity)
            ForEach(Position.allCases, id: \.self) { position in
                let slot = slots.first { $0.position == position && $0.starter == starter }
                let occupant = slot.flatMap { candidate in players.first { $0.id == candidate.playerID } }
                let isCurrent = current?.position == position && current?.starter == starter
                let fits = selected.map { $0.position == position || $0.secondaryPosition == position } ?? false
                Button { move(to: position, starter: starter) } label: {
                    HStack(spacing: 4) {
                        Text(position.code).font(.system(size: 8, weight: .heavy, design: .monospaced)).foregroundStyle(Theme.mint).frame(width: 22, alignment: .leading)
                        Text(occupant?.name ?? "空").font(.system(size: 8, weight: fits ? .bold : .regular)).lineLimit(1)
                            .foregroundStyle(occupant == nil ? Theme.muted : Theme.ink).frame(maxWidth: .infinity, alignment: .leading)
                        Text(occupant.map { "\($0.rating)" } ?? "–").font(.system(size: 8)).foregroundStyle(Theme.muted)
                    }
                    .padding(.horizontal, 6).frame(minHeight: 30)
                    .background(isCurrent ? Theme.soft : Theme.sub, in: RoundedRectangle(cornerRadius: 8))
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(isCurrent ? Theme.mint : Theme.line, lineWidth: isCurrent ? 1.5 : 0.7) }
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func move(to position: Position, starter: Bool) {
        guard let selected else { return }
        var updated = slots
        let old = updated.firstIndex { $0.playerID == selected.id }
        let destination = updated.firstIndex { $0.position == position && $0.starter == starter }
        if let old, old == destination { return }
        if let old, let destination {
            let oldSlot = updated[old]
            let destinationSlot = updated[destination]
            updated[old] = RotationSlot(playerID: destinationSlot.playerID, position: oldSlot.position, minutes: oldSlot.minutes, starter: oldSlot.starter)
            updated[destination] = RotationSlot(playerID: selected.id, position: destinationSlot.position, minutes: destinationSlot.minutes, starter: destinationSlot.starter)
        } else {
            if let old { updated.remove(at: old) }
            if let destination { updated.remove(at: destination) }
            updated.append(RotationSlot(playerID: selected.id, position: position, minutes: 48, starter: starter))
        }
        for pos in Position.allCases {
            let indices = updated.indices.filter { updated[$0].position == pos }
            guard indices.count == 2,
                  let starterIndex = indices.first(where: { updated[$0].starter }),
                  let benchIndex = indices.first(where: { !updated[$0].starter }) else {
                for index in indices { updated[index].minutes = 48 }
                continue
            }
            if updated[starterIndex].minutes == 48 || updated[benchIndex].minutes == 48 {
                updated[starterIndex].minutes = [36, 36, 37, 36, 32][pos.rawValue - 1]
            }
            updated[benchIndex].minutes = 48 - updated[starterIndex].minutes
        }
        apply(updated)
        dismiss()
    }

    private func moveToRest() {
        var updated = slots.filter { $0.playerID != selectedID }
        for position in Position.allCases {
            let indices = updated.indices.filter { updated[$0].position == position }
            if indices.count == 1 { updated[indices[0]].minutes = 48 }
        }
        apply(updated)
        dismiss()
    }

    private func positions(_ player: Player) -> String {
        [player.position.code, player.secondaryPosition?.code].compactMap { $0 }.joined(separator: " / ")
    }
}

private struct MinutesSheet: View {
    @Environment(\.dismiss) private var dismiss
    let players: [Player]
    @State private var slots: [RotationSlot]
    var apply: ([RotationSlot]) -> Void

    init(slots: [RotationSlot], players: [Player], apply: @escaping ([RotationSlot]) -> Void) {
        _slots = State(initialValue: slots)
        self.players = players
        self.apply = apply
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("上场时间")
                .font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.ink)
            HStack {
                Text("左：首发 · 右：替补")
                Spacer(minLength: 4)
                Text("每个位置 48 分钟 · 全队 240")
            }
            .font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.muted)
            ForEach(Position.allCases, id: \.self) { position in
                minuteRow(position)
            }
            Text("拖动分配同一位置首发和替补的时间，两人加起来固定 48 分钟。替补空着时，首发打满 48 分钟。")
                .font(.system(size: 9)).foregroundStyle(Theme.muted).lineSpacing(2)
            Button("完成") { dismiss() }
                .font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(Theme.mint, in: RoundedRectangle(cornerRadius: 10))
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
        .background(Theme.background)
        .presentationDetents([.height(540)])
        .presentationDragIndicator(.visible)
    }

    private func minuteRow(_ position: Position) -> some View {
        let starterIndex = slots.firstIndex { $0.position == position && $0.starter }
        let benchIndex = slots.firstIndex { $0.position == position && !$0.starter }
        let starter = starterIndex.map { slots[$0] }
        let bench = benchIndex.map { slots[$0] }
        return VStack(spacing: 3) {
            HStack {
                Text(starter.map { name($0.playerID) } ?? "空").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                Spacer()
                Text(position.lineupName).font(.system(size: 9)).foregroundStyle(Theme.muted)
                Spacer()
                Text(bench.map { name($0.playerID) } ?? "空").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            if let starter, let starterIndex, let bench, let benchIndex {
                Slider(value: Binding(get: { Double(starter.minutes) }, set: { setMinutes(Int($0.rounded()), starterIndex: starterIndex, benchIndex: benchIndex) }), in: 1...47, step: 1)
                    .tint(Theme.mint).controlSize(.mini)
                HStack {
                    Text("\(slots[starterIndex].minutes)").foregroundStyle(Theme.mint)
                    Spacer()
                    Text("\(slots[benchIndex].minutes)").foregroundStyle(Theme.muted)
                }
                .font(.system(size: 10, weight: .bold)).monospacedDigit()
            } else {
                Text("48").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.mint).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 4)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 0.5) }
    }

    private func setMinutes(_ minutes: Int, starterIndex: Int, benchIndex: Int) {
        slots[starterIndex].minutes = minutes
        slots[benchIndex].minutes = 48 - minutes
        apply(slots)
    }

    private func name(_ id: Int) -> String {
        players.first(where: { $0.id == id })?.name ?? ""
    }
}
