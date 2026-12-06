import Testing
@testable import SpentryCore

private let fundTransfer =
  "Fund Transfer from your account 90103***91000 for MVR 1.00 was processed on 04/12/2026 18:08:29. Ref. no. 123-456"
private let favaraTransfer =
  "Favara Transfer from your account 90403***91000 for MVR 1,250.50 was processed on 04/12/2026 18:07:54. Ref. no. 789-01"

@Suite("parseTransferSms") struct ParseTransferSmsTests {
  @Test("reads an MIB fund transfer") func readsFundTransfer() {
    #expect(
      parseTransferSms(" \(fundTransfer)\n")
        == SmsTransfer(bank: .MIB, occurredAt: "2026-12-04T18:08:29+05:00", currency: "MVR", amountMinor: 100, referenceNo: "123-456")
    )
  }

  @Test("reads an MIB Favara transfer to another bank") func readsFavaraTransfer() {
    let transfer = parseTransferSms(favaraTransfer)
    #expect(transfer?.amountMinor == 125050)
    #expect(transfer?.referenceNo == "789-01")
  }

  @Test("ignores other messages") func ignoresOthers() {
    #expect(parseTransferSms("Fwd: \(fundTransfer)") == nil)
    #expect(parseTransferSms(fundTransfer.replacingOccurrences(of: "04/12/2026", with: "31/02/2026")) == nil)
  }
}

@Suite("isIgnoredSms") struct IgnoredSmsTests {
  @Test("ignores MIB one-time passwords, which MIB follows with the transfer itself") func ignoresMibOtp() {
    #expect(isIgnoredSms("Your FaisaMobile OTP is 123456\n\nPlease don’t share it with anybody.") == true)
    #expect(isIgnoredSms(fundTransfer) == false)
  }
}
