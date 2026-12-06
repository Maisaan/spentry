import Foundation

private let dateTimeString = JSRegex.compile(
  #"^([+-][0-9]{6}|[0-9]{4})(?:-([0-9]{2})(?:-([0-9]{2}))?)?(?:[Tt]([0-9]{2}):([0-9]{2})(?::([0-9]{2})(?:\.([0-9]+))?)?([Zz]|[+-][0-9]{2}:[0-9]{2})?)?\z"#
)

private let maxTimeValue: EpochMs = 8_640_000_000_000_000

/// `Date.parse` for the ECMAScript date time string format, such as `2026-11-21T19:00:21+05:00`. Nil where JS gives NaN.
/// Like JS, a date alone is UTC and a date-time without an offset is wall-clock time in `timeZone`.
/// V8's non-ISO fallbacks give nil.
public func parseInstant(_ text: String, timeZone: TimeZone = .current) -> EpochMs? {
  guard let match = dateTimeString.firstMatch(in: text), match[1] != "-000000" else { return nil }
  let number = { (index: Int) in match[index].map { Int($0)! } }
  let year = number(1)!
  let month = number(2) ?? 1
  let day = number(3) ?? 1
  // V8 lets any day up to 31 roll into the next month.
  guard (1...12).contains(month), (1...31).contains(day) else { return nil }

  var milliseconds = utcEpochMs(year: year, monthIndex: month - 1, day: day)
  if let hour = number(4), let minute = number(5) {
    let second = number(6) ?? 0
    let millisecond = match[7].map { Int(($0 + "00").prefix(3))! } ?? 0
    let isEndOfDay = hour == 24 && minute == 0 && second == 0 && millisecond == 0
    guard hour < 24 || isEndOfDay, minute < 60, second < 60 else { return nil }
    milliseconds += EpochMs(hour) * 3_600_000 + EpochMs(minute) * 60_000 + EpochMs(second) * 1000 + EpochMs(millisecond)

    switch match[8] {
    case nil:
      milliseconds = instant(ofWallClock: milliseconds, in: timeZone)
    case "Z", "z":
      break
    case let offset?:
      let offsetHours = Int(offset.dropFirst().prefix(2))!
      let offsetMinutes = Int(offset.suffix(2))!
      guard offsetHours < 24, offsetMinutes < 60 else { return nil }
      let offsetMs = EpochMs(offsetHours) * 3_600_000 + EpochMs(offsetMinutes) * 60_000
      milliseconds += offset.hasPrefix("-") ? offsetMs : -offsetMs
    }
  }
  return abs(milliseconds) <= maxTimeValue ? milliseconds : nil
}

/// ECMAScript's `UTC(t)`: a repeated wall-clock time takes the earlier instant, and one skipped by a forward
/// transition is read with the offset from before it, so it lands after the gap.
private func instant(ofWallClock wallClock: EpochMs, in timeZone: TimeZone) -> EpochMs {
  let day: EpochMs = 86_400_000
  let offsetMs = { (instant: EpochMs) in EpochMs(timeZone.secondsFromGMT(for: date(fromEpochMs: instant))) * 1000 }
  let offsetBefore = offsetMs(wallClock - day)
  let candidates = Set([offsetBefore, offsetMs(wallClock + day)]).map { wallClock - $0 }.filter { wallClock - offsetMs($0) == $0 }
  return candidates.min() ?? wallClock - offsetBefore
}

/// The instant of a valid JS `Date`; formatting an invalid one throws `RangeError: Invalid time value` in JS.
func validInstant(_ ms: EpochMs?) throws -> EpochMs {
  guard let ms, abs(ms) <= maxTimeValue else { throw SpentryError("Invalid time value") }
  return ms
}

/// `date.toISOString()`.
func jsToISOString(_ ms: EpochMs?) throws -> String {
  isoString(try validInstant(ms))
}
