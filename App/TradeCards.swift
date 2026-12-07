import BMCore
import SwiftUI

enum TradeProposalMode: String {
    case seek
    case ask
    case counter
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
    @EnvironmentObject private var assets: AssetLibrary
    @State private var page = 0

    private var partnerName: String {
        proposals.first.flatMap { season.team($0.partnerID)?.name } ?? "对方"
    }

    private var title: String {
        switch mode {
        case .seek: "寻求报价"
        case .ask: "\(partnerName) 的出价"
        case .counter: "对方还价"
        }
    }

    private var subtitle: String {
        switch mode {
        case .seek:
            "你送出 \(assetSummary) · \(Set(proposals.map(\.partnerID)).count) 支球队出价"
        case .ask:
            "你想要 \(assetSummary) · \(partnerName) 给了 \(proposals.count) 个方案"
        case .counter:
            "对方调整后的方案 · 接受即成交"
        }
    }

    private var subtitleDetail: String? {
        switch mode {
        case .seek:
            "左右滑动看各队方案，按对你的价值排序"
        case .ask:
            "都是 \(partnerName) 自己挑的，接受即成交"
        case .counter:
            nil
        }
    }

    private var bestProposalID: String? {
        proposals.max(by: { $0.userGain < $1.userGain })?.id
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let cardWidth = geometry.size.width - 44
                let stride = cardWidth + 12
                VStack(spacing: 10) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(title)
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(Theme.ink)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(subtitle)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(Theme.muted)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                if let subtitleDetail {
                                    Text(subtitleDetail)
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(Theme.muted.opacity(0.8))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                        Button("关闭") { dismiss() }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.mint)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    if proposals.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 24, weight: .light))
                                .foregroundStyle(Theme.muted)
                            Text("暂时没有合适的报价")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Theme.ink)
                            Text("可以调整我方筹码，或稍后再次询价。")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Theme.muted)
                        }
                        .frame(maxWidth: .infinity, minHeight: 220)
                        .padding(20)
                    } else {
                        HStack(spacing: 12) {
                            ForEach(proposals.indices, id: \.self) { index in
                                let proposal = proposals[index]
                                TradeProposalCard(
                                    season: season,
                                    proposal: proposal,
                                    index: index + 1,
                                    total: proposals.count,
                                    isBest: proposal.id == bestProposalID,
                                    onLoad: { onLoad(proposal) },
                                    onAccept: { onAccept(proposal) },
                                    onPlayerDetail: onPlayerDetail
                                )
                                .frame(width: cardWidth)
                                .opacity(index == page ? 1 : 0.55)
                                .scaleEffect(index == page ? 1 : 0.96)
                                .environmentObject(assets)
                            }
                        }
                        .offset(x: (geometry.size.width - cardWidth) / 2 - CGFloat(page) * stride)
                        .animation(.spring(response: 0.3, dampingFraction: 0.84), value: page)
                        .gesture(
                            DragGesture(minimumDistance: 15)
                                .onEnded { value in
                                    if value.translation.width < -45 {
                                        page = min(proposals.count - 1, page + 1)
                                    } else if value.translation.width > 45 {
                                        page = max(0, page - 1)
                                    }
                                }
                        )
                        .frame(width: geometry.size.width, alignment: .leading)
                        .clipped()

                        HStack(spacing: 5) {
                            ForEach(proposals.indices, id: \.self) { index in
                                Capsule()
                                    .fill(index == page ? Theme.mint : Theme.line)
                                    .frame(width: index == page ? 17 : 5, height: 5)
                            }
                        }
                        .padding(.top, 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .top)
                .background(Theme.background)
            }
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
        }
        .background(Theme.background)
    }
}

@MainActor
private struct TradeProposalCard: View {
    let season: Season
    let proposal: TradeProposal
    let index: Int
    let total: Int
    let isBest: Bool
    let onLoad: () -> Void
    let onAccept: () -> Void
    let onPlayerDetail: (Int) -> Void
    @EnvironmentObject private var assets: AssetLibrary

    private let tileColumns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    private var partner: Team? { season.team(proposal.partnerID) }
    private var outgoingPlayers: [Player] {
        proposal.outgoingIDs.compactMap { id in season.players.first { $0.id == id } }.sorted { $0.id < $1.id }
    }
    private var incomingPlayers: [Player] {
        proposal.incomingIDs.compactMap { id in season.players.first { $0.id == id } }.sorted { $0.id < $1.id }
    }
    private var sentNeutralValue: Double {
        season.bundleValue(players: outgoingPlayers, picks: Array(proposal.outgoingPicks))
    }
    private var receivedNeutralValue: Double {
        season.bundleValue(players: incomingPlayers, picks: Array(proposal.incomingPicks))
    }
    private var evaluation: TradeEvaluation? { try? season.evaluate(proposal.offer) }

