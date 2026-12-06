import Foundation

public actor GameStore {
    private struct Save: Codable {
        let version: Int
        let season: Season
    }

    private struct SaveHeader: Decodable {
        let version: Int
    }

    private let url: URL
    private var current: Season?

    public init(url: URL) { self.url = url }

    public func load() throws -> Season {
        if let current { return current }
        do {
            let data = try Data(contentsOf: url)
            let header = try JSONDecoder().decode(SaveHeader.self, from: data)
            guard header.version == 4 else { throw GameError.unsupportedSave }
            let saved = try JSONDecoder().decode(Save.self, from: data)
            current = saved.season
            return saved.season
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            let season = try Season(roster: .bundled())
            try persist(season)
            return season
        }
    }

    public func simulateNextDay() throws -> DayReport {
        var season = try load()
        let report = try season.simulateNextDay()
        current = season
        return report
    }

    public func save() throws -> Season {
        let season = try load()
        try persist(season)
        return season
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

    public func editPlayer(_ id: Int, _ edit: PlayerEdit) throws -> Season {
        var season = try load()
        try season.editPlayer(id, edit)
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
        let data = try JSONEncoder().encode(Save(version: 4, season: season))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        current = season
    }
}
