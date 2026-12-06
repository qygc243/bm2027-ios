import BMCore
import SwiftUI

@MainActor
struct RenewalDesk: View {
    let team: Team
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedAsset: RenewalAsset?

    private var season: Season? { game.season }
    private var isOpen: Bool {
        guard let season else { return false }
        return season.day >= season.leagueCalendar.renewalsDay
            && season.day < season.leagueCalendar.freeAgencyDay
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if let season {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        header(season)
                        if isOpen {
                            capCard(season)
                            rosterCard(season)
                        } else {
                            emptyState(season)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 540)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            } else {
                ProgressView().tint(Theme.mint)
            }
        }
        .onAppear { Task { await game.prepareRenewals() } }
        .sheet(item: $selectedAsset) { asset in
            if let season, let negotiation = season.negotiation(for: asset) {
                RenewalNegotiationSheet(
                    asset: asset,
                    season: season,
                    team: team,
                    initialNegotiation: negotiation
                )
                .environmentObject(game)
                .environmentObject(themeStore)
            }
        }
    }

    private func header(_ season: Season) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("MORE / OFFSEASON")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(1.1)
                        .foregroundStyle(Theme.mint)
                    Text("续约")
                        .font(.system(size: 31, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 32, height: 32)
                        .background(Theme.panel, in: Circle())
                        .overlay { Circle().strokeBorder(Theme.line) }
                }
                .buttonStyle(.plain)
            }
            Text("\(seasonYearLabel(season)) · 6 月 22 日 — 6 月 30 日")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
    }

    private func capCard(_ season: Season) -> some View {
        let committed = season.renewalCommittedPayroll(teamID: team.id)
        let ceiling = season.renewalCeiling
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("下赛季承诺工资", systemImage: "chart.pie.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("工资帽指数沿用本季")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(money(committed))
                    .font(.system(size: 23, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                Text("/ \(money(season.renewalCap))")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                Spacer()
            }
            GeometryReader { geometry in
                let ratio = ceiling > 0 ? min(1, CGFloat(committed) / CGFloat(ceiling)) : 0
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.sub)
                    Capsule().fill(Theme.mint).frame(width: geometry.size.width * ratio)
                }
            }
            .frame(height: 6)
            HStack {
                capMetric("工资帽", money(season.renewalCap))
                Spacer()
                capMetric("续约上限", money(ceiling))
                Spacer()
                capMetric("剩余空间", money(ceiling - committed), accent: ceiling >= committed)
            }
        }
        .padding(13)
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

    private func rosterCard(_ season: Season) -> some View {
        let assets = season.userRenewalAssets
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text("待续约名单")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(assets.count) 项到期")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
            if assets.isEmpty {
                Text("本赛季没有到期合同。")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            } else {
                ForEach(assets) { asset in
                    Button { selectedAsset = asset } label: {
                        renewalRow(asset, season: season)
                    }
                    .buttonStyle(.plain)
                    if asset != assets.last {
                        Divider().overlay(Theme.line)
                    }
                }
            }
        }
        .padding(13)
        .deskCard()
    }

    @ViewBuilder
    private func renewalRow(_ asset: RenewalAsset, season: Season) -> some View {
        let negotiation = season.negotiation(for: asset)
        switch asset.kind {
        case .player:
            if let player = season.players.first(where: { $0.id == asset.assetID }) {
                HStack(spacing: 10) {
                    PlayerThumb(playerID: player.id, name: player.name, width: 42, height: 48)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(player.name)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            statusPill(negotiation)
                        }
                        Text("\(player.position.code) · \(player.age) 岁 · 综评 \(player.rating) · 忠诚 \(loyaltyLabel(player.loyalty))")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        HStack {
                            Text("现薪 \(money(player.salary))")
                            Spacer()
                            if let pending = player.pendingContract {
                                Text("已续 \(money(pending.salary)) × \(pending.years) 年")
                                    .foregroundStyle(Theme.mint)
                            } else if let negotiation, let ask = season.renewalSalary(for: asset, step: negotiation.askStep) {
                                Text("要价 \(money(ask)) × \(negotiation.askYears) 年")
                                    .foregroundStyle(Theme.ink)
                            }
                        }
                        .font(.system(size: 9, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    }
                }
                .padding(.vertical, 5)
            }
        case .coach:
            if let coach = season.coaches.first(where: { $0.id == asset.assetID }) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9).fill(Theme.active)
                        Image(systemName: "person.crop.rectangle.fill")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Theme.mint)
                    }
                    .frame(width: 42, height: 48)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(coach.name)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            statusPill(negotiation)
                        }
                        Text("主教练 · \(coach.age) 岁 · 忠诚 \(loyaltyLabel(coach.loyalty))")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        HStack {
                            Text("现薪 \(money(coach.salary))")
                            Spacer()
                            if let pending = coach.pendingContract {
                                Text("已续 \(money(pending.salary)) × \(pending.years) 年")
                                    .foregroundStyle(Theme.mint)
                            } else if let negotiation, let ask = season.renewalSalary(for: asset, step: negotiation.askStep) {
                                Text("要价 \(money(ask)) × \(negotiation.askYears) 年")
                                    .foregroundStyle(Theme.ink)
                            }
                        }
                        .font(.system(size: 9, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    }
                }
                .padding(.vertical, 5)
            }
        }
    }

    @ViewBuilder
    private func statusPill(_ negotiation: RenewalNegotiation?) -> some View {
        switch negotiation?.status {
        case .negotiating:
            HStack(spacing: 4) {
                Text("谈判中")
                HStack(spacing: 2) {
                    ForEach(0..<5) { index in
                        Circle()
                            .fill(index < (negotiation?.patience ?? 0) ? Theme.gold : Theme.line)
                            .frame(width: 4, height: 4)
                    }
                }
            }
            .foregroundStyle(Theme.gold)
            .renewalPill(Theme.warm)
        case .signed:
            Text("已续约").foregroundStyle(Theme.mint).renewalPill(Theme.active)
        case .broken:
            Text("谈崩 · 将进入自由市场").foregroundStyle(Theme.loss).renewalPill(Theme.lossBackground)
        default:
            Text("未开始").foregroundStyle(Theme.muted).renewalPill(Theme.sub)
        }
    }

    private func emptyState(_ season: Season) -> some View {
        let before = season.day < season.leagueCalendar.renewalsDay
        return VStack(alignment: .leading, spacing: 7) {
            Image(systemName: "pencil.and.list.clipboard")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Theme.muted)
            Text(before ? "续约窗口尚未开启" : "本赛季续约已结束")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text(before ? "续约将于 6 月 22 日开放。" : "未续约球员已进入自由市场；新赛季续约将在明年 6 月开启。")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .deskCard()
    }

    private func loyaltyLabel(_ value: Int) -> String {
        ["D", "C", "B", "A", "S", "S+"][min(5, max(0, value - 1))]
    }

    private func money(_ amount: Int) -> String {
        if amount >= 100_000_000 {
            return String(format: "%.2f 亿", Double(amount) / 100_000_000)
        }
        return String(format: "%.0f 万", Double(amount) / 10_000)
    }
}

