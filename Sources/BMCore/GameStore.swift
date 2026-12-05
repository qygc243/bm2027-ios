import Foundation

public actor GameStore {
    private struct Save: Codable {
        let version: Int
        let season: Season
    }

    private let url: URL
    private var current: Season?

    public init(url: URL) { self.url = url }

    public func load() throws -> Season {
        if let current { return current }
        do {
            let saved = try JSONDecoder().decode(Save.self, from: Data(contentsOf: url))
            guard saved.version == 2 else { throw GameError.unsupportedSave }
            current = saved.season
            return saved.season
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            let season = try Season(roster: .bundled())
            try persist(season)
            return season
        }
    }

    public func simulate(through day: Int) throws -> (season: Season, result: GameResult?) {
        var season = try load()
        let result = try season.simulate(through: day)
        try persist(season)
        return (season, result)
    }

    public func setRotation(_ slots: [RotationSlot]) throws -> Season {
        var season = try load()
        try season.setRotation(slots, for: season.userTeamID)
        try persist(season)
        return season
    }

    public func submit(_ offer: TradeOffer) throws -> (season: Season, accepted: Bool) {
        var season = try load()
        let accepted = try season.submit(offer)
        if accepted { try persist(season) }
        return (season, accepted)
    }

    private func persist(_ season: Season) throws {
        let data = try JSONEncoder().encode(Save(version: 2, season: season))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        current = season
    }
}
