import BMCore
import SwiftUI

enum TradeProposalMode: String {
    case seek
    case ask
    case counter
}

struct TradeProposalPage: Sendable {
    let proposal: TradeProposal
    let evaluation: TradeEvaluation
    let partner: TradePartnerSummary
    let userCount: Int
    let pickRanges: [String: ClosedRange<Int>]

    static func prepare(_ proposals: [TradeProposal], in season: Season) async -> [Self] {
        let summaries = season.tradePartnerSummaries(excluding: season.userTeamID)
        let count = season.roster(season.userTeamID).count
        let picks = proposals.flatMap { $0.outgoingPicks.union($0.incomingPicks) }
        let ranges = season.tradeValueRanges(for: picks)
        return proposals.compactMap { proposal in
            guard !Task.isCancelled,
                  let partner = summaries.first(where: { $0.id == proposal.partnerID }),
                  let evaluation = try? season.evaluate(proposal.offer, includeCounter: false) else { return nil }
            return Self(proposal: proposal, evaluation: evaluation, partner: partner,
                        userCount: count, pickRanges: ranges)
        }
    }
}

@MainActor
struct TradeProposalCarousel: View {
    let season: Season
    let proposals: [TradeProposal]
    let mode: TradeProposalMode
    let assetSummary: String
    let onLoad: (TradeProposal) -> Void
    let onAccept: (TradeProposal) -> Void
    let onPlayerDetail: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pages: [TradeProposalPage]?
    @State private var page = 0

    private var partnerName: String {
        proposals.first.flatMap { season.team($0.partnerID)?.name } ?? "对方"
    }

    private var title: String {
        switch mode {
        case .seek: "寻求报价"
        case .ask: "\(partnerName)的出价"
        case .counter: "对方还价"
        }
    }

    private var subtitle: String {
        switch mode {
        case .seek:
            "你送出 \(assetSummary) · \(Set(proposals.map(\.partnerID)).count) 支球队出价"
        case .ask:
            "你想要 \(assetSummary) · \(partnerName)给了 \(proposals.count) 个方案"
        case .counter:
            "对方调整后的方案 · 接受即成交"
        }
    }

    private var subtitleDetail: String? {
        switch mode {
        case .seek:
            "左右滑动看各队方案，按对你的价值排序"
        case .ask:
            "都是\(partnerName)自己挑的，接受即成交"
        case .counter:
            nil
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            header
            if let pages {
                if pages.isEmpty {
                    Text("暂无有效报价，请重新询价。")
                        .foregroundStyle(Theme.muted)
                        .frame(maxHeight: .infinity)
                } else {
                    carousel(pages)
                }
            } else {
                ProgressView("正在整理报价…")
                    .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
        .task {
            guard pages == nil else { return }
            let prepared = await TradeProposalPage.prepare(proposals, in: season)
            if !Task.isCancelled { pages = prepared }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.dim2)
                    .lineLimit(2)
                if let subtitleDetail {
                    Text(subtitleDetail)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 32, height: 32)
                    .background(Theme.chip, in: Circle())
                    .deskTapTarget()
            }
            .accessibilityLabel("关闭报价")
            .buttonStyle(.plain)
        }
        .deskColumn()
        .padding(.top, 12)
    }

