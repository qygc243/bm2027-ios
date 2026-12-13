#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Foundation

public struct AssetManifest: Codable, Equatable, Sendable {
    public let format: Int
    public let id: String
    public let name: String
    public let version: String
    public let defaultLogoEra: String
    public let logos: [String: [String: String]]
    public let freeAgentLogo: String
    public let leagueLogo: String
    public let players: [String: String]
    public let rookies: [String: String]
    public let coaches: [String: String]
    public let trophies: [String: String]
    public let badges: [String: String]
}

public enum AssetCategory: String, CaseIterable, Codable, Hashable, Sendable {
    case players
    case coaches
    case logos
    case rookies

    public func paths(in manifest: AssetManifest) -> Set<String> {
        switch self {
        case .players:
            return Set(manifest.players.values)
        case .coaches:
            return Set(manifest.coaches.values)
        case .rookies:
            return Set(manifest.rookies.values)
        case .logos:
            var paths = Set(manifest.logos.values.flatMap { $0.values })
            paths.insert(manifest.freeAgentLogo)
            paths.insert(manifest.leagueLogo)
            paths.formUnion(manifest.trophies.values)
            paths.formUnion(manifest.badges.values)
            return paths
        }
    }
}

public struct AssetSource: Sendable {
    public let owner: String
    public let repo: String
    public let ref: String
    public let token: String

    public init(owner: String, repo: String, ref: String = "main", token: String) {
        self.owner = owner
        self.repo = repo
        self.ref = ref
        self.token = token
    }
}

public enum AssetPackError: Error, Equatable, Sendable {
    case unauthorized
    case notFound
    case rateLimited
    case truncatedTree
    case badManifest
    case http(Int)
}

public struct RemoteBlob: Equatable, Sendable {
    public let sha: String
    public let size: Int

    public init(sha: String, size: Int) {
        self.sha = sha
        self.size = size
    }
}

public struct AssetCategorySummary: Equatable, Sendable {
    public let count: Int
    public let bytes: Int

    public init(count: Int, bytes: Int) {
        self.count = count
        self.bytes = bytes
    }
}

public struct AssetPlan: Equatable, Sendable {
    public let toDownload: [String]
    public let toDelete: [String]
    public let downloadBytes: Int
    public let neededCount: Int
    public let categorySummaries: [AssetCategory: AssetCategorySummary]
}

public struct AssetPackState: Codable, Equatable, Sendable {
    public let owner: String
    public let repo: String
    public let manifestVersion: String
    public let categories: Set<AssetCategory>
    public let shas: [String: String]
    public let updatedAt: Date
}

public struct RemoteSummary: Sendable {
    public let manifest: AssetManifest
    public let plan: AssetPlan
    public let updateAvailable: Bool
}

public struct GitHubAssetClient: @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func tree(source: AssetSource) async throws -> [String: RemoteBlob] {
        let url = try endpoint(
            source: source,
            segments: ["git", "trees", source.ref],
            query: [URLQueryItem(name: "recursive", value: "1")]
        )
        var request = URLRequest(url: url)
        addHeaders(to: &request, source: source, accept: "application/vnd.github+json")
        let data = try await responseData(for: request)
        let response = try JSONDecoder().decode(TreeResponse.self, from: data)
        guard !response.truncated else { throw AssetPackError.truncatedTree }

        var blobs: [String: RemoteBlob] = [:]
        for entry in response.tree where entry.type == "blob" {
            guard let sha = entry.sha, let size = entry.size else {
                throw AssetPackError.http(502)
            }
            blobs[entry.path] = RemoteBlob(sha: sha, size: size)
        }
        return blobs
    }

    public func file(source: AssetSource, path: String) async throws -> Data {
        guard isSafeAssetPath(path) else { throw AssetPackError.badManifest }
        let fileSegments = path.split(separator: "/").map(String.init)
        let url = try endpoint(source: source, segments: ["contents"] + fileSegments,
                               query: [URLQueryItem(name: "ref", value: source.ref)])
        var request = URLRequest(url: url)
        addHeaders(to: &request, source: source, accept: "application/vnd.github.raw+json")
        return try await responseData(for: request)
    }

    private func endpoint(source: AssetSource, segments: [String],
                          query: [URLQueryItem] = []) throws -> URL {
        guard !source.owner.isEmpty, !source.repo.isEmpty, !segments.contains(where: \.isEmpty) else {
            throw AssetPackError.notFound
        }
        let componentsToEncode = [source.owner, source.repo] + segments
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let encoded = componentsToEncode.map { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.github.com"
        components.percentEncodedPath = "/repos/" + encoded.joined(separator: "/")
        components.queryItems = query
        guard let url = components.url else { throw AssetPackError.notFound }
        return url
    }

    private func addHeaders(to request: inout URLRequest, source: AssetSource, accept: String) {
        request.setValue("Bearer \(source.token)", forHTTPHeaderField: "Authorization")
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
    }

    private func responseData(for request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw AssetPackError.http(502)
        }
        switch response.statusCode {
        case 200..<300:
            return data
        case 401:
            throw AssetPackError.unauthorized
        case 404:
            throw AssetPackError.notFound
        case 403, 429:
            throw AssetPackError.rateLimited
        default:
            throw AssetPackError.http(response.statusCode)
        }
    }

    private struct TreeResponse: Decodable {
        let truncated: Bool
        let tree: [TreeEntry]
    }

    private struct TreeEntry: Decodable {
        let path: String
        let type: String
        let sha: String?
        let size: Int?
    }
}

