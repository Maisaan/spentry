import Testing
@testable import SpentryCore

private let bmlOtp =
  "BML Internet Banking: Your One Time Password is 566302. It will expire after use or after 11/11/2026 10:11:08 MVT. Do not share your OTP."

@Suite("possibleTransferBank") struct PossibleTransferTests {
  @Test("flags a BML one-time password as a possible BML transfer") func flagsBmlOtp() {
    #expect(possibleTransferBank("  \(bmlOtp)\n") == .BML)
  }

  @Test("ignores other messages") func ignoresOthers() {
    #expect(possibleTransferBank("Your OTP for online banking is 482913.") == nil)
    #expect(possibleTransferBank("Fwd: \(bmlOtp)") == nil)
  }
}
