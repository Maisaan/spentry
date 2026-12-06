import Foundation

// MIB texts each transfer with its amount, so its one-time password adds nothing to review.
private let mibOneTimePassword = JSRegex.compile(#"^Your FaisaMobile OTP is [0-9]{4,8}"# + JSRegex.wordBoundary)

public func isIgnoredSms(_ body: String) -> Bool {
  mibOneTimePassword.matches(body.jsTrimmed)
}
