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

    private var bestProposalID: String? {
        proposals.max(by: { $0.userGain < $1.userGain })?.id
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let cardWidth = geometry.size.width - 36
                let stride = cardWidth + 10
                VStack(spacing: 14) {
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
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 18)

                    if proposals.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 32, weight: .light))
                                .foregroundStyle(Theme.muted)
                            Text("暂时没有合适的报价")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(Theme.ink)
                            Text("可以调整我方筹码，或稍后再次询价。")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Theme.muted)
                        }
                        .frame(maxWidth: .infinity, minHeight: 280)
                        .padding(24)
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 14) {
                                HStack(alignment: .top, spacing: 10) {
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

                                HStack(spacing: 6) {
                                    ForEach(proposals.indices, id: \.self) { index in
                                        Capsule()
                                            .fill(index == page ? Theme.mint : Theme.line)
                                            .frame(width: index == page ? 22 : 6, height: 6)
                                    }
                                }
                                .padding(.top, 2)

                                Text("接受方案即成交，载入交易台可以再改 · 询价不扣耐心")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Theme.muted)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 18)
                                    .padding(.bottom, 16)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    private var partner: Team? { season.team(proposal.partnerID) }
    private var outgoingPlayers: [Player] {
        proposal.outgoingIDs.compactMap { id in season.players.first { $0.id == id } }.sorted { $0.id < $1.id }
    }
    private var incomingPlayers: [Player] {
        proposal.incomingIDs.compactMap { id in season.players.first { $0.id == id } }.sorted { $0.id < $1.id }
    }
    private var outgoingPicks: [TradePick] { proposal.outgoingPicks.sorted(by: tradePickSort) }
    private var incomingPicks: [TradePick] { proposal.incomingPicks.sorted(by: tradePickSort) }
    private var sentNeutralValue: Double {
        season.bundleValue(players: outgoingPlayers, picks: outgoingPicks)
    }
    private var receivedNeutralValue: Double {
        season.bundleValue(players: incomingPlayers, picks: incomingPicks)
    }
    private var incomingSalary: Int {
        incomingPlayers.reduce(0) { $0 + playerSalary($1) }
    }
    private var outgoingSalary: Int {
        outgoingPlayers.reduce(0) { $0 + playerSalary($1) }
    }
    private var evaluation: TradeEvaluation? { try? season.evaluate(proposal.offer) }

    var body: some View {
        VStack(spacing: 0) {
            cardHeader
            Rectangle().fill(Theme.line).frame(height: 1)

            VStack(alignment: .leading, spacing: 14) {
                assetSection(
                    title: "你得到",
                    salaryLabel: "收进 \(tradeSalaryMoney(incomingSalary))",
                    players: incomingPlayers,
                    picks: incomingPicks,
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
                    salaryLabel: "送出 \(tradeSalaryMoney(outgoingSalary))",
                    players: outgoingPlayers,
                    picks: outgoingPicks,
                    accent: Theme.muted
                )
            }
            .padding(16)

            Rectangle().fill(Theme.line).frame(height: 1)

            VStack(alignment: .leading, spacing: 12) {
                valuationAndRules
                HStack(spacing: 10) {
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
        HStack(spacing: 12) {
            if let partner {
                TeamMark(team: partner, warm: true, size: 42)
                    .environmentObject(assets)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(partner?.name ?? "球队")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    if let partner {
                        Text(season.tradeStrategy(for: partner.id))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.gold)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Theme.warm, in: Capsule())
                    }
                    if isBest {
                        Text("最划算")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Theme.mint, in: Capsule())
                    }
                }
                if let partner {
                    Text("\(partner.conference == .east ? "东部" : "西部")第 \(season.conferenceRank(of: partner.id)) · 耐心 \(season.tradePatience(for: partner.id))/5")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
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
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text("综评 \(player.rating)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.mint)
                }
                Text("\(player.position.code) · \(player.age) 岁 · \(playerSalaryText(player))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                let notes = assetNotes(for: player)
                if !notes.isEmpty || years(player) <= 1 {
                    HStack(spacing: 6) {
                        ForEach(Array(notes.prefix(2).enumerated()), id: \.offset) { _, note in
                            assetTag(note, color: note.contains("伤病") || note.contains("看低") ? Theme.gold : Theme.mint)
                        }
                        if notes.isEmpty && years(player) <= 1 {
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
                Text(pickTitle(pick))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text("\(pickHolder(pick)) · 预计 \(pickRange(pick)) 顺位")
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
                Text(playerSalaryText(player))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("综评 \(player.rating)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.mint)
                if let note = assetNotes(for: player).first {
                    assetTag(note, color: note.contains("伤病") || note.contains("看低") ? Theme.gold : Theme.mint)
                } else if years(player) <= 1 {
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
                Text(pickTitle(pick))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Text("\(pickHolder(pick)) · \(pickRange(pick))")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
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
        let total = max(1, receivedNeutralValue + sentNeutralValue)
        let receivedRatio = min(0.88, max(0.12, receivedNeutralValue / total))
        let result = evaluation
        let userBefore = season.roster(season.userTeamID).count
        let userAfter = userBefore - proposal.outgoingIDs.count + proposal.incomingIDs.count
        let partnerBefore = season.roster(proposal.partnerID).count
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
                inlineCheck("超帽 ≤110%", result?.salaryRatioMatches == true)
                inlineCheck("硬工资帽", result?.hardCapPasses == true)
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
