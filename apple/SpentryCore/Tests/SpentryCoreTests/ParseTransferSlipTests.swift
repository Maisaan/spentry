import Testing
@testable import SpentryCore

private func line(_ text: String, _ left: Double, _ top: Double, _ width: Double, _ height: Double) -> RecognizedLine {
  RecognizedLine(text: text, left: left, top: top, width: width, height: height)
}

private func replacingText(_ lines: [RecognizedLine], _ text: String, with replacement: String) -> [RecognizedLine] {
  lines.map { $0.text == text ? RecognizedLine(text: replacement, left: $0.left, top: $0.top, width: $0.width, height: $0.height) : $0 }
}

// Positions are what Apple Vision read from real slips; names and ids are made up.
private let bmlHistorySlip = [
  line("Л", 0.46, 0.039, 0.077, 0.042),
  line("Transfer successful", 0.35, 0.132, 0.301, 0.017),
  line("7,000.00", 0.353, 0.193, 0.292, 0.037),
  line("MVR", 0.451, 0.234, 0.101, 0.019),
  line("Status", 0.058, 0.297, 0.099, 0.014),
  line("SUCCESS", 0.742, 0.292, 0.199, 0.017),
  line("Transaction ID", 0.061, 0.362, 0.224, 0.012),
  line("BLAZ123456789", 0.52, 0.358, 0.42, 0.017),
  line("Post date", 0.058, 0.427, 0.148, 0.014),
  line("01/12/2026", 0.706, 0.423, 0.233, 0.017),
  line("Transaction date", 0.058, 0.491, 0.264, 0.015),
  line("01/12/2026", 0.702, 0.487, 0.236, 0.017),
  line("From", 0.061, 0.557, 0.08, 0.012),
  line("7730000012101", 0.6, 0.552, 0.34, 0.017),
  line("Reference", 0.061, 0.622, 0.156, 0.013),
  line("TRF2026120116204512", 0.47, 0.618, 0.47, 0.017),
  line("Amount", 0.058, 0.687, 0.126, 0.014),
  line("MVR -7,000.00", 0.638, 0.681, 0.304, 0.025),
  line("Description", 0.061, 0.751, 0.175, 0.016),
  line("01-12-2026 16-20-45", 0.488, 0.747, 0.454, 0.019),
  line("Ahmed Ali Mohamed", 0.32, 0.772, 0.62, 0.022),
  line("7730000099876", 0.69, 0.797, 0.25, 0.02),
  line("Internet Banking", 0.607, 0.819, 0.333, 0.025),
  line("Bank of Maldives", 0.347, 0.955, 0.294, 0.016),
]

private let bmlFreshSlip = [
  line("Thank you. Transfer transaction is successful.", 0.156, 0.151, 0.689, 0.018),
  line("1.00", 0.421, 0.219, 0.156, 0.038),
  line("MVR", 0.451, 0.27, 0.101, 0.02),
  line("Status", 0.055, 0.352, 0.107, 0.022),
  line("SUCCESS", 0.751, 0.353, 0.189, 0.017),
  line("Message", 0.057, 0.432, 0.148, 0.023),
  line("Thank you. Transfer transaction is", 0.278, 0.414, 0.662, 0.029),
  line("successful.", 0.726, 0.447, 0.214, 0.022),
  line("Reference", 0.057, 0.512, 0.161, 0.022),
  line("TRF2026120418013377", 0.5, 0.51, 0.44, 0.022),
  line("Transaction date", 0.06, 0.577, 0.262, 0.02),
  line("04/12/2026 18:01", 0.607, 0.577, 0.333, 0.022),
  line("From", 0.055, 0.641, 0.09, 0.022),
  line("Mohamed Ibrahim", 0.55, 0.641, 0.39, 0.022),
  line("To", 0.057, 0.722, 0.041, 0.017),
  line("Aisha Rasheed", 0.59, 0.705, 0.35, 0.022),
  line("7730000123486", 0.62, 0.741, 0.317, 0.013),
  line("Amount", 0.057, 0.803, 0.129, 0.019),
  line("MVR 1.00", 0.759, 0.802, 0.181, 0.023),
  line("Bank of Maldives", 0.358, 0.946, 0.29, 0.021),
]

private func mibSlip(_ heroAmount: String, _ heroStatus: String, _ dateLabel: String) -> [RecognizedLine] {
  [
    line("MM", 0.221, 0.156, 0.093, 0.025),
    line("H", 0.704, 0.156, 0.043, 0.025),
    line("Mohamed Ibrahim", 0.125, 0.233, 0.3, 0.016),
    line("Hussain Ali", 0.621, 0.231, 0.25, 0.019),
    line(heroAmount, 0.376, 0.322, 0.241, 0.032),
    line(heroStatus, 0.331, 0.369, 0.339, 0.019),
    line("Transaction#", 0.048, 0.442, 0.213, 0.016),
    line("1034567851", 0.75, 0.443, 0.2, 0.015),
    line("From", 0.05, 0.505, 0.087, 0.015),
    line("Mohamed Ibrahim", 0.6, 0.503, 0.35, 0.016),
    line("To", 0.048, 0.571, 0.045, 0.017),
    line("Hussain Ali", 0.75, 0.555, 0.2, 0.017),
    line("90103456789000", 0.605, 0.583, 0.344, 0.016),
    line("Bank", 0.051, 0.64, 0.083, 0.017),
    line("Maldives Islamic Bank", 0.592, 0.64, 0.363, 0.018),
    line("Transaction Type", 0.048, 0.699, 0.28, 0.024),
    line("Transaction Date", 0.048, 0.76, 0.28, 0.021),
    line("MIB Transfer", 0.747, 0.699, 0.208, 0.019),
    line("04 Dec 2026 18:08", 0.635, 0.76, 0.315, 0.019),
    line(dateLabel, 0.048, 0.821, 0.259, 0.021),
    line("04 Dec 2026", 0.736, 0.821, 0.216, 0.019),
    line("Remarks", 0.048, 0.882, 0.147, 0.022),
    line("N/A", 0.877, 0.882, 0.072, 0.019),
    line("MALDIVES ISLAMIC BANK", 0.301, 0.945, 0.472, 0.02),
  ]
}

