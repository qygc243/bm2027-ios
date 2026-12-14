#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Foundation
import XCTest
@testable import BMCore

final class AssetPackTests: XCTestCase {
    func testManifestAndCategoryPaths() throws {
        let manifest = try fixtureManifest()
        XCTAssertEqual(manifest.version, "test-1")
        XCTAssertEqual(AssetCategory.players.paths(in: manifest), ["players/one.webp", "players/two.webp"])
        XCTAssertEqual(AssetCategory.rookies.paths(in: manifest), ["players/rookie.webp"])
        XCTAssertEqual(AssetCategory.coaches.paths(in: manifest), ["coaches/one.png"])
        XCTAssertEqual(
            AssetCategory.logos.paths(in: manifest),
            [
                "logos/2023/one.png", "logos/2023/two.png",
                "logos/1984/one.png", "logos/1984/two.png",
                "logos/free-agent.png", "logos/league.png",
                "ui/trophy.png", "ui/badge.png"
            ]
        )
    }

    func testPlanDownloadsChangesDeletesAndSkipsMissingRemotePaths() throws {
        let manifest = try fixtureManifest()
        var remote = fixtureBlobs
        let selected: Set<AssetCategory> = [.players, .coaches, .logos]
        let required = requiredPaths(manifest: manifest, remote: remote, categories: selected)
        let fresh = AssetPackStore.plan(remote: remote, manifest: manifest, categories: selected, local: [:])
        XCTAssertEqual(fresh.toDownload, required.sorted())
        XCTAssertEqual(fresh.neededCount, required.count)
        XCTAssertEqual(fresh.downloadBytes, required.reduce(0) { $0 + (remote[$1]?.size ?? 0) })
        XCTAssertEqual(fresh.categorySummaries[.players]?.count, 2)

        let identical = Dictionary(uniqueKeysWithValues: required.compactMap { path in
            remote[path].map { (path, $0.sha) }
        })
        let unchanged = AssetPackStore.plan(remote: remote, manifest: manifest,
                                            categories: selected, local: identical)
        XCTAssertTrue(unchanged.toDownload.isEmpty)
        XCTAssertTrue(unchanged.toDelete.isEmpty)

        var changedLocal = identical
        changedLocal["players/one.webp"] = "old-sha"
        let changed = AssetPackStore.plan(remote: remote, manifest: manifest,
                                          categories: selected, local: changedLocal)
        XCTAssertEqual(changed.toDownload, ["players/one.webp"])
        XCTAssertEqual(changed.downloadBytes, remote["players/one.webp"]?.size ?? 0)

        let withoutPlayers = AssetPackStore.plan(remote: remote, manifest: manifest,
                                                 categories: [.coaches, .logos], local: identical)
        XCTAssertEqual(withoutPlayers.toDelete, ["players/one.webp", "players/two.webp"])

        remote.removeValue(forKey: "players/two.webp")
        let missing = AssetPackStore.plan(remote: remote, manifest: manifest,
                                          categories: [.players], local: [:])
        XCTAssertFalse(missing.toDownload.contains("players/two.webp"))
        XCTAssertEqual(missing.neededCount, 2)
    }

