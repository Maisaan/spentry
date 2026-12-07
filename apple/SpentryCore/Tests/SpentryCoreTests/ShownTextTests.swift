import Foundation
import Testing
@testable import SpentryCore

private let maldives = TimeZone(identifier: "Indian/Maldives")!
private let london = TimeZone(identifier: "Europe/London")!
// 2026-12-01 14:52:03.456 UTC
private let decemberInstant: EpochMs = 1_796_136_723_456
// 2026-09-07 08:05:09 UTC
private let septemberInstant: EpochMs = 1_788_768_309_000

@Suite("shown text") struct ShownTextTests {
  @Test("shows a received time with the day, month and 24-hour clock in the phone's time zone")
  func receivedTime() {
    #expect(receivedTimeText("2026-12-01T14:52:03.456Z", timeZone: maldives) == "1 Dec 2026 at 19:52")
    #expect(receivedTimeText("2026-12-01T19:52:03+05:00", timeZone: london) == "1 Dec 2026 at 14:52")
    #expect(receivedTimeText("2026-09-07T08:05:09.000Z", timeZone: maldives) == "7 Sep 2026 at 13:05")
    #expect(receivedTimeText("2026-12-31T22:00:00.000Z", timeZone: maldives) == "1 Jan 2027 at 03:00")
    #expect(receivedTimeText("not a time", timeZone: maldives) == "")
  }

  @Test("shows a clock time in the phone's time zone")
  func clockTime() {
    #expect(clockTimeText("2026-12-01T14:52:03.456Z", timeZone: maldives) == "19:52")
    #expect(clockTimeText("2026-12-01T00:05:00+05:00", timeZone: maldives) == "00:05")
    #expect(clockTimeText("", timeZone: maldives) == "")
  }

  @Test("shows capture-run and log-start times as medium dates with seconds and without")
  func captureTimes() {
    #expect(captureRunTimeText(decemberInstant, timeZone: maldives) == "1 Dec 2026 at 19:52:03")
    #expect(captureRunTimeText(septemberInstant, timeZone: london) == "7 Sep 2026 at 09:05:09")
    #expect(captureLogStartText(decemberInstant, timeZone: maldives) == "1 Dec 2026 at 19:52")
    #expect(captureLogStartText(septemberInstant, timeZone: maldives) == "7 Sep 2026 at 13:05")
  }

  @Test("shows waits in seconds, then rounded minutes, hours and days")
  func durations() {
    #expect(durationText(seconds: 0) == "0 s")
    #expect(durationText(seconds: 89) == "89 s")
    #expect(durationText(seconds: 90) == "2 min")
    #expect(durationText(seconds: 149) == "2 min")
    #expect(durationText(seconds: 150) == "3 min")
    #expect(durationText(seconds: 5399) == "90 min")
    #expect(durationText(seconds: 5400) == "2 h")
    #expect(durationText(seconds: 9000) == "3 h")
    #expect(durationText(seconds: 172_799) == "48 h")
    #expect(durationText(seconds: 172_800) == "2 days")
    #expect(durationText(seconds: 216_000) == "3 days")
  }

  @Test("shows an amount for editing with two decimals and no grouping")
  func editableAmount() {
    #expect(editableAmountText(0) == "0.00")
    #expect(editableAmountText(5) == "0.05")
    #expect(editableAmountText(120) == "1.20")
    #expect(editableAmountText(123_456) == "1234.56")
    #expect(editableAmountText(-1_005) == "-10.05")
    #expect(editableAmountText(Int.max) == "92233720368547758.07")
    #expect(editableAmountText(Int.min) == "-92233720368547758.08")
  }
}