public actor AssetPackStore {
    private let root: URL
    private let client: GitHubAssetClient
    private var manifest: AssetManifest?
    private var state: AssetPackState?
    private let fileManager = FileManager.default

    public init(root: URL, client: GitHubAssetClient = GitHubAssetClient()) {
        self.root = root
        self.client = client
        manifest = Self.readManifest(root: root)
        state = Self.readState(root: root)
    }

    public func installedManifest() -> AssetManifest? {
        manifest
    }

    public func installedState() -> AssetPackState? {
        state
    }

    public func installedUsage() -> AssetCategorySummary {
        guard let state else { return AssetCategorySummary(count: 0, bytes: 0) }
        var bytes = 0
        var count = 0
        for path in state.shas.keys {
            guard let url = fileURL(path: path),
                  let attributes = try? fileManager.attributesOfItem(atPath: url.path),
                  let size = attributes[.size] as? Int else { continue }
            count += 1
            bytes += size
        }
        return AssetCategorySummary(count: count, bytes: bytes)
    }

    public func checkRemote(
        source: AssetSource,
        categories: Set<AssetCategory>? = nil
    ) async throws -> RemoteSummary {
        let remote = try await loadRemote(source: source)
        let selected = categories ?? state?.categories ?? [.players, .coaches, .logos]
        let plan = Self.plan(remote: remote.tree, manifest: remote.manifest,
                             categories: selected, local: localShas)
        let versionChanged = state?.manifestVersion != remote.manifest.version
        return RemoteSummary(
            manifest: remote.manifest,
            plan: plan,
            updateAvailable: versionChanged || !plan.toDownload.isEmpty || !plan.toDelete.isEmpty
        )
    }

    public func sync(
        source: AssetSource,
        categories: Set<AssetCategory>,
        progress: @Sendable (_ doneFiles: Int, _ totalFiles: Int, _ doneBytes: Int, _ totalBytes: Int) -> Void
    ) async throws {
        try Task.checkCancellation()
        let remotePackage = try await loadRemote(source: source)
        let remote = remotePackage.tree
        let remoteManifest = remotePackage.manifest
        let startingShas = localShas
        let plan = Self.plan(remote: remote, manifest: remoteManifest,
                             categories: categories, local: startingShas)
        let neededPaths = Self.neededPaths(remote: remote, manifest: remoteManifest, categories: categories)
        var shas = startingShas
        var iterator = plan.toDownload.makeIterator()
        var doneFiles = 0
        var doneBytes = 0

        do {
            try await withThrowingTaskGroup(of: (String, Data).self) { group in
                for _ in 0..<min(6, plan.toDownload.count) {
                    if let path = iterator.next() {
                        let client = self.client
                        group.addTask {
                            (path, try await client.file(source: source, path: path))
                        }
                    }
                }

                while let (path, data) = try await group.next() {
                    try Task.checkCancellation()
                    guard let destination = fileURL(path: path) else {
                        throw AssetPackError.badManifest
                    }
                    try fileManager.createDirectory(at: destination.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
                    try data.write(to: destination, options: .atomic)
                    shas[path] = remote[path]?.sha
                    doneFiles += 1
                    doneBytes += data.count
                    progress(doneFiles, plan.toDownload.count, doneBytes, plan.downloadBytes)

                    if doneFiles.isMultiple(of: 50) {
                        let partial = makeState(source: source, manifest: remoteManifest,
                                                categories: categories, shas: shas)
                        try persist(partial)
                    }

                    if let nextPath = iterator.next() {
                        let client = self.client
                        group.addTask {
                            (nextPath, try await client.file(source: source, path: nextPath))
                        }
                    }
                }
            }
        } catch {
            let partial = makeState(source: source, manifest: remoteManifest,
                                    categories: categories, shas: shas)
            try? persist(partial)
            throw error
        }

        for path in plan.toDelete {
            guard let url = fileURL(path: path) else { continue }
            if fileManager.fileExists(atPath: url.path) {
                try fileManager.removeItem(at: url)
            }
            shas.removeValue(forKey: path)
        }

        for path in neededPaths {
            if let blob = remote[path], fileURL(path: path).map({ fileManager.fileExists(atPath: $0.path) }) == true {
                shas[path] = blob.sha
            }
        }

        manifest = remoteManifest
        let updated = makeState(source: source, manifest: remoteManifest,
                                categories: categories, shas: shas)
        try persist(updated)
    }

    public func remove() throws {
        if fileManager.fileExists(atPath: root.path) {
            try fileManager.removeItem(at: root)
        }
        state = nil
        manifest = nil
    }

    public func fileURL(player id: Int) -> URL? {
        guard let path = manifest?.players[String(id)] else { return nil }
        return existingFileURL(path: path)
    }

    public func fileURL(coach id: Int) -> URL? {
        guard let path = manifest?.coaches[String(id)] else { return nil }
        return existingFileURL(path: path)
    }

    public func fileURL(team id: Int, era: String) -> URL? {
        guard let path = manifest?.logos[era]?[String(id)] else { return nil }
        return existingFileURL(path: path)
    }

    public static func plan(
        remote: [String: RemoteBlob],
        manifest: AssetManifest,
        categories: Set<AssetCategory>,
        local: [String: String]
    ) -> AssetPlan {
        let needed = neededPaths(remote: remote, manifest: manifest, categories: categories)
        let toDownload = needed.filter { local[$0] != remote[$0]?.sha }.sorted()
        let toDelete = local.keys.filter { !needed.contains($0) }.sorted()
        let downloadBytes = toDownload.reduce(0) { total, path in
            total + (remote[path]?.size ?? 0)
        }
        var summaries: [AssetCategory: AssetCategorySummary] = [:]
        for category in AssetCategory.allCases {
            let paths = category.paths(in: manifest).filter { remote[$0] != nil }
            let uniquePaths = Set(paths)
            let bytes = uniquePaths.reduce(0) { total, path in
                total + (remote[path]?.size ?? 0)
            }
            summaries[category] = AssetCategorySummary(count: uniquePaths.count, bytes: bytes)
        }
        return AssetPlan(toDownload: toDownload, toDelete: toDelete,
                         downloadBytes: downloadBytes, neededCount: needed.count,
                         categorySummaries: summaries)
    }

    private var localShas: [String: String] {
        guard let state else { return [:] }
        return state.shas.filter { path, _ in
            guard let url = fileURL(path: path) else { return false }
            return fileManager.fileExists(atPath: url.path)
        }
    }

    private func loadRemote(source: AssetSource) async throws -> (tree: [String: RemoteBlob], manifest: AssetManifest) {
        let tree = try await client.tree(source: source)
        let data = try await client.file(source: source, path: "pack.json")
        let decoded: AssetManifest
        do {
            decoded = try JSONDecoder().decode(AssetManifest.self, from: data)
        } catch {
            throw AssetPackError.badManifest
        }
        guard decoded.format == 1, Self.manifestPathsAreSafe(decoded) else {
            throw AssetPackError.badManifest
        }
        return (tree, decoded)
    }

    private static func neededPaths(
        remote: [String: RemoteBlob],
        manifest: AssetManifest,
        categories: Set<AssetCategory>
    ) -> Set<String> {
        var paths: Set<String> = ["pack.json"]
        for category in categories {
            paths.formUnion(category.paths(in: manifest))
        }
        return Set(paths.filter { remote[$0] != nil && isSafeAssetPath($0) })
    }

    private static func manifestPathsAreSafe(_ manifest: AssetManifest) -> Bool {
        var paths = AssetCategory.allCases.reduce(into: Set<String>()) { result, category in
            result.formUnion(category.paths(in: manifest))
        }
        paths.insert("pack.json")
        return paths.allSatisfy(isSafeAssetPath)
    }

    private func makeState(
        source: AssetSource,
        manifest: AssetManifest,
        categories: Set<AssetCategory>,
        shas: [String: String]
    ) -> AssetPackState {
        AssetPackState(owner: source.owner, repo: source.repo, manifestVersion: manifest.version,
                       categories: categories, shas: shas, updatedAt: Date())
    }

    private func persist(_ newState: AssetPackState) throws {
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(newState)
        try data.write(to: root.appendingPathComponent("state.json"), options: .atomic)
        state = newState
    }

    private func fileURL(path: String) -> URL? {
        guard isSafeAssetPath(path) else { return nil }
        return path.split(separator: "/").reduce(root) { url, component in
            url.appendingPathComponent(String(component), isDirectory: false)
        }
    }

    private func existingFileURL(path: String) -> URL? {
        guard let url = fileURL(path: path), fileManager.fileExists(atPath: url.path) else { return nil }
        return url
    }

    private static func readManifest(root: URL) -> AssetManifest? {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("pack.json")) else { return nil }
        return try? JSONDecoder().decode(AssetManifest.self, from: data)
    }

    private static func readState(root: URL) -> AssetPackState? {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("state.json")) else { return nil }
        return try? JSONDecoder().decode(AssetPackState.self, from: data)
    }
}

private func isSafeAssetPath(_ path: String) -> Bool {
    guard !path.isEmpty, !path.hasPrefix("/"), !path.contains("\\") else { return false }
    let components = path.split(separator: "/", omittingEmptySubsequences: false)
    return !components.isEmpty && components.allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
}
