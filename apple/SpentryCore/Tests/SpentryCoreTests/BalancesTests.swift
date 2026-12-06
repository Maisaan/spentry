import Testing
@testable import SpentryCore

private func half(_ amountMinor: Int, paid: [String] = []) -> Split {
  Split(ratio: ["a": 5000, "b": 5000], shares: ["a": amountMinor / 2, "b": amountMinor / 2], paid: paid)
}

// The week from planning: A buys groceries and rent, B pays for dinner; coffee and AC stay individual.
private let week: [SplitEntry] = [
  SplitEntry(memberId: "a", currency: "MVR", split: nil),
  SplitEntry(memberId: "a", currency: "MVR", split: half(60000)),
  SplitEntry(memberId: "b", currency: "MVR", split: half(30000)),
  SplitEntry(memberId: "a", currency: "MVR", split: half(400000)),
  SplitEntry(memberId: "a", currency: "MVR", split: nil),
]

private let settledWeek = week.map { entry in
  var settled = entry
  settled.split?.paid = ["a", "b"]
  return settled
}

@Suite("household balances") struct BalancesTests {
  @Test("shows each side of what is owed, from either member’s phone") func showsBothSides() {
    #expect(outstandingBalances(week, me: "a") == [MemberBalance(memberId: "b", currency: "MVR", owedToMeMinor: 230000, iOweMinor: 15000)])
    #expect(outstandingBalances(week, me: "b") == [MemberBalance(memberId: "a", currency: "MVR", owedToMeMinor: 15000, iOweMinor: 230000)])
  }

  @Test("drops a share once the payer marks it paid") func dropsPaidShares() {
    #expect(outstandingBalances(settledWeek, me: "a") == [])
  }

  @Test("keeps currencies apart") func keepsCurrenciesApart() {
    let entries = [
      SplitEntry(memberId: "a", currency: "USD", split: half(2000)),
      SplitEntry(memberId: "a", currency: "MVR", split: half(1000)),
    ]
    #expect(
      outstandingBalances(entries, me: "a") == [
        MemberBalance(memberId: "b", currency: "USD", owedToMeMinor: 1000, iOweMinor: 0),
        MemberBalance(memberId: "b", currency: "MVR", owedToMeMinor: 500, iOweMinor: 0),
      ]
    )
  }

  @Test("works out how much of the month’s spending was really yours, paid or not") func shareAdjustmentsForMonth() {
    #expect(shareAdjustments(settledWeek, me: "a") == [ShareAdjustment(currency: "MVR", theirShareOfMineMinor: 230000, myShareOfTheirsMinor: 15000)])
  }
}
