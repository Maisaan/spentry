import Foundation
import Testing
@testable import SpentryCore

private struct SeededGenerator: RandomNumberGenerator {
  var state: UInt64

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var mixed = state
    mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
    mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
    return mixed ^ (mixed >> 31)
  }
}

@Suite("stored time text") struct StoredTimeTextTests {
  @Test("writes received times in UTC to the millisecond", arguments: [
    (EpochMs(0), "1970-01-01T00:00:00.000Z"),
    (1_795_269_621_019, "2026-11-21T14:00:21.019Z"),
    (1_795_269_621_123, "2026-11-21T14:00:21.123Z"),
    (1_795_269_621_999, "2026-11-21T14:00:21.999Z"),
    (1_709_251_199_999, "2024-02-29T23:59:59.999Z"),
    (946_684_800_000, "2000-01-01T00:00:00.000Z"),
    (4_107_542_400_001, "2100-03-01T00:00:00.001Z"),
  ])
  func writesUtcTimes(instant: EpochMs, text: String) {
    #expect(utcIsoTimestamp(instant) == text)
  }

  @Test("writes local times with the Maldives offset, dropping milliseconds", arguments: [
    (EpochMs(1_795_269_621_000), "2026-11-21T19:00:21+05:00"),
    (1_795_269_621_999, "2026-11-21T19:00:21+05:00"),
    (1_795_287_599_000, "2026-11-21T23:59:59+05:00"),
    (1_795_287_600_000, "2026-11-22T00:00:00+05:00"),
    (1_798_743_600_000, "2027-01-01T00:00:00+05:00"),
    (1_709_251_199_000, "2024-03-01T04:59:59+05:00"),
  ])
  func writesMaldivesTimes(instant: EpochMs, text: String) {
    #expect(maldivesIsoTimestamp(instant) == text)
  }

  @Test("reads both stored shapes back to the exact millisecond", arguments: [
    ("2026-11-21T19:00:21+05:00", EpochMs(1_795_269_621_000)),
    ("2026-11-21T14:00:21.019Z", 1_795_269_621_019),
    ("2026-11-21T14:00:21.999Z", 1_795_269_621_999),
    ("2027-01-01T00:00:00+05:00", 1_798_743_600_000),
  ])
  func readsStoredShapes(text: String, instant: EpochMs) {
    #expect(parseInstant(text) == instant)
  }

  @Test("round-trips any instant this century through both stored shapes") func roundTripsAnyInstant() {
    let utcStoredTime = /[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z/
    let maldivesStoredTime = /[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\+05:00/
    var generator = SeededGenerator(state: 20_261_207)
    for _ in 0..<5000 {
      let instant = EpochMs.random(in: 946_684_800_000..<4_102_444_800_000, using: &generator)
      let utc = utcIsoTimestamp(instant)
      #expect(utc.wholeMatch(of: utcStoredTime) != nil)
      #expect(parseInstant(utc) == instant)
      let local = maldivesIsoTimestamp(instant)
      #expect(local.wholeMatch(of: maldivesStoredTime) != nil)
      #expect(parseInstant(local) == instant - instant % 1000)
    }
  }
}
