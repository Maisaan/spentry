import Foundation

/// What a hand-picked set of transactions adds up to. Self transfers are left out of the totals, as in the month's,
/// and counted on their own so the reader knows why the sum is smaller than the rows.
public struct SelectionSummary: Equatable, Sendable {
  public var count: Int
  public var total: HomeCurrencySummary
  public var groupTotals: [GroupTotal]
  public var selfTransferCount: Int
  public var selfTransferTotals: [CurrencyTotal]
}

public func summarizeSelection(_ transactions: [some SpendingSource], rates: ConversionRates) -> SelectionSummary {
  let spending = spendingOf(transactions)
  let selfTransfers = transactions.filter(\.isSelfTransfer)
  return SelectionSummary(
    count: transactions.count,
    total: summarizeInHomeCurrency(spending, rates: rates),
    groupTotals: homeCurrencyTotalsByGroup(spending, rates: rates),
    selfTransferCount: selfTransfers.count,
    selfTransferTotals: totalsByCurrency(selfTransfers)
  )
}
