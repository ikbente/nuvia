import Foundation
import Testing
@testable import NuviaCore

@Suite struct DayKeyTests {
    func makeCalendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    func date(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }

    @Test func midnightBelongsToTheNewLocalDay() {
        let amsterdam = makeCalendar("Europe/Amsterdam")
        #expect(DayKey(date("2026-12-13T22:59:59Z"), calendar: amsterdam).rawValue == 20_261_213)
        #expect(DayKey(date("2026-12-13T23:00:00Z"), calendar: amsterdam).rawValue == 20_261_214)
    }

    @Test func addingDaysCrossesDSTAndYearEnd() {
        let amsterdam = makeCalendar("Europe/Amsterdam")
        // Clocks change on 29 March and 25 October 2026.
        #expect(DayKey(rawValue: 20_260_328).adding(days: 1, calendar: amsterdam).rawValue == 20_260_329)
        #expect(DayKey(rawValue: 20_260_329).adding(days: 1, calendar: amsterdam).rawValue == 20_260_330)
        #expect(DayKey(rawValue: 20_261_025).adding(days: 1, calendar: amsterdam).rawValue == 20_261_026)
        #expect(DayKey(rawValue: 20_261_231).adding(days: 1, calendar: amsterdam).rawValue == 20_270_101)
        #expect(DayKey(rawValue: 20_280_301).adding(days: -1, calendar: amsterdam).rawValue == 20_280_229)
    }

    @Test func rangeIsContinuous() {
        let range = DayKey.range(from: DayKey(rawValue: 20_260_325), through: DayKey(rawValue: 20_260_402))
        #expect(range.count == 9)
        #expect(range.last?.rawValue == 20_260_402)
        #expect(DayKey.range(from: range[3], through: range[0]).isEmpty)
    }

    @Test func roundTripsThroughNoon() {
        for zone in ["Europe/Istanbul", "America/Los_Angeles", "Pacific/Auckland"] {
            let calendar = makeCalendar(zone)
            let key = DayKey(rawValue: 20_260_704)
            #expect(DayKey(key.noon(calendar: calendar), calendar: calendar) == key)
        }
    }

    @Test func combinesDayWithClockTime() {
        let istanbul = makeCalendar("Europe/Istanbul")
        let combined = DayKey(rawValue: 20_261_210)
            .date(withTimeOf: date("2026-12-13T16:45:00Z"), calendar: istanbul)
        #expect(combined == date("2026-12-10T16:45:00Z"))
    }

    @Test func usesGregorianKeysForOtherCalendars() {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = TimeZone(identifier: "UTC")!
        #expect(DayKey(date("2026-12-13T10:00:00Z"), calendar: buddhist).rawValue == 20_261_213)
    }

    @Test func onlyStartedDaysCanBeUsed() {
        let today = DayKey(rawValue: 20_261_231)
        #expect(today.isLoggable(today: today))
        #expect(today.adding(days: -400).isLoggable(today: today))
        #expect(!today.adding(days: 1).isLoggable(today: today), "Across the turn of the year")
        #expect(DayKey.today().isLoggable() && !DayKey.today().adding(days: 1).isLoggable())
    }

    /// The same moment is already tomorrow in Istanbul, but not in Los Angeles.
    @Test func todayFollowsTheLocalTimeZone() {
        let moment = date("2026-12-13T22:30:00Z")
        let istanbul = DayKey(moment, calendar: makeCalendar("Europe/Istanbul"))
        let losAngeles = DayKey(moment, calendar: makeCalendar("America/Los_Angeles"))
        #expect(istanbul.rawValue == 20_261_214 && losAngeles.rawValue == 20_261_213)
        #expect(!istanbul.isLoggable(today: losAngeles) && losAngeles.isLoggable(today: istanbul))
    }
}
