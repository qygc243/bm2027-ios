import BMCore
import PhotosUI
import SwiftUI
import UIKit

enum PlayerEditorScene: String {
    case basic, skills, loyalty, avatar, crop
}

@MainActor
struct PlayerEditorView: View {
    let playerID: Int
    let season: Season
    let team: Team
    let scene: PlayerEditorScene
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss
    @State private var edit: PlayerEdit
    @State private var baseline: PlayerEdit
    @State private var showLoyalty = false
    @State private var showAvatars = false
    @State private var showCrop = false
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
        _edit = State(initialValue: PlayerEdit(player))
        _baseline = State(initialValue: PlayerEdit(player))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("取消") { cancel() }.foregroundStyle(Theme.muted)
                Spacer()
                Text("编辑球员").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer()
                Button("保存") { Task { await save() } }.fontWeight(.bold).foregroundStyle(Theme.mint)
            }
            .padding(.horizontal, 16).frame(height: 46)
            ratingHeader
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        avatarCard.id("basic")
                        basicFields
                        skillsSection.id("skills")
                        Button("还原全部修改") { edit = baseline; pendingReference = nil; pendingDefault = false; cropData = nil }
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.mint)
                            .frame(maxWidth: .infinity).padding(12).deskCard()
                    }.padding(14).frame(maxWidth: 540).frame(maxWidth: .infinity)
                }.scrollIndicators(.hidden)
                .onAppear {
                    if scene == .skills { proxy.scrollTo("skills", anchor: .top) }
                    if scene == .loyalty { showLoyalty = true }
                    if scene == .avatar { showAvatars = true }
                    if scene == .crop { cropImage = assets.playerImage(playerID); showCrop = cropImage != nil }
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(isPresented: $showLoyalty) { loyaltyPicker }
        .sheet(isPresented: $showAvatars) { avatarPicker }
        .fullScreenCover(isPresented: $showCrop) {
            if let cropImage { AvatarCropView(image: cropImage) { cropData = $0; showCrop = false } }
        }
        .onChange(of: photo) { item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    cropImage = image
                    showAvatars = false
                    await Task.yield()
                    showCrop = true
                }
            }
        }
        .confirmationDialog("放弃修改？", isPresented: $discard, titleVisibility: .visible) {
            Button("放弃修改", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        }
    }

    private var ratingHeader: some View {
        let ratings = (
            PlayerRatings.overall(position: edit.position, skills: edit.skills),
            PlayerRatings.offense(position: edit.position, skills: edit.skills),
            PlayerRatings.defense(position: edit.position, skills: edit.skills),
            PlayerRatings.tendency(position: edit.position, skills: edit.skills)
        )
        return HStack(spacing: 0) {
            score("综评", ratings.0, old: PlayerRatings.overall(position: baseline.position, skills: baseline.skills))
            score("进攻", ratings.1, old: PlayerRatings.offense(position: baseline.position, skills: baseline.skills))
            score("防守", ratings.2, old: PlayerRatings.defense(position: baseline.position, skills: baseline.skills))
            score("整体倾向", ratings.3, old: PlayerRatings.tendency(position: baseline.position, skills: baseline.skills))
        }.padding(.vertical, 10).background(Theme.panel).overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
    }

    private func score(_ title: String, _ value: Int, old: Int) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
            Text("\(value)").font(.system(size: 19, weight: .heavy)).foregroundStyle(Theme.mint)
            if value != old { Text(value > old ? "▲\(value-old)" : "▼\(old-value)").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.mint) }
        }.frame(maxWidth: .infinity)
    }

    private var avatarCard: some View {
        HStack(spacing: 12) {
            Button { showAvatars = true } label: {
                Group {
                    if let cropData, let image = UIImage(data: cropData) { Image(uiImage: image).resizable().scaledToFill() }
                    else if let image = avatars.image(for: playerID, assets: assets) { Image(uiImage: image).resizable().scaledToFill() }
                    else { Text(String(edit.name.prefix(1))).foregroundStyle(Theme.mint).font(.system(size: 30, weight: .bold)).frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.active) }
                }.frame(width: 76, height: 102).clipped().clipShape(RoundedRectangle(cornerRadius: 9))
            }.buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 5) {
                Text(edit.name).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.ink)
                Text(edit.englishName).font(.system(size: 10)).foregroundStyle(Theme.muted)
                Button("换头像") { showAvatars = true }.font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.mint)
            }
            Spacer()
        }.padding(11).deskCard()
    }

    private var basicFields: some View {
        VStack(spacing: 9) {
            editField("姓名", text: $edit.name)
            editField("英文名", text: $edit.englishName)
            HStack {
                Menu { ForEach(Position.allCases, id: \.self) { p in Button(p.code) { edit.position = p } } } label: { fieldLabel("位置 1", edit.position.code) }
                Menu { Button("无") { edit.secondaryPosition = nil }; ForEach(Position.allCases, id: \.self) { p in Button(p.code) { edit.secondaryPosition = p } } } label: { fieldLabel("位置 2", edit.secondaryPosition?.code ?? "无") }
            }
            HStack {
                numberField("年龄", value: $edit.age)
                Menu { ForEach([11,10,9,7,6,5], id: \.self) { v in Button(PotentialGrade.label(for: v)) { edit.potential = v } } } label: { fieldLabel("潜力", PotentialGrade.label(for: edit.potential)) }
                Button { showLoyalty = true } label: { fieldLabel("忠诚", ["D","C","B","A","S","S+"][min(5,max(0,edit.loyalty-1))]) }
            }
            HStack {
                numberField("球龄", value: $edit.yearsLeague)
                numberField("薪金（万）", value: Binding(get: { edit.salary / 10_000 }, set: { edit.salary = $0 * 10_000 }))
                numberField("合同年限", value: $edit.contractYears)
            }
            HStack { numberField("伤病（天）", value: $edit.injuryState); numberField("体能", value: $edit.energy) }
        }.padding(11).deskCard()
    }

    private var skillsSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("进攻").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.muted)
            skill("内线", \.interior); skill("外线", \.perimeter); skill("传球", \.passing); skill("中投", \.midRange)
            Text("防守").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.muted).padding(.top, 5)
            skill("篮板", \.rebounding); skill("盖帽", \.block); skill("抢断", \.steal)
            Text("身体与倾向").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.muted).padding(.top, 5)
            skill("身体素质", \.physique); skill("内线倾向", \.insideTendency); skill("外线倾向", \.outsideTendency); skill("中投倾向", \.midRangeTendency)
        }.padding(11).deskCard()
    }

    private func skill(_ title: String, _ key: WritableKeyPath<PlayerSkills, Int>) -> some View {
        let binding = Binding(get: { edit.skills[keyPath: key] }, set: { edit.skills[keyPath: key] = min(99,max(25,$0)) })
        let old = baseline.skills[keyPath: key]
        return HStack {
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.ink).frame(width: 75, alignment: .leading)
            Button("−") { binding.wrappedValue -= 1 }.foregroundStyle(Theme.muted)
            TextField("", value: binding, format: .number).keyboardType(.numberPad).multilineTextAlignment(.center).frame(width: 42).padding(4).overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(binding.wrappedValue == old ? Theme.line : Theme.mint) }
            Button("+") { binding.wrappedValue += 1 }.foregroundStyle(Theme.mint)
            Spacer()
            if binding.wrappedValue != old { Text("原 \(old)").font(.system(size: 9)).foregroundStyle(Theme.mint) }
        }.padding(.vertical, 3)
    }

    private func editField(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 3) { Text(title).font(.system(size: 9)).foregroundStyle(Theme.muted); TextField(title, text: text).font(.system(size: 12, weight: .medium)).padding(8).overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.line) } }
    }
    private func numberField(_ title: String, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 3) { Text(title).font(.system(size: 9)).foregroundStyle(Theme.muted); TextField(title, value: value, format: .number).keyboardType(.numberPad).font(.system(size: 11, weight: .semibold)).padding(8).overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.line) } }.frame(maxWidth: .infinity)
    }
    private func fieldLabel(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) { Text(title).font(.system(size: 9)).foregroundStyle(Theme.muted); Text(value).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.ink).frame(maxWidth: .infinity, alignment: .leading).padding(8).overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.line) } }.frame(maxWidth: .infinity)
    }
    private var loyaltyPicker: some View {
        VStack(spacing: 8) {
            Text("忠诚").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
            ForEach(Array([("S+",6),("S",5),("A",4),("B",3),("C",2),("D",1)].enumerated()), id: \.offset) { _, item in
                let (label, value) = item
                Button { edit.loyalty = value; showLoyalty = false } label: { Text(label).frame(maxWidth: .infinity).padding(10).background(edit.loyalty == value ? Theme.mint : Theme.panel, in: RoundedRectangle(cornerRadius: 9)).foregroundStyle(edit.loyalty == value ? Theme.onAccent : Theme.ink) }
            }
        }.padding(18).presentationDetents([.medium])
    }
    private var avatarPicker: some View {
        NavigationStack {
            ScrollView {
                Picker("头像来源", selection: $avatarTab) {
                    Text("球员卡").tag("球员卡")
                    Text("历史球员").tag("历史球员")
                    Text("我的图片").tag("我的图片")
                }.pickerStyle(.segmented).padding(.horizontal)
                if avatarTab != "我的图片" {
                    TextField("搜索姓名或英文名", text: $avatarSearch).font(.system(size: 12))
                        .padding(10).background(Theme.panel, in: RoundedRectangle(cornerRadius: 8)).padding(.horizontal)
                }
                Group {
                if avatarTab == "球员卡" {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 70))]) {
                        ForEach(season.players.filter {
                            assets.manifest?.players[String($0.id)] != nil
                                && (avatarSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(avatarSearch)
                                    || $0.englishName.localizedCaseInsensitiveContains(avatarSearch))
                        }, id: \.id) { player in
                            Button { pendingReference = .card(player.id); showAvatars = false } label: { VStack { PlayerCard(playerID: player.id, name: player.name, width: 58); Text(player.name).font(.system(size: 9)).foregroundStyle(Theme.ink) } }
                        }
                    }
                } else if avatarTab == "历史球员" {
                    if let rookies = assets.manifest?.rookies, !rookies.isEmpty {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 70))]) {
                            ForEach(rookies.keys.sorted().filter { $0.localizedCaseInsensitiveContains(avatarSearch) }, id: \.self) { name in
                                if let path = rookies[name], let image = assets.rookieImage(path) {
                                    Button { pendingReference = .history(path); showAvatars = false } label: {
                                        VStack { Image(uiImage: image).resizable().scaledToFill().frame(width: 58, height: 78).clipped(); Text(name).font(.system(size: 9)).foregroundStyle(Theme.ink) }
                                    }
                                }
                            }
                        }
                    } else { Text("未下载重生素材 · 请到「更多」→「素材包导入」").font(.system(size: 11)).foregroundStyle(Theme.muted).padding() }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 70))]) {
                        ForEach(avatars.customFiles, id: \.self) { file in
                            if let data = try? Data(contentsOf: URL.applicationSupportDirectory.appendingPathComponent("custom_avatars").appendingPathComponent(file)),
                               let image = UIImage(data: data) {
                                Button { pendingReference = .custom(file); showAvatars = false } label: { Image(uiImage: image).resizable().scaledToFill().frame(width: 58, height: 78).clipped() }
                            }
                        }
                    }
                }
                }.padding()
                PhotosPicker("从相册选择", selection: $photo, matching: .images).padding()
                Button("恢复默认") { pendingDefault = true; pendingReference = nil; showAvatars = false }.foregroundStyle(Theme.mint)
            }.background(Theme.background).navigationTitle("换头像").navigationBarTitleDisplayMode(.inline)
        }
    }
    private func cancel() { if edit != baseline || pendingReference != nil || cropData != nil || pendingDefault { discard = true } else { dismiss() } }
    private func save() async {
        guard await game.editPlayer(playerID, edit) else { return }
        do {
            if pendingDefault { try avatars.set(nil, for: playerID) }
            else if let pendingReference { try avatars.set(pendingReference, for: playerID) }
            else if let cropData { try avatars.setCustom(cropData, for: playerID) }
            dismiss()
        } catch { game.message = error.localizedDescription }
    }
}

