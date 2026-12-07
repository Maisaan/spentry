import Testing
@testable import SpentryCore

private let bmlOtp =
  "BML Internet Banking: Your One Time Password is 566302. It will expire after use or after 11/11/2026 10:11:08 MVT. Do not share your OTP."
private let cardOtp =
  "Your One Time Password is 340421 for transaction MVR 1312.46 at STELCO. It will expire after 02/12/2026 10:35:25 MVT. Do not share your OTP"

@Suite("passwordValidity") struct PasswordValidityTests {
  // 2026-11-11T05:10:00Z
  let loggedAt = parseInstant("2026-11-11T05:10:00Z")!

  @Test("reads the expiry from the SMS and counts back 2 minutes") func readsExpiry() {
    #expect(
      passwordValidity(bmlOtp, receivedAt: loggedAt)
        == PasswordValidity(
          issuedAt: parseInstant("2026-11-11T05:09:08Z")!,
          expiresAt: parseInstant("2026-11-11T05:11:08Z")!
        )
    )
  }

  @Test("reads the expiry from a card payment password") func readsCardExpiry() {
    #expect(passwordValidity(cardOtp, receivedAt: loggedAt).expiresAt == parseInstant("2026-12-02T05:35:25Z")!)
  }

  @Test("falls back to when the SMS was logged if it states no valid expiry") func fallsBack() {
    let noExpiry = "BML Internet Banking: Your One Time Password is 566302. Do not share your OTP."
    let impossibleExpiry = bmlOtp.replacingOccurrences(of: "11/11/2026", with: "31/11/2026")
    for body in [noExpiry, impossibleExpiry] {
      #expect(
        passwordValidity(body, receivedAt: loggedAt)
          == PasswordValidity(issuedAt: loggedAt, expiresAt: parseInstant("2026-11-11T05:12:00Z")!)
      )
    }
  }
}
