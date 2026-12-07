import Foundation

// MIB texts each transfer with its amount, so its one-time password adds nothing to review.
public func isIgnoredSms(_ body: String) -> Bool {
  body.trimmingSmsWhitespace().starts(with: /Your FaisaMobile OTP is [0-9]{4,8}\b/.wordBoundaryKind(.simple).asciiOnlyWordCharacters())
}
