import BMCore
import SwiftUI

private enum TradeDeskTab: String, CaseIterable {
    case desk = "交易台"
    case received = "收到报价"
    case history = "交易记录"
}

private enum TradePickerSide: String, Identifiable, Equatable {
    case user
    case partner

    var id: String { rawValue }
}

private enum TradeDeskSheet: Identifiable {
    case picker(TradePickerSide)
    case partners
    case proposals([TradeProposal], TradeProposalMode, String)

    var id: String {
        switch self {
        case .picker(let side): return "picker-\(side.id)"
        case .partners: return "partners"
        case .proposals(_, let mode, let summary): return "proposals-\(mode.rawValue)-\(summary)"
        }
    }
}

@MainActor
struct TradeDesk: View {
    let initialSeason: Season
    let team: Team
    @ObservedObject var game: GameController
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var assets: AssetLibrary
    @State private var pendingForcedOffer: TradeOffer?
    @State private var tab: TradeDeskTab = .desk
    @State private var partnerID: Int?
    @State private var outgoingIDs: Set<Int> = []
    @State private var outgoingPicks: Set<TradePick> = []
    @State private var incomingIDs: Set<Int> = []
    @State private var incomingPicks: Set<TradePick> = []
    @State private var activeSheet: TradeDeskSheet?
    @State private var playerDetailRequest: PlayerDetailRequest?
    @State private var sheetPlayerDetail: PlayerDetailRequest?
    @State private var historyFilter = "全部"
    @State private var historyGroupLimit = 20
    @State private var cachedEvaluation: TradeEvaluation?

    init(initialSeason: Season, team: Team, game: GameController, draftTarget: DraftPick? = nil) {
        self.initialSeason = initialSeason
        self.team = team
        self.game = game
        guard let draftTarget else { return }
        let pick = draftTarget.asset(year: initialSeason.previewDraftYear)
        if draftTarget.teamID == team.id {
            _outgoingPicks = State(initialValue: [pick])
        } else {
            _partnerID = State(initialValue: draftTarget.teamID)
            _incomingPicks = State(initialValue: [pick])
        }
    }

    private var season: Season { game.season ?? initialSeason }
    private var partner: Team? { partnerID.flatMap(season.team) }
    private var offer: TradeOffer {
        TradeOffer(
            partnerID: partnerID ?? -1,
            outgoingIDs: outgoingIDs,
            incomingIDs: incomingIDs,
            outgoingPicks: outgoingPicks,
            incomingPicks: incomingPicks
        )
    }
    private var evaluation: TradeEvaluation? { cachedEvaluation }

    private var evaluationKey: Int {
        var h = Hasher()
        h.combine(partnerID)
        h.combine(outgoingIDs)
        h.combine(incomingIDs)
        h.combine(outgoingPicks)
        h.combine(incomingPicks)
        h.combine(season.day)
        h.combine(season.tradePatience(for: partnerID ?? -1))
        return h.finalize()
    }

