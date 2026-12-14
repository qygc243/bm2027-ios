import BMCore
import SwiftUI
import UniformTypeIdentifiers

struct SaveArchiveDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .data] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct PendingSaveImport: Identifiable {
    let id = UUID()
    let fileName: String
    let data: Data
    let preview: SavePreview
}

@MainActor
private struct SaveSlotCards: View {
    @EnvironmentObject private var game: GameController
    let slots: [SaveSlotInfo]
    let selection: SaveSlot?
    let choosingDestination: Bool
    let onTap: (SaveSlotInfo) -> Void

    var body: some View {
        VStack(spacing: 8) {
            if slots.isEmpty {
                ProgressView("正在读取存档位…").frame(maxWidth: .infinity, minHeight: 170)
            }
            ForEach(slots) { slot in
                let selected = selection == slot.id
                let active = game.activeSlot == slot.id
                Button { onTap(slot) } label: {
                    HStack(spacing: 12) {
                        Text(String(format: "%02d", slot.id.rawValue))
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(selected ? Theme.onAccent : Theme.muted)
                            .frame(width: 38, height: 38)
                            .background(selected ? Theme.mint : Theme.chip, in: RoundedRectangle(cornerRadius: 11))
                        VStack(alignment: .leading, spacing: 4) {
                            switch slot.state {
                            case .occupied(let p):
                                HStack(spacing: 6) {
                                    Text("\(p.teamCity) \(p.teamName)")
                                    if active {
                                        Text("当前").font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(Theme.mint)
                                    }
                                }
                                Text("\(p.seasonLabel) · \(p.phaseTitle) · \(p.wins)胜\(p.losses)负")
                                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.muted)
                            case .empty:
                                Text("空存档位").foregroundStyle(selected ? Theme.mint : Theme.muted)
                            case .unreadable:
                                Text("无法读取 · 已保护原档").foregroundStyle(Theme.loss)
                            }
                        }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        Spacer(minLength: 2)
                        Image(systemName: icon(slot, selected: selected))
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(selected ? Theme.mint : Theme.muted)
                    }
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(selected ? Theme.active : Theme.panel, in: RoundedRectangle(cornerRadius: 15))
                    .overlay {
                        RoundedRectangle(cornerRadius: 15)
                            .strokeBorder(selected ? Theme.mint.opacity(0.48) : Theme.line,
                                          style: StrokeStyle(lineWidth: 1, dash: slot.state == .empty && !selected ? [5, 4] : []))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("save-slot-\(slot.id.rawValue)")
                .disabled(game.busy || slot.state == .unreadable)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityHint(!choosingDestination && active ? "返回当前生涯" : "")
            }
        }
    }

    private func icon(_ slot: SaveSlotInfo, selected: Bool) -> String {
        if slot.state == .unreadable { return "lock" }
        if selected { return "checkmark.circle.fill" }
        if choosingDestination { return "circle" }
        return slot.state == .empty ? "plus" : "arrow.right"
    }
}

@MainActor
struct SaveDestinationSheet: View {
    let title: String
    let action: GameStore.SlotWrite
    var preferred: SaveSlot? = nil
    let onSuccess: () -> Void
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss
    @State private var slots: [SaveSlotInfo] = []
    @State private var selection: SaveSlotInfo?
    @State private var confirm = false
    @State private var failed = false

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("选择存档位").font(.system(size: 20, weight: .heavy)).foregroundStyle(Theme.ink)
                    Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.muted)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink).frame(width: 34, height: 34)
                        .background(Theme.chip, in: Circle())
                }
            }
            SaveSlotCards(slots: slots, selection: selection?.id, choosingDestination: true) {
                selection = $0
            }
            Text(selection?.preview == nil ? "每个存档位独立保存进度和快照。" : "覆盖前自动备份，最多保留最近 5 个快照。")
                .font(.system(size: 12)).foregroundStyle(Theme.muted)
            Button {
                if selection?.preview != nil { confirm = true } else { save() }
            } label: {
                Text(game.busy ? "正在保存…" : buttonTitle)
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(Theme.mint, in: RoundedRectangle(cornerRadius: 14))
            }
            .disabled(selection == nil)
            .opacity(selection == nil ? 0.45 : 1)
            .accessibilityIdentifier("confirm-slot")
        }
        .disabled(game.busy)
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .presentationDetents([.height(430), .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(game.busy)
        .task {
            slots = await game.saveSlots()
            let empty = slots.filter { $0.state == .empty }
            selection = empty.first { $0.id == preferred } ?? empty.first
        }
        .alert("覆盖存档 \(selection?.id.rawValue ?? 0)？", isPresented: $confirm) {
            Button("取消", role: .cancel) {}
            Button("备份并覆盖", role: .destructive) { save() }
        } message: {
            if let p = selection?.preview {
                Text("将替换\(p.seasonLabel) 的\(p.teamName)生涯。若快照已满，最早的快照会被移除。其他存档位不受影响。")
            }
        }
        .alert("存档未写入", isPresented: $failed) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("请检查可用空间和原档备份状态，再重新选择存档位。")
        }
    }

    private var buttonTitle: String {
        guard let selection else { return "请选择存档位" }
        if selection.preview != nil { return "覆盖存档 \(selection.id.rawValue)…" }
        if case .imported = action { return "导入到 \(selection.id.rawValue) 号位" }
        return "存入 \(selection.id.rawValue) 号位并开始执教"
    }

    private func save() {
        guard let selection else { return }
        Task {
            if await game.writeSlot(selection, action: action) {
                dismiss()
                onSuccess()
            } else {
                failed = true
            }
        }
    }
}

