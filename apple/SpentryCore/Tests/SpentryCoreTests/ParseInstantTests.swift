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

  @Test func formatsLikeToISOStringAndRefusesAnInvalidDate() throws {
    #expect(try jsToISOString(1_795_269_621_000) == "2026-11-21T14:00:21.000Z")
    #expect(throws: SpentryError("Invalid time value")) { try jsToISOString(nil) }
  }
}
