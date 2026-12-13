import Foundation

public enum SaveSlot: Int, CaseIterable, Identifiable, Sendable {
    case first = 1, second, third
    public var id: Int { rawValue }

    func file(relativeTo original: URL) -> URL {
        self == .first ? original : original.appendingPathExtension("slot-\(rawValue)")
    }
}

public struct SaveSlotInfo: Identifiable, Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case empty, unreadable, occupied(SavePreview)
    }
    public let id: SaveSlot
    public let state: State
    public var preview: SavePreview? {
        if case .occupied(let preview) = state { return preview }
        return nil
    }
}

public struct SavePreview: Codable, Equatable, Sendable {
    public let version: Int
    public let teamID: Int
    public let teamCode: String
    public let teamCity: String
    public let teamName: String
    public let startYear: Int
    public let phaseTitle: String
    public let day: Int
    public let wins: Int
    public let losses: Int
    public let archiveCount: Int
    public let difficulty: LeagueDifficulty
    public let salaryCap: Int
    public let byteCount: Int

    public var seasonLabel: String {
        "\(startYear)-\(String(format: "%02d", (startYear + 1) % 100))"
    }

    public var formattedSize: String {
        if byteCount >= 1_048_576 {
            return String(format: "%.1f MB", Double(byteCount) / 1_048_576.0)
        }
        let kb = max(1, Int((Double(byteCount) / 1024.0).rounded()))
        return "\(kb) KB"
    }

    public var defaultFileName: String {
        "BM2027_\(teamCode)_\(seasonLabel).bm2027"
    }

    public init(
        version: Int,
        league: League,
        byteCount: Int
    ) {
        let season = league.season
        let team = season.team(season.userTeamID)
        let record = season.records[season.userTeamID] ?? TeamRecord(teamID: season.userTeamID)
        self.version = version
        self.teamID = season.userTeamID
        self.teamCode = team?.code ?? "NBA"
        self.teamCity = team?.city ?? ""
        self.teamName = team?.name ?? "球队"
        self.startYear = season.leagueCalendar.startYear
        self.phaseTitle = Self.phaseDisplayName(season.phase)
        self.day = season.day
        self.wins = record.wins
        self.losses = record.losses
        self.archiveCount = league.history.count
        self.difficulty = season.difficulty
        self.salaryCap = season.salaryCap
        self.byteCount = byteCount
    }

    private static func phaseDisplayName(_ phase: SeasonPhase) -> String {
        switch phase {
        case .regularSeason: "常规赛"
        case .playIn: "附加赛"
        case .playoffs: "季后赛"
        case .lottery: "乐透抽签"
        case .renewals: "续约期"
        case .draft: "选秀大会"
        case .freeAgency: "自由市场"
        case .complete: "休赛期"
        }
    }
}

public struct SaveSnapshot: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let createdAt: Date
    public let preview: SavePreview
    public let fileName: String

    public init(id: String, title: String, createdAt: Date, preview: SavePreview, fileName: String) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.preview = preview
        self.fileName = fileName
    }
}