    var body: some View {
        VStack(spacing: 0) {
            cardHeader
            VStack(alignment: .leading, spacing: 7) {
                assetSection(
                    title: "你得到",
                    players: incomingPlayers,
                    picks: proposal.incomingPicks.sorted(by: tradePickSort),
                    color: Theme.mint
                )
                HStack(spacing: 8) {
                    Rectangle().fill(Theme.line).frame(height: 1)
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.muted)
                    Rectangle().fill(Theme.line).frame(height: 1)
                }
                .padding(.horizontal, 6)
                assetSection(
                    title: "你送出",
                    players: outgoingPlayers,
                    picks: proposal.outgoingPicks.sorted(by: tradePickSort),
                    color: Theme.gold
                )
                valuationBlock
                ruleBlock
                HStack(spacing: 7) {
                    cardButton("载入交易台", icon: "square.and.pencil", primary: false, action: onLoad)
                    cardButton(
                        "接受方案",
                        icon: "checkmark",
                        primary: true,
                        disabled: !proposal.rulesCheck.isValid || !season.tradeWindowOpen,
                        action: onAccept
                    )
                }
            }
            .padding(9)
        }
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(isBest ? Theme.mint.opacity(0.75) : Theme.line, lineWidth: isBest ? 1.4 : 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
    }