@MainActor
struct SaveManagerDesk: View {
    let season: Season
    let team: Team
    let isModal: Bool
    let debugShowImportPreview: Bool

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @EnvironmentObject private var game: GameController
    @Environment(\.dismiss) private var dismiss

    @State private var currentPreview: SavePreview?
    @State private var slots: [SaveSlotInfo] = []
    @State private var newSlot: SaveSlot?
    @State private var snapshotReadFailed = false
    @State private var snapshots: [SaveSnapshot] = []
    @State private var exportDoc: SaveArchiveDocument?
    @State private var exportFileName = "BM2027.bm2027"
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingImport: PendingSaveImport?
    @State private var showNewSnapAlert = false
    @State private var newSnapTitle = ""
    @State private var confirmLoadSnap: SaveSnapshot?
    @State private var toastText: String?

    init(
        season: Season,
        team: Team,
        isModal: Bool = false,
        debugShowImportPreview: Bool = false
    ) {
        self.season = season
        self.team = team
        self.isModal = isModal
        self.debugShowImportPreview = debugShowImportPreview
    }

    private var activeSeason: Season { game.season ?? season }
    private var activeTeam: Team { activeSeason.team(activeSeason.userTeamID) ?? team }

    var body: some View {
        let _ = themeStore.revision
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                if isModal { modalTopBar }
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        if let toast = toastText {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Theme.mint)
                                Text(toast)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Theme.ink)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(Theme.active, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.mint.opacity(0.3), lineWidth: 1))
                        }

                        HStack {
                            Text("生涯存档").font(.system(size: 16, weight: .heavy)).foregroundStyle(Theme.ink)
                            Spacer()
                            Text("点选切换 · 空位新建").font(.system(size: 11)).foregroundStyle(Theme.muted)
                        }
                        SaveSlotCards(slots: slots, selection: game.activeSlot, choosingDestination: false) { slot in
                            if slot.id == game.activeSlot {
                                dismiss()
                            } else if slot.state == .empty {
                                newSlot = slot.id
                            } else {
                                Task {
                                    guard await game.switchSlot(to: slot.id) else {
                                        showToast("未能切换，已保留原存档")
                                        return
                                    }
                                    dismiss()
                                }
                            }
                        }
                        currentSaveHero
                        fileIOCard
                        snapshotsCard
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
                    .padding(.bottom, 28)
                }
            }
        }
        .navigationTitle(isModal ? "" : "存档管理")
        .disabled(game.busy)
        .fullScreenCover(item: $newSlot) { slot in
            NewCareerDesk(season: activeSeason, preferredSlot: slot)
        }
        .task {
            await reloadData()
            #if DEBUG
            if debugShowImportPreview, pendingImport == nil {
                if let okc = activeSeason.teams.first(where: { $0.code == "OKC" }) {
                    var sample = activeSeason
                    try? sample.switchUserTeam(to: okc.id)
                    sample.setDifficulty(.manager)
                    sample.setSalaryCap(162_000_000)
                    let league = League(season: sample, history: game.archives)
                    let preview = SavePreview(version: 5, league: league, byteCount: 1_887_436)
                    pendingImport = PendingSaveImport(
                        fileName: "BM2027_OKC_\(preview.seasonLabel).bm2027",
                        data: Data(),
                        preview: preview
                    )
                }
            }
            #endif
        }
        .fileExporter(
            isPresented: $showExporter,
            document: exportDoc ?? SaveArchiveDocument(),
            contentType: .json,
            defaultFilename: exportFileName
        ) { result in
            switch result {
            case .success:
                showToast("已导出存档 \(exportFileName)")
            case .failure(let error):
                showToast("导出失败：\(error.localizedDescription)")
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json, .data],
            allowsMultipleSelection: false
        ) { result in
            Task {
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let data = try Data(contentsOf: url)
                        let preview = try await game.inspectSaveData(data)
                        pendingImport = PendingSaveImport(
                            fileName: url.lastPathComponent,
                            data: data,
                            preview: preview
                        )
                    } catch {
                        showToast("无法识别该存档文件，请确认是有效的 BM2027 整档")
                    }
                case .failure(let error):
                    showToast("读取文件失败：\(error.localizedDescription)")
                }
            }
        }
        .alert("新建本地快照", isPresented: $showNewSnapAlert) {
            TextField("快照名称（如：交易截止日前）", text: $newSnapTitle)
            Button("取消", role: .cancel) {}
            Button("保存") {
                let title = newSnapTitle
                Task {
                    guard await game.createSaveSnapshot(title: title) else {
                        showToast("快照保存失败")
                        return
                    }
                    await reloadData()
                    showToast("已保存本地快照")
                }
            }
        } message: {
            Text("最多保留 5 个快照，超出时自动替换最早的一条。")
        }
        .alert("恢复本地快照？", isPresented: Binding(
            get: { confirmLoadSnap != nil },
            set: { if !$0 { confirmLoadSnap = nil } }
        )) {
            Button("取消", role: .cancel) { confirmLoadSnap = nil }
            Button("确认恢复", role: .destructive) {
                guard let snap = confirmLoadSnap else { return }
                confirmLoadSnap = nil
                Task {
                    guard let newCode = await game.loadSaveSnapshot(id: snap.id) else {
                        showToast("快照恢复失败")
                        return
                    }
                    themeStore.setTeamCode(newCode)
                    await reloadData()
                    showToast("已恢复快照「\(snap.title)」")
                }
            }
        } message: {
            if let snap = confirmLoadSnap {
                Text("将把当前进度替换为「\(snap.title)」（\(snap.preview.teamName) · \(snap.preview.seasonLabel) · \(snap.preview.wins)胜\(snap.preview.losses)负）。")
            }
        }
        .fullScreenCover(item: $pendingImport) { pending in
            ImportPreviewDesk(
                pending: pending,
                teams: activeSeason.teams,
                onSuccess: {
                    pendingImport = nil
                    Task {
                        await reloadData()
                        showToast("已导入「\(pending.preview.teamCity) \(pending.preview.teamName)」存档")
                    }
                }
            )
            .environmentObject(assets)
            .environmentObject(themeStore)
        }
    }

    private func reloadData() async {
        slots = await game.saveSlots()
        currentPreview = await game.fetchSavePreview()
        let list = await game.fetchSaveSnapshots()
        snapshotReadFailed = list == nil
        snapshots = list ?? []
    }

    private func showToast(_ text: String) {
        withAnimation(.easeInOut(duration: 0.2)) { toastText = text }
    }

    private var modalTopBar: some View {
        ZStack {
            Text("存档管理")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Theme.ink)
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 34, height: 34)
                        .background(Theme.chip, in: Circle())
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private var currentSaveHero: some View {
        let preview = currentPreview ?? SavePreview(
            version: 5,
            league: League(season: activeSeason, history: game.archives),
            byteCount: 0
        )
        return VStack(spacing: 12) {
            HStack(spacing: 11) {
                TeamMark(team: activeTeam, warm: false, size: 46, bare: true)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("\(activeTeam.city) \(activeTeam.name)")
                            .font(.system(size: 16, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                        Text("存档 \(game.activeSlot.rawValue)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.mint)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.active, in: RoundedRectangle(cornerRadius: 5))
                    }
                    Text("\(preview.seasonLabel) 赛季 · \(preview.phaseTitle)第 \(preview.day) 天 · \(preview.wins)胜\(preview.losses)负")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
            }

            Divider().overlay(Theme.line)

            HStack(spacing: 0) {
                heroKPI("\(preview.archiveCount + 1) 季", label: "含历史归档")
                heroKPI(preview.difficulty.title, label: "经营难度")
                heroKPI(preview.byteCount > 0 ? preview.formattedSize : "—", label: "存档体积")
            }
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: [Theme.active.opacity(0.65), Theme.panel],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.mint.opacity(0.26), lineWidth: 1)
        )
    }

    private func heroKPI(_ value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 15, weight: .heavy).monospacedDigit())
                .foregroundStyle(Theme.ink)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private var fileIOCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("文件导入与导出")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(".bm2027 整档格式")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.muted)
            }

            HStack(spacing: 10) {
                Button {
                    Task {
                        if let (data, name) = await game.exportSavePayload() {
                            exportDoc = SaveArchiveDocument(data: data)
                            exportFileName = name
                            showExporter = true
                        }
                    }
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 13, weight: .black))
                            .foregroundStyle(Theme.onAccent)
                            .frame(width: 30, height: 30)
                            .background(Theme.mint, in: Circle())
                        Text("导出整档")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Text("存至文件 / 隔空投送")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Theme.active.opacity(0.7), in: RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(Theme.mint.opacity(0.32), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button {
                    showImporter = true
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 13, weight: .black))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 30, height: 30)
                            .background(Theme.chip, in: Circle())
                        Text("导入存档")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Text("校验预览后恢复")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Theme.chip.opacity(0.6), in: RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(Theme.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .deskCard()
    }

    private var snapshotsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("本地快照槽位（\(snapshots.count) / \(GameStore.maxSnapshots)）")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button {
                    let wins = activeSeason.records[activeTeam.id]?.wins ?? 0
                    let losses = activeSeason.records[activeTeam.id]?.losses ?? 0
                    newSnapTitle = "\(activeTeam.name) · \(wins)胜\(losses)负"
                    showNewSnapAlert = true
                } label: {
                    Text("+ 新建快照")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.active, in: Capsule())
                        .overlay(Capsule().stroke(Theme.mint.opacity(0.3), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(snapshotReadFailed)
            }

            if snapshotReadFailed {
                Text("无法读取快照列表，已暂停新建。请先将当前生涯导出备份。")
                    .font(.footnote).foregroundStyle(Theme.loss)
                Button("重新读取") { Task { await reloadData() } }
            } else if snapshots.isEmpty {
                Text("暂无本地快照。在重大交易、季后赛或换季前点右上角「+ 新建快照」，即可随时在 App 内回档。")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 12)
            } else {
                ForEach(Array(snapshots.enumerated()), id: \.element.id) { idx, snap in
                    let snapTeam = activeSeason.team(snap.preview.teamID) ?? activeTeam
                    HStack(spacing: 10) {
                        TeamMark(team: snapTeam, warm: false, size: 30, bare: true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(snap.title)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                            Text("\(snap.preview.teamName) · \(snap.preview.seasonLabel) · \(snap.preview.wins)胜\(snap.preview.losses)负")
                                .font(.system(size: 11.5))
                                .foregroundStyle(Theme.muted)
                            Text("\(Self.dateFormatter.string(from: snap.createdAt)) · \(snap.preview.formattedSize)")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.muted.opacity(0.8))
                        }
                        Spacer(minLength: 4)
                        HStack(spacing: 6) {
                            Button {
                                confirmLoadSnap = snap
                            } label: {
                                Text("读取")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundStyle(Theme.mint)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Theme.active, in: RoundedRectangle(cornerRadius: 7))
                            }
                            .buttonStyle(.plain)

                            Button {
                                Task {
                                    await game.deleteSaveSnapshot(id: snap.id)
                                    await reloadData()
                                }
                            } label: {
                                Text("删")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundStyle(Theme.loss)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(Theme.lossBackground, in: RoundedRectangle(cornerRadius: 7))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 7)

                    if idx < snapshots.count - 1 {
                        Divider().overlay(Theme.line)
                    }
                }
            }
        }
        .padding(14)
        .deskCard()
    }

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MM月dd日 HH:mm"
        return df
    }()
}

