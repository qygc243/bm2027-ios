import BMCore
import SwiftUI

// MARK: - 1. 球员库（联盟编辑 → 球员库）

@MainActor
struct PlayerLibrarySection: View {
    let season: Season
    @EnvironmentObject private var game: GameController

    @State private var scope: LibraryScope = .builtIn
    @State private var selectedPack: PlayerLibraryPack? = nil // nil = 全部
    @State private var searchText = ""
    @State private var teamPickerPlayer: LibraryPlayer?
    @State private var editingCustomPlayer: LibraryPlayer?
    @State private var showCreateSheet = false
    @State private var deleteTarget: LibraryPlayer?
    @State private var bannerMessage: String?

    private enum LibraryScope: String, CaseIterable, Identifiable {
        case custom = "我的球员"
        case builtIn = "自带球员包"
        var id: String { rawValue }
    }

    private var activeSeason: Season { game.season ?? season }
    private var usedNames: Set<String> { activeSeason.activePlayerKeys }

    private var displayedPlayers: [LibraryPlayer] {
        let base: [LibraryPlayer]
        switch scope {
        case .custom:
            base = game.customLibrary
        case .builtIn:
            if let pack = selectedPack {
                base = BuiltInPlayerPacks.players(in: pack)
            } else {
                base = BuiltInPlayerPacks.all
            }
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return base }
        return base.filter {
            $0.name.localizedCaseInsensitiveContains(q) ||
            $0.englishName.localizedCaseInsensitiveContains(q) ||
            $0.position.code.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            if let bannerMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.mint)
                    Text(bannerMessage)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Theme.active, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            // Scope toggle
            HStack(spacing: 8) {
                scopeButton(.custom, count: game.customLibrary.count)
                scopeButton(.builtIn, count: BuiltInPlayerPacks.all.count)
            }

            if scope == .builtIn {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        packChip(title: "全部", active: selectedPack == nil) { selectedPack = nil }
                        ForEach(PlayerLibraryPack.builtInPacks) { pack in
                            packChip(title: pack.title, active: selectedPack == pack) { selectedPack = pack }
                        }
                    }
                }
            }

            // Search + Create
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                    TextField("按名字搜索球员库…", text: $searchText)
                        .font(.system(size: 13.5))
                        .foregroundStyle(Theme.ink)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))

                Button {
                    showCreateSheet = true
                } label: {
                    Label("自建", systemImage: "plus")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            // Player list card
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(scope == .custom ? "我的自建球员" : (selectedPack?.title ?? "自带球员包"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Text(scope == .custom ? "跨存档永久保留" : "共 \(displayedPlayers.count) 人 · 防重复添加")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.bottom, 8)

                if scope == .custom, let error = game.libraryError {
                    Text(error)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.loss)
                        .padding(.vertical, 16)
                } else if displayedPlayers.isEmpty {
                    Text(scope == .custom
                         ? "还没有自建球员。点右上角「+ 自建」创建后，永久保留在本地，所有存档都能随时添加。"
                         : "没有匹配的球员")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                } else {
                    let keys = usedNames
                    LazyVStack(spacing: 0) {
                        ForEach(Array(displayedPlayers.prefix(120).enumerated()), id: \.element.id) { idx, player in
                            if idx > 0 {
                                Divider().overlay(Theme.line)
                            }
                            libraryRow(player, keys: keys)
                        }
                    }
                }
            }
            .padding(14)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.line, lineWidth: 1))
        }
        .sheet(isPresented: $showCreateSheet) {
            CreateLibraryPlayerSheet(season: activeSeason, existing: nil, defaultDestination: nil) { msg in
                flash(msg)
                scope = .custom
            }
            .environmentObject(game)
        }
        .sheet(item: $editingCustomPlayer) { target in
            CreateLibraryPlayerSheet(season: activeSeason, existing: target, defaultDestination: nil) { msg in
                flash(msg)
            }
            .environmentObject(game)
        }
        .sheet(item: $teamPickerPlayer) { target in
            TeamDestinationPickerSheet(
                title: "把「\(target.name)」加入球队",
                season: activeSeason,
                excludedTeamID: nil
            ) { teamID in
                game.addLibraryPlayer(target, to: .team(teamID)) {
                    let teamName = activeSeason.team(teamID)?.name ?? "球队"
                    flash("已将 \(target.name) 加入 \(teamName)")
                }
            }
        }
        .alert("删除自建球员？", isPresented: Binding(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )) {
            Button("取消", role: .cancel) { deleteTarget = nil }
            Button("删除", role: .destructive) {
                if let target = deleteTarget {
                    game.deleteCustomLibraryPlayer(target.id) {
                        flash("已从我的球员删除 \(target.name)")
                    }
                }
                deleteTarget = nil
            }
        } message: {
            Text("仅从球员库删除，已加入存档的球员不受影响。")
        }
    }

    private func scopeButton(_ target: LibraryScope, count: Int) -> some View {
        let active = scope == target
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) { scope = target }
        } label: {
            Text("\(target.rawValue) (\(count))")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(active ? Theme.mint : Theme.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(active ? Theme.active : Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(active ? Theme.mint.opacity(0.35) : Theme.line, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func packChip(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(active ? Theme.onAccent : Theme.muted)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(active ? Theme.mint : Theme.panel, in: Capsule())
                .overlay(Capsule().stroke(active ? Color.clear : Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func libraryRow(_ player: LibraryPlayer, keys: Set<String>) -> some View {
        let alreadyInSave = !keys.isDisjoint(with: player.identityKeys)
        return HStack(spacing: 10) {
            LibraryPlayerThumb(name: player.name, imageID: player.imageID, width: 34, height: 40)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(player.name)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(alreadyInSave ? Theme.muted : Theme.ink)
                        .lineLimit(1)
                    if alreadyInSave {
                        Text("已在本档")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Theme.chip, in: Capsule())
                    }
                }
                Text("\(player.position.code) · \(player.pack.title) · 潜力 \(PotentialGrade.label(for:player.potential))")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text("\(player.rating)")
                .font(.system(size: 15, weight: .heavy).monospacedDigit())
                .foregroundStyle(alreadyInSave ? Theme.muted : Theme.mint)

            if alreadyInSave {
                if scope == .custom {
                    actionChip("编辑", accent: false) { editingCustomPlayer = player }
                }
            } else {
                HStack(spacing: 4) {
                    actionChip("加队", accent: true) { teamPickerPlayer = player }
                    actionChip("自由", accent: false) {
                        game.addLibraryPlayer(player, to: .freeAgency) {
                            flash("已将 \(player.name) 放入自由市场")
                        }
                    }
                    actionChip("选秀", accent: false) {
                        game.addLibraryPlayer(player, to: .draftClass) {
                            flash("已将 \(player.name) 加入本届选秀名单")
                        }
                    }
                    .disabled(!activeSeason.canEditDraftClass)
                }
            }
        }
        .padding(.vertical, 9)
        .contextMenu {
            if scope == .custom {
                Button("编辑球员") { editingCustomPlayer = player }
                Button("删除球员", role: .destructive) { deleteTarget = player }
            }
            if !alreadyInSave {
                Button("加入球队") { teamPickerPlayer = player }
                Button("放入自由市场") {
                    game.addLibraryPlayer(player, to: .freeAgency) {
                        flash("已将 \(player.name) 放入自由市场")
                    }
                }
                Button("加入本届选秀") {
                    game.addLibraryPlayer(player, to: .draftClass) {
                        flash("已将 \(player.name) 加入本届选秀名单")
                    }
                }
                .disabled(!activeSeason.canEditDraftClass)
            }
        }
    }

    private func actionChip(_ title: String, accent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(accent ? Theme.mint : Theme.ink)
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .background(accent ? Theme.active : Theme.chip, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func flash(_ message: String) {
        withAnimation(.easeInOut(duration: 0.2)) { bannerMessage = message }
    }
}

// MARK: - 2. 自建球员表单（永久存入我的球员 + 可选直接入队/自由/选秀）

@MainActor
struct CreateLibraryPlayerSheet: View {
    let season: Season
    let existing: LibraryPlayer?
    let defaultDestination: LibraryDestination?
    let onSaved: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var game: GameController

    @State private var saving = false
    @State private var draft: LibraryPlayer
    @State private var addMode: AddMode
    @State private var selectedTeamID: Int

    private enum AddMode: String, CaseIterable, Identifiable {
        case libraryOnly = "仅存球员库"
        case team = "加入球队"
        case freeAgency = "自由市场"
        case draft = "选秀名单"
        var id: String { rawValue }
    }

    init(
        season: Season,
        existing: LibraryPlayer?,
        defaultDestination: LibraryDestination?,
        onSaved: @escaping (String) -> Void
    ) {
        self.season = season
        self.existing = existing
        self.defaultDestination = defaultDestination
        self.onSaved = onSaved
        _draft = State(initialValue: existing ?? LibraryPlayer.preset(.superRookie))
        switch defaultDestination {
        case .team(let tid):
            _addMode = State(initialValue: .team)
            _selectedTeamID = State(initialValue: tid)
        case .freeAgency:
            _addMode = State(initialValue: .freeAgency)
            _selectedTeamID = State(initialValue: season.userTeamID)
        case .draftClass:
            _addMode = State(initialValue: .draft)
            _selectedTeamID = State(initialValue: season.userTeamID)
        case nil:
            _addMode = State(initialValue: existing == nil ? .libraryOnly : .libraryOnly)
            _selectedTeamID = State(initialValue: season.userTeamID)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    topBar
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 12) {
                            heroPreview
                            if existing == nil {
                                presetRow
                            }
                            basicFormCard
                            skillsCard
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 28)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var topBar: some View {
        ZStack {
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
                Button { Task { await savePlayer() } } label: {
                    Text(existing == nil ? "创建" : "保存")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Theme.mint, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(saving || draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Text(existing == nil ? "自建球员" : "编辑自建球员")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var heroPreview: some View {
        HStack(spacing: 12) {
            VStack(spacing: 2) {
                Text("\(draft.rating)")
                    .font(.system(size: 22, weight: .black).monospacedDigit())
                    .foregroundStyle(Theme.mint)
                Text("综评")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.muted)
            }
            .frame(width: 52, height: 52)
            .background(Theme.active, in: RoundedRectangle(cornerRadius: 13, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(draft.name.isEmpty ? "未命名球员" : draft.name)
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                Text("\(draft.position.code) · \(draft.age)岁 · 进攻 \(draft.offense) / 防守 \(draft.defense)")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            Text(PotentialGrade.label(for:draft.potential))
                .font(.system(size: 14, weight: .black))
                .foregroundStyle(Theme.gold)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.gold.opacity(0.16), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .padding(14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.mint.opacity(0.32), lineWidth: 1))
    }

    private var presetRow: some View {
        HStack(spacing: 8) {
            ForEach(LibraryPlayer.PresetKind.allCases) { kind in
                Button {
                    let currentName = draft.name
                    draft = LibraryPlayer.preset(kind)
                    if !currentName.isEmpty && currentName != "新星球员" && currentName != "核心巨星" && currentName != "3D 锋线" {
                        draft.name = currentName
                    }
                } label: {
                    Text(kind.rawValue)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var basicFormCard: some View {
        VStack(spacing: 12) {
            HStack {
                Text("球员姓名")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                Spacer()
                TextField("输入姓名", text: $draft.name)
                    .multilineTextAlignment(.trailing)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
            }
            Divider().overlay(Theme.line)

            HStack {
                Text("位置")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                Spacer()
                HStack(spacing: 5) {
                    ForEach(Position.allCases, id: \.self) { pos in
                        Button { draft.position = pos } label: {
                            Text(pos.code)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(draft.position == pos ? Theme.onAccent : Theme.muted)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(draft.position == pos ? Theme.mint : Theme.chip, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Divider().overlay(Theme.line)

            HStack {
                Text("年龄：\(draft.age) 岁")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                Spacer()
                Stepper("", value: $draft.age, in: 18...40)
                    .labelsHidden()
            }
            Divider().overlay(Theme.line)

            HStack {
                Text("潜力评级")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                Spacer()
                HStack(spacing: 4) {
                    ForEach([5, 6, 7, 8, 10, 11], id: \.self) { pot in
                        Button { draft.potential = pot } label: {
                            Text(PotentialGrade.label(for:pot))
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(draft.potential == pot ? Theme.onAccent : Theme.muted)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 5)
                                .background(draft.potential == pot ? Theme.mint : Theme.chip, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if existing == nil {
                Divider().overlay(Theme.line)
                VStack(alignment: .leading, spacing: 8) {
                    Text("创建后去向（同时永久存入「我的球员」）")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                    HStack(spacing: 6) {
                        ForEach(AddMode.allCases) { mode in
                            Button { addMode = mode } label: {
                                Text(mode.rawValue)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(addMode == mode ? Theme.onAccent : Theme.muted)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(addMode == mode ? Theme.mint : Theme.chip, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if addMode == .team {
                        Picker("所属球队", selection: $selectedTeamID) {
                            ForEach(season.teams.sorted { $0.id < $1.id }) { t in
                                Text("\(t.city) \(t.name)").tag(t.id)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(Theme.mint)
                    }
                }
            }
        }
        .padding(14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }

    private var skillsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("核心能力值")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("实时计算综评")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.muted)
            }
            skillSlider("内线终结", value: $draft.skills.interior)
            skillSlider("中距离投篮", value: $draft.skills.midRange)
            skillSlider("外线三分", value: $draft.skills.perimeter)
            skillSlider("组织传球", value: $draft.skills.passing)
            skillSlider("篮板保护", value: $draft.skills.rebounding)
            skillSlider("外线抢断", value: $draft.skills.steal)
            skillSlider("内线盖帽", value: $draft.skills.block)
            skillSlider("身体体能", value: $draft.skills.physique)
        }
        .padding(14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }

    private func skillSlider(_ title: String, value: Binding<Int>) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text("\(value.wrappedValue)")
                    .font(.system(size: 13, weight: .heavy).monospacedDigit())
                    .foregroundStyle(Theme.mint)
            }
            Slider(
                value: Binding(
                    get: { Double(value.wrappedValue) },
                    set: { value.wrappedValue = Int($0.rounded()) }
                ),
                in: 30...99,
                step: 1
            )
            .tint(Theme.mint)
        }
    }

    private func savePlayer() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        var final = draft
        final.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if existing == nil || final.englishName == existing?.name { final.englishName = final.name }
        guard await game.saveCustomLibraryPlayer(final) else { return }

        if existing == nil {
            switch addMode {
            case .libraryOnly:
                onSaved("已将 \(final.name) 永久保存到「我的球员」")
            case .team:
                game.addLibraryPlayer(final, to: .team(selectedTeamID)) {
                    let tName = season.team(selectedTeamID)?.name ?? "球队"
                    onSaved("已创建 \(final.name) 并加入 \(tName)")
                }
            case .freeAgency:
                game.addLibraryPlayer(final, to: .freeAgency) {
                    onSaved("已创建 \(final.name) 并放入自由市场")
                }
            case .draft:
                game.addLibraryPlayer(final, to: .draftClass) {
                    onSaved("已创建 \(final.name) 并加入本届选秀名单")
                }
            }
        } else {
            onSaved("已更新自建球员 \(final.name)")
        }
        dismiss()
    }
}

// MARK: - 3. 选秀名单编辑（联盟编辑 → 选秀名单）

@MainActor
struct DraftClassEditorSection: View {
    let season: Season
    @EnvironmentObject private var game: GameController

    @State private var searchText = ""
    @State private var filter: DraftFilter = .all
    @State private var showMultiPicker = false
    @State private var showCreateRookie = false
    @State private var showHistoricalImport = false
    @State private var showRegenerateConfirm = false
    @State private var inspectPlayer: Player?
    @State private var editPlayer: Player?
    @State private var bannerMessage: String?

    private enum DraftFilter: String, CaseIterable, Identifiable {
        case all = "全部"
        case pg = "PG"
        case sg = "SG"
        case sf = "SF"
        case pf = "PF"
        case c = "C"
        case mine = "只看我加的"
        var id: String { rawValue }
    }

    private var activeSeason: Season { game.season ?? season }

    private var filteredProspects: [Player] {
        let base = activeSeason.draftProspects
            .sorted { ($0.rating, $0.potential, $0.id) > ($1.rating, $1.potential, $1.id) }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return base.filter { p in
            switch filter {
            case .all: break
            case .pg: if p.position != .pointGuard { return false }
            case .sg: if p.position != .shootingGuard { return false }
            case .sf: if p.position != .smallForward { return false }
            case .pf: if p.position != .powerForward { return false }
            case .c: if p.position != .center { return false }
            case .mine: if !activeSeason.customProspectIDs.contains(p.id) { return false }
            }
            if !q.isEmpty {
                return p.name.localizedCaseInsensitiveContains(q) || p.englishName.localizedCaseInsensitiveContains(q)
            }
            return true
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            if let bannerMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.mint)
                    Text(bannerMessage)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Theme.active, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            // Action bar
            HStack(spacing: 7) {
                Button { showMultiPicker = true } label: {
                    Text("球员库多选")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Theme.mint, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)

                Button { showHistoricalImport = true } label: {
                    Text("历史选秀")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Theme.active, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.mint.opacity(0.3), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button { showCreateRookie = true } label: {
                    Text("＋ 新秀")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.line, lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button { showRegenerateConfirm = true } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 36, height: 34)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            .disabled(!activeSeason.canEditDraftClass)

            // Filter chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(DraftFilter.allCases) { f in
                        let active = filter == f
                        Button { filter = f } label: {
                            Text(f.rawValue)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(active ? Theme.onAccent : Theme.muted)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(active ? Theme.mint : Theme.panel, in: Capsule())
                                .overlay(Capsule().stroke(active ? Color.clear : Theme.line, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Search
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                TextField("搜索本届新秀姓名…", text: $searchText)
                    .font(.system(size: 13.5))
                    .foregroundStyle(Theme.ink)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))

            // Prospect list
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("\(String(activeSeason.leagueCalendar.startYear + 1)) 届选秀名单（\(filteredProspects.count) 人）")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Text("支持导入 1947–2026 历史届")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.bottom, 8)

                if filteredProspects.isEmpty {
                    Text("当前筛选下没有新秀")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(filteredProspects.enumerated()), id: \.element.id) { idx, player in
                            if idx > 0 { Divider().overlay(Theme.line) }
                            prospectRow(rank: idx + 1, player: player)
                        }
                    }
                }
            }
            .padding(14)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.line, lineWidth: 1))
        }
        .sheet(isPresented: $showMultiPicker) {
            MultiPickLibraryForDraftSheet(season: activeSeason, onImported: showImportResult)
                .environmentObject(game)
        }
        .sheet(isPresented: $showCreateRookie) {
            CreateLibraryPlayerSheet(season: activeSeason, existing: nil, defaultDestination: .draftClass) { msg in
                flash(msg)
            }
            .environmentObject(game)
        }
        .sheet(isPresented: $showHistoricalImport) {
            HistoricalDraftImportSheet(season: activeSeason, onImported: showImportResult)
                .environmentObject(game)
        }
        .sheet(item: $inspectPlayer) { p in
            let fallbackTeam = activeSeason.team(p.teamID) ?? activeSeason.team(activeSeason.userTeamID) ?? activeSeason.teams[0]
            PlayerDetailSheet(playerID: p.id, season: activeSeason, team: fallbackTeam)
                .environmentObject(game)
        }
        .sheet(item: $editPlayer) { p in
            let fallbackTeam = activeSeason.team(p.teamID) ?? activeSeason.team(activeSeason.userTeamID) ?? activeSeason.teams[0]
            PlayerEditorView(player: p, season: activeSeason, team: fallbackTeam)
                .environmentObject(game)
        }
        .alert("重新生成随机新秀？", isPresented: $showRegenerateConfirm) {
            Button("取消", role: .cancel) {}
            Button("重新生成") {
                game.regenerateDraftClassKeepingCustom {
                    flash("已重新生成随机新秀，保留了你添加和导入的球员")
                }
            }
        } message: {
            Text("清除本届随机新秀并重新生成；你手动添加、自建和从球员库/历史选秀导入的新秀都会保留。")
        }
    }

    private func showImportResult(_ result: DraftImportPreview) {
        filter = .all
        searchText = ""
        flash("本届名单已替换：导入 \(result.added) 人，跳过 \(result.skipped) 人，随机补位 \(result.filler) 人。")
    }

    private func prospectRow(rank: Int, player: Player) -> some View {
        let isMine = activeSeason.customProspectIDs.contains(player.id)
        return HStack(spacing: 8) {
            Text("\(rank)")
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.muted)
                .frame(width: 20)

            PlayerThumb(playerID: player.id, name: player.name, imageID: player.imageID, width: 32, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(player.name)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    if isMine {
                        Text("我加的")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Theme.mint)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Theme.active, in: Capsule())
                    }
                }
                Text("\(player.position.code) · \(player.age)岁 · 进攻 \(player.offense) / 防守 \(player.defense)")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.muted)
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 1) {
                Text("\(player.rating)")
                    .font(.system(size: 14, weight: .heavy).monospacedDigit())
                    .foregroundStyle(Theme.mint)
                Text(PotentialGrade.label(for:player.potential))
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Theme.gold)
            }

            if activeSeason.canEditDraftClass {
                Button { editPlayer = player } label: {
                    Text("编辑")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5)
                        .background(Theme.active, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    game.removeDraftProspect(player.id) {
                        flash("已将 \(player.name) 移出本届选秀名单")
                    }
                } label: {
                    Text("删")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.loss)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5)
                        .background(Theme.loss.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture { inspectPlayer = player }
        .contextMenu {
            Button("查看球员详情") { inspectPlayer = player }
            Button("编辑新秀属性") { editPlayer = player }
            Button("存入「我的球员」") {
                Task {
                    if await game.saveCustomLibraryPlayer(LibraryPlayer.fromPlayer(player, pack: .custom)) {
                        flash("已将 \(player.name) 永久存入「我的球员」")
                    }
                }
            }
            Button("移出本届选秀", role: .destructive) {
                game.removeDraftProspect(player.id)
            }
            .disabled(!activeSeason.canEditDraftClass)
        }
    }

    private func flash(_ message: String) {
        withAnimation(.easeInOut(duration: 0.2)) { bannerMessage = message }
    }
}

// MARK: - 4. 球队增删与人员调动（编辑球队 → 阵容调动）

@MainActor
struct TeamRosterEditorSection: View {
    let team: Team
    let season: Season
    @EnvironmentObject private var game: GameController

    @State private var showLibraryPicker = false
    @State private var showLeagueTransferPicker = false
    @State private var moveTargetPlayer: Player?
    @State private var inspectPlayer: Player?
    @State private var editPlayer: Player?
    @State private var bannerMessage: String?

    private var activeSeason: Season { game.season ?? season }
    private var roster: [Player] {
        activeSeason.roster(team.id).sorted { ($0.rating, $0.salary) > ($1.rating, $1.salary) }
    }
    private var payroll: Int { roster.reduce(0) { $0 + $1.salary } }

    var body: some View {
        VStack(spacing: 12) {
            if let bannerMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.mint)
                    Text(bannerMessage)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Theme.active, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            HStack(spacing: 12) {
                TeamMark(team: team, warm: false, size: 38, bare: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(team.city) \(team.name)")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                    Text("当前 \(roster.count) 人 · 总薪资 \(formatMoney(payroll)) · 上帝模式无视工资帽")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
            }
            .padding(12)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Theme.line, lineWidth: 1))

            HStack(spacing: 8) {
                Button { showLibraryPicker = true } label: {
                    Text("＋ 从球员库添加")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.active, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.mint.opacity(0.32), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button { showLeagueTransferPicker = true } label: {
                    Text("⇄ 从全联盟调入")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("队内大名单（\(roster.count) 人）")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Text("点球员改属性 · 长按看详情")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.bottom, 8)

                LazyVStack(spacing: 0) {
                    ForEach(Array(roster.enumerated()), id: \.element.id) { idx, player in
                        if idx > 0 { Divider().overlay(Theme.line) }
                        rosterRow(player)
                    }
                }
            }
            .padding(14)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.line, lineWidth: 1))
        }
        .sheet(isPresented: $showLibraryPicker) {
            SinglePickLibraryForTeamSheet(team: team, season: activeSeason) { name in
                flash("已将 \(name) 加入 \(team.name)")
            }
            .environmentObject(game)
        }
        .sheet(isPresented: $showLeagueTransferPicker) {
            TransferInPlayerSheet(targetTeam: team, season: activeSeason) { name in
                flash("已将 \(name) 调入 \(team.name)（已从原球队移除）")
            }
            .environmentObject(game)
        }
        .sheet(item: $moveTargetPlayer) { player in
            TeamDestinationPickerSheet(
                title: "将「\(player.name)」转至其他球队",
                season: activeSeason,
                excludedTeamID: team.id
            ) { destID in
                game.godMovePlayer(player.id, toTeamID: destID) {
                    let destName = activeSeason.team(destID)?.name ?? "目标球队"
                    flash("已将 \(player.name) 转至 \(destName)")
                }
            }
        }
        .sheet(item: $inspectPlayer) { p in
            let fallbackTeam = activeSeason.team(p.teamID) ?? activeSeason.team(activeSeason.userTeamID) ?? activeSeason.teams[0]
            PlayerDetailSheet(playerID: p.id, season: activeSeason, team: fallbackTeam)
                .environmentObject(game)
        }
        .sheet(item: $editPlayer) { p in
            let fallbackTeam = activeSeason.team(p.teamID) ?? activeSeason.team(activeSeason.userTeamID) ?? activeSeason.teams[0]
            PlayerEditorView(player: p, season: activeSeason, team: fallbackTeam)
                .environmentObject(game)
        }
    }

    private func rosterRow(_ player: Player) -> some View {
        HStack(spacing: 10) {
            PlayerThumb(playerID: player.id, name: player.name, imageID: player.imageID, width: 32, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(player.name)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text("\(player.position.code) · \(player.age)岁 · \(formatMoney(player.salary))/\(player.contractYears)年")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 4)
            Text("\(player.rating)")
                .font(.system(size: 15, weight: .heavy).monospacedDigit())
                .foregroundStyle(Theme.mint)

            HStack(spacing: 4) {
                Button { moveTargetPlayer = player } label: {
                    Text("转队")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5)
                        .background(Theme.active, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    game.godMovePlayer(player.id, toTeamID: 0) {
                        flash("已将 \(player.name) 移至自由市场")
                    }
                } label: {
                    Text("裁")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.loss)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5)
                        .background(Theme.loss.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture { editPlayer = player }
        .contextMenu {
            Button("查看球员详情") { inspectPlayer = player }
            Button("编辑球员属性") { editPlayer = player }
            Button("转至其他球队") { moveTargetPlayer = player }
            Button("裁至自由市场", role: .destructive) {
                game.godMovePlayer(player.id, toTeamID: 0)
            }
        }
    }

    private func formatMoney(_ value: Int) -> String {
        if value >= 100_000_000 {
            return String(format: "$%.2f亿", Double(value) / 100_000_000.0)
        }
        return String(format: "$%.0f万", Double(value) / 10_000.0)
    }

    private func flash(_ message: String) {
        withAnimation(.easeInOut(duration: 0.2)) { bannerMessage = message }
    }
}

// MARK: - Supporting Sheets

@MainActor
private struct TeamDestinationPickerSheet: View {
    let title: String
    let season: Season
    let excludedTeamID: Int?
    let onSelect: (Int) -> Void

    @Environment(\.dismiss) private var dismiss

    private var teams: [Team] {
        season.teams
            .filter { $0.id != excludedTeamID }
            .sorted { $0.id < $1.id }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    ZStack {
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
                        Text(title)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 8) {
                            ForEach(teams) { t in
                                Button {
                                    onSelect(t.id)
                                    dismiss()
                                } label: {
                                    HStack(spacing: 10) {
                                        TeamMark(team: t, warm: false, size: 30, bare: true)
                                        Text("\(t.city) \(t.name)")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundStyle(Theme.ink)
                                        Spacer()
                                        Text("\(season.roster(t.id).count) 人")
                                            .font(.system(size: 12))
                                            .foregroundStyle(Theme.muted)
                                    }
                                    .padding(12)
                                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

@MainActor
private struct SinglePickLibraryForTeamSheet: View {
    let team: Team
    let season: Season
    let onAdded: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var game: GameController

    @State private var selectedPack: PlayerLibraryPack? = nil
    @State private var searchText = ""

    private var usedNames: Set<String> { (game.season ?? season).activePlayerKeys }

    private var candidates: [LibraryPlayer] {
        let all = game.customLibrary + BuiltInPlayerPacks.all
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return all.filter { p in
            if let pack = selectedPack, p.pack != pack { return false }
            if !q.isEmpty && !p.name.localizedCaseInsensitiveContains(q) { return false }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                VStack(spacing: 10) {
                    ZStack {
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
                        Text("从球员库添加到 \(team.name)")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.ink)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            packPill("全部", active: selectedPack == nil) { selectedPack = nil }
                            ForEach(PlayerLibraryPack.allCases) { pack in
                                packPill(pack.title, active: selectedPack == pack) { selectedPack = pack }
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    TextField("搜索姓名…", text: $searchText)
                        .font(.system(size: 13.5))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
                        .padding(.horizontal, 16)

                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 8) {
                            let keys = usedNames
                            ForEach(candidates.prefix(120)) { item in
                                let used = !keys.isDisjoint(with: item.identityKeys)
                                Button {
                                    guard !used else { return }
                                    game.addLibraryPlayer(item, to: .team(team.id)) {
                                        onAdded(item.name)
                                        dismiss()
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        LibraryPlayerThumb(name: item.name, imageID: item.imageID, width: 32, height: 38)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.name)
                                                .font(.system(size: 14, weight: .bold))
                                                .foregroundStyle(used ? Theme.muted : Theme.ink)
                                            Text("\(item.pack.title) · \(item.position.code) · 潜力 \(PotentialGrade.label(for:item.potential))\(used ? " · 已在本档" : "")")
                                                .font(.system(size: 11))
                                                .foregroundStyle(Theme.muted)
                                        }
                                        Spacer()
                                        Text("\(item.rating)")
                                            .font(.system(size: 15, weight: .heavy).monospacedDigit())
                                            .foregroundStyle(used ? Theme.muted : Theme.mint)
                                    }
                                    .padding(11)
                                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Theme.line, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .disabled(used)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func packPill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(active ? Theme.onAccent : Theme.muted)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(active ? Theme.mint : Theme.panel, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

@MainActor
private struct TransferInPlayerSheet: View {
    let targetTeam: Team
    let season: Season
    let onMoved: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var game: GameController
    @State private var searchText = ""

    private var activeSeason: Season { game.season ?? season }

    private var candidates: [Player] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let locked: Set<Int> = activeSeason.canEditDraftClass ? [] : activeSeason.pendingProspectIDs
        return activeSeason.players
            .filter { !$0.retired && $0.teamID != targetTeam.id && !locked.contains($0.id) }
            .filter { p in
                if q.isEmpty { return true }
                return p.name.localizedCaseInsensitiveContains(q) || p.englishName.localizedCaseInsensitiveContains(q)
            }
            .sorted { ($0.rating, $0.id) > ($1.rating, $1.id) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                VStack(spacing: 10) {
                    ZStack {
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
                        Text("从全联盟调入 \(targetTeam.name)")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.ink)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    TextField("搜索任意球队或自由球员…", text: $searchText)
                        .font(.system(size: 13.5))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
                        .padding(.horizontal, 16)

                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 8) {
                            ForEach(candidates.prefix(100)) { p in
                                Button {
                                    game.godMovePlayer(p.id, toTeamID: targetTeam.id) {
                                        onMoved(p.name)
                                        dismiss()
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        PlayerThumb(playerID: p.id, name: p.name, imageID: p.imageID, width: 32, height: 38)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(p.name)
                                                .font(.system(size: 14, weight: .bold))
                                                .foregroundStyle(Theme.ink)
                                            let origin = p.teamID == 0
                                                ? (activeSeason.draftProspects.contains(where: { $0.id == p.id }) ? "本届新秀" : "自由球员")
                                                : (activeSeason.team(p.teamID)?.name ?? "其他球队")
                                            Text("\(origin) · \(p.position.code) · \(p.age)岁")
                                                .font(.system(size: 11))
                                                .foregroundStyle(Theme.muted)
                                        }
                                        Spacer()
                                        Text("\(p.rating)")
                                            .font(.system(size: 15, weight: .heavy).monospacedDigit())
                                            .foregroundStyle(Theme.mint)
                                    }
                                    .padding(11)
                                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Theme.line, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

private struct DraftReplacement: Identifiable {
    let id = UUID()
    let source: DraftClassSource
    let preview: DraftImportPreview?

    init(_ source: DraftClassSource, in season: Season) {
        self.source = source
        preview = season.draftImportPreview(source)
    }

    var title: String {
        switch source {
        case .historical(let year): return "用 \(String(year)) 届替换本届名单？"
        case .library: return "用所选球员替换本届名单？"
        }
    }
}

@MainActor
private struct DraftReplacementConfirmation: ViewModifier {
    @Binding var pending: DraftReplacement?
    let onImported: (DraftImportPreview) -> Void
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var game: GameController
    @State private var importing = false
    @State private var failure: String?

    func body(content: Content) -> some View {
        content
            .disabled(importing)
            .interactiveDismissDisabled(importing)
            .alert(item: $pending) { request in
                guard let plan = request.preview, plan.added > 0 else {
                    return Alert(title: Text("未替换名单"), message: Text(request.preview == nil
                        ? "本届选秀已锁定。"
                        : "没有可导入的球员，原名单已保留。"), dismissButton: .default(Text("知道了")))
                }
                return Alert(
                    title: Text(request.title),
                    message: Text("将移除本届全部 \(plan.removed) 名新秀，包括手动添加的球员。导入 \(plan.added) 人，跳过重名 \(plan.skipped) 人，随机补位 \(plan.filler) 人。\n\n仅影响当前存档的本届选秀，不会删除球员库里的球员。"),
                    primaryButton: .destructive(Text("确认替换")) {
                        importing = true
                        Task {
                            defer { importing = false }
                            do {
                                let result = try await game.replaceDraftClass(with: request.source)
                                guard result.added > 0 else {
                                    failure = "没有可导入的球员，原名单已保留。"
                                    return
                                }
                                onImported(result)
                                dismiss()
                            } catch {
                                failure = error.localizedDescription
                            }
                        }
                    },
                    secondaryButton: .cancel(Text("取消"))
                )
            }
            .alert("替换失败", isPresented: Binding(
                get: { failure != nil }, set: { if !$0 { failure = nil } }
            )) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text(failure ?? "")
            }
    }
}

@MainActor
private struct MultiPickLibraryForDraftSheet: View {
    let season: Season
    let onImported: (DraftImportPreview) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var game: GameController

    @State private var selectedPack: PlayerLibraryPack? = nil
    @State private var searchText = ""
    @State private var pickedIDs: Set<UUID> = []
    @State private var pending: DraftReplacement?

    private var allItems: [LibraryPlayer] {
        game.customLibrary + BuiltInPlayerPacks.all
    }

    private var candidates: [LibraryPlayer] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return allItems.filter { p in
            if let pack = selectedPack, p.pack != pack { return false }
            if !q.isEmpty && !p.name.localizedCaseInsensitiveContains(q) { return false }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                VStack(spacing: 10) {
                    ZStack {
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
                            Button {
                                let chosen = allItems.filter { pickedIDs.contains($0.id) }
                                pending = DraftReplacement(.library(chosen), in: game.season ?? season)
                            } label: {
                                Text("替换(\(pickedIDs.count))")
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundStyle(Theme.onAccent)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(pickedIDs.isEmpty ? Theme.muted : Theme.mint, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(pickedIDs.isEmpty)
                        }
                        Text("球员库多选")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.ink)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    Text("替换当前存档的本届名单。新秀年龄调整为 19–22 岁，合同清空，球员库原件不变。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 16)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            packPill("全部", active: selectedPack == nil) { selectedPack = nil }
                            ForEach(PlayerLibraryPack.allCases) { pack in
                                packPill(pack.title, active: selectedPack == pack) { selectedPack = pack }
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    TextField("搜索姓名…", text: $searchText)
                        .font(.system(size: 13.5))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
                        .padding(.horizontal, 16)

                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 8) {
                            let keys = (game.season ?? season).draftReplacementConflicts
                            ForEach(candidates) { item in
                                let used = !keys.isDisjoint(with: item.identityKeys)
                                let checked = pickedIDs.contains(item.id)
                                Button {
                                    guard !used else { return }
                                    if checked { pickedIDs.remove(item.id) } else { pickedIDs.insert(item.id) }
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: used ? "minus.circle" : (checked ? "checkmark.circle.fill" : "circle"))
                                            .font(.system(size: 18))
                                            .foregroundStyle(used ? Theme.muted : (checked ? Theme.mint : Theme.muted))
                                        LibraryPlayerThumb(name: item.name, imageID: item.imageID, width: 30, height: 36)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.name)
                                                .font(.system(size: 14, weight: .bold))
                                                .foregroundStyle(used ? Theme.muted : Theme.ink)
                                            Text("\(item.pack.title) · \(item.position.code) · 潜力 \(PotentialGrade.label(for:item.potential))\(used ? " · 已在球队或自由市场" : "")")
                                                .font(.system(size: 11))
                                                .foregroundStyle(Theme.muted)
                                        }
                                        Spacer()
                                        Text("\(item.rating)")
                                            .font(.system(size: 15, weight: .heavy).monospacedDigit())
                                            .foregroundStyle(used ? Theme.muted : Theme.mint)
                                    }
                                    .padding(11)
                                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(checked ? Theme.mint.opacity(0.4) : Theme.line, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .disabled(used)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .modifier(DraftReplacementConfirmation(pending: $pending, onImported: onImported))
    }

    private func packPill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(active ? Theme.onAccent : Theme.muted)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(active ? Theme.mint : Theme.panel, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

@MainActor
private struct HistoricalDraftImportSheet: View {
    let season: Season
    let onImported: (DraftImportPreview) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var game: GameController

    @State private var pending: DraftReplacement?
    @State private var searchText = ""

    private let classicYears = [1984, 1996, 2003, 2009, 2018, 2023, 2025, 2026]

    private var classes: [HistoricalDraftClass] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return HistoricalDraftCatalog.allClasses }
        return HistoricalDraftCatalog.allClasses.filter { cls in
            String(cls.year).contains(q) || cls.headline.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                VStack(spacing: 10) {
                    ZStack {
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
                        Text("导入历史 NBA 选秀名单")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.ink)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    VStack(alignment: .leading, spacing: 4) {
                        Label("整届替换", systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(Theme.mint)
                        Text("仅替换当前存档的本届名单，不影响后续选秀、其他存档或自建球员库。")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
                    .padding(.horizontal, 16)

                    // Classic year quick pills
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(classicYears, id: \.self) { yr in
                                Button {
                                    previewYear(yr)
                                } label: {
                                    Text("\(String(yr)) 经典届")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(Theme.mint)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6)
                                        .background(Theme.active, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    TextField("搜索年份或球星（如 1984 / 乔丹 / 科比）…", text: $searchText)
                        .font(.system(size: 13.5))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
                        .padding(.horizontal, 16)

                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 8) {
                            ForEach(classes) { cls in
                                Button {
                                    previewYear(cls.year)
                                } label: {
                                    HStack(spacing: 10) {
                                        Text(String(cls.year))
                                            .font(.system(size: 16, weight: .black).monospacedDigit())
                                            .foregroundStyle(Theme.mint)
                                            .frame(width: 52, alignment: .leading)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("\(String(cls.year)) 届 NBA 选秀（\(cls.players.count) 人）")
                                                .font(.system(size: 13.5, weight: .bold))
                                                .foregroundStyle(Theme.ink)
                                            Text(cls.headline)
                                                .font(.system(size: 11))
                                                .foregroundStyle(Theme.muted)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Text("替换")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(Theme.onAccent)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Theme.mint, in: Capsule())
                                    }
                                    .padding(12)
                                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .modifier(DraftReplacementConfirmation(pending: $pending, onImported: onImported))
    }

    private func previewYear(_ year: Int) {
        pending = DraftReplacement(.historical(year), in: game.season ?? season)
    }
}