private extension View {
    func renewalPill(_ color: Color) -> some View {
        font(.system(size: 8, weight: .bold))
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(color, in: Capsule())
    }
}

@MainActor
private struct RenewalNegotiationSheet: View {
    let asset: RenewalAsset
    let seasonSnapshot: Season
    let team: Team
    let initialNegotiation: RenewalNegotiation
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var assets: AssetLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var years: Int
    @State private var step: Double
    @State private var measurements = RenewalNegotiationLayout()
    @State private var maximumSheetHeight: CGFloat = 0
    @State private var selectedDetent: PresentationDetent = .large

    init(
        asset: RenewalAsset,
        season: Season,
        team: Team,
        initialNegotiation: RenewalNegotiation
    ) {
        self.asset = asset
        seasonSnapshot = season
        self.team = team
        self.initialNegotiation = initialNegotiation
        _years = State(initialValue: initialNegotiation.askYears)
        _step = State(initialValue: Double(initialNegotiation.counterStep ?? initialNegotiation.initialOfferStep))
    }

    private var season: Season { game.season ?? seasonSnapshot }
    private var negotiation: RenewalNegotiation {
        season.negotiation(for: asset) ?? initialNegotiation
    }
    private var player: Player? {
        asset.kind == .player ? season.players.first(where: { $0.id == asset.assetID }) : nil
    }
    private var coach: Coach? {
        asset.kind == .coach ? season.coaches.first(where: { $0.id == asset.assetID }) : nil
    }
    private var name: String { player?.name ?? coach?.name ?? "球员" }
    private var loyalty: Int? { player?.loyalty ?? coach?.loyalty }
    private var base: Int { season.renewalSalaryBase(for: asset) ?? 0 }
    private var currentSalary: Int { player?.salary ?? coach?.salary ?? 0 }
    private var offerStep: Int { min(20, max(-20, Int(step.rounded()))) }
    private var offerSalary: Int { RenewalRules.salary(base: base, step: offerStep) }
    private var probability: Int {
        RenewalRules.probability(
            years: years,
            step: offerStep,
            loyalty: loyalty,
            askYears: negotiation.askYears
        )
    }
    private var payrollAfter: Int { season.renewalPayrollAfterSigning(asset, salary: offerSalary) }
    private var isOverCap: Bool { payrollAfter > season.renewalCeiling }
    private var counterSalary: Int? {
        negotiation.counterStep.flatMap { season.renewalSalary(for: asset, step: $0) }
    }
    private var counterOverCap: Bool {
        guard let counterSalary else { return false }
        return !season.renewalOfferWithinCeiling(asset, salary: counterSalary)
    }
    private var isFinished: Bool { negotiation.status == .signed || negotiation.status == .broken }
    private var contentHeight: CGFloat {
        measurements.header + measurements.content + measurements.actions
    }
    private var compactSheetHeight: CGFloat {
        contentHeight
    }
    private var needsLargeDetent: Bool {
        maximumSheetHeight > 0 && contentHeight > maximumSheetHeight
    }
    private var sheetDetents: Set<PresentationDetent> {
        guard maximumSheetHeight > 0, contentHeight > 0, !needsLargeDetent else {
            return [.large]
        }
        return [.height(compactSheetHeight), .large]
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Theme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    header
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: RenewalNegotiationLayoutKey.self,
                                    value: RenewalNegotiationLayout(header: proxy.size.height)
                                )
                            }
                        }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 11) {
                            summaryCard
                            if !negotiation.history.isEmpty {
                                conversation
                            }
                            if isFinished {
                                finishedState
                            } else {
                                contractControls
                                probabilityCard
                            }
                        }
                        .padding(.horizontal, 15)
                        .padding(.top, 9)
                        .padding(.bottom, 16)
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: RenewalNegotiationLayoutKey.self,
                                    value: RenewalNegotiationLayout(content: proxy.size.height)
                                )
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxHeight: .infinity)
                    actionBar
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: RenewalNegotiationLayoutKey.self,
                                    value: RenewalNegotiationLayout(actions: proxy.size.height)
                                )
                            }
                        }
                }
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
            }
            .onAppear {
                updateSheetGeometry(size: geometry.size.height)
            }
            .onChange(of: geometry.size.height) { height in
                updateSheetGeometry(size: height)
            }
            .onPreferenceChange(RenewalNegotiationLayoutKey.self) { value in
                measurements = value
                updateSelectedDetent()
            }
        }
        .presentationDetents(sheetDetents, selection: $selectedDetent)
        .presentationDragIndicator(.visible)
        .onChange(of: negotiation.counterStep) { newValue in
            guard let newValue else { return }
            step = Double(newValue)
            years = negotiation.counterYears ?? years
        }
    }

    private func updateSheetGeometry(size: CGFloat) {
        maximumSheetHeight = max(maximumSheetHeight, size)
        updateSelectedDetent()
    }

    private func updateSelectedDetent() {
        guard maximumSheetHeight > 0, contentHeight > 0 else { return }
        selectedDetent = needsLargeDetent ? .large : .height(compactSheetHeight)
    }

    private var header: some View {
        HStack(spacing: 10) {
            if let player {
                PlayerThumb(playerID: player.id, name: player.name, width: 40, height: 45)
            } else {
                Image(systemName: "person.crop.rectangle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(Theme.mint)
                    .frame(width: 40, height: 45)
                    .background(Theme.active, in: RoundedRectangle(cornerRadius: 8))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("续约谈判")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundStyle(Theme.mint)
                Text(name)
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text("耐心")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(Theme.muted)
                HStack(spacing: 3) {
                    ForEach(0..<5) { index in
                        Circle()
                            .fill(index < negotiation.patience ? Theme.gold : Theme.line)
                            .frame(width: 7, height: 7)
                    }
                }
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 28, height: 28)
                    .background(Theme.panel, in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 9)
        .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
    }

    private var subtitle: String {
        if let player {
            return "\(player.position.code) · \(player.age) 岁 · 综评 \(player.rating) · 忠诚 \(loyaltyLabel(player.loyalty))"
        }
        if let coach {
            return "主教练 · \(coach.age) 岁 · 忠诚 \(loyaltyLabel(coach.loyalty))"
        }
        return "续约谈判"
    }

    private func loyaltyLabel(_ value: Int) -> String {
        ["D", "C", "B", "A", "S", "S+"][min(5, max(0, value - 1))]
    }

    private var summaryCard: some View {
        HStack(spacing: 0) {
            negotiationMetric("身价", money(base), emphasized: true)
            negotiationMetric("他的要价", "\(money(season.renewalSalary(for: asset, step: negotiation.askStep) ?? 0)) / \(negotiation.askYears) 年")
            negotiationMetric("现薪", money(currentSalary))
        }
        .padding(11)
        .deskCard()
    }

    private func negotiationMetric(_ title: String, _ value: String, emphasized: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
            Text(value)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(emphasized ? Theme.mint : Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var conversation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("谈判记录")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.muted)
            ForEach(negotiation.history) { message in
                messageBubble(message.text, speaker: message.speaker)
            }
        }
        .padding(11)
        .deskCard()
    }

    private func messageBubble(_ text: String, speaker: RenewalMessage.Speaker) -> some View {
        HStack {
            if speaker == .manager { Spacer(minLength: 30) }
            Text(text)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(speaker == .manager ? Theme.active : Theme.sub, in: RoundedRectangle(cornerRadius: 11))
            if speaker == .player { Spacer(minLength: 30) }
        }
    }

    private var contractControls: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("合同年限").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer()
                Text("他的期望 \(negotiation.askYears) 年")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
            HStack(spacing: 5) {
                ForEach(1...6, id: \.self) { value in
                    Button { years = value } label: {
                        Text("\(value) 年")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(years == value ? Theme.onAccent : Theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background(years == value ? Theme.mint : Theme.sub, in: RoundedRectangle(cornerRadius: 9))
                            .overlay {
                                RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(value == negotiation.askYears ? Theme.gold : .clear, lineWidth: 1.5)
                            }
                    }
                    .buttonStyle(.plain)
                    .disabled(isFinished)
                }
            }
            HStack {
                Text("年薪报价")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(money(offerSalary))
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.mint)
            }
            Slider(value: $step, in: -20...20, step: 1)
                .tint(Theme.mint)
                .disabled(isFinished)
            HStack {
                Text(money(RenewalRules.salary(base: base, step: -20)))
                Spacer()
                Label("身价", systemImage: "diamond.fill")
                    .foregroundStyle(Theme.gold)
                Spacer()
                Text(money(RenewalRules.salary(base: base, step: 20)))
            }
            .font(.system(size: 8, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Theme.muted)
        }
        .padding(11)
        .deskCard()
    }

    private var probabilityCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("接受可能性")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(probability)%")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .monospacedDigit()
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
                Text("续约后工资 \(money(payrollAfter))")
                Spacer()
                Text("上限 \(money(season.renewalCeiling))")
            }
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(isOverCap ? Theme.loss : Theme.muted)
            if isOverCap {
                Text("超出工资帽空间，这个价报不出去")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.loss)
            }
        }
        .padding(11)
        .deskCard()
    }

    private var finishedState: some View {
        let signed = negotiation.status == .signed
        let contract: PendingContract? = {
            if let player { return player.pendingContract }
            return coach?.pendingContract
        }()
        return HStack(spacing: 9) {
            Image(systemName: signed ? "checkmark.seal.fill" : "xmark.seal.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(signed ? Theme.mint : Theme.loss)
            VStack(alignment: .leading, spacing: 3) {
                Text(signed ? "已续约" : "谈崩 · 将进入自由市场")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(signed ? Theme.mint : Theme.loss)
                if let contract {
                    Text("\(money(contract.salary)) × \(contract.years) 年")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                } else if signed {
                    Text("新合同将在下赛季开始时生效。")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer()
        }
        .padding(11)
        .deskCard()
    }

    private var actionBar: some View {
        Group {
            if isFinished {
                Button("关闭") { dismiss() }
                    .buttonStyle(RenewalActionStyle(primary: true))
                    .padding(.horizontal, 14)
            } else {
                HStack(spacing: 7) {
                    Button("取消") { dismiss() }
                        .buttonStyle(RenewalActionStyle(primary: false))
                    if let counterSalary, negotiation.status == .negotiating {
                        Button {
                            Task {
                                let outcome = await game.acceptRenewalCounter(asset)
                                if outcome?.result == .capExceeded {
                                    game.message = "超出工资帽空间，还价签不下来"
                                }
                            }
                        } label: {
                            Text("接受还价 $\(money(counterSalary)) × \(negotiation.counterYears ?? 1)")
                        }
                        .buttonStyle(RenewalActionStyle(primary: false))
                        .disabled(game.busy || counterOverCap)
                    }
                    Button("提出报价") {
                        Task {
                            let outcome = await game.submitRenewal(asset, years: years, step: offerStep)
                            if outcome?.result == .capExceeded {
                                game.message = "超出工资帽空间，这个价报不出去"
                            }
                        }
                    }
                    .buttonStyle(RenewalActionStyle(primary: true))
                    .disabled(game.busy || isFinished || isOverCap)
                }
                .padding(.horizontal, 14)
            }
        }
        .padding(.vertical, 10)
        .background(Theme.background)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }

    private func money(_ amount: Int) -> String {
        if amount >= 100_000_000 {
            return String(format: "%.2f 亿", Double(amount) / 100_000_000)
        }
        return String(format: "%.0f 万", Double(amount) / 10_000)
    }
}

private struct RenewalNegotiationLayout: Equatable {
    var header: CGFloat = 0
    var content: CGFloat = 0
    var actions: CGFloat = 0
}

private struct RenewalNegotiationLayoutKey: PreferenceKey {
    static var defaultValue = RenewalNegotiationLayout()

    static func reduce(value: inout RenewalNegotiationLayout, nextValue: () -> RenewalNegotiationLayout) {
        let next = nextValue()
        if next.header > 0 { value.header = next.header }
        if next.content > 0 { value.content = next.content }
        if next.actions > 0 { value.actions = next.actions }
    }
}

private struct RenewalActionStyle: ButtonStyle {
    let primary: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 10, weight: .bold))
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
            .opacity(configuration.isPressed ? 0.78 : 1)
    }
}
