import Testing
@testable import SpentryCore

@Suite("parseTransferReply") struct TransferReplyTests {
  @Test("reads %j", arguments: [
    ("Ali, 500", TransferDetails(recipient: "Ali", currency: "MVR", amountMinor: 50000)),
    (" Ali Mohamed ,1,250.5 ", TransferDetails(recipient: "Ali Mohamed", currency: "MVR", amountMinor: 125050)),
    ("Netflix, USD 17.99", TransferDetails(recipient: "Netflix", currency: "USD", amountMinor: 1799)),
    ("Shop, 20 usd", TransferDetails(recipient: "Shop", currency: "USD", amountMinor: 2000)),
    ("Smith, John, 500", TransferDetails(recipient: "Smith, John", currency: "MVR", amountMinor: 50000)),
  ])
  func reads(reply: String, expected: TransferDetails) {
    #expect(parseTransferReply(reply) == expected)
  }

  @Test("rejects %j", arguments: ["Ali 500", ", 500", "Ali,", "Ali, 0", "Ali, five hundred", "Ali, 5.555", "Ali, USD 5 EUR"])
  func rejects(reply: String) {
    #expect(parseTransferReply(reply) == nil)
  }
}

@Suite("parseAmount") struct ParseAmountTests {
  @Test("rejects badly grouped thousands") func rejectsBadGrouping() {
    #expect(parseAmount("1,25") == nil)
    #expect(parseAmount("12,500") == ParsedAmount(currency: "MVR", amountMinor: 1250000))
  }

  @Test("keeps a bare amount in the given currency") func keepsDefaultCurrency() {
    #expect(parseAmount("18", defaultCurrency: "USD") == ParsedAmount(currency: "USD", amountMinor: 1800))
    #expect(parseAmount("MVR 18", defaultCurrency: "USD") == ParsedAmount(currency: "MVR", amountMinor: 1800))
  }
}
