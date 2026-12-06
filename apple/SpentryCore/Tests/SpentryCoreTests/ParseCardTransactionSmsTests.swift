import Testing
@testable import SpentryCore

@Suite("parseCardTransactionSms") struct ParseCardTransactionSmsTests {
  @Suite("BML") struct BML {
    let sample =
      "Transaction from 2207 on 21/11/26 at 19:00:21 for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx."

    @Test("parses the real sample message") func parsesSample() {
      #expect(
        parseCardTransactionSms(sample)
          == CardTransaction(
            bank: .BML, cardLast4: "2207", occurredAt: "2026-11-21T19:00:21+05:00", currency: "MVR", amountMinor: 30000,
            merchant: "STOCKMAN", referenceNo: "xxxx", approvalCode: "xxx"
          )
      )
    }

    @Test("parses a real foreign-currency message with a space-padded merchant") func parsesForeignCurrency() {
      let sms =
        "Transaction from 2207 on 06/11/26 at 09:36:00 for USD17.99 at Netflix.com               was processed. Reference No:xxx, Approval Code:xx."
      let parsed = parseCardTransactionSms(sms)
      #expect(parsed?.currency == "USD")
      #expect(parsed?.amountMinor == 1799)
      #expect(parsed?.merchant == "Netflix.com")
    }

    @Test("parses a real message with an ungrouped four-digit amount") func parsesUngroupedAmount() {
      let sms =
        "Transaction from 2207 on 21/11/26 at 18:13:28 for MVR1367.00 at SUPERMART was processed. Reference No:xxxxxx, Approval Code:xxxxx."
      let parsed = parseCardTransactionSms(sms)
      #expect(parsed?.occurredAt == "2026-11-21T18:13:28+05:00")
      #expect(parsed?.amountMinor == 136700)
      #expect(parsed?.merchant == "SUPERMART")
    }

    @Test("keeps multi-word merchants, even ones containing \"was\"") func keepsMultiWordMerchants() {
      let sms = sample.replacingOccurrences(of: "STOCKMAN", with: "WAS MART MALE")
      #expect(parseCardTransactionSms(sms)?.merchant == "WAS MART MALE")
    }

    @Test("tolerates a line break between the two sentences") func toleratesLineBreak() {
      let sms = sample.replacingOccurrences(of: "processed. Reference", with: "processed.\nReference")
      #expect(parseCardTransactionSms(sms)?.referenceNo == "xxxx")
    }

    @Test("leaves outcomes other than \"processed\" unrecognized") func leavesOtherOutcomes() {
      #expect(parseCardTransactionSms(sample.replacingOccurrences(of: "processed", with: "declined")) == nil)
    }