@MainActor
private struct AvatarCropView: View {
    let image: UIImage
    let save: (Data) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var baseScale: CGFloat = 1
    @State private var baseOffset: CGSize = .zero
    var body: some View {
        VStack {
            HStack { Button("取消") { dismiss() }; Spacer(); Text("相册图裁切"); Spacer(); Button("完成") { save(crop().pngData() ?? Data()) }.foregroundStyle(Theme.mint) }.padding()
            GeometryReader { geo in
                Image(uiImage: image).resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.width * 539 / 400).scaleEffect(scale).offset(offset).clipped()
                    .gesture(MagnificationGesture().onChanged { scale = min(4,max(1,baseScale*$0)) }.onEnded { _ in baseScale = scale })
                    .simultaneousGesture(DragGesture().onChanged { offset = CGSize(width: baseOffset.width+$0.translation.width,height: baseOffset.height+$0.translation.height) }.onEnded { _ in baseOffset = offset })
            }.frame(height: UIScreen.main.bounds.width * 539 / 400).clipped().padding()
            Text("双指缩放 · 拖动调整").font(.system(size: 10)).foregroundStyle(Theme.muted)
            Spacer()
        }.background(Theme.background.ignoresSafeArea())
    }
    private func crop() -> UIImage {
        let size = CGSize(width: 400, height: 539)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            let fit = max(size.width / image.size.width, size.height / image.size.height)
            let w = image.size.width * fit * scale, h = image.size.height * fit * scale
            image.draw(in: CGRect(x: (size.width-w)/2 + offset.width, y: (size.height-h)/2 + offset.height, width: w, height: h))
        }
    }
}
