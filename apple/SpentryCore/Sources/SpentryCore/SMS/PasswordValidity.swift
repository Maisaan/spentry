import Foundation

private let passwordLifetimeMs: EpochMs = 2 * 60_000
private let passwordExpiry = JSRegex.compile(
  #"expire after (?:use or after )?([0-9]{2})/([0-9]{2})/20([0-9]{2}) ([0-9]{2}):([0-9]{2}):([0-9]{2}) MVT"#
)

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
  guard
    let expiry = passwordExpiry.firstMatch(in: body),
    let expiresAt = maldivesInstant(
      year: 2000 + Int(expiry[3]!)!, month: Int(expiry[2]!)!, day: Int(expiry[1]!)!,
      hour: Int(expiry[4]!)!, minute: Int(expiry[5]!)!, second: Int(expiry[6]!)!
    )
  else {
    return PasswordValidity(issuedAt: receivedAt, expiresAt: receivedAt + passwordLifetimeMs)
  }
  return PasswordValidity(issuedAt: expiresAt - passwordLifetimeMs, expiresAt: expiresAt)
}
