import Testing
@testable import SpentryCore

private func half(_ amountMinor: Int, _ paid: [String] = []) -> Split {
  Split(ratio: ["a": 5000, "b": 5000], shares: ["a": amountMinor / 2, "b": amountMinor / 2], paid: paid)
}

@Suite("month breakdown") struct MonthBreakdownTests {
  @Test("turns what you paid into your share, and counts what is still owed either way") func turnsPaidIntoShare() {
    let month = [
      SplitEntry(memberId: "a", currency: "MVR", split: half(60000, ["b"])),
      SplitEntry(memberId: "b", currency: "MVR", split: half(30000)),
      SplitEntry(memberId: "a", currency: "USD", split: half(2000)),
    ]
    let earlier = [SplitEntry(memberId: "a", currency: "MVR", split: half(10000))]

    #expect(
      monthBreakdown(100000, month, month + earlier, me: "a", rates: ["USD": 15.42])
        == MonthBreakdown(
          paidMinor: 100000,
          myShareMinor: 100000 - 30000 + 15000 - 15420,
          owedToMeMinor: 15420 + 5000,
          iOweMinor: 15000
        )
    )
  }
}
