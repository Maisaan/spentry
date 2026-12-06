import Foundation

// Transaction times are Maldives local time (UTC+05:00, no DST), so "today" and months use that clock too.
private let maldivesOffsetMs: EpochMs = 5 * 60 * 60 * 1000

private let monthNames = [
  "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December",
]
private let weekdayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

/// `YYYY-MM-DD`
public typealias LocalDate = String
/// `YYYY-MM`
public typealias Month = String

public func maldivesToday(_ now: EpochMs) -> LocalDate {
  String(isoString(now + maldivesOffsetMs).prefix(10))
}

/// The same instant written as Maldives local time, matching the timestamps parsed from bank SMS.
public func maldivesIsoTimestamp(_ instant: EpochMs) -> String {
  "\(isoString(instant + maldivesOffsetMs).prefix(19))+05:00"
}

public func monthOf(_ date: LocalDate) -> Month {
  String(date.prefix(7))
}

public func shiftMonth(_ month: Month, _ delta: Int) -> Month {
  let parts = numbers(month)
  let monthIndex = Int((parts[1] - 1 + Double(delta)).rounded(.towardZero))
  return String(isoString(utcEpochMs(year: Int(parts[0]), monthIndex: monthIndex, day: 1)).prefix(7))
}

public func monthTitle(_ month: Month, today: LocalDate) -> String {
  let parts = month.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
  let name = monthNames[Int(jsNumber(parts[1])) - 1]
  return parts[0] == today.prefix(4) ? name : "\(name) \(parts[0])"
}

public func dayTitle(_ date: LocalDate, today: LocalDate) -> String {
  if date == today { return "Today" }
  if date == shiftDay(today, -1) { return "Yesterday" }

  let parts = numbers(date)
  let (year, monthNumber, day) = (Int(parts[0]), Int(parts[1]), Int(parts[2]))
  let title = "\(weekdayOf(year, monthNumber, day)), \(day) \(shortMonthName(monthNumber))"
  return String(year) == today.prefix(4) ? title : "\(title) \(year)"
}

/// `2026-11-21T19:00:21+05:00` → `Saturday, 21 Nov 2026 at 19:00`, in the timestamp's own local time.
public func fullDateTime(_ localIsoTime: String) -> String {
  let parts = numbers(String(localIsoTime.prefix(10)))
  let (year, monthNumber, day) = (Int(parts[0]), Int(parts[1]), Int(parts[2]))
  let time = localIsoTime.dropFirst(11).prefix(5)
  return "\(weekdayOf(year, monthNumber, day)), \(day) \(shortMonthName(monthNumber)) \(year) at \(time)"
}

private func numbers(_ dashed: String) -> [Double] {
  dashed.split(separator: "-", omittingEmptySubsequences: false).map { jsNumber(String($0)) }
}

private func weekdayOf(_ year: Int, _ monthNumber: Int, _ day: Int) -> String {
  weekdayNames[utcParts(utcEpochMs(year: year, monthIndex: monthNumber - 1, day: day)).weekday]
}

private func shortMonthName(_ monthNumber: Int) -> String {
  String(monthNames[monthNumber - 1].prefix(3))
}

private func shiftDay(_ date: LocalDate, _ delta: Int) -> LocalDate {
  let parts = numbers(date)
  return String(isoString(utcEpochMs(year: Int(parts[0]), monthIndex: Int(parts[1]) - 1, day: Int(parts[2]) + delta)).prefix(10))
}
