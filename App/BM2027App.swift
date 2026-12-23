import BMCore
import SwiftUI

@main
@MainActor
struct BM2027App: App {
    @StateObject private var game = testDirectory.map {
        GameController(saveURL: $0.appendingPathComponent("league-v4.json"))
    } ?? GameController()
    @StateObject private var assetLibrary = AssetLibrary()
    @StateObject private var avatarStore = AvatarStore(root: testDirectory ?? .applicationSupportDirectory)
    @StateObject private var themeStore = ThemeStore.shared

    private static var testDirectory: URL? {
        #if DEBUG
        if let key = ProcessInfo.processInfo.environment["BM_TEST_SAVE_ID"], let id = UUID(uuidString: key) {
            return FileManager.default.temporaryDirectory.appendingPathComponent(id.uuidString)
        }
        #endif
        return nil
    }

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                Dashboard()
                    .navigationTitle(game.desk.rawValue)
                    .toolbar(.hidden, for: .navigationBar)
            }
            .environmentObject(game)
            .environmentObject(assetLibrary)
            .environmentObject(avatarStore)
            .environmentObject(themeStore)
            .preferredColorScheme(themeStore.appearance.colorScheme)
            .tint(Theme.mint)
        }
    }
}

enum Desk: String, CaseIterable {
    case home = "首页", team = "球队", league = "联盟", trade = "交易", more = "更多"

    var icon: String {
        switch self {
        case .home: return "house"
        case .team: return "person.3"
        case .league: return "list.number"
        case .trade: return "arrow.left.arrow.right"
        case .more: return "ellipsis"
        }
    }
}

struct AdvanceProgress {
    let targetDay: Int
    let targetLabel: String
    let startDay: Int
    var date: Date
    var completed: Int
    var total: Int
    var wins: Int
    var losses: Int
    var rank: Int
    var cancelling = false
}

struct AdvanceSummary: Identifiable {
    let id = UUID()
    let startDate: Date
    let endDate: Date
    let days: Int
    let stopInjury: InjuryRecord?
    let stopTradeOffer: IncomingTradeOffer?
    let cancelled: Bool
    let wins: Int
    let losses: Int
    let rankBefore: Int
    let rankAfter: Int
    let injuries: [InjuryRecord]
    let recent: [GameResult]
}

struct PlayerEditorRequest: Identifiable {
    let playerID: Int
    let scene: PlayerEditorScene
    var id: Int { playerID }
}

struct RenewalGateEntry: Identifiable, Equatable {
    let asset: RenewalAsset
    let name: String
    let status: String

    var id: String { asset.id }
}

struct RenewalGateState: Identifiable, Equatable {
    let targetDay: Int
    let entries: [RenewalGateEntry]

    var id: Int { targetDay }
}

struct DraftGateState: Identifiable, Equatable {
    let targetDay: Int
    let overallPosition: Int
    var id: Int { targetDay * 100 + overallPosition }
}

struct SecondRoundGateState: Identifiable, Equatable {
    let targetDay: Int
    let count: Int
    var id: Int { targetDay }
}

