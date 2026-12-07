import Foundation

/// `YYYY-MM-DD`
public typealias LocalDate = String
/// `YYYY-MM`
public typealias Month = String

private let secondsPerDay: TimeInterval = 24 * 60 * 60
private let localDateFormat = Date.ISO8601FormatStyle(timeZone: maldivesTimeZone).year().month().day()
private let monthFormat = Date.ISO8601FormatStyle(timeZone: maldivesTimeZone).year().month()
private let monthNameFormat = Date.VerbatimFormatStyle(
  format: "\(month: .wide)", locale: maldivesCalendar.locale, timeZone: maldivesTimeZone, calendar: maldivesCalendar
)
private let dayNameFormat = Date.VerbatimFormatStyle(
  format: "\(weekday: .wide), \(day: .defaultDigits) \(month: .abbreviated)",
  locale: maldivesCalendar.locale, timeZone: maldivesTimeZone, calendar: maldivesCalendar
)
private let dayNameWithYearFormat = Date.VerbatimFormatStyle(
  format: "\(weekday: .wide), \(day: .defaultDigits) \(month: .abbreviated) \(year: .defaultDigits)",
  locale: maldivesCalendar.locale, timeZone: maldivesTimeZone, calendar: maldivesCalendar
)

public func maldivesToday(_ now: EpochMs) -> LocalDate {
  wholeSecond(now).date.formatted(localDateFormat)
}

public func monthOf(_ date: LocalDate) -> Month {
  String(date.prefix(7))
}

public func shiftMonth(_ month: Month, _ delta: Int) -> Month {
  guard let shifted = maldivesCalendar.date(byAdding: .month, value: delta, to: startOfDay(month + "-01")) else {
    preconditionFailure("\(month) can't move by \(delta) months")
  }
  return shifted.formatted(monthFormat)
}

public func monthTitle(_ month: Month, today: LocalDate) -> String {
  let name = startOfDay(month + "-01").formatted(monthNameFormat)
  return month.prefix(4) == today.prefix(4) ? name : "\(name) \(month.prefix(4))"
}

public func dayTitle(_ date: LocalDate, today: LocalDate) -> String {
  if date == today { return "Today" }
  if date == startOfDay(today).addingTimeInterval(-secondsPerDay).formatted(localDateFormat) { return "Yesterday" }

  let title = startOfDay(date).formatted(dayNameFormat)
  return date.prefix(4) == today.prefix(4) ? title : "\(title) \(date.prefix(4))"
}

/// `2026-11-21T19:00:21+05:00` → `Saturday, 21 Nov 2026 at 19:00`, in the timestamp's own local time.
public func fullDateTime(_ localIsoTime: String) -> String {
  let day = startOfDay(String(localIsoTime.prefix(10)))
  return "\(day.formatted(dayNameWithYearFormat)) at \(localIsoTime.dropFirst(11).prefix(5))"
}

private func startOfDay(_ date: LocalDate) -> Date {
  guard let day = try? Date(date, strategy: localDateFormat) else { preconditionFailure("\(date) isn't a YYYY-MM-DD date") }
  return day
}
