import Foundation
import XCTest
@testable import BMCore

final class LeagueCalendarTests: XCTestCase {
    func test2026SeasonDatesAndDayIndexes() throws {
        let calendar = LeagueCalendar(startYear: 2026)

        XCTAssertEqual(dateString(calendar.date(of: calendar.openingDay)), "2026-10-20")
        XCTAssertEqual(dateString(calendar.date(of: calendar.thanksgivingDay)), "2026-11-26")
        XCTAssertEqual(dateString(calendar.date(of: calendar.christmasEveDay)), "2026-12-24")
        XCTAssertEqual(dateString(calendar.date(of: calendar.christmasDay)), "2026-12-25")
        XCTAssertEqual(dateString(calendar.date(of: calendar.risingStarsDay)), "2027-02-12")
        XCTAssertEqual(dateString(calendar.date(of: calendar.allStarGameDay)), "2027-02-14")
        XCTAssertEqual(dateString(calendar.date(of: calendar.allStarBreak.lowerBound)), "2027-02-12")
        XCTAssertEqual(dateString(calendar.date(of: calendar.allStarBreak.upperBound)), "2027-02-17")
        XCTAssertEqual(dateString(calendar.date(of: calendar.tradeDeadlineDay)), "2027-02-04")
        XCTAssertEqual(dateString(calendar.date(of: calendar.regularSeasonLastDay)), "2027-04-11")
        XCTAssertEqual(dateString(calendar.date(of: calendar.playIn.lowerBound)), "2027-04-14")
        XCTAssertEqual(dateString(calendar.date(of: calendar.playIn.upperBound)), "2027-04-17")
        XCTAssertEqual(dateString(calendar.date(of: calendar.playoffsStartDay)), "2027-04-18")
        XCTAssertEqual(dateString(calendar.date(of: calendar.renewalsDay)), "2027-06-22")
        XCTAssertEqual(dateString(calendar.date(of: calendar.draftRound1Day)), "2027-06-24")
        XCTAssertEqual(dateString(calendar.date(of: calendar.draftRound2Day)), "2027-06-25")
        XCTAssertEqual(dateString(calendar.date(of: calendar.freeAgencyDay)), "2027-07-01")
        XCTAssertEqual(dateString(calendar.date(of: calendar.freeAgencyLastDay)), "2027-07-07")
        XCTAssertEqual(dateString(calendar.date(of: calendar.offseasonEndDay)), "2027-07-08")
        XCTAssertEqual(dateString(calendar.date(of: calendar.summerLeagueDay)), "2027-07-10")
        XCTAssertEqual(dateString(calendar.date(of: calendar.nextOpeningDay)), "2027-10-19")
        XCTAssertEqual(calendar.regularSeasonDays, 0...173)
        XCTAssertEqual(calendar.day(of: calendar.date(of: 42)), 42)

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        XCTAssertEqual(utc.component(.hour, from: calendar.date(of: 42)), 12)
    }

    func testSeasonNodesRemainOnExpectedWeekdaysIn2027And2028() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!

        for year in [2027, 2028] {
            let league = LeagueCalendar(startYear: year)
            let opening = league.date(of: league.openingDay)
            let openingComponents = utc.dateComponents([.year, .month, .day, .weekday], from: opening)
            XCTAssertEqual(openingComponents.year, year)
            XCTAssertEqual(openingComponents.month, 10)
            XCTAssertTrue((15...21).contains(openingComponents.day!))
            XCTAssertEqual(openingComponents.weekday, 3)

            let allStar = utc.dateComponents([.year, .month, .day, .weekday], from: league.date(of: league.allStarGameDay))
            XCTAssertEqual(allStar.year, year + 1)
            XCTAssertEqual(allStar.month, 2)
            XCTAssertTrue((12...18).contains(allStar.day!))
            XCTAssertEqual(allStar.weekday, 1)
            XCTAssertEqual(utc.component(.weekday, from: league.date(of: league.tradeDeadlineDay)), 5)
            let lastDay = utc.dateComponents([.month, .day, .weekday], from: league.date(of: league.regularSeasonLastDay))
            XCTAssertEqual(lastDay.month, 4)
            XCTAssertTrue((8...14).contains(lastDay.day!))
            XCTAssertEqual(lastDay.weekday, 1)
        }
    }

    func testDayConversionFloorsByUTCDate() throws {
        let league = LeagueCalendar(startYear: 2026)
        let noon = league.date(of: 12)
        let justBeforeNextUTCDate = noon.addingTimeInterval(11 * 60 * 60 + 59 * 60)
        let nextUTCDate = noon.addingTimeInterval(12 * 60 * 60)

        XCTAssertEqual(league.day(of: justBeforeNextUTCDate), 12)
        XCTAssertEqual(league.day(of: nextUTCDate), 13)
        XCTAssertTrue(league.isBlackout(league.thanksgivingDay))
        XCTAssertTrue(league.isBlackout(league.christmasEveDay))
        XCTAssertTrue(league.allStarBreak.allSatisfy { league.isBlackout($0) })
        XCTAssertFalse(league.isBlackout(league.christmasDay))
    }

    private func dateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
