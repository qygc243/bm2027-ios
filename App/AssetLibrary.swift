import BMCore
import Foundation
import Security
import SwiftUI
import UIKit

struct AssetDownloadProgress: Equatable {
    let doneFiles: Int
    let totalFiles: Int
    let doneBytes: Int
    let totalBytes: Int
}

@MainActor
final class AssetLibrary: ObservableObject {
    @Published private(set) var manifest: AssetManifest?
    @Published private(set) var state: AssetPackState?
    @Published private(set) var remoteSummary: RemoteSummary?
    @Published private(set) var hasToken: Bool
    @Published private(set) var errorMessage: String?
    @Published private(set) var isDownloading = false
    @Published private(set) var progress: AssetDownloadProgress?
    @Published private(set) var localBytes = 0
    @Published private(set) var localFileCount = 0
    @Published var repository: String {
        didSet { UserDefaults.standard.set(repository, forKey: "assetRepository") }
    }
    @Published var logoEra: String {
        didSet { UserDefaults.standard.set(logoEra, forKey: "assetLogoEra") }
    }

    private let root: URL
    private let store: AssetPackStore
    private let imageCache = NSCache<NSString, UIImage>()
    private var missingImages: Set<String> = []
    private var seasonImageIDs: [Int: Int] = [:]
    private var seasonUsesLegacy2025IDs = true
    private var token: String?
    private var syncTask: Task<Void, Never>?

    init() {
        root = URL.applicationSupportDirectory.appendingPathComponent("AssetPack", isDirectory: true)
        store = AssetPackStore(root: root)
        repository = UserDefaults.standard.string(forKey: "assetRepository") ?? "qygc243/bm2027-assets"
        logoEra = UserDefaults.standard.string(forKey: "assetLogoEra") ?? "nba-2023"
        token = AssetTokenKeychain.load()
        hasToken = token != nil
        imageCache.totalCostLimit = 48 * 1024 * 1024
        imageCache.countLimit = 256
        Task { await reloadInstalled() }
    }

    var maskedToken: String? {
        guard let token, !token.isEmpty else { return nil }
        let prefix = String(token.prefix(4))
        let suffix = String(token.suffix(4))
        return "\(prefix)••••••\(suffix)"
    }

