import Testing
@testable import SpentryCore

@Suite("calendar") struct CalendarTests {
  @Test("uses the Maldives date, which runs five hours ahead of UTC") func usesMaldivesDate() {
    #expect(maldivesToday(utcEpochMs(year: 2026, monthIndex: 10, day: 30, hour: 18, minute: 59, second: 59)) == "2026-11-30")
    #expect(maldivesToday(utcEpochMs(year: 2026, monthIndex: 10, day: 30, hour: 19)) == "2026-12-01")
  }

  @Test("shifts months across year boundaries") func shiftsMonths() {
    #expect(shiftMonth("2026-12", 1) == "2027-01")
    #expect(shiftMonth("2026-01", -1) == "2025-12")
    #expect(shiftMonth("2026-11", -23) == "2024-12")
    #expect(shiftMonth("2026-11", 14) == "2028-01")
    #expect(shiftMonth("2026-11", 0) == "2026-11")
  }

  @Test("starts the Maldives year at UTC 19:00 on 31 December") func startsTheYearInMaldivesTime() {
    #expect(maldivesToday(1_798_743_599_999) == "2026-12-31")
    #expect(maldivesToday(1_798_743_600_000) == "2027-01-01")
  }

  @Test("abbreviates every month to three letters") func abbreviatesEveryMonth() {
    let titles = (1...12).map { dayTitle("2026-\(String(format: "%02d", $0))-05", today: "2026-12-31") }
    #expect(titles == [
      "Monday, 5 Jan", "Thursday, 5 Feb", "Thursday, 5 Mar", "Sunday, 5 Apr", "Tuesday, 5 May", "Friday, 5 Jun",
      "Sunday, 5 Jul", "Wednesday, 5 Aug", "Saturday, 5 Sep", "Monday, 5 Oct", "Thursday, 5 Nov", "Saturday, 5 Dec",
    ])
    #expect(monthTitle("2026-09", today: "2026-12-31") == "September")
    #expect(dayTitle("2026-01-01", today: "2026-01-02") == "Yesterday")
    #expect(dayTitle("2025-12-31", today: "2026-01-01") == "Yesterday")
    #expect(dayTitle("2024-02-29", today: "2024-03-01") == "Yesterday")
  }

  @Test("names months, adding the year only outside the current one") func namesMonths() {
    #expect(monthTitle("2026-11", today: "2026-11-28") == "November")
    #expect(monthTitle("2025-12", today: "2026-01-02") == "December 2025")
  }

  @Test("names days relative to today") func namesDays() {
    #expect(dayTitle("2026-11-28", today: "2026-11-28") == "Today")
    #expect(dayTitle("2026-11-30", today: "2026-12-01") == "Yesterday")
    #expect(dayTitle("2026-11-21", today: "2026-11-28") == "Saturday, 21 Nov")
    #expect(dayTitle("2025-12-31", today: "2026-01-05") == "Wednesday, 31 Dec 2025")
  }

  @Test("spells out a timestamp in its own local time") func spellsOutTimestamp() {
    #expect(fullDateTime("2026-11-21T19:00:21+05:00") == "Saturday, 21 Nov 2026 at 19:00")
    #expect(fullDateTime("2026-11-21T23:30:00.000Z") == "Saturday, 21 Nov 2026 at 23:30")
    #expect(fullDateTime("2027-01-01T00:05:00+05:00") == "Friday, 1 Jan 2027 at 00:05")
  }
}
