import BMCore
import SwiftUI

@MainActor
struct RotationDesk: View {
    let season: Season
    let team: Team
    @ObservedObject var game: GameController
    @State private var draft: [RotationSlot] = []
    @State private var editor: RotationSlot?

    private var committed: [RotationSlot] { season.rotation(team.id) }
    private var roster: [Player] { season.roster(team.id) }
    private var total: Int { draft.reduce(0) { $0 + $1.minutes } }
    private var starterTotal: Int { draft.filter(\.starter).reduce(0) { $0 + $1.minutes } }
    private var valid: Bool { season.validRotation(draft, for: team.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionBar(title: "阵容与轮换", detail: "自动排阵") {
                draft = Season.autoRotation(for: roster)
            }
            allocation
            SectionBar(title: "首发阵容", detail: "5 名球员")
            rosterPanel(starters: true)
            SectionBar(title: "替补轮换", detail: "\(draft.filter { !$0.starter }.count) 名球员")
            rosterPanel(starters: false)
            DeskButton("保存轮换", icon: "checkmark", primary: true) {
                let slots = draft
                Task { await game.saveRotation(slots) }
            }
            .disabled(!valid || draft == committed || game.busy)
        }
        .onAppear { draft = committed }
        .onChange(of: committed) { draft = $0 }
        .sheet(item: $editor) { slot in
            SlotEditor(slot: slot, candidates: roster.filter { p in
                p.id == slot.id || !draft.contains { $0.id == p.id }
            }) { replacement in
                if let index = draft.firstIndex(where: { $0.id == slot.id }) { draft[index] = replacement }
            }
        }
    }

    private var allocation: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("全队轮换时间").font(.system(size: 11)).foregroundStyle(Theme.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(String(total)).font(.system(size: 24, weight: .bold)).monospacedDigit()
                        Text("/ 240 分钟").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted)
                    }
                }
                Spacer()
                Badge(title: valid ? "✓  分配完成" : "需合计 240 分钟",
                      warm: !valid, tone: valid ? .win : nil)
            }
            GeometryReader { geometry in
                HStack(spacing: 3) {
                    ForEach(draft.filter(\.starter)) { slot in
                        Capsule().fill(Theme.mint)
                            .frame(width: CGFloat(slot.minutes) / CGFloat(max(240, total)) * max(0, geometry.size.width - 15))
                    }
                    Capsule().fill(Theme.mint.opacity(0.55))
                        .frame(width: CGFloat(total - starterTotal) / CGFloat(max(240, total)) * max(0, geometry.size.width - 15))
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 5)
            HStack {
                Text("首发 \(starterTotal) 分钟")
                Spacer()
                Text("替补 \(total - starterTotal) 分钟")
            }
            .font(.system(size: 10)).foregroundStyle(Theme.muted)
        }
        .padding(12).deskCard(Theme.green)
    }

    private func rosterPanel(starters: Bool) -> some View {
        let slots = draft.filter { $0.starter == starters }
        let byID = Dictionary(uniqueKeysWithValues: roster.map { ($0.id, $0) })
        return VStack(spacing: 0) {
            if starters {
                row(position: "位置", name: "球员", rating: "评分", minutes: "时间", header: true)
            }
            ForEach(slots) { slot in
                if let player = byID[slot.id] {
                    HStack(spacing: 5) {
                        Button { editor = slot } label: {
                            row(position: slot.position.code, name: player.name,
                                rating: String(player.rating), minutes: "\(slot.minutes) 分")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .disabled(game.busy)
                        PlayerDetailButton(playerID: player.id, season: season, team: team) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Theme.muted)
                                .frame(width: 26, height: 36)
                        }
                        .accessibilityLabel("查看\(player.name)详情")
                    }
                    if slots.last?.id != slot.id { Divider().background(Theme.line) }
                }
            }
            if slots.isEmpty && !starters {
                Text("暂无替补轮换").font(.caption).foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 40)
            }
        }
        .padding(.horizontal, 10).deskCard()
    }

    private func row(position: String, name: String, rating: String, minutes: String, header: Bool = false) -> some View {
        HStack(spacing: 6) {
            if header {
                Text(position).frame(width: 31)
            } else {
                Text(position).font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.mint).frame(width: 31, height: 20)
                    .background(Theme.active, in: RoundedRectangle(cornerRadius: 6))
            }
            Text(name).lineLimit(1)
            Spacer(minLength: 0)
            Text(rating).foregroundStyle(header ? Theme.muted : Theme.mint).frame(width: 34)
            Text(minutes).frame(width: 50, alignment: .trailing)
        }
        .foregroundStyle(header ? Theme.muted : Theme.ink)
        .font(.system(size: header ? 10 : 12, weight: header ? .regular : .semibold))
        .monospacedDigit().frame(minHeight: header ? 25 : 36).contentShape(Rectangle())
    }
}

private struct SlotEditor: View {
    @Environment(\.dismiss) private var dismiss
    let slot: RotationSlot
    let candidates: [Player]
    var apply: (RotationSlot) -> Void
    @State private var playerID: Int
    @State private var minutes: Int

    init(slot: RotationSlot, candidates: [Player], apply: @escaping (RotationSlot) -> Void) {
        self.slot = slot
        self.candidates = candidates
        self.apply = apply
        _playerID = State(initialValue: slot.id)
        _minutes = State(initialValue: slot.minutes)
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("球员", selection: $playerID) {
                    ForEach(candidates.sorted { $0.rating > $1.rating }) { player in
                        Text("\(player.name) · \(player.position.code) · \(player.rating)").tag(player.id)
                    }
                }
                Stepper("上场时间：\(minutes) 分钟", value: $minutes, in: (slot.starter ? 1 : 0)...48)
                Text("更改后请将全队总时间调回 240 分钟。").font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle(slot.starter ? "首发 · " + slot.position.code : "替补轮换")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("应用") {
                        let position = slot.starter ? slot.position :
                            candidates.first(where: { $0.id == playerID })?.position ?? slot.position
                        apply(RotationSlot(playerID: playerID, position: position, minutes: minutes, starter: slot.starter))
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
