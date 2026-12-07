import Foundation
import Testing
@testable import SpentryCore

private struct Purchase: SpendingSource {
  var category: CategoryId
  var currency: String
  var amountMinor: Int
  var lending: Lending?
  var isSelfTransfer: Bool
}

private func owing(_ owedMinor: Int, _ repaidMinor: Int) -> Lending {
  Lending(repaidMinor: repaidMinor, owedMinor: owedMinor, lastRepaidAt: nil)
}

@Suite("spendingOf") struct SpendingOfTests {
  @Test("counts purchases and transfers in every currency")
  func countsPurchasesAndTransfers() {
    #expect(
      spendingOf([
        Purchase(category: .food, currency: "MVR", amountMinor: 500, lending: nil, isSelfTransfer: false),
        Purchase(category: .transfers, currency: "MVR", amountMinor: 700000, lending: nil, isSelfTransfer: false),
        Purchase(category: .subscriptions, currency: "USD", amountMinor: 1799, lending: nil, isSelfTransfer: false),
      ]) == [
        Spending(group: .category(.food), currency: "MVR", amountMinor: 500),
        Spending(group: .category(.transfers), currency: "MVR", amountMinor: 700000),
        Spending(group: .category(.subscriptions), currency: "USD", amountMinor: 1799),
      ]
    )
  }

  @Test("leaves out transfers between your own accounts")
  func leavesOutSelfTransfers() {
    #expect(
      spendingOf([
        Purchase(category: .transfers, currency: "MVR", amountMinor: 700000, lending: nil, isSelfTransfer: true),
        Purchase(category: .food, currency: "MVR", amountMinor: 500, lending: nil, isSelfTransfer: false),
      ]) == [Spending(group: .category(.food), currency: "MVR", amountMinor: 500)]
    )
  }

  @Test("counts a lending for what is still owed, whatever its category")
  func countsALendingForWhatIsOwed() {
    #expect(
      spendingOf([
        Purchase(category: .transfers, currency: "MVR", amountMinor: 1000000, lending: owing(1000000, 0), isSelfTransfer: false),
        Purchase(category: .food, currency: "MVR", amountMinor: 20000, lending: owing(6000, 14000), isSelfTransfer: false),
      ]) == [
        Spending(group: .lending, currency: "MVR", amountMinor: 1000000),
        Spending(group: .lending, currency: "MVR", amountMinor: 6000),
      ]
    )
  }

  @Test("drops a lending once it is fully repaid")
  func dropsARepaidLending() {
    #expect(spendingOf([Purchase(category: .transfers, currency: "MVR", amountMinor: 1000000, lending: owing(0, 1000000), isSelfTransfer: false)]) == [])
  }
}

@Suite("homeCurrencyTotalsByGroup") struct HomeCurrencyTotalsByGroupTests {
  @Test("sums home-currency spending per group, largest first, leaving other currencies out")
  func sumsHomeCurrencySpendingPerGroup() {
    #expect(
      homeCurrencyTotalsByGroup(
        [
          Spending(group: .category(.food), currency: "MVR", amountMinor: 500),
          Spending(group: .lending, currency: "MVR", amountMinor: 2000),
          Spending(group: .category(.food), currency: "MVR", amountMinor: 700),
          Spending(group: .category(.subscriptions), currency: "USD", amountMinor: 1799),
        ],
        rates: [:]
      ) == [
        GroupTotal(group: .lending, amountMinor: 2000),
        GroupTotal(group: .category(.food), amountMinor: 1200),
      ]
    )
  }

  @Test("adds in foreign spending converted at its rate")
  func addsInConvertedForeignSpending() {
    #expect(
      homeCurrencyTotalsByGroup(
        [
          Spending(group: .category(.food), currency: "MVR", amountMinor: 500),
          Spending(group: .category(.subscriptions), currency: "USD", amountMinor: 1000),
          Spending(group: .category(.food), currency: "USD", amountMinor: 100),
        ],
        rates: ["USD": 15.42]
      ) == [
        GroupTotal(group: .category(.subscriptions), amountMinor: 15420),
        GroupTotal(group: .category(.food), amountMinor: 2042),
      ]
    )
  }

  @Test func keepsFirstSeenOrderForEqualTotals() {
    #expect(
      homeCurrencyTotalsByGroup(
        [
          Spending(group: .category(.bills), currency: "MVR", amountMinor: 100),
          Spending(group: .lending, currency: "MVR", amountMinor: 100),
          Spending(group: .category(.baby), currency: "MVR", amountMinor: 100),
        ],
        rates: [:]
      ).map(\.group) == [.category(.bills), .lending, .category(.baby)]
    )
  }

  @Test func namesTheLendingGroupAndEachCategory() {
    #expect(spendingGroupById(.lending) == SpendingGroup(id: .lending, label: "Lending", icon: "moneySend", lightColor: "#008772", darkColor: "#00a38c"))
    #expect(spendingGroupById(.category(.food)).label == "Food & drink")
    #expect(SpendingGroupId(rawValue: "lending") == .lending)
    #expect(SpendingGroupId(rawValue: "food") == .category(.food))
    #expect(SpendingGroupId(rawValue: "nope") == nil)
  }
}

@Suite("formatShare") struct FormatShareTests {
  @Test func roundsToWholePercent() {
    #expect(formatShare(1210000, of: 3102600) == "39%")
    #expect(formatShare(50, of: 200) == "25%")
    #expect(formatShare(3, of: 200) == "2%")
  }

  @Test func showsASliverAsLessThanOnePercent() {
    #expect(formatShare(8500, of: 3102600) == "<1%")
  }

  @Test func showsNothingAsZero() {
    #expect(formatShare(0, of: 200) == "0%")
    #expect(formatShare(100, of: 0) == "0%")
  }
}

@Suite("summarizeSelection") struct SummarizeSelectionTests {
  @Test("totals the picked spending in the home currency, counting self transfers apart")
  func totalsPickedSpending() {
    let summary = summarizeSelection(
      [
        Purchase(category: .food, currency: "MVR", amountMinor: 10000, lending: nil, isSelfTransfer: false),
        Purchase(category: .subscriptions, currency: "USD", amountMinor: 1000, lending: nil, isSelfTransfer: false),
        Purchase(category: .transfers, currency: "MVR", amountMinor: 200000, lending: nil, isSelfTransfer: true),
        Purchase(category: .food, currency: "EUR", amountMinor: 500, lending: nil, isSelfTransfer: false),
      ],
      rates: ["USD": 15.42]
    )
    #expect(summary.count == 4)
    #expect(summary.total.totalMinor == 25420)
    #expect(summary.total.unconvertedTotals == [CurrencyTotal(currency: "EUR", amountMinor: 500)])
    #expect(summary.groupTotals == [
      GroupTotal(group: .category(.subscriptions), amountMinor: 15420),
      GroupTotal(group: .category(.food), amountMinor: 10000),
    ])
    #expect(summary.selfTransferCount == 1)
    #expect(summary.selfTransferTotals == [CurrencyTotal(currency: "MVR", amountMinor: 200000)])
  }
}
