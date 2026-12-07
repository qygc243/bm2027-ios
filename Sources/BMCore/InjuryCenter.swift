import Foundation

public enum InjurySeverity: Equatable, Sendable {
    case minor
    case moderate
    case severe

    public init(days: Int) {
        switch days {
        case ...8: self = .minor
        case 9...50: self = .moderate
        default: self = .severe
        }
    }
}

public enum InjuryRole: Equatable, Sendable {
    case starter(Position)
    case bench(Position)
    case outOfRotation
}

public struct CurrentInjury: Sendable {
    public let player: Player
    public let teamID: Int
    public let remainingDays: Int
    public let totalDays: Int?
    public let injuryDate: Date?
    public let expectedReturn: Date
    public let severity: InjurySeverity
    public let role: InjuryRole
    public let replacement: Player?
}

public struct InjuryHistoryEntry: Sendable {
    public let record: InjuryRecord
    public let player: Player?
    public let returnDate: Date
    public let healed: Bool
    public let severity: InjurySeverity
}

private func injuryDateAdding(days: Int, to date: Date) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar.date(byAdding: .day, value: days, to: date) ?? date
}

private func latestInjuryIndices(in records: [InjuryRecord]) -> [Int: Int] {
    var indices: [Int: Int] = [:]
    for (index, record) in records.enumerated() {
        guard let previousIndex = indices[record.playerID] else {
            indices[record.playerID] = index
            continue
        }
        let previous = records[previousIndex]
        if record.date > previous.date || (record.date == previous.date && index > previousIndex) {
            indices[record.playerID] = index
        }
    }
    return indices
}

public extension Season {
    func currentInjuries() -> [CurrentInjury] {
        let userRotation = rotation(userTeamID)
        let effectiveUserRotation = effectiveRotation(for: userTeamID)
        let latestIndices = latestInjuryIndices(in: injuryLog)

        return players
            .filter { $0.teamID > 0 && !$0.retired && $0.injuryState > 0 }
            .map { player in
                let storedSlot: RotationSlot?
                if player.teamID == userTeamID {
                    storedSlot = userRotation.first { $0.playerID == player.id }
                } else {
                    storedSlot = Self.autoRotation(for: roster(player.teamID))
                        .first { $0.playerID == player.id }
                }

                let role: InjuryRole
                if let storedSlot {
                    role = storedSlot.starter ? .starter(storedSlot.position) : .bench(storedSlot.position)
                } else {
                    role = .outOfRotation
                }

                let replacement: Player?
                if player.teamID == userTeamID, let storedSlot {
                    let replacementSlot = effectiveUserRotation.first {
                        $0.position == storedSlot.position
                            && $0.starter == storedSlot.starter
                            && $0.playerID != player.id
                    }
                    replacement = replacementSlot.flatMap { slot in
                        players.first { $0.id == slot.playerID }
                    }
                } else {
                    replacement = nil
                }

                let latestRecord = latestIndices[player.id].map { injuryLog[$0] }

                let remainingDays = player.injuryState
                return CurrentInjury(
                    player: player,
                    teamID: player.teamID,
                    remainingDays: remainingDays,
                    totalDays: latestRecord?.days,
                    injuryDate: latestRecord?.date,
                    expectedReturn: injuryDateAdding(days: remainingDays, to: currentDate),
                    severity: InjurySeverity(days: latestRecord?.days ?? remainingDays),
                    role: role,
                    replacement: replacement
                )
            }
            .sorted {
                if $0.remainingDays != $1.remainingDays {
                    return $0.remainingDays > $1.remainingDays
                }
                if $0.player.rating != $1.player.rating {
                    return $0.player.rating > $1.player.rating
                }
                return $0.player.id < $1.player.id
            }
    }

    func injuryHistory(teamID: Int? = nil) -> [InjuryHistoryEntry] {
        let latestIndices = latestInjuryIndices(in: injuryLog)
        return injuryLog.enumerated()
            .filter { teamID == nil || $0.element.teamID == teamID }
            .map { index, record in
                let player = players.first { $0.id == record.playerID }
                return (
                    index: index,
                    entry: InjuryHistoryEntry(
                        record: record,
                        player: player,
                        returnDate: injuryDateAdding(days: record.days, to: record.date),
                        healed: latestIndices[record.playerID] != index || (player?.injuryState ?? 0) == 0,
                        severity: InjurySeverity(days: record.days)
                    )
                )
            }
            .sorted {
                if $0.entry.record.date != $1.entry.record.date {
                    return $0.entry.record.date > $1.entry.record.date
                }
                return $0.index > $1.index
            }
            .map(\.entry)
    }

    func injuryTotals(teamID: Int) -> [(playerID: Int, count: Int, days: Int)] {
        var totals: [Int: (count: Int, days: Int)] = [:]
        for record in injuryLog where record.teamID == teamID {
            let current = totals[record.playerID] ?? (count: 0, days: 0)
            totals[record.playerID] = (count: current.count + 1, days: current.days + record.days)
        }
        return totals.map { (playerID: $0.key, count: $0.value.count, days: $0.value.days) }
            .sorted {
                if $0.days != $1.days { return $0.days > $1.days }
                return $0.playerID < $1.playerID
            }
    }
}
