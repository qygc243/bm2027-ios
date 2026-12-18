import BMCore
import ImageIO
import PhotosUI
import SwiftUI
import UIKit

enum PlayerEditorScene: String {
    case basic, skills, loyalty, avatar, crop
}

enum AvatarPhoto {
    static func decode(_ data: Data) async -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard !Task.isCancelled,
              let source = CGImageSourceCreateWithData(data as CFData, sourceOptions),
              CGImageSourceGetCount(source) > 0 else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2160,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}

@MainActor
struct PlayerEditorView: View {
    let playerID: Int
    let season: Season
    let team: Team
    let scene: PlayerEditorScene
    private let playerTeamName: String
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    @Environment(\.dismiss) private var dismiss
    @State private var edit: PlayerEdit
    @State private var baseline: PlayerEdit
    @State private var showLoyalty = false
    @State private var showAvatars = false
    @State private var photoFailed = false
    @State private var cropImage: UIImage?
    @State private var cropData: Data?
    @State private var photo: PhotosPickerItem?
    @State private var pendingReference: AvatarReference?
    @State private var pendingDefault = false
    @State private var discard = false
    @State private var avatarTab = "球员卡"
    @State private var avatarSearch = ""

    init(player: Player, season: Season, team: Team, scene: PlayerEditorScene = .basic) {
        playerID = player.id
        self.season = season
        self.team = team
        self.scene = scene
        playerTeamName = season.team(player.teamID)?.name ?? "自由球员"
        let original = PlayerEdit(player)
        var initial = original
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-debugEditorSample") {
            initial.skills.perimeter = min(99, initial.skills.perimeter + 9)
            initial.skills.physique = min(99, initial.skills.physique + 4)
            initial.loyalty = 4
            initial.contractYears = min(10, initial.contractYears + 1)
            initial.energy = 99
        }
        #endif
        _edit = State(initialValue: initial)
        _baseline = State(initialValue: original)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("编辑球员").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                HStack {
                    Button { cancel() } label: {
                        Text("取消").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.muted)
                            .deskTapTarget()
                    }
                    Spacer()
                    Button { Task { await save() } } label: {
                        Text("保存").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 14).padding(.vertical, 6).background(Theme.mint, in: Capsule())
                            .deskTapTarget()
                    }
                }
            }.deskColumn()
            ratingHeader
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        identityBlock.id("basic")
                        basicInfo
                        skillsSection.id("skills")
                        Text("点数字可直接输入，按住 − / + 连续调整。综评、进攻、防守按位置 1 加权计算，改位置也会重算。")
                            .font(.system(size: 9)).foregroundStyle(Theme.muted).lineSpacing(2).padding(.horizontal, 2)
                        Button("还原全部修改") {
                            edit = baseline
                            pendingReference = nil
                            pendingDefault = false
                            cropData = nil
                        }
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.loss)
                        .frame(maxWidth: .infinity).padding(9)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
                    }
                    .deskColumn().padding(.top, 6).padding(.bottom, 18)
                }.scrollIndicators(.hidden)
                .onAppear {
                    if scene == .skills { proxy.scrollTo("skills", anchor: .top) }
                    if scene == .loyalty { showLoyalty = true }
                    if scene == .avatar { showAvatars = true }
                    if scene == .crop { cropImage = Self.sampleCropImage(); showAvatars = true }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .sheet(isPresented: $showLoyalty) { loyaltyPicker }
        .sheet(isPresented: $showAvatars, onDismiss: {
            photo = nil
            cropImage = nil
            photoFailed = false
        }) {
            avatarSheet
        }
        .confirmationDialog("放弃修改？", isPresented: $discard, titleVisibility: .visible) {
            Button("放弃修改", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        }
    }

    private var ratingHeader: some View {
        let now = (
            PlayerRatings.overall(position: edit.position, skills: edit.skills),
            PlayerRatings.offense(position: edit.position, skills: edit.skills),
            PlayerRatings.defense(position: edit.position, skills: edit.skills),
            PlayerRatings.tendency(position: edit.position, skills: edit.skills)
        )
        return HStack(spacing: 5) {
            metric("综评", now.0, PlayerRatings.overall(position: baseline.position, skills: baseline.skills), large: true)
            metric("进攻", now.1, PlayerRatings.offense(position: baseline.position, skills: baseline.skills))
            metric("防守", now.2, PlayerRatings.defense(position: baseline.position, skills: baseline.skills))
            metric("整体倾向", now.3, PlayerRatings.tendency(position: baseline.position, skills: baseline.skills))
        }
        .padding(7)
        .background(LinearGradient(colors: [Theme.active, Theme.panel], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line) }
        .deskColumn().padding(.bottom, 5)
    }

    private func metric(_ title: String, _ value: Int, _ old: Int, large: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(value)").font(.system(size: large ? 25 : 20, weight: .heavy)).foregroundStyle(large ? Theme.mint : Theme.ink)
                if value != old {
                    Text(value > old ? "▲\(value - old)" : "▼\(old - value)")
                        .font(.system(size: 9, weight: .bold)).foregroundStyle(value > old ? Theme.mint : Theme.loss)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(large ? 7 : 3)
        .background(large ? Theme.soft : .clear, in: RoundedRectangle(cornerRadius: 9))
    }

    private var identityBlock: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 5) {
                avatarPreview
                    .frame(width: 84, height: 116)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.line) }
                HStack(spacing: 4) {
                    Button("换头像") { showAvatars = true }
                        .font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.mint)
                        .frame(maxWidth: .infinity).padding(.vertical, 5).background(Theme.soft, in: RoundedRectangle(cornerRadius: 7))
                    Button("默认") {
                        pendingDefault = true
                        pendingReference = nil
                        cropData = nil
                    }
                    .font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity).padding(.vertical, 5).background(Theme.chip, in: RoundedRectangle(cornerRadius: 7))
                }
            }
            VStack(spacing: 6) {
                field("姓名") { TextField("姓名", text: $edit.name) }
                field("英文名") { TextField("英文名", text: $edit.englishName) }
                HStack(spacing: 6) {
                    Menu {
                        ForEach(Position.allCases, id: \.self) { p in Button(p.code) { edit.position = p } }
                    } label: { fieldValue("位置 1", edit.position.code, arrow: true) }
                    Menu {
                        Button("无") { edit.secondaryPosition = nil }
                        ForEach(Position.allCases, id: \.self) { p in Button(p.code) { edit.secondaryPosition = p } }
                    } label: { fieldValue("位置 2", edit.secondaryPosition?.code ?? "无", arrow: true) }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(10).editorCard()
    }

    @ViewBuilder private var avatarPreview: some View {
        if let cropData, let image = UIImage(data: cropData) {
            Image(uiImage: image).resizable().scaledToFill()
        } else if let image = pendingAvatarImage {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            Text(String(edit.name.prefix(1))).font(.system(size: 30, weight: .bold)).foregroundStyle(Theme.mint)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.active)
        }
    }

    private var pendingAvatarImage: UIImage? {
        if pendingDefault { return assets.playerImage(playerID) }
        switch pendingReference {
        case .card(let id): return assets.playerImage(id)
        case .history(let path): return assets.rookieImage(path)
        case .custom(let file): return avatars.customImage(file)
        case nil: return avatars.image(for: playerID, assets: assets)
        }
    }

    private var basicInfo: some View {
        VStack(spacing: 5) {
            HStack {
                Text("基本信息").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer()
                Text(playerTeamName).font(.system(size: 9)).foregroundStyle(Theme.muted)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                numberField("年龄", $edit.age, baseline.age)
                Menu {
                    ForEach([11, 10, 9, 7, 6, 5], id: \.self) { value in
                        Button(PotentialGrade.label(for: value)) { edit.potential = value }
                    }
                } label: {
                    fieldValue("潜力", PotentialGrade.label(for: edit.potential), original: edit.potential == baseline.potential ? nil : PotentialGrade.label(for: baseline.potential), changed: edit.potential != baseline.potential, arrow: true)
                }
                Button { showLoyalty = true } label: {
                    fieldValue("忠诚", loyaltyLabel(edit.loyalty), original: edit.loyalty == baseline.loyalty ? nil : loyaltyLabel(baseline.loyalty), changed: edit.loyalty != baseline.loyalty)
                }
                numberField("球龄", $edit.yearsLeague, baseline.yearsLeague)
                numberField("薪金（万）", Binding(get: { edit.salary / 10_000 }, set: { edit.salary = $0 * 10_000 }), baseline.salary / 10_000)
                numberField("合同年限", $edit.contractYears, baseline.contractYears)
                numberField("伤病（天）", $edit.injuryState, baseline.injuryState)
                numberField("体能", $edit.energy, baseline.energy)
                Color.clear.frame(height: 1)
            }
            Text("● 队色描边 = 已修改未保存　● 点「保存」写入当前存档\n年龄 16–50 · 球龄 0–30 · 合同 0–10 年 · 伤病 0–400 天 · 体能 0–100")
                .font(.system(size: 8.5)).foregroundStyle(Theme.muted).lineSpacing(2).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10).editorCard()
    }

    private var skillsSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("各项属性").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer()
                Text("25–99 · 综评实时计算").font(.system(size: 9)).foregroundStyle(Theme.muted)
            }.padding(.bottom, 3)
            skillGroup("进攻", [("内线", \.interior), ("外线", \.perimeter), ("传球", \.passing), ("中投", \.midRange)])
            skillGroup("防守", [("篮板", \.rebounding), ("盖帽", \.block), ("抢断", \.steal)])
            skillGroup("身体与倾向", [("身体素质", \.physique), ("内线倾向", \.insideTendency), ("外线倾向", \.outsideTendency), ("中投倾向", \.midRangeTendency)])
        }
        .padding(.horizontal, 10).padding(.vertical, 7).editorCard()
    }

    private func skillGroup(_ title: String, _ rows: [(String, WritableKeyPath<PlayerSkills, Int>)]) -> some View {
        VStack(spacing: 3) {
            Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 5)
            ForEach(rows, id: \.0) { name, key in skillRow(name, key) }
        }
    }

    private func skillRow(_ title: String, _ key: WritableKeyPath<PlayerSkills, Int>) -> some View {
        let value = Binding(get: { edit.skills[keyPath: key] }, set: { edit.skills[keyPath: key] = min(99, max(25, $0)) })
        let old = baseline.skills[keyPath: key]
        let changed = value.wrappedValue != old
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.ink)
                if changed { Text("原 \(old)").font(.system(size: 8)).foregroundStyle(Theme.muted) }
            }.frame(width: 58, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.chip)
                    Capsule().fill(changed ? Theme.mint : Theme.bar).frame(width: max(2, proxy.size.width * CGFloat(value.wrappedValue) / 99))
                }
            }.frame(height: 5)
            HStack(spacing: 1) {
                Button("−") { value.wrappedValue -= 1 }
                TextField("", value: value, format: .number).keyboardType(.numberPad).multilineTextAlignment(.center).frame(width: 30)
                Button("+") { value.wrappedValue += 1 }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(changed ? Theme.mint : Theme.muted)
            .frame(width: 92, height: 24)
            .background(Theme.sub, in: RoundedRectangle(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(changed ? Theme.mint : Theme.line) }
        }.padding(.vertical, 2)
    }

    private func field<Value: View>(_ title: String, changed: Bool = false, original: String? = nil, arrow: Bool = false, @ViewBuilder value: () -> Value) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 9)).foregroundStyle(Theme.muted)
            HStack(spacing: 3) {
                value().font(.system(size: 12, weight: .semibold)).foregroundStyle(changed ? Theme.mint : Theme.ink)
                if let original { Text("原 \(original)").font(.system(size: 8.5)).foregroundStyle(Theme.muted) }
                Spacer(minLength: 0)
                if arrow { Text("›").font(.system(size: 14, weight: .regular)).foregroundStyle(Theme.muted) }
            }
        }
        .padding(.horizontal, 7).padding(.vertical, 5)
        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
        .background(Theme.sub, in: RoundedRectangle(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(changed ? Theme.mint : Theme.line) }
        .overlay(alignment: .topTrailing) {
            if changed { Circle().fill(Theme.mint).frame(width: 5, height: 5).padding(5) }
        }
    }

    private func fieldValue(_ title: String, _ value: String, original: String? = nil, changed: Bool = false, arrow: Bool = false) -> some View {
        field(title, changed: changed, original: original, arrow: arrow) { Text(value) }
    }

    private func numberField(_ title: String, _ value: Binding<Int>, _ old: Int) -> some View {
        field(title, changed: value.wrappedValue != old, original: value.wrappedValue == old ? nil : NumberFormatter.localizedString(from: NSNumber(value: old), number: .decimal)) {
            TextField("", value: value, format: .number).keyboardType(.numberPad)
        }
    }

    private var loyaltyPicker: some View {
        VStack(spacing: 4) {
            Text("忠诚").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
            Text("开档时随机为 A / B / C（和原版一样）。续约做好后（M5）起作用。")
                .font(.system(size: 9)).foregroundStyle(Theme.muted).multilineTextAlignment(.center).padding(.bottom, 3)
            ForEach([("S+", 6, "最高 · 最愿意和本队续约"), ("S", 5, ""), ("A", 4, ""), ("B", 3, ""), ("C", 2, ""), ("D", 1, "最低")], id: \.1) { item in
                let selected = edit.loyalty == item.1
                Button { edit.loyalty = item.1; showLoyalty = false } label: {
                    HStack(spacing: 10) {
                        Text(item.0).font(.system(size: 17, weight: .heavy)).foregroundStyle(selected ? Theme.mint : Theme.ink).frame(width: 30, alignment: .leading)
                        Text(item.2).font(.system(size: 10)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity, alignment: .leading)
                        Text("值 \(item.1)").font(.system(size: 9)).foregroundStyle(Theme.muted)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(selected ? Theme.soft : Theme.sub, in: RoundedRectangle(cornerRadius: 11))
                    .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(selected ? Theme.mint : Theme.line, lineWidth: selected ? 1.5 : 1) }
                }.buttonStyle(.plain)
            }
        }.padding(14).presentationDetents([.medium, .large])
    }

    private var avatarSheet: some View {
        ZStack {
            avatarPicker
                .allowsHitTesting(photo == nil && cropImage == nil)
                .accessibilityHidden(photo != nil || cropImage != nil)
            if let cropImage {
                AvatarCropView(image: cropImage, cancel: { self.cropImage = nil }) { data in
                    cropData = data
                    pendingReference = nil
                    pendingDefault = false
                    showAvatars = false
                }
            } else if photo != nil {
                VStack(spacing: 16) {
                    ProgressView("正在读取照片…")
                    Button("取消") { photo = nil }
                }
                .padding(24)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            }
        }
        .presentationDetents([.large])
        .task(id: photo) {
            guard let item = photo else { return }
            let data = try? await item.loadTransferable(type: Data.self)
            let image: UIImage? = if let data { await AvatarPhoto.decode(data) } else { nil }
            guard !Task.isCancelled, photo == item, showAvatars else { return }
            photo = nil
            cropImage = image
            photoFailed = image == nil
        }
        .alert("无法读取照片", isPresented: $photoFailed) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("请确认照片已下载到本机，或换一张图片重试。原头像未改变。")
        }
    }

    private var avatarPicker: some View {
        NavigationStack {
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    PhotosPicker(selection: $photo, matching: .images, preferredItemEncoding: .current) {
                        Text("从相册选择").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.onAccent)
                            .frame(maxWidth: .infinity).padding(8).background(Theme.mint, in: RoundedRectangle(cornerRadius: 10))
                    }
                    Button {
                        pendingDefault = true; pendingReference = nil; cropData = nil; showAvatars = false
                    } label: {
                        Text("恢复默认").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity).padding(8).background(Theme.chip, in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                Picker("头像来源", selection: $avatarTab) {
                    Text("球员卡").tag("球员卡")
                    Text("历史球员").tag("历史球员")
                    Text("我的图片").tag("我的图片")
                }.pickerStyle(.segmented)
                TextField("搜索姓名", text: $avatarSearch)
                    .font(.system(size: 11)).padding(8).background(Theme.sub, in: RoundedRectangle(cornerRadius: 9))
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 8) {
                        if avatarTab == "球员卡" {
                            ForEach(season.players.filter {
                                assets.manifest?.players[String($0.id)] != nil
                                    && (avatarSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(avatarSearch)
                                        || $0.englishName.localizedCaseInsensitiveContains(avatarSearch))
                            }, id: \.id) { player in
                                avatarTile(name: player.name, image: assets.playerImage(player.id), selected: selectedAvatar == .card(player.id)) {
                                    pendingReference = .card(player.id); pendingDefault = false; cropData = nil; showAvatars = false
                                }
                            }
                        } else if avatarTab == "历史球员" {
                            if let rookies = assets.manifest?.rookies, !rookies.isEmpty {
                                ForEach(rookies.keys.sorted().filter { $0.localizedCaseInsensitiveContains(avatarSearch) }, id: \.self) { name in
                                    if let path = rookies[name], let image = assets.rookieImage(path) {
                                        avatarTile(name: name, image: image, selected: selectedAvatar == .history(path)) {
                                            pendingReference = .history(path); pendingDefault = false; cropData = nil; showAvatars = false
                                        }
                                    }
                                }
                            } else {
                                Text("未下载重生素材 · 请到「更多」→「素材包导入」")
                                    .font(.system(size: 10)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity).padding()
                            }
                        } else {
                            ForEach(avatars.customFiles, id: \.self) { file in
                                avatarTile(name: "我的图片", image: avatars.customImage(file), selected: selectedAvatar == .custom(file)) {
                                    pendingReference = .custom(file); pendingDefault = false; cropData = nil; showAvatars = false
                                }
                            }
                        }
                    }
                }
            }.padding(12).background(Theme.background)
                .navigationTitle("换头像").navigationBarTitleDisplayMode(.inline)
        }
    }

    private var selectedAvatar: AvatarReference {
        if pendingDefault { return .card(playerID) }
        return pendingReference ?? avatars.reference(for: playerID) ?? .card(playerID)
    }

    private func avatarTile(name: String, image: UIImage?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Group {
                    if let image { Image(uiImage: image).resizable().scaledToFill() }
                    else { Color.clear }
                }
                .frame(height: 78).frame(maxWidth: .infinity).clipped()
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(selected ? Theme.mint : .clear, lineWidth: 2) }
                Text(name).font(.system(size: 8)).foregroundStyle(Theme.ink).lineLimit(1)
            }.padding(2)
        }.buttonStyle(.plain)
    }

    private func loyaltyLabel(_ value: Int) -> String {
        LoyaltyGrade.label(for: value)
    }

    private func cancel() {
        if edit != baseline || pendingReference != nil || pendingDefault || cropData != nil { discard = true }
        else { dismiss() }
    }

    private func save() async {
        guard await game.editPlayer(playerID, edit) else { return }
        do {
            if pendingDefault { try avatars.set(nil, for: playerID) }
            else if let pendingReference { try avatars.set(pendingReference, for: playerID) }
            else if let cropData { try avatars.setCustom(cropData, for: playerID) }
            dismiss()
        } catch { game.message = error.localizedDescription }
    }

    private static func sampleCropImage() -> UIImage {
        let size = CGSize(width: 400, height: 539)
        return UIGraphicsImageRenderer(size: size).image { context in
            let rect = CGRect(origin: .zero, size: size)
            let colors = [UIColor(red: 0.20, green: 0.24, blue: 0.30, alpha: 1).cgColor,
                          UIColor(red: 0.06, green: 0.08, blue: 0.10, alpha: 1).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 400, y: 539), options: [])
            UIColor(red: 0.79, green: 0.60, blue: 0.45, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 145, y: 80, width: 110, height: 130)).fill()
            UIColor(Theme.mint).setFill()
            UIBezierPath(roundedRect: CGRect(x: 75, y: 230, width: 250, height: 330), cornerRadius: 92).fill()
            UIColor.white.withAlphaComponent(0.18).setStroke()
            UIBezierPath(rect: rect.insetBy(dx: 12, dy: 12)).stroke()
        }
    }
}

