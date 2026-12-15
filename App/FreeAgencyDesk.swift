import BMCore
import SwiftUI
import UIKit

@MainActor
struct FreeAgencyDesk: View {
    let initialSeason: Season
    let team: Team
    private let startsWithReport: Bool
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var assets: AssetLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var section: Section = .players
    @State private var position: Position?
    @State private var sort: Sort = .overall
    @State private var onlySignable = false
    @State private var selectedAsset: RenewalAsset?
    @State private var playerDetailRequest: PlayerDetailRequest?
    @State private var longPressedPlayerID: Int?
    @State private var pendingCoachAsset: RenewalAsset?
    @State private var showingCoachConfirmation = false
    @State private var showingReport: Bool

    init(initialSeason: Season, team: Team, showsReport: Bool = false) {
        self.initialSeason = initialSeason
        self.team = team
        startsWithReport = showsReport
        _showingReport = State(initialValue: showsReport)
    }

    private var season: Season { game.season ?? initialSeason }
    private var isBidDay: Bool { season.day == season.leagueCalendar.freeAgencyDay && !season.freeAgencyResolved }
    private var signingOpen: Bool { season.isFreeAgencySigningWindow }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if showingReport {
                reportPage
            } else {
                marketPage
            }
        }
        .onAppear {
            if !startsWithReport {
                Task { await game.prepareFreeAgency() }
            }
        }
        .sheet(item: $selectedAsset) { asset in
            if isBidDay {
                FreeAgencyBidSheet(asset: asset, team: team, initialSeason: season)
                    .environmentObject(game)
            } else if let negotiation = season.freeAgencyNegotiation(for: asset) {
                FreeAgencyNegotiationSheet(
                    asset: asset,
                    team: team,
                    season: season,
                    initialNegotiation: negotiation
                )
                .environmentObject(game)
            }
        }
        .fullScreenCover(item: $playerDetailRequest, onDismiss: {
            longPressedPlayerID = nil
        }) { request in
            PlayerDetailSheet(
                playerID: request.playerID,
                season: season,
                team: detailTeam(for: request.playerID)
            )
            .environmentObject(themeStore)
            .environmentObject(assets)
        }
        .confirmationDialog(
            "替换主教练",
            isPresented: $showingCoachConfirmation,
            titleVisibility: .visible
        ) {
            Button("继续", role: .destructive) {
                guard let asset = pendingCoachAsset else { return }
                pendingCoachAsset = nil
                open(asset)
            }
            Button("取消", role: .cancel) { pendingCoachAsset = nil }
        } message: {
            Text("如果签下新教练，现任教练将进入自由市场，并产生 \(salaryMoney(coachReplacementPenalty)) 的一次性工资罚款。")
        }
    }

    private var marketPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                header(title: "自由市场", subtitle: marketSubtitle)
                capCard
                sectionPicker
                if section == .players {
                    positionPicker
                }
                marketToolbar
                if section == .players {
                    playerList
                } else {
                    coachList
                }
                if season.freeAgencyReport != nil {
                    Button {
                        showingReport = true
                    } label: {
                        HStack {
                            Image(systemName: "chart.bar.fill")
                                .foregroundStyle(Theme.gold)
                            Text("查看竞价日结果")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Theme.muted)
                        }
                        .padding(12)
                        .deskCard()
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 15)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }

    private var marketSubtitle: String {
        if season.phase == .freeAgency,
           season.day >= season.leagueCalendar.freeAgencyDay,
           season.day <= season.leagueCalendar.freeAgencyLastDay {
            let marketDay = season.day - season.leagueCalendar.freeAgencyDay + 1
            return "第 \(marketDay)/7 天 · 7 月 8 日进入新赛季"
        }
        if isBidDay { return "\(seasonYearLabel(season)) · 7 月 1 日竞价日 · 每名球员限报一次" }
        if signingOpen { return "\(seasonYearLabel(season)) · 直接谈判 · 最多 18 人" }
        return "\(seasonYearLabel(season)) · 自由球员名单"
    }

    private func header(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("OFFSEASON / FREE AGENCY")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(1.1)
                        .foregroundStyle(Theme.mint)
                    Text(title)
                        .font(.system(size: 31, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                }
                Spacer()
                Button(action: closeDesk) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 32, height: 32)
                        .background(Theme.panel, in: Circle())
                        .overlay { Circle().strokeBorder(Theme.line) }
                }
                .buttonStyle(.plain)
            }
            Text(subtitle)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
    }

    private var capCard: some View {
        let offseason = season.phase != .regularSeason
        let committed = offseason ? season.renewalCommittedPayroll(teamID: team.id) : season.payroll(team.id)
        let cap = offseason ? season.renewalCap : season.salaryCap
        let rosterCount = season.roster(team.id).count
        let exception = SalaryRules.scaled(SalaryRules.minContractExceptionLimit, index: season.salaryIndex)
        let midLevelUsed = season.midLevelExceptionUsedTeamIDs.contains(team.id)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(offseason ? "下赛季承诺工资" : "当前工资总额")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                    Text(salaryMoney(committed))
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("工资帽")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Theme.muted)
                    Text(salaryMoney(cap))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.mint)
                }
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.sub)
                    Capsule().fill(Theme.mint)
                        .frame(width: geometry.size.width * min(1, max(0, CGFloat(committed) / CGFloat(max(1, cap)))))
                }
            }
            .frame(height: 6)
            HStack(spacing: 0) {
                capMetric("阵容", "\(rosterCount)/\(SalaryRules.rosterMax)")
                Spacer()
                capMetric("帽下空间", salaryMoney(cap - committed), accent: committed <= cap)
                Spacer()
                capMetric("底薪特例", "≤ \(salaryMoney(exception))")
            }
            HStack(spacing: 0) {
                capMetric("硬工资帽", salaryMoney(season.hardCap))
                Spacer()
                capMetric("中产例外", midLevelUsed ? "已用" : "本休赛期 1 次")
                Spacer()
                capMetric("中产金额", salaryMoney(season.midLevelExceptionAmount))
            }
        }
        .padding(12)
        .deskCard()
    }

    private func capMetric(_ title: String, _ value: String, accent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
            Text(value)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(accent ? Theme.mint : Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private var sectionPicker: some View {
        HStack(spacing: 4) {
            ForEach(Section.allCases, id: \.self) { value in
                Button { section = value } label: {
                    Text(value.title)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(section == value ? Theme.onAccent : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 35)
                        .background(section == value ? Theme.mint : Theme.sub, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Theme.panel, in: Capsule())
    }

    private var positionPicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                positionChip("全部", value: nil)
                ForEach(Position.allCases, id: \.self) { item in
                    positionChip(item.code, value: item)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func positionChip(_ title: String, value: Position?) -> some View {
        Button { position = value } label: {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(position == value ? Theme.onAccent : Theme.muted)
                .padding(.horizontal, 12)
                .frame(height: 29)
                .background(position == value ? Theme.mint : Theme.panel, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var marketToolbar: some View {
        HStack {
            Text(isBidDay ? "竞价市场" : "可签约自由球员")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.ink)
            Spacer()
            if section == .players && (isBidDay || signingOpen) {
                Button { onlySignable.toggle() } label: {
                    Label("只看可签", systemImage: onlySignable ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(onlySignable ? Theme.onAccent : Theme.ink)
                        .padding(.horizontal, 9)
                        .frame(height: 30)
                        .background(onlySignable ? Theme.mint : Theme.panel, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("fa-only-signable")
            }
            if isBidDay {
                Text("我的报价 \(season.freeAgencyBids.count)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.gold)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Theme.warm, in: Capsule())
            }
            Menu {
                ForEach(Sort.allCases, id: \.self) { value in
                    Button {
                        sort = value
                    } label: {
                        if sort == value {
                            Label(value.title, systemImage: "checkmark")
                        } else {
                            Text(value.title)
                        }
                    }
                }
            } label: {
                Label(sort.title, systemImage: "arrow.up.arrow.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 9)
                    .frame(height: 30)
                    .background(Theme.panel, in: Capsule())
            }
        }
    }

    private var playerList: some View {
        let freePlayers = season.freeAgents.filter { player in
            (position == nil || player.position == position || player.secondaryPosition == position)
                && (!onlySignable || season.freeAgencyEligibility(for: RenewalAsset(kind: .player, assetID: player.id)).canSign)
        }.sorted(by: playerOrder)
        return VStack(spacing: 0) {
            if freePlayers.isEmpty {
                emptyState("目前没有符合条件的球员。")
            } else {
                ForEach(freePlayers, id: \.id) { player in
                    let asset = RenewalAsset(kind: .player, assetID: player.id)
                    Button {
                        if longPressedPlayerID == player.id {
                            longPressedPlayerID = nil
                            return
                        }
                        guard isBidDay || signingOpen else { return }
                        select(asset)
                    } label: {
                        playerRow(player, asset: asset)
                            .contentShape(Rectangle())
                            .onLongPressGesture(minimumDuration: 0.4) {
                                longPressedPlayerID = player.id
                                playerDetailRequest = makePlayerDetailRequest(for: player)
                            }
                    }
                    .buttonStyle(.plain)
                    if player.id != freePlayers.last?.id {
                        Divider().overlay(Theme.line).padding(.leading, 58)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .deskCard()
    }

    private func playerRow(_ player: Player, asset: RenewalAsset) -> some View {
        let asking = FreeAgencyRules.salary(for: asset, step: 0, in: season) ?? 0
        let count = offerCount(asset)
        let bid = season.freeAgencyBid(for: asset)
        let used = season.freeAgencyBidAssetIDs.contains(asset)
        let discount = Int(((1 - FreeAgencyRules.askingMultiplier(in: season)) * 100).rounded())
        return HStack(spacing: 9) {
            PlayerThumb(playerID: player.id, name: player.name, width: 40, height: 46)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(player.name)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text("\(player.rating)")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.mint)
                }
                Text("\(player.position.code) · \(player.age) 岁 · 潜力 \(PotentialGrade.label(for: player.potential))")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("要价 \(salaryMoney(asking))")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                        if discount > 0 {
                            Text("已降 \(discount)%")
                                .font(.system(size: 8, weight: .medium))
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 2)
                    if bid != nil {
                        Text("已报价 · \(count) 家竞价")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.mint)
                    } else if used {
                        Text("已撤回")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.muted)
                    } else if count > 0 {
                        Text("\(count) 家竞价")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.gold)
                    }
                    if bid == nil && !used {
                        eligibilityBadge(season.freeAgencyEligibility(for: asset))
                    }
                }
            }
        }
        .padding(.vertical, 7)
    }

    @ViewBuilder
    private func eligibilityBadge(_ eligibility: FreeAgencyEligibility) -> some View {
        let style: (String, Color)? = {
            switch eligibility {
            case .signable(.capSpace): return ("可签 · 帽下空间", Theme.mint)
            case .signable(.minimumException): return ("可签 · 底薪特例", Theme.mint)
            case .signable(.midLevelException): return ("可签 · 中产特例", Theme.mint)
            case .signable: return ("可签", Theme.mint)
            case .needsDiscount: return ("压价才能签", Theme.gold)
            case .capBlocked: return ("工资空间不足", Theme.loss)
            case .rosterFull: return ("阵容已满", Theme.loss)
            case .closed: return nil
            }
        }()
        if let style {
            Text(style.0)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(style.1)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(style.1.opacity(0.12), in: Capsule())
                .lineLimit(1)
                .fixedSize()
        }
    }

    private var coachList: some View {
        let freeCoaches = season.coaches.filter { $0.teamID == 0 && !$0.retired }.sorted(by: coachOrder)
        return VStack(spacing: 0) {
            if freeCoaches.isEmpty {
                emptyState("目前没有可签约的教练。")
            } else {
                ForEach(freeCoaches, id: \.id) { coach in
                    let asset = RenewalAsset(kind: .coach, assetID: coach.id)
                    Button { select(asset) } label: {
                        coachRow(coach, asset: asset)
                    }
                    .buttonStyle(.plain)
                    .disabled(!isBidDay && !signingOpen)
                    if coach.id != freeCoaches.last?.id {
                        Divider().overlay(Theme.line).padding(.leading, 58)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .deskCard()
    }

    private func coachRow(_ coach: Coach, asset: RenewalAsset) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "person.crop.rectangle.fill")
                .font(.system(size: 23))
                .foregroundStyle(Theme.mint)
                .frame(width: 40, height: 46)
                .background(Theme.active, in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(coach.name)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer(minLength: 2)
                    Text("教练")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Theme.gold)
                }
                Text("主教练 · \(coach.age) 岁 · 执教 \(CoachSkillGrade.label(for: coach.techLevel)) · 培养 \(CoachSkillGrade.label(for: coach.techDev)) · 忠诚 \(LoyaltyGrade.label(for: coach.loyalty))")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                HStack {
                    Text("要价 \(salaryMoney(FreeAgencyRules.salary(for: asset, step: 0, in: season) ?? 0))")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    if isBidDay, season.freeAgencyBid(for: asset) != nil {
                        Text("已报价 · \(offerCount(asset)) 家竞价")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.mint)
                    } else if isBidDay && offerCount(asset) > 0 {
                        Text("\(offerCount(asset)) 家竞价")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.gold)
                    }
                }
            }
        }
        .padding(.vertical, 7)
    }

    private var reportPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                header(title: "竞价结果", subtitle: "\(seasonYearLabel(season)) · 7 月 1 日自由市场")
                if let report = season.freeAgencyReport {
                    reportSummary(report)
                    if !report.userBidResults.isEmpty {
                        reportBids(report.userBidResults)
                    }
                    reportSignings(report.signings)
                    if !report.coachChanges.isEmpty {
                        reportNames(title: "教练更替", ids: report.coachChanges, coach: true)
                    }
                    if !report.releasedPlayers.isEmpty {
                        reportNames(title: "球队裁员", ids: report.releasedPlayers, coach: false)
                    }
                } else {
                    emptyState("竞价日尚未结算。")
                }
                Button {
                    if startsWithReport {
                        closeDesk()
                    } else {
                        showingReport = false
                    }
                } label: {
                    Text(startsWithReport ? "关闭结果" : "查看自由球员")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 15)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func reportSummary(_ report: FreeAgencyReport) -> some View {
        let top = report.signings.sorted { $0.salary > $1.salary }.first
        if let top, let player = season.players.first(where: { $0.id == top.asset.assetID }) {
            HStack(spacing: 10) {
                PlayerThumb(playerID: player.id, name: player.name, width: 46, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text("最大合同")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.gold)
                    Text(player.name)
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                    Text("\(season.team(top.teamID)?.name ?? "球队") · \(salaryMoney(top.salary)) × \(top.years) 年")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .deskCard()
        }
    }

    private func reportBids(_ results: [FreeAgencyBidResult]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("你的报价")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.ink)
            ForEach(results) { result in
                let player = result.bid.asset.kind == .player
                    ? season.players.first(where: { $0.id == result.bid.asset.assetID })
                    : nil
                let coach = result.bid.asset.kind == .coach
                    ? season.coaches.first(where: { $0.id == result.bid.asset.assetID })
                    : nil
                let resultTeam = result.won ? team : result.signedTeamID.flatMap(season.team)
                let salary = result.signedSalary ?? result.bid.salary
                let years = result.signedYears ?? result.bid.years
                playerDetailRow(player) {
                    HStack(spacing: 8) {
                        if let resultTeam {
                            TeamMark(team: resultTeam, size: 28, bare: true)
                        } else {
                            Image(systemName: "person.crop.circle")
                                .font(.system(size: 21))
                                .foregroundStyle(Theme.muted)
                                .frame(width: 28, height: 28)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(player?.name ?? coach?.name ?? "自由球员")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Theme.ink)
                            Text(player.map { "\($0.position.code) · \($0.rating)" }
                                 ?? coach.map { "主教练 · \(loyaltyLabel($0.loyalty))" }
                                 ?? "自由球员")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 5)
                        Text(result.won
                             ? "签下 \(salaryMoney(salary)) × \(years)"
                             : resultTeam.map { "去了\($0.name) \(salaryMoney(salary)) × \(years)" } ?? "暂未签约")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(result.won ? Theme.win : Theme.muted)
                            .multilineTextAlignment(.trailing)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .padding(12)
        .deskCard()
    }

    private func reportSignings(_ signings: [FreeAgencySigning]) -> some View {
        let sorted = signings.sorted {
            if $0.salary != $1.salary { return $0.salary > $1.salary }
            return $0.asset.key < $1.asset.key
        }.prefix(18)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("联盟签约")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(signings.count) 人")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.bottom, 6)
            if sorted.isEmpty {
                emptyState("暂无签约结果。")
            } else {
                ForEach(Array(sorted)) { signing in
                    let player = signing.asset.kind == .player
                        ? season.players.first(where: { $0.id == signing.asset.assetID })
                        : nil
                    let coach = signing.asset.kind == .coach
                        ? season.coaches.first(where: { $0.id == signing.asset.assetID })
                        : nil
                    playerDetailRow(player) {
                        HStack(spacing: 8) {
                            if let signingTeam = season.team(signing.teamID) {
                                TeamMark(team: signingTeam, size: 28, bare: true)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(player?.name ?? coach?.name ?? "自由球员")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(1)
                                Text(player.map { "\($0.position.code) · \($0.rating)" }
                                     ?? coach.map { "主教练 · \(loyaltyLabel($0.loyalty))" }
                                     ?? "自由球员")
                                    .font(.system(size: 8, weight: .medium))
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer(minLength: 4)
                            Text("\(salaryMoney(signing.salary)) × \(signing.years)")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.muted)
                                .multilineTextAlignment(.trailing)
                        }
                        .padding(.vertical, 6)
                    }
                    if signing.id != sorted.last?.id {
                        Divider().overlay(Theme.line)
                    }
                }
            }
        }
        .padding(12)
        .deskCard()
    }

    private func reportNames(title: String, ids: [Int], coach: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text(ids.map { id in
                coach
                    ? season.coaches.first(where: { $0.id == id })?.name ?? "教练"
                    : season.players.first(where: { $0.id == id })?.name ?? "球员"
            }.joined(separator: "、"))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .padding(12)
        .deskCard()
    }

    private func emptyState(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .padding(.horizontal, 4)
    }

    private func select(_ asset: RenewalAsset) {
        if asset.kind == .coach, season.coaches.contains(where: { $0.teamID == team.id }) {
            pendingCoachAsset = asset
            showingCoachConfirmation = true
        } else {
            open(asset)
        }
    }

    private func open(_ asset: RenewalAsset) {
        if isBidDay {
            selectedAsset = asset
        } else {
            Task {
                guard await game.prepareFreeAgencyNegotiation(for: asset) != nil else { return }
                selectedAsset = asset
            }
        }
    }

    private func detailTeam(for playerID: Int) -> Team {
        guard let player = season.players.first(where: { $0.id == playerID }),
              let playerTeam = season.team(player.teamID) else {
            return team
        }
        return playerTeam
    }

    @ViewBuilder
    private func playerDetailRow<Content: View>(
        _ player: Player?,
        @ViewBuilder content: () -> Content
    ) -> some View {
        if let player {
            content()
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: 0.4) {
                    playerDetailRequest = makePlayerDetailRequest(for: player)
                }
        } else {
            content()
        }
    }

    private func closeDesk() {
        if startsWithReport {
            Task { await game.dismissFreeAgencyReport() }
            dismiss()
        } else {
            game.showFreeAgency = false
            dismiss()
        }
    }

    private func playerOrder(_ lhs: Player, _ rhs: Player) -> Bool {
        switch sort {
        case .overall:
            if lhs.rating != rhs.rating { return lhs.rating > rhs.rating }
        case .potential:
            if lhs.potential != rhs.potential { return lhs.potential > rhs.potential }
        case .age:
            if lhs.age != rhs.age { return lhs.age < rhs.age }
        case .salary:
            let left = FreeAgencyRules.salary(for: RenewalAsset(kind: .player, assetID: lhs.id), step: 0, in: season) ?? 0
            let right = FreeAgencyRules.salary(for: RenewalAsset(kind: .player, assetID: rhs.id), step: 0, in: season) ?? 0
            if left != right { return left < right }
        }
        return lhs.id < rhs.id
    }

    private func coachOrder(_ lhs: Coach, _ rhs: Coach) -> Bool {
        switch sort {
        case .overall, .potential:
            let left = lhs.techDev * 2 + lhs.techLevel
            let right = rhs.techDev * 2 + rhs.techLevel
            if left != right { return left > right }
        case .age:
            if lhs.age != rhs.age { return lhs.age < rhs.age }
        case .salary:
            let left = FreeAgencyRules.salary(for: RenewalAsset(kind: .coach, assetID: lhs.id), step: 0, in: season) ?? 0
            let right = FreeAgencyRules.salary(for: RenewalAsset(kind: .coach, assetID: rhs.id), step: 0, in: season) ?? 0
            if left != right { return left < right }
        }
        return lhs.id < rhs.id
    }

    private func offerCount(_ asset: RenewalAsset) -> Int {
        season.freeAgencyOfferCount(for: asset) + (season.freeAgencyBid(for: asset) == nil ? 0 : 1)
    }

    private var coachReplacementPenalty: Int {
        guard let coach = season.coaches.first(where: { $0.teamID == team.id }) else { return 0 }
        if season.phase == .freeAgency {
            if let pending = coach.pendingContract { return pending.salary * pending.years }
            return coach.salary * max(0, coach.contractYears - 1)
        }
        return coach.salary * coach.contractYears
    }

    private func loyaltyLabel(_ value: Int) -> String {
        LoyaltyGrade.label(for: value)
    }

    private enum Section: String, CaseIterable, Hashable {
        case players, coaches
        var title: String { self == .players ? "球员" : "教练" }
    }

    private enum Sort: String, CaseIterable, Hashable {
        case overall, potential, age, salary
        var title: String {
            switch self {
            case .overall: return "综评"
            case .potential: return "潜力"
            case .age: return "年龄"
            case .salary: return "要价"
            }
        }
    }
}

private struct FreeAgencyBidSheet: View {
    let asset: RenewalAsset
    let team: Team
    let initialSeason: Season
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var assets: AssetLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var years = 1
    @State private var step = 0.0
    @State private var contentHeight: CGFloat = 0
    @State private var playerDetailRequest: PlayerDetailRequest?

    private var season: Season { game.season ?? initialSeason }
    private var player: Player? { asset.kind == .player ? season.players.first(where: { $0.id == asset.assetID }) : nil }
    private var coach: Coach? { asset.kind == .coach ? season.coaches.first(where: { $0.id == asset.assetID }) : nil }
    private var name: String { player?.name ?? coach?.name ?? "自由球员" }
    private var loyalty: Int? { player?.loyalty ?? coach?.loyalty }
    private var bidStep: Int { min(20, max(-20, Int(step.rounded() / 5) * 5)) }
    private var salary: Int { FreeAgencyRules.salary(for: asset, step: bidStep, in: season) ?? 0 }
    private var offer: FreeAgencyOffer {
        FreeAgencyOffer(asset: asset, teamID: team.id, years: years, step: bidStep, salary: salary, probability: 0)
    }
    private var probability: Int { FreeAgencyRules.probability(for: offer, in: season) }
    private var bid: FreeAgencyBid? { season.freeAgencyBid(for: asset) }
    private var used: Bool { season.freeAgencyBidAssetIDs.contains(asset) }
    private var signingDecision: FreeAgencySigningDecision {
        season.freeAgencySigningDecision(
            for: asset,
            salary: salary,
            years: years,
            teamID: team.id
        )
    }
    private var midLevelNeeded: Bool {
        season.freeAgencySigningDecision(
            for: asset,
            salary: salary,
            years: 1,
            teamID: team.id
        ) == .midLevelException
    }
    private var maximumOfferYears: Int {
        let playerMaximum = player.map {
            FreeAgencyRules.maximumYears(for: $0, salary: salary, in: season)
        } ?? 5
        return midLevelNeeded ? min(3, playerMaximum) : playerMaximum
    }
    private var midLevelCaption: String? {
        if season.midLevelExceptionUsedTeamIDs.contains(team.id) { return "中产例外已用" }
        return midLevelNeeded ? "中产例外（本休赛期 1 次）" : nil
    }
    private var canSubmit: Bool {
        signingDecision != .rejected
            && years <= maximumOfferYears
            && bid == nil
            && !used
    }

    private var detents: Set<PresentationDetent> {
        contentHeight > 0 && contentHeight < 720 ? [.height(contentHeight + 20), .large] : [.large]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                sheetHeader
                contractControls
                probabilityCard
                if let bid {
                    Text("当前报价：\(salaryMoney(bid.salary)) × \(bid.years) 年 · \(bid.probability)%")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.active, in: RoundedRectangle(cornerRadius: 10))
                } else if used {
                    Text("你已撤回这名球员的报价，本竞价日不可再次报价。")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(.horizontal, 15)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: FreeAgencySheetHeightKey.self, value: proxy.size.height)
                }
            }
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
        .safeAreaInset(edge: .bottom, spacing: 0) { actionBar }
        .onPreferenceChange(FreeAgencySheetHeightKey.self) { contentHeight = $0 }
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
        .onAppear {
            if let bid {
                years = bid.years
                step = Double(bid.step)
            }
        }
        .onChange(of: maximumOfferYears) { value in
            years = min(years, value)
        }
        .fullScreenCover(item: $playerDetailRequest) { request in
            PlayerDetailSheet(
                playerID: request.playerID,
                season: season,
                team: detailTeam
            )
            .environmentObject(themeStore)
            .environmentObject(assets)
        }
    }

    private var sheetHeader: some View {
        HStack(spacing: 10) {
            if let player {
                PlayerThumb(playerID: player.id, name: player.name, width: 42, height: 48)
                    .contentShape(Rectangle())
                    .onLongPressGesture(minimumDuration: 0.4) {
                        playerDetailRequest = makePlayerDetailRequest(for: player)
                    }
            } else {
                Image(systemName: "person.crop.rectangle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.mint)
                    .frame(width: 42, height: 48)
                    .background(Theme.active, in: RoundedRectangle(cornerRadius: 9))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("7 月 1 日 · 一次性报价")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.gold)
                Text(name)
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                Text(player.map { "\($0.position.code) · \($0.age) 岁 · 综评 \($0.rating)" }
                     ?? coach.map { "主教练 · \($0.age) 岁" } ?? "")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 2)
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 28, height: 28)
                    .background(Theme.panel, in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private var detailTeam: Team {
        guard let player, let playerTeam = season.team(player.teamID) else { return team }
        return playerTeam
    }

    private var contractControls: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("合同年限")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.ink)
            HStack(spacing: 5) {
                ForEach(1...5, id: \.self) { value in
                    Button { years = value } label: {
                        Text("\(value) 年")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(
                                value > maximumOfferYears
                                    ? Theme.muted
                                    : (years == value ? Theme.onAccent : Theme.ink)
                            )
                            .frame(maxWidth: .infinity, minHeight: 31)
                            .background(years == value ? Theme.mint : Theme.sub, in: RoundedRectangle(cornerRadius: 8))
                            .opacity(value > maximumOfferYears ? 0.45 : 1)
                    }
                    .buttonStyle(.plain)
                    .disabled(bid != nil || used || value > maximumOfferYears)
                }
            }
            if player != nil {
                Text("这个价格最多接受 \(maximumOfferYears) 年")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            if let midLevelCaption {
                Text(midLevelCaption)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.gold)
            }
            HStack {
                Text("年薪报价")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(salaryMoney(salary))
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.mint)
            }
            Slider(value: $step, in: -20...20, step: 5)
                .tint(Theme.mint)
                .disabled(bid != nil || used)
            HStack {
                Text("底价 \(salaryMoney(FreeAgencyRules.salary(for: asset, step: -20, in: season) ?? 0))")
                Spacer()
                Text("最高 \(salaryMoney(FreeAgencyRules.salary(for: asset, step: 20, in: season) ?? 0))")
            }
            .font(.system(size: 8, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.muted)
            HStack(spacing: 6) {
                Image(systemName: "info.circle.fill").foregroundStyle(Theme.gold)
                Text("今天是竞价日，只能提交一次报价；结算前可以撤回。")
                    .foregroundStyle(Theme.muted)
            }
            .font(.system(size: 9, weight: .medium))
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.warm, in: RoundedRectangle(cornerRadius: 9))
        }
        .padding(11)
        .deskCard()
    }

    private var probabilityCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("接受概率")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(probability)%")
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.mint)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.sub)
                    Capsule().fill(Theme.mint)
                        .frame(width: geometry.size.width * CGFloat(probability) / 100)
                }
            }
            .frame(height: 6)
            HStack {
                Text("硬工资帽 \(salaryMoney(season.hardCap))")
                Spacer()
                Text(midLevelCaption ?? "中产金额 \(salaryMoney(season.midLevelExceptionAmount))")
            }
            .font(.system(size: 8, weight: .medium))
            .foregroundStyle(midLevelCaption == nil ? Theme.muted : Theme.gold)
            Text("按球员兴趣、忠诚度、年限和同位置阵容匹配计算。")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .padding(11)
        .deskCard()
    }

    private var actionBar: some View {
        HStack(spacing: 8) {
            if bid != nil {
                Button("撤回报价") {
                    Task {
                        _ = await game.withdrawFreeAgencyBid(asset)
                        dismiss()
                    }
                }
                .buttonStyle(FreeAgencyActionStyle(primary: false))
                .disabled(game.busy)
            } else {
                Button("取消") { dismiss() }
                    .buttonStyle(FreeAgencyActionStyle(primary: false))
            }
            if bid == nil && !used {
                Button("提交报价") {
                    Task {
                        let result = await game.submitFreeAgencyBid(asset, years: years, step: bidStep)
                        switch result {
                        case .accepted?: dismiss()
                        case .capExceeded?: game.message = "报价不符合工资帽、硬帽或特例条件。"
                        case .rosterLimit?: game.message = "阵容已达 18 人上限。"
                        default: game.message = "当前无法提交这份报价。"
                        }
                    }
                }
                .buttonStyle(FreeAgencyActionStyle(primary: true))
                .disabled(game.busy || !canSubmit)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Theme.background)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }
}

