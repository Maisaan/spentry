import Foundation

/// Milliseconds since the Unix epoch, the unit JS `Date` uses. Calendar maths here is proleptic Gregorian UTC,
/// matching `Date.UTC` and `toISOString`, without Foundation's calendar or formatters.
public typealias EpochMs = Int64

public struct UTCParts: Equatable, Sendable {
  public var year: Int
  public var month: Int
  public var day: Int
  public var hour: Int
  public var minute: Int
  public var second: Int
  public var millisecond: Int
  /// 0 = Sunday, like `getUTCDay`.
  public var weekday: Int
}

public func nowMs() -> EpochMs {
  EpochMs((Date().timeIntervalSince1970 * 1000).rounded(.down))
}

public func epochMs(_ date: Date) -> EpochMs {
  EpochMs((date.timeIntervalSince1970 * 1000).rounded(.down))
}

public func date(fromEpochMs ms: EpochMs) -> Date {
  Date(timeIntervalSince1970: Double(ms) / 1000)
}

/// `Date.UTC(year, monthIndex, day, …)`: out-of-range months, days and times roll over.
public func utcEpochMs(year: Int, monthIndex: Int, day: Int, hour: Int = 0, minute: Int = 0, second: Int = 0, millisecond: Int = 0) -> EpochMs {
  let normalizedYear = year + floorDiv(monthIndex, 12)
  let normalizedMonth = floorMod(monthIndex, 12) + 1
  let days = daysFromCivil(year: normalizedYear, month: normalizedMonth, day: 1) + Int64(day - 1)
  return days * 86_400_000 + Int64(hour) * 3_600_000 + Int64(minute) * 60_000 + Int64(second) * 1000 + Int64(millisecond)
}

public func utcParts(_ ms: EpochMs) -> UTCParts {
  let days = floorDiv(ms, 86_400_000)
  let msOfDay = Int(ms - days * 86_400_000)
  let (year, month, day) = civilFromDays(days)
  return UTCParts(
    year: year, month: month, day: day,
    hour: msOfDay / 3_600_000, minute: msOfDay / 60_000 % 60, second: msOfDay / 1000 % 60, millisecond: msOfDay % 1000,
    weekday: Int(floorMod(days + 4, 7))
  )
}

/// `new Date(ms).toISOString()`: `2026-11-21T14:00:21.000Z`.
public func isoString(_ ms: EpochMs) -> String {
  let p = utcParts(ms)
  return "\(pad(p.year, 4))-\(pad(p.month))-\(pad(p.day))T\(pad(p.hour)):\(pad(p.minute)):\(pad(p.second)).\(pad(p.millisecond, 3))Z"
}

public func pad(_ value: Int, _ width: Int = 2) -> String {
  let digits = String(abs(value))
  return (value < 0 ? "-" : "") + String(repeating: "0", count: max(0, width - digits.count)) + digits
}

func floorDiv<T: BinaryInteger>(_ a: T, _ b: T) -> T {
  let quotient = a / b
  return (a % b != 0 && (a < 0) != (b < 0)) ? quotient - 1 : quotient
}

func floorMod<T: BinaryInteger>(_ a: T, _ b: T) -> T {
  a - floorDiv(a, b) * b
}

// Howard Hinnant's days_from_civil / civil_from_days.
private func daysFromCivil(year: Int, month: Int, day: Int) -> Int64 {
  let y = Int64(month <= 2 ? year - 1 : year)
  let era = floorDiv(y, 400)
  let yearOfEra = y - era * 400
  let m = Int64(month)
  let dayOfYear = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + Int64(day) - 1
  let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
  return era * 146_097 + dayOfEra - 719_468
}

private func civilFromDays(_ days: Int64) -> (Int, Int, Int) {
  let z = days + 719_468
  let era = floorDiv(z, 146_097)
  let dayOfEra = z - era * 146_097
  let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
  let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
  let mp = (5 * dayOfYear + 2) / 153
  let day = Int(dayOfYear - (153 * mp + 2) / 5 + 1)
  let month = Int(mp < 10 ? mp + 3 : mp - 9)
  let year = Int(yearOfEra + era * 400) + (month <= 2 ? 1 : 0)
  return (year, month, day)
}
