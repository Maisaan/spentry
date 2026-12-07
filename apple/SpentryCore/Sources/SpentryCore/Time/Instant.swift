import Foundation

/// Milliseconds since the Unix epoch.
public typealias EpochMs = Int64

// Transaction times are Maldives local time, which has no DST.
let maldivesTimeZone = TimeZone(secondsFromGMT: 5 * 60 * 60)!

let maldivesCalendar: Calendar = {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = maldivesTimeZone
  calendar.locale = Locale(identifier: "en_US_POSIX")
  return calendar
}()

private let utcDateTimeFormat = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
  .dateTimeSeparator(.standard).time(includingFractionalSeconds: false)
private let maldivesDateTimeFormat = Date.ISO8601FormatStyle(timeZoneSeparator: .colon, timeZone: maldivesTimeZone)

public func nowMs() -> EpochMs {
  epochMs(Date())
}

public func epochMs(_ date: Date) -> EpochMs {
  EpochMs((date.timeIntervalSince1970 * 1000).rounded(.down))
}

public func date(fromEpochMs ms: EpochMs) -> Date {
  Date(timeIntervalSince1970: Double(ms) / 1000)
}

// A Date's Double seconds can sit just under the stored millisecond, so formatting only ever sees whole seconds.
func wholeSecond(_ ms: EpochMs) -> (date: Date, millisecond: EpochMs) {
  let millisecond = (ms % 1000 + 1000) % 1000
  return (Date(timeIntervalSince1970: TimeInterval((ms - millisecond) / 1000)), millisecond)
}

/// How received times are stored: `2026-11-21T14:00:21.123Z`.
func utcIsoTimestamp(_ ms: EpochMs) -> String {
  let (second, millisecond) = wholeSecond(ms)
  return second.formatted(utcDateTimeFormat) + String(format: ".%03lldZ", millisecond)
}

/// How transaction times are stored, matching the timestamps parsed from bank SMS: `2026-11-21T19:00:21+05:00`.
public func maldivesIsoTimestamp(_ ms: EpochMs) -> String {
  wholeSecond(ms).date.formatted(maldivesDateTimeFormat)
}

/// The instant of a stored timestamp in either form, to the exact millisecond.
public func parseInstant(_ text: String) -> EpochMs? {
  guard let date = try? Date(text, strategy: .iso8601) else { return nil }
  return EpochMs((date.timeIntervalSince1970 * 1000).rounded())
}

/// The instant of a Maldives wall-clock time, or nil when no such time exists.
func maldivesInstant(year: Int, month: Int, day: Int, hour: Int = 0, minute: Int = 0, second: Int = 0) -> EpochMs? {
  let components = DateComponents(
    calendar: maldivesCalendar, year: year, month: month, day: day, hour: hour, minute: minute, second: second
  )
  guard components.isValidDate, let date = components.date else { return nil }
  return epochMs(date)
}