private struct FreeAgencyNegotiationSheet: View {
    let asset: RenewalAsset
    let team: Team
    let initialSeason: Season
    let initialNegotiation: RenewalNegotiation
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var assets: AssetLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var years: Int
    @State private var step: Double
    @State private var contentHeight: CGFloat = 0
    @State private var playerDetailRequest: PlayerDetailRequest?
    @State private var offerError: String?

    init(asset: RenewalAsset, team: Team, season: Season, initialNegotiation: RenewalNegotiation) {
        self.asset = asset
        self.team = team
        initialSeason = season
        self.initialNegotiation = initialNegotiation
        _years = State(initialValue: initialNegotiation.askYears)
        _step = State(initialValue: Double(initialNegotiation.askStep))
    }

    private var season: Season { game.season ?? initialSeason }
    private var negotiation: RenewalNegotiation {
        season.freeAgencyNegotiation(for: asset) ?? initialNegotiation
    }
    private var player: Player? { asset.kind == .player ? season.players.first(where: { $0.id == asset.assetID }) : nil }
    private var coach: Coach? { asset.kind == .coach ? season.coaches.first(where: { $0.id == asset.assetID }) : nil }
    private var name: String { player?.name ?? coach?.name ?? "自由球员" }
    private var loyalty: Int? { player?.loyalty ?? coach?.loyalty }
    private var offerStep: Int { min(20, max(-20, Int(step.rounded()))) }
    private var salary: Int { FreeAgencyRules.salary(for: asset, step: offerStep, in: season) ?? 0 }
    private var offer: FreeAgencyOffer {
        FreeAgencyOffer(
            asset: asset,
            teamID: team.id,
            years: years,
            step: offerStep,
            salary: salary,
            probability: 0
        )
    }
    private var probability: Int {
        FreeAgencyRules.probability(for: offer, in: season)
    }
    private var signingDecision: FreeAgencySigningDecision {
        season.freeAgencySigningDecision(
            for: asset,
            salary: salary,
            years: years,
            teamID: team.id
        )
    }
    private var midLevelNeeded: Bool {
        season.freeAgencySigningDecision(
            for: asset,
            salary: salary,
            years: 1,
            teamID: team.id
        ) == .midLevelException
    }
    private var maximumOfferYears: Int {
        let playerMaximum = player.map {
            FreeAgencyRules.maximumYears(for: $0, salary: salary, in: season)
        } ?? 5
        return midLevelNeeded ? min(3, playerMaximum) : playerMaximum
    }
    private var midLevelCaption: String? {
        if season.midLevelExceptionUsedTeamIDs.contains(team.id) { return "中产例外已用" }
        return midLevelNeeded ? "中产例外（本休赛期 1 次）" : nil
    }
    private var counterSalary: Int? {
        negotiation.counterStep.flatMap { FreeAgencyRules.salary(for: asset, step: $0, in: season) }
    }
    private var finished: Bool { negotiation.status == .signed || negotiation.status == .broken }
    private var payrollAfter: Int {
        let offseason = season.phase == .freeAgency
        let current = offseason
            ? season.renewalCommittedPayroll(teamID: team.id)
            : season.payroll(team.id)
        let currentCoach = asset.kind == .coach ? season.coaches.first(where: { $0.teamID == team.id }) : nil
        let penalty: Int
        if let currentCoach {
            if offseason {
                penalty = currentCoach.pendingContract.map { $0.salary * $0.years }
                    ?? currentCoach.salary * max(0, currentCoach.contractYears - 1)
            } else {
                penalty = currentCoach.salary * currentCoach.contractYears
            }
        } else {
            penalty = 0
        }
        let replacedSalary = offseason
            ? (currentCoach?.pendingContract?.salary ?? currentCoach?.salary ?? 0)
            : (currentCoach?.salary ?? 0)
        return current - replacedSalary + penalty + salary
    }
    private var cap: Int { season.phase == .freeAgency ? season.renewalCap : season.salaryCap }
    private var offerRestriction: String? {
        if !season.isFreeAgencySigningWindow { return "当前不在直接签约期。" }
        if asset.kind == .player && season.roster(team.id).count >= SalaryRules.rosterMax {
            return "阵容已满 \(SalaryRules.rosterMax) 人，请先腾出名额。"
        }
        if years > maximumOfferYears { return "请将合同缩短至 \(maximumOfferYears) 年以内。" }
        guard signingDecision == .rejected else { return nil }
        return payrollAfter > season.hardCap
            ? "签约后将超过硬工资帽，请降低报价。"
            : "工资空间不足，且报价不符合可用特例。"
    }