    private func refreshEvaluation() {
        guard partnerID != nil else {
            cachedEvaluation = nil
            return
        }
        cachedEvaluation = try? season.evaluate(offer, includeCounter: false)
    }
    private var outgoingPlayers: [Player] {
        season.players.filter { outgoingIDs.contains($0.id) }.sorted { $0.id < $1.id }
    }
    private var incomingPlayers: [Player] {
        season.players.filter { incomingIDs.contains($0.id) }.sorted { $0.id < $1.id }
    }
    private var canTrade: Bool {
        guard let evaluation else { return false }
        return season.tradeWindowOpen && !game.busy && hasOutgoingAssets && hasIncomingAssets
            && evaluation.problem == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !game.showDraftTrade {
                header
                tabPicker
            }
            if !season.tradeWindowOpen {
                closedWindowBanner
            }
            switch tab {
            case .desk:
                deskContent
            case .received:
                receivedContent
            case .history:
                historyContent
            }
        }
        .onAppear { refreshEvaluation() }
        .onChange(of: evaluationKey) { _ in refreshEvaluation() }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .partners:
                TradePartnerPicker(season: season, userTeamID: team.id) { selectedTeamID in
                    if partnerID != selectedTeamID {
                        partnerID = selectedTeamID
                        incomingIDs.removeAll()
                        incomingPicks.removeAll()
                    }
                    activeSheet = nil
                }
                .environmentObject(assets)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            case .picker(let side):
                TradeAssetPicker(
                    season: season,
                    teamID: side == .user ? team.id : (partnerID ?? -1),
                    selectedPlayerIDs: side == .user ? outgoingIDs : incomingIDs,
                    selectedPicks: side == .user ? outgoingPicks : incomingPicks,
                    title: side == .user ? "我方送出" : "\(partner?.name ?? "对方")送出",
                    onSave: { playerIDs, picks in
                        if side == .user {
                            outgoingIDs = playerIDs
                            outgoingPicks = picks
                        } else {
                            incomingIDs = playerIDs
                            incomingPicks = picks
                        }
                        activeSheet = nil
                    },
                    onPlayerDetail: { sheetPlayerDetail = PlayerDetailRequest(playerID: $0) }
                )
                .fullScreenCover(item: $sheetPlayerDetail, content: playerDetail)
                .environmentObject(assets)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            case .proposals(let proposals, let mode, let assetSummary):
                TradeProposalCarousel(
                    season: season,
                    proposals: proposals,
                    mode: mode,
                    assetSummary: assetSummary,
                    onLoad: loadProposal,
                    onAccept: { proposal in
                        activeSheet = nil
                        Task {
                            await game.acceptTradeProposal(proposal)
                            clearPackage()
                        }
                    },
                    onPlayerDetail: { sheetPlayerDetail = PlayerDetailRequest(playerID: $0) }
                )
                .fullScreenCover(item: $sheetPlayerDetail, content: playerDetail)
                .environmentObject(assets)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
        .fullScreenCover(item: $playerDetailRequest, content: playerDetail)
        .alert("确认强制交易？", isPresented: Binding(
            get: { pendingForcedOffer != nil },
            set: { if !$0 { pendingForcedOffer = nil } }
        ), presenting: pendingForcedOffer) { proposed in
            Button("取消", role: .cancel) {}
            Button("确认成交", role: .destructive) {
                submit(proposed, force: true)
            }
        } message: { proposed in
            let name = season.team(proposed.partnerID)?.name ?? "对方"
            let sent = assetSummary(playerIDs: proposed.outgoingIDs, picks: proposed.outgoingPicks, limit: .max)
            let received = assetSummary(playerIDs: proposed.incomingIDs, picks: proposed.incomingPicks, limit: .max)
            Text("我方送出：\(sent)\n\(name)送出：\(received)\n\n仅本次忽略对方意愿和耐心。确认后立即成交并保存。" + clockWarning)
        }
        .onAppear(perform: consumePendingTradeTarget)
        .onChange(of: game.pendingTradeTargetPlayerID) { _ in consumePendingTradeTarget() }
    }

    private func playerDetail(_ request: PlayerDetailRequest) -> some View {
        PlayerDetailSheet(playerID: request.playerID, season: season, team: detailTeam(for: request.playerID))
            .environmentObject(game)
            .environmentObject(themeStore)
            .environmentObject(assets)
    }

    private func clockWarning(for picks: Set<TradePick>) -> String {
        guard season.awaitingUserDraftPick, let slot = season.currentDraftPick,
              picks.contains(slot.asset(year: season.previewDraftYear)) else { return "" }
        return "送出当前签后，对方会立即选人，直到下一个我方签位或本轮结束才会暂停。"
    }

    private var clockWarning: String { clockWarning(for: outgoingPicks) }

    private func consumePendingTradeTarget() {
        guard let targetPartner = game.pendingTradePartnerID,
              let targetPlayer = game.pendingTradeTargetPlayerID else { return }
        tab = .desk
        if partnerID != targetPartner {
            partnerID = targetPartner
            incomingIDs = [targetPlayer]
            incomingPicks = []
        } else {
            incomingIDs.insert(targetPlayer)
        }
        game.pendingTradePartnerID = nil
        game.pendingTradeTargetPlayerID = nil
    }

    private var header: some View {
        HStack(spacing: 9) {
            if assets.teamLogo(team.id) != nil {
                TeamMark(team: team, size: 58)
            }
            DeskHeader(overline: "\(team.code) / 球队运营", title: "交易", subtitle: tradeDate(season.day))
            Text(season.tradeWindowStatus)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(season.tradeWindowOpen ? Theme.mint : Theme.muted)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .frame(maxWidth: 150, alignment: .trailing)
        }
    }

    private var tabPicker: some View {
        HStack(spacing: 4) {
            ForEach(TradeDeskTab.allCases, id: \.self) { item in
                let selected = tab == item
                Button {
                    tab = item
                } label: {
                    HStack(spacing: 5) {
                        Text(item.rawValue)
                        if item == .received, !season.tradeOffers.isEmpty {
                            Text("\(season.tradeOffers.count)")
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(minWidth: 19, minHeight: 19)
                                .background(Theme.loss, in: Circle())
                        }
                    }
                    .font(.system(size: 14, weight: selected ? .bold : .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .foregroundStyle(selected ? Theme.onAccent : Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(selected ? Theme.mint : Color.clear, in: RoundedRectangle(cornerRadius: 11))
                    .deskTapTarget()
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Theme.tab, in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line) }
    }

    private var closedWindowBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.gold)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text("交易窗口已关闭")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text(season.tradeWindowStatus)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
        }
        .padding(14)
        .background(Theme.warm.opacity(0.65), in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.gold.opacity(0.35)) }
    }

    @ViewBuilder
    private var deskContent: some View {
        if let partner {
            selectedDesk(partner)
        } else {
            emptyDesk
        }
    }

    private var emptyDesk: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                choosePartner()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 40, height: 40)
                        .background(Theme.active, in: RoundedRectangle(cornerRadius: 11))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("选择交易对象")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Text("不选球队时，全联盟都可以向你出价")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 3) {
                        Text("选择")
                            .font(.system(size: 13, weight: .semibold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(Theme.mint)
                }
                .padding(14)
                .background(Theme.panel.opacity(0.75), in: RoundedRectangle(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Theme.mint.opacity(0.6), style: StrokeStyle(lineWidth: 1.3, dash: [6, 4]))
                }
            }
            .buttonStyle(.plain)
            .disabled(!season.tradeWindowOpen || game.busy)

            HStack(alignment: .top, spacing: 10) {
                assetColumn(
                    team: team,
                    title: "我方筹码",
                    players: outgoingPlayers,
                    picks: outgoingPicks.sorted(by: tradePickSort),
                    tint: Theme.mint,
                    fill: Theme.panel,
                    border: Theme.accentBorder,
                    minHeight: 230,
                    onTap: { activeSheet = .picker(.user) },
                    onPlayerDetail: openPlayerDetail
                )
                .disabled(!season.tradeWindowOpen)

                VStack(alignment: .leading, spacing: 10) {
                    Spacer(minLength: 10)
                    Text("还没选交易对象")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text("放好你的筹码后点「寻求报价」，各队会按自己的需要出价。")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(3)
                    Text("也可以先选一支球队，再挑对方的球员。")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(3)
                    Spacer(minLength: 10)
                }
                .frame(maxWidth: .infinity, minHeight: 230, alignment: .leading)
                .padding(14)
                .background(Theme.panel.opacity(0.45), in: RoundedRectangle(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                }
            }

            explanationCard(
                title: "寻求报价会怎么算",
                detail: "每支球队从自己的名单和选秀权里，挑出满足薪金和人数规则、价值不低于你筹码的方案。重建队多给年轻球员和选秀权，争冠队多给即战力。"
            )

            actionButton("寻求报价（全联盟）", icon: "sparkles", primary: true) {
                requestLeagueOffers()
            }
            .disabled(!season.tradeWindowOpen || !hasOutgoingAssets || game.busy)

            Text("寻求报价不扣耐心 · 长按球员查看详情")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
        }
    }

    private func selectedDesk(_ partner: Team) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            partnerSummary(partner)
            if game.showDraftTrade, season.awaitingUserDraftPick, let slot = season.currentDraftPick {
                let pick = slot.asset(year: season.previewDraftYear)
                let selected = outgoingPicks.contains(pick)
                DeskButton(selected ? "撤下当前签位 #\(slot.id)" : "加入当前签位 #\(slot.id)",
                           icon: selected ? "minus.circle" : "plus.circle") {
                    if selected { outgoingPicks.remove(pick) } else { outgoingPicks.insert(pick) }
                }
                .disabled(game.busy || (!selected && outgoingPicks.count >= 4))
                .accessibilityIdentifier("draft-toggle-current")
            }

            HStack(alignment: .top, spacing: 10) {
                assetColumn(
                    team: team,
                    title: hasOutgoingAssets ? "我方送出" : "我方筹码",
                    players: outgoingPlayers,
                    picks: outgoingPicks.sorted(by: tradePickSort),
                    tint: Theme.mint,
                    fill: Theme.panel,
                    border: Theme.accentBorder,
                    minHeight: 185,
                    emptyHint: hasIncomingAssets
                        ? "点「请\(partner.name)出价」，对方会从你的名单里挑筹码，也可以先放几个"
                        : "最多 5 名球员、4 个选秀权",
                    onTap: { activeSheet = .picker(.user) },
                    onPlayerDetail: openPlayerDetail
                )
                .disabled(!season.tradeWindowOpen)

                assetColumn(
                    team: partner,
                    title: hasOutgoingAssets ? "对方送出" : "我想要",
                    players: incomingPlayers,
                    picks: incomingPicks.sorted(by: tradePickSort),
                    tint: Theme.gold,
                    fill: Theme.panel,
                    border: Theme.warmBorder,
                    minHeight: 185,
                    onTap: { activeSheet = .picker(.partner) },
                    onPlayerDetail: openPlayerDetail
                )
                .disabled(!season.tradeWindowOpen)
            }

            if let evaluation {
                intentionCard(evaluation, partner: partner)
            } else {
                explanationCard(
                    title: hasIncomingAssets ? "请\(partner.name)出价" : "交易估价",
                    detail: hasIncomingAssets
                        ? "我方筹码可以空着，也可以先放几个。点下方按钮，\(partner.name)会按球队策略从你这边挑它想要的资产。"
                        : "选择双方资产后，这里会显示估价、薪金与人数规则和对方意愿。"
                )
            }

            actionRow(partner)

            Text("询价不扣耐心 · 只有提交报价被拒才会扣耐心 · 长按球员查看详情")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
        }
    }

    private func partnerSummary(_ partner: Team) -> some View {
        HStack(spacing: 12) {
            TeamMark(team: partner, warm: true, size: 42)
                .environmentObject(assets)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text("\(partner.city) \(partner.name)")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text(season.tradeStrategy(for: partner.id))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.gold)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Theme.warm, in: Capsule())
                }
                HStack(spacing: 6) {
                    Text("\(partner.conference == .east ? "东部" : "西部")第 \(season.conferenceRank(of: partner.id)) · 耐心")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.muted)
                    HStack(spacing: 3) {
                        ForEach(0..<5, id: \.self) { index in
                            Circle()
                                .fill(index < season.tradePatience(for: partner.id) ? Theme.mint : Theme.line)
                                .frame(width: 7, height: 7)
                        }
                    }
                }
                Text(partnerPreference(for: partner.id))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Button {
                choosePartner()
            } label: {
                HStack(spacing: 2) {
                    Text("更换")
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.mint)
            }
            .buttonStyle(.plain)
            .disabled(!season.tradeWindowOpen || game.busy)
        }
        .padding(14)
        .deskCard()
    }

    private func intentionCard(_ evaluation: TradeEvaluation, partner: Team) -> some View {
        let userAfter = season.roster(team.id).count - outgoingIDs.count + incomingIDs.count
        let partnerAfter = season.roster(partner.id).count - incomingIDs.count + outgoingIDs.count
        let rosterOK = rosterLimitPasses(before: season.roster(team.id).count, after: userAfter)
            && rosterLimitPasses(before: season.roster(partner.id).count, after: partnerAfter)
        let countOK = outgoingIDs.count <= 5 && incomingIDs.count <= 5
            && outgoingPicks.count <= 4 && incomingPicks.count <= 4
        let patience = season.tradePatience(for: partner.id)
        let surcharge = max(0, 5 - patience) * 3
        let verdictColor: Color
        switch evaluation.verdict {
        case .accept: verdictColor = Theme.mint
        case .counter: verdictColor = Theme.gold
        case .reject, .invalid: verdictColor = Theme.loss
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(verdictText(evaluation))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(verdictColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 6)
                Text("耐心 \(patience)/5" + (surcharge > 0 ? " · 要价 +\(surcharge)%" : ""))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }

            VStack(spacing: 6) {
                GeometryReader { geometry in
                    let markerX = min(
                        geometry.size.width - 7,
                        max(7, geometry.size.width * CGFloat(evaluation.interest))
                    )
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Theme.loss, Theme.gold, Theme.mint],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(height: 8)
                        Circle()
                            .fill(Theme.panel)
                            .frame(width: 14, height: 14)
                            .overlay { Circle().strokeBorder(Theme.ink.opacity(0.65), lineWidth: 1.5) }
                            .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                            .offset(x: markerX - 7)
                    }
                }
                .frame(height: 14)
                .accessibilityHidden(true)

                HStack {
                    Text("拒绝")
                    Spacer()
                    Text("还价")
                    Spacer()
                    Text("接受")
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
            }

            Rectangle().fill(Theme.line).frame(height: 1)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 8) {
                inlineRuleRow("超帽薪金 ≤110%", evaluation.salaryRatioMatches)
                inlineRuleRow("硬工资帽", evaluation.hardCapPasses)
                inlineRuleRow("两队 13–18 人", rosterOK, detail: "\(userAfter)/\(partnerAfter)")
                inlineRuleRow("每方 ≤5 人 / ≤4 签", countOK)
            }

            Rectangle().fill(Theme.line).frame(height: 1)

            HStack {
                Text("你送出价值 \(formatValue(evaluation.userGivenValue))")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("对方要价 \(formatValue(evaluation.partnerRequiredValue))")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(14)
        .deskCard()
    }

    private func inlineRuleRow(_ title: String, _ valid: Bool, detail: String = "") -> some View {
        HStack(spacing: 5) {
            Image(systemName: valid ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(valid ? Theme.mint : Theme.loss)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(valid ? Theme.ink : Theme.loss)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            if !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    @ViewBuilder
    private func actionRow(_ partner: Team) -> some View {
        let patience = season.tradePatience(for: partner.id)
        if !clockWarning.isEmpty {
            Label(clockWarning, systemImage: "clock.arrow.circlepath")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.gold)
                .fixedSize(horizontal: false, vertical: true)
        }
        if patience == 0 {
            actionButton("\(partner.name)暂停谈判，耐心恢复后再来", icon: "clock", primary: false) {}
                .disabled(true)
        } else if hasOutgoingAssets && hasIncomingAssets {
            HStack(spacing: 10) {
                actionButton("请\(partner.name)重新出价", icon: "arrowshape.turn.up.left") {
                    requestPartnerOffers()
                }
                .disabled(!season.tradeWindowOpen || game.busy)

                actionButton("提交报价", icon: "arrow.left.arrow.right", primary: true) {
                    submit(offer)
                }
                .disabled(!canTrade)
            }
        } else {
            actionButton("请\(partner.name)出价", icon: "sparkles", primary: true) {
                requestPartnerOffers()
            }
            .disabled(!season.tradeWindowOpen || game.busy || (!hasOutgoingAssets && !hasIncomingAssets))
        }
        if season.tradeWindowOpen {
            Button {
                pendingForcedOffer = offer
            } label: {
                HStack(spacing: 8) {
                    Label("强制交易", systemImage: "bolt.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(canTrade ? Theme.gold : Theme.muted)
                    Spacer(minLength: 0)
                    Text(canTrade ? "仅本次忽略对方意愿和耐心" :
                            (hasOutgoingAssets && hasIncomingAssets ? "请先满足交易规则" : "请先选好双方筹码"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(canTrade ? Theme.warm : Theme.panel, in: RoundedRectangle(cornerRadius: 13))
                .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(canTrade ? Theme.warmBorder : Theme.line) }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("force-trade")
            .disabled(!canTrade)
        }
    }

    private var receivedContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            if season.tradeOffers.isEmpty {
                emptyState(
                    icon: "tray",
                    title: "暂时没有收到报价",
                    detail: "交易窗口开放时，AI 球队可能会主动向你提交交易方案。"
                )
            } else {
                ForEach(season.tradeOffers.sorted(by: { $0.createdDay > $1.createdDay })) { offer in
                    receivedOfferCard(offer)
                }
            }
            Text("截止日前，AI 球队会不定期向你报价，最多同时 3 份")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
                .padding(.top, 2)
        }
    }

    private func receivedOfferCard(_ offer: IncomingTradeOffer) -> some View {
        let partner = season.team(offer.teamID)
        let givingPlayers = offer.userOutgoingIDs.compactMap { id in season.players.first { $0.id == id } }
            .sorted { $0.id < $1.id }
        let incomingPlayers = offer.userIncomingIDs.compactMap { id in season.players.first { $0.id == id } }
            .sorted { $0.id < $1.id }
        let userRosterBefore = season.roster(team.id).count
        let rosterAfter = userRosterBefore - givingPlayers.count + incomingPlayers.count
        let givingSalary = givingPlayers.reduce(0) { $0 + season.tradeSalary($1) }
        let incomingSalary = incomingPlayers.reduce(0) { $0 + season.tradeSalary($1) }
        let salaryChange = incomingSalary - givingSalary
        let valid = offerStillValid(offer)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                if let partner {
                    TeamMark(team: partner, warm: true, size: 40)
                        .environmentObject(assets)
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("\(partner?.city ?? "") \(partner?.name ?? "球队")")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        Text(partner.map { season.tradeStrategy(for: $0.id) } ?? "")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.gold)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Theme.warm, in: Capsule())
                    }
                    Text("\(tradeDate(offer.createdDay)) 报价")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 4)
                Text("\(max(0, offer.expiresDay - season.day)) 天后失效")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.gold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.warm, in: Capsule())
            }

            Rectangle().fill(Theme.line).frame(height: 1)

            receivedAssetSection(
                title: "你送出",
                salaryText: tradeSalaryMoney(givingSalary),
                accent: Theme.muted,
                players: givingPlayers,
                picks: offer.userOutgoingPicks.sorted(by: tradePickSort),
                holderID: team.id
            )

            Rectangle().fill(Theme.line).frame(height: 1)

            receivedAssetSection(
                title: "你得到",
                salaryText: tradeSalaryMoney(incomingSalary),
                accent: Theme.mint,
                players: incomingPlayers,
                picks: offer.userIncomingPicks.sorted(by: tradePickSort),
                holderID: offer.teamID
            )

            Rectangle().fill(Theme.line).frame(height: 1)

            HStack {
                Text("薪金 \(signedTradeSalary(salaryChange))")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.dim2)
                Spacer(minLength: 0)
                Text("名单 \(userRosterBefore) → \(rosterAfter) 人")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.mint)
            }

            if !valid {
                Text(offer.expiresDay < season.day ? "这份报价已过期" : "资产已变化，这份报价已失效")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.loss)
            } else if !clockWarning(for: offer.userOutgoingPicks).isEmpty {
                Text(clockWarning(for: offer.userOutgoingPicks))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.gold)
            }

            HStack(spacing: 8) {
                actionButton("拒绝", icon: "xmark") {
                    Task { await game.rejectIncomingTradeOffer(id: offer.id) }
                }
                .disabled(!season.tradeWindowOpen || game.busy)
                actionButton("还价", icon: "arrowshape.turn.up.left") {
                    partnerID = offer.teamID
                    outgoingIDs = offer.userOutgoingIDs
                    outgoingPicks = offer.userOutgoingPicks
                    incomingIDs = offer.userIncomingIDs
                    incomingPicks = offer.userIncomingPicks
                    tab = .desk
                }
                .disabled(!valid || !season.tradeWindowOpen || game.busy)
                actionButton("接受", icon: "checkmark", primary: true) {
                    Task { await game.acceptIncomingTradeOffer(id: offer.id) }
                }
                .disabled(!valid || !season.tradeWindowOpen || game.busy)
            }
        }
        .padding(16)
        .deskCard()
    }

    private func receivedAssetSection(
        title: String,
        salaryText: String,
        accent: Color,
        players: [Player],
        picks: [TradePick],
        holderID: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(accent)
                Spacer()
                Text(salaryText)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.muted)
            }
            if players.isEmpty && picks.isEmpty {
                Text("无资产")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            ForEach(players) { player in
                receivedPlayerRow(player)
            }
            ForEach(picks, id: \.key) { pick in
                receivedPickRow(pick, holderID: holderID)
            }
        }
    }

    private func receivedPlayerRow(_ player: Player) -> some View {
        HStack(spacing: 10) {
            PlayerThumb(playerID: player.id, name: player.name, width: 38, height: 46)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(player.name)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text("\(player.rating)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.mint)
                }
                Text("\(player.position.code) · \(player.age) 岁")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(season.tradeContractText(player))
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.4) { openPlayerDetail(player.id) }
    }

    private func receivedPickRow(_ pick: TradePick, holderID: Int) -> some View {
        HStack(spacing: 10) {
            pickYearBadge(pick, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(tradePickTitle(pick, season: season))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text("\(tradePickHolder(pick, season: season, holderID: holderID)) · \(tradePickRange(pick, season: season))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private var historyContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                ForEach(["全部", "我的球队", "联盟"], id: \.self) { item in
                    let selected = historyFilter == item
                    Button(item) { historyFilter = item }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(selected ? Theme.onAccent : Theme.muted)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(selected ? Theme.mint : Theme.panel, in: Capsule())
                        .overlay { Capsule().strokeBorder(selected ? Theme.accentBorder : Theme.line) }
                        .buttonStyle(.plain)
                }
                Spacer()
            }
            let records = filteredHistory
            if records.isEmpty {
                emptyState(icon: "clock.arrow.circlepath", title: "还没有交易记录", detail: "交易完成后，会按日期保存在这里。")
            } else {
                let groups = historyGroups(records)
                LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(groups.prefix(historyGroupLimit)) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(group.title)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, 2)
                        ForEach(group.records) { record in
                            historyCard(record)
                        }
                    }
                }
                if groups.count > historyGroupLimit {
                    Button {
                        historyGroupLimit += 20
                    } label: {
                        Text("显示更早的交易（还有 \(groups.count - historyGroupLimit) 天）")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.mint)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
                    }
                    .buttonStyle(.plain)
                }
                }
            }
        }
        .onChange(of: historyFilter) { _ in historyGroupLimit = 20 }
    }

    private var filteredHistory: [TradeRecord] {
        switch historyFilter {
        case "我的球队":
            return season.tradeHistory.filter { $0.teamA == team.id || $0.teamB == team.id }.sorted { $0.id > $1.id }
        case "联盟":
            return season.tradeHistory.filter { $0.teamA != team.id && $0.teamB != team.id }.sorted { $0.id > $1.id }
        default:
            return season.tradeHistory.sorted { $0.id > $1.id }
        }
    }

    private func historyGroups(_ records: [TradeRecord]) -> [TradeHistoryGroup] {
        let grouped = Dictionary(grouping: records) { "\($0.seasonStartYear)-\($0.day)" }
        return grouped.map { key, values in
            let first = values[0]
            let seasonLabel = "\(String(first.seasonStartYear))–\(String(format: "%02d", (first.seasonStartYear + 1) % 100))"
            let date = LeagueCalendar(startYear: first.seasonStartYear).date(of: first.day)
            return TradeHistoryGroup(
                key: key,
                title: "\(seasonLabel) 赛季 · \(fixtureDate(date))",
                records: values.sorted { $0.id > $1.id }
            )
        }.sorted { $0.records[0].id > $1.records[0].id }
    }

    private func historyCard(_ record: TradeRecord) -> some View {
        let teamA = season.team(record.teamA)
        let teamB = season.team(record.teamB)
        let isUserTrade = record.teamA == team.id || record.teamB == team.id
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("\(teamA?.name ?? "球队") ↔ \(teamB?.name ?? "球队")")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Spacer()
                if isUserTrade {
                    Text("我的交易")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Theme.active, in: Capsule())
                } else {
                    Text(historyKind(record.kind))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
            }

            Rectangle().fill(Theme.line).frame(height: 1)

            HStack(alignment: .top, spacing: 12) {
                snapshotColumn(title: "\(teamA?.name ?? "球队") 收到", assets: record.teamAReceived, holderID: record.teamA)
                Rectangle().fill(Theme.line).frame(width: 1)
                snapshotColumn(title: "\(teamB?.name ?? "球队") 收到", assets: record.teamBReceived, holderID: record.teamB)
            }
        }
        .padding(14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(isUserTrade ? Theme.mint.opacity(0.65) : Theme.line, lineWidth: isUserTrade ? 1.3 : 1)
        }
    }

    private func assetColumn(
        team: Team,
        title: String,
        players: [Player],
        picks: [TradePick],
        tint: Color,
        fill: Color,
        border: Color,
        minHeight: CGFloat,
        emptyHint: String = "最多 5 名球员、4 个选秀权",
        onTap: @escaping () -> Void,
        onPlayerDetail: ((Int) -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                TeamMark(team: team, warm: team.id != self.team.id, size: 28)
                    .environmentObject(assets)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text("\(players.count + picks.count) 项")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
            }

            Rectangle().fill(Theme.line).frame(height: 1)

            if players.isEmpty && picks.isEmpty {
                Text(emptyHint)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)
                    .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(players) { player in
                        compactPlayerRow(player, onLongPress: onPlayerDetail, notes: playerAssetNotes(player))
                    }
                    ForEach(picks, id: \.key) { pick in
                        compactPickRow(pick, holderID: season.owner(of: pick), note: pickAssetNote(pick))
                    }
                }
            }

            Spacer(minLength: 4)

            Button(action: onTap) {
                Label("球员 / 选秀权", systemImage: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)

            Rectangle().fill(Theme.line).frame(height: 1)

            HStack {
                Text("薪金")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                Text(tradeSalaryMoney(players.reduce(0) { $0 + season.tradeSalary($1) }))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
        .background(fill, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(border, lineWidth: 1)
        }
    }

    private func compactPlayerRow(
        _ player: Player,
        onLongPress: ((Int) -> Void)?,
        notes: [String] = []
    ) -> some View {
        HStack(alignment: .top, spacing: 7) {
            PlayerThumb(playerID: player.id, name: player.name, width: 32, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(player.name)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                HStack(spacing: 4) {
                    Text("\(player.position.code) · \(player.age) 岁")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Text("\(player.rating)")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.mint)
                }
                Text(season.tradeContractText(player))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let note = notes.first {
                    assetTag(note, color: note.contains("看低") || note.contains("伤病") ? Theme.gold : Theme.mint)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.4) {
            onLongPress?(player.id)
        }
    }

    private func compactPickRow(_ pick: TradePick, holderID: Int, note: String? = nil) -> some View {
        let origin = season.team(pick.originalTeamID)?.name ?? "球队"
        return HStack(alignment: .top, spacing: 8) {
            pickYearBadge(pick, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(tradePickRange(pick, season: season))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Text(holderID == pick.originalTeamID ? "\(origin)自有" : "原属\(origin)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let note {
                    assetTag(note, color: note.contains("看低") ? Theme.gold : Theme.mint)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func pickYearBadge(_ pick: TradePick, size: CGFloat) -> some View {
        VStack(spacing: 1) {
            Text(String(pick.draftYear))
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(pick.round == 1 ? Theme.mint : Theme.gold)
            Text(pick.round == 1 ? "首轮" : "次轮")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(pick.round == 1 ? Theme.mint : Theme.gold)
        }
        .frame(width: size, height: size)
        .background(pick.round == 1 ? Theme.active : Theme.warm, in: RoundedRectangle(cornerRadius: 8))
    }

    private func playerAssetNotes(_ player: Player) -> [String] {
        let prefix = "\(player.name)："
        return evaluation?.assetNotes
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) } ?? []
    }

    private func pickAssetNote(_ pick: TradePick) -> String? {
        let prefix = "\(pick.draftYear) 年第 \(pick.round) 轮："
        return evaluation?.assetNotes.first { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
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

    private func snapshotColumn(title: String, assets: [TradeAssetSnapshot], holderID: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            ForEach(assets.indices, id: \.self) { index in
                switch assets[index] {
                case .player(let snapshot):
                    HStack(spacing: 7) {
                        PlayerThumb(playerID: snapshot.id, name: snapshot.name, width: 32, height: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(snapshot.name)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                            Text("\(snapshot.position.code) · 综评 \(snapshot.rating)")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                    .onLongPressGesture(minimumDuration: 0.4) {
                        openPlayerDetail(snapshot.id)
                    }
                case .pick(let pick):
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tradePickTitle(pick, season: season))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        Text(tradePickHolder(pick, season: season, holderID: holderID))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func explanationCard(title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.mint)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(3)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .deskCard()
    }

    private func emptyState(icon: String, title: String, detail: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(Theme.muted)
            Text(title)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text(detail)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
        .padding(20)
        .deskCard()
    }

    private func actionButton(
        _ title: String,
        icon: String,
        primary: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(primary ? Theme.onAccent : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 48)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 8)
                .background(primary ? Theme.mint : Theme.panel, in: RoundedRectangle(cornerRadius: 13))
                .overlay {
                    if !primary {
                        RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.line)
                    }
                }
                .opacity(season.tradeWindowOpen || !primary ? 1 : 0.55)
        }
        .buttonStyle(.plain)
        .disabled(game.busy)
    }

    private func partnerPreference(for partnerID: Int) -> String {
        switch season.tradeStrategy(for: partnerID) {
        case "争冠": return "更看重 28 岁以上、80 分以上的即战力"
        case "重建": return "更看重选秀权和 23 岁以下球员，30 岁以上球员价值较低"
        default: return "按球员本身的价值估价"
        }
    }

    private func verdictText(_ evaluation: TradeEvaluation) -> String {
        switch evaluation.verdict {
        case .accept: return "对方会接受"
        case .counter: return "差一点，对方可能还价"
        case .reject: return "差距较大，对方会拒绝"
        case .invalid: return evaluation.problem ?? "未通过交易规则"
        }
    }

    private var hasOutgoingAssets: Bool {
        !outgoingIDs.isEmpty || !outgoingPicks.isEmpty
    }

    private var hasIncomingAssets: Bool {
        !incomingIDs.isEmpty || !incomingPicks.isEmpty
    }

    private func offerStillValid(_ offer: IncomingTradeOffer) -> Bool {
        guard offer.expiresDay >= season.day else { return false }
        let partnerIDs = Set(season.roster(offer.teamID).map(\.id))
        let userIDs = Set(season.roster(team.id).map(\.id))
        let playerAssetsRemain = offer.userIncomingIDs.isSubset(of: partnerIDs)
            && offer.userOutgoingIDs.isSubset(of: userIDs)
        return playerAssetsRemain
            && offer.userIncomingPicks.allSatisfy { season.isTradable($0, from: offer.teamID) }
            && offer.userOutgoingPicks.allSatisfy { season.isTradable($0, from: team.id) }
    }

    private func tradeDate(_ day: Int) -> String {
        fixtureDate(season.leagueCalendar.date(of: day))
    }

    private func signedTradeSalary(_ amount: Int) -> String {
        let salary = tradeSalaryMoney(abs(amount))
        return amount >= 0 ? "+\(salary)" : "−\(salary)"
    }

    private func formatValue(_ value: Double) -> String {
        String(format: "%.1f", value)
    }

    private func loadProposal(_ proposal: TradeProposal) {
        partnerID = proposal.partnerID
        outgoingIDs = proposal.outgoingIDs
        outgoingPicks = proposal.outgoingPicks
        incomingIDs = proposal.incomingIDs
        incomingPicks = proposal.incomingPicks
        tab = .desk
        activeSheet = nil
    }

    private func requestLeagueOffers() {
        let summary = assetSummary(playerIDs: outgoingIDs, picks: outgoingPicks)
        Task {
            let proposals = await game.seekTradeOffers(outgoingIDs: outgoingIDs, outgoingPicks: outgoingPicks)
            if !proposals.isEmpty {
                activeSheet = .proposals(proposals, .seek, summary)
            }
        }
    }

    private func requestPartnerOffers() {
        guard let partnerID else { return }
        let summary = assetSummary(playerIDs: incomingIDs, picks: incomingPicks)
        Task {
            let proposals = await game.askPartnerForTrade(
                partnerID: partnerID,
                outgoingIDs: outgoingIDs,
                outgoingPicks: outgoingPicks,
                incomingIDs: incomingIDs,
                incomingPicks: incomingPicks
            )
            if !proposals.isEmpty {
                activeSheet = .proposals(proposals, .ask, summary)
            }
        }
    }

    private func submit(_ proposed: TradeOffer, force: Bool = false) {
        Task {
            guard let evaluation = await game.submit(proposed, force: force) else { return }
            if !force, evaluation.verdict == .counter, let counter = evaluation.counterProposal {
                activeSheet = .proposals([counter], .counter, "")
            } else if evaluation.verdict == .accept || force {
                clearPackage()
            }
        }
    }

    private func assetSummary(playerIDs: Set<Int>, picks: Set<TradePick>, limit: Int = 3) -> String {
        let playerNames = playerIDs.sorted().compactMap { id in season.players.first { $0.id == id }?.name }
        let pickNames = picks.sorted(by: tradePickSort).map { tradePickTitle($0, season: season) }
        let assets = (playerNames + pickNames).prefix(limit)
        guard !assets.isEmpty else { return "待选资产" }
        return assets.joined(separator: "、") + (playerNames.count + pickNames.count > limit ? "等" : "")
    }

    private func choosePartner() {
        activeSheet = .partners
    }

    private func clearPackage() {
        outgoingIDs.removeAll()
        outgoingPicks.removeAll()
        incomingIDs.removeAll()
        incomingPicks.removeAll()
    }

    private func openPlayerDetail(_ playerID: Int) {
        playerDetailRequest = PlayerDetailRequest(playerID: playerID)
    }

    private func historyKind(_ kind: TradeRecord.Kind) -> String {
        switch kind {
        case .user: return "我的交易"
        case .aiOffer: return "AI 报价"
        case .ai: return "联盟交易"
        }
    }

    private func detailTeam(for playerID: Int) -> Team {
        guard let player = season.players.first(where: { $0.id == playerID }) else { return team }
        return season.team(player.teamID) ?? team
    }
}

private struct TradeAssetPicker: View {
    let season: Season
    let teamID: Int
    let title: String
    let onSave: (Set<Int>, Set<TradePick>) -> Void
    let onPlayerDetail: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var players: Set<Int>
    @State private var picks: Set<TradePick>
    private let roster: [Player]
    private let tradablePicks: [TradePick]
    private let pickRangeLabels: [String: String]

    init(
        season: Season,
        teamID: Int,
        selectedPlayerIDs: Set<Int>,
        selectedPicks: Set<TradePick>,
        title: String,
        onSave: @escaping (Set<Int>, Set<TradePick>) -> Void,
        onPlayerDetail: @escaping (Int) -> Void
    ) {
        self.season = season
        self.teamID = teamID
        self.title = title
        self.onSave = onSave
        self.onPlayerDetail = onPlayerDetail
        _players = State(initialValue: selectedPlayerIDs)
        _picks = State(initialValue: selectedPicks)
        self.roster = season.roster(teamID).filter { player in
            guard season.day > season.leagueCalendar.tradeDeadlineDay else { return true }
            let salary = player.pendingContract?.salary ?? (player.contractYears >= 2 ? player.salary : 0)
            let negotiating = season.renewalNegotiations.contains {
                $0.asset == RenewalAsset(kind: .player, assetID: player.id)
                    && $0.status == .negotiating
            }
            return salary > 0 && !negotiating
        }.sorted {
            if $0.rating != $1.rating { return $0.rating > $1.rating }
            return $0.id < $1.id
        }
        let picksList = season.tradablePicks(of: teamID)
        self.tradablePicks = picksList
        let ranges = season.tradeValueRanges(for: picksList)
        var labels: [String: String] = [:]
        labels.reserveCapacity(picksList.count)
        for pick in picksList {
            if let r = ranges[pick.key] {
                labels[pick.key] = tradePositionLabel(r)
            }
        }
        self.pickRangeLabels = labels
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("每方最多 5 名球员、4 个选秀权；只交换选秀权也可以。")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .listRowBackground(Theme.panel)
                }
                Section("球员  \(players.count)/5") {
                    ForEach(roster) { player in
                        Button {
                            toggle(player.id)
                        } label: {
                            HStack(spacing: 12) {
                                PlayerThumb(playerID: player.id, name: player.name, width: 40, height: 48)
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(player.name)
                                            .font(.system(size: 15, weight: .bold))
                                            .foregroundStyle(Theme.ink)
                                        Text("\(player.rating)")
                                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                                            .foregroundStyle(Theme.mint)
                                    }
                                    Text("\(player.position.code) · \(player.age) 岁 · \(season.tradeContractText(player))")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                Image(systemName: players.contains(player.id) ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 20))
                                    .foregroundStyle(players.contains(player.id) ? Theme.mint : Theme.muted)
                            }
                            .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Theme.panel)
                        .onLongPressGesture(minimumDuration: 0.4) {
                            onPlayerDetail(player.id)
                        }
                    }
                }
                Section("选秀权  \(picks.count)/4") {
                    ForEach(tradablePicks, id: \.key) { pick in
                        Button {
                            toggle(pick)
                        } label: {
                            HStack(spacing: 12) {
                                VStack(spacing: 1) {
                                    Text(String(pick.draftYear))
                                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                                        .foregroundStyle(pick.round == 1 ? Theme.mint : Theme.gold)
                                    Text(pick.round == 1 ? "首轮" : "次轮")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(pick.round == 1 ? Theme.mint : Theme.gold)
                                }
                                .frame(width: 38, height: 38)
                                .background(pick.round == 1 ? Theme.active : Theme.warm, in: RoundedRectangle(cornerRadius: 9))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(tradePickTitle(pick, season: season))
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(Theme.ink)
                                    Text("\(tradePickHolder(pick, season: season, holderID: teamID)) · \(pickRangeLabels[pick.key] ?? "")")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                Image(systemName: picks.contains(pick) ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 20))
                                    .foregroundStyle(picks.contains(pick) ? Theme.mint : Theme.muted)
                            }
                            .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Theme.panel)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { onSave(players, picks) }
                        .fontWeight(.bold)
                }
            }
        }
    }

    private func toggle(_ playerID: Int) {
        if players.contains(playerID) {
            players.remove(playerID)
        } else if players.count < 5 {
            players.insert(playerID)
        }
    }

    private func toggle(_ pick: TradePick) {
        if picks.contains(pick) {
            picks.remove(pick)
        } else if picks.count < 4 {
            picks.insert(pick)
        }
    }
}

