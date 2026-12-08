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
    private let root = URL.applicationSupportDirectory
    private var manifestURL: URL { root.appendingPathComponent("avatars.json") }
    private var customURL: URL { root.appendingPathComponent("custom_avatars", isDirectory: true) }

    init() {
        if let data = try? Data(contentsOf: manifestURL),
           let decoded = try? JSONDecoder().decode([String: AvatarReference].self, from: data) {
            references = decoded
        }
    }

    func reference(for playerID: Int) -> AvatarReference? { references[String(playerID)] }
    var customFiles: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: customURL.path).filter { $0.hasSuffix(".png") }) ?? []
    }
    func image(for playerID: Int, imageID: Int? = nil, assets: AssetLibrary) -> UIImage? {
        switch reference(for: playerID) {
        case .card(let id): return assets.playerImage(id)
        case .history(let path): return assets.rookieImage(path)
        case .custom(let file):
            guard let data = try? Data(contentsOf: customURL.appendingPathComponent(file)) else { return nil }
            return UIImage(data: data)
        case nil: return assets.playerImage(playerID, imageID: imageID)
        }
    }

    func set(_ reference: AvatarReference?, for playerID: Int) throws {
        references[String(playerID)] = reference
        try persist()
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