    private func showFailure(_ result: RenewalOfferOutcome.Result?) {
        switch result {
        case .capExceeded: offerError = "合同不符合工资帽或特例条件。"
        case .unavailable: offerError = "当前无法签约，请检查球员状态和合同年限。"
        case nil: offerError = game.message ?? "报价未提交，请稍后重试。"
        default: offerError = nil
        }
    }
    private var detents: Set<PresentationDetent> {
        contentHeight > 0 && contentHeight < 720 ? [.height(contentHeight + 20), .large] : [.large]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                sheetHeader
                if !negotiation.history.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("谈判记录")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.muted)
                        ForEach(negotiation.history) { message in
                            HStack {
                                if message.speaker == .manager { Spacer(minLength: 28) }
                                Text(message.text)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(Theme.ink)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(message.speaker == .manager ? Theme.active : Theme.sub,
                                                in: RoundedRectangle(cornerRadius: 10))
                                if message.speaker == .player { Spacer(minLength: 28) }
                            }
                        }
                    }
                    .padding(10)
                    .deskCard()
                }
                if finished {
                    Text(negotiation.status == .signed ? "签约完成" : "谈判破裂，球员仍留在自由市场")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(negotiation.status == .signed ? Theme.mint : Theme.loss)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .deskCard()
                } else {
                    negotiationControls
                    probabilityCard
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 15)
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: FreeAgencySheetHeightKey.self, value: proxy.size.height)
                }
            }
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
        .safeAreaInset(edge: .bottom, spacing: 0) { actionBar }
        .onPreferenceChange(FreeAgencySheetHeightKey.self) { contentHeight = $0 }
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
        .onChange(of: negotiation.counterStep) { value in
            guard let value else { return }
            step = Double(value)
            years = negotiation.counterYears ?? years
        }
        .alert("未能提交合同", isPresented: Binding(
            get: { offerError != nil }, set: { if !$0 { offerError = nil } }
        )) { Button("确定", role: .cancel) {} } message: { Text(offerError ?? "") }
        .onChange(of: maximumOfferYears) { value in
            years = min(years, value)
        }
        .fullScreenCover(item: $playerDetailRequest) { request in
            PlayerDetailSheet(
                playerID: request.playerID,
                season: season,
                team: detailTeam
            )
            .environmentObject(themeStore)
            .environmentObject(assets)
        }
    }

    private var sheetHeader: some View {
        HStack(spacing: 9) {
            if let player {
                PlayerThumb(playerID: player.id, name: player.name, width: 40, height: 45)
                    .contentShape(Rectangle())
                    .onLongPressGesture(minimumDuration: 0.4) {
                        playerDetailRequest = makePlayerDetailRequest(for: player)
                    }
            } else {
                Image(systemName: "person.crop.rectangle.fill")
                    .foregroundStyle(Theme.mint)
                    .frame(width: 40, height: 45)
                    .background(Theme.active, in: RoundedRectangle(cornerRadius: 8))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("自由市场谈判")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.mint)
                Text(name)
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                Text(player.map { "\($0.position.code) · \($0.age) 岁 · 综评 \($0.rating)" }
                     ?? coach.map { "主教练 · \($0.age) 岁" } ?? "")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            VStack(spacing: 3) {
                Text("耐心")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(Theme.muted)
                HStack(spacing: 3) {
                    ForEach(0..<5) { index in
                        Circle().fill(index < negotiation.patience ? Theme.gold : Theme.line).frame(width: 7, height: 7)
                    }
                }
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 28, height: 28)
                    .background(Theme.panel, in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private var detailTeam: Team {
        guard let player, let playerTeam = season.team(player.teamID) else { return team }
        return playerTeam
    }

    private var negotiationControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("合同年限")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("期望 \(negotiation.askYears) 年")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            HStack(spacing: 5) {
                ForEach(1...5, id: \.self) { value in
                    Button { years = value } label: {
                        Text("\(value) 年")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(
                                value > maximumOfferYears
                                    ? Theme.muted
                                    : (years == value ? Theme.onAccent : Theme.ink)
                            )
                            .frame(maxWidth: .infinity, minHeight: 30)
                            .background(years == value ? Theme.mint : Theme.sub, in: RoundedRectangle(cornerRadius: 8))
                            .opacity(value > maximumOfferYears ? 0.45 : 1)
                    }
                    .buttonStyle(.plain)
                    .disabled(value > maximumOfferYears)
                }
            }
            if player != nil {
                Text("这个价格最多接受 \(maximumOfferYears) 年")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            if let midLevelCaption {
                Text(midLevelCaption)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.gold)
            }
            HStack {
                Text("年薪报价")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(salaryMoney(salary))
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.mint)
            }
            let steps = FreeAgencyRules.negotiationSteps
            Slider(value: $step, in: Double(steps.lowerBound)...Double(steps.upperBound), step: 1).tint(Theme.mint)
            HStack {
                Text(salaryMoney(FreeAgencyRules.salary(for: asset, step: -20, in: season) ?? 0))
                Spacer()
                Text(salaryMoney(FreeAgencyRules.salary(for: asset, step: 20, in: season) ?? 0))
            }
            .font(.system(size: 8, weight: .medium))
            .foregroundStyle(Theme.muted)
            if asset.kind == .coach, let current = season.coaches.first(where: { $0.teamID == team.id }) {
                let penalty = season.phase == .freeAgency
                    ? (current.pendingContract.map { $0.salary * $0.years } ?? current.salary * max(0, current.contractYears - 1))
                    : current.salary * current.contractYears
                Text("签约将替换现任主教练，产生 \(salaryMoney(penalty)) 罚款。")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.gold)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.warm, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(10)
        .deskCard()
    }

    private var probabilityCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("接受可能性")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(probability)%")
                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.mint)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.sub)
                    Capsule().fill(Theme.mint).frame(width: geometry.size.width * CGFloat(probability) / 100)
                }
            }
            .frame(height: 6)
            HStack {
                Text("签约后工资 \(salaryMoney(payrollAfter))")
                Spacer()
                Text("工资帽 \(salaryMoney(cap))")
            }
            .font(.system(size: 8, weight: .medium))
            .foregroundStyle(offerRestriction == nil ? Theme.muted : Theme.loss)
            HStack {
                Text("硬工资帽 \(salaryMoney(season.hardCap))")
                Spacer()
                Text(midLevelCaption ?? "中产金额 \(salaryMoney(season.midLevelExceptionAmount))")
            }
            .font(.system(size: 8, weight: .medium))
            .foregroundStyle(midLevelCaption == nil ? Theme.muted : Theme.gold)
            if let offerRestriction {
                Label(offerRestriction, systemImage: "exclamationmark.circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.loss)
            }
        }
        .padding(10)
        .deskCard()
    }

    private var actionBar: some View {
        HStack(spacing: 7) {
            Button("关闭") { dismiss() }
                .buttonStyle(FreeAgencyActionStyle(primary: false))
            if counterSalary != nil && negotiation.status == .negotiating {
                Button("接受还价") {
                    Task {
                        let outcome = await game.acceptFreeAgencyCounter(asset)
                        showFailure(outcome?.result)
                    }
                }
                .buttonStyle(FreeAgencyActionStyle(primary: false))
                .disabled(game.busy)
            }
            if !finished {
                Button("提出报价") {
                    Task {
                        let outcome = await game.submitFreeAgencyOffer(asset, years: years, step: offerStep)
                        showFailure(outcome?.result)
                    }
                }
                .buttonStyle(FreeAgencyActionStyle(primary: true))
                .disabled(game.busy || offerRestriction != nil)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Theme.background)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }
}

private struct FreeAgencyActionStyle: ButtonStyle {
    let primary: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, minHeight: 41)
            .foregroundStyle(primary ? Theme.onAccent : Theme.ink)
            .background(primary ? Theme.mint : Theme.panel, in: RoundedRectangle(cornerRadius: 11))
            .overlay {
                if !primary {
                    RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.line)
                }
            }
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

private struct FreeAgencySheetHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

@MainActor
private func makePlayerDetailRequest(for player: Player) -> PlayerDetailRequest {
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
    return PlayerDetailRequest(playerID: player.id)
}