private extension View {
    func editorCard() -> some View {
        background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line) }
    }
}

@MainActor
private struct AvatarCropView: View {
    let image: UIImage
    let cancel: () -> Void
    let save: (Data) -> Void
    @State private var encodingFailed = false
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var baseScale: CGFloat = 1
    @State private var baseOffset: CGSize = .zero
    @State private var frameWidth: CGFloat = 240

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("取消", action: cancel).font(.system(size: 13)).foregroundStyle(Theme.muted)
                    .accessibilityIdentifier("cancel-avatar-crop")
                Spacer()
                Text("调整头像").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer()
                Button("完成") {
                    if let data = crop().pngData() { save(data) }
                    else { encodingFailed = true }
                }
                    .font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 14).padding(.vertical, 5).background(Theme.mint, in: Capsule())
            }.padding(.horizontal, 16).frame(height: 42)
            Text("拖动、双指缩放，把球员放进卡片框里")
                .font(.system(size: 10)).foregroundStyle(Theme.muted).padding(.vertical, 8)
            GeometryReader { geometry in
                let width = min(geometry.size.width * 0.68, 250)
                let height = width * 539 / 400
                ZStack {
                    Color.black
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: width, height: height).scaleEffect(scale).offset(offset)
                        .clipped()
                        .gesture(MagnificationGesture().onChanged { scale = min(4, max(1, baseScale * $0)) }.onEnded { _ in baseScale = scale })
                        .simultaneousGesture(DragGesture().onChanged {
                            offset = CGSize(width: baseOffset.width + $0.translation.width, height: baseOffset.height + $0.translation.height)
                        }.onEnded { _ in baseOffset = offset })
                    RoundedRectangle(cornerRadius: 10).strokeBorder(.white, lineWidth: 1.5)
                        .frame(width: width, height: height).allowsHitTesting(false)
                        .onAppear { frameWidth = width }
                }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
            }.background(.black)
            Text("只存在本机，不写进存档和仓库")
                .font(.system(size: 9)).foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity).padding(.vertical, 14).background(Theme.background)
        }
        .background(Theme.background.ignoresSafeArea())
        .alert("无法生成头像，请换一张照片重试", isPresented: $encodingFailed) {
            Button("知道了", role: .cancel) {}
        }
    }

    private func crop() -> UIImage {
        let size = CGSize(width: 400, height: 539)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            let fit = max(size.width / image.size.width, size.height / image.size.height) * scale
            let width = image.size.width * fit
            let height = image.size.height * fit
            let dx = offset.width * size.width / frameWidth
            let dy = offset.height * size.width / frameWidth
            image.draw(in: CGRect(x: (size.width - width) / 2 + dx, y: (size.height - height) / 2 + dy, width: width, height: height))
        }
    }
}
