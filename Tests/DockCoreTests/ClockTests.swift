import Foundation
import Testing

@testable import DockCore

@Suite("Clock hour format")
struct ClockHourFormatTests {
    private let utc = TimeZone(identifier: "UTC")!
    /// 00:05 UTC on December 27, 2026.
    private let midnight = Date(timeIntervalSince1970: 1_798_329_900)
    private var noon: Date { midnight + 12 * 3600 }

    /// The time's digits and AM or PM, with plain spaces.
    private func time(_ date: Date, _ format: ClockHourFormat, in locale: String) -> String {
        let locale = format.locale(from: Locale(identifier: locale))
        return date.formatted(Date.FormatStyle(locale: locale, timeZone: utc).hour().minute())
            .replacing(/\s/, with: " ")
    }

    @Test(arguments: ["en_US", "de_DE", "en_GB"])
    func midnightAndNoonReadCorrectly(locale: String) {
        #expect(time(midnight, .twentyFour, in: locale) == "00:05")
        #expect(time(noon, .twentyFour, in: locale) == "12:05")
        #expect(time(midnight, .twelve, in: locale).uppercased() == "12:05 AM")
        #expect(time(noon, .twelve, in: locale).uppercased() == "12:05 PM")
    }

    @Test func automaticFollowsTheRegion() {
        let region = Locale(identifier: "de_DE")
        #expect(ClockHourFormat.automatic.locale(from: region) == region)
        #expect(time(noon + 3600, .automatic, in: "de_DE") == "13:05")
        #expect(time(noon + 3600, .automatic, in: "en_US") == "1:05 PM")
    }
}

@Suite("Calendar month")
struct CalendarMonthTests {
    private func calendar(firstWeekday: Int = 1, zone: String = "UTC") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    /// 23:30 UTC on December 31, 2026, a Thursday.
    private let newYearsEve = Date(timeIntervalSince1970: 1_798_759_800)

    private func yearAndMonth(_ month: CalendarMonth, _ calendar: Calendar) -> [Int] {
        [calendar.component(.year, from: month.start), calendar.component(.month, from: month.start)]
    }

    @Test func showsTheCurrentMonthWithToday() {
        let month = CalendarMonth(offset: 0, from: newYearsEve, calendar: calendar())
        #expect(month.today == 31)
        #expect(month.cells.count == 42)
        #expect(Array(month.cells.prefix(3)) == [nil, nil, 1], "December 2026 starts on a Tuesday")
        #expect(month.cells.compactMap(\.self) == Array(1 ... 31))
    }

    @Test func crossesTheYearInBothDirections() {
        let calendar = calendar()
        let next = CalendarMonth(offset: 1, from: newYearsEve, calendar: calendar)
        #expect(yearAndMonth(next, calendar) == [2027, 1])
        #expect(next.today == nil)
        let back = CalendarMonth(offset: -12, from: newYearsEve, calendar: calendar)
        #expect(yearAndMonth(back, calendar) == [2025, 12])
        #expect(back.today == nil)
    }

    @Test func aShortMonthIsNotSkippedFromThe31st() {
        let calendar = calendar()
        let february = CalendarMonth(offset: 2, from: newYearsEve, calendar: calendar)
        #expect(yearAndMonth(february, calendar) == [2027, 2])
        #expect(february.cells.compactMap(\.self) == Array(1 ... 28))
    }

    @Test func weeksStartOnTheRegionsFirstDay() {
        let month = CalendarMonth(offset: 0, from: newYearsEve, calendar: calendar(firstWeekday: 2))
        #expect(Array(month.cells.prefix(2)) == [nil, 1])
    }

    @Test func theMonthIsTheOneInTheClocksTimeZone() {
        let tokyo = calendar(zone: "Asia/Tokyo")
        let month = CalendarMonth(offset: 0, from: newYearsEve, calendar: tokyo)
        #expect(yearAndMonth(month, tokyo) == [2027, 1])
        #expect(month.today == 1)
    }
}
