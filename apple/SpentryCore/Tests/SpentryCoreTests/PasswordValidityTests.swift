import Testing
@testable import SpentryCore

private let bmlOtp =
  "BML Internet Banking: Your One Time Password is 566302. It will expire after use or after 11/11/2026 10:11:08 MVT. Do not share your OTP."
private let cardOtp =
  "Your One Time Password is 340421 for transaction MVR 1312.46 at STELCO. It will expire after 02/12/2026 10:35:25 MVT. Do not share your OTP"

@Suite("passwordValidity") struct PasswordValidityTests {
  // 2026-11-11T05:10:00Z
  let loggedAt = utcEpochMs(year: 2026, monthIndex: 10, day: 11, hour: 5, minute: 10)

  @Test("reads the expiry from the SMS and counts back 2 minutes") func readsExpiry() {
    #expect(
      passwordValidity(bmlOtp, receivedAt: loggedAt)
        == PasswordValidity(
          issuedAt: utcEpochMs(year: 2026, monthIndex: 10, day: 11, hour: 5, minute: 9, second: 8),
          expiresAt: utcEpochMs(year: 2026, monthIndex: 10, day: 11, hour: 5, minute: 11, second: 8)
        )
    )
  }

  @Test("reads the expiry from a card payment password") func readsCardExpiry() {
    #expect(passwordValidity(cardOtp, receivedAt: loggedAt).expiresAt == utcEpochMs(year: 2026, monthIndex: 11, day: 2, hour: 5, minute: 35, second: 25))
  }

  @Test("falls back to when the SMS was logged if it states no valid expiry") func fallsBack() {
    let noExpiry = "BML Internet Banking: Your One Time Password is 566302. Do not share your OTP."
    let impossibleExpiry = bmlOtp.replacingOccurrences(of: "11/11/2026", with: "31/11/2026")
    for body in [noExpiry, impossibleExpiry] {
      #expect(
        passwordValidity(body, receivedAt: loggedAt)
          == PasswordValidity(issuedAt: loggedAt, expiresAt: utcEpochMs(year: 2026, monthIndex: 10, day: 11, hour: 5, minute: 12))
      )
    }
  }
}