@MainActor
final class GameController: ObservableObject {
    @Published private(set) var season: Season?
    @Published private(set) var archives: [SeasonArchive] = []
    #if DEBUG
    func setDebugArchives(_ items: [SeasonArchive]) { archives = items }
    #endif
    @Published private(set) var busy = false
    @Published private(set) var status = ""
    @Published private(set) var progress: AdvanceProgress?
    @Published var message: String?
    @Published var incompleteLineupAlert = false
    @Published var desk: Desk = .home
    @Published var showLaunchHome: Bool = !ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("-debug") && $0 != "-debugLaunchHome" })
    @Published var customLibrary: [LibraryPlayer] = []
    @Published private(set) var libraryError: String?
    @Published var openLeagueBracket = false
    @Published var openLeagueAwards = false
    @Published var openLeagueHistory = false
    @Published var openLeagueLeaders = false
    @Published var openLeaguePlayers = false
    @Published var openLeagueCoaches = false
    @Published var openWatchlist = false
    @Published var openDraftPreview = false
    @Published var pendingTradePartnerID: Int?
    @Published var pendingTradeTargetPlayerID: Int?
    @Published var showRenewals = false
    @Published var renewalGate: RenewalGateState?
    @Published var showFreeAgency = false
    @Published var showFreeAgencyReport = false
    @Published var newSeasonGate = false
    @Published var showDraft = false
    @Published var showDraftTrade = false
    @Published var showLottery = false
    @Published var draftGate: DraftGateState?
    @Published var secondRoundGate: SecondRoundGateState?
    @Published var teamSection: TeamSection = .overview
    @Published var selectedResult: GameResult?
    @Published var showCourtside = false
    @Published var liveReplayResult: GameResult?
    @Published var summary: AdvanceSummary?
    private var pendingRotation: [RotationSlot]?
    private var gatedAdvance: (targetDay: Int, label: String)?
    private var pendingNextSeason = false

    @Published private(set) var activeSlot: SaveSlot
    private let saveURL: URL
    private var store: GameStore

    init(saveURL: URL = URL.applicationSupportDirectory
        .appendingPathComponent("BM2027", isDirectory: true)
        .appendingPathComponent("league-v4.json")) {
        self.saveURL = saveURL
        let slot = GameStore.lastSlot(at: saveURL)
        activeSlot = slot
        store = GameStore(url: saveURL, slot: slot)
    }

    func load() async {
        guard season == nil else { return }
        await perform("正在读取本地存档…") {
            do {
                let league = try await store.loadLeague(createIfMissing: activeSlot == .first)
                season = league.season
                archives = league.history
            } catch {
                let failed = activeSlot
                let missing = (error as? CocoaError)?.code == .fileReadNoSuchFile
                for slot in SaveSlot.allCases where slot != failed {
                    let alternative = GameStore(url: saveURL, slot: slot)
                    if let league = try? await alternative.loadLeague(createIfMissing: false) {
                        await activate(alternative, league: league)
                        message = missing
                            ? "未找到存档 \(failed.rawValue) 的文件。已切换到存档 \(slot.rawValue)。"
                            : "存档 \(failed.rawValue) 读取失败，原文件已保留。已切换到存档 \(slot.rawValue)。"
                        break
                    }
                }
                if season == nil { throw error }
            }
            do { customLibrary = try await store.loadCustomLibrary() }
            catch {
                libraryError = "无法读取自建球员库，原文件已保留。请从设备备份恢复球员库；切换联盟存档不会恢复它。"
                message = libraryError
            }
            if let season, season.freeAgencyReport != nil && !season.freeAgencyReportPresented {
                showFreeAgencyReport = true
            }
        }
    }

    func dismissSeasonSummaryPrompt() async {
        await perform("正在保存赛季总结状态…") {
            season = try await store.dismissSeasonSummaryPrompt()
        }
    }

    func prepareRenewals() async {
        await perform("正在读取续约名单…") {
            season = try await store.prepareRenewals()
        }
    }

    func submitRenewal(_ asset: RenewalAsset, years: Int, step: Int) async -> RenewalOfferOutcome? {
        guard !busy else { return nil }
        status = "正在提交续约报价…"
        busy = true
        defer { busy = false }
        do {
            let response = try await store.submitRenewal(asset, years: years, step: step)
            season = response.season
            return response.outcome
        } catch {
            handle(error)
            return nil
        }
    }

    func acceptRenewalCounter(_ asset: RenewalAsset) async -> RenewalOfferOutcome? {
        guard !busy else { return nil }
        status = "正在接受还价…"
        busy = true
        defer { busy = false }
        do {
            let response = try await store.acceptRenewalCounter(asset)
            season = response.season
            return response.outcome
        } catch {
            handle(error)
            return nil
        }
    }

    func openFreeAgency() async {
        await perform("正在准备自由市场…") {
            season = try await store.prepareFreeAgency()
            showFreeAgency = true
        }
    }

    func openFreeAgencyReport() {
        showFreeAgencyReport = true
    }

    func dismissFreeAgencyReport() async {
        showFreeAgencyReport = false
        await perform("正在保存自由市场结果状态…") {
            season = try await store.markFreeAgencyReportPresented()
        }
        if pendingNextSeason { await continueNextSeasonAdvance() }
    }

    func submitFreeAgencyBid(_ asset: RenewalAsset, years: Int, step: Int) async -> FreeAgencyBidSubmission? {
        guard !busy else { return nil }
        busy = true
        status = "正在提交自由市场报价…"
        defer { busy = false }
        do {
            let response = try await store.submitFreeAgencyBid(asset, years: years, step: step)
            season = response.season
            return response.result
        } catch {
            handle(error)
            return nil
        }
    }

    func withdrawFreeAgencyBid(_ asset: RenewalAsset) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        do {
            let response = try await store.withdrawFreeAgencyBid(asset)
            season = response.season
            return response.withdrawn
        } catch {
            handle(error)
            return false
        }
    }

    func prepareFreeAgencyNegotiation(for asset: RenewalAsset) async -> RenewalNegotiation? {
        guard !busy else { return nil }
        busy = true
        defer { busy = false }
        do {
            let response = try await store.prepareFreeAgencyNegotiation(for: asset)
            season = response.season
            return response.negotiation
        } catch {
            handle(error)
            return nil
        }
    }

    func submitFreeAgencyOffer(_ asset: RenewalAsset, years: Int, step: Int) async -> RenewalOfferOutcome? {
        guard !busy else { return nil }
        busy = true
        status = "正在谈判合同…"
        defer { busy = false }
        do {
            let response = try await store.submitFreeAgencyOffer(asset, years: years, step: step)
            season = response.season
            return response.outcome
        } catch {
            handle(error)
            return nil
        }
    }

    func acceptFreeAgencyCounter(_ asset: RenewalAsset) async -> RenewalOfferOutcome? {
        guard !busy else { return nil }
        busy = true
        status = "正在接受还价…"
        defer { busy = false }
        do {
            let response = try await store.acceptFreeAgencyCounter(asset)
            season = response.season
            return response.outcome
        } catch {
            handle(error)
            return nil
        }
    }

    func releasePlayer(_ playerID: Int) async {
        await perform("正在处理裁员…") {
            let response = try await store.releasePlayer(playerID)
            season = response.season
            message = "已释放球员，下一季薪资罚款 \(response.penalty.formatted())。"
        }
    }

    func selectDraftProspect(_ playerID: Int) async {
        await perform("正在提交选秀结果…") {
            season = try await store.selectDraftProspect(playerID)
        }
    }

    func openDraft() async {
        await perform("正在读取选秀名单…") {
            season = try await store.prepareDraft()
            showDraft = true
        }
    }

    func openLottery() {
        showLottery = true
    }

    func drawLottery() async {
        await perform("正在进行乐透抽签…") {
            season = try await store.drawLottery()
        }
    }

    func signSecondRoundPick(_ playerID: Int) async -> Bool {
        guard !busy else { return false }
        status = "正在提交次轮签约…"
        busy = true
        defer { busy = false }
        do {
            let response = try await store.signSecondRoundPick(playerID)
            season = response.season
            return response.signed
        } catch {
            handle(error)
            return false
        }
    }

    func releaseSecondRoundPick(_ playerID: Int) async {
        await perform("正在将新秀加入自由市场…") {
            season = try await store.releaseSecondRoundPick(playerID)
        }
    }

    func passDraftPick() async {
        await perform("正在放弃选秀权…") {
            season = try await store.passDraftPick()
        }
    }

    func dismissDraftGate() {
        pendingNextSeason = false
        draftGate = nil
        gatedAdvance = nil
    }

    func resolveDraftGate(pass: Bool) async {
        guard !busy, let pending = gatedAdvance, let gate = draftGate,
              season?.currentDraftPick?.overallPosition == gate.overallPosition else { return }
        draftGate = nil
        gatedAdvance = nil
        await perform("正在处理选秀权…") {
            season = try await store.autoResolveDraftPick(pass: pass)
        }
        guard season?.currentDraftPick?.overallPosition != gate.overallPosition else { return }
        await performAdvance(through: pending.targetDay, label: pending.label)
        if pendingNextSeason { await continueNextSeasonAdvance() }
    }

    func dismissRenewalGate() {
        pendingNextSeason = false
        renewalGate = nil
        gatedAdvance = nil
    }

    func continueRenewalAdvance() async {
        guard let pending = gatedAdvance else { return }
        renewalGate = nil
        gatedAdvance = nil
        await performAdvance(through: pending.targetDay, label: pending.label)
        if pendingNextSeason { await continueNextSeasonAdvance() }
    }

    func dismissSecondRoundGate() {
        pendingNextSeason = false
        secondRoundGate = nil
        gatedAdvance = nil
    }

    func continueSecondRoundAdvance() async {
        guard !busy, secondRoundGate != nil, let pending = gatedAdvance else { return }
        secondRoundGate = nil
        gatedAdvance = nil
        await perform("正在释放未签约次轮新秀…") {
            season = try await store.releaseUndecidedSecondRoundPicks()
        }
        await performAdvance(through: pending.targetDay, label: pending.label)
        if pendingNextSeason { await continueNextSeasonAdvance() }
    }

    func advanceToSummerLeague() async {
        guard let current = season, current.phase == .freeAgency, !pendingNextSeason else { return }
        await performAdvance(through: current.yearLastDay, label: "夏季联赛", finishOffseason: true)
    }

    func playSummerGame(fixture: Fixture, playerID: Int, goal: SummerGoal) async throws {
        guard !busy else { return }
        status = "正在模拟夏季联赛…"
        busy = true
        defer { busy = false }
        season = try await store.playSummerGame(fixture: fixture, playerID: playerID, goal: goal)
    }

    func startNextSeason() async {
        guard !busy, let season, season.phase == .freeAgency || season.phase == .complete else { return }
        if season.roster(season.userTeamID).count < SalaryRules.rosterMin {
            newSeasonGate = true
            return
        }
        pendingNextSeason = true
        await continueNextSeasonAdvance()
    }

    func confirmStartNextSeason() async {
        newSeasonGate = false
        pendingNextSeason = true
        await continueNextSeasonAdvance()
    }

    func cancelStartNextSeason() {
        newSeasonGate = false
    }

    private func continueNextSeasonAdvance() async {
        guard pendingNextSeason, let current = season else { return }
        if renewalGate != nil || secondRoundGate != nil || draftGate != nil { return }
        if current.day < current.leagueCalendar.freeAgencyDay {
            await advance(through: current.leagueCalendar.freeAgencyDay, label: "新赛季")
            guard renewalGate == nil && secondRoundGate == nil && draftGate == nil else { return }
        }
        guard let current = season else { return }
        if current.day <= current.leagueCalendar.offseasonEndDay && current.phase != .complete {
            await advance(through: current.leagueCalendar.offseasonEndDay, label: "新赛季")
            guard renewalGate == nil && secondRoundGate == nil && draftGate == nil else { return }
        }
        guard pendingNextSeason, let current = season, current.phase == .complete else { return }
        if current.freeAgencyReport != nil && !current.freeAgencyReportPresented {
            showFreeAgencyReport = true
            return
        }
        pendingNextSeason = false
        await perform("正在开启新赛季…") {
            season = try await store.startNextSeason()
            archives = try await store.loadLeague().history
            showFreeAgency = false
            showFreeAgencyReport = false
            summary = nil
        }
    }

    func openPostseasonBracket() {
        openLeagueBracket = true
        desk = .league
    }

    #if DEBUG
    func loadPostseasonPreview(_ scene: String) async -> Season? {
        busy = true
        status = "正在准备季后赛预览…"
        defer { busy = false }
        do {
            let preview = try await Task.detached(priority: .userInitiated) {
                var preview = try Season(roster: .bundled(), seed: 2027)
                _ = try preview.simulate(through: preview.lastDay)
                if scene != "playIn" {
                    _ = try preview.simulate(through: preview.leagueCalendar.playIn.upperBound)
                    _ = try preview.simulate(through: preview.leagueCalendar.playoffsStartDay + 4)
                }
                return preview
            }.value
            season = preview
            return preview
        } catch {
            handle(error)
            return nil
        }
    }
    #endif

    #if DEBUG
    func loadAwardsPreview(_ scene: String) async -> Season? {
        busy = true
        status = "正在准备奖项预览…"
        defer { busy = false }
        do {
            let preview = try await Task.detached(priority: .userInitiated) {
                var preview = try Season(roster: .bundled(), seed: 2027)
                if scene == "live" {
                    _ = try preview.simulate(through: max(1, preview.lastDay / 2))
                    return preview
                }
                while preview.summary == nil && preview.day <= preview.yearLastDay {
                    _ = try preview.simulateNextDay()
                }
                return preview
            }.value
            season = preview
            archives = []
            return preview
        } catch {
            handle(error)
            return nil
        }
    }
    #endif

    func simulate(through day: Int) async {
        await perform("正在后台模拟并保存…") {
            let simulation = try await store.simulate(through: day)
            season = simulation.season
            selectedResult = simulation.result
        }
    }

    func coachPeriod(_ fixture: Fixture, period: Int, plan: PeriodPlan, finish: Bool,
                     pauseAtTwoMinutes: Bool, possession: Int?) async {
        await perform("正在模拟并保存…") {
            let update = try await store.coachPeriod(fixture: fixture, period: period, plan: plan, finish: finish,
                                                     pauseAtTwoMinutes: pauseAtTwoMinutes, possession: possession)
            season = update.season
            if let final = update.result {
                showCourtside = false
                selectedResult = final
            }
        }
    }

    func watchLive(through day: Int) async {
        await perform("正在准备文字直播…") {
            let simulation = try await store.simulate(through: day)
            season = simulation.season
            if let res = simulation.result, !res.playByPlay.isEmpty {
                liveReplayResult = res
            } else {
                selectedResult = simulation.result
            }
        }
    }

    func advance(through targetDay: Int, label: String) async {
        guard !busy, let startingSeason = season,
              startingSeason.day <= startingSeason.yearLastDay,
              startingSeason.phase != .complete else { return }
        let maximumDay = startingSeason.day < startingSeason.leagueCalendar.freeAgencyDay
            ? startingSeason.leagueCalendar.freeAgencyDay : startingSeason.yearLastDay
        let target = min(maximumDay, max(startingSeason.day, targetDay))
        if startingSeason.requiresRenewalGate(whenAdvancingTo: target) {
            let outstanding = startingSeason.outstandingUserRenewalAssets
            gatedAdvance = (target, label)
            renewalGate = RenewalGateState(
                targetDay: target,
                entries: outstanding.map { asset in
                    let status = startingSeason.negotiation(for: asset)
                    let label: String
                    if startingSeason.isRenewalSigned(asset) {
                        label = "已续约"
                    } else {
                        switch status?.status {
                        case .negotiating: label = "谈判中"
                        case .broken: label = "谈崩"
                        default: label = "未开始"
                        }
                    }
                    let name: String
                    switch asset.kind {
                    case .player:
                        name = startingSeason.players.first(where: { $0.id == asset.assetID })?.name ?? "球员"
                    case .coach:
                        name = startingSeason.coaches.first(where: { $0.id == asset.assetID })?.name ?? "主教练"
                    }
                    return RenewalGateEntry(asset: asset, name: name, status: label)
                }
            )
            return
        }
        await performAdvance(through: target, label: label)
    }

    private func performAdvance(through targetDay: Int, label: String, finishOffseason: Bool = false) async {
        guard !busy, let startingSeason = season,
              startingSeason.day <= startingSeason.yearLastDay,
              startingSeason.phase != .complete else { return }
        let startDay = startingSeason.day
        let maximumDay = startDay < startingSeason.leagueCalendar.freeAgencyDay
            ? startingSeason.leagueCalendar.freeAgencyDay : startingSeason.yearLastDay
        let target = min(maximumDay, max(startDay, targetDay))
        let stopsAtMarket = startDay < startingSeason.leagueCalendar.freeAgencyDay && target == maximumDay
        let total = target - startDay + (stopsAtMarket ? 0 : 1)
        let rankBefore = startingSeason.conferenceRank(of: startingSeason.userTeamID)
        let stopOnInjury = UserDefaults.standard.object(forKey: "stopOnUserInjury") as? Bool ?? true
        progress = AdvanceProgress(
            targetDay: target,
            targetLabel: label,
            startDay: startDay,
            date: startingSeason.currentDate,
            completed: 0,
            total: total,
            wins: 0,
            losses: 0,
            rank: rankBefore
        )
        busy = true
        status = "正在模拟并保存…"
        var reports: [DayReport] = []
        var stopInjury: InjuryRecord?
        var stopTradeOffer: IncomingTradeOffer?
        var pendingDraft: DraftGateState?
        var pendingSecondRound: SecondRoundGateState?
        var openDraft = false
        var cancelled = false
        let stopOnTradeOffer = UserDefaults.standard.object(forKey: "stopOnTradeOffer") as? Bool ?? true
        defer { busy = false }

        do {
            var current = startingSeason
            while true {
                if progress?.cancelling == true {
                    cancelled = true
                    break
                }
                if current.day == current.leagueCalendar.draftRound1Day
                    || current.day == current.leagueCalendar.draftRound2Day {
                    let round = current.day == current.leagueCalendar.draftRound1Day ? 1 : 2
                    if !current.awaitingUserDraftPick && current.draftState?.completedRounds.contains(round) != true {
                        current = try await store.prepareDraft()
                    }
                    if current.awaitingUserDraftPick, let pick = current.currentDraftPick {
                        if current.requiresDraftAdvanceGate(
                            whenAdvancingTo: target,
                            completingRound: label == "本轮" && current.day == startDay
                        ) {
                            pendingDraft = DraftGateState(targetDay: target, overallPosition: pick.overallPosition)
                        } else if label != "本轮" || current.day == startDay {
                            openDraft = true
                        }
                        break
                    }
                }
                if current.day > target || current.shouldPauseAdvance(
                    from: startDay, startingNextSeason: pendingNextSeason || finishOffseason, targetDay: target
                ) { break }
                if current.day < current.leagueCalendar.freeAgencyDay,
                   target >= current.leagueCalendar.freeAgencyDay - 1,
                   !current.pendingSecondRoundPlayers.isEmpty {
                    pendingSecondRound = SecondRoundGateState(
                        targetDay: target, count: current.pendingSecondRoundPlayers.count
                    )
                    break
                }
                let report = try await store.simulateNextDay()
                reports.append(report)
                if var updated = progress {
                    if let result = report.userResult {
                        if result.winnerID == startingSeason.userTeamID {
                            updated.wins += 1
                        } else {
                            updated.losses += 1
                        }
                    }
                    updated.date = report.date
                    updated.completed = reports.count
                    updated.rank = report.conferenceRank
                    progress = updated
                }
                if stopOnInjury, let injury = report.userInjuries.first {
                    stopInjury = injury
                }
                if stopOnTradeOffer, let offer = report.newTradeOffers.first {
                    stopTradeOffer = offer
                }
                if stopInjury != nil || stopTradeOffer != nil {
                    break
                }
                current = try await store.load()
            }
            let updatedSeason = try await store.save()
            season = updatedSeason
            desk = stopTradeOffer == nil ? .home : .trade
            if pendingDraft != nil || pendingSecondRound != nil {
                gatedAdvance = (target, label)
                draftGate = pendingDraft
                secondRoundGate = pendingSecondRound
            }
            if openDraft { showDraft = true }
            let presentMarketReport = updatedSeason.freeAgencyReport != nil
                && !updatedSeason.freeAgencyReportPresented
                && updatedSeason.day > updatedSeason.leagueCalendar.freeAgencyDay
                && stopTradeOffer == nil
            if presentMarketReport { showFreeAgencyReport = true }
            let endingDate = reports.last?.date ?? startingSeason.currentDate
            let recent = reports.compactMap(\.userResult)
            if cancelled || stopInjury != nil || stopTradeOffer != nil { pendingNextSeason = false }
            if !presentMarketReport && !pendingNextSeason,
               !recent.isEmpty || stopInjury != nil || stopTradeOffer != nil {
                summary = AdvanceSummary(
                    startDate: startingSeason.leagueCalendar.date(of: startDay),
                    endDate: endingDate,
                    days: reports.count,
                    stopInjury: stopInjury,
                    stopTradeOffer: stopTradeOffer,
                    cancelled: cancelled,
                    wins: recent.filter { $0.winnerID == startingSeason.userTeamID }.count,
                    losses: recent.filter { $0.winnerID != startingSeason.userTeamID }.count,
                    rankBefore: rankBefore,
                    rankAfter: updatedSeason.conferenceRank(of: startingSeason.userTeamID),
                    injuries: reports.flatMap(\.userInjuries),
                    recent: Array(recent.suffix(2).reversed())
                )
            } else {
                summary = nil
            }
            progress = nil
        } catch {
            pendingNextSeason = false
            progress = nil
            if let updatedSeason = try? await store.load() {
                season = updatedSeason
            }
            handle(error)
        }
    }

    func cancelAdvance() {
        progress?.cancelling = true
    }

    func saveRotation(_ slots: [RotationSlot]) async {
        if busy {
            pendingRotation = slots
            return
        }
        await perform("正在保存阵容…") {
            season = try await store.setRotation(slots)
        }
        if let pendingRotation {
            self.pendingRotation = nil
            await saveRotation(pendingRotation)
        }
    }

    func autoRotation() async {
        guard let season else { return }
        let roster = season.roster(season.userTeamID)
        let healthy = roster.filter { $0.injuryState == 0 }
        await saveRotation(Season.autoRotation(for: healthy.count >= 5 ? healthy : roster))
    }

    func setTrainingPlan(playerID: Int, plan: TrainingPlan) async -> Bool {
        guard !busy else { return false }
        status = "正在保存训练计划…"
        busy = true
        defer { busy = false }
        do {
            season = try await store.setTrainingPlan(playerID: playerID, plan: plan)
            return true
        } catch {
            handle(error)
            return false
        }
    }

    func assignTrainingByPosition() async {
        await perform("正在按位置安排训练…") {
            season = try await store.assignTrainingByPosition()
        }
    }

    func updateCoachPlan(_ plan: TeamCoachPlan) async {
        do {
            season = try await store.updateCoachPlan(plan)
        } catch {
            handle(error)
        }
    }

    func toggleWatchlist(_ playerID: Int) async {
        do {
            season = try await store.toggleWatchlist(playerID)
        } catch {
            handle(error)
        }
    }

    func openPlayerDirectory() {
        desk = .league
        openLeaguePlayers = true
    }

    func initiateTrade(partnerTeamID: Int, targetPlayerID: Int) {
        pendingTradePartnerID = partnerTeamID
        pendingTradeTargetPlayerID = targetPlayerID
        desk = .trade
    }

    func editPlayer(_ id: Int, _ edit: PlayerEdit) async -> Bool {
        guard !busy else { return false }
        status = "正在保存球员…"
        busy = true
        defer { busy = false }
        do {
            season = try await store.editPlayer(id, edit)
            return true
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    func seekTradeOffers(outgoingIDs: Set<Int>, outgoingPicks: Set<TradePick>) async -> [TradeProposal] {
        guard !busy else { return [] }
        status = "各队正在出价…"
        busy = true
        defer { busy = false }
        do {
            return try await store.seekTradeOffers(outgoingIDs: outgoingIDs, outgoingPicks: outgoingPicks)
        } catch {
            handle(error)
            return []
        }
    }

    func askPartnerForTrade(
        partnerID: Int,
        outgoingIDs: Set<Int>,
        outgoingPicks: Set<TradePick>,
        incomingIDs: Set<Int>,
        incomingPicks: Set<TradePick>
    ) async -> [TradeProposal] {
        guard !busy else { return [] }
        status = "各队正在出价…"
        busy = true
        defer { busy = false }
        do {
            return try await store.askPartnerForTrade(
                partnerID: partnerID,
                outgoingIDs: outgoingIDs,
                outgoingPicks: outgoingPicks,
                incomingIDs: incomingIDs,
                incomingPicks: incomingPicks
            )
        } catch {
            handle(error)
            return []
        }
    }

    func submit(_ offer: TradeOffer, force: Bool = false) async -> TradeEvaluation? {
        guard !busy else { return nil }
        status = force ? "正在强制执行交易…" : "正在评估报价…"
        busy = true
        defer { busy = false }
        do {
            let result = try await store.submit(offer, force: force)
            season = result.season
            message = result.accepted
                ? "交易完成，双方名单已更新。"
                : (result.evaluation.verdict == .counter ? "对方提出了还价。" : "对方拒绝了这份报价。")
            return result.evaluation
        } catch {
            handle(error)
            return nil
        }
    }

    func acceptTradeProposal(_ proposal: TradeProposal) async {
        await perform("正在确认方案…") {
            season = try await store.acceptTradeProposal(proposal)
            message = "交易完成，双方名单已更新。"
        }
    }

    func acceptIncomingTradeOffer(id: Int) async {
        await perform("正在接受报价…") {
            season = try await store.acceptIncomingTradeOffer(id: id)
            message = "交易完成，双方名单已更新。"
        }
    }

    func rejectIncomingTradeOffer(id: Int) async {
        await perform("正在撤回报价…") {
            season = try await store.rejectIncomingTradeOffer(id: id)
        }
    }

    func saveSlots() async -> [SaveSlotInfo] {
        var slots: [SaveSlotInfo] = []
        for slot in SaveSlot.allCases {
            let source = slot == activeSlot ? store : GameStore(url: saveURL, slot: slot)
            slots.append(await source.slotInfo())
        }
        return slots
    }

    func switchSlot(to slot: SaveSlot) async -> Bool {
        guard !busy, slot != activeSlot else { return false }
        let target = GameStore(url: saveURL, slot: slot)
        await perform("正在切换存档…") {
            let league = try await target.loadLeague(createIfMissing: false)
            await activate(target, league: league)
        }
        return store === target
    }

    func writeSlot(_ slot: SaveSlotInfo, action: GameStore.SlotWrite) async -> Bool {
        guard !busy else { return false }
        let target = GameStore(url: saveURL, slot: slot.id)
        await perform("正在写入存档…") {
            let league = try await target.writeSlot(action, replacing: slot)
            await activate(target, league: league)
            switch action {
            case .newLeague, .fantasy: showLaunchHome = false
            case .imported: break
            }
        }
        return store === target
    }

    private func activate(_ target: GameStore, league: League) async {
        do { try await target.rememberSlot() }
        catch { message = "存档已载入，但无法记住本次选择。下次启动请手动切换存档位。" }
        store = target
        activeSlot = target.slot
        season = league.season
        archives = league.history
        selectedResult = nil
        liveReplayResult = nil
        summary = nil
        gatedAdvance = nil
        pendingNextSeason = false
        pendingRotation = nil
        showRenewals = false
        showFreeAgency = false
        showDraft = false
        showLottery = false
        renewalGate = nil
        draftGate = nil
        secondRoundGate = nil
        newSeasonGate = false
        incompleteLineupAlert = false
        pendingTradePartnerID = nil
        pendingTradeTargetPlayerID = nil
        teamSection = .overview
        desk = .home
        showFreeAgencyReport = league.season.freeAgencyReport != nil && !league.season.freeAgencyReportPresented
    }

    func updateLeagueRules(difficulty: LeagueDifficulty, salaryCap: Int? = nil) {
        Task {
            do {
                season = try await store.updateLeagueRules(difficulty: difficulty, salaryCap: salaryCap)
            } catch {
                handle(error)
            }
        }
    }

    func updateTeam(_ draft: TeamEditDraft) {
        Task {
            do {
                season = try await store.updateTeam(draft)
            } catch {
                handle(error)
            }
        }
    }

    func resetTeamToDefault(_ teamID: Int) {
        Task {
            do {
                season = try await store.resetTeamToDefault(teamID)
            } catch {
                handle(error)
            }
        }
    }

    func switchUserTeam(to teamID: Int) {
        Task {
            await perform("正在切换执教球队…") {
                season = try await store.switchUserTeam(to: teamID)
            }
        }
    }

    func setInjuriesEnabled(_ enabled: Bool) {
        Task {
            do {
                season = try await store.setInjuriesEnabled(enabled)
            } catch {
                handle(error)
            }
        }
    }

    func setStaminaEnabled(_ enabled: Bool) {
        Task {
            do {
                season = try await store.setStaminaEnabled(enabled)
            } catch {
                handle(error)
            }
        }
    }

    // MARK: - Permanent Player Library & God Mode Roster / Draft Actions

    func saveCustomLibraryPlayer(_ player: LibraryPlayer) async -> Bool {
        do {
            customLibrary = try await store.saveCustomLibraryPlayer(player)
            libraryError = nil
            return true
        } catch {
            handle(error)
            return false
        }
    }

    func deleteCustomLibraryPlayer(_ id: UUID, onSuccess: @escaping () -> Void) {
        Task {
            do {
                customLibrary = try await store.deleteCustomLibraryPlayer(id)
                onSuccess()
            } catch { handle(error) }
        }
    }

    func addLibraryPlayer(_ item: LibraryPlayer, to destination: LibraryDestination, onSuccess: @escaping () -> Void) {
        Task {
            do {
                season = try await store.addLibraryPlayer(item, to: destination)
                onSuccess()
            } catch { handle(error) }
        }
    }

    func replaceDraftClass(with source: DraftClassSource) async throws -> DraftImportPreview {
        let (updated, result) = try await store.replaceDraftClass(with: source)
        season = updated
        return result
    }

    func godMovePlayer(_ playerID: Int, toTeamID targetTeamID: Int, onSuccess: @escaping () -> Void = {}) {
        Task {
            do {
                season = try await store.godMovePlayer(playerID, toTeamID: targetTeamID)
                onSuccess()
            } catch {
                handle(error)
            }
        }
    }

    func removeDraftProspect(_ playerID: Int, onSuccess: @escaping () -> Void = {}) {
        Task {
            do {
                season = try await store.removeDraftProspect(playerID)
                onSuccess()
            } catch {
                handle(error)
            }
        }
    }

    func regenerateDraftClassKeepingCustom(onSuccess: @escaping () -> Void) {
        Task {
            do {
                let (updated, _) = try await store.regenerateDraftClassKeepingCustom()
                season = updated
                onSuccess()
            } catch {
                handle(error)
            }
        }
    }

    func fetchSavePreview() async -> SavePreview? {
        try? await store.currentSavePreview()
    }

    func fetchSaveSnapshots() async -> [SaveSnapshot]? {
        try? await store.listSnapshots()
    }

    func exportSavePayload() async -> (Data, String)? {
        do {
            let data = try await store.exportSaveData()
            let preview = try await store.inspectSaveData(data)
            return (data, preview.defaultFileName)
        } catch {
            handle(error)
            return nil
        }
    }

    func inspectSaveData(_ data: Data) async throws -> SavePreview {
        try await store.inspectSaveData(data)
    }

    @discardableResult
    func createSaveSnapshot(title: String) async -> Bool {
        do {
            _ = try await store.createSnapshot(title: title)
            return true
        } catch {
            handle(error)
            return false
        }
    }

    func loadSaveSnapshot(id: String) async -> String? {
        var code: String?
        await perform("正在恢复快照…") {
            let league = try await store.loadSnapshot(id: id)
            await activate(store, league: league)
            code = league.season.team(league.season.userTeamID)?.code
        }
        return code
    }

    func deleteSaveSnapshot(id: String) async {
        do { try await store.deleteSnapshot(id: id) }
        catch { handle(error) }
    }

    private func perform(_ status: String, _ action: () async throws -> Void) async {
        guard !busy else { return }
        self.status = status
        busy = true
        defer { busy = false }
        do { try await action() }
        catch { handle(error) }
    }

    private func handle(_ error: Error) {
        if let gameError = error as? GameError, gameError == .incompleteLineup {
            incompleteLineupAlert = true
        } else {
            message = error.localizedDescription
        }
    }
}

private struct TabPageScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

@MainActor
struct Dashboard: View {
    @EnvironmentObject private var avatars: AvatarStore
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @State private var debugPlayerDetail: PlayerDetailRequest?
    @State private var debugPlayerEditor: PlayerEditorRequest?
    @State private var debugComparePresented = false
    @State private var debugLeagueEditorPresented = false
    @State private var debugSaveManagerPresented = false
    @State private var debugGrowthPresented = false
    @State private var debugHoFPresented = false
    @State private var debugSettingsPresented = false
    @State private var inspectedDebugPlayerArguments = false
    @State private var tabPageScrollOffset: CGFloat = 0
    @State private var tabPageScrollOrigin: CGFloat?
    @State private var showSummaryFromAlert = false
    @State private var didDismissSummaryAlert = false
    @State private var presentationsIdle = true
    @State private var debugSummaryTeam = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Theme.background.ignoresSafeArea()
                if let season = game.season, let team = season.team(season.userTeamID) {
                    if game.showLaunchHome {
                        LaunchHomeDesk(season: season, team: team) {
                            withAnimation(.easeInOut(duration: 0.28)) {
                                game.showLaunchHome = false
                            }
                        }
                        .environmentObject(game)
                        .transition(.opacity)
                    } else if (game.showCourtside || season.courtside != nil),
                              let fixture = season.nextFixture,
                              let opponent = season.team(fixture.opponent(of: team.id)) {
                        CourtsideDesk(season: season, fixture: fixture, team: team, opponent: opponent, game: game)
                            .id(fixture.id)
                    } else {
                        dashboardPresentedContent(season: season, team: team)
                        .id(game.activeSlot)
                        .onAppear { presentDebugPlayerIfRequested(in: season) }
                        .overlay {
                            if let progress = game.progress {
                                AdvanceProgressOverlay(progress: progress, season: season, team: team, game: game)
                            }
                        }
                        .overlay(alignment: .top) {
                            if game.busy && game.progress == nil {
                                loadingPill.padding(.top, 2).allowsHitTesting(false)
                            }
                        }
                        .transition(.opacity)
                    }
                } else {
                    VStack(spacing: 16) {
                        Image(systemName: "basketball").font(.system(size: 42)).foregroundStyle(Theme.mint)
                        Text("篮球经理 2027").font(.title.bold())
                        if game.busy {
                            loadingPill
                        } else {
                            DeskButton("重新载入", icon: "arrow.clockwise", primary: true) { Task { await game.load() } }
                                .frame(maxWidth: 200)
                        }
                    }
                }
            }
            .overlay(alignment: .top) {
                let rootTop = geometry.frame(in: .global).minY
                let fade = min(1, max(0, tabPageScrollOffset / 18))
                let safeTop = geometry.safeAreaInsets.top
                let overlayHeight = safeTop + 12
                let safeTopStop = safeTop / overlayHeight
                let gradient = LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.85), location: 0),
                        .init(color: .white.opacity(0.6), location: safeTopStop),
                        .init(color: .clear, location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                ZStack {
                    Rectangle()
                        .fill(Theme.background)
                        .mask { gradient }
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .mask { gradient }
                        .opacity(0.5)
                }
                .frame(height: overlayHeight)
                .offset(y: -rootTop)
                .opacity(fade)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .onChange(of: game.desk) { _ in
            tabPageScrollOffset = 0
            tabPageScrollOrigin = nil
        }
        .onChange(of: game.showCourtside) { _ in tabPageScrollOffset = 0 }
        .onChange(of: game.teamSection) { _ in
            tabPageScrollOffset = 0
            tabPageScrollOrigin = nil
        }
        .task {
            await game.load()
            #if DEBUG
            let arguments = ProcessInfo.processInfo.arguments
            if let sceneIndex = arguments.firstIndex(of: "-debugPostseasonScene"),
               arguments.indices.contains(sceneIndex + 1),
               let preview = await game.loadPostseasonPreview(arguments[sceneIndex + 1]) {
                game.desk = arguments.contains("-debugPostseasonHome") ? .home : .league
                updateThemeTeam()
                let userTeamBox = preview.userPostseasonResults
                    .flatMap({ [$0.home, $0.away] })
                    .first(where: { $0.teamID == preview.userTeamID })
                let userPlayerID = userTeamBox?.players.first(where: { $0.minutes > 0 })?.playerID
                let playerID = userPlayerID ?? preview.postseasonResults
                    .flatMap({ [$0.home, $0.away] })
                    .flatMap(\.players)
                    .first(where: { $0.minutes > 0 })?.playerID
                if arguments.contains("-debugPostseasonPlayer"), let playerID {
                    debugPlayerDetail = PlayerDetailRequest(playerID: playerID, initialTab: 1)
                    inspectedDebugPlayerArguments = true
                }
                return
            }
            if let sceneIndex = arguments.firstIndex(of: "-debugAwardsScene"),
               arguments.indices.contains(sceneIndex + 1) {
                let scene = arguments[sceneIndex + 1]
                if let preview = await game.loadAwardsPreview(scene) {
                    switch scene {
                    case "live":
                        game.desk = .league
                        game.openLeagueAwards = true
                    case "history":
                        game.desk = .league
                        game.openLeagueHistory = true
                    case "summary", "team":
                        didDismissSummaryAlert = true
                        debugSummaryTeam = scene == "team"
                        showSummaryFromAlert = true
                    case "honors":
                        if let playerID = preview.awards?.mvp?.playerID {
                            debugPlayerDetail = PlayerDetailRequest(playerID: playerID, initialTab: 3)
                        }
                    default:
                        break
                    }
                    return
                }
            }
            #endif
            updateThemeTeam()
        }
        .onReceive(game.$season) {
            assets.bindSeason($0)
            avatars.bindSeason($0, slot: game.activeSlot)
        }
        .onChange(of: game.season?.leagueCalendar.startYear) { _ in
            didDismissSummaryAlert = false
        }
        .onChange(of: game.season?.avatarNamespace) { _ in
            didDismissSummaryAlert = false
            updateThemeTeam()
        }
        .onChange(of: game.season?.userTeamID) { _ in updateThemeTeam() }
        .onChange(of: hasBlockingPresentation) { blocking in
            if blocking {
                presentationsIdle = false
            } else {
                Task {
                    try? await Task.sleep(nanoseconds: 650_000_000)
                    presentationsIdle = !hasBlockingPresentation
                }
            }
        }
        .alert(
            shouldShowSummaryAlert
                ? seasonSummaryAlertTitle
                : (game.renewalGate != nil
                    ? "续约截止 · 自由市场"
                    : (game.secondRoundGate != nil
                        ? "次轮新秀 · 签约决定"
                        : (game.draftGate != nil
                            ? "选秀大会 · 第 \(game.draftGate?.overallPosition ?? 0) 顺位"
                            : (game.newSeasonGate
                                ? "阵容人数不足"
                                : (game.incompleteLineupAlert ? "首发阵容未完成" : "经理办公室"))))),
            isPresented: Binding(
            get: {
                shouldShowSummaryAlert || game.renewalGate != nil || game.secondRoundGate != nil || game.draftGate != nil
                    || game.newSeasonGate || (game.message != nil && !game.showDraftTrade) || game.incompleteLineupAlert
            },
            set: {
                if !$0 {
                    if shouldShowSummaryAlert {
                        didDismissSummaryAlert = true
                    } else if game.newSeasonGate {
                        game.cancelStartNextSeason()
                    } else if game.renewalGate == nil && game.secondRoundGate == nil {
                        game.message = nil
                        game.incompleteLineupAlert = false
                    }
                }
            }
        )) {
            if shouldShowSummaryAlert {
                Button("稍后", role: .cancel) { dismissSeasonSummaryAlert() }
                Button("查看总结") {
                    dismissSeasonSummaryAlert()
                    showSummaryFromAlert = true
                }
            } else if game.renewalGate != nil {
                Button("取消", role: .cancel) { game.dismissRenewalGate() }
                Button("继续推进") { Task { await game.continueRenewalAdvance() } }
                Button("前往续约") {
                    game.dismissRenewalGate()
                    game.showRenewals = true
                }
            } else if game.secondRoundGate != nil {
                Button("稍后决定", role: .cancel) { game.dismissSecondRoundGate() }
                Button("继续并进入自由市场", role: .destructive) {
                    Task { await game.continueSecondRoundAdvance() }
                }
            } else if game.draftGate != nil {
                Button("取消", role: .cancel) { game.dismissDraftGate() }
                Button("亲自选") {
                    game.dismissDraftGate()
                    game.showDraft = true
                }
                Button("代我选") { Task { await game.resolveDraftGate(pass: false) } }
                Button("放弃这个签", role: .destructive) { Task { await game.resolveDraftGate(pass: true) } }
            } else if game.newSeasonGate {
                Button("取消", role: .cancel) { game.cancelStartNextSeason() }
                Button("继续") { Task { await game.confirmStartNextSeason() } }
            } else if game.incompleteLineupAlert {
                Button("自动排阵") { Task { await game.autoRotation() } }
                Button("去排阵") {
                    game.incompleteLineupAlert = false
                    game.desk = .team
                    game.teamSection = .lineup
                }
                Button("取消", role: .cancel) { game.incompleteLineupAlert = false }
            } else {
                Button("确定", role: .cancel) { game.message = nil }
            }
        } message: {
            Text(globalAlertMessage)
        }
        .sheet(item: $game.summary) { summary in
            if let season = game.season, let team = season.team(season.userTeamID) {
                AdvanceSummarySheet(summary: summary, season: season, team: team, game: game)
                    .environmentObject(themeStore)
            }
        }
        .sheet(item: $game.selectedResult) { result in
            if let season = game.season, let team = season.team(season.userTeamID) {
                ResultSheet(result: result, season: season, team: team)
                    .environmentObject(themeStore)
                    .environmentObject(game)
            }
        }
        .fullScreenCover(item: $game.liveReplayResult) { result in
            if let season = game.season, let team = season.team(season.userTeamID) {
                let args = ProcessInfo.processInfo.arguments
                let isDebug = args.contains("-debugLiveReplay")
                    || args.contains("-debugLiveReplayStats")
                    || args.contains("-debugLiveReplayHighlight")
                LiveReplaySheet(
                    season: season,
                    team: team,
                    result: result,
                    startLive: !isDebug,
                    initialProgress: isDebug ? 0.88 : nil,
                    initialShowStats: args.contains("-debugLiveReplayStats"),
                    initialHighlightOnly: args.contains("-debugLiveReplayHighlight"),
                    onOpenFullResult: { finished in
                        game.selectedResult = finished
                    }
                )
                .environmentObject(themeStore)
                .environmentObject(game)
            }
        }
        .fullScreenCover(isPresented: $debugComparePresented) {
            if let season = game.season, let team = season.team(season.userTeamID) {
                let args = ProcessInfo.processInfo.arguments
                let leftID = season.roster(team.id).sorted { $0.rating > $1.rating }.first?.id
                let rightID = season.players.first(where: { $0.name.contains("谢伊") })?.id
                    ?? season.players.filter { !$0.retired && $0.teamID != team.id }.sorted { $0.rating > $1.rating }.first?.id
                PlayerCompareDesk(
                    season: season,
                    team: team,
                    archives: game.archives,
                    isModal: true,
                    initialLeftID: leftID,
                    initialRightID: rightID,
                    initialTab: args.contains("-debugPlayerCompareStats") ? 1 : 0,
                    openPickerOnAppear: args.contains("-debugPlayerComparePicker")
                )
                .environmentObject(themeStore)
                .environmentObject(game)
            }
        }
        .fullScreenCover(isPresented: $debugLeagueEditorPresented) {
            if let season = game.season, let team = season.team(season.userTeamID) {
                let args = ProcessInfo.processInfo.arguments
                let editTeamID: Int? = if args.contains("-debugTeamRosterEdit") {
                    team.id
                } else if args.contains("-debugEditTeam") {
                    season.teams.first(where: { $0.code == "OKC" })?.id ?? season.teams.first(where: { $0.id != team.id })?.id
                } else {
                    nil
                }
                let tabIdx: Int = if args.contains("-debugPlayerLibrary") {
                    1
                } else if args.contains("-debugDraftEditor") {
                    2
                } else if args.contains("-debugLeaguePayroll") {
                    3
                } else {
                    0
                }
                if args.contains("-debugNewCareer") || args.contains("-debugNewCareer1996") || args.contains("-debugEraPicker") {
                    NewCareerDesk(season: season)
                } else {
                    LeagueEditorDesk(
                        season: season,
                        team: team,
                        isModal: true,
                        initialTab: tabIdx,
                        initialEditTeamID: editTeamID
                    )
                    .environmentObject(themeStore)
                    .environmentObject(game)
                }
            }
        }
        .draftTradeCover(game: game, fromDraft: false)
        .fullScreenCover(isPresented: $debugSaveManagerPresented) {
            if let season = game.season, let team = season.team(season.userTeamID) {
                let args = ProcessInfo.processInfo.arguments
                SaveManagerDesk(
                    season: season,
                    team: team,
                    isModal: true,
                    debugShowImportPreview: args.contains("-debugImportPreview")
                )
                .environmentObject(themeStore)
                .environmentObject(game)
            }
        }
        .fullScreenCover(isPresented: $debugGrowthPresented) {
            if let season = game.season, let team = season.team(season.userTeamID) {
                GrowthHistoryDesk(season: season, team: team, isModal: true)
                    .environmentObject(themeStore)
                    .environmentObject(game)
            }
        }
        .fullScreenCover(isPresented: $debugHoFPresented) {
            if let season = game.season, let team = season.team(season.userTeamID) {
                HallOfFameHistoryDesk(season: season, archives: game.archives, team: team, isModal: true)
                    .environmentObject(themeStore)
                    .environmentObject(game)
            }
        }
        .fullScreenCover(isPresented: $debugSettingsPresented) {
            if let season = game.season, let team = season.team(season.userTeamID) {
                NavigationStack {
                    SettingsDesk(season: season, team: team, isModal: true)
                }
                .environmentObject(themeStore)
                .environmentObject(game)
            }
        }
        .environmentObject(game)
        .navigationDestination(isPresented: $showSummaryFromAlert) {
            if let season = game.season, let team = season.team(season.userTeamID) {
                SeasonSummaryDesk(
                    season: season,
                    archives: game.archives,
                    team: team,
                    initialTeam: debugSummaryTeam
                )
                    .environmentObject(game)
                    .deskNavigationBar()
            }
        }
    }

    @ViewBuilder
    private func dashboardContent(season: Season, team: Team) -> some View {
        if game.desk == .team && game.teamSection == .lineup {
            TeamDesk(season: season, team: team, game: game)
                .deskColumn()
                .padding(.top, 5)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            tabPageScrollView(season: season, team: team)
        }
    }

    private func dashboardPresentedContent(season: Season, team: Team) -> some View {
        dashboardSheetContent(season: season, team: team)
            .fullScreenCover(isPresented: $game.showRenewals) {
                RenewalDesk(team: team)
                    .environmentObject(game)
                    .environmentObject(themeStore)
                    .environmentObject(assets)
            }
            .fullScreenCover(isPresented: $game.showDraft) {
                DraftDesk(season: season, team: team)
                    .environmentObject(themeStore)
                    .environmentObject(assets)
            }
            .fullScreenCover(isPresented: $game.showLottery) {
                LotteryDesk(initialSeason: season, team: team)
                    .environmentObject(game)
                    .environmentObject(themeStore)
                    .environmentObject(assets)
            }
            .fullScreenCover(isPresented: $game.showFreeAgency) {
                FreeAgencyDesk(initialSeason: season, team: team)
                    .environmentObject(game)
                    .environmentObject(themeStore)
                    .environmentObject(assets)
            }
            .fullScreenCover(isPresented: $game.showFreeAgencyReport) {
                FreeAgencyDesk(initialSeason: season, team: team, showsReport: true)
                    .environmentObject(game)
                    .environmentObject(themeStore)
                    .environmentObject(assets)
            }
    }

    private func dashboardSheetContent(season: Season, team: Team) -> some View {
        dashboardContent(season: season, team: team)
            .safeAreaInset(edge: .bottom, spacing: 0) { tabBar }
            .fullScreenCover(item: $debugPlayerDetail) { request in
                PlayerDetailSheet(
                    playerID: request.playerID,
                    season: season,
                    team: team,
                    initialTab: request.initialTab
                )
                .environmentObject(themeStore)
                .environmentObject(assets)
            }
            .fullScreenCover(item: $debugPlayerEditor) { request in
                playerEditorContent(request: request, season: season, team: team)
            }
    }

    @ViewBuilder
    private func playerEditorContent(request: PlayerEditorRequest, season: Season, team: Team) -> some View {
        if let player = season.players.first(where: { $0.id == request.playerID }) {
            PlayerEditorView(player: player, season: season, team: team, scene: request.scene)
                .environmentObject(game)
                .environmentObject(themeStore)
                .environmentObject(assets)
        }
    }

    private var shouldShowSummaryAlert: Bool {
        guard game.desk == .home, let season = game.season,
              season.summary != nil, !season.summaryPromptDismissed else { return false }
        return !didDismissSummaryAlert && presentationsIdle && !hasBlockingPresentation
    }

    /// An alert requested while a sheet is up is dropped, so the season-end prompt waits for them to close.
    private var hasBlockingPresentation: Bool {
        game.busy || game.summary != nil || game.selectedResult != nil || game.liveReplayResult != nil
            || game.showDraft || game.showDraftTrade
    }

    private var globalAlertMessage: String {
        if shouldShowSummaryAlert {
            if let report = game.season?.seasonTransitionReport {
                var retirementLine = "全联盟 \(report.retirees.count) 名球员退役"
                if !report.hallOfFame.isEmpty {
                    retirementLine += " · \(report.hallOfFame.count) 入选名人堂"
                }
                let gains = report.userTeamRatingChanges.filter { $0.delta > 0 }.count
                let losses = report.userTeamRatingChanges.filter { $0.delta < 0 }.count
                var lines = [
                    retirementLine,
                    "你的球队 \(gains) 人综评上升，\(losses) 人下降"
                ]
                if report.userCoachRetired {
                    lines.append("你的主教练已退休，请在自由市场手动聘任。")
                }
                return lines.joined(separator: "\n")
            }
            return "本赛季奖项、总决赛和球队数据已保存。"
        }
        if let gate = game.renewalGate {
            let entries = gate.entries.map { "\($0.name) · \($0.status)" }.joined(separator: "\n")
            return "仍有到期资产未续约；继续推进至自由市场将按规则释放：\n\(entries)"
        }
        if let gate = game.secondRoundGate {
            return "\(gate.count) 名次轮新秀未决定，继续将进入自由市场。"
        }
        if let gate = game.draftGate {
            return "轮到你的第 \(gate.overallPosition) 顺位。亲自选将进入选秀大会，代选或放弃这个签后会继续推进。"
        }
        if game.newSeasonGate {
            return "你的阵容少于 13 人。仍要继续推进并开始新赛季吗？"
        }
        if game.incompleteLineupAlert {
            return "首发不满 5 人时不能推进日期。可以自动排阵，或前往阵容页指定球员。"
        }
        return game.message ?? ""
    }

    private var seasonSummaryAlertTitle: String {
        guard let season = game.season, let summary = season.summary else { return "赛季结束" }
        let champion = season.team(summary.championID)?.name ?? "总冠军"
        let opponent = season.team(summary.runnerUpID)?.name ?? "对手"
        return "🏆 \(seasonYearLabel(season)) 赛季结束 · \(champion) \(summary.championWins)–\(summary.runnerUpWins) \(opponent) 夺冠"
    }

    private func dismissSeasonSummaryAlert() {
        didDismissSummaryAlert = true
        Task { await game.dismissSeasonSummaryPrompt() }
    }

    @ViewBuilder
    private func tabPageScrollView(season: Season, team: Team) -> some View {
        let scrollView = ScrollView {
            Group {
                switch game.desk {
                case .home: ScheduleDesk(season: season, team: team, game: game)
                case .team: TeamDesk(season: season, team: team, game: game)
                case .league: LeagueDesk(season: season, team: team, archives: game.archives, game: game)
                case .trade: TradeDesk(initialSeason: season, team: team, game: game)
                case .more: MoreDesk(season: season, archives: game.archives, team: team, teams: season.teams)
                }
            }
            .deskColumn()
            .padding(.top, 5)
            .padding(.bottom, 12)
            .background {
                GeometryReader { scrollGeometry in
                    Color.clear.preference(
                        key: TabPageScrollOffsetKey.self,
                        value: scrollGeometry.frame(in: .global).minY + 1
                    )
                }
            }
        }
        .scrollIndicators(.hidden)

        if #available(iOS 18.0, *) {
            scrollView.onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.y
            } action: { _, offset in
                tabPageScrollOffset = max(0, offset)
            }
        } else {
            scrollView.onPreferenceChange(TabPageScrollOffsetKey.self) { offset in
                if tabPageScrollOrigin == nil {
                    tabPageScrollOrigin = offset
                }
                tabPageScrollOffset = max(0, (tabPageScrollOrigin ?? offset) - offset)
            }
        }
    }

    private var loadingPill: some View {
        HStack(spacing: 9) {
            ProgressView().tint(Theme.mint)
            Text(game.status).font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 15).padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .accessibilityElement(children: .combine)
    }

    private var tabBar: some View {
        let revision = themeStore.revision
        return HStack(spacing: 0) {
            ForEach(Desk.allCases, id: \.self) { item in
                Button {
                    game.desk = item
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.icon)
                            .font(.system(size: 17, weight: .medium))
                            .frame(width: 40, height: 27)
                            .background(game.desk == item ? Theme.active : .clear, in: RoundedRectangle(cornerRadius: 10))
                        Text(item.rawValue).font(.system(size: 10, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .contentShape(Rectangle())
                    .foregroundStyle(game.desk == item ? Theme.mint : Theme.muted)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(game.desk == item ? .isSelected : [])
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Theme.tab)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
        .accessibilityIdentifier("tabbar-\(revision)")
    }

    private func updateThemeTeam() {
        guard let season = game.season, let team = season.team(season.userTeamID) else { return }
        themeStore.setTeamCode(team.code)
    }

    private func presentDebugPlayerIfRequested(in season: Season) {
        #if DEBUG
        guard !inspectedDebugPlayerArguments else { return }
        inspectedDebugPlayerArguments = true
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-debugPostseasonScene") { return }
        if let lineupIndex = arguments.firstIndex(of: "-debugLineupScene"),
           arguments.indices.contains(lineupIndex + 1) {
            game.desk = .team
            game.teamSection = .lineup
        }
        if arguments.contains("-debugLeagueLeaders") {
            game.desk = .league
            game.openLeagueLeaders = true
        }
        if arguments.contains("-debugPlayers") || arguments.contains("-debugPlayersFilter") {
            game.desk = .league
            game.openLeaguePlayers = true
        }
        if arguments.contains("-debugCoaches") || arguments.contains("-debugCoachesFilter") || arguments.contains("-debugCoachesDetail") {
            game.desk = .league
            game.openLeagueCoaches = true
        }
        if arguments.contains("-debugWatchlist") {
            if season.watchlist.isEmpty {
                var seedIDs: [Int] = []
                if let p = season.players.first(where: { !$0.retired && $0.teamID != 0 && $0.teamID != season.userTeamID && $0.contractYears <= 1 && $0.rating >= 85 }) {
                    seedIDs.append(p.id)
                }
                if let p = season.players.first(where: { !$0.retired && $0.teamID != 0 && $0.teamID != season.userTeamID && $0.rating >= 90 && !seedIDs.contains($0.id) }) {
                    seedIDs.append(p.id)
                }
                if let p = season.players.first(where: { !$0.retired && $0.teamID == 0 && !seedIDs.contains($0.id) }) {
                    seedIDs.append(p.id)
                }
                if let p = season.players.first(where: { !$0.retired && $0.injuryState > 0 && !seedIDs.contains($0.id) }) {
                    seedIDs.append(p.id)
                }
                Task {
                    for pid in seedIDs {
                        await game.toggleWatchlist(pid)
                    }
                }
            }
            game.desk = .more
            game.openWatchlist = true
        }
        if arguments.contains("-debugDraftPreview")
            || arguments.contains("-debugDraftPreviewFilter")
            || arguments.contains("-debugDraftPreviewMock") {
            game.desk = .more
            game.openDraftPreview = true
        }
        if arguments.contains("-debugLiveReplay")
            || arguments.contains("-debugLiveReplayStats")
            || arguments.contains("-debugLiveReplayHighlight") {
            if let existing = game.season?.results.last(where: { !$0.playByPlay.isEmpty }) {
                game.liveReplayResult = existing
            } else if let next = game.season?.nextFixture {
                Task { await game.watchLive(through: next.day) }
            }
        }
        if arguments.contains("-debugPlayerCareer"), let season = game.season {
            if let star = season.roster(season.userTeamID).sorted(by: { $0.rating > $1.rating }).first {
                if game.archives.isEmpty {
                    let y = season.leagueCalendar.startYear
                    let a1 = SeasonArchive(
                        startYear: y - 2,
                        userTeamID: season.userTeamID,
                        records: [],
                        salaryCap: season.salaryCap,
                        injuryLog: [],
                        champion: nil,
                        playerLines: [SeasonPlayerLine(
                            playerID: star.id,
                            teamID: star.teamID,
                            totals: PlayerSeasonTotals(
                                games: 78, starts: 78, minutes: 2680, points: 2090,
                                insideMade: 410, insideAttempted: 760,
                                midMade: 170, midAttempted: 380,
                                threeMade: 175, threeAttempted: 460,
                                freeThrowsMade: 390, freeThrowsAttempted: 470,
                                offensiveRebounds: 95, defensiveRebounds: 381,
                                assists: 343, steals: 94, blocks: 47, turnovers: 195, fouls: 176
                            ),
                            highs: PlayerSingleGameHighs(points: 46, rebounds: 14, assists: 11, steals: 4, blocks: 3, threeMade: 6)
                        )]
                    )
                    let a2 = SeasonArchive(
                        startYear: y - 1,
                        userTeamID: season.userTeamID,
                        records: [],
                        salaryCap: season.salaryCap,
                        injuryLog: [],
                        champion: star.teamID,
                        playerLines: [SeasonPlayerLine(
                            playerID: star.id,
                            teamID: star.teamID,
                            totals: PlayerSeasonTotals(
                                games: 82, starts: 82, minutes: 2860, points: 2329,
                                insideMade: 452, insideAttempted: 820,
                                midMade: 196, midAttempted: 410,
                                threeMade: 195, threeAttempted: 495,
                                freeThrowsMade: 440, freeThrowsAttempted: 520,
                                offensiveRebounds: 108, defensiveRebounds: 433,
                                assists: 418, steals: 106, blocks: 52, turnovers: 205, fouls: 184
                            ),
                            highs: PlayerSingleGameHighs(points: 52, rebounds: 15, assists: 12, steals: 5, blocks: 4, threeMade: 7)
                        )]
                    )
                    game.setDebugArchives([a1, a2])
                }
                debugPlayerDetail = PlayerDetailRequest(playerID: star.id, initialTab: 2)
            }
        }
        if arguments.contains("-debugPlayerCompare")
            || arguments.contains("-debugPlayerCompareStats")
            || arguments.contains("-debugPlayerComparePicker") {
            debugComparePresented = true
        }
        if arguments.contains("-debugNewCareer")
            || arguments.contains("-debugNewCareer1996")
            || arguments.contains("-debugEraPicker")
            || arguments.contains("-debugLeagueEditor")
            || arguments.contains("-debugLeaguePayroll")
            || arguments.contains("-debugPlayerLibrary")
            || arguments.contains("-debugDraftEditor")
            || arguments.contains("-debugEditTeam")
            || arguments.contains("-debugTeamRosterEdit") {
            debugLeagueEditorPresented = true
        }
        if arguments.contains("-debugSaveManager")
            || arguments.contains("-debugImportPreview") {
            Task {
                if (await game.fetchSaveSnapshots())?.isEmpty == true {
                    await game.createSaveSnapshot(title: "交易截止日前备份")
                    await game.createSaveSnapshot(title: "全明星周末留档")
                }
                debugSaveManagerPresented = true
            }
        }
        if arguments.contains("-debugMore") {
            game.desk = .more
        }
        if arguments.contains("-debugGrowth") {
            debugGrowthPresented = true
        }
        if arguments.contains("-debugHallOfFame") {
            debugHoFPresented = true
        }
        if arguments.contains("-debugSettings") {
            debugSettingsPresented = true
        }
        if let sectionIndex = arguments.firstIndex(of: "-debugTeamSection"),
           arguments.indices.contains(sectionIndex + 1) {
            game.desk = .team
            switch arguments[sectionIndex + 1] {
            case "coach": game.teamSection = .coach
            case "stats": game.teamSection = .stats
            case "finances": game.teamSection = .finances
            case "info": game.teamSection = .info
            default: break
            }
        }
        if let editorIndex = arguments.firstIndex(of: "-debugPlayerEditor"),
           arguments.indices.contains(editorIndex + 1),
           let playerID = Int(arguments[editorIndex + 1]),
           season.players.contains(where: { $0.id == playerID }) {
            let rawScene = arguments.firstIndex(of: "-debugEditorScene").flatMap {
                arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil
            } ?? "basic"
            debugPlayerEditor = PlayerEditorRequest(
                playerID: playerID,
                scene: PlayerEditorScene(rawValue: rawScene) ?? .basic
            )
            return
        }
        guard let detailIndex = arguments.firstIndex(of: "-debugPlayerDetail"),
              arguments.indices.contains(detailIndex + 1),
              let playerID = Int(arguments[detailIndex + 1]),
              season.players.contains(where: { $0.id == playerID }) else { return }
        let tabIndex = arguments.firstIndex(of: "-debugPlayerTab").flatMap { index in
            arguments.indices.contains(index + 1) ? Int(arguments[index + 1]) : nil
        } ?? 0
        debugPlayerDetail = PlayerDetailRequest(playerID: playerID, initialTab: tabIndex)
        #endif
    }
}

private struct AdvanceProgressOverlay: View {
    let progress: AdvanceProgress
    let season: Season
    let team: Team
    @ObservedObject var game: GameController

    private var percent: Int {
        guard progress.total > 0 else { return 0 }
        return progress.completed * 100 / progress.total
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.58).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 10) {
                Text(progress.startDay >= season.leagueCalendar.renewalsDay ? "OFFSEASON / 休赛期推进中" : "SIMULATING / 模拟中")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(Theme.mint)
                Text(seasonDateLabel(progress.date))
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text("目标：\(progress.targetLabel) \(seasonDateLabel(day: progress.targetDay, in: season, includeWeekday: false))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
                ProgressView(value: Double(progress.completed), total: Double(max(1, progress.total)))
                    .tint(Theme.mint)
                    .padding(.top, 3)
                HStack {
                    Text("第 \(progress.completed) / \(progress.total) 天")
                    Spacer()
                    Text("\(percent)%")
                }
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.muted)
                if progress.startDay < season.leagueCalendar.renewalsDay {
                    HStack(spacing: 8) {
                        progressStat(title: "本段战绩", value: "\(progress.wins) 胜 \(progress.losses) 负")
                        progressStat(title: team.conference == .east ? "东部排名" : "西部排名",
                                     value: "第 \(progress.rank)")
                    }
                }
                Button {
                    game.cancelAdvance()
                } label: {
                    Text(progress.cancelling ? "正在停下…" : "取消（处理完当天后停下）")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 13))
                        .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.line) }
                }
                .buttonStyle(.plain)
                .disabled(progress.cancelling)
                .padding(.top, 3)
            }
            .padding(20)
            .background(Theme.sub, in: RoundedRectangle(cornerRadius: 22))
            .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.line) }
            .padding(.horizontal, 24)
        }
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    private func progressStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted)
            Text(value).font(.system(size: 18, weight: .bold)).monospacedDigit().foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
        .padding(.horizontal, 11)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line) }
    }
}
