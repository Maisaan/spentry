import Foundation

private let receivedFormat: Date.FormatString =
  "\(day: .defaultDigits) \(month: .abbreviated) \(year: .defaultDigits) at \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)"
private let clockFormat: Date.FormatString =
  "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)"
private let captureRunFormat: Date.FormatString =
  "\(day: .defaultDigits) \(month: .abbreviated) \(year: .defaultDigits) at \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)"

/// `1 Dec 2026 at 19:52` in the phone's time zone, or empty when the text isn't a stored timestamp.
public func receivedTimeText(_ isoInstant: String, timeZone: TimeZone = .current) -> String {
  parseInstant(isoInstant).map { phoneTimeText($0, receivedFormat, timeZone) } ?? ""
}

/// `19:52` in the phone's time zone, or empty when the text isn't a stored timestamp.
public func clockTimeText(_ isoInstant: String, timeZone: TimeZone = .current) -> String {
  parseInstant(isoInstant).map { phoneTimeText($0, clockFormat, timeZone) } ?? ""
}

/// `1 Dec 2026 at 19:52:03` in the phone's time zone.
public func captureRunTimeText(_ instant: EpochMs, timeZone: TimeZone = .current) -> String {
  phoneTimeText(instant, captureRunFormat, timeZone)
}

/// `1 Dec 2026 at 19:52` in the phone's time zone.
public func captureLogStartText(_ instant: EpochMs, timeZone: TimeZone = .current) -> String {
  phoneTimeText(instant, receivedFormat, timeZone)
}

private func phoneTimeText(_ instant: EpochMs, _ format: Date.FormatString, _ timeZone: TimeZone) -> String {
  let style = Date.VerbatimFormatStyle(
    format: format, locale: Locale(identifier: "en_GB"), timeZone: timeZone, calendar: Calendar(identifier: .gregorian)
  )
  return date(fromEpochMs: instant).formatted(style)
}