// MARK: - Import Verification Preview

@MainActor
private struct ImportPreviewDesk: View {
    let pending: PendingSaveImport
    let teams: [Team]
    let onSuccess: () -> Void
    @State private var chooseSlot = false

    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.dismiss) private var dismiss

    private var previewTeam: Team {
        teams.first(where: { $0.id == pending.preview.teamID })
            ?? Team(
                id: pending.preview.teamID,
                code: pending.preview.teamCode,
                city: pending.preview.teamCity,
                name: pending.preview.teamName,
                conference: .west,
                division: 0
            )
    }

    var body: some View {
        let _ = themeStore.revision
        let p = pending.preview
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                ZStack {
                    Text("导入存档确认")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 34, height: 34)
                                .background(Theme.chip, in: Circle())
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 10)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .black))
                                .foregroundStyle(Theme.onAccent)
                                .frame(width: 26, height: 26)
                                .background(Theme.mint, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text("存档文件校验通过（v\(p.version) 完整格式）")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(Theme.mint)
                                Text("\(pending.fileName) · \(p.formattedSize)")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(Theme.active, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.mint.opacity(0.28), lineWidth: 1))

                        VStack(alignment: .leading, spacing: 10) {
                            Text("将载入以下存档内容")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Theme.ink)
                            HStack(spacing: 10) {
                                TeamMark(team: previewTeam, warm: false, size: 44, bare: true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(p.teamCity) \(p.teamName)")
                                        .font(.system(size: 16, weight: .heavy))
                                        .foregroundStyle(Theme.ink)
                                    Text("\(p.seasonLabel) 赛季 · \(p.phaseTitle) · \(p.wins)胜\(p.losses)负")
                                        .font(.system(size: 12))
                                        .foregroundStyle(Theme.muted)
                                }
                                Spacer()
                            }
                            Divider().overlay(Theme.line)
                            metaRow("历史归档赛季", value: "\(p.archiveCount) 个赛季")
                            Divider().overlay(Theme.line)
                            metaRow("经营难度", value: p.difficulty.title)
                            Divider().overlay(Theme.line)
                            metaRow("联盟工资帽", value: String(format: "$%.2f 亿", Double(p.salaryCap) / 100_000_000.0))
                            Divider().overlay(Theme.line)
                            metaRow("球员与关注列表", value: "完整保留")
                        }
                        .padding(14)
                        .deskCard()

                        Button {
                            chooseSlot = true
                        } label: {
                            Text("选择导入存档位")
                                .font(.system(size: 15, weight: .heavy))
                                .foregroundStyle(Theme.onAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Theme.mint, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)

                        .sheet(isPresented: $chooseSlot) {
                            SaveDestinationSheet(title: "导入 · \(p.teamName) · \(p.seasonLabel)",
                                                 action: .imported(pending.data), onSuccess: onSuccess)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 24)
                }
            }
        }
    }

    private func metaRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
            Spacer()
            Text(value)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(Theme.ink)
        }
        .padding(.vertical, 2)
    }
}
