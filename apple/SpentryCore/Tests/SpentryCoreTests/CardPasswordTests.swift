import Testing
@testable import SpentryCore

@Suite("parseCardPasswordSms") struct CardPasswordTests {
  @Test("reads the amount and merchant of a card payment password") func readsAmountAndMerchant() {
    #expect(
      parseCardPasswordSms(
        " Your One Time Password is 340421 for transaction MVR 1312.46 at STELCO. It will expire after 02/12/2026 10:35:25 MVT. Do not share your OTP\n"
      ) == CardPassword(currency: "MVR", amountMinor: 131246, merchant: "STELCO")
    )
  }

  @Test("keeps dots inside the merchant name") func keepsDots() {
    #expect(
      parseCardPasswordSms(
        "Your One Time Password is 733163 for transaction USD 3.74 at AMAZON.COM. It will expire after 02/12/2026 07:11:40 MVT. Do not share your OTP"
      ) == CardPassword(currency: "USD", amountMinor: 374, merchant: "AMAZON.COM")
    )
  }

  @Test("ignores other one-time passwords") func ignoresOthers() {
    #expect(
      parseCardPasswordSms(
        "BML Internet Banking: Your One Time Password is 566302. It will expire after use or after 11/11/2026 10:11:08 MVT."
      ) == nil
    )
  }
}