    func testSyncPersistsFilesHeadersAndOnlyChangedBlobIsRedownloaded() async throws {
        let manifestData = try fixtureManifestData()
        var files = fixtureFileData
        StubAssetURLProtocol.setHandler { request in
            Self.response(for: request, manifestData: manifestData, files: files, truncated: false)
        }

        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let session = URLSession(configuration: stubConfiguration())
        let store = AssetPackStore(root: root, client: GitHubAssetClient(session: session))
        let source = fixtureSource()
        let selected: Set<AssetCategory> = [.players, .logos]
        let progressTotals = ProgressValues()

        try await store.sync(source: source, categories: selected) { done, total, _, _ in
            progressTotals.append(done, total)
        }

        let playerURL = await store.fileURL(player: 1)
        let teamURL = await store.fileURL(team: 1, era: "nba-2023")
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(playerURL)), files["players/one.webp"])
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(teamURL)), files["logos/2023/one.png"])

        let savedState = await store.installedState()
        XCTAssertEqual(savedState?.owner, "test-owner")
        XCTAssertEqual(savedState?.repo, "asset-pack")
        XCTAssertEqual(savedState?.categories, selected)
        XCTAssertNotNil(savedState?.shas["pack.json"])
        XCTAssertFalse(progressTotals.values.isEmpty)
        let initialRequests = StubAssetURLProtocol.requests
        XCTAssertTrue(initialRequests.contains {
            $0.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-token"
        })
        XCTAssertTrue(initialRequests.contains {
            $0.value(forHTTPHeaderField: "Accept") == "application/vnd.github.raw+json"
        })
        XCTAssertTrue(initialRequests.contains {
            $0.value(forHTTPHeaderField: "Accept") == "application/vnd.github+json"
                && $0.value(forHTTPHeaderField: "X-GitHub-Api-Version") == "2022-11-28"
        })

        StubAssetURLProtocol.clearRequests()
        progressTotals.clear()
        try await store.sync(source: source, categories: selected) { done, total, _, _ in
            progressTotals.append(done, total)
        }
        XCTAssertTrue(progressTotals.values.isEmpty)
        XCTAssertFalse(StubAssetURLProtocol.requests.contains {
            $0.url?.path.hasPrefix("/repos/test-owner/asset-pack/contents/players/") == true
        })

        StubAssetURLProtocol.clearRequests()
        files["players/one.webp"] = Data("changed".utf8)
        try await store.sync(source: source, categories: selected) { _, _, _, _ in }
        let changedRequests = StubAssetURLProtocol.requests.filter {
            $0.url?.path == "/repos/test-owner/asset-pack/contents/players/one.webp"
        }
        XCTAssertEqual(changedRequests.count, 1)
        let usage = await store.installedUsage()
        XCTAssertEqual(usage.count, savedState?.shas.count)
        try FileManager.default.removeItem(at: XCTUnwrap(playerURL))
        let remaining = await store.installedUsage()
        XCTAssertEqual(remaining.count, usage.count - 1)
        XCTAssertEqual(usage.bytes - remaining.bytes, files["players/one.webp"]?.count)
    }

    func testUnauthorizedNotFoundAndTruncatedTreeErrors() async throws {
        let manifestData = try fixtureManifestData()
        let files = fixtureFileData

        await assertError(.unauthorized) {
            StubAssetURLProtocol.setHandler { _ in (401, Data()) }
            let store = self.stubStore()
            _ = try await store.checkRemote(source: self.fixtureSource())
        }
        await assertError(.notFound) {
            StubAssetURLProtocol.setHandler { _ in (404, Data()) }
            let store = self.stubStore()
            _ = try await store.checkRemote(source: self.fixtureSource())
        }
        await assertError(.truncatedTree) {
            StubAssetURLProtocol.setHandler { request in
                Self.response(for: request, manifestData: manifestData, files: files, truncated: true)
            }
            let store = self.stubStore()
            _ = try await store.checkRemote(source: self.fixtureSource())
        }
    }

    func testFileURLLookupsRequireManifestAndInstalledFiles() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try fixtureManifestData()
        try FileManager.default.createDirectory(at: root.appendingPathComponent("players"),
                                                withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("logos/2023"),
                                                withIntermediateDirectories: true)
        try manifest.write(to: root.appendingPathComponent("pack.json"))
        try Data("player".utf8).write(to: root.appendingPathComponent("players/one.webp"))
        try Data("logo".utf8).write(to: root.appendingPathComponent("logos/2023/one.png"))

        let store = AssetPackStore(root: root)
        let playerURL = await store.fileURL(player: 1)
        let teamURL = await store.fileURL(team: 1, era: "nba-2023")
        let missingPlayerURL = await store.fileURL(player: 99)
        let missingCoachURL = await store.fileURL(coach: 1)
        XCTAssertEqual(playerURL?.lastPathComponent, "one.webp")
        XCTAssertEqual(teamURL?.lastPathComponent, "one.png")
        XCTAssertNil(missingPlayerURL)
        XCTAssertNil(missingCoachURL)
    }

    private func fixtureManifest() throws -> AssetManifest {
        try JSONDecoder().decode(AssetManifest.self, from: fixtureManifestData())
    }

    private func fixtureManifestData() throws -> Data {
        let json = """
        {
          "format": 1,
          "id": "fixture",
          "name": "Fixture",
          "version": "test-1",
          "defaultLogoEra": "nba-2023",
          "logos": {
            "nba-2023": {"1": "logos/2023/one.png", "2": "logos/2023/two.png"},
            "nba-1984": {"1": "logos/1984/one.png", "2": "logos/1984/two.png"}
          },
          "freeAgentLogo": "logos/free-agent.png",
          "leagueLogo": "logos/league.png",
          "players": {"1": "players/one.webp", "2": "players/one.webp", "3": "players/two.webp"},
          "rookies": {"1": "players/rookie.webp"},
          "coaches": {"1": "coaches/one.png"},
          "trophies": {"gold": "ui/trophy.png"},
          "badges": {"1": "ui/badge.png"}
        }
        """
        return Data(json.utf8)
    }

    private var fixtureFileData: [String: Data] {
        [
            "players/one.webp": Data("player-one".utf8),
            "players/two.webp": Data("player-two".utf8),
            "players/rookie.webp": Data("rookie".utf8),
            "coaches/one.png": Data("coach".utf8),
            "logos/2023/one.png": Data("team-one".utf8),
            "logos/2023/two.png": Data("team-two".utf8),
            "logos/1984/one.png": Data("old-one".utf8),
            "logos/1984/two.png": Data("old-two".utf8),
            "logos/free-agent.png": Data("free-agent".utf8),
            "logos/league.png": Data("league".utf8),
            "ui/trophy.png": Data("trophy".utf8),
            "ui/badge.png": Data("badge".utf8)
        ]
    }

    private var fixtureBlobs: [String: RemoteBlob] {
        var blobs: [String: RemoteBlob] = ["pack.json": RemoteBlob(sha: "pack-sha", size: 8)]
        for (index, entry) in fixtureFileData.sorted(by: { $0.key < $1.key }).enumerated() {
            blobs[entry.key] = RemoteBlob(sha: "sha-\(index)", size: entry.value.count)
        }
        return blobs
    }

    private func requiredPaths(
        manifest: AssetManifest,
        remote: [String: RemoteBlob],
        categories: Set<AssetCategory>
    ) -> Set<String> {
        var paths = Set(["pack.json"])
        for category in categories {
            paths.formUnion(category.paths(in: manifest))
        }
        return Set(paths.filter { remote[$0] != nil })
    }

    private func fixtureSource() -> AssetSource {
        AssetSource(owner: "test-owner", repo: "asset-pack", token: "fixture-token")
    }

    private func temporaryRoot() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("AssetPackTests-\(UUID().uuidString)", isDirectory: true)
    }

    private func stubConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubAssetURLProtocol.self]
        return configuration
    }

    private func stubStore() -> AssetPackStore {
        let session = URLSession(configuration: stubConfiguration())
        return AssetPackStore(root: temporaryRoot(), client: GitHubAssetClient(session: session))
    }

    private func assertError(
        _ expected: AssetPackError,
        operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            XCTFail("Expected \(expected)")
        } catch {
            XCTAssertEqual(error as? AssetPackError, expected)
        }
    }

    private static func response(
        for request: URLRequest,
        manifestData: Data,
        files: [String: Data],
        truncated: Bool
    ) -> (Int, Data) {
        guard let path = request.url?.path else { return (400, Data()) }
        if path.hasSuffix("/git/trees/main") {
            if truncated {
                return (200, Data(#"{"truncated":true,"tree":[]}"#.utf8))
            }
            var blobs = ["pack.json": RemoteBlob(sha: "pack-sha", size: manifestData.count)]
            for (assetPath, data) in files {
                blobs[assetPath] = RemoteBlob(sha: data.base64EncodedString(), size: data.count)
            }
            return (200, treeData(blobs))
        }
        if path.hasSuffix("/contents/pack.json") {
            return (200, manifestData)
        }
        let prefix = "/repos/test-owner/asset-pack/contents/"
        guard path.hasPrefix(prefix) else { return (404, Data()) }
        let assetPath = String(path.dropFirst(prefix.count))
        return files[assetPath].map { (200, $0) } ?? (404, Data())
    }

    private static func treeData(_ blobs: [String: RemoteBlob]) -> Data {
        let entries: [[String: Any]] = blobs.map { path, blob in
            ["path": path, "type": "blob", "sha": blob.sha, "size": blob.size]
        }
        let object: [String: Any] = ["truncated": false, "tree": entries]
        return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }
}

private final class StubAssetURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var handler: ((URLRequest) -> (Int, Data))?
    private static var recordedRequests: [URLRequest] = []

    static var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recordedRequests
    }

    static func setHandler(_ newHandler: @escaping (URLRequest) -> (Int, Data)) {
        lock.lock()
        handler = newHandler
        recordedRequests = []
        lock.unlock()
    }

    static func clearRequests() {
        lock.lock()
        recordedRequests = []
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        let handler = Self.handler
        Self.recordedRequests.append(request)
        Self.lock.unlock()
        guard let handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        let (status, data) = handler(request)
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
                                             headerFields: ["Content-Type": "application/json"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class ProgressValues: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [(Int, Int)] = []

    var values: [(Int, Int)] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func append(_ done: Int, _ total: Int) {
        lock.lock()
        storage.append((done, total))
        lock.unlock()
    }

    func clear() {
        lock.lock()
        storage.removeAll()
        lock.unlock()
    }
}