private struct TradePartnerPicker: View {
    let summaries: [TradePartnerSummary]
    let onSelect: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var assets: AssetLibrary

    init(season: Season, userTeamID: Int, onSelect: @escaping (Int) -> Void) {
        self.summaries = season.tradePartnerSummaries(excluding: userTeamID)
        self.onSelect = onSelect
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(summaries) { summary in
                    let team = summary.team
                    Button {
                        onSelect(team.id)
                    } label: {
                        HStack(spacing: 12) {
                            TeamMark(team: team, warm: true, size: 38)
                                .environmentObject(assets)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(team.city) \(team.name)")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(Theme.ink)
                                Text("\(team.conference == .east ? "东部" : "西部")第 \(summary.conferenceRank) · \(summary.rosterCount) 人 · \(summary.strategyTitle)")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            if summary.patience == 0 {
                                Text("暂停")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Theme.gold)
                            }
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Theme.muted)
                        }
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.panel)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("选择交易对象")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}

private struct TradeHistoryGroup: Identifiable {
    let key: String
    let title: String
    let records: [TradeRecord]

    var id: String { key }
}

private func tradePickSort(_ lhs: TradePick, _ rhs: TradePick) -> Bool {
    if lhs.draftYear != rhs.draftYear { return lhs.draftYear < rhs.draftYear }
    if lhs.round != rhs.round { return lhs.round < rhs.round }
    return lhs.originalTeamID < rhs.originalTeamID
}

