import Foundation
import Testing
@testable import SpentryCore

// Expected values are what `Date.parse` gives in Node for the same text.
@Suite struct ParseInstantTests {
  @Test(arguments: [
    ("2026-11-21T19:00:21+05:00", 1_795_269_621_000),
    ("2026-11-21T14:00:21.000Z", 1_795_269_621_000),
    ("2026-11-21T14:00:21.1Z", 1_795_269_621_100),
    ("2026-11-21T14:00:21.12345Z", 1_795_269_621_123),
    ("2026-11-21T14:00Z", 1_795_269_600_000),
    ("2026-11-21T24:00:00Z", 1_795_305_600_000),
    ("2026-11-21T14:00:21+23:59", 1_795_183_281_000),
    ("2026-02-30T00:00:00Z", 1_772_409_600_000),
    ("2026-11-21t14:00:21z", 1_795_269_621_000),
  ] as [(String, EpochMs)])
  func parsesLikeDateParse(text: String, expected: EpochMs) {
    #expect(parseInstant(text) == expected)
  }

  @Test(arguments: [
    "", "garbage", "2026-13-01T00:00:00Z", "2026-11-21T24:00:01Z", "2026-11-21T14:60:00Z", "2026-11-21T14:00:21+24:00",
    "2026-11-21T14:00:21.Z",
  ])
  func givesNilWhereDateParseGivesNaN(text: String) {
    #expect(parseInstant(text) == nil)
  }

  @Test(arguments: [
    ("2026-11-21", 1_795_219_200_000),
    ("2026-11", 1_793_491_200_000),
    ("2026", 1_767_225_600_000),
    ("+002026-11-21T14:00:21Z", 1_795_269_621_000),
    ("-000001-01-01T00:00:00Z", -62_198_755_200_000),
    ("+275760-09-13T00:00:00Z", 8_640_000_000_000_000),
  ] as [(String, EpochMs)])
  func readsADateAloneAsUTCAndExpandedYears(text: String, expected: EpochMs) {
    #expect(parseInstant(text, timeZone: TimeZone(identifier: "America/New_York")!) == expected)
  }

  @Test(arguments: [
    ("Asia/Karachi", "2026-11-21T14:00", 1_795_251_600_000),
    ("Asia/Karachi", "2026-11-21t14:00:21", 1_795_251_621_000),
    ("Asia/Karachi", "2026-11-21T24:00", 1_795_287_600_000),
    ("America/New_York", "2026-07-01T12:00", 1_782_921_600_000),
    ("America/New_York", "2026-03-08T02:30", 1_772_955_000_000),
    ("America/New_York", "2026-11-01T01:30", 1_793_511_000_000),
  ] as [(String, String, EpochMs)])
  func readsADateTimeWithoutAnOffsetAsLocalTime(timeZone: String, text: String, expected: EpochMs) {
    #expect(parseInstant(text, timeZone: TimeZone(identifier: timeZone)!) == expected)
  }

  @Test(arguments: ["-000000-01-01T00:00:00Z", "+275760-09-13T00:00:00.001Z", "+275761-01-01T00:00:00Z", "2026-00-01", "2026-11-00"])
  func givesNilOutsideTheDateRange(text: String) {
    #expect(parseInstant(text) == nil)
  }

  @Test func formatsLikeToISOStringAndRefusesAnInvalidDate() throws {
    #expect(try jsToISOString(1_795_269_621_000) == "2026-11-21T14:00:21.000Z")
    #expect(throws: SpentryError("Invalid time value")) { try jsToISOString(nil) }
  }
}
