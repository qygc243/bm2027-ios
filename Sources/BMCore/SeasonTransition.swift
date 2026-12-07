import Foundation

public struct RetireeEntry: Codable, Equatable, Identifiable, Sendable {
    public let playerID: Int
    public let name: String
    public let position: Position
    public let age: Int
    public let rating: Int
    public let yearsLeague: Int
    public let lastTeamID: Int?
    public let becameCoach: Bool
    public let hallOfFame: Bool

    public var id: Int { playerID }
}

public struct RetiredCoachEntry: Codable, Equatable, Identifiable, Sendable {
    public let coachID: Int
    public let name: String
    public let age: Int
    public let formerTeamID: Int?
    public let techLevel: Int
    public let techDev: Int

    public var id: Int { coachID }
}

public struct UserTeamRatingChange: Codable, Equatable, Identifiable, Sendable {
    public let playerID: Int
    public let from: Int
    public let to: Int

    public var id: Int { playerID }
    public var delta: Int { to - from }
}

public struct UserCoachReview: Codable, Equatable, Sendable {
    public let coachID: Int
    public let name: String
    public let techLevelDelta: Int
    public let techDevDelta: Int
    public let wins: Int
    public let expectedWins: Double
    public let playoffWins: Int
}

public struct SeasonTransitionReport: Codable, Equatable, Sendable {
    public internal(set) var retirees: [RetireeEntry]
    public internal(set) var hallOfFame: [Int]
    public internal(set) var newCoachesFromPlayers: [Int]
    public internal(set) var retiredCoaches: [RetiredCoachEntry]
    public internal(set) var generatedCoaches: Int
    public internal(set) var userTeamRatingChanges: [UserTeamRatingChange]
    public internal(set) var userCoachReview: UserCoachReview?
    public internal(set) var userCoachRetired: Bool
    public internal(set) var potentialElevenBeforePlayoffReward: Int?
    public internal(set) var potentialElevenAfterPlayoffReward: Int?

    public init(
        retirees: [RetireeEntry] = [],
        hallOfFame: [Int] = [],
        newCoachesFromPlayers: [Int] = [],
        retiredCoaches: [RetiredCoachEntry] = [],
        generatedCoaches: Int = 0,
        userTeamRatingChanges: [UserTeamRatingChange] = [],
        userCoachReview: UserCoachReview? = nil,
        userCoachRetired: Bool = false,
        potentialElevenBeforePlayoffReward: Int? = nil,
        potentialElevenAfterPlayoffReward: Int? = nil
    ) {
        self.retirees = retirees
        self.hallOfFame = hallOfFame
        self.newCoachesFromPlayers = newCoachesFromPlayers
        self.retiredCoaches = retiredCoaches
        self.generatedCoaches = generatedCoaches
        self.userTeamRatingChanges = userTeamRatingChanges
        self.userCoachReview = userCoachReview
        self.userCoachRetired = userCoachRetired
        self.potentialElevenBeforePlayoffReward = potentialElevenBeforePlayoffReward
        self.potentialElevenAfterPlayoffReward = potentialElevenAfterPlayoffReward
    }
}
