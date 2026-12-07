import Foundation

private let passwordLifetimeMs: EpochMs = 2 * 60_000

public struct PasswordValidity: Equatable, Sendable {
  public var issuedAt: EpochMs
  public var expiresAt: EpochMs

  public init(issuedAt: EpochMs, expiresAt: EpochMs) {
    self.issuedAt = issuedAt
    self.expiresAt = expiresAt
  }
}

// The SMS states when the password expires; the Shortcut's run time can lag by a minute or more.
public func passwordValidity(_ body: String, receivedAt: EpochMs) -> PasswordValidity {
  let passwordExpiry =
    /expire after (?:use or after )?(?<day>[0-9]{2})\/(?<month>[0-9]{2})\/20(?<year>[0-9]{2}) (?<hour>[0-9]{2}):(?<minute>[0-9]{2}):(?<second>[0-9]{2}) MVT/
  guard
    let expiry = body.firstMatch(of: passwordExpiry),
    let expiresAt = bankTime(
      twoDigitYear: expiry.year, month: expiry.month, day: expiry.day, hour: expiry.hour, minute: expiry.minute, second: expiry.second
    )
  else {
    return PasswordValidity(issuedAt: receivedAt, expiresAt: receivedAt + passwordLifetimeMs)
  }
  return PasswordValidity(issuedAt: expiresAt - passwordLifetimeMs, expiresAt: expiresAt)
}
