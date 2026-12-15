import Foundation

public struct LeagueCalendar: Codable, Equatable, Sendable {
    public let startYear: Int
    private let openingDate: Date
    public let openingDay: Int
    public let thanksgivingDay: Int
    public let christmasEveDay: Int
    public let christmasDay: Int
    public let allStarGameDay: Int
    public let risingStarsDay: Int
    public let allStarBreak: ClosedRange<Int>
    public let tradeDeadlineDay: Int
    public let regularSeasonLastDay: Int
    public let playIn: ClosedRange<Int>
    public let playoffsStartDay: Int
    public let renewalsDay: Int
    public let draftRound1Day: Int
    public let draftRound2Day: Int
    public let freeAgencyDay: Int
    public let summerLeagueDay: Int
    public let nextOpeningDay: Int

    public var freeAgencyLastDay: Int { freeAgencyDay + 6 }
    public var offseasonEndDay: Int { freeAgencyDay + 7 }

    public var lotteryDay: Int {
        let finalsLastGameDay = playoffsStartDay + PostseasonRound.finals.dayOffset + 12
        return min(renewalsDay - 1, finalsLastGameDay + 1)
    }

    public var regularSeasonDays: ClosedRange<Int> { openingDay...regularSeasonLastDay }

    public init(startYear: Int) {
        self.startYear = startYear
        let opening = Self.nthWeekday(weekday: 3, occurrence: 3, month: 10, year: startYear)
        openingDate = opening
        openingDay = 0
        thanksgivingDay = Self.dayIndex(
            Self.nthWeekday(weekday: 5, occurrence: 4, month: 11, year: startYear),
            from: opening
        )
        christmasEveDay = Self.dayIndex(Self.date(year: startYear, month: 12, day: 24), from: opening)
        christmasDay = Self.dayIndex(Self.date(year: startYear, month: 12, day: 25), from: opening)

        let allStarGame = Self.nearestSunday(to: Self.date(year: startYear + 1, month: 2, day: 15))
        let risingStars = Self.addingDays(-2, to: allStarGame)
        let breakEnd = Self.addingDays(3, to: allStarGame)
        allStarGameDay = Self.dayIndex(allStarGame, from: opening)
        risingStarsDay = Self.dayIndex(risingStars, from: opening)
        allStarBreak = risingStarsDay...Self.dayIndex(breakEnd, from: opening)
        tradeDeadlineDay = Self.dayIndex(Self.addingDays(-10, to: allStarGame), from: opening)

        let regularSeasonEnd = Self.nthWeekday(weekday: 1, occurrence: 2, month: 4, year: startYear + 1)
        regularSeasonLastDay = Self.dayIndex(regularSeasonEnd, from: opening)
        playIn = (regularSeasonLastDay + 3)...(regularSeasonLastDay + 6)
        playoffsStartDay = regularSeasonLastDay + 7
        renewalsDay = Self.dayIndex(Self.date(year: startYear + 1, month: 6, day: 22), from: opening)
        draftRound1Day = Self.dayIndex(Self.date(year: startYear + 1, month: 6, day: 24), from: opening)
        draftRound2Day = Self.dayIndex(Self.date(year: startYear + 1, month: 6, day: 25), from: opening)
        freeAgencyDay = Self.dayIndex(Self.date(year: startYear + 1, month: 7, day: 1), from: opening)
        summerLeagueDay = Self.dayIndex(Self.date(year: startYear + 1, month: 7, day: 10), from: opening)
        nextOpeningDay = Self.dayIndex(
            Self.nthWeekday(weekday: 3, occurrence: 3, month: 10, year: startYear + 1),
            from: opening
        )
    }

    public func date(of day: Int) -> Date {
        Self.addingDays(day, to: openingDate)
    }

    public func day(of date: Date) -> Int {
        let calendar = Self.utcCalendar
        return calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: openingDate),
            to: calendar.startOfDay(for: date)
        ).day!
    }

    public func isBlackout(_ day: Int) -> Bool {
        day == thanksgivingDay || day == christmasEveDay || allStarBreak.contains(day)
    }

    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private static func date(year: Int, month: Int, day: Int) -> Date {
        utcCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private static func nthWeekday(weekday: Int, occurrence: Int, month: Int, year: Int) -> Date {
        let first = date(year: year, month: month, day: 1)
        let firstWeekday = utcCalendar.component(.weekday, from: first)
        let offset = (weekday - firstWeekday + 7) % 7
        return date(year: year, month: month, day: 1 + offset + (occurrence - 1) * 7)
    }

    private static func nearestSunday(to date: Date) -> Date {
        let weekday = utcCalendar.component(.weekday, from: date)
        let daysSinceSunday = weekday - 1
        let before = addingDays(-daysSinceSunday, to: date)
        let after = addingDays(7 - daysSinceSunday, to: date)
        let beforeDistance = abs(utcCalendar.dateComponents([.day], from: before, to: date).day!)
        let afterDistance = abs(utcCalendar.dateComponents([.day], from: date, to: after).day!)
        return beforeDistance <= afterDistance ? before : after
    }

    private static func addingDays(_ days: Int, to date: Date) -> Date {
        utcCalendar.date(byAdding: .day, value: days, to: date)!
    }

    private static func dayIndex(_ date: Date, from opening: Date) -> Int {
        utcCalendar.dateComponents([.day], from: opening, to: date).day!
    }
}