    private var cardHeader: some View {
        HStack(spacing: 8) {
            if let partner {
                TeamMark(team: partner, warm: true, size: 31)
                    .environmentObject(assets)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text("\(partner?.city ?? "") \(partner?.name ?? "球队")")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text(partner.map { season.tradeStrategy(for: $0.id) } ?? "")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Theme.gold)
                }
                Text("方案 \(index)/\(total) · 耐心 \(season.tradePatience(for: proposal.partnerID))/5")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 2)
            if isBest {
                Text("最划算")
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Theme.mint, in: Capsule())
                    .fixedSize()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.tab)
    }

    private func assetSection(
        title: String,
        players: [Player],
        picks: [TradePick],
        color: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                Circle()
                    .fill(color)
                    .frame(width: 5, height: 5)
                Spacer()
                Text("\(players.count) 人 · \(picks.count) 签")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            if players.isEmpty && picks.isEmpty {
                Text("无资产")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            } else {
                LazyVGrid(columns: tileColumns, alignment: .leading, spacing: 5) {
                    ForEach(players) { player in
                        playerTile(player)
                    }
                    ForEach(picks, id: \.key) { pick in
                        pickTile(pick)
                    }
                }
            }
        }
        .padding(7)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 11))
    }

    private func playerTile(_ player: Player) -> some View {
        HStack(alignment: .top, spacing: 5) {
            PlayerThumb(playerID: player.id, name: player.name, width: 28, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(player.name)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text("\(player.position.code) · \(player.age) 岁")
                    .font(.system(size: 7, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                Text(playerSalaryText(player))
                    .font(.system(size: 7, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                HStack(spacing: 3) {
                    Text("\(player.rating)")
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.mint)
                    ForEach(Array(assetNotes(for: player).prefix(2).enumerated()), id: \.offset) { _, note in
                        tinyTag(note, color: note.contains("伤病") || note.contains("看低") ? Theme.gold : Theme.mint)
                    }
                    if assetNotes(for: player).isEmpty && years(player) <= 1 {
                        tinyTag("到期", color: Theme.muted)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.4) { onPlayerDetail(player.id) }
    }

    private func pickTile(_ pick: TradePick) -> some View {
        HStack(alignment: .top, spacing: 5) {
            Image(systemName: "sportscourt")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.gold)
                .frame(width: 27, height: 31)
                .background(Theme.warm, in: RoundedRectangle(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 2) {
                Text(pickTitle(pick))
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text("\(pickHolder(pick)) · \(pickRange(pick))")
                    .font(.system(size: 7, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                if let note = assetNote(for: pick) {
                    tinyTag(note, color: note.contains("看低") ? Theme.gold : Theme.mint)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 8))
    }

    private var valuationBlock: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text("按你的估价")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(Theme.muted)
                Text("得到 \(format(receivedNeutralValue)) · 送出 \(format(sentNeutralValue))")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 2)
            VStack(alignment: .trailing, spacing: 2) {
                Text("净收益")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(Theme.muted)
                Text("\(proposal.userGain >= 0 ? "+" : "")\(format(proposal.userGain))")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(proposal.userGain >= 0 ? Theme.mint : Theme.gold)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 9))
    }

    private var ruleBlock: some View {
        let result = evaluation
        let userAfter = season.roster(season.userTeamID).count - proposal.outgoingIDs.count + proposal.incomingIDs.count
        let partnerAfter = season.roster(proposal.partnerID).count - proposal.incomingIDs.count + proposal.outgoingIDs.count
        let rosterOK = rosterLimitPasses(before: season.roster(season.userTeamID).count, after: userAfter)
            && rosterLimitPasses(before: season.roster(proposal.partnerID).count, after: partnerAfter)
        let assetCountOK = proposal.outgoingIDs.count <= 5 && proposal.incomingIDs.count <= 5
            && proposal.outgoingPicks.count <= 4 && proposal.incomingPicks.count <= 4
        return VStack(spacing: 5) {
            HStack(spacing: 5) {
                ruleTag("薪金≤110%", result?.salaryRatioMatches)
                ruleTag("硬工资帽", result?.hardCapPasses)
            }
            HStack(spacing: 5) {
                ruleTag("人数 \(userAfter)/\(partnerAfter)", rosterOK)
                ruleTag("球员≤5 · 选秀权≤4", assetCountOK)
            }
        }
    }

    private func ruleTag(_ title: String, _ valid: Bool?) -> some View {
        HStack(spacing: 4) {
            Image(systemName: valid == true ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(valid == true ? Theme.mint : Theme.gold)
            Text(title)
                .font(.system(size: 7, weight: .semibold))
                .foregroundStyle(valid == true ? Theme.ink : Theme.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 22)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 7))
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
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(primary ? Theme.onAccent : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 37)
                .background(primary ? Theme.mint : Theme.tab, in: RoundedRectangle(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(primary ? Theme.accentBorder : Theme.line) }
        }
        .buttonStyle(.plain)
        .disabled(disabled || !season.tradeWindowOpen)
    }

    private func tinyTag(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.system(size: 6, weight: .bold))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(color.opacity(0.12), in: Capsule())
    }

    private func assetNotes(for player: Player) -> [String] {
        let prefix = "\(player.name)："
        return evaluation?.assetNotes
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) } ?? []
    }

    private func assetNote(for pick: TradePick) -> String? {
        let prefix = "\(pick.draftYear) 年第 \(pick.round) 轮："
        return evaluation?.assetNotes.first { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
    }

    private func playerSalaryText(_ player: Player) -> String {
        "\(tradeSalaryMoney(playerSalary(player)))×\(max(1, years(player)))"
    }

    private func playerSalary(_ player: Player) -> Int {
        guard season.day > season.leagueCalendar.tradeDeadlineDay else { return player.salary }
        return player.pendingContract?.salary ?? (player.contractYears >= 2 ? player.salary : 0)
    }

    private func years(_ player: Player) -> Int {
        guard season.day > season.leagueCalendar.tradeDeadlineDay else { return player.contractYears }
        return player.pendingContract?.years ?? (player.contractYears - 1)
    }

    private func pickTitle(_ pick: TradePick) -> String {
        let round = pick.round == 1 ? "首轮" : "次轮"
        let original = season.team(pick.originalTeamID)?.name ?? "球队"
        return "\(String(pick.draftYear)) \(round)（\(original)）"
    }

    private func pickHolder(_ pick: TradePick) -> String {
        let holder = season.teams.first { season.tradablePicks(of: $0.id).contains(pick) }
        guard let holder else { return "球队持有" }
        if holder.id == pick.originalTeamID { return "\(holder.name)自有" }
        return "\(holder.name)持有"
    }

    private func pickRange(_ pick: TradePick) -> String {
        let range = season.tradeValueRange(for: pick)
        return "#\(range.lowerBound)–#\(range.upperBound)"
    }

    private func rosterLimitPasses(before: Int, after: Int) -> Bool {
        !(after > SalaryRules.rosterMax && after > before)
            && !(after < SalaryRules.rosterMin && after < before)
    }

    private func format(_ value: Double) -> String {
        String(format: "%.1f", value)
    }
}

private func tradePickSort(_ lhs: TradePick, _ rhs: TradePick) -> Bool {
    if lhs.draftYear != rhs.draftYear { return lhs.draftYear < rhs.draftYear }
    if lhs.round != rhs.round { return lhs.round < rhs.round }
    return lhs.originalTeamID < rhs.originalTeamID
}
