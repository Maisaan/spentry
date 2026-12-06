import Foundation

private let isoInstant = try! NSRegularExpression(
  pattern: #"^([0-9]{4})(?:-([0-9]{2})(?:-([0-9]{2}))?)?(?:[Tt]([0-9]{2}):([0-9]{2})(?::([0-9]{2})(?:\.([0-9]+))?)?([Zz]|[+-][0-9]{2}:[0-9]{2}))?\z"#
)

/// `Date.parse` for the ISO forms the app stores, such as `2026-11-21T19:00:21+05:00` and `2026-11-21T14:00:21.000Z`.
/// Nil where JS gives NaN. Times without an offset (JS reads them as device-local) and V8's non-ISO fallbacks also give nil.
public func parseInstant(_ text: String) -> EpochMs? {
  guard let groups = isoInstant.groups(in: text) else { return nil }
  let number = { (index: Int) in groups[index].map { Int($0)! } }
  let year = number(1)!
  let month = number(2) ?? 1
  let day = number(3) ?? 1
  // V8 lets any day up to 31 roll into the next month.
  guard (1...12).contains(month), (1...31).contains(day) else { return nil }

  var milliseconds = utcEpochMs(year: year, monthIndex: month - 1, day: day)
  guard let hour = number(4), let minute = number(5) else { return milliseconds }
  let second = number(6) ?? 0
  let millisecond = groups[7].map { Int(($0 + "00").prefix(3))! } ?? 0
  let isEndOfDay = hour == 24 && minute == 0 && second == 0 && millisecond == 0
  guard hour < 24 || isEndOfDay, minute < 60, second < 60 else { return nil }
  milliseconds += EpochMs(hour) * 3_600_000 + EpochMs(minute) * 60_000 + EpochMs(second) * 1000 + EpochMs(millisecond)

  let offset = groups[8]!
  if offset != "Z" && offset != "z" {
    let offsetHours = Int(offset.dropFirst().prefix(2))!
    let offsetMinutes = Int(offset.suffix(2))!
    guard offsetHours < 24, offsetMinutes < 60 else { return nil }
    let offsetMs = EpochMs(offsetHours) * 3_600_000 + EpochMs(offsetMinutes) * 60_000
    milliseconds += offset.hasPrefix("-") ? offsetMs : -offsetMs
  }
  return milliseconds
}

/// The instant of a valid JS `Date`; formatting an invalid one throws `RangeError: Invalid time value` in JS.
public func validInstant(_ ms: EpochMs?) throws -> EpochMs {
  guard let ms, abs(ms) <= 8_640_000_000_000_000 else { throw SpentryError("Invalid time value") }
  return ms
}

/// `date.toISOString()`.
public func jsToISOString(_ ms: EpochMs?) throws -> String {
  isoString(try validInstant(ms))
}
