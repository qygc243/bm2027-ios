import BMCore
import Foundation
import SwiftUI
import UIKit

enum AvatarReference: Codable, Equatable {
    case card(Int)
    case history(String)
    case custom(String)
}

@MainActor
final class AvatarStore: ObservableObject {
    @Published private var references: [String: AvatarReference] = [:]
    @Published private var namespace: String?
    private let root: URL
    private var manifestURL: URL { root.appendingPathComponent("avatars.json") }
    private var customURL: URL { root.appendingPathComponent("custom_avatars", isDirectory: true) }
    private let images = NSCache<NSString, UIImage>()

    init(root: URL = .applicationSupportDirectory) {
        self.root = root
        images.countLimit = 24
        if let data = try? Data(contentsOf: manifestURL),
           let decoded = try? JSONDecoder().decode([String: AvatarReference].self, from: data) {
            references = decoded
        }
    }

    func bindSeason(_ season: Season?, slot: SaveSlot = .first) {
        let prefix = slot == .first ? "" : "slot-\(slot.rawValue):"
        let next = season.map { prefix + $0.avatarNamespace.uuidString }
        guard namespace != next else { return }
        namespace = next
        guard let season, slot == .first else { return }
        let legacy = references.keys.compactMap(Int.init)
        guard !legacy.isEmpty else { return }
        let active = Set(season.players.map(\.id))
        var migrated = references
        for id in legacy {
            let ref = migrated.removeValue(forKey: String(id))
            if active.contains(id), migrated[key(id)] == nil { migrated[key(id)] = ref }
        }
        references = migrated
        try? persist()
    }

    private func key(_ playerID: Int) -> String {
        "\(namespace ?? "unbound"):\(playerID)"
    }

    func reference(for playerID: Int) -> AvatarReference? { references[key(playerID)] }
    var customFiles: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: customURL.path).filter { $0.hasSuffix(".png") }) ?? []
    }
    func image(for playerID: Int, imageID: Int? = nil, assets: AssetLibrary) -> UIImage? {
        switch reference(for: playerID) {
        case .card(let id): return assets.playerImage(id)
        case .history(let path): return assets.rookieImage(path)
        case .custom(let file): return customImage(file)
        case nil: return assets.playerImage(playerID, imageID: imageID)
        }
    }

    func customImage(_ file: String) -> UIImage? {
        if let cached = images.object(forKey: file as NSString) { return cached }
        guard let image = UIImage(contentsOfFile: customURL.appendingPathComponent(file).path) else { return nil }
        images.setObject(image, forKey: file as NSString)
        return image
    }

    func set(_ reference: AvatarReference?, for playerID: Int) throws {
        let previous = references
        references[key(playerID)] = reference
        do { try persist() } catch {
            references = previous
            throw error
        }
    }

    func setCustom(_ data: Data, for playerID: Int) throws {
        try FileManager.default.createDirectory(at: customURL, withIntermediateDirectories: true)
        let file = "\(UUID().uuidString).png"
        try data.write(to: customURL.appendingPathComponent(file), options: .atomic)
        try set(.custom(file), for: playerID)
    }

    private func persist() throws {
        let data = try JSONEncoder().encode(references)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try data.write(to: manifestURL, options: .atomic)
        objectWillChange.send()
    }
}