    @Test("rejects a blank merchant") func rejectsBlankMerchant() {
      #expect(parseCardTransactionSms(sample.replacingOccurrences(of: "STOCKMAN", with: "   ")) == nil)
    }
  }

  @Suite("MIB") struct MIB {
    let sample =
      "Your POS PURCHASE from ***7959 for 245.00 MVR at EYDIA, MV on 17.08.26 11:57 was processed successfully. Approval Code: xxx"

    @Test("parses the real sample message") func parsesSample() {
      #expect(
        parseCardTransactionSms(sample)
          == CardTransaction(
            bank: .MIB, cardLast4: "7959", occurredAt: "2026-08-17T11:57:00+05:00", currency: "MVR", amountMinor: 24500,
            merchant: "EYDIA", merchantCountry: "MV", approvalCode: "xxx"
          )
      )
    }

    @Test("parses a real message with an ungrouped four-digit amount and a numbered merchant") func parsesNumberedMerchant() {
      let sms =
        "Your POS PURCHASE from ***7959 for 1476.01 MVR at ADK PHARMACY 19, MV on 13.08.25 10:23 was processed successfully. Approval Code: xxxx"
      let parsed = parseCardTransactionSms(sms)
      #expect(parsed?.occurredAt == "2025-08-13T10:23:00+05:00")
      #expect(parsed?.amountMinor == 147601)
      #expect(parsed?.merchant == "ADK PHARMACY 19")
      #expect(parsed?.merchantCountry == "MV")
    }

    @Test("splits only the trailing country code off merchants that contain commas") func splitsTrailingCountry() {
      let parsed = parseCardTransactionSms(sample.replacingOccurrences(of: "EYDIA, MV", with: "FOO, BAR PVT LTD, MV"))
      #expect(parsed?.merchant == "FOO, BAR PVT LTD")
      #expect(parsed?.merchantCountry == "MV")
    }

    @Test("splits the country code off a space-padded merchant field") func splitsPaddedCountry() {
      let parsed = parseCardTransactionSms(sample.replacingOccurrences(of: "EYDIA, MV on", with: "EYDIA, MV       on"))
      #expect(parsed?.merchant == "EYDIA")
      #expect(parsed?.merchantCountry == "MV")
    }

    @Test("accepts merchants without a country code") func acceptsNoCountry() {
      let parsed = parseCardTransactionSms(sample.replacingOccurrences(of: "EYDIA, MV", with: "EYDIA"))
      #expect(parsed?.merchant == "EYDIA")
      #expect(parsed != nil && parsed?.merchantCountry == nil)
    }

    @Test("accepts a trailing period after the approval code") func acceptsTrailingPeriod() {
      #expect(parseCardTransactionSms("\(sample).")?.approvalCode == "xxx")
    }

    @Test("leaves transaction types other than POS PURCHASE unrecognized") func leavesOtherTypes() {
      #expect(parseCardTransactionSms(sample.replacingOccurrences(of: "POS PURCHASE", with: "REFUND")) == nil)
      #expect(parseCardTransactionSms(sample.replacingOccurrences(of: "POS PURCHASE", with: "ATM WITHDRAWAL")) == nil)
    }
  }

  @Suite("amounts") struct Amounts {
    static func bmlWithAmount(_ amount: String) -> String {
      "Transaction from 2207 on 21/11/26 at 19:00:21 for MVR\(amount) at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx."
    }
    static func mibWithAmount(_ amount: String) -> String {
      "Your POS PURCHASE from ***7959 for \(amount) MVR at EYDIA, MV on 17.08.26 11:57 was processed successfully. Approval Code: xxx"
    }

    @Test("parses %s without float rounding", arguments: [
      ("999.99", 99999),
      ("1000.00", 100000),
      ("1,000.00", 100000),
      ("1,234,567.89", 123456789),
    ])
    func parsesWithoutRounding(amount: String, minorUnits: Int) {
      #expect(parseCardTransactionSms(Self.bmlWithAmount(amount))?.amountMinor == minorUnits)
      #expect(parseCardTransactionSms(Self.mibWithAmount(amount))?.amountMinor == minorUnits)
    }

    @Test("rejects malformed amount %s", arguments: ["1234,567.89", "1,23.45", "300", "300.0"])
    func rejectsMalformed(amount: String) {
      #expect(parseCardTransactionSms(Self.bmlWithAmount(amount)) == nil)
    }

    @Test("rejects amounts too large to count exactly") func rejectsTooLarge() {
      #expect(parseCardTransactionSms(Self.bmlWithAmount("99999999999999999.00")) == nil)
    }
  }

  @Suite("timestamps") struct Timestamps {
    static func bmlAt(_ date: String, _ time: String) -> String {
      "Transaction from 2207 on \(date) at \(time) for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx."
    }

    @Test("accepts a leap day") func acceptsLeapDay() {
      #expect(parseCardTransactionSms(Self.bmlAt("29/02/28", "10:00:00"))?.occurredAt == "2028-02-29T10:00:00+05:00")
    }

    @Test("rejects impossible date %s %s", arguments: [
      ("29/02/26", "10:00:00"),
      ("31/04/26", "10:00:00"),
      ("00/01/26", "10:00:00"),
      ("21/13/26", "10:00:00"),
      ("21/11/26", "24:00:00"),
      ("21/11/26", "12:60:00"),
    ])
    func rejectsImpossibleDate(date: String, time: String) {
      #expect(parseCardTransactionSms(Self.bmlAt(date, time)) == nil)
    }
  }

  @Test("returns null for messages in other formats") func returnsNilForOtherFormats() {
    #expect(parseCardTransactionSms("Your OTP is 123456") == nil)
  }
}