    private func carousel(_ pages: [TradeProposalPage]) -> some View {
        let best = pages.indices.max { pages[$0].proposal.userGain < pages[$1].proposal.userGain }
        return VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { index in
                    ScrollView(.vertical, showsIndicators: false) {
                        TradeProposalCard(
                            season: season, item: pages[index], index: index + 1, total: pages.count,
                            isBest: index == best,
                            onPlayerDetail: onPlayerDetail
                        )
                        .deskColumn()
                        .padding(.vertical, 6)
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            actionBar(pages)
        }
    }

    private func actionBar(_ pages: [TradeProposalPage]) -> some View {
        let current = min(max(0, page), pages.count - 1)
        let item = pages[current]
        return VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(pages.indices, id: \.self) { dot in
                    Capsule()
                        .fill(dot == current ? Theme.mint : Theme.line)
                        .frame(width: dot == current ? 22 : 6, height: 6)
                }
            }
            .animation(.easeOut(duration: 0.2), value: current)
            HStack(spacing: 10) {
                cardButton("载入交易台", icon: "square.and.pencil", primary: false) { onLoad(item.proposal) }
                    .accessibilityIdentifier("load-trade-\(current + 1)")
                cardButton(
                    "接受方案",
                    icon: "checkmark",
                    primary: true,
                    disabled: !item.proposal.rulesCheck.isValid || item.evaluation.failure != nil
                ) { onAccept(item.proposal) }
            }
            let sendsCurrent = season.awaitingUserDraftPick && season.currentDraftPick.map {
                item.proposal.outgoingPicks.contains($0.asset(year: season.previewDraftYear))
            } == true
            Text(sendsCurrent ? "接受即送出当前签位，对方立即选人。可先载入交易台调整。" : "接受方案即成交，载入交易台可以再改 · 询价不扣耐心")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(sendsCurrent ? Theme.gold : Theme.muted)
                .multilineTextAlignment(.center)
        }
        .deskColumn()
        .padding(.top, 12)
        .padding(.bottom, 14)
        .background(Theme.background)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    private func cardButton(
        _ title: String,
        icon: String,
        primary: Bool,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(primary ? Theme.onAccent : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(primary ? Theme.mint : Theme.chip, in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    if !primary {
                        RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(disabled || !season.tradeWindowOpen)
    }

}

@MainActor
private struct TradeProposalCard: View {
    let season: Season
    let item: TradeProposalPage
    let index: Int
    let total: Int
    let isBest: Bool
    let onPlayerDetail: (Int) -> Void

    private let tileColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    private var proposal: TradeProposal { item.proposal }
    private var evaluation: TradeEvaluation { item.evaluation }

    var body: some View {
        VStack(spacing: 0) {
            cardHeader
            Rectangle().fill(Theme.line).frame(height: 1)

            VStack(alignment: .leading, spacing: 14) {
                assetSection(
                    title: "你得到",
                    salaryLabel: "收进 \(tradeSalaryMoney(evaluation.incomingSalary))",
                    players: evaluation.incoming,
                    picks: evaluation.incomingPicks,
                    accent: Theme.mint
                )

                HStack(spacing: 10) {
                    Rectangle().fill(Theme.line).frame(height: 1)
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                    Rectangle().fill(Theme.line).frame(height: 1)
                }

                assetSection(
                    title: "你送出",
                    salaryLabel: "送出 \(tradeSalaryMoney(evaluation.outgoingSalary))",
                    players: evaluation.outgoing,
                    picks: evaluation.outgoingPicks,
                    accent: Theme.muted
                )
            }
            .padding(16)

            Rectangle().fill(Theme.line).frame(height: 1)

            VStack(alignment: .leading, spacing: 12) {
                valuationAndRules
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Theme.sub.opacity(0.65))
        }
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(isBest ? Theme.mint.opacity(0.75) : Theme.line, lineWidth: isBest ? 1.5 : 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
    }

    private var cardHeader: some View {
        let partner = item.partner.team
        return HStack(spacing: 12) {
            TeamMark(team: partner, warm: true, size: 42)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(partner.name)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text(item.partner.strategyTitle)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.gold)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Theme.warm, in: Capsule())
                    if isBest {
                        Text("最划算")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Theme.mint, in: Capsule())
                    }
                }
                Text("\(partner.conference == .east ? "东部" : "西部")第 \(item.partner.conferenceRank) · 耐心 \(item.partner.patience)/5")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text("\(index) / \(total)")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.muted)
                .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Theme.tab)
    }

    private func assetSection(
        title: String,
        salaryLabel: String,
        players: [Player],
        picks: [TradePick],
        accent: Color
    ) -> some View {
        let totalAssets = players.count + picks.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(accent)
                Spacer()
                Text(salaryLabel)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.muted)
            }
            if totalAssets == 0 {
                Text("无资产")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            } else if totalAssets == 1 {
                if let player = players.first {
                    singlePlayerRow(player)
                } else if let pick = picks.first {
                    singlePickRow(pick)
                }
            } else {
                LazyVGrid(columns: tileColumns, alignment: .leading, spacing: 10) {
                    ForEach(players) { player in
                        playerTile(player)
                    }
                    ForEach(picks, id: \.key) { pick in
                        pickTile(pick)
                    }
                }
            }
        }
    }

    private func singlePlayerRow(_ player: Player) -> some View {
        HStack(spacing: 12) {
            PlayerThumb(playerID: player.id, name: player.name, width: 44, height: 54)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(player.name)
                        .accessibilityIdentifier("trade-player-\(index)")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text("综评 \(player.rating)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.mint)
                }
                Text("\(player.position.code) · \(player.age) 岁 · \(season.tradeContractText(player))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                let notes = assetNotes(for: player)
                if !notes.isEmpty || season.tradeYears(player) <= 1 {
                    HStack(spacing: 6) {
                        ForEach(Array(notes.prefix(2).enumerated()), id: \.offset) { _, note in
                            assetTag(note, color: note.contains("伤病") || note.contains("看低") ? Theme.gold : Theme.mint)
                        }
                        if notes.isEmpty && season.tradeYears(player) <= 1 {
                            assetTag("到期", color: Theme.muted)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.4) { onPlayerDetail(player.id) }
    }

    private func singlePickRow(_ pick: TradePick) -> some View {
        HStack(spacing: 12) {
            pickBadge(pick, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(tradePickTitle(pick, season: season))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(pickDetail(pick))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                if let note = assetNote(for: pick) {
                    assetTag(note, color: note.contains("看低") ? Theme.gold : Theme.mint)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }

    private func playerTile(_ player: Player) -> some View {
        HStack(alignment: .top, spacing: 8) {
            PlayerThumb(playerID: player.id, name: player.name, width: 36, height: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(player.name)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text("\(player.position.code) · \(player.age) 岁")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                Text(season.tradeContractText(player))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("综评 \(player.rating)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.mint)
                if let note = assetNotes(for: player).first {
                    assetTag(note, color: note.contains("伤病") || note.contains("看低") ? Theme.gold : Theme.mint)
                } else if season.tradeYears(player) <= 1 {
                    assetTag("到期", color: Theme.muted)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.4) { onPlayerDetail(player.id) }
    }

    private func pickTile(_ pick: TradePick) -> some View {
        HStack(alignment: .top, spacing: 8) {
            pickBadge(pick, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(tradePickTitle(pick, season: season))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Text(pickDetail(pick))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                if let note = assetNote(for: pick) {
                    assetTag(note, color: note.contains("看低") ? Theme.gold : Theme.mint)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pickBadge(_ pick: TradePick, size: CGFloat) -> some View {
        VStack(spacing: 1) {
            Text(String(pick.draftYear))
                .font(.system(size: size > 40 ? 11 : 10, weight: .heavy, design: .rounded))
                .foregroundStyle(pick.round == 1 ? Theme.mint : Theme.gold)
            Text(pick.round == 1 ? "首轮" : "次轮")
                .font(.system(size: size > 40 ? 10 : 9, weight: .bold))
                .foregroundStyle(pick.round == 1 ? Theme.mint : Theme.gold)
        }
        .frame(width: size, height: size)
        .background(pick.round == 1 ? Theme.active : Theme.warm, in: RoundedRectangle(cornerRadius: 10))
    }

    private var valuationAndRules: some View {
        let sentNeutralValue = evaluation.userGivenValue
        let receivedNeutralValue = evaluation.userReceivedValue
        let total = max(1, receivedNeutralValue + sentNeutralValue)
        let receivedRatio = min(0.88, max(0.12, receivedNeutralValue / total))
        let result = evaluation
        let userBefore = item.userCount
        let userAfter = userBefore - proposal.outgoingIDs.count + proposal.incomingIDs.count
        let partnerBefore = item.partner.rosterCount
        let partnerAfter = partnerBefore - proposal.incomingIDs.count + proposal.outgoingIDs.count
        let rosterOK = rosterLimitPasses(before: userBefore, after: userAfter)
            && rosterLimitPasses(before: partnerBefore, after: partnerAfter)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("按你的估价 · 得到 \(format(receivedNeutralValue)) / 送出 \(format(sentNeutralValue))")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.dim2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 6)
                Text("\(proposal.userGain >= 0 ? "+" : "")\(format(proposal.userGain))")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(proposal.userGain >= 0 ? Theme.mint : Theme.loss)
            }

            GeometryReader { bar in
                HStack(spacing: 3) {
                    Capsule()
                        .fill(Theme.mint)
                        .frame(width: max(8, (bar.size.width - 3) * receivedRatio))
                    Capsule()
                        .fill(Theme.loss.opacity(0.85))
                }
            }
            .frame(height: 6)

            HStack(spacing: 14) {
                inlineCheck("超帽 ≤110%", result.salaryRatioMatches)
                inlineCheck("硬工资帽", result.hardCapPasses)
                inlineCheck("人数 \(userBefore)→\(userAfter)", rosterOK)
                Spacer(minLength: 0)
            }
        }
    }

    private func inlineCheck(_ title: String, _ valid: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: valid ? "checkmark" : "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(valid ? Theme.mint : Theme.loss)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(valid ? Theme.muted : Theme.loss)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }

    private func assetTag(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.14), in: Capsule())
    }

    private func assetNotes(for player: Player) -> [String] {
        let prefix = "\(player.name)："
        return evaluation.assetNotes
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
    }

    private func assetNote(for pick: TradePick) -> String? {
        let prefix = "\(pick.draftYear) 年第 \(pick.round) 轮："
        return evaluation.assetNotes.first { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
    }

    private func pickDetail(_ pick: TradePick) -> String {
        let holder = tradePickHolder(pick, season: season, holderID: season.owner(of: pick))
        guard let range = item.pickRanges[pick.key] else { return holder }
        return "\(holder) · \(tradePositionLabel(range))"
    }

    private func format(_ value: Double) -> String {
        String(format: "%.1f", value)
    }
}
