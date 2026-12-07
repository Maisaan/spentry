import Foundation

/// `1 Dec 2026 at 19:52` in the phone's time zone, or empty when the text isn't a stored timestamp.
public func receivedTimeText(_ isoInstant: String, timeZone: TimeZone = .current) -> String {
  instantText(isoInstant, format: "d MMM y 'at' HH:mm", timeZone: timeZone)
}

/// `19:52` in the phone's time zone, or empty when the text isn't a stored timestamp.
public func clockTimeText(_ isoInstant: String, timeZone: TimeZone = .current) -> String {
  instantText(isoInstant, format: "HH:mm", timeZone: timeZone)
}

/// `1 Dec 2026, 19:52:03` in the phone's time zone.
public func captureRunTimeText(_ instant: EpochMs, timeZone: TimeZone = .current) -> String {
  englishGBFormatter(date: .medium, time: .medium, timeZone: timeZone).string(from: date(fromEpochMs: instant))
}

/// `1 Dec 2026, 19:52` in the phone's time zone.
public func captureLogStartText(_ instant: EpochMs, timeZone: TimeZone = .current) -> String {
  englishGBFormatter(date: .medium, time: .short, timeZone: timeZone).string(from: date(fromEpochMs: instant))
}

private func englishGBFormatter(date: DateFormatter.Style, time: DateFormatter.Style, timeZone: TimeZone) -> DateFormatter {
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: "en_GB")
  formatter.timeZone = timeZone
  formatter.dateStyle = date
  formatter.timeStyle = time
  return formatter
}

private func instantText(_ isoInstant: String, format: String, timeZone: TimeZone) -> String {
  guard let instant = parseInstant(isoInstant) else { return "" }
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: "en_GB")
  formatter.dateFormat = format
  formatter.timeZone = timeZone
  return formatter.string(from: Date(timeIntervalSince1970: Double(instant) / 1000))
}