func tradePickTitle(_ pick: TradePick, season: Season) -> String {
    let round = pick.round == 1 ? "首轮" : "次轮"
    let original = season.team(pick.originalTeamID)?.name ?? "球队"
    return "\(String(pick.draftYear)) \(round)（\(original)）"
}

func tradePickHolder(_ pick: TradePick, season: Season, holderID: Int) -> String {
    guard let holder = season.team(holderID) else { return "持有者未知" }
    return holderID == pick.originalTeamID ? "\(holder.name)自有" : "\(holder.name)持有"
}

func tradePositionLabel(_ range: ClosedRange<Int>) -> String {
    range.lowerBound == range.upperBound ? "已定 #\(range.lowerBound)" : "预计 #\(range.lowerBound)–#\(range.upperBound)"
}

private func tradePickRange(_ pick: TradePick, season: Season) -> String {
    let range = season.tradeValueRange(for: pick)
    return tradePositionLabel(range)
}

func rosterLimitPasses(before: Int, after: Int) -> Bool {
    !(after > SalaryRules.rosterMax && after > before)
        && !(after < SalaryRules.rosterMin && after < before)
}

extension Season {
    func tradeSalary(_ player: Player) -> Int {
        guard day > leagueCalendar.tradeDeadlineDay else { return player.salary }
        return player.pendingContract?.salary ?? (player.contractYears >= 2 ? player.salary : 0)
    }

    func tradeYears(_ player: Player) -> Int {
        guard day > leagueCalendar.tradeDeadlineDay else { return player.contractYears }
        return player.pendingContract?.years ?? (player.contractYears - 1)
    }

    func tradeContractText(_ player: Player) -> String {
        "\(tradeSalaryMoney(tradeSalary(player)))×\(max(1, tradeYears(player)))"
    }
}
