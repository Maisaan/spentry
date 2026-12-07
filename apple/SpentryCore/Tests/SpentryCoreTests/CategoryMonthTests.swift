import Testing
@testable import SpentryCore

private func purchase(
  _ id: Int, _ category: CategoryId, _ amountMinor: Int, kind: StoredTransaction.Kind, currency: String = "MVR",
  lending: Lending? = nil, isSelfTransfer: Bool = false
) -> StoredTransaction {
  StoredTransaction(
    id: id, occurredAt: "2026-11-0\(id % 9 + 1)T10:00:00+05:00", currency: currency, amountMinor: amountMinor,
    merchant: "Shop \(id)", category: category, lending: lending, isSelfTransfer: isSelfTransfer, hasSms: true, kind: kind
  )
}

private let bmlCard = StoredTransaction.Kind.card(StoredTransaction.Card(bank: .BML, merchantInSms: "SHOP"))
private let mibCard = StoredTransaction.Kind.card(StoredTransaction.Card(bank: .MIB, merchantInSms: "SHOP"))

private let month = [
  purchase(1, .food, 30_000, kind: .cash),
  purchase(2, .food, 10_000, kind: mibCard),
  purchase(3, .food, 20_000, kind: bmlCard),
  purchase(4, .groceries, 40_000, kind: bmlCard),
  purchase(5, .food, 99_900, kind: bmlCard, lending: Lending(repaidMinor: 0, owedMinor: 99_900, lastRepaidAt: nil)),
  purchase(6, .food, 88_800, kind: .transfer(bank: .BML, isNamed: true), isSelfTransfer: true),
  purchase(7, .food, 1_000, kind: bmlCard, currency: "USD"),
]

@Suite("category month") struct CategoryMonthTests {
  @Test("totals the category from every source, leaving out lendings and self transfers, with cash listed last")
  func allSources() {
    let summary = categoryMonth(.food, monthTransactions: month, selectedSource: nil, rates: ["USD": 15.42])
    #expect(summary.sources == [.BML, .MIB, .Cash])
    #expect(summary.source == nil)
    #expect(summary.transactions.map(\.id) == [1, 2, 3, 7])
    #expect(summary.totalMinor == 75_420)
    // 75,420 of the month's 215,320, which counts the 99,900 still owed on the lending.
    #expect(summary.sharePercent == 35)
  }

  @Test("narrows the category and the month total to the selected source")
  func oneSource() {
    let summary = categoryMonth(.food, monthTransactions: month, selectedSource: .BML, rates: [:])
    #expect(summary.source == .BML)
    #expect(summary.transactions.map(\.id) == [3, 7])
    #expect(summary.totalMinor == 20_000)
    // 20,000 of 159,900 from BML; the USD purchase has no rate.
    #expect(summary.sharePercent == 13)
  }

  @Test("shows every source when the selected one has nothing in the category")
  func selectedSourceWithoutSpending() {
    let summary = categoryMonth(.groceries, monthTransactions: month, selectedSource: .Cash, rates: [:])
    #expect(summary.sources == [.BML])
    #expect(summary.source == nil)
    #expect(summary.transactions.map(\.id) == [4])
  }

  @Test("has a zero share when nothing was spent")
  func nothingSpent() {
    let summary = categoryMonth(.bills, monthTransactions: [], selectedSource: nil, rates: [:])
    #expect(summary == CategoryMonth(sources: [], source: nil, transactions: [], totalMinor: 0, sharePercent: 0))
  }

  @Test("rounds a half share up")
  func roundsHalfUp() {
    let halves = [purchase(1, .food, 1, kind: .cash), purchase(2, .bills, 7, kind: .cash)]
    #expect(categoryMonth(.food, monthTransactions: halves, selectedSource: nil, rates: [:]).sharePercent == 13)
  }
}
