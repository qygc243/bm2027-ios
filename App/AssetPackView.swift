import BMCore
import SwiftUI

@MainActor
struct AssetPackView: View {
    @EnvironmentObject private var assets: AssetLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var tokenInput = ""
    @State private var selectedCategories: Set<AssetCategory> = [.players, .coaches, .logos]
    @State private var confirmingRemoval = false
    @State private var localError: String?
    @State private var isUpToDate = false

    private let logoEras = ["nba-1984", "nba-1996", "nba-2003", "nba-2008", "nba-2018", "nba-2023"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                statusCard
                repositoryCard
                contentsCard
                logoEraPicker
                if let progress = assets.progress, assets.isDownloading {
                    progressCard(progress)
                }
                if let message = localError ?? assets.errorMessage {
                    Text(message)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.loss)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .deskCard()
                }
                primaryAction
                if isUpToDate {
                    Text("已是最新")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity)
                }
                if assets.state != nil {
                    Button(role: .destructive) {
                        confirmingRemoval = true
                    } label: {
                        Label("删除素材", systemImage: "trash")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 42)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.loss)
                }
                Text("下载后存在本机，可随时检查更新或删除。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.background)
        .scrollIndicators(.hidden)
        .navigationTitle("素材包")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    dismiss()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("更多")
                    }
                }
                .foregroundStyle(Theme.mint)
            }
        }
        .confirmationDialog("删除本机素材？", isPresented: $confirmingRemoval, titleVisibility: .visible) {
            Button("删除素材", role: .destructive) {
                Task { await assets.removePack() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("此操作只删除本机文件，不影响私人素材仓库。")
        }
        .onAppear {
            if assets.hasToken && assets.remoteSummary == nil {
                Task { _ = await checkRemoteAndShowStatus() }
            }
        }
    }

    private var statusCard: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text("状态")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                if let state = assets.state {
                    Text("已导入 · 版本 \(state.manifestVersion)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text("\(assets.localFileCount) 个文件 · \(megabytes(assets.localBytes)) MB")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                } else {
                    Text("未导入")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text("没有素材时显示队名缩写和球员姓名首字")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 0)
            if let summary = assets.remoteSummary, summary.updateAvailable {
                Badge(title: assets.state == nil ? "未导入" : "有更新", warm: true)
            }
        }
        .padding(12)
        .deskCard()
    }

    private var repositoryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("私人仓库")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
            TextField("owner/repo", text: $assets.repository)
                .font(.system(size: 12, weight: .medium))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(11)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
            VStack(alignment: .leading, spacing: 5) {
                SecureField(assets.maskedToken ?? "GitHub 只读令牌", text: $tokenInput)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(11)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 10))
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
                Text("只读，保存在钥匙串")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            if !tokenInput.isEmpty {
                Button("保存令牌并检查仓库") {
                    saveAndCheck()
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.mint)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(12)
        .deskCard()
    }

    private var contentsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("下载内容")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
            categoryRow(.players, title: "现役球员头像")
            Divider().overlay(Theme.line)
            categoryRow(.coaches, title: "教练头像")
            Divider().overlay(Theme.line)
            categoryRow(.logos, title: "队徽（6 个年代）")
            Divider().overlay(Theme.line)
            categoryRow(.rookies, title: "重生模式历史球员（以后用）")
        }
        .deskCard()
    }

    private var logoEraPicker: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("队徽年代")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
            HStack(spacing: 5) {
                ForEach(logoEras, id: \.self) { era in
                    let selected = assets.logoEra == era
                    Button {
                        assets.setLogoEra(era)
                    } label: {
                        Text(String(era.suffix(4)))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(selected ? Theme.onAccent : Theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 31)
                            .background(selected ? Theme.mint : Theme.panel, in: Capsule())
                            .overlay { Capsule().strokeBorder(selected ? Theme.accentBorder : Theme.line) }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 2)
    }

    private var primaryAction: some View {
        Button {
            if assets.isDownloading {
                assets.cancelSync()
            } else {
                startOrCheck()
            }
        } label: {
            HStack(spacing: 8) {
                if assets.isDownloading {
                    ProgressView().tint(Theme.onAccent)
                }
                Text(primaryTitle)
                    .font(.system(size: 13, weight: .bold))
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .foregroundStyle(Theme.onAccent)
            .background(Theme.mint, in: RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(.plain)
        .disabled(!assets.isDownloading && !assets.hasToken && tokenInput.isEmpty)
        .opacity(!assets.isDownloading && !assets.hasToken && tokenInput.isEmpty ? 0.5 : 1)
    }

    private var primaryTitle: String {
        if assets.isDownloading { return "取消" }
        guard assets.hasToken || !tokenInput.isEmpty else { return "输入令牌后检查素材包" }
        guard let summary = assets.remoteSummary else { return "检查仓库并下载" }
        if !summary.updateAvailable { return "检查更新" }
        let plan = summary.plan
        if assets.state == nil {
            return "下载 \(megabytes(plan.downloadBytes)) MB"
        }
        return "更新 \(plan.toDownload.count) 个文件 · \(megabytes(plan.downloadBytes)) MB"
    }

    private func categoryRow(_ category: AssetCategory, title: String) -> some View {
        let selected = selectedCategories.contains(category)
        let summary = assets.categorySummary(category)
        let detail = summary.map { "\($0.count.formatted()) 张 · \(megabytes($0.bytes)) MB" } ?? "—"
        return Button {
            if selected {
                selectedCategories.remove(category)
            } else {
                selectedCategories.insert(category)
            }
            if assets.hasToken {
                Task { _ = await checkRemoteAndShowStatus() }
            }
        } label: {
            HStack(spacing: 9) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text(detail)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: selected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(selected ? Theme.mint : Theme.muted)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 55)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func progressCard(_ progress: AssetDownloadProgress) -> some View {
        let fraction = progress.totalBytes == 0
            ? 0
            : min(1, Double(progress.doneBytes) / Double(progress.totalBytes))
        return VStack(alignment: .leading, spacing: 7) {
            Text("已下载 \(progress.doneFiles) / \(progress.totalFiles) 个文件 · \(megabytes(progress.doneBytes)) / \(megabytes(progress.totalBytes)) MB")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.ink)
            ProgressView(value: fraction)
                .tint(Theme.mint)
        }
        .padding(12)
        .deskCard()
    }

    private func saveAndCheck() {
        do {
            try assets.saveToken(tokenInput)
            tokenInput = ""
            localError = nil
            Task { _ = await checkRemoteAndShowStatus() }
        } catch {
            localError = "无法将令牌保存到钥匙串"
        }
    }

    private func startOrCheck() {
        if !tokenInput.isEmpty {
            do {
                try assets.saveToken(tokenInput)
                tokenInput = ""
            } catch {
                localError = "无法将令牌保存到钥匙串"
                return
            }
        }
        Task {
            guard let summary = await checkRemoteAndShowStatus() else { return }
            if summary.updateAvailable {
                isUpToDate = false
                assets.sync(categories: selectedCategories)
            }
        }
    }

    private func checkRemoteAndShowStatus() async -> RemoteSummary? {
        isUpToDate = false
        await assets.checkRemote(categories: selectedCategories)
        guard assets.errorMessage == nil, let summary = assets.remoteSummary else { return nil }
        isUpToDate = assets.state?.manifestVersion == summary.manifest.version
            && summary.plan.toDownload.isEmpty
            && summary.plan.toDelete.isEmpty
        return summary
    }

    private func megabytes(_ bytes: Int) -> String {
        (Double(bytes) / 1_000_000).formatted(.number.precision(.fractionLength(1)))
    }
}