    func saveToken(_ value: String) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try AssetTokenKeychain.save(trimmed)
        token = trimmed
        hasToken = true
        errorMessage = nil
    }

    func checkRemote(categories: Set<AssetCategory>) async {
        guard let source = makeSource() else {
            errorMessage = "请填写 owner/repo 和 GitHub 只读令牌。"
            return
        }
        errorMessage = nil
        do {
            let summary = try await store.checkRemote(source: source, categories: categories)
            remoteSummary = summary
        } catch {
            errorMessage = message(for: error)
        }
    }

    func sync(categories: Set<AssetCategory>) {
        guard let source = makeSource() else {
            errorMessage = "请填写 owner/repo 和 GitHub 只读令牌。"
            return
        }
        guard !isDownloading else { return }
        isDownloading = true
        errorMessage = nil
        progress = AssetDownloadProgress(doneFiles: 0, totalFiles: 0, doneBytes: 0, totalBytes: 0)
        syncTask = Task {
            do {
                try await store.sync(source: source, categories: categories) { [weak self] done, total, bytes, totalBytes in
                    Task { @MainActor in
                        self?.progress = AssetDownloadProgress(doneFiles: done, totalFiles: total,
                                                               doneBytes: bytes, totalBytes: totalBytes)
                    }
                }
                await reloadInstalled()
                await checkRemote(categories: categories)
            } catch is CancellationError {
                await reloadInstalled()
            } catch {
                await reloadInstalled()
                errorMessage = message(for: error)
            }
            isDownloading = false
            syncTask = nil
        }
    }

    func cancelSync() {
        syncTask?.cancel()
    }

    func removePack() async {
        do {
            try await store.remove()
            manifest = nil
            state = nil
            localBytes = 0
            localFileCount = 0
            remoteSummary = nil
            imageCache.removeAllObjects()
            missingImages.removeAll()
        } catch {
            errorMessage = message(for: error)
        }
    }

    func setLogoEra(_ era: String) {
        logoEra = era
    }

    func teamLogo(_ id: Int) -> UIImage? {
        guard let path = manifest?.logos[logoEra]?[String(id)] else { return nil }
        return image(at: path)
    }

    func bindSeason(_ season: Season?) {
        let map: [Int: Int]
        let isLegacy: Bool
        if let season {
            var next: [Int: Int] = [:]
            next.reserveCapacity(season.players.count)
            for p in season.players {
                if let im = p.imageID {
                    next[p.id] = im
                }
            }
            map = next
            isLegacy = (season.scenarioID == EraScenarioCatalog.defaultScenarioID)
        } else {
            map = [:]
            isLegacy = true
        }
        if seasonImageIDs != map || seasonUsesLegacy2025IDs != isLegacy {
            seasonImageIDs = map
            seasonUsesLegacy2025IDs = isLegacy
            objectWillChange.send()
        }
    }

    func scenarioImage(_ player: Player, scenarioID: String) -> UIImage? {
        if let code = player.imageID { return playerImageByCode(code) }
        guard scenarioID == EraScenarioCatalog.defaultScenarioID,
              let path = manifest?.players[String(player.id)] else { return nil }
        return image(at: path)
    }

    func playerImage(_ id: Int, imageID explicitImageID: Int? = nil) -> UIImage? {
        if let explicitImageID {
            return playerImageByCode(explicitImageID)
        }
        if let mapped = seasonImageIDs[id] {
            return playerImageByCode(mapped)
        }
        if seasonUsesLegacy2025IDs, let path = manifest?.players[String(id)], let img = image(at: path) {
            return img
        }
        return nil
    }

    func playerImageByCode(_ imageCode: Int) -> UIImage? {
        guard imageCode > 0, imageCode != 5001 else { return nil }
        let padded = String(format: "players/IMG%04d.png", imageCode)
        if imageCode >= 1000 { return image(at: padded) }
        return image(at: padded) ?? image(at: "players/IMG\(imageCode).png")
    }

    func rookieImage(_ path: String) -> UIImage? {
        guard manifest?.rookies.values.contains(path) == true else { return nil }
        return image(at: path)
    }

    func coachImage(_ id: Int) -> UIImage? {
        guard let path = manifest?.coaches[String(id)] else { return nil }
        return image(at: path)
    }

    func categorySummary(_ category: AssetCategory) -> AssetCategorySummary? {
        remoteSummary?.plan.categorySummaries[category]
    }

    private func makeSource() -> AssetSource? {
        guard let token, !token.isEmpty else { return nil }
        let components = repository.split(separator: "/", omittingEmptySubsequences: false)
        guard components.count == 2, !components.contains(where: \.isEmpty) else { return nil }
        return AssetSource(owner: String(components[0]), repo: String(components[1]), token: token)
    }

    private func reloadInstalled() async {
        manifest = await store.installedManifest()
        state = await store.installedState()
        imageCache.removeAllObjects()
        missingImages.removeAll()
        if UserDefaults.standard.string(forKey: "assetLogoEra") == nil,
           let defaultEra = manifest?.defaultLogoEra {
            logoEra = defaultEra
        }
        let usage = await store.installedUsage()
        localBytes = usage.bytes
        localFileCount = usage.count
    }

    private func image(at path: String) -> UIImage? {
        let cacheKey = path as NSString
        if let image = imageCache.object(forKey: cacheKey) { return image }
        guard !missingImages.contains(path), let url = fileURL(path: path) else { return nil }
        guard let image = UIImage(contentsOfFile: url.path) else {
            if !isDownloading && !FileManager.default.fileExists(atPath: url.path) {
                missingImages.insert(path)
            }
            return nil
        }
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        imageCache.setObject(image, forKey: cacheKey, cost: cost)
        return image
    }

    private func fileURL(path: String) -> URL? {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !path.hasPrefix("/"), !path.contains("\\"),
              !components.isEmpty,
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { return nil }
        return components.reduce(root) { url, component in
            url.appendingPathComponent(String(component), isDirectory: false)
        }
    }

    private func message(for error: Error) -> String {
        guard let error = error as? AssetPackError else { return "网络错误" }
        switch error {
        case .unauthorized: return "令牌无效或已过期"
        case .notFound: return "找不到仓库，或令牌没有访问权限"
        case .rateLimited: return "请求太多，请稍后再试"
        case .truncatedTree, .badManifest: return "素材包格式不对"
        case .http: return "网络错误"
        }
    }
}

private enum AssetTokenKeychain {
    private static let service = "com.bm2027.personal.assets"
    private static let account = "github"

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = Data(token.utf8)
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }
}
