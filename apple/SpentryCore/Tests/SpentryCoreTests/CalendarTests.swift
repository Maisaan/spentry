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
  }
}