@Suite("parseTransferSlip") struct ParseTransferSlipTests {
  @Test("reads a BML history slip, taking the time and payee from its description") func readsBmlHistorySlip() throws {
    let slip = try #require(parseTransferSlip(bmlHistorySlip))
    #expect(slip.bank == .BML)
    #expect(slip.occurredAt == "2026-12-01T16:20:45+05:00")
    #expect(slip.currency == "MVR")
    #expect(slip.amountMinor == 700000)
    #expect(slip.recipient == "Ahmed Ali Mohamed")
    #expect(slip.references == ["TRF2026120116204512", "BLAZ123456789"])
    #expect(slip.isIncoming == false)
    #expect(slip.isSuccessful == true)
  }

  @Test("reads a fresh BML slip") func readsFreshBmlSlip() throws {
    let slip = try #require(parseTransferSlip(bmlFreshSlip))
    #expect(slip.bank == .BML)
    #expect(slip.occurredAt == "2026-12-04T18:01:00+05:00")
    #expect(slip.currency == "MVR")
    #expect(slip.amountMinor == 100)
    #expect(slip.recipient == "Aisha Rasheed")
    #expect(slip.references == ["TRF2026120418013377"])
    #expect(slip.isIncoming == false)
  }

  @Test("reads fresh and history MIB slips of one transfer alike") func readsMibSlipsAlike() throws {
    for lines in [mibSlip("MVR 1.00", "Transfer Successful", "Processed Date"), mibSlip("-MVR 1.00", "Processed", "Post Date")] {
      let slip = try #require(parseTransferSlip(lines))
      #expect(slip.bank == .MIB)
      #expect(slip.occurredAt == "2026-12-04T18:08:00+05:00")
      #expect(slip.currency == "MVR")
      #expect(slip.amountMinor == 100)
      #expect(slip.recipient == "Hussain Ali")
      #expect(slip.references == ["1034567851"])
      #expect(slip.isIncoming == false)
    }
  }

  @Test("reads an MIB slip as MIB when the money went to a BML account") func readsMibSlipToBml() {
    let toBml = replacingText(mibSlip("MVR 1.00", "Transfer Successful", "Processed Date"), "Maldives Islamic Bank", with: "Bank of Maldives")
    #expect(parseTransferSlip(toBml)?.bank == .MIB)
  }

  @Test("flags a history slip without a minus sign as money coming in") func flagsIncoming() {
    #expect(parseTransferSlip(mibSlip("MVR 1.00", "Processed", "Post Date"))?.isIncoming == true)
  }

  @Test("flags a slip whose status is not a success") func flagsFailure() {
    #expect(parseTransferSlip(replacingText(bmlFreshSlip, "SUCCESS", with: "FAILED"))?.isSuccessful == false)
  }

  @Test("spots a transfer to your own account when the slip names you on both ends") func spotsSelfTransfer() throws {
    #expect(parseTransferSlip(bmlFreshSlip)?.isSelfTransfer == false)
    let toSelf = try #require(parseTransferSlip(replacingText(bmlFreshSlip, "Aisha Rasheed", with: "MOHAMED  ibrahim")))
    #expect(toSelf.isSelfTransfer == true)
    #expect(toSelf.recipient == "MOHAMED  ibrahim")
  }

  @Test("keeps the slip text label by label") func keepsText() {
    #expect(parseTransferSlip(bmlFreshSlip)?.text.contains("To: Aisha Rasheed / 7730000123486") == true)
  }

  @Test("rejects a slip for nothing or on a day that doesn't exist") func rejectsZeroAmountsAndImpossibleDays() {
    #expect(parseTransferSlip(replacingText(replacingText(bmlFreshSlip, "MVR 1.00", with: "MVR 0.00"), "1.00", with: "0.00")) == nil)
    #expect(parseTransferSlip(replacingText(bmlFreshSlip, "04/12/2026 18:01", with: "31/02/2026 18:01")) == nil)
    #expect(parseTransferSlip(replacingText(bmlFreshSlip, "04/12/2026 18:01", with: "04/12/2026 24:01")) == nil)
  }

  @Test("rejects images that are not bank slips") func rejectsNonSlips() {
    #expect(parseTransferSlip([line("Grocery list", 0.1, 0.1, 0.3, 0.02), line("Milk 12.00", 0.1, 0.2, 0.3, 0.02)]) == nil)
    #expect(parseTransferSlip(bmlFreshSlip.filter { !$0.text.contains("MVR") && !$0.text.contains("Amount") }) == nil)
  }
}
