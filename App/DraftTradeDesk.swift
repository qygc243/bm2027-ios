import BMCore
import SwiftUI

struct DraftTradeButton: View {
    let season: Season
    @EnvironmentObject private var game: GameController

    var body: some View {
        if season.tradeWindowOpen, season.day >= season.leagueCalendar.draftRound1Day,
           !season.remainingDraftPicks.isEmpty {
            DeskButton("选秀夜交易", icon: "arrow.left.arrow.right") {
                game.showDraftTrade = true
            }
            .disabled(game.busy)
            .accessibilityIdentifier("draft-trade")
        }
    }
}

extension View {
    @MainActor
    func draftTradeCover(game: GameController, fromDraft: Bool) -> some View {
        fullScreenCover(isPresented: Binding(
            get: { game.showDraftTrade && game.showDraft == fromDraft },
            set: { if !$0 { game.showDraftTrade = false } }
        )) {
            if let season = game.season, let team = season.team(season.userTeamID) {
                DraftTradeDesk(initialSeason: season, team: team)
            }
        }
    }
}

private struct DraftTradeDesk: View {
    @State var initialSeason: Season
    let team: Team
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss
    @State private var target: DraftPick?
    @State private var mineOnly = false
    private var season: Season { game.season ?? initialSeason }
    private var completed: Bool { season.tradeHistory.last?.id != initialSeason.tradeHistory.last?.id }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                DeskBackButton(action: back).disabled(game.busy)
                VStack(alignment: .leading, spacing: 3) {
                    Text("DRAFT NIGHT  /  \(String(season.previewDraftYear))")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.mint)
                    Text(completed ? "交易完成" : target.map { "第 \($0.id) 顺位 · 交易台" } ?? "选秀夜交易")
                        .font(.system(size: 19, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                }
                Spacer()
                if game.busy { ProgressView().tint(Theme.mint) }
            }
            .deskColumn()
            .padding(.top, 10)
            if completed, let trade = season.tradeHistory.last {
                receipt(trade).deskColumn()
                Spacer()
            } else if let target {
                ScrollView {
                    TradeDesk(initialSeason: initialSeason, team: team, game: game, draftTarget: target)
                        .deskColumn().padding(.bottom, 24)
                }
            } else {
                board
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            if !completed, let message = game.message {
                Button { game.message = nil } label: {
                    HStack {
                        Text(message)
                        Spacer()
                        Image(systemName: "xmark")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .padding(14)
                    .background(Theme.warm, in: RoundedRectangle(cornerRadius: 14))
                }
                .deskColumn()
            }
        }
        .swipeBackToDismiss(enabled: !game.busy, back)
    }

    private func back() {
        guard !game.busy else { return }
        game.message = nil
        if target != nil && !completed { target = nil } else { dismiss() }
    }

    private var board: some View {
        let picks = season.remainingDraftPicks
        let mine = picks.filter { $0.teamID == team.id }
        return VStack(spacing: 8) {
            Picker("签位", selection: $mineOnly) {
                Text("剩余签位 \(picks.count)").tag(false)
                Text("我的签位 \(mine.count)").tag(true)
            }
            .pickerStyle(.segmented)
            .deskColumn()
            Text("点我方签位向全联盟询价，或点其他球队的签位提出交易。")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .deskColumn()
            ScrollView {
                LazyVStack(spacing: 8) {
                    if mineOnly && mine.isEmpty {
                        Text("你已没有可交易的当届签位，仍可用球员或未来签换入。")
                            .font(.subheadline).foregroundStyle(Theme.muted).padding(.top, 24)
                    }
                    ForEach(mineOnly ? mine : picks) { slot in
                        if let owner = season.team(slot.teamID) {
                            row(slot, owner: owner)
                        }
                    }
                }
                .deskColumn().padding(.bottom, 20)
            }
            .id(mineOnly)
        }
    }

    private func row(_ slot: DraftPick, owner: Team) -> some View {
        let mine = owner.id == team.id
        let original = slot.originalTeamID.flatMap(season.team)
        let origin = original.flatMap { $0.id == owner.id ? nil : " · 原属\($0.name)" } ?? ""
        return Button {
            target = slot
        } label: {
            HStack(spacing: 10) {
                Text("#\(slot.id)")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .monospacedDigit().foregroundStyle(mine ? Theme.mint : Theme.ink)
                    .frame(width: 41, alignment: .leading)
                TeamMark(team: owner, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text(owner.city + " " + owner.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text((slot.round == 1 ? "首轮" : "次轮") + origin)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                .lineLimit(1).minimumScaleFactor(0.78)
                Spacer(minLength: 0)
                Text(mine ? "询价" : "换入")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.mint)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.muted)
            }
            .padding(12)
            .background(mine ? Theme.active : Theme.panel, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(mine ? Theme.accentBorder : Theme.line) }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("draft-slot-\(slot.id)")
    }

    private func receipt(_ trade: TradeRecord) -> some View {
        let isA = trade.teamA == team.id
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                receiptAssets("得到", assets: isA ? trade.teamAReceived : trade.teamBReceived)
                receiptAssets("送出", assets: isA ? trade.teamBReceived : trade.teamAReceived)
                if season.awaitingUserDraftPick, let slot = season.currentDraftPick {
                    Text("轮到你了 · 第 \(slot.id) 顺位").foregroundStyle(Theme.mint)
                } else if season.draftState?.finished == true {
                    Text("本届选秀已结束").foregroundStyle(Theme.muted)
                } else if let next = season.remainingDraftPicks.first(where: { $0.teamID == team.id }) {
                    Text("下一个我方签位 · 第 \(next.id) 顺位").foregroundStyle(Theme.mint)
                } else {
                    Text("本届已无我方签位").foregroundStyle(Theme.muted)
                }
                DeskButton(game.showDraft ? "返回选秀大会" : "返回首页", icon: "checkmark", primary: true, action: back)
            }
            .font(.system(size: 14, weight: .bold))
        }
    }

    private func receiptAssets(_ title: String, assets: [TradeAssetSnapshot]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).foregroundStyle(Theme.muted).font(.caption.bold())
            ForEach(assets.indices, id: \.self) { index in
                switch assets[index] {
                case .player(let player): Text(player.name)
                case .pick(let pick):
                    let range = season.tradeValueRange(for: pick)
                    Text(tradePickTitle(pick, season: season) + " · " + tradePositionLabel(range))
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).deskCard()
    }
}
